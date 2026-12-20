#!/usr/bin/env bash
# Shop integrity check, shared by healthcheck.sh (every 5 min) and release.sh (after
# every deploy). Finds damage that leaves the front page and the BO login at 200:
#
#   - a ps_tab / ps_category / ps_cms_category row that is its own parent. On
#     2026-12-04 tools/foreignkeyGenerator/foreign.php ran on prod (requested by
#     an exposure probe) and did that to the root rows: Tab::recursiveTab looped
#     and every BO page after login died out of memory, while every deploy probe
#     stayed green. The root category must keep id_parent 0, or the category tree
#     silently stops rebuilding.
#   - unnamed foreign keys (MySQL names them <table>_ibfk_N). Stock PrestaShop has
#     none; that run added 138, and the one on ps_cart_product.id_product_attribute
#     refused every product without combinations in the cart (fixed 2026-12-19,
#     ops-bo-tab-loop). Named ones (Doctrine's FK_<hash> in a module) are not counted.
#   - a single-column id_<table> primary key without AUTO_INCREMENT (the same run
#     stripped it from 9): PrestaShop then inserts id 0 and the next row fails.
#   - debug mode on (_PS_MODE_DEV_): on 2026-12-04 the 500 page's "enable debug
#     mode" button rewrote config/defines.inc.php. Images since 2026-12-19 ship it
#     read-only, but other code could still replace it or add defines_custom.inc.php.
#     Checked only for ADWEAR_ENV=prod.
#
# ADWEAR_ROOT, ADWEAR_APP, ADWEAR_MYSQL (compose services) and ADWEAR_ENV default to the VPS.
# Prints one line per problem; exit 0 = clean, 1 = problems, 2 = could not check.
# Never prints the admin folder name: healthcheck.sh forwards these lines to ALERT_URL.
set -u
cd "${ADWEAR_ROOT:-/opt/adwear}" || exit 2
APP=${ADWEAR_APP:-app}
MYSQL=${ADWEAR_MYSQL:-mysql}
SF_ENV=${ADWEAR_ENV:-prod}
# ADWEAR_DB checks another schema in the same server (a rehearsal copy such as prestashop_wt2).
db_env=()
[ -z "${ADWEAR_DB:-}" ] || db_env=(-e "MYSQL_DATABASE=$ADWEAR_DB")

prefix=$(sed -n 's/^DB_PREFIX=//p' .env 2>/dev/null | tail -1)
prefix=${prefix:-ps_}
case $prefix in *[!A-Za-z0-9_]*) prefix=ps_ ;; esac

rows=$(timeout 30 docker compose exec -T "${db_env[@]}" "$MYSQL" sh -c \
  'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql --connect-timeout=5 -uroot -N -B "$MYSQL_DATABASE"' 2>/dev/null <<SQL
SELECT 'self-parented ${prefix}tab rows', COUNT(*) FROM ${prefix}tab WHERE id_parent = id_tab
UNION ALL SELECT 'self-parented ${prefix}category rows', COUNT(*) FROM ${prefix}category WHERE id_parent = id_category
UNION ALL SELECT 'self-parented ${prefix}cms_category rows', COUNT(*) FROM ${prefix}cms_category WHERE id_parent = id_cms_category
UNION ALL SELECT 'category root(s) missing or extra (expected exactly one row with id_parent 0)', ABS(1 - COUNT(*)) FROM ${prefix}category WHERE id_parent = 0
UNION ALL SELECT 'unnamed (_ibfk_) foreign keys (stock PrestaShop has none)', COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
  WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_TYPE = 'FOREIGN KEY' AND CONSTRAINT_NAME LIKE '%\\_ibfk\\_%'
UNION ALL SELECT CONCAT('primary keys without AUTO_INCREMENT: ',
    COALESCE(GROUP_CONCAT(c.TABLE_NAME ORDER BY c.TABLE_NAME SEPARATOR ' '), '')), COUNT(*)
  FROM information_schema.COLUMNS c
  JOIN information_schema.KEY_COLUMN_USAGE k ON k.TABLE_SCHEMA = c.TABLE_SCHEMA AND k.TABLE_NAME = c.TABLE_NAME
   AND k.COLUMN_NAME = c.COLUMN_NAME AND k.CONSTRAINT_NAME = 'PRIMARY'
  WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME LIKE '${prefix}%' AND c.DATA_TYPE LIKE '%int'
    AND c.COLUMN_NAME = CONCAT('id_', SUBSTRING(c.TABLE_NAME, CHAR_LENGTH('${prefix}') + 1))
    AND c.EXTRA NOT LIKE '%auto_increment%'
    AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k2 WHERE k2.TABLE_SCHEMA = c.TABLE_SCHEMA
      AND k2.TABLE_NAME = c.TABLE_NAME AND k2.CONSTRAINT_NAME = 'PRIMARY') = 1;
SQL
)
[ -n "$rows" ] || { echo "integrity: MySQL did not answer"; exit 2; }

problems=0
while IFS=$'\t' read -r what n; do
  case $n in ''|*[!0-9]*) echo "integrity: unreadable result for $what"; exit 2 ;; esac
  [ "$n" -eq 0 ] && continue
  echo "integrity: $n $what"
  problems=1
done <<< "$rows"

if [ "$SF_ENV" = prod ]; then
  # Reads the define's text the way DebugMode does (defines_custom.inc.php wins): BO
  # Performance can write a cookie condition instead of true, which a CLI include
  # would evaluate to false. Anything but a plain false counts as on.
  dev=$(timeout 30 docker compose exec -T "$APP" sh -c '
    for f in config/defines_custom.inc.php config/defines.inc.php; do
      v=$(sed -n "s/^ *define(._PS_MODE_DEV_., *\(.*\));.*/\1/p" "$f" 2>/dev/null | head -n 1)
      [ -n "$v" ] && { echo "$v"; exit 0; }
    done; exit 1' 2>/dev/null | tr -d '\r')
  case $dev in
    false) ;;
    '') echo "integrity: could not read _PS_MODE_DEV_ from the app container"; exit 2 ;;
    *) echo "integrity: debug mode is on (_PS_MODE_DEV_ in config/defines*.inc.php)"; problems=1 ;;
  esac
fi
exit "$problems"
