#!/usr/bin/env bash
#
# End-to-end gate on a throwaway, hermetic copy of the shop (tests/e2e/).
#
#   bin/e2e.sh [checkout] [-- <playwright test args>]
#
# checkout = the tree under test (default: the one this script lives in; main
# passes nothing and tests what it is about to push). The stack mounts it
# read-only with a fresh copy of the shared local DB, its own maildev and no
# internet, so test orders never reach the shared DB, other sessions' mail or
# prod. Stage 0 is bin/smoke.sh against the copy, then the Playwright specs in
# tests/e2e/specs (args after -- go to `playwright test`, e.g. -- -g checkout).
#
# Exit 0 = green, 1 = smoke/specs/tripwire red, 2 = run aborted (usage, preflight,
# deps, theme, dump, stack, migrate, warmup). Both 1 and 2 are red.
# Report: tests/e2e/playwright-report + test-results (local only, owner-readable:
# failure traces/screenshots show the admin folder and the clone's customer data).
# E2E_KEEP=1 leaves the stack running for debugging (remove it with
# `docker compose -p adwear-e2e down -v`). E2E_ALLOW_STRAY=1 runs despite
# untracked override files, for authoring only: such a run never ends green.
# Local dev tooling (tracked despite the /bin/ ignore; stripped from the prod image).

set -uo pipefail

SOURCE_DB=${E2E_SOURCE_DB:-adwearpresta-mysql-1}   # shared local mysql (read-only dump)
# The schema dumped into the copy. A worktree on its own copy DB can test state the shared
# DB doesn't have yet (e.g. a module enabled only there): E2E_SOURCE_SCHEMA=prestashop_wt2.
SOURCE_SCHEMA=${E2E_SOURCE_SCHEMA:-prestashop}
case $SOURCE_SCHEMA in prestashop|prestashop_wt[0-9]) ;; *) echo "E2E_SOURCE_SCHEMA must be prestashop or prestashop_wtN" >&2; exit 2 ;; esac
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE=(docker compose -p adwear-e2e -f "$ROOT/tests/e2e/docker-compose.yml")

usage() { echo "usage: $0 [checkout] [-- <playwright test args>]" >&2; exit 2; }
target=''
if [ $# -gt 0 ] && [ "$1" != -- ]; then target=$1; shift; fi
if [ $# -gt 0 ]; then [ "$1" = -- ] || usage; shift; fi
PW_ARGS=("$@")
CHECKOUT="$(cd "${target:-$ROOT}" 2>/dev/null && pwd)" || usage
[ -f "$CHECKOUT/app/config/parameters.php" ] || { echo "no app/config/parameters.php in $CHECKOUT" >&2; exit 2; }
# img/upload/download live in the main checkout; worktrees bind-mount them from there.
gcd=$(git -C "$CHECKOUT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) \
  || { echo "$CHECKOUT is not a git checkout" >&2; exit 2; }
SHARED="$(cd "$gcd/.." && pwd)"

FAILED=0
T0=$SECONDS
stage_t=$SECONDS
ok()    { printf 'ok    %-13s %s\n' "$1" "$2"; }
fail()  { printf 'FAIL  %-13s %s\n' "$1" "$2"; FAILED=1; }
lap()   { LAP="$((SECONDS - stage_t))s"; stage_t=$SECONDS; }   # sets LAP; no subshell, or the reset is lost
abort() { fail "$1" "$2"; echo "e2e FAILED: do not push; fix and re-run"; exit 2; }

# Shared DB order count: a tripwire that the run wrote nothing there.
shared_orders() {
  docker exec "$SOURCE_DB" sh -c 'mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -N -e "SELECT CONCAT(COUNT(*), \"/\", IFNULL(MAX(id_order), 0)) FROM prestashop.ps_orders" 2>/dev/null'
}

# Working-tree state of the checkout and every nested repo (theme, modules).
repos_state() {
  local r
  for r in "$CHECKOUT" "$CHECKOUT"/themes/*/ "$CHECKOUT"/modules/*/; do
    [ -e "$r/.git" ] || continue
    echo "== $r"; git -C "$r" status --porcelain 2>/dev/null
  done
}

# down needs no real values, but compose refuses to parse the file without them.
down_stack() {   # --profile test: also a runner left by a killed specs stage
  E2E_DB_PASSWORD=- E2E_DB_NAME=- E2E_DUMP_DIR=/- E2E_CHECKOUT=/- E2E_SHARED=/- E2E_THEME_ASSETS=/- \
    "${COMPOSE[@]}" --profile test down -v --remove-orphans >/dev/null 2>&1
}

# One run at a time: the project name is fixed, so a second run would tear the first one down.
WORK="${XDG_RUNTIME_DIR:-$HOME/.cache}/adwear-e2e"
mkdir -p "$WORK" && chmod 700 "$WORK"
exec 9>"$WORK/lock"
flock -n 9 || { echo "another bin/e2e.sh run is active" >&2; exit 2; }
# The dump holds customer data: a fixed place, swept at start (a killed run leaves
# it behind), under a 0700 parent; only the inner initdb dir is readable for mysql.
TMP="$WORK/run"
rm -rf "$TMP" && mkdir "$TMP"
# shellcheck disable=SC2329  # invoked by the EXIT trap
cleanup() {
  if [ "${E2E_KEEP:-0}" = 1 ]; then
    echo "stack kept: docker compose -p adwear-e2e down -v"
  else
    down_stack
  fi
  rm -rf "$TMP"
}
trap cleanup EXIT

echo "e2e $CHECKOUT"

# --- preflight -------------------------------------------------------------
# Ignored, untracked override files change behaviour without being shipped.
stray=$(git -C "$CHECKOUT" ls-files --others override/ | grep -v '/index\.php$')
if [ -n "$stray" ]; then
  msg="untracked override files (not shipped): $(tr "\n" " " <<<"$stray")"
  [ "${E2E_ALLOW_STRAY:-0}" = 1 ] || abort preflight "$msg"
  fail preflight "$msg (E2E_ALLOW_STRAY=1: running anyway, result stays red)"
fi
orders_before=$(shared_orders) || abort preflight "shared DB $SOURCE_DB not reachable"
repos_before=$(repos_state)
lap; [ -n "$stray" ] || ok preflight "$LAP"

# Runner dependencies, installed online (the stack has no internet) and only
# when the lockfile changed. The Playwright image matches @playwright/test.
E2E_DIR="$ROOT/tests/e2e"
PW_IMAGE=$(sed -n 's/^ *image: \(mcr.microsoft.com\/playwright:[^ ]*\).*/\1/p' "$E2E_DIR/docker-compose.yml")
lock_sum=$(sha256sum "$E2E_DIR/package-lock.json" | cut -d' ' -f1)
if [ "$(cat "$E2E_DIR/node_modules/.lock-sum" 2>/dev/null)" != "$lock_sum" ]; then
  docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$E2E_DIR:/e2e" -w /e2e "$PW_IMAGE" \
    npm ci --no-audit --no-fund >"$TMP/npm.log" 2>&1 || { tail -5 "$TMP/npm.log"; abort deps "npm ci failed"; }
  echo "$lock_sum" > "$E2E_DIR/node_modules/.lock-sum"
fi
lap; ok deps "$LAP"

# --- theme: built from the checkout's source, as the theme's CI does ---------
# Built assets in a checkout are whatever someone last built; prod gets a fresh
# `npm ci && npm run build` on .nvmrc's Node. Built outside the checkout and
# reused until the source changes.
THEME="$CHECKOUT/themes/adwear"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/adwear-e2e"
node_image="node:$(cat "$THEME/.nvmrc" 2>/dev/null | tr -d 'v \n')-bookworm-slim"
# Tracked + untracked-not-ignored files that exist (a deleted, uncommitted file is skipped).
theme_files() {
  (cd "$THEME" && git ls-files -z --cached --others --exclude-standard \
    | while IFS= read -r -d '' f; do [ -f "$f" ] && printf '%s\0' "$f"; done)
}
theme_sum=$(cd "$THEME" && theme_files | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)
if [ "$(cat "$CACHE/theme/.src-sum" 2>/dev/null)" != "$theme_sum" ]; then
  mkdir -p "$CACHE/theme" "$CACHE/theme-node_modules"
  # Tracked files (templates, static assets) + the source; node_modules kept across builds.
  find "$CACHE/theme" -mindepth 1 -maxdepth 1 ! -name node_modules -exec rm -rf {} +
  (cd "$THEME" && theme_files | tar --null -T - -cf -) | tar -xf - -C "$CACHE/theme" \
    || abort theme "copying the theme source failed"
  docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -e npm_config_update_notifier=false \
    -v "$CACHE/theme:/theme" -v "$CACHE/theme-node_modules:/theme/node_modules" -w /theme "$node_image" \
    sh -c 'npm ci --no-audit --no-fund && npm run build' >"$TMP/theme.log" 2>&1 \
    || { tail -15 "$TMP/theme.log"; abort theme "theme build failed ($node_image)"; }
  mkdir -p "$CACHE/theme/assets/cache"
  echo "$theme_sum" > "$CACHE/theme/.src-sum"
  lap; ok theme "$LAP built"
else
  lap; ok theme "$LAP unchanged since the last build"
fi

# --- stack -----------------------------------------------------------------
mkdir -p "$TMP/initdb"
docker exec "$SOURCE_DB" sh -c 'exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --quick \
  --routines --triggers --no-tablespaces --set-gtid-purged=OFF "$1" 2>/dev/null' sh "$SOURCE_SCHEMA" \
  | gzip -1 > "$TMP/initdb/01-prestashop.sql.gz" || abort dump "mysqldump from $SOURCE_DB failed"
cp "$ROOT/tests/e2e/stack/rewrite.sql" "$TMP/initdb/02-rewrite.sql"
chmod -R a+rX "$TMP/initdb"
lap; ok dump "$LAP $(du -h "$TMP/initdb/01-prestashop.sql.gz" | cut -f1)"

# The copy must accept the credentials and DB name the checkout's parameters.php
# uses (a worktree may point at its own copy DB, e.g. prestashop_wt1).
param() { sed -n "s/^ *'database_$1' => '\(.*\)',$/\1/p" "$CHECKOUT/app/config/parameters.php"; }
E2E_DB_PASSWORD=$(param password)
E2E_DB_NAME=$(param name)
[ -n "$E2E_DB_NAME" ] || abort stack "no database_name in parameters.php"
export E2E_DB_PASSWORD E2E_DB_NAME E2E_DUMP_DIR="$TMP/initdb" E2E_CHECKOUT="$CHECKOUT" E2E_SHARED="$SHARED" \
  E2E_THEME_ASSETS="$CACHE/theme/assets"
down_stack   # leftovers of a killed or kept run
"${COMPOSE[@]}" up -d --wait --quiet-pull >"$TMP/up.log" 2>&1 \
  || { tail -5 "$TMP/up.log"; abort stack "docker compose up failed"; }
lap; ok stack "$LAP"

"${COMPOSE[@]}" exec -T -u www-data app php bin/console cache:warmup --no-optional-warmers >"$TMP/warm.log" 2>&1 \
  || { tail -5 "$TMP/warm.log"; abort warmup "cache:warmup failed"; }
lap; ok warmup "$LAP"

# --- what a deploy would do: pending deploy/sql migrations, then module upgrades
# (as deploy/migrate.sh + the post-deploy `prestashop:module upgrade` runs), so
# the copy matches prod after this push, not the shared DB as it is.
# shellcheck disable=SC2016  # $MYSQL_ROOT_PASSWORD expands inside the container
db_copy() {
  "${COMPOSE[@]}" exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot --default-character-set=utf8mb4 "$@" "$MYSQL_DATABASE"' sh "$@"
}
echo "CREATE TABLE IF NOT EXISTS adwear_migration (name VARCHAR(191) PRIMARY KEY, applied_at DATETIME NOT NULL)" | db_copy \
  || abort migrate "adwear_migration table"
applied=$(echo "SELECT name FROM adwear_migration" | db_copy -N) || abort migrate "reading adwear_migration"
migrated=()
# Files the source DB already recorded are skipped: some early ones are not re-runnable
# (2026-10-09-company-fields.sql ADDs a column). Byte order, like a C-locale shell.
mapfile -t sql_files < <(printf '%s\n' "$CHECKOUT"/deploy/sql/*.sql | LC_ALL=C sort)
for f in "${sql_files[@]}"; do
  [ -e "$f" ] || continue
  name=$(basename "$f")
  grep -qxF "$name" <<<"$applied" && continue
  { cat "$f"; echo; echo "INSERT INTO adwear_migration (name, applied_at) VALUES ('$name', NOW());"; } | db_copy >"$TMP/migrate.log" 2>&1 \
    || { tail -3 "$TMP/migrate.log"; abort migrate "$name failed"; }
  migrated+=("$name")
done
pending=$("${COMPOSE[@]}" exec -T -u www-data app php /e2e/pending-upgrades.php 2>"$TMP/upgrades.log") \
  || { tail -3 "$TMP/upgrades.log"; "${COMPOSE[@]}" exec -T app tail -3 var/logs/php.log; abort migrate "listing module upgrades failed"; }
upgrades=$(sed -n 's/^upgrade //p' <<<"$pending")
missing=$(sed -n 's/^missing //p' <<<"$pending")
[ -z "$missing" ] || fail migrate "custom modules not installed (prod needs a manual install): ${missing//$'\n'/ }"
for m in $upgrades; do
  "${COMPOSE[@]}" exec -T -u www-data app php bin/console prestashop:module upgrade "$m" >"$TMP/upgrade.log" 2>&1 \
    || { tail -3 "$TMP/upgrade.log"; "${COMPOSE[@]}" exec -T app tail -3 var/logs/php.log; abort migrate "module upgrade $m failed"; }
done
lap; ok migrate "$LAP ${#migrated[@]} sql, upgraded: ${upgrades//$'\n'/ }"

# --- stage 0: smoke --------------------------------------------------------
admin=''
for d in "$CHECKOUT"/admin*/; do
  grep -q _PS_ADMIN_DIR_ "$d/index.php" 2>/dev/null && { admin=$(basename "$d"); break; }
done
# The harness's own smoke.sh (the checkout under test may predate it), run on the network.
"${COMPOSE[@]}" cp "$ROOT/bin/smoke.sh" app:/tmp/smoke.sh >/dev/null 2>&1 || abort smoke "copying smoke.sh failed"
smoke_ok=0
if "${COMPOSE[@]}" exec -T app bash /tmp/smoke.sh http://e2e-app "$admin" | sed 's/^/  /'; then
  smoke_ok=1; lap; ok smoke "$LAP"
else
  lap; fail smoke "$LAP"
fi

# --- specs -----------------------------------------------------------------
if [ $smoke_ok = 1 ]; then
  # Per-run SuperAdmin in the copy only; the password lives in this process's env.
  E2E_EMPLOYEE_EMAIL="e2e-$(date +%s)@adwear.test"
  E2E_EMPLOYEE_PASSWORD="$(head -c 18 /dev/urandom | base64 | tr -d '/+=')Aa1!"
  E2E_UID=$(id -u) E2E_GID=$(id -g)
  export E2E_ADMIN_DIR="$admin" E2E_EMPLOYEE_EMAIL E2E_EMPLOYEE_PASSWORD E2E_UID E2E_GID
  "${COMPOSE[@]}" exec -T -u www-data -e E2E_EMPLOYEE_EMAIL -e E2E_EMPLOYEE_PASSWORD app php /e2e/employee.php \
    >"$TMP/employee.log" 2>&1 || { tail -3 "$TMP/employee.log"; abort employee "creating the test employee failed"; }
  # With adwear_bo2fa installed the BO login asks for a TOTP code: enrol the test
  # employee with a per-run secret, which boLogin() turns into codes.
  E2E_BO2FA_SECRET=""
  if "${COMPOSE[@]}" exec -T -u www-data app php bin/console list adwear:bo2fa >/dev/null 2>&1; then
    E2E_BO2FA_SECRET="$(head -c 20 /dev/urandom | base32 | tr -d '=')"
    export E2E_BO2FA_SECRET
    "${COMPOSE[@]}" exec -T -u www-data -e E2E_BO2FA_SECRET app php bin/console adwear:bo2fa:enrol "$E2E_EMPLOYEE_EMAIL" \
      --secret-env=E2E_BO2FA_SECRET >>"$TMP/employee.log" 2>&1 \
      || { tail -3 "$TMP/employee.log"; abort employee "enrolling the test employee in adwear_bo2fa failed"; }
  fi
  export E2E_BO2FA_SECRET
  rm -rf "$E2E_DIR/test-results" "$E2E_DIR/playwright-report" "$E2E_DIR/.state"
  pw_ok=0
  if "${COMPOSE[@]}" run --rm -T runner npx playwright test ${PW_ARGS[@]+"${PW_ARGS[@]}"} 2>&1 \
    | sed '/^ *Container adwear-e2e-runner-run/d; s/^/  /'; then
    pw_ok=1
  fi
  chmod -R go-rwx "$E2E_DIR/test-results" "$E2E_DIR/playwright-report" 2>/dev/null
  lap
  if [ $pw_ok = 1 ]; then ok specs "$LAP"; else fail specs "$LAP report: tests/e2e/playwright-report"; fi
else
  fail specs "skipped: smoke is red"
fi

# --- afterwards ------------------------------------------------------------
[ "$(shared_orders)" = "$orders_before" ] || fail tripwire "shared DB orders changed: $orders_before -> $(shared_orders) (or another session ordered meanwhile)"
[ "$(repos_state)" = "$repos_before" ] || fail tripwire "a repo working tree changed during the run"

echo "total $((SECONDS - T0))s"
if [ $FAILED = 0 ] && [ "$SOURCE_SCHEMA" != prestashop ]; then
  echo "e2e OK on $SOURCE_SCHEMA: NOT a ship gate (the shared DB was not tested)"
elif [ $FAILED = 0 ]; then
  echo "e2e OK"
else
  echo "e2e FAILED: do not push; fix and re-run"
fi
exit $FAILED
