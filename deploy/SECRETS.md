# Secrets and access — www.adwear.sk

Every credential and account the shop runs on: where it lives, who can read it, how to rotate it, how to get it
back if it is lost. **Names only.** Values live in Bitwarden (entry name in the *Bitwarden* column) and in the
places listed; never write a value, the back-office folder name or a feed URL with its key into this repo, which is
public.

Checked against the live setup on 2026-12-03 (GitHub API, the VPS `.env`, `ps_configuration`, `parameters.php`).
After adding or removing a secret, update its row here in the same commit.

Rotate when a value may have leaked (a commit, a log, a screenshot, a lost device, someone leaving), never just
to rotate: each rotation below has a blast radius. Log every rotation at the end of this file.

## Where copies end up

A value is only as private as the least protected place holding it:

| Copy | Holds | Protected by |
|---|---|---|
| VPS `/opt/adwear/.env` (+ `.env.bak-*`) | DB passwords, Canis FTP | file mode 600, `deploy` user; Docker group = root on the box |
| VPS `ps-config` volume, `parameters.php` | DB password, cookie keys, Symfony secret, API keys | app container; root on the box |
| VPS DB `ps_configuration` | SMTP password, Malfini login, Anda token, newsletter salt | MySQL; root on the box |
| VPS `backups/` (14 days of dumps) | everything in the DB | root on the box |
| Owner's PC `~/adwear-backups` (§ 10 of the README) | `.env`, `parameters.php`, DB dump: **everything above** | the PC login + BitLocker |
| Owner's PC local dev DB (`bin/pull-prod.sh`) | everything in `ps_configuration` | the PC login + BitLocker |
| GitHub Actions secrets | deploy key, BO folder name | GitHub account of the org owner |
| Bitwarden | all values + recovery codes | master password + 2FA |

So the PC (and anything running on it, including AI coding agents with the owner's SSH key) can read every
secret. Keep BitLocker on and the PC login strong.

## Accounts

The logins everything else hangs off. Losing one of these is the real doomsday case, so each needs 2FA **and** its
recovery codes stored outside the PC (Bitwarden + the sealed paper sheet, see *Break-glass*).

| Account | What it controls | Bitwarden | Recover if lost |
|---|---|---|---|
| GitHub (the org owner's account; org `adwear-sk` has 1 member, plan Free) | all code, CI secrets, the private image registry (ghcr) | `GitHub` | 2FA recovery codes; without them GitHub support can't restore 2FA. Org has no second owner. |
| Hetzner Cloud | the VPS, its console (root without SSH), snapshots; later the Storage Box | `Hetzner` | 2FA recovery code; Hetzner support with ID check |
| Websupport | the domain adwear.sk, DNS, all `@adwear.sk` mailboxes | `Websupport` | 2FA recovery codes; Websupport support with the company's documents |
| Mailboxes `obchod@`, `kontakt@`, `objednavky@`, `info@` (Websupport) | shop mail, password resets for the accounts above | `Mail <box>` | reset in the Websupport admin |
| Bitwarden | every value in this file | — (the master password is memorised) | Bitwarden **cannot** recover a lost master password: the sealed paper sheet is the only way back |
| Postmark (DMARC digests) | reports only | `Postmark` | reset by mail |
| Shop back office: 2 employees (SuperAdmin = owner, read-only *Prehľad*) | the shop | `Adwear BO` | the owner resets the other; the owner's own password: *Forgot password* (mail to the employee address) or a DB update from the VPS |
| Malfini B2B account | supplier API login | `Malfini` | Malfini account manager |
| Anda | supplier XML feed (token **and** an IP allowlist of the VPS) | `Anda` | ask Anda for a new token; a new server IP must be allowed by Anda too |
| Canis C1 / C3 FTP | supplier feeds | `Canis C1 FTP`, `Canis C3 FTP` | ask Canis |

## Secrets

| Name | Lives in | Read by | Bitwarden | Last set |
|---|---|---|---|---|
| `SSH_KEY` (private deploy key, comment `github-actions-adwear`) | GitHub secret in **all 15 repos**; public half in the VPS `~/.ssh/authorized_keys` | every deploy workflow; logs in as `deploy` = root on the box | `adwear-deploy key` | 2026-06-04 … 2026-11-29 (one key, copied per repo) |
| `SSH_HOST`, `SSH_USER` | GitHub secret in all 15 repos | deploy workflows | — (IP + `deploy`) | as above |
| `ADMIN_FOLDER` (back-office path) | GitHub secret in `PrestaShop` only; baked into the image | the image build | `Adwear BO` | 2026-11-17 |
| Owner's SSH key | the PC `~/.ssh`; public half in `authorized_keys` | the owner, scripts on the PC | private key not stored; the PC backup | — |
| ghcr pull token (PAT, `read:packages`) | VPS `~/.docker/config.json` (base64, not encrypted) | `docker compose pull` on the VPS | `GitHub ghcr PAT` | 2026-06-04, no expiry (checked 2026-12-19) |
| `DB_ROOT_PASSWD` | VPS `.env` → MySQL container env | MySQL, RUNBOOK commands (`$MYSQL_ROOT_PASSWORD`) | `Adwear DB` | at install |
| `DB_USER` / `DB_PASSWD` | VPS `.env` → app + MySQL env; `parameters.php` `database_password` | the shop | `Adwear DB` | at install |
| `secret`, `cookie_key`, `cookie_iv`, `new_cookie_key` | `parameters.php` | the shop (session cookies, tokens) | `Adwear parameters.php` | at install |
| `api_public_key`, `api_private_key` | `parameters.php` | PrestaShop's admin API (0 API clients configured) | `Adwear parameters.php` | at install |
| `PS_MAIL_USER` / `PS_MAIL_PASSWD` (SMTP = the `obchod@` mailbox) | DB `ps_configuration`, plain text | the shop's mailer; **anyone with a DB dump can read the order inbox** | `Mail obchod@` | 2026-10-07 |
| `MALFINI_USERNAME` / `MALFINI_PASSWORD` | DB `ps_configuration`, plain text | malfini_api syncs | `Malfini` | 2026-06-19 |
| `ADWEAR_ANDA_TOKEN` | DB `ps_configuration`, plain text | adwear_anda fetch | `Anda` | 2026-11-09 |
| `CANIS_C1_FTP_*`, `CANIS_C3_FTP_*` | VPS `.env` → app env | adwear_canis import | `Canis C1 FTP`, `Canis C3 FTP` | 2026-11-20 |
| `NW_SALT` | DB `ps_configuration` | newsletter unsubscribe/confirm tokens | — (regenerating it only voids old links) | 2026-06-19 |
| `BORG_PASSPHRASE` + `borg key export` | VPS `.env` + Bitwarden (both needed to restore) | backup.sh | `Adwear borg` | **not set up yet** (README § 10) |
| `ALERT_URL`, `HC_BACKUP_URL` | VPS `.env`; `ALERT_URL` also as an optional `PrestaShop` repo secret (base-image-check) | healthcheck.sh, backup.sh | `Adwear alerts` | **not set** (alerts post-launch) |

Not used: webservice keys (0), PrestaShop API clients (0), `PS_MAIL_DKIM_KEY`, mailer_* in `parameters.php`,
GitHub org secrets (Free plan can't share them with private repos), the upstream workflows' tokens
(`JARVIS_TOKEN`, `NIGHTLY_TOKEN`, `GC_*`, `ANTHROPIC_API_KEY`).

## How to rotate

Each: steps, what breaks meanwhile, how to check. Commands run as `deploy` in `/opt/adwear` unless they say
"on the PC". Never paste a value into a chat, an issue or a commit; `gh secret set NAME` with no value prompts for it.

A changed `.env` or `parameters.php` reaches the shop only through a re-release of the live image (it recreates the
container, clears every kernel's cache and puts `.htaccess`/`robots.txt` back). **Never** a bare
`docker compose up -d app` (RUNBOOK *Containers down*):
```bash
./release.sh "$(sed -n 's/^APP_IMAGE=//p' .env | tail -1)"     # called "re-release" below
```

### Deploy key (`SSH_KEY`), 15 repos
The old and new keys work side by side until the end, so no deploy fails meanwhile.
1. On the PC: `ssh-keygen -t ed25519 -f adwear-deploy-new -N "" -C github-actions-adwear`.
2. Append `adwear-deploy-new.pub` to the VPS `~/.ssh/authorized_keys` (keep the old line).
3. On the PC, set it in every repo that deploys:
   ```bash
   for r in $(gh repo list adwear-sk --limit 100 --json name -q '.[].name'); do
     gh api "repos/adwear-sk/$r/actions/secrets/SSH_KEY" >/dev/null 2>&1 &&
       gh secret set SSH_KEY -R "adwear-sk/$r" < adwear-deploy-new && echo "$r ok" || echo "$r skipped"; done
   ```
   Expect 15 `ok` (one per repo in § 5 of the README); look into every `skipped` that should have it.
4. Test the key itself, `ssh -i adwear-deploy-new deploy@<vps> true`, then re-run the last deploy of one module
   (`gh run rerun <id> -R adwear-sk/<repo>`); green.
5. Delete the old line from `authorized_keys`, store the new key in Bitwarden, `shred -u adwear-deploy-new*`.

A new server only changes `SSH_HOST`: same loop with `SSH_HOST`.

### Back-office folder (`ADMIN_FOLDER`)
The name must start with `admin` followed by a long random suffix: healthcheck.sh, diagnose.sh, release.sh and
bin/smoke.sh look for `admin*`, and diagnose.sh masks only names with that prefix.
Set it with `gh secret set ADMIN_FOLDER -R adwear-sk/PrestaShop`, then push `production` (or
`gh workflow run deploy-prod.yml -R adwear-sk/PrestaShop --ref production`). The BO moves to the new path when the
new image is live. If the old name leaked, afterwards delete what still holds it: the Actions build-record artifacts
(`*.dockerbuild`) and job summaries of older runs, and the GitHub Actions caches (as on 2026-11-17). Bookmarks to
the old path stop working, and `release.sh rollback` to an image from before the rotation brings the old name back.

### ghcr pull token
Create a new PAT (classic, `read:packages` only, with an expiry and a calendar reminder), then on the VPS
`docker login ghcr.io -u <github-user> --password-stdin` and paste it. Check: `docker compose pull app`. Revoke the
old PAT in GitHub. An expired PAT only breaks the **next** deploy (pull fails, the running image stays).

### Database passwords
Short outage (a minute). The app's password is in four places that must agree: the MySQL user, `.env`, the
mysql container's env (`migrate.sh` and `bin/pull-prod.sh` log in with it) and `parameters.php`.
```bash
docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot'   # then:
#   ALTER USER '<DB_USER>'@'%' IDENTIFIED BY '<new>';
# edit .env DB_PASSWD, then parameters.php database_password in the ps-config volume:
docker compose cp app:/var/www/html/app/config/parameters.php ~/parameters.php   # edit it, then:
docker compose cp ~/parameters.php app:/var/www/html/app/config/parameters.php && shred -u ~/parameters.php
docker compose exec app chown www-data:www-data app/config/parameters.php
docker compose up -d --no-deps mysql     # new env for the mysql container; wait until healthy
# then the re-release (top of this section)
```
Root: `ALTER USER 'root'@'%'` and `'root'@'localhost'` + `.env` `DB_ROOT_PASSWD`, then the same
`docker compose up -d --no-deps mysql` so the container env (RUNBOOK commands, the health check) matches.
After a MySQL restart check RUNBOOK *Sync stale* (the app may have compiled without modules).
Check: home page 200, `diagnose.sh` green.

### Cookie keys and Symfony `secret` (`parameters.php`)
Every visitor and employee is logged out and loses the cart, and cart-recovery links in mails already sent stop
working; passwords keep working (all are bcrypt). Only on suspicion of a leak.
Edit the values in `parameters.php` (copy out and back as under *Database passwords*). New values: hex only, a quote
or backslash breaks the file — `openssl rand -hex 32` for `secret` and `cookie_key`, `openssl rand -hex 16` for
`cookie_iv`; `new_cookie_key` is a Defuse key:
`docker compose exec app php -r 'require "vendor/autoload.php"; echo Defuse\Crypto\Key::createNewRandomKey()->saveToAsciiSafeString();'`.
Then the re-release.

### SMTP (`obchod@`)
Change the password in Websupport, then back office → *Advanced Parameters → E-mail* → SMTP password → **Save**
→ send a test mail (RUNBOOK *Shop mail failing*). Mail fails between the two steps; do them together.

### Malfini, Anda, Canis
Malfini: new password in the Malfini B2B portal, then the malfini_api module page. Anda: a new token from Anda, then
the adwear_anda module page. Canis: new FTP password from Canis, then `.env` `CANIS_*` and the re-release.
Check: the next sync's `.ok-*` marker (`diagnose.sh`).

### Owner's SSH key
Add the new public key to `authorized_keys`, test `ssh deploy@<vps> true` with it, remove the old line. Update the
key on the Storage Box too once it exists.

## Break-glass

If the owner can't act, or the PC is gone, access comes back from the **sealed paper sheet** (decided 2026-12-03):
the Bitwarden master password itself (the filled-in Bitwarden Emergency Kit) and its 2FA recovery code, in a sealed envelope at a trusted place
the co-owner knows. From Bitwarden everything else follows (GitHub, Hetzner, Websupport recovery codes, the values
above), and the README *Disaster recovery* section rebuilds the server.

Owner checklist (tick, never send values to anyone), redo yearly and after any change:
- [ ] Bitwarden holds an entry for every name in the *Bitwarden* columns above.
- [ ] 2FA on GitHub, Hetzner, Websupport, Bitwarden, and the mailboxes that reset them; recovery codes in Bitwarden.
- [ ] Sealed paper sheet made, at the trusted place; the co-owner knows where.
- [ ] ghcr PAT expiry known and in the calendar.
- [ ] BitLocker recovery key stored outside the PC.

## Rotation log

One row per rotation or leak check, newest last: date, secret name (never the value), why, and where it is
recorded. A check that rotated nothing gets a row too, with `—` as the secret.

| Date | Secret | Why | Ref |
|---|---|---|---|
| 2026-11-17 | `ADMIN_FOLDER` | old name was in public git history | board sec-secrets-s20 |
| 2026-11-19 | — | audit found no other exposed value | board sec-secrets-s10/s30 |
| 2026-12-03 | — | full inventory for this file; no value found exposed, so nothing rotated | board cicd-secrets-s10 |
