#!/usr/bin/env bash
# Retention prune for personal data the privacy policy promises to delete
# (legal-audit, owner decision 2026-12-18). Install on the VPS via deploy/crontab
# (the deploy workflow copies this file to /opt/adwear/).
#
#   contact messages   customer service threads NOT tied to an order (contact
#                      form, e-mail), with their messages and uploaded
#                      attachments: KEEP_CONTACT_DAYS after the last activity.
#                      Threads of an order stay; they follow the order's
#                      accounting and claim periods.
#   ps_mail            the log of sent e-mails (recipient, subject):
#                      KEEP_MAIL_DAYS.
#   ps_connections     visit records with the visitor's IP address, plus their
#                      sources and pages: KEEP_VISIT_DAYS. statsdata has been
#                      off since 2026-12-03, so the first run removes the old
#                      rows and later runs find nothing.
#   withdrawal notices adwear_withdrawal's stored notices (name, address,
#                      IBAN): KEEP_WITHDRAWAL_DAYS after they were received.
#
# The periods match the retention section the company is asked to add to the
# privacy policy (errata A4). Server and app logs are already kept 14 days
# (Caddy roll_keep_for, the var/logs find in crontab). Runs after the 03:15
# backup, so the nightly dump still holds whatever it removes.
#
# TIMEZONE: MySQL runs UTC but PHP writes local time into date_add/date_upd, so
# rows are kept 1-2 h longer than nominal (same as prune-logs.sh).
set -Eeuo pipefail

APP_DIR="/opt/adwear"

KEEP_CONTACT_DAYS="${KEEP_CONTACT_DAYS:-1095}"
KEEP_MAIL_DAYS="${KEEP_MAIL_DAYS:-365}"
KEEP_VISIT_DAYS="${KEEP_VISIT_DAYS:-14}"
KEEP_WITHDRAWAL_DAYS="${KEEP_WITHDRAWAL_DAYS:-1095}"

BATCH="${BATCH:-5000}"

trap 'echo "[$(date -u "+%F %T")] prune-personal FAILED at line $LINENO"' ERR

cd "$APP_DIR"
# shellcheck disable=SC1091
set -a; . ./.env; set +a

P="$DB_PREFIX"

sql() {
  docker compose exec -T mysql \
    mysql -N -B -u root -p"$DB_ROOT_PASSWD" "$DB_NAME" -e "$1" 2>/dev/null
}

has_table() {
  [ -n "$(sql "SHOW TABLES LIKE '$P$1';")" ]
}

THREAD_WHERE="IFNULL(t.id_order, 0) = 0 AND t.date_upd < DATE_SUB(NOW(), INTERVAL $KEEP_CONTACT_DAYS DAY)"
# Same rule without the alias: a single-table DELETE ... LIMIT takes no alias.
THREAD_WHERE_BARE="IFNULL(id_order, 0) = 0 AND date_upd < DATE_SUB(NOW(), INTERVAL $KEEP_CONTACT_DAYS DAY)"
MAIL_WHERE="date_add < DATE_SUB(NOW(), INTERVAL $KEEP_MAIL_DAYS DAY)"
VISIT_WHERE="date_add < DATE_SUB(NOW(), INTERVAL $KEEP_VISIT_DAYS DAY)"
NOTICE_WHERE="date_add < DATE_SUB(NOW(), INTERVAL $KEEP_WITHDRAWAL_DAYS DAY)"

has_notice=0
if has_table adwear_withdrawal_notice; then has_notice=1; fi

if [ "${1:-}" = "--dry-run" ]; then
  echo "[$(date -u '+%F %T')] DRY RUN"
  echo "  contact threads: $(sql "SELECT COUNT(*) FROM \`${P}customer_thread\` t WHERE $THREAD_WHERE;") would go" \
       "(with $(sql "SELECT COUNT(*) FROM \`${P}customer_message\` m JOIN \`${P}customer_thread\` t USING (id_customer_thread) WHERE $THREAD_WHERE;") messages)"
  echo "  ${P}mail: $(sql "SELECT COUNT(*) FROM \`${P}mail\` WHERE $MAIL_WHERE;") would go"
  echo "  ${P}connections: $(sql "SELECT COUNT(*) FROM \`${P}connections\` WHERE $VISIT_WHERE;") would go"
  if [ "$has_notice" -eq 1 ]; then
    echo "  withdrawal notices: $(sql "SELECT COUNT(*) FROM \`${P}adwear_withdrawal_notice\` WHERE $NOTICE_WHERE;") would go"
  fi
  exit 0
fi

# Plain batched deletes; each table is small after the first run.
batched_delete() {
  local table="$1" where="$2" total=0 n
  while :; do
    n="$(sql "DELETE FROM \`$table\` WHERE $where LIMIT $BATCH; SELECT ROW_COUNT();")"
    n="${n:-0}"
    total=$((total + n))
    [ "$n" -lt "$BATCH" ] && break
  done
  echo "$total"
}

# Contact threads: attachments first (file names come from the rows), then
# messages, then the threads. Core stores attachments in upload/ under a random
# name; anything that is not a plain file name is skipped. Children go through a
# join on a LIMITed derived table (MySQL refuses LIMIT inside IN), parents after.
sql "SELECT m.file_name FROM \`${P}customer_message\` m JOIN \`${P}customer_thread\` t USING (id_customer_thread) WHERE $THREAD_WHERE AND m.file_name <> '';" |
  while IFS= read -r f; do
    # docker exec passes argv without a shell; only path tricks need blocking.
    case "$f" in
      ''|.|..|*/*) echo "  skipped attachment name: $f"; continue ;;
    esac
    docker compose exec -T -u www-data app rm -f "upload/$f" </dev/null
  done
# One connection per batch: pick the ids into a temporary table, delete the
# children of exactly those ids, then the ids themselves.
batched_parent_delete() {
  local parent="$1" key="$2" where="$3" total=0 n
  shift 3
  local children=("$@") stmt
  while :; do
    stmt="CREATE TEMPORARY TABLE ids (id INT UNSIGNED PRIMARY KEY) SELECT $key AS id FROM \`$parent\` WHERE $where LIMIT $BATCH;"
    for c in "${children[@]}"; do
      stmt="$stmt DELETE c FROM \`$c\` c JOIN ids ON ids.id = c.$key;"
    done
    stmt="$stmt DELETE p FROM \`$parent\` p JOIN ids ON ids.id = p.$key; SELECT ROW_COUNT();"
    n="$(sql "$stmt")"
    n="${n:-0}"
    total=$((total + n))
    [ "$n" -lt "$BATCH" ] && break
  done
  echo "$total"
}

threads="$(batched_parent_delete "${P}customer_thread" id_customer_thread "$THREAD_WHERE_BARE" "${P}customer_message")"

mails="$(batched_delete "${P}mail" "$MAIL_WHERE")"

# Visits: sources and pages hang off the connection id.
visits="$(batched_parent_delete "${P}connections" id_connections "$VISIT_WHERE" "${P}connections_source" "${P}connections_page")"

notices=0
if [ "$has_notice" -eq 1 ]; then
  notices="$(batched_delete "${P}adwear_withdrawal_notice" "$NOTICE_WHERE")"
fi

# healthcheck/diagnose read this marker: a run that keeps failing never touches it.
touch "$APP_DIR/logs/.ok-prune-personal"
echo "[$(date -u '+%F %T')] personal data pruned: contact threads -$threads (keep ${KEEP_CONTACT_DAYS}d)," \
     "${P}mail -$mails (keep ${KEEP_MAIL_DAYS}d), ${P}connections -$visits (keep ${KEEP_VISIT_DAYS}d)," \
     "withdrawal notices -$notices (keep ${KEEP_WITHDRAWAL_DAYS}d)"
