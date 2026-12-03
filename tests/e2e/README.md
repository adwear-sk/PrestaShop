# Adwear e2e gate

`bin/e2e.sh [checkout] [-- <playwright test args>]`: the money-path suite on a throwaway, sealed-off copy of
the shop. Main runs it before every push batch (WORKFLOW §8); red = no push.

## What a run does

| Stage | |
|---|---|
| preflight | refuses untracked override files (they change behaviour but never ship) |
| deps | `npm ci` for this folder, only when `package-lock.json` changed |
| theme | builds `themes/adwear` from the checkout's source like the theme CI (cached by source hash) |
| dump / stack | read-only dump of the shared local DB into its own mysql (tmpfs), own maildev, no internet; the checkout is mounted read-only |
| migrate | pending `deploy/sql` files + custom-module upgrades, as a deploy would |
| warmup | `cache:warmup` in the copy |
| smoke | `bin/smoke.sh` against the copy |
| specs | `specs/*.spec.ts`, after a per-run SuperAdmin is created in the copy (and enrolled in adwear_bo2fa with a per-run TOTP secret, `E2E_BO2FA_SECRET`, when that module is active) |
| tripwire | shared-DB orders and every repo's working tree unchanged |

Exit 0 green; 1 = smoke, specs or a tripwire red; 2 = the run aborted (usage, preflight, deps, theme build,
dump, stack, migrate, warmup). Both 1 and 2 are red: a failing `deploy/sql` file is exit 2, not a flake. One run
at a time on the machine (all checkouts): "another bin/e2e.sh run is active" = wait and re-run. A warm run takes
~2½ min, ~4 min after a theme change. Report: `playwright-report/` (local, owner-only: traces show the admin
folder and the clone's customer data).

## Writing specs

- Test data comes from `lib/global-setup.ts` (SQL against the copy): never hard-code product, carrier or state ids.
- Helpers: `lib/shop.ts` (product page, add to cart, cart lines), `lib/checkout.ts` (guest company checkout,
  order row, overflow), `lib/mail.ts` (this run's maildev), `lib/db.ts`, `boLogin` in `lib/fixtures.ts`
  (answers the 2FA code page; a code works once, so a second login within the same 30 s waits for the next one).
- One worker: specs share one shop and one mailbox; match mails by the test's own e-mail or `#<id_order> -`.
- `@mobile` in a title runs it in the phone project (WebKit, 390 px) instead of desktop.
- Run a subset: `bin/e2e.sh -- -g <name>`. `E2E_KEEP=1` leaves the stack up afterwards to inspect the copy
  (remove it with `docker compose -p adwear-e2e down -v`; the next run also does). `E2E_ALLOW_STRAY=1` runs
  despite untracked overrides, for authoring only (never green). `E2E_SOURCE_SCHEMA=prestashop_wtN` dumps a
  worktree's copy DB instead of the shared one, to test state the shared DB doesn't have yet (a module enabled
  only there); main's ship gate always runs on the shared DB.
- Gotchas: Adwear's bot filter treats `HeadlessChrome` as a bot (no cart): keep the device presets. With page JS
  off, Playwright's stability check can stall a click ~28 s: use `{ force: true }` there. The cookie banner hides
  itself from automation (`navigator.webdriver`), so specs never see it; `consent.spec.ts` overrides that.
  New specs only run through the checkout's own `bin/e2e.sh` (it reads `specs/` next to itself).
