# Incident runbook — www.adwear.sk

What to do when production breaks. Every command runs **on the VPS as `deploy`, in `/opt/adwear`**
unless a card says otherwise. Start with `diagnose.sh`; each line it marks `!!` names one card below.

This file is copied to `/opt/adwear/RUNBOOK.md` on every deploy, and it is readable on GitHub from a
phone when the server is unreachable. Rollback and restore details live in [README.md § Day-to-day](README.md#day-to-day).
Never paste `.env` contents or the admin folder name anywhere (chat, issues, the board): this repo is public.

## 0. How you notice today

`healthcheck.sh` runs every 5 minutes. Only the disk alert leaves the server by default: at 15 % free disk it
mails the shop address ("Na serveri zostáva len N % voľného miesta na disku", see [Disk full](#disk-full)) and
mails again when it recovers. Every other alert reaches `logs/cron-healthcheck.log` only, unless `ALERT_URL`
(an ntfy topic) is set in `/opt/adwear/.env`. Push alerts come with the owner app (board items `ops-alerts`,
`app-alert-rules`). Until then, problems surface in one of three ways:

- **Daily morning check (the routine):** run `diagnose.sh` once a day. It takes about a minute.
- A customer or the employee reports it. The employee has a read-only back office and no SSH access, so they only
  tell the owner *what* they saw, *where* (the URL) and *when*.
- You notice it yourself.

```
ssh adwear /opt/adwear/diagnose.sh
```

`adwear` is an alias in your `~/.ssh/config` (`Host adwear` / `HostName <VPS IP>` / `User deploy`). Exit code
0 means all green. Re-run it after every fix: the fix is done when the `!!` lines are gone.

| `diagnose.sh` says | Card |
|---|---|
| a container not running, admin folder not readable | [Containers down](#containers-down) |
| homepage/category not 200, high load, MySQL connections or long queries, many `?q=` requests | [Site down or slow](#site-down-or-slow) |
| back office login not 200 while the shop is 200 | [Back office 500, shop works](#back-office-500-shop-works) |
| disk ≥ 85 % | [Disk full](#disk-full) |
| a sync/marker too old, `adwear:malfini` / `adwear:anda` has no commands | [Sync stale](#sync-stale) |
| `sitemap` marker too old | [Sitemap missing](#sitemap-missing) |
| last mail send failed, SMTP not reachable, mail method not SMTP | [Shop mail failing](#shop-mail-failing) |
| `max_execution_time` not 120000, updates wait for a reboot | [After a reboot](#after-a-reboot) |
| no recent DB dump, or data is gone | [Data loss](#data-loss) |
| category page `/1002-vetrovky` 404 | [Pages 404](#pages-404) |
| an `Integrity` line (self-parented rows, foreign keys, AUTO_INCREMENT, debug mode), new CRITICAL errors in the PHP log | [Integrity alert](#integrity-alert) |
| it started right after a deploy | [Bad deploy](#bad-deploy) |

Every card follows the same order: **check → fix → verify → aftercare.** Aftercare always ends the same way:
write on the board what happened and what fixed it (a note on the related item, or a new finding), so the
next failure of the same kind is quicker to recognise.

---

## Site down or slow

Past cases: 2026-11-10 (3.5 h, scraper walking filter combinations on the home category, every MySQL connection busy)
and 2026-11-04 (see [Disk full](#disk-full)).

**Check:**
- `diagnose.sh` → MySQL connections, long queries, the crawler section (top IPs on `?q=`), load.
- The disk is under 100 %; if it isn't, go to [Disk full](#disk-full) first.
- Did it start right after a deploy? Then go to [Bad deploy](#bad-deploy).

**Fix (a MySQL backlog), in this order:**
1. If one or a few IPs dominate the crawler list, block them at Caddy. Open the Caddyfile in an editor
   (`nano Caddyfile`). It is a single-file bind mount, so don't use `sed -i`, which swaps the file and Caddy keeps
   reading the old one. Inside `www.adwear.sk {`, right after `encode zstd gzip`, add:
   ```
   @blocked remote_ip 203.0.113.7 198.51.100.0/24
   respond @blocked 403
   ```
   Then reload Caddy, which takes no downtime: `docker compose exec caddy caddy reload --config /etc/caddy/Caddyfile`.
   A rotating botnet won't show up as a few IPs; the per-IP rate limit on `?q=` already covers that case, so skip
   to step 2.
2. Kill the stuck shop queries **and** restart Apache. Killing alone doesn't help: PrestaShop reconnects and starts
   the next slow query.
   ```
   docker compose exec -T mysql sh -c 'export MYSQL_PWD="$MYSQL_ROOT_PASSWORD"; mysql -uroot -N -B -e "SELECT CONCAT(\"KILL \", id, \";\") FROM information_schema.processlist WHERE command = \"Query\" AND time > 20 AND user <> \"root\"" | mysql -uroot'
   docker compose exec app apache2ctl -k restart
   ```

**Fix (no MySQL backlog, still slow):** `docker stats --no-stream` shows what eats the CPU. A Malfini or Anda sync
holds the CPU for minutes at :30 and :05 past the hour; that's normal and passes. Anything else: `docker compose logs --tail 100 app`.

**Verify:** `diagnose.sh`: connections low, no long queries, homepage 200.

**Aftercare:** copy every IP block you added into `deploy/Caddyfile` in the repo, because the deploy does not sync the
Caddyfile. Note on the board what the requests looked like (path, user agent).

## Disk full

You get the mail "Na serveri zostáva len N % voľného miesta na disku" at 15 % free. Below 10 % free, contact-form
attachments are no longer stored (adwear_formguard). Past case: 2026-11-04 (13 h down). Crawlers filled the filter cache table `ps_layered_filter_block` and the binlogs,
and MySQL stopped committing.

**Check:** `df -h /`. Then find what is big:
```
docker system df
du -sh /opt/adwear/backups /opt/adwear/logs
docker compose exec mysql sh -c 'du -sh /var/lib/mysql/binlog.* 2>/dev/null | tail -3; du -sh /var/lib/mysql/*/ | sort -h | tail -3'
```
`diagnose.sh` lists the three largest tables, if MySQL still answers.

**Fix, least destructive first:**
1. **If MySQL is stuck at 100 %:** lower the ext4 root reserve. That frees about 3 GB instantly and deletes nothing.
   It needs root. At 100 % use the **Hetzner console** (see [Root access](#root-access-without-sudo)): the Docker route
   may not start a container on a full disk. Check the device with `findmnt -no SOURCE /` (it was `/dev/sda1`), then
   run `tune2fs -m 1 /dev/sda1` as root.
2. Empty the filter cache. It is pure cache, and the module itself purges it the same way. This works only once
   commits flow again (step 1):
   ```
   docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot "$MYSQL_DATABASE" -e "TRUNCATE ps_layered_filter_block"'
   ```
3. Old binlogs (normally kept 3 days):
   `docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -e "PURGE BINARY LOGS BEFORE NOW() - INTERVAL 1 DAY"'`
4. Dangling Docker images: `docker image prune -f`. This removes only untagged images; `release.sh` keeps the current
   and previous release.
5. Last resort: delete the oldest local dumps in `backups/`, but keep at least the two newest.

**Verify:** `df -h /` below 85 %, `diagnose.sh` green, an order or cart write works.

**Aftercare:** give the root reserve back once there's room again. As root: `tune2fs -r 808307 /dev/sda1`, which was the
original value. If crawlers caused it, also work through [Site down or slow](#site-down-or-slow).

## Sync stale

Past case: from 2026-10-24, the syncs failed for 10 days with the site at 200. MySQL had restarted, and the app
container was compiled while the database was down, **without any module**.

**Check:**
- `diagnose.sh` names the stale marker and shows whether `adwear:malfini` / `adwear:anda` have commands.
- The cron log of the job: `tail -n 30 logs/cron-stock.log` (or `cron-products`, `cron-prices`, `cron-anda-stock`,
  `cron-anda-products`, `cron-catalog-apply`, `cron-prune-history`, `cron-prune-personal`).

**Fix: "no commands" (container compiled without modules).** Check `diagnose.sh` first: MySQL must answer. Then:
```
./release.sh module malfini_api /tmp/malfini-prices.lock
docker compose exec -T -u www-data app php bin/console list adwear:malfini --env=prod | grep -c 'adwear:malfini:'
```
`release.sh module` restarts app (no Apache worker keeps the old container), clears every kernel cache safely under
traffic, rebuilds it, runs any pending module upgrade and checks that the front page and BO login answer 200. A bare
`rm -rf var/cache/*` under traffic fails with "Directory not empty"; don't use it.

**Fix: the job itself fails** (an error in its log):
- Malfini returns all zeros between 23:00 and 23:59 UTC. That's why the stock sync skips that slot, and a single
  failed run there is harmless.
- The Anda feeds answer only this server's IP. A 403 in `cron-anda-*.log` means Anda blocked or changed something.
  Contact them.
- To run a job by hand, paste its crontab line from `deploy/crontab` (keep the `flock`: it refuses to start while
  the cron run holds the lock, so two syncs never write at once), for example:
  ```
  flock -n /tmp/malfini-stock.lock docker compose exec -T -u www-data app php -d memory_limit=-1 bin/console adwear:malfini:sync-stock >> logs/cron-stock.log 2>&1 && touch logs/.ok-sync-stock
  ```

**Verify:** the marker is fresh again (manual run or the next cron run); the `diagnose.sh` line turns `ok`.

## Sitemap missing

The XML sitemap (`/1_index_sitemap.xml`) and the `Sitemap:` line in robots.txt come from `sitemap.sh`: every night
at 06:00 and after every release. The files live in the container layer, so a recreate wipes them until the script
runs again. Search Console reports a sitemap that can't be fetched; `diagnose.sh` shows a stale `sitemap` marker.

**Check:** `tail -n 20 logs/cron-sitemap.log`. A `FAILED:` line names the check that failed:
- `no sitemap index` or `only N URLs`: gsitemap stopped part-way. From the CLI it can't continue past a split
  (25,000 URLs or 100 MB memory); the catalogue has outgrown one file, so the script needs the HTTP cron URL instead.
- `contains a ?controller= URL`: a page type slipped past the exclusions in `sitemap.sh`; add it there.
- `robots.txt lacks 'Sitemap: …'`: robots.txt was written without the index file present.

**Fix:** run it by hand (the lock keeps it from overlapping the cron):
```
flock -n /tmp/sitemap.lock /opt/adwear/sitemap.sh
```

**Verify:** it ends with `ok: N URLs`, `curl -sI https://www.adwear.sk/1_index_sitemap.xml` returns 200, and
`curl -s https://www.adwear.sk/robots.txt | grep Sitemap` shows the line.

## Shop mail failing

Order confirmations, invoices and the new-order mail to `obchod@` go out through Websupport SMTP
(`smtp.m1.websupport.sk:587`, upgraded to TLS automatically). Hetzner blocks outgoing ports 25 and 465, so 587 is
the only way out. A failed send never stops the order: the customer just gets no mail, and nobody notices.
Past case: 2026-10-07, mail was set to sendmail and then to SSL on port 587 until encryption was set to none.

**Check:**
- `diagnose.sh` → the "Shop mail" section shows the last error (or "since fixed") and whether 587 answers.
- The full error: back office → *Advanced Parameters → Logs*, filter the message on `Mailer Error`.
- `healthcheck.sh` logs `ALERT shop mail failing` on the first failure. PrestaShop stores each distinct error
  message only once, so the same error a second time leaves no new log row: when in doubt, send a test mail (below).
- A single rejected customer address (a typo) also shows as failing until the next mail goes out; the log text
  then names that address.
- `e-mail logging is off`: switch *Log e-mails* back on (*Advanced Parameters → E-mail*); the checks rely on it.
  Don't press *Erase all e-mails* there either: until the next send the check reads that as a failure.
- Bounces are invisible to both checks: Websupport accepted the mail, so PrestaShop counts it as sent. The returned
  "Undelivered" reply lands in `obchod@`, where a webmail filter (from `mailer-daemon` or an "Undelivered" /
  "Nedoručiteľná" / "Delivery Status Notification" subject) moves it to the folder `Nedoručené`. Look there now and
  then; each entry names the customer address, so find the order and contact the customer another way.

**Fix, by error:**
- `Failed to authenticate` (code 535): the `obchod@adwear.sk` password was changed in Websupport. Enter the new one
  in the back office → *Advanced Parameters → E-mail* → SMTP password, **Save**, then send a test mail on the same
  page (the test uses what the form shows, not what is saved).
- `Connection could not be established` / not reachable: Websupport outage (status page or their support), or the
  host/port were changed. The settings must be SMTP, `smtp.m1.websupport.sk`, port 587, encryption **none**
  (PrestaShop then upgrades to TLS by itself; "SSL" means port 465, which Hetzner blocks).
- `Expected response code 250` / limit or quota messages: the mailbox hit Websupport's sending limit or is full.
  Clean up the mailbox or ask Websupport to raise the limit.

**Verify:** the test mail from the E-mail page reaches your inbox. The test mail is not logged, so `diagnose.sh`
and the healthcheck alert clear only with the next real shop mail (a test order, or wait for one).

**Aftercare:**
- Mails missed during the outage are not resent. On each order placed since the first error, the status history can
  resend the current status e-mail; that is not the original confirmation with the item list, so contact customers
  who need it. The new-order mail to `obchod@` cannot be resent; check those orders in the back office.
- Once mail works again, delete the old `Mailer Error` rows, so the same error next time logs a fresh row and the
  healthcheck alerts again (the Logs page can only erase everything):
  ```
  docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot "$MYSQL_DATABASE" -e "DELETE FROM ps_log WHERE object_type = \"MailerMessage\""'
  ```

## Back office 500, shop works

Past case: 2026-10-03, the back office was down for 4 days and nobody noticed. The front office and the back office
compile separate containers.

**Check:** the healthcheck log (`tail -n 20 logs/cron-healthcheck.log | sed -E 's#/admin[^ /]*#/ADMIN#g'`).
On a failure it records whether the compiled container named in the error is MISSING or EXISTS on disk.

**Fix:**
- MISSING (workers pinned to a deleted container): `docker compose restart app`.
- EXISTS (the container is incomplete): run the cache rebuild and restart from [Sync stale](#sync-stale).
- `healthcheck.sh` can do the restart by itself (`AUTO_RESTART=1` on its line in `deploy/crontab` in the repo; the live
  crontab is overwritten by every deploy). It is off by default.

**Verify:** `diagnose.sh` → back office login 200.

## Integrity alert

Past case: 2026-12-04, `tools/foreignkeyGenerator/foreign.php` ran on prod (an exposure probe requested it). The root
tabs became their own parents, so every back office page after login died out of memory in `Tab.php`, while the login
page and every deploy probe stayed at 200. The same run added 138 foreign keys (add-to-cart then refused every
product without combinations), stripped AUTO_INCREMENT from 9 primary keys and self-parented the root category.
Repaired 2026-12-19 (board item `ops-bo-tab-loop`).

`integrity.sh` (run by `healthcheck.sh`, `release.sh` after every deploy, and `diagnose.sh`) prints one line per
problem; healthcheck also flags new `request.CRITICAL` lines in the PHP log.

**Check:** `/opt/adwear/integrity.sh` and, for a CRITICAL alert, the last lines of today's log:
`docker compose exec -T app sh -c "grep -E '(request|php).CRITICAL' var/logs/prod-$(TZ=Europe/Paris date +%F).log | tail -n 3" | sed -E 's#/admin[^ /"]*#/ADMIN#g'`
(log files are named by the shop's timezone, Europe/Paris, not the server's UTC)

**Fix:**
- *Self-parented `ps_tab` rows* (BO 500 after login, out of memory in `Tab.php`): top-level tabs belong at
  `id_parent` 0. `SELECT id_tab, class_name FROM ps_tab WHERE id_tab = id_parent;`, then
  `UPDATE ps_tab SET id_parent = 0 WHERE id_tab = id_parent;` and `release.sh module adwear_bo2fa` for the cache.
- *Self-parented root category / CMS category, or not exactly one root:* `id_parent` of category 1 and CMS
  category 1 is 0; then rebuild the tree with
  `docker compose exec -T -u www-data app php -r 'require "config/config.inc.php"; Category::regenerateEntireNtree();'`.
- *Unnamed (`_ibfk_`) foreign keys or a primary key without AUTO_INCREMENT:* something ran DDL on the shop's schema.
  (A module of ours that really needs a foreign key gives it a name; Doctrine's `FK_<hash>` names are not counted.) Don't patch single
  tables: dump the schema (`mysqldump --no-data`), compare it with a local pre-incident clone and repair it the way
  `ops-bo-tab-loop` did (a rehearsed one-off on a copy DB first). Find the writer before anything else.
- *Debug mode on:* the image ships `config/defines.inc.php` root-owned and read-only, so the "enable debug mode"
  button on a 500 page or in Performance only reports "no write access" (debug profiling can't be switched on there
  either). A core upgrade must unlock it first (see the comment in `deploy/Dockerfile`). If it is on anyway, the file was replaced
  or `config/defines_custom.inc.php` (which wins when it has the define; DebugMode can also write a cookie
  condition there) appeared: a re-release of the image (`release.sh <current image>`) restores the file, or as root:
  `docker compose exec -T -u root app sed -i -E "s/define\('_PS_MODE_DEV_', .*\);/define('_PS_MODE_DEV_', false);/" config/defines.inc.php`
  (and the same for `defines_custom.inc.php` if it exists).
- *A new CRITICAL error:* the exception class names the cause. `OutOfMemoryError` in `Tab.php` = self-parented tabs
  above; a missing compiled container = [Back office 500, shop works](#back-office-500-shop-works).

**Verify:** `integrity.sh` exits 0 with no output; the back office dashboard opens.

## Back office login answers 429

Caddy allows 5 back-office login POSTs a minute and 30 an hour per client IP (`bo_login` zones in the Caddyfile).
Passwords, "forgot password" requests, reset submits and 2FA code submits all count (a normal login is 2: password
and code), and so does everyone behind one office IP.

**Check:** who is posting: `grep '"method":"POST"' logs/caddy/access.log | grep -E '/(login|request-password-reset|reset-password|bo2fa/verify|bo2fa/setup)' | grep -o '"client_ip":"[^"]*"' | sort | uniq -c | sort -rn | head`.
Your own IP near the top: you hit the limit. Other IPs: someone is guessing, and the limit is doing its job.

**Fix:** wait (a minute, at most an hour). If you can't wait, `docker compose restart caddy` clears every counter, which
takes the site down for a few seconds. Block a guessing IP as in [Site down or slow](#site-down-or-slow).

**Verify:** the login form takes your password again.

## Back office 2FA: locked out or lost the phone

After the password the back office asks for a 6-digit code from the phone app (`adwear_bo2fa`, see its README).

- **No phone:** type one of the recovery codes from Bitwarden into the code field. Each works once.
- **"Príliš veľa nesprávnych kódov":** 5 wrong codes lock the code step for 15 minutes. Wait, or the SuperAdmin
  presses "Odomknúť" on the module page. Check the phone's clock if valid-looking codes are refused.
- **Phone lost, no recovery codes, or a new phone:** the SuperAdmin presses "Zrušiť (nový telefón)" on the module page.
  If nobody can log in, over SSH:
  `docker compose exec -T -u www-data app php bin/console adwear:bo2fa:reset <email>`. The next login then sets the
  second factor up again (24 h window).
- **Last resort** (the module itself breaks logins):
  `docker compose exec -T -u www-data app php bin/console prestashop:module disable adwear_bo2fa`. This switches
  2FA off for everyone; `prestashop:module enable adwear_bo2fa` once it is fixed.
- **After a core upgrade** (an upgrade can deactivate non-native modules): `adwear:bo2fa:status` must say
  `Module: enabled`.

**Verify:** `adwear:bo2fa:status` shows the employee enrolled again, and the login reaches the dashboard.

## Editor "browse server" shows 404

Intentional. The back office's bundled file manager (the image/link picker's browse button in the text editor) is
blocked in the Caddyfile (`@fileManager`): nobody used it, and its scripts trust the old admin cookie alone. Upload
product images on the product page; in CMS pages and descriptions insert images by URL.

## Checking whether a file is exposed

Past case: 2026-12-04, two probes asked prod for `tools/foreignkeyGenerator/foreign.php` to see whether it was
reachable. It was, so it **ran**: one anonymous request rewrote the live schema and took the back office down
(see [Integrity alert](#integrity-alert)). A `HEAD` request runs PHP just the same.

- **Never request a runnable `.php` file on prod (GET, HEAD or a crawler) to test exposure.** Look on disk instead:
  `docker compose exec -T app ls -l tools/<path>`.
- To test the web rule, request a harmless sibling in the same folder that does nothing when served: a `.md`, `.txt`,
  `.json` or image, never another `.php`. Check on disk that the sibling exists first: a 404 for a missing file proves
  nothing about the rule.
- Block first (Caddy deny, image removal), verify second, never the other way round.
- The same goes for scanners and scripted checks run against prod: exclude `.php` paths outside the shop's own
  entry points.

## Containers down

**Check:** `docker compose ps -a` and `docker compose logs --tail 50 <service>`.

**Fix:**
- `mysql`: `docker compose up -d mysql`. Data lives in a named volume. After MySQL comes back,
  check [Sync stale](#sync-stale), because the app may have compiled without modules.
- `caddy`: `docker compose up -d --no-deps --no-build caddy`. Without `--no-deps` compose may recreate `app` too;
  without `--no-build` a missing image starts a Caddy build on the VPS, which fails there.
- `app` stopped (exited): `docker compose start app`. That keeps the container as it is.
- `app` missing, or it keeps crashing: re-release the image that is supposed to be live:
  ```
  ./release.sh "$(sed -n 's/^APP_IMAGE=//p' .env | tail -1)"
  ```
  **Never** run a bare `docker compose up -d` for `app`. A recreate loses `.htaccess` and `robots.txt` (see
  [Pages 404](#pages-404)), and `release.sh` is what puts them back.

**Verify:** `diagnose.sh` green.

## Pages 404

Past case: 2026-08-09, two weeks of 404s. A manual recreate of the app container lost `.htaccess`, so friendly URLs stopped working.

**Check:** the homepage works, but `/1002-vetrovky` or product pages return 404:
`docker compose exec app test -f .htaccess && echo present || echo MISSING`.

**Fix:** re-release the live image (the command in [Containers down](#containers-down)). It regenerates `.htaccess`,
`robots.txt`, translations, mails and the cache.

**Verify:** `diagnose.sh` → `/1002-vetrovky 200`.

## Bad deploy

**Main app (core, theme in the image):** `./release.sh rollback` returns to the previous image, which is still on
disk, and runs every post-step. Run it again to come back. Older releases: `./release.sh list`. A rollback does not
undo `deploy/sql` migrations or the newer crontab and host scripts. Details: [README.md § Day-to-day](README.md#day-to-day).

**A module:** `git revert` in the module repo and push `main`. Never edit files on the server. See the README Day-to-day row.

**A red deploy run.** Module and theme workflows end with `./release.sh module <name>` / `./release.sh theme`, which
restarts app, clears and rebuilds the caches, runs the module's pending upgrade and checks the front page and BO
login. Each run is a line in `logs/module-releases.log`; image releases stay in `logs/releases.log`. The files
are already on the server when it fails, so re-run the same command over SSH once the cause is gone:
- `another release is running, waiting` / `gave up waiting for logs/release.lock`: one deploy runs at a time
  (main, modules, theme, rollback). Re-run when the other one has finished.
- `… still held after 60 min`: malfini_api waits for its price sync. Re-run after it (`logs/cron-prices.log`).
- `probe: front page is not 200` / `probe: BO login is not 200`: see [Site down or slow](#site-down-or-slow) or
  [Back office 500, shop works](#back-office-500-shop-works), then re-run.
- `probe: integrity check failed` (main, module or theme run; the image deploy probes too since 2026-12-19): the
  release itself is done and the damage is in the database, so **don't roll back** (a rollback probes the same DB and
  goes red again). Follow the lines above it in [Integrity alert](#integrity-alert), then re-run.
- `moved-aside cache not fully deleted`: harmless once, the next run sweeps it. If it repeats,
  `docker compose exec -T app du -sh var/cache/*` and delete the `*.old-*` dirs by hand.

**A run that hung, lost its connection or was cancelled.** Every release runs detached from the SSH session
(first line: `release.sh: running detached, log: logs/runs/…`). The run only streams the log, so a dropped
connection, a cancelled CI run or Ctrl-C stops the streaming, not the release; a queued release still runs once it
gets the lock. The stream prints a line at least every minute (`still waiting … (n/60 min)`, image releases
`n/15`, or `still running, no output for n min`), so a CI log silent for minutes has lost its connection.
Don't re-run straight away:
- `ls -t logs/runs | head` and `tail logs/runs/<newest>.log`. `<run>.rc` holds the exit code once the run
  has finished and is the only sign that it did (`logs/releases.log` gets its line before the post-steps).
  No `.rc` and the pid in `<run>.pid` alive (`kill -0 $(cat <run>.pid)`): it is still running or waiting.
- `.rc` 0: done. Non-zero: treat it like a red run above.
- No `.rc` and the pid gone: it was killed. Check nothing else still runs (`pgrep -af release.sh`,
  `flock -n logs/release.lock true` succeeds), then re-run the command.
- To stop a run on purpose (a wrong rollback), kill its whole process group: `kill -- -$(cat <run>.pid)`.
  Killing just the pid leaves the release running without its `.rc`.

**Verify:** `diagnose.sh` green, then reproduce what was broken.

## After a reboot

A reboot or a MySQL restart is the moment the app can compile without modules: the app container doesn't wait for MySQL.

**How to reboot:** in a quiet window, outside 02:15–06:00 UTC (imports, backup, prunes) and away from :05 and :30
past the hour (stock syncs). Either a clean reboot as root (see [Root access](#root-access-without-sudo)):
```
docker run --rm --privileged --pid=host ubuntu:24.04 nsenter -t 1 -m -u -n -i systemctl reboot
```
or, in the Hetzner console, *Power → Shutdown*, wait until the server shows as off, then *Power on*. The console has
no restart button; *Power off* and *Reset* cut the power like a pulled plug, so use them only if the server hangs.

**After it:** `diagnose.sh`. If `adwear:malfini` has no commands, do the fix in [Sync stale](#sync-stale).
`max_execution_time` should read 120000; it is persisted, and `release.sh` sets it again on every release. If it
doesn't, set it by hand:
```
docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -e "SET PERSIST max_execution_time = 120000"'
```

## Root access without sudo

Nobody on the box has `sudo`. Root works two ways:

- **Docker** (the `deploy` user is in the `docker` group, which amounts to root):
  ```
  docker run --rm --privileged --pid=host ubuntu:24.04 nsenter -t 1 -m -u -n -i <command>
  ```
  It needs the `ubuntu:24.04` image on the box (`docker image ls ubuntu`; pull it once while all is well:
  `docker pull ubuntu:24.04`). On a 100 % full disk Docker may fail to start a container. Then use the console.
- **Hetzner Cloud console** → the server → *Console* (a browser terminal, works without SSH and without network
  inside the VM). If you don't know the root password, *Rescue → Reset root password*. Login details are in Bitwarden.

A leaked or lost password, key or token: [`SECRETS.md`](SECRETS.md) (where each one lives, how to rotate it, how
to get back in when the owner's PC or logins are gone).

## Data loss

Wrong data or lost data, for example a bad migration or a deleted table.

**Stop first.** Don't restore over live orders without thinking it through: every order since the dump would be lost.
Take a fresh dump before anything else: `./backup.sh`. Then decide what to restore.

- Restore a nightly local dump (`backups/db-<stamp>.sql.gz`, kept for several days):
  ```
  gunzip < backups/db-<stamp>.sql.gz | docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot "$MYSQL_DATABASE"'
  ```
- Off the server: the owner's weekly copy on their PC (`bin/backup-pull.sh`, see README.md § 10).
  Each dated folder holds `db.sql.gz` (load it with the command above), `host.tar.gz` (`/opt/adwear`, incl. `.env`)
  and `volumes.tar.gz` (config, mails, upload); `img/` and `download/` next to them are mirrors of those volumes.
  Hetzner Cloud Backups of the server (if enabled in the console) are the other fallback. The full
  rebuild on a new server (server or Hetzner account lost) is README.md § Disaster recovery.

**Verify:** the shop shows recent products and orders; `diagnose.sh` green.

---

*Keeping this true:* when a change to `deploy/` scripts, the crontab, the Caddyfile or the compose file changes how a
failure looks or is fixed, update its card in the same commit. Each new kind of outage gets a card.
