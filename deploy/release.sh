#!/bin/sh
# Puts an app image live on the VPS and runs every step a fresh app container needs.
# The deploy workflow and rollbacks both go through here, so a rollback can never
# skip the post-steps (.htaccess, robots.txt, translations, mails, cache, crontab).
#
#   release.sh <image>      deploy that image, e.g. ghcr.io/adwear-sk/prestashop:<sha>,
#                           then probe front + BO login + integrity.sh
#   release.sh rollback     go back to the image released before the current one
#                           (a second rollback returns to where you started; for an
#                           older image pass it explicitly: `release.sh list`)
#   release.sh list         show the release history (newest last)
#   release.sh module <name> [lock-file]
#                           post-steps of a module deploy, after its files were
#                           rsynced: restart app, clear caches, run the module's
#                           pending upgrade, clear Smarty/CCC, probe front + BO
#                           login + integrity.sh; holds lock-file (a cron's flock) throughout
#   release.sh theme        post-steps of a theme deploy: translations, Smarty, CCC
#
# The image is pinned in .env as APP_IMAGE, so a later `docker compose up` keeps it.
# logs/releases.log records each image release; the current and previous images stay
# on disk so a rollback needs no registry pull. Older ones are removed. Module and
# theme deploys go to logs/module-releases.log (releases.log feeds rollback).
#
# ADWEAR_ROOT, ADWEAR_APP (compose service), ADWEAR_ENV and DOMAIN default to the
# VPS; override them (plus COMPOSE_FILE) to rehearse `module`/`theme` locally.
#
# Every release runs detached from the SSH session that started it, logging to
# logs/runs/<utc>-<args>-<pid>.log; the caller only streams that log and gets its
# exit code. A dropped connection or a cancelled CI run therefore never cuts a
# release off half-way (see the detach block below).
set -eu
self=$(readlink -f "$0")
cd "${ADWEAR_ROOT:-/opt/adwear}"
APP=${ADWEAR_APP:-app}
SF_ENV=${ADWEAR_ENV:-prod}
DOMAIN=${DOMAIN:-https://www.adwear.sk}

LOG=logs/releases.log
MODULE_LOG=logs/module-releases.log
# As root, `crontab` below would install the schedule for root and every cron would run twice.
[ "$(id -u)" != 0 ] || { echo "release.sh: run it as the deploy user, not root" >&2; exit 1; }
mkdir -p logs

# Detach. The SSH session that runs this script (a CI deploy, or you) can drop at
# any time: GitHub's runners lose idle connections after a few minutes, and a run
# can be cancelled. sshd then closes our stdout, and the next line we print kills
# us with SIGPIPE. On 2026-12-04 a queued malfini_api deploy died that way right
# after restarting app, before its cache clear, upgrade and probe. So the real
# run is a child in its own session with output to logs/runs/ and no tie to the
# connection; this process only streams its log and returns its exit code. If
# the connection drops, only the streaming dies and the release completes: check
# logs/runs/ and logs/module-releases.log. `list` and usage errors stay inline.
if [ -z "${RELEASE_DETACHED:-}" ]; then
  case "${1:-}" in
    ""|-*|list) ;;
    *)
      mkdir -p logs/runs
      find logs/runs -type f -mtime +30 -delete 2>/dev/null || true
      run=logs/runs/$(date -u +%Y%m%dT%H%M%SZ)-$(printf '%s' "$*" | tr -c 'A-Za-z0-9_.-' '_' | cut -c1-60)-$$
      : > "$run.log"
      # The child writes its pid first and its exit code last; setsid detaches it
      # from the session (its pid leads a new process group: `kill -- -<pid>`
      # stops the whole run), </dev/null from the connection's stdin. The child
      # repeats the cd above, so pass the root as an absolute path.
      export ADWEAR_ROOT="$(pwd -P)"
      RELEASE_DETACHED=1 setsid sh -c 'echo $$ > "$0.pid"; sh "$@"; echo $? > "$0.rc"' \
        "$run" "$self" "$@" < /dev/null >> "$run.log" 2>&1 &
      starter=$!
      until [ -s "$run.pid" ]; do
        kill -0 "$starter" 2>/dev/null || [ -s "$run.pid" ] \
          || { echo "release.sh: the detached run did not start (see $run.log)" >&2; exit 1; }
        sleep 0.2
      done
      pid=$(cat "$run.pid")
      echo "release.sh: running detached, log: $run.log"
      # Streams the log until the child exits. Probes, cache warm-ups and the
      # sitemap step can print nothing for minutes, and a quiet connection is the
      # one an idle timeout drops, so every quiet minute gets a line of its own.
      tail -n +1 -f --pid="$pid" "$run.log" &
      streamer=$!
      size=$(wc -c < "$run.log") quiet=0
      while [ ! -e "$run.rc" ] && kill -0 "$pid" 2>/dev/null; do
        sleep 5
        now=$(wc -c < "$run.log")
        if [ "$now" != "$size" ]; then
          size=$now quiet=0
        else
          quiet=$((quiet + 5))
          [ $((quiet % 60)) != 0 ] || echo "release.sh: still running, no output for $((quiet / 60)) min"
        fi
      done
      wait "$streamer" || true
      rc=$(cat "$run.rc" 2>/dev/null || true)
      case $rc in
        ''|*[!0-9]*) echo "release.sh: the detached run ended without an exit code (killed?); see $run.log" >&2; exit 1 ;;
      esac
      exit "$rc"
      ;;
  esac
fi

# Waits for the lock on fd $1 for up to $2 minutes. A plain `flock -w` is silent
# for the whole wait, and a silent SSH session is the one an idle timeout drops;
# a line every minute keeps it busy and shows the run is alive.
wait_lock() {
  fd=$1 cap=$2 what=$3 waited=0
  until flock -w 60 "$fd"; do
    waited=$((waited + 1))
    [ "$waited" -lt "$cap" ] || return 1
    echo "release.sh: still waiting for $what ($waited/$cap min)"
  done
}

# One release at a time across the main deploy, module and theme deploys and a manual
# rollback: each CI concurrency group covers only its own repo, and module deploys
# restarting app at the same time killed each other (2026-10-16/18). Wait, don't fail:
# module/theme runs up to an hour (a bulk push queues them; their jobs time out at
# 150 min, sized for a cron lock + this wait), the image path 15 min (deploy-prod.yml's
# ssh step allows 40).
if [ "${1:-}" = module ] && [ -n "${3:-}" ]; then
  # A cron's lock (e.g. /tmp/malfini-prices.lock) is held for the whole run: the
  # restart would kill that cron mid-run, and the upgrade must not overlap it. The
  # crons use flock -n, so they skip while we hold it. Taken before release.lock so
  # a long price sync never blocks other deploys.
  exec 8>"$3"
  if ! flock -n 8; then
    echo "release.sh: $3 is held (its cron is running), waiting (up to 60 min)"
    wait_lock 8 60 "$3" || { echo "release.sh: $3 still held after 60 min; re-run the deploy later" >&2; exit 1; }
  fi
fi
case "${1:-}" in module|theme) lock_wait=60 ;; *) lock_wait=15 ;; esac
exec 9>logs/release.lock
if ! flock -n 9; then
  echo "release.sh: another release is running, waiting (up to $lock_wait min)"
  wait_lock 9 "$lock_wait" logs/release.lock || { echo "release.sh: gave up waiting for logs/release.lock" >&2; exit 1; }
fi

app() { docker compose exec -T -u www-data "$APP" "$@"; }

# Clears every kernel cache (front, admin, admin-api, webservice, class index) and
# warms the admin one. Live requests keep writing var/cache/<env> during the clear,
# so a plain `rm -rf var/cache/*` failed with "Directory not empty" (red module
# deploys 2026-11-20 and 2026-12-03, upgrades skipped). Moving each entry aside is
# atomic: new requests start a fresh dir and nothing writes into the moved one,
# which is then deleted. Leftovers of an interrupted run are swept too; failing to
# delete them is not fatal. cache:clear runs via CLI with unlimited memory so the
# first web hit doesn't cold-build the heavy admin cache under PHP's memory_limit.
clear_caches() {
  app sh -c 'set -e; stamp=$(date +%s)-$$
    for d in var/cache/*; do
      case $d in *.old-*) continue ;; esac
      if [ -e "$d" ]; then mv "$d" "$d.old-$stamp"; fi
    done
    rm -rf var/cache/*.old-* || echo "WARNING: moved-aside cache not fully deleted (swept next time)"'
  app php -d memory_limit=-1 bin/console cache:clear --env="$SF_ENV"
}

# Smarty and the theme's combined CCC bundles: PrestaShop rebuilds those only when
# the file list changes, so changed module/theme CSS would keep the old bundle.
clear_front_caches() {
  app php -r "require '/var/www/html/config/config.inc.php'; Tools::clearSmartyCache(); Media::clearCache();"
}

# The admin folder has an unguessable name (ADMIN_FOLDER secret, never in this
# public repo); ask the container for the one whose index.php defines it.
admin_dir() {
  docker compose exec -T "$APP" sh -c '
    for d in /var/www/html/admin*/; do
      if grep -q _PS_ADMIN_DIR_ "$d/index.php" 2>/dev/null; then basename "$d"; exit 0; fi
    done; exit 1' | tr -d '\r\n'
}

# Front and BO login must answer 200: the BO boots its own kernel and container, so
# it can 500 while the front is fine. Retried while the restarted workers warm up.
probe() {
  bo=$(admin_dir)
  [ -n "$bo" ] || { echo "probe: admin folder not found" >&2; return 1; }
  for what in front bo; do
    # Never print the admin folder name (or the URL holding it): it would land in
    # the public CI log.
    if [ "$what" = bo ]; then path="$bo/login" label="BO login"; else path="" label="front page"; fi
    tries=0
    until [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 60 "$DOMAIN/$path")" = 200 ]; do
      tries=$((tries + 1))
      [ "$tries" -lt 6 ] || { echo "probe: $label is not 200" >&2; return 1; }
      sleep 5
    done
  done
  echo "probe: front page and BO login answer 200"
  # Damage that leaves both at 200 (integrity.sh): on 2026-12-04 the BO died right
  # after login and every deploy that day stayed green.
  # "Could not check" (exit 2) only warns: a deploy must not go red for that alone.
  rc=0
  integrity=$(bash "$(dirname "$self")/integrity.sh" 2>&1) || rc=$?
  case $rc in
    0) echo "probe: integrity checks pass" ;;
    1)
      printf '%s\n' "$integrity" >&2
      echo "probe: integrity check failed (deploy/RUNBOOK.md § Integrity alert)" >&2
      return 1
      ;;
    *) echo "WARNING: integrity check did not run: $integrity" ;;
  esac
}

case "${1:-}" in
  module)
    name=${2:-}
    case $name in ''|*[!a-z0-9_]*) echo "usage: release.sh module <name> [lock-file]" >&2; exit 2 ;; esac
    app test -d "modules/$name" || { echo "module: modules/$name not found in the app container" >&2; exit 1; }
    # Drops Apache workers pinned to an old compiled container.
    docker compose restart "$APP"
    clear_caches
    # Runs pending upgrade/upgrade-*.php scripts (a no-op when current); copying the
    # files never does. A module not installed yet (first rollout) is skipped.
    # Exit 3 = not installed; anything else (MySQL down, fatal) fails the deploy.
    installed=0
    app php -r "require '/var/www/html/config/config.inc.php'; exit(Module::isInstalled('$name') ? 0 : 3);" || installed=$?
    case $installed in
      0)
        app php -d memory_limit=-1 bin/console prestashop:module upgrade "$name" --env="$SF_ENV"
        # An upgrade can register hooks, tabs or services: rebuild on top of it.
        clear_caches
        ;;
      3) echo "module: $name is not installed, upgrade skipped" ;;
      *) echo "module: could not ask PrestaShop whether $name is installed" >&2; exit 1 ;;
    esac
    clear_front_caches
    probe
    echo "$(date -u +%FT%TZ) module $name" >> "$MODULE_LOG"
    echo "released: module $name"
    exit 0
    ;;
  theme)
    # Prod never rebuilds the front translation catalogue on its own, so changed
    # translations/*.xlf would stay invisible. Moved aside first, as in clear_caches.
    # Templates need no Symfony cache:clear.
    app sh -c 'set -e; d=var/cache/$1/translations
      if [ -e "$d" ]; then mv "$d" "$d.old-$$"; rm -rf "$d.old-$$" || true; fi' sh "$SF_ENV"
    clear_front_caches
    probe
    echo "$(date -u +%FT%TZ) theme" >> "$MODULE_LOG"
    echo "released: theme"
    exit 0
    ;;
esac

running_image() {
  docker inspect --format '{{.Config.Image}}' "$(docker compose ps -a -q app)" 2>/dev/null || true
}

# The image that is supposed to be live: the .env pin, else the app container's image.
# Read from .env so a rollback still knows what to leave when the app container has
# crashed or a failed `up` removed it.
current_image() {
  pinned=$(sed -n 's/^APP_IMAGE=//p' .env | tail -n 1)
  if [ -n "$pinned" ]; then echo "$pinned"; else running_image; fi
}

case "${1:-}" in
  list)
    cat "$LOG" 2>/dev/null || echo "no releases recorded yet"
    exit 0
    ;;
  rollback)
    current=$(current_image)
    # Newest logged image that differs from the one running now.
    image=$(awk '{print $2}' "$LOG" 2>/dev/null | grep -vxF "$current" | tail -n 1 || true)
    [ -n "$image" ] || { echo "rollback: no earlier release in $LOG" >&2; exit 1; }
    echo "rollback: $current -> $image"
    ;;
  ""|-*)
    echo "usage: release.sh <image> | rollback | list | module <name> [lock-file] | theme" >&2
    exit 2
    ;;
  *)
    image=$1
    ;;
esac

# The first release under this script records what was running before it, so the
# image deployed before the pinning is still a rollback target.
if [ ! -s "$LOG" ] && [ -n "$(running_image)" ]; then
  echo "$(date -u +%FT%TZ) $(running_image) (before release.sh)" >> "$LOG"
fi

docker image inspect "$image" >/dev/null 2>&1 || docker pull "$image"
if grep -q '^APP_IMAGE=' .env; then
  sed -i "s|^APP_IMAGE=.*|APP_IMAGE=$image|" .env
else
  # Never glue the pin onto a last line that has no newline (it would corrupt that secret).
  [ -z "$(tail -c 1 .env)" ] || echo >> .env
  echo "APP_IMAGE=$image" >> .env
fi
docker compose up -d --force-recreate app
echo "$(date -u +%FT%TZ) $image" >> "$LOG"

# app/config is the ps-config volume (it holds parameters.php), so it hides the
# image's config files and upstream changes to them never reached prod. Sync
# them in from the image's copy before anything boots the kernel; the copy has
# no parameters.php/.yml, so those stay. Images built before 2026-11-12 have
# no copy: warn instead of failing, so rolling back to one still works.
if docker compose exec -T app test -d /usr/local/share/adwear-app-config; then
  docker compose exec -T -u www-data app cp -a /usr/local/share/adwear-app-config/. app/config/
else
  echo "WARNING: this image has no app/config copy; app/config left as it was"
fi

# Keep the current and the previous image, drop the rest (~4 GB each).
keep=$(awk '{print $2}' "$LOG" | tac | awk '!seen[$0]++' | head -n 2)
repo=${image%:*}
docker images --format '{{.Repository}}:{{.Tag}}' "$repo" | while read -r ref; do
  echo "$keep" | grep -qxF "$ref" || docker rmi "$ref" >/dev/null 2>&1 || true
done
docker image prune -f >/dev/null

# Symfony XLF translation packs live in translations/<locale>, which
# is in the ephemeral container layer (no named volume), so a recreate
# wipes them. Without them the BO translation API 400s and the
# "Modify translations" page just renders "undefined". Re-fetch any
# locale whose catalogue is missing. Runs BEFORE the cache clear
# below because installSfLanguagePack() calls Tools::clearSf2Cache().
docker compose exec -T -u www-data app php -r "require '/var/www/html/config/config.inc.php'; foreach (Language::getLanguages(false) as \$l) { \$loc = \$l['locale']; if (!\$loc || is_dir(_PS_ROOT_DIR_ . '/translations/' . \$loc)) { continue; } \$e = []; if (Language::downloadLanguagePack(\$l['iso_code'], _PS_VERSION_, \$e)) { Language::installSfLanguagePack(\$loc, \$e); } echo 'translations ' . \$loc . ': ' . (\$e ? implode('; ', \$e) : 'restored') . PHP_EOL; }"
# Data changes (settings, translations, address formats) ship as
# deploy/sql/*.sql; each runs once. Before the cache clear so cached
# translations and config pick them up. A failing file fails the deploy.
chmod +x /opt/adwear/migrate.sh
/opt/adwear/migrate.sh
# MySQL server settings: the whole budget lives here, re-applied on every
# deploy. Set as root because migrate.sh runs as the shop user, and with
# SET PERSIST because every value is dynamic and needs no MySQL restart:
# a restart under traffic can compile a container with no modules in it.
# The box has 3.8 GB RAM shared with 24 mod_php workers and the crons, and
# mysqld was already 768 MB into swap at the 128 MB defaults (2026-11-14,
# found-mysql). --force applies the rest if one statement fails.
docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot --force' <<'SQL' || echo "WARNING: some MySQL settings were not applied"
-- 3 days of binlogs (default 30): no replica, and at the default they took
-- 21 GB of the disk in the 2026-11-04 outage.
SET PERSIST binlog_expire_logs_seconds = 259200;
-- Smaller binlogs on disk; the payload stays readable by mysqlbinlog.
SET PERSIST binlog_transaction_compression = ON;
-- Abort any SELECT running over 2 minutes, so a burst of expensive
-- faceted-filter counts cannot hold every connection for hours (2026-11-10).
SET PERSIST max_execution_time = 120000;
-- 512 MB holds the whole live DB once the tracking tables are pruned
-- (~300 MB; 673 MB before); the 128 MB default read ~10 GB a day from disk.
-- Kept below 768 MB because 24 busy workers (~87 MB each) plus the crons
-- would leave too little RAM; raise it only if swap stays flat. Resized
-- online in 128 MB chunks.
SET PERSIST innodb_buffer_pool_size = 536870912;
-- 512 MB redo (default 100 MB) absorbs the nightly import bursts.
SET PERSIST innodb_redo_log_capacity = 536870912;
-- One in-memory temp table may take 1 GB by default; only 51 ever spilled
-- to disk, so 256 MB costs nothing and removes a per-query RAM surprise.
SET PERSIST temptable_max_ram = 268435456;
-- 24 Apache workers + crons + backup + healthcheck + CLI; 151 let a burst
-- exhaust connections on 2026-10-03 before the worker cap existed.
SET PERSIST max_connections = 80;
-- Reuse threads instead of creating one per request (65k created at 9).
SET PERSIST thread_cache_size = 32;
-- Slow log at 2 s, at a fixed path (the default name carries the container
-- hostname, which changes on every recreate). mysql-weekly.sh rotates it.
SET PERSIST slow_query_log_file = '/var/lib/mysql/slow.log';
SET PERSIST long_query_time = 2;
SET PERSIST log_slow_admin_statements = ON;
SET PERSIST slow_query_log = ON;
SQL
# The mail layouts (mails/themes) are git-managed but sit in the mails
# volume, so sync them in from the image. Must run BEFORE the cache
# clear: cache:clear warms the prod Twig cache, which never
# revalidates (no auto_reload), so layouts copied in afterwards are
# ignored by the generator below. Non-fatal like the generation.
docker compose exec -T -u www-data app cp -a /usr/local/share/adwear-mail-themes/. mails/themes/ || echo "WARNING: mail layout sync failed"
# PrestaShop's web kernels run in prod; clear ALL kernel caches and
# warm the (heavy) prod admin cache via CLI with unlimited memory so
# the first web hit doesn't cold-build under PHP's memory_limit.
clear_caches
# Module templates (modules/*/mails/sk) live in the ephemeral
# container layer, so a recreate wipes them and those mails fall back
# to English. --overwrite regenerates everything so layout changes
# (e.g. the footer) reach already-generated templates. Non-fatal:
# stale mails beat skipping the .htaccess and crontab steps below.
docker compose exec -T -u www-data app php -d memory_limit=-1 bin/console prestashop:mail:generate modern sk --overwrite --env=prod || echo "WARNING: mail template generation failed"
# Friendly URLs need the PS-generated .htaccess; it lives in the
# ephemeral container layer, so regenerate it after every recreate.
docker compose exec -T -u www-data app php -r "require '/var/www/html/config/config.inc.php'; Tools::generateHtaccess();"
# robots.txt is in the same ephemeral layer, and without it crawlers
# walk every facet combination (?q=), each one a row in the
# ps_layered_filter_block cache. Core's default rules block ?q= and
# &q=. Non-fatal: the crontab step below must still run.
docker compose exec -T -u www-data app php -r "require '/var/www/html/config/config.inc.php'; exit(Tools::generateRobotsFile(true) ? 0 : 1);" || echo "WARNING: robots.txt generation failed"
# scp does not preserve the exec bit, and the crons call these
# scripts directly.
chmod +x /opt/adwear/prune-logs.sh /opt/adwear/prune-visitors.sh /opt/adwear/prune-history.sh /opt/adwear/prune-personal.sh /opt/adwear/healthcheck.sh /opt/adwear/backup.sh /opt/adwear/mysql-weekly.sh /opt/adwear/diagnose.sh /opt/adwear/sitemap.sh /opt/adwear/integrity.sh
# The XML sitemap is in the same ephemeral layer. sitemap.sh rebuilds it and
# then robots.txt again, now with its Sitemap: line. Non-fatal: without it the
# shop still works, robots.txt from the step above stays, and healthcheck.sh
# flags the stale logs/.ok-sitemap.
flock -w 120 /tmp/sitemap.lock /opt/adwear/sitemap.sh >> logs/cron-sitemap.log 2>&1 || echo "WARNING: sitemap generation failed or its lock was held for 2 min (see logs/cron-sitemap.log)"
# Install the git-managed cron schedule (deploy/crontab).
crontab /opt/adwear/crontab

probe
echo "released: $image"
