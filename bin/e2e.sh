#!/usr/bin/env bash
#
# End-to-end gate on a throwaway, hermetic copy of the shop (tests/e2e/).
#
#   bin/e2e.sh [checkout]
#
# checkout = the tree under test (default: the one this script lives in; main
# passes nothing and tests what it is about to push). The stack mounts it
# read-only with a fresh copy of the shared local DB, its own maildev and no
# internet, so test orders never reach the shared DB, other sessions' mail or
# prod. Stage 0 is bin/smoke.sh against the copy.
#
# Exit 0 = green, 1 = a stage failed, 2 = usage or the stack did not start.
# E2E_KEEP=1 leaves the stack running for debugging (remove it with
# `docker compose -p adwear-e2e down -v`). Local dev tooling (tracked despite
# the /bin/ ignore; stripped from the prod image).

set -uo pipefail

SOURCE_DB=${E2E_SOURCE_DB:-adwearpresta-mysql-1}   # shared local mysql (read-only dump)
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE=(docker compose -p adwear-e2e -f "$ROOT/tests/e2e/docker-compose.yml")

usage() { echo "usage: $0 [checkout]" >&2; exit 2; }
[ $# -le 1 ] || usage
CHECKOUT="$(cd "${1:-$ROOT}" 2>/dev/null && pwd)" || usage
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
down_stack() {
  E2E_DB_PASSWORD=- E2E_DUMP_DIR=/- E2E_CHECKOUT=/- E2E_SHARED=/- \
    "${COMPOSE[@]}" down -v --remove-orphans >/dev/null 2>&1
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
[ -z "$stray" ] || abort preflight "untracked override files (not shipped): $(tr "\n" " " <<<"$stray")"
orders_before=$(shared_orders) || abort preflight "shared DB $SOURCE_DB not reachable"
repos_before=$(repos_state)
lap; ok preflight "$LAP"

# --- stack -----------------------------------------------------------------
mkdir -p "$TMP/initdb"
docker exec "$SOURCE_DB" sh -c 'exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --quick \
  --routines --triggers --no-tablespaces --set-gtid-purged=OFF --databases prestashop 2>/dev/null' \
  | gzip -1 > "$TMP/initdb/01-prestashop.sql.gz" || abort dump "mysqldump from $SOURCE_DB failed"
cp "$ROOT/tests/e2e/stack/rewrite.sql" "$TMP/initdb/02-rewrite.sql"
chmod -R a+rX "$TMP/initdb"
lap; ok dump "$LAP $(du -h "$TMP/initdb/01-prestashop.sql.gz" | cut -f1)"

# The copy must accept the credentials the checkout's parameters.php uses.
E2E_DB_PASSWORD=$(sed -n "s/^ *'database_password' => '\(.*\)',$/\1/p" "$CHECKOUT/app/config/parameters.php")
export E2E_DB_PASSWORD E2E_DUMP_DIR="$TMP/initdb" E2E_CHECKOUT="$CHECKOUT" E2E_SHARED="$SHARED"
down_stack   # leftovers of a killed or kept run
"${COMPOSE[@]}" up -d --wait --quiet-pull >"$TMP/up.log" 2>&1 \
  || { tail -5 "$TMP/up.log"; abort stack "docker compose up failed"; }
lap; ok stack "$LAP"

"${COMPOSE[@]}" exec -T -u www-data app php bin/console cache:warmup --no-optional-warmers >"$TMP/warm.log" 2>&1 \
  || { tail -5 "$TMP/warm.log"; abort warmup "cache:warmup failed"; }
lap; ok warmup "$LAP"

# --- stage 0: smoke --------------------------------------------------------
admin=''
for d in "$CHECKOUT"/admin*/; do
  grep -q _PS_ADMIN_DIR_ "$d/index.php" 2>/dev/null && { admin=$(basename "$d"); break; }
done
# The harness's own smoke.sh (the checkout under test may predate it), run on the network.
"${COMPOSE[@]}" cp "$ROOT/bin/smoke.sh" app:/tmp/smoke.sh >/dev/null 2>&1 || abort smoke "copying smoke.sh failed"
if "${COMPOSE[@]}" exec -T app bash /tmp/smoke.sh http://e2e-app "$admin" | sed 's/^/  /'; then
  lap; ok smoke "$LAP"
else
  lap; fail smoke "$LAP"
fi

# --- afterwards ------------------------------------------------------------
[ "$(shared_orders)" = "$orders_before" ] || fail tripwire "shared DB orders changed: $orders_before -> $(shared_orders) (or another session ordered meanwhile)"
[ "$(repos_state)" = "$repos_before" ] || fail tripwire "a repo working tree changed during the run"

echo "total $((SECONDS - T0))s"
if [ $FAILED = 0 ]; then
  echo "e2e OK"
else
  echo "e2e FAILED: do not push; fix and re-run"
fi
exit $FAILED
