---
name: adwear-ship-plan
description: >
  Survey committed-but-unpushed and uncommitted work across the main repo, the adwear theme and every custom
  module repo, then produce an ordered bulk-push plan with paste-ready commands and post-deploy steps.
  Trigger: "what's queued", "what's unpushed", "ship it", "push in bulk", "prepare the deploy".
allowed-tools: Bash, Read
produces: Per-repo queue summary + ordered ship plan (commands for the user; nothing is pushed by this skill)
---

# Ship plan

Pushing **is** deploying: main `production` → CI image `:<sha>` → `/opt/adwear/release.sh <image>:<sha>` on the VPS
(pins the image in `.env`, recreates `app`, runs `deploy/sql` migrations, crontab and every post-recreate step);
module/theme `main` → rsync + `app` restart (the pinned image stays). This skill never pushes — the user decides.

## 1. Survey

`.ai/skills/adwear-ship-plan/ship-status.sh` (pass a worktree root to survey `~/AdwearPresta-wtN`).
Prints only repos with unpushed commits or a dirty tree. Uncommitted changes are **not shippable** — call them out.
Worktree branches (`wt/<name>`) must be merged into `production` / `main` before they ship; list them separately.

**Smoke + e2e gate:** run `bin/smoke.sh http://localhost:8001` (main checkout, every repo at what will ship). It
checks home, a category, a product, the cart and the BO login for their content, read-only. Then run `bin/e2e.sh`
(Bash `timeout: 600000`; ~2½ min warm, ~4 min after a theme change): the money-path suite on a sealed-off copy
(`tests/e2e/README.md`). Red in either (e2e exit 1 or 2) → the plan is `Blocked` with the failing lines (`FAIL …`
and the spec names), and no push commands are handed out.

## 2. Classify what each queued commit needs on prod

Read each unpushed diff (`git -C <repo> show --stat <sha>`) and flag:

| Signal in diff | Post-deploy need |
|----------------|------------------|
| new `deploy/sql/*.sql` | runs automatically in the main deploy — check it was run-twice tested |
| `deploy/docker-compose.yml` | **not** synced by CI — user edits the VPS copy by hand, then the main deploy (or a re-release, §5) applies it |
| `Caddyfile`, `caddy/` | **not** synced, and `release.sh` never touches caddy — edit in place, then `docker compose up -d --no-deps --no-build caddy` (`deploy/README.md`) |
| `deploy/release.sh`, `migrate.sh`, host scripts, `crontab` | synced by the main deploy before `release.sh` runs — no extra step |
| module `$this->version` bump / new `upgrade/` file | none if the repo's `deploy.yml` runs `release.sh module <name>` (it upgrades); else `prestashop:module upgrade <name> --env=prod` **after** that module's deploy |
| module CSS/JS changed | none with `release.sh module` (it clears CCC + Smarty); else `Media::clearCache()` + `Tools::clearSmartyCache()` |
| brand-new module repo | full rollout via `adwear-module-release` (secrets, mount dir, compose, install) |
| theme `translations/*.xlf` | none: the theme deploy runs `release.sh theme` (drops the translation catalogue) |
| hooks / module positions | check the migration or BO step is included |

## 3. Order

1. Main repo `production` (compose/infra/migrations other repos depend on) — wait for the run to finish.
2. Modules, **up to ~5 at once**. Repos whose `deploy.yml` ends in `release.sh module` queue on the box's shared
   lock. Their rsync still lands outside the lock, and a big batch can wait past the lock timeout, so push the next
   batch when these are green. A repo without that step still deploys **alone** (parallel restarts die with exit 143).
3. Theme last (its CCC bundles pick up module CSS changes).
4. Post-deploy steps from §2, then read-only verification (curl key pages, grep the live CCC css for a new class).

## 4. Output

```
Smoke:    OK (bin/smoke.sh http://localhost:8001) | FAILED: <failing lines>
E2E:      OK (bin/e2e.sh, <n> passed, <secs>) | FAILED: <FAIL stages / failing specs>
Queued:   <repo>: <n> commits — <one-line themes>
Blocked:  <repo>: uncommitted / unmerged wt branch / untested migration
Plan:
  1. ! git -C /home/kciariot/AdwearPresta push origin production      → watch: gh run watch -R adwear-sk/PrestaShop
  2. ! git -C /home/kciariot/AdwearPresta/modules/<m> push origin main
  …
After:    <post-deploy commands, one per line, < 110 chars>
```

Use absolute paths in every `!` command (the shell's cwd may be a nested repo). When the user approves and runs
pushes, watch runs with `gh run watch` / `gh run list -R adwear-sk/<repo>` and report outcomes faithfully.
After a main deploy, confirm the release line: `ssh … '/opt/adwear/release.sh list | tail -n 2'` (read-only).

## 5. Release, re-release, rollback (main app only)

All run as `deploy` (never root — the crontab would install for root) via
`! ssh -i ~/.ssh/adwear-deploy deploy@178.105.70.62 '<cmd>'`. Claude can't run them; hand the user the command.

| Need | Command on the VPS |
|------|--------------------|
| What is live / history | `/opt/adwear/release.sh list` (newest last; `.env` `APP_IMAGE` = live `:<sha>`) |
| Bad main deploy | `/opt/adwear/release.sh rollback` — previous image, kept on disk, no pull; run again to return |
| Older release | `release.sh ghcr.io/adwear-sk/prestashop:<sha>` (pulls from GHCR if pruned locally) |
| Apply a hand-edited compose file without a new image | `cd /opt/adwear && ./release.sh "$(sed -n "s/^APP_IMAGE=//p" .env)"` (re-releases the live image) |

- **Never** edit `APP_IMAGE` + `docker compose up -d app` by hand, or a bare `compose up`: it skips `.htaccess`
  (product/category 404s), robots.txt, translations, mails and the cache clear.
- A rollback reverts the app image only — applied `deploy/sql` migrations, the crontab and host scripts stay at the
  newer version. If a migration is the problem, ship a new forward migration.
- Module/theme deploys end in `release.sh module <name>` / `release.sh theme` (logged in `logs/module-releases.log`,
  not a rollback target); roll those back by pushing a revert commit to their `main`. All deploys share one lock,
  so several pushes at once queue on the box; `release.sh module` needs a main deploy from 2026-12-03 or later.
