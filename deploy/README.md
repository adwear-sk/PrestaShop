# Production deployment — www.adwear.sk

A push-to-deploy setup for a single PrestaShop store on a Hetzner VPS.

**Something is broken?** Run `/opt/adwear/diagnose.sh` on the VPS and follow [RUNBOOK.md](RUNBOOK.md).

## How it works

```
  GitHub (adwear-sk)                    GitHub Actions                 Hetzner VPS (/opt/adwear)
  ──────────────────                    ──────────────                 ─────────────────────────
  PrestaShop (fork)   ─push production→  composer + asset build  ─GHCR→  app  ← Caddy (auto-TLS) ← :443
                                          → Docker image → GHCR    ─ssh→  release.sh <image>:<sha>
  category-migrator   ─push main──────→  rsync ─────────────────────────→ custom/modules/category_migrator
  malfini-api         ─push main──────→  composer + rsync ─────────────→  custom/modules/malfini_api
  (custom theme repo) ─push main──────→  npm build + rsync ────────────→  custom/themes/adwear
```

- The **fork** is heavy to build (Composer + Node assets), so CI bakes it into a versioned Docker image. The VPS only ever *pulls* it — it never runs Composer or Node.
- **Custom modules + theme** are gitignored in the fork, so they deploy separately into bind-mounted folders. They don't trigger an image rebuild.
- **Customer data** (`img/ upload/ download/ var/ mails/`) and the install config live in named Docker volumes — untouched by deploys.

## Files in this folder

| File | Role |
|------|------|
| `Dockerfile` | Builds the production app image (CI only) |
| `docker-compose.yml` | The VPS stack: caddy + app + mysql |
| `Caddyfile` | Auto-HTTPS for www.adwear.sk, access log, filter, form and BO-login rate limits, BO file-manager block |
| `caddy/Dockerfile` | Caddy + the rate_limit plugin (built locally, loaded onto the VPS) |
| `php-prod.ini` | Production PHP/OPcache tuning |
| `.env.prod.example` | Template for the server's secrets file |
| `provision.sh` | One-time VPS hardening + Docker install |
| `diagnose.sh` | Read-only triage of the whole stack; each problem names its card in `RUNBOOK.md` (daily check, first step in any incident) |
| `RUNBOOK.md` | Incident cards: check → fix → verify for every known failure |
| `SECRETS.md` | Every secret and account (names only): where it lives, rotation, recovery, break-glass |
| `backup.sh` | Nightly verified DB dump + encrypted off-site borg backup of DB, volumes and `/opt/adwear` (cron 03:15) |
| `borgmatic/config.yaml` | What the off-site backup holds, retention 7d/4w/6m, checks |

---

## One-time setup

### 1. Create the VPS
Hetzner Cloud → Ubuntu 24.04, CPX22 (80 GB disk) or larger; prod runs on a CPX22. Note the IP.

### 2. Provision it
```bash
scp deploy/provision.sh root@<vps-ip>:/root/
ssh root@<vps-ip> 'bash /root/provision.sh'
```
It will ask you to paste the **deploy public key** — see step 4 first to generate it.

### 3. DNS
The domain and its DNS live at Websupport (registrar and nameservers `ns1–3.websupport.sk`), in the account of the
domain holder. Registered until **2027-10-19**, DNSSEC on (Websupport signs, nothing to do when records change).
The same account holds the mailboxes, so its login needs 2FA: whoever gets in can move the shop and read all mail.

For a new server, change the three VPS records (`adwear.sk`, `www`, `*`) to the new IP. Leave the rest alone:

| Name | Type | Value | What it does (what breaks without it) |
|------|------|-------|---------------------------------------|
| `adwear.sk` | A | VPS IP | Caddy redirects to www (bare-domain links) |
| `www` | A | VPS IP | the shop |
| `*` | A | VPS IP | any other name reaches the VPS, which has no certificate for it (nothing uses it) |
| `mail`, `webmail` | A | `45.13.137.5` | Websupport webmail, and possibly the server name in mail apps |
| `adwear.sk` | MX | `10 mailin1`, `100 mailin2` (`45.13.137.7`, `.8`) | incoming mail for `obchod@` and every mailbox |
| `autodiscover` | CNAME | `web.prod.bts.websupport.sk` | mail apps find their settings by themselves |
| `adwear.sk` | TXT | `v=spf1 include:_spf.m1.websupport.sk ~all` | SPF: only Websupport sends for adwear.sk (shop mail lands in spam) |
| `mail._domainkey` | TXT | Websupport DKIM key | DKIM signature on every sent mail (more spam, DMARC rests on SPF alone) |
| `_dmarc` | TXT | `v=DMARC1; p=none; … rua=…postmarkapp.com` | weekly DMARC report from Postmark |
| `adwear.sk` | TXT | `google-site-verification=…` | Search Console ownership |
| `adwear.sk` | CAA | `0 issue "letsencrypt.org"`, `0 issue "sectigo.com"`, `0 iodef "mailto:obchod@adwear.sk"` | only these may issue certificates for adwear.sk and every subdomain; refused requests are reported to obchod@ |

The CAA records (added 2026-12-03) allow Let's Encrypt (Caddy's certificate on www, and Websupport's own
`*.adwear.sk` certificate for webmail) and Sectigo (ZeroSSL, Caddy's fallback). There is deliberately no `issuewild`
record: the `issue` lines then cover the webmail wildcard too. Moving to another certificate authority means adding
it here first, or its certificate request is refused.

### 4. Deploy SSH key (CI → VPS)
Generate a dedicated key (no passphrase):
```bash
ssh-keygen -t ed25519 -f adwear-deploy -N "" -C "github-actions"
```
- **Public** key (`adwear-deploy.pub`) → paste when `provision.sh` asks.
- **Private** key (`adwear-deploy`) → add as the `SSH_KEY` secret in **every repo that deploys** (§ 5).

### 5. GitHub secrets (per repo)
In **every** `adwear-sk` repo that deploys (`PrestaShop`, `adwear-theme` and each custom module: 15 repos on
2026-12-03) → Settings → Secrets → Actions:

| Secret | Value |
|--------|-------|
| `SSH_HOST` | VPS IP |
| `SSH_USER` | `deploy` |
| `SSH_KEY`  | the private `adwear-deploy` key |
| `ADMIN_FOLDER` | `PrestaShop` only: the back-office folder name (never commit it) |

The full list of secrets and accounts, how to rotate each and how to recover it, is in
[`SECRETS.md`](SECRETS.md); the loop that sets a secret in every repo is under *Deploy key* there.

### 6. Copy the stack to the VPS
```bash
ssh deploy@<vps-ip>
cd /opt/adwear
# copy these from the repo: docker-compose.yml, Caddyfile, caddy/Dockerfile
# (the deploy workflow does NOT sync them; after changing them, copy them over
# by hand). A Caddyfile change: diff the VPS copy against the repo first (it may
# hold hand-added IP blocks, RUNBOOK "Site down or slow"), write it in place with
# `cat > Caddyfile` (single-file bind mount: never mv or sed -i), then
#   docker compose exec caddy caddy validate --config /etc/caddy/Caddyfile
#   docker compose exec caddy caddy reload --config /etc/caddy/Caddyfile
# `up -d` does not reload it. Only a new caddy image or compose change needs:
#   docker compose up -d --no-deps --no-build caddy
# The caddy image is NOT built on the VPS: compiling Caddy there fails (2 CPU /
# 4 GB next to MySQL). Build it locally and load it over SSH:
#   docker build -t adwear-caddy:latest deploy/caddy
#   docker save adwear-caddy:latest | gzip | ssh deploy@<vps-ip> 'gunzip | docker load'
# then create the secrets file:
cp .env.prod.example .env && chmod 600 .env   # edit .env with real passwords
```

### 7. Let the VPS pull the private image
Create a GitHub PAT with `read:packages`, then once:
```bash
echo <PAT> | docker login ghcr.io -u <github-user> --password-stdin
```

### 8. First image build
Create the `production` branch in the fork and push it — this runs the
build+deploy workflow and publishes the first image to GHCR:
```bash
git checkout -b production && git push -u origin production
```

### 9. First install (writes parameters.php + populates the DB) — run ONCE
The prod image ships **without** `install-dev/` (removed in `deploy/Dockerfile`, and Caddy
refuses the path). For a fresh install, copy it in from a checkout of the same commit first,
and remove it right after:
`docker compose cp install-dev app:/var/www/html/install-dev` … run the command below …
`docker compose exec app rm -rf /var/www/html/install-dev`.
The same `rm` line drops the other repo-only paths (`deploy/`, `tests/`, dev tools), and
`adwear-deny.conf` in the image refuses `docs/` over HTTP — read the list there before relying
on one of them inside the container.
```bash
cd /opt/adwear
docker compose up -d mysql
docker compose up -d app
docker compose exec -u www-data app php install-dev/index_cli.php \
  --domain=www.adwear.sk --db_server=mysql \
  --db_name="$DB_NAME" --db_user="$DB_USER" --db_password="$DB_PASSWD" \
  --prefix="$DB_PREFIX" --name="Adwear" --country=sk --language=sk \
  --email=<admin-email> --password=<admin-password>
docker compose up -d caddy
docker compose exec -u www-data app php bin/console cache:clear --no-warmup
```
Visit https://www.adwear.sk — Caddy issues the TLS cert on first request.
Then deploy the custom modules + theme by pushing their repos.

### 10. Nightly backups
The deploy ships `backup.sh` and `borgmatic/config.yaml`, and installs the 03:15 cron from `crontab`.
`backup.sh` dumps and verifies the DB, keeps 14 days of dumps on the box, and sends the dump, the
`ps-img/-upload/-download/-config/-mails` volumes and `/opt/adwear` to an encrypted borg repo on a
Hetzner Storage Box (another location than the VPS, with automatic snapshots on). It runs borg
from the pinned `b3vis/borgmatic` image, so the VPS needs no borg and no root.

The **only** protection against a compromised VPS is the Storage Box's automatic snapshots: the
VPS key can prune and delete the repo, and only the Hetzner console can delete snapshots. Keep them on.

One-time setup, as `deploy`, after the deploy has shipped `borgmatic/config.yaml`:
```bash
cd /opt/adwear
ssh-keygen -t ed25519 -N '' -f ~/.ssh/storagebox
ssh-copy-id -p 23 -s -i ~/.ssh/storagebox.pub uNNN@uNNN.your-storagebox.de
ssh-keyscan -p 23 uNNN.your-storagebox.de > ~/.ssh/storagebox_known_hosts
ssh -p 23 -i ~/.ssh/storagebox uNNN@uNNN.your-storagebox.de borg --version   # expect 1.4.x
# .env: BORG_REPO=ssh://uNNN@uNNN.your-storagebox.de:23/./adwear
#       BORG_PASSPHRASE=$(openssl rand -hex 32)   (hex: no quotes or $ to trip up sourcing)
#       HC_BACKUP_URL=https://hc-ping.com/<uuid>  (grace: several hours, the first seed is long)
#       ALERT_URL=https://ntfy.sh/<topic>
set -a; . ./.env; set +a
borg() { docker run --rm -e BORG_REPO -e BORG_PASSPHRASE -e BORG_HOST_ID=adwear-backup \
  --mount type=bind,src=$PWD/borgmatic/config.yaml,dst=/etc/borgmatic/config.yaml,readonly \
  --mount type=bind,src=$HOME/.ssh/storagebox,dst=/root/.ssh/storagebox,readonly \
  --mount type=bind,src=$HOME/.ssh/storagebox_known_hosts,dst=/root/.ssh/known_hosts,readonly \
  -v adwear-borg-config:/root/.config/borg --entrypoint borgmatic b3vis/borgmatic:2.1.10 \
  -c /etc/borgmatic/config.yaml "$@"; }
borg repo-create --encryption repokey-blake2
borg key export          # paste the output into Bitwarden
```
Store the passphrase **and** the key export in Bitwarden: the repo can't be read with only one of
them. Until `BORG_REPO` is set, `backup.sh` makes the local dump only and reports the missing
off-site copy to healthchecks.

**Weekly copy on the owner's disk.** Until the Storage Box is set up this is the only copy off the server.
From WSL on the owner's PC (keep the disk BitLocker-encrypted, it holds customer data
and `.env`):
```bash
mkdir -p ~/adwear-backups && touch ~/adwear-backups/.adwear-backup-target   # once per target
bin/backup-pull.sh ~/adwear-backups      # read-only on prod; first run ~23 GB, then only changes
```
A WSL path is much faster than `/mnt/c` for img/'s ~1M small files; an external disk (`/mnt/<drive>/…`)
works too. Without the marker file it refuses to run, so a wrong path or an unplugged external disk
never gets the backup.
It writes a dated folder (verified full DB dump, `/opt/adwear`, the config/mails/upload volumes, checksums)
and updates the `img/` and `download/` mirrors; it keeps the newest 8 folders plus the first of each month.

---

## Disaster recovery (server or Hetzner account lost)

Rebuild on a new VPS from the owner's copy (`~/adwear-backups`, see § 10). The logins this needs (Hetzner,
GitHub, Websupport) and how to get them back without the owner's PC are in [`SECRETS.md`](SECRETS.md). Pick the newest dated folder
`<D>`. Orders placed after that copy are lost: check the payment and carrier dashboards for them.
If only the server is lost and a Storage Box from § 10 exists, its nightly borg archive is newer: restore
from it instead (passphrase + key export from Bitwarden, a new SSH key added on the box).

Peak disk use is ~55 GB (img staged once and copied once, MySQL, the app image): take the same 80 GB class
as today (CPX22), not a 40 GB CX22.

1. **New server:** § 1–2 (create + provision; paste the existing `adwear-deploy.pub` and the owner's own
   public key, so `SSH_KEY` stays valid and the copies below work), § 3 (DNS to the new IP), § 5 (update
   `SSH_HOST` in every repo that deploys: PrestaShop, the theme and each custom module; with a new deploy
   key, `SSH_KEY` too). The old IP is also the default in `bin/backup-pull.sh` and `bin/pull-prod.sh`
   (`PROD_SSH`) and in the .ai skills/agents: update it, and accept the new host key once
   (`ssh deploy@<vps-ip> true`), or the weekly backup pull stops.
2. **Host files:** copy the folder `<D>` to the VPS (`scp -r <D> deploy@<vps-ip>:restore-db`) and unpack
   `host.tar.gz` as `deploy` in `/opt/adwear` (`tar -xzf ~/restore-db/host.tar.gz -C /opt/adwear`). That
   brings `.env` (with `APP_IMAGE` pinned), the compose file, the Caddyfile, `custom/` (modules + theme) and
   the cron scripts.
3. **Images:** load the Caddy image as in § 6 (built from `deploy/caddy` in git); log in to GHCR as in § 7
   (a new PAT with `read:packages`; the old login lived only on the lost server), then
   `docker compose pull app`.
4. **Database:**
   ```bash
   docker compose up -d mysql      # wait until `docker compose ps` shows it healthy
   gunzip < ~/restore-db/db.sql.gz | docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot "$MYSQL_DATABASE"'
   ```
5. **Files:** copy `img/` and `download/` up with rsync (resumable; needs ~25 GB free on the VPS while
   staging), then fill the volumes. Files must belong to www-data (33):
   ```bash
   rsync -a --info=progress2 ~/adwear-backups/img ~/adwear-backups/download deploy@<vps-ip>:restore/  # from the PC
   docker compose create app       # creates the named volumes
   for v in img download; do docker run --rm -v ~/restore/$v:/src:ro -v adwear_ps-$v:/dst alpine:3.20 \
     sh -c 'cp -a /src/. /dst/ && chown -R 33:33 /dst' && rm -rf ~/restore/$v; done
   mkdir ~/restore/v && tar -xzf ~/restore-db/volumes.tar.gz -C ~/restore/v
   docker run --rm -v ~/restore/v:/x:ro -v adwear_ps-config:/c -v adwear_ps-mails:/m -v adwear_ps-upload:/u alpine:3.20 \
     sh -c 'cp -a /x/app/config/. /c/ && cp -a /x/mails/. /m/ && cp -a /x/upload/. /u/ && chown -R 33:33 /c /m /u'
   rm -rf ~/restore ~/restore-db       # holds customer data and .env
   ```
   `ps-var` is not backed up: it only holds caches, logs and the supplier feed downloads, which the next
   sync fetches again. Anda's feed answers only the old server's IP: ask Anda to allow the new one.
6. **Release:** `/opt/adwear/release.sh "$(sed -n 's/^APP_IMAGE=//p' .env)"` runs every post-step
   (config sync, migrations, mail layouts, cache, .htaccess, robots.txt, crontab). Then
   `docker compose up -d caddy`; the TLS certificate comes on the first request once DNS points here.
7. **Off-site backup:** the restored `.env` may still name the old Storage Box, but its SSH key lived in
   `~/.ssh` on the lost server. Redo the § 10 setup with a new key; if the Hetzner account was lost, that
   means a new box, a new `BORG_REPO`, `repo-create` and a new key export to Bitwarden. Until then, empty
   `BORG_REPO` in `.env` so `backup.sh` makes the local dump without failing.
8. **Verify:** run `./backup.sh` once (the first dump on the new box), then `diagnose.sh`. Until the first
   night it still shows the sync markers (`logs/.ok-*`, not backed up) as missing; everything else must be
   green. Then the home page, a category, a product page with its photo and the back-office login.

**Drill 2026-12-02** (from the 2026-12-02 copy into an isolated local stack, no internet): unpack host 0 s,
MySQL start 21 s, DB load 60 s, img volume 13 min 52 s (24 GB, 1.25M files), the other volumes 21 s,
app image 1 min 41 s, release steps 41 s; home, category, product + photo, robots.txt and the back-office
login all 200. About 18 minutes of machine time. On a real rebuild, add the VPS setup and uploading 24 GB
from home (at 50 Mbit/s upload ~1 h, at 10 Mbit/s ~5 h). Repeat the drill every quarter.

---

## Day-to-day

| You want to… | Do this |
|---|---|
| Ship core/fork changes | merge `develop` → `production`, push. CI builds + deploys. |
| Ship a module change | push to the module repo's `main`. |
| Ship a theme change | push the theme repo's `main`. |
| Roll back the app | `/opt/adwear/release.sh rollback` — back to the previous release (kept on disk, no pull), with all post-deploy steps. Run it again to return. Older: `release.sh list`, then `release.sh ghcr.io/adwear-sk/prestashop:<sha>`. Never just edit `APP_IMAGE` + `compose up`: that skips .htaccess, robots.txt, translations and the cache clear. Run as `deploy`, not root. A rollback does not undo applied `deploy/sql` migrations or the newer crontab and host scripts. |
| Roll back a module | in the module repo `git revert <sha>` (or a range) and push `main`: the deploy rsyncs the tree as pushed, so the old files are back in one run. Don't force-push. `ps_module.version` stays at the newer number (PrestaShop never downgrades) — harmless, the next bump just goes past it; but anything an `upgrade/` script changed in the DB (config, hooks, tabs, tables) stays and must be undone by hand. |
| See what is live | `/opt/adwear/release.sh list` (newest last); `.env` pins `APP_IMAGE` to the exact `:<sha>`. |
| See logs | `docker compose logs -f app` |
| Restore DB | `gunzip < backups/db-<stamp>.sql.gz \| docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot "$MYSQL_DATABASE"'` (the password stays inside the container; see [RUNBOOK.md § Data loss](RUNBOOK.md#data-loss) first) |

## Notes & gotchas
- **OPcache validation is off** for speed, so module/theme deploys **restart the `app` container** to pick up new code — the module workflows already do this.
- **Never deploy `develop` directly.** The `production` branch is the safety gate.
- **`.env` on the VPS holds all secrets** and is never committed. Keep it owned by `deploy`, mode `600`, like the dumps in `backups/`.
- The custom theme repo doesn't exist yet — create it when you duplicate
  Classic (`themes/adwear`), give it the same 3 secrets, and a workflow that
  runs `cd _dev && npm ci && npm run build` then rsyncs to
  `/opt/adwear/custom/themes/adwear`.
