---
name: adwear-dep-reaudit
description: >
  Composer-audit prod vs an upstream release tag: what it fixes, what stays open, reachability on this shop.
  Trigger: "re-audit", "composer audit is red", "does the new release fix the advisories".
argument-hint: "[release tag, e.g. 9.2.3 — default: newest 9.2.x tag]"
allowed-tools: Bash, Read, Write, Grep, Glob
produces: .ai/work/<who>/<itemId>/audit-<tag>.json + a reachability write-up; board step note with the verdict
needs: [adwear-task-board]
subagent: optional
---

# Dependency re-audit

Read-only: nothing here changes composer files, the DB or prod. A lock change or a release merge is a separate
step for main (memory note `ps-core-upgrade-procedure`; [ship rules](../../WORKFLOW.md#8-ship-only-on-explicit-request);
version policy: upstream release tags only, no unreleased core).

`<who>` = `main` or the assignee (`wt1`), `O` = `/home/kciariot/AdwearPresta/.ai/work/<who>/<itemId>` (gitignored),
`W` = the checkout you work in, `DC` = `docker compose -f $W/docker-compose.worktree.yml` (main: plain `docker compose`).

## 1. What changed upstream

```bash
git ls-remote --tags https://github.com/PrestaShop/PrestaShop.git 'refs/tags/9.2.*' | grep -v '\^{}'
gh release list -R PrestaShop/PrestaShop -L 5
gh pr list -R PrestaShop/PrestaShop --base 9.2.x --state all --search "symfony in:title" -L 5 \
  --json number,title,state,milestone -q '.[]|"\(.number) \(.state) \(.milestone.title) \(.title)"'
```

The PR list shows whether the next lock bump is already queued and for which milestone (no due date = no date).
`gh` here must name the upstream repo explicitly; our fork is `adwear-sk/PrestaShop`.

## 2. Audit both locks with today's advisory DB

```bash
mkdir -p $O/tag && cd $W && git fetch -q https://github.com/PrestaShop/PrestaShop.git refs/tags/<tag>:refs/tags/<tag>
git show <tag>:composer.lock > $O/tag/composer.lock; git show <tag>:composer.json > $O/tag/composer.json
C=$($DC ps -q prestashop-git); docker exec $C mkdir -p /tmp/reaudit
docker cp $O/tag/composer.lock $C:/tmp/reaudit/; docker cp $O/tag/composer.json $C:/tmp/reaudit/
docker exec -w /tmp/reaudit $C composer audit --locked --no-dev --format=json > $O/audit-<tag>.json
docker exec -w /var/www/html $C composer audit --locked --no-dev --format=json > $O/audit-prod.json
docker exec $C rm -rf /tmp/reaudit
```

`audit-prod.json` is only prod's lock if the checkout's `composer.lock` equals `production`'s
(`git diff production -- composer.lock` empty). Exit code 1 just means "advisories found".

## 3. Split: fixed by the tag / still open / fix available

```bash
cd $O && python3 - <<'E'
import json, urllib.request
# a clean audit writes "advisories": [] (a list), hence the `or {}`
p = json.load(open('audit-prod.json'))['advisories'] or {}; t = json.load(open('audit-<tag>.json'))['advisories'] or {}
ids = lambda a: {x['advisoryId'] for v in a.values() for x in v}
print('fixed by tag:', len(ids(p) - ids(t)), '| still open:', len(ids(t)), '| new in tag:', len(ids(t) - ids(p)))
lock = {x['name']: x['version'] for x in json.load(open('tag/composer.lock'))['packages']}
for name, v in sorted(t.items()):
    cur = lock[name].lstrip('v'); minor = '.'.join(cur.split('.')[:2])
    rel = json.load(urllib.request.urlopen(f'https://repo.packagist.org/p2/{name}.json'))['packages'][name]
    newest = next((r['version'] for r in rel if r['version'].lstrip('v').startswith(minor + '.')), '-')
    print(f"{name:34} lock {lock[name]:9} newest {newest:9} " + ', '.join(f"{x.get('severity')}:{x.get('cve') or x['advisoryId']}" for x in v))
    for x in v: print('    ', x['title'][:120])
E
```

"newest" = latest release on the locked minor. Same as the lock → no patch release yet; the package needs a
newer minor (constraint change) or nothing can be done. Advisory text missing from GitHub's DB is normal for
fresh CVEs: read the fix instead, e.g. `gh api repos/symfony/<pkg>/compare/v<lock>...v<newest> -q '.commits[]|.commit.message|split("\n")[0]'`
(`security #cve-…` lines) and the patch of the changed file.

## 4. Reachability, one row per advisory

Write down the advisory's **precondition** (which feature must be in use), then check this shop. Re-run the
checks; earlier verdicts go stale when config or modules change.

| Area | Check (from the main checkout unless noted) |
|------|------|
| HttpCache / ESI / signed fragments (UriSigner) | `grep -n "HttpCache" index.php admin-api/index.php`; `grep -rn "render_hinclude\|render_esi\|render_ssi\|UriSigner" src modules/*/ themes/adwear` ; `fragments`/`esi` in `app/config/config.yml` |
| Trusted proxy headers | `PS_TRUSTED_PROXIES` (deploy/docker-compose.yml), `setTrustedProxies` in `src/PrestaShopBundle/Http/RequestStackFactory.php` (which X-Forwarded-* are trusted), `header_up` lines in `deploy/Caddyfile` |
| Sessions, cache backends | `session.handler_id` in `app/config/config.yml` (`~` = native file sessions, which lock); cache adapters in `app/config/set_parameters.php` |
| Security bundle (remember-me, login links, switch_user, providers, stateless) | `app/config/{admin,admin-api,front}/security.yml`; `grep -rn "Security::login\|->login(\|switch_user\|login_link" src` |
| Admin API / serializer / PSR-7 bridge | `SELECT COUNT(*) FROM ps_api_client` (0 = nobody holds a token); `curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d '{}' http://<host>/admin-api/products` → 401 before the body is read |
| Symfony forms / validator / uploads | `grep -rn -- "->submit(" src` (Symfony Form, not PS legacy form classes); `grep -rn "Constraints\\\\Image\|Constraints\\\\File" src` (BO = employee only); FO uploads use legacy `$_FILES` |
| Mail (mailer, mime) | prod sends via Websupport SMTP (`PS_MAIL_METHOD` 2; the local DB is rewritten by `bin/pull-prod.sh`, read prod values only if it matters); bodies go through `TextPart` quoted-printable (`vendor/symfony/mime/Part/TextPart.php` `chooseEncoding`); header data: test `Validate::isEmail`, `isCustomerName`, `isName` with the advisory's payload in the worktree container (`php -r 'require "config/config.inc.php"; var_dump(Validate::isEmail("…"));'`); DKIM: `PS_MAIL_DKIM_ENABLE` |
| HttpClient, DomCrawler, ExpressionLanguage, ux-icons | `grep -rn "HttpClient\|DomCrawler\|ExpressionLanguage" src modules/adwear_* modules/ps_adwear* modules/malfini_api modules/category_migrator`; `ux_icons` in `app/config/admin/config.yml` |
| Smarty | `PS_SMARTY_CACHE` (output caching on/off); `grep -rn "html_options\|html_select_\|html_image" themes/adwear modules/adwear_* modules/ps_adwear*` and what each parameter is fed with |
| Composer-time / PDF / JWT | `composer why <pkg>` in the container; remote `src=` in `themes/adwear/pdf`; OAuth2 signer (RSA vs ECDSA) |

Verdict per row: **not reachable** (feature unused), **employee only** (BO login or API token needed),
**plausible** (feature in use, exploit path not ruled out), **reachable** (proven path). Anything plausible or
reachable on prod goes to the user with the options (merge the release now, lock-only bump = CORE CHANGE,
mitigation in config/Caddy). Never state "not reachable" without having run the row's check.

## 5. Record

- Write-up `$O/<step>-reachability-<date>.md`: counts (prod / tag / fixed / open), the table (area, advisories,
  precondition, this shop, verdict), prod-only advisories that the tag fixes, and **re-check triggers** (e.g. an
  API client created, HttpCache enabled, sessions moved off files, a module adding a Symfony upload path).
- Board: verdict + write-up path in the step note (`adwear-task-board`); a merge or lock change becomes a
  `NEEDS MAIN:` step. Secrets: none of this output contains any; never paste prod config values that are secrets.
