#!/usr/bin/env bash
#
# Weekly backup of www.adwear.sk to the owner's PC. Only reads from prod.
#
#   bin/backup-pull.sh ~/adwear-backups
#   ADWEAR_BACKUP_DIR=~/adwear-backups bin/backup-pull.sh
#
# Prefer a WSL path (~/…): img/ is ~1M small files, which are slow to write to /mnt/c (NTFS via drvfs).
# An external disk (/mnt/<drive>/…) works too.
#
# The target must hold the marker file .adwear-backup-target, so a mistyped path or an unplugged
# external disk (an empty /mnt/<drive> left on the WSL disk) never receives the backup. Once per target:
#   mkdir -p ~/adwear-backups && touch ~/adwear-backups/.adwear-backup-target
#
# Layout under the target:
#   <YYYY-MM-DD>/db.sql.gz       fresh full dump, checked for mysqldump's completion trailer
#   <YYYY-MM-DD>/host.tar.gz     /opt/adwear without backups/ and logs/ (.env, compose, Caddyfile, custom/)
#   <YYYY-MM-DD>/volumes.tar.gz  ps-config, ps-mails, ps-upload
#   <YYYY-MM-DD>/SHA256SUMS
#   img/, download/              mirrors of those volumes; after the first run only files changed on prod
#                                since the last run are copied. Files deleted on prod stay here.
#   last-ok                      date of the last complete run
#
# Keeps the newest 8 dated folders plus the first folder of every month.
# The target holds customer data and the prod secrets in .env: keep the PC's disk encrypted (BitLocker).
# The umask below protects nothing on an NTFS disk (drvfs stores no Linux permissions).
# Restore: deploy/README.md (fresh VPS) + RUNBOOK.md § Data loss; load db.sql.gz, untar the rest.
#
# Local dev tooling (tracked despite the /bin/ ignore; stripped from the prod image).

set -euo pipefail

PROD="${PROD_SSH:-deploy@178.105.70.62}"
PROD_DIR=/opt/adwear
DEST="${1:-${ADWEAR_BACKUP_DIR:-}}"
KEEP=8

die() { echo "error: $*" >&2; exit 1; }
log() { echo -e "\n* $*"; }
# Keepalives: a long tar stream over WSL networking can stall; give it ~2 min before ssh gives up.
prod() { ssh -o BatchMode=yes -o ServerAliveInterval=15 -o ServerAliveCountMax=8 "$PROD" "cd $PROD_DIR && $1"; }

[ -n "$DEST" ] || die "usage: $0 <target dir> (or set ADWEAR_BACKUP_DIR)"
[ -f "$DEST/.adwear-backup-target" ] || die "$DEST/.adwear-backup-target missing — wrong path or disk not plugged in? (first time: see the header)"
umask 077
exec 9>"$DEST/.lock"
flock -n 9 || die "another backup-pull is writing to $DEST"

free_gb=$(df -BG --output=avail "$DEST" | tail -1 | tr -dc 0-9)
[ -d "$DEST/img" ] || [ "$free_gb" -ge 30 ] || die "only ${free_gb} GB free on the target; the first run needs ~25 GB"
[ "$free_gb" -ge 2 ] || die "only ${free_gb} GB free on the target"
prod "true" || die "cannot ssh to $PROD"

DAY="$DEST/$(date +%F)"
TMP="$DAY.partial"
# Leftovers of broken runs hold customer data too.
find "$DEST" -mindepth 1 -maxdepth 1 -type d -name '????-??-??.partial' -exec rm -rf {} +
mkdir -p "$TMP"

# Stamp prod's clock before anything is read, so files written during this run are fetched next time.
started=$(prod "date +%s")

log "DB: full dump"
# The root password stays inside the mysql container.
prod "docker compose exec -T mysql sh -c 'MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" exec mysqldump \
    --single-transaction --quick --no-tablespaces -uroot \"\$MYSQL_DATABASE\"' | gzip" > "$TMP/db.sql.gz"
gzip -t "$TMP/db.sql.gz" || die "dump is not valid gzip"
zcat "$TMP/db.sql.gz" | tail -n 1 | grep -q -- '-- Dump completed' || die "dump is incomplete (no completion trailer)"
echo "  $(du -h "$TMP/db.sql.gz" | cut -f1)"

log "Host: /opt/adwear"
prod "tar -czf - --exclude=./backups --exclude=./logs ." > "$TMP/host.tar.gz"
[ "$(tar -tzf "$TMP/host.tar.gz" | grep -cx './.env')" = 1 ] || die "host archive has no .env"

log "Volumes: config, mails, upload"
prod "docker compose exec -T app tar -C /var/www/html -czf - app/config mails upload" > "$TMP/volumes.tar.gz"
tar -tzf "$TMP/volumes.tar.gz" > /dev/null || die "volumes archive is broken"

# Streams `find <args>` run in an app container directory into $DEST/<dir>. A file deleted or
# rewritten by a running import is skipped (it comes next week), not a failed backup: tar exits 1
# for "changed as we read it", --ignore-failed-read covers "Cannot stat".
stream() {
    local dir=$1; shift
    prod "docker compose exec -T app nice -n 19 sh -c 'cd /var/www/html/$dir && find $* -type f \
        | { tar --ignore-failed-read --warning=no-file-changed -cf - -T - || [ \$? -eq 1 ]; }'" \
        | tar -C "$DEST/$dir" -xf -
}

# Mirrors a directory of the app container into $DEST/<dir>. The first img copy goes in
# ~100 chunks (p/<d>/<d>), so a broken run resumes at the next chunk.
mirror() {
    local dir=$1 stamp="$DEST/.$1-since" chunks="$DEST/.$1-chunks"
    mkdir -p "$DEST/$dir"
    if [ -f "$stamp" ]; then
        log "$dir: files changed on prod since $(date -d "@$(cat "$stamp")" '+%F %T')"
        # ctime, not mtime: docker cp, cp -p and tar -x keep an old mtime but always set a new ctime.
        stream "$dir" ". -newerct @$(cat "$stamp")"
    else
        log "$dir: first full copy"
        mkdir -p "$chunks"
        # A resumed first copy keeps the start of the run that copied the first chunk.
        [ -f "$chunks/.started" ] || echo "$started" > "$chunks/.started"
        local list c try
        if [ "$dir" = img ]; then
            list=$(prod "docker compose exec -T app sh -c 'cd /var/www/html/img && ls -d p/[0-9]/[0-9]'" | tr -d '\r')
            [ -n "$list" ] || die "no img/p/<d>/<d> directories found on prod"
            for c in $list; do
                [ -f "$chunks/${c//\//_}" ] && continue
                echo "  $c"
                for try in 1 2 3; do
                    stream img "$c" && break
                    [ "$try" = 3 ] && die "chunk $c failed 3 times — rerun to resume from it"
                    echo "  $c broke off, retry $try"
                done
                touch "$chunks/${c//\//_}"
            done
            stream img ". ! -path \"./p/[0-9]/[0-9]/*\""
        else
            stream "$dir" .
        fi
        cp "$chunks/.started" "$stamp.next"
        rm -rf "$chunks"
    fi
    if [ -f "$stamp.next" ]; then mv "$stamp.next" "$stamp"; else echo "$started" > "$stamp"; fi
    echo "  $(find "$DEST/$dir" -type f | wc -l) files, $(du -sh "$DEST/$dir" | cut -f1)"
}
mirror img
mirror download

(cd "$TMP" && sha256sum ./*.gz > SHA256SUMS)
rm -rf "$DAY"
mv "$TMP" "$DAY"
date -Iseconds > "$DEST/last-ok"

log "Retention: newest $KEEP + first of each month"
mapfile -t days < <(find "$DEST" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{4}-[0-9]{2}-[0-9]{2}' -printf '%f\n' | sort)
declare -A first_of_month
for d in "${days[@]}"; do
    [ -n "${first_of_month[${d:0:7}]:-}" ] || first_of_month[${d:0:7}]=$d
done
for i in "${!days[@]}"; do
    d=${days[$i]}
    [ "$i" -ge $((${#days[@]} - KEEP)) ] && continue
    [ "${first_of_month[${d:0:7}]}" = "$d" ] && continue
    echo "  removing $d"
    rm -rf "${DEST:?}/$d"
done

log "Done: $DAY ($(du -sh "$DAY" | cut -f1)), mirrors img/ + download/"
