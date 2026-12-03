#!/usr/bin/env bash
#
# Read-only smoke test of a running Adwear shop: the pages a customer needs to
# buy, checked for their own content, not just for HTTP 200.
#
#   bin/smoke.sh <base-url> [admin-dir]
#
# Examples:  bin/smoke.sh http://localhost:8001
#            bin/smoke.sh http://wt2.localhost:8021
#
# Run it on the integrated stack before handing out push commands (WORKFLOW §8);
# a red run means no push. Exit 0 = all pages fine, 1 = a check failed, 2 = usage.
#
# Checks: home (products, footer, CCC theme CSS/JS bundles), a fixed top-level
# category with products, the first product of that listing (add-to-cart button,
# JSON-LD Product), the cart page, the cart AJAX endpoint, and the BO login page.
# cart-endpoint only proves CartController answers JSON: as a bot it skips the
# real add-to-cart (CartController::updateCart), which is cicd-e2e's job.
#
# It sends a bot user agent that both core Connection::isBot() (SpiderBot/1.0)
# and the Adwear override match, so it writes no guest, connection or cart rows,
# even with overrides disabled; a cart that does get written turns cart-endpoint
# red. Local dev tooling (tracked despite the /bin/ ignore; stripped from the
# prod image).
#
# The admin folder is read from the checkout this script lives in unless given.
# Output never prints it (prod's folder name is a secret).

set -uo pipefail

UA='Mozilla/5.0 (compatible; AdwearSmokeBot/1.0; SpiderBot/1.0)'
CATEGORY='124-oblecenie'   # top-level "Oblečenie": stable id, hundreds of products
TIMEOUT=60
RETRY_DELAY=5

usage() { echo "usage: $0 <base-url> [admin-dir]" >&2; exit 2; }
[ $# -ge 1 ] && [ $# -le 2 ] || usage
BASE="${1%/}"
case "$BASE" in http://*|https://*) ;; *) usage ;; esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
admin_dir() {
  local d
  for d in "$ROOT"/admin*/; do
    if grep -q _PS_ADMIN_DIR_ "$d/index.php" 2>/dev/null; then
      basename "$d"
      return
    fi
  done
}
ADMIN="${2:-$(admin_dir)}"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
BODY="$TMP/body"
FAILED=0

ok()   { printf 'ok    %-13s %s\n' "$1" "$2"; }
fail() { printf 'FAIL  %-13s %s\n' "$1" "$2"; FAILED=1; }

# fetch <url> [curl args...] -> body in $BODY, prints "<code> <seconds> <redirect-url>".
fetch() {
  local url=$1; shift
  curl -s -o "$BODY" -w '%{http_code} %{time_total} %{redirect_url}' -A "$UA" --max-time "$TIMEOUT" "$@" "$url"
}

# Host of a URL only: a redirect target can carry the admin folder or a token.
host_of() { local h=${1#*://}; echo "${h%%/*}"; }

# check <name> <url> <curl args...> -- <fixed-string markers...>
# Expects HTTP 200 and every marker in the body; retries once. The body stays
# in $BODY for the caller to read links from.
check() {
  local name=$1 url=$2; shift 2
  local args=() markers=() m attempt res code secs redirect missing
  while [ $# -gt 0 ] && [ "$1" != -- ]; do args+=("$1"); shift; done
  [ $# -gt 0 ] && shift
  markers=("$@")
  for attempt in 1 2; do
    res=$(fetch "$url" ${args[@]+"${args[@]}"}) || true
    read -r code secs redirect <<<"$res"
    code=${code:-000}
    missing=''
    if [ "$code" = 200 ]; then
      for m in "${markers[@]}"; do
        grep -qF -- "$m" "$BODY" || { missing=$m; break; }
      done
      [ -z "$missing" ] && { ok "$name" "${secs}s"; return 0; }
    fi
    [ $attempt = 1 ] && sleep "$RETRY_DELAY"
  done
  if [ -n "$redirect" ]; then
    fail "$name" "HTTP $code redirect to host $(host_of "$redirect") (base URL not the shop's domain?)"
  elif [ "$code" != 200 ]; then
    fail "$name" "HTTP $code (${url/"$ADMIN"/<admin>})"
  else
    fail "$name" "marker missing: $missing"
  fi
  return 1
}

# Assets are checked by status only; retried once like pages.
check_asset() {
  local name=$1 url=$2 code attempt
  for attempt in 1 2; do
    code=$(curl -s -o /dev/null -w '%{http_code}' -A "$UA" --max-time "$TIMEOUT" "$url")
    [ "$code" = 200 ] && break
    [ $attempt = 1 ] && sleep "$RETRY_DELAY"
  done
  if [ "$code" = 200 ]; then ok "$name" "${url##*/}"; else fail "$name" "HTTP $code (${url##*/})"; fi
}

echo "smoke $BASE"

if check home "$BASE/" -- 'body id="index"' 'js-product-miniature' 'id="footer"'; then
  css=$(grep -o 'href="[^"]*/assets/cache/theme-[^"]*\.css"' "$BODY" | head -1 | sed 's/^href="//;s/"$//')
  js=$(grep -o 'src="[^"]*/assets/cache/bottom-[^"]*\.js"' "$BODY" | head -1 | sed 's/^src="//;s/"$//')
  if [ -n "$css" ]; then check_asset theme-css "$css"; else fail theme-css 'no CCC theme-*.css link on home'; fi
  if [ -n "$js" ]; then check_asset theme-js "$js"; else fail theme-js 'no CCC bottom-*.js script on home'; fi
fi

product=''
if check category "$BASE/$CATEGORY" -- 'body id="category"' 'js-product-miniature'; then
  # First product card link, without the combination #fragment.
  product=$(sed -n '/js-product-miniature/,$p' "$BODY" | grep -o 'href="[^"#]*\.html' | head -1 | sed 's/^href="//')
  [ -n "$product" ] || fail product "no product link in /$CATEGORY"
fi

if [ -n "$product" ] && check product "$product" -- 'body id="product"' 'data-button-action="add-to-cart"' '"@type":"Product"'; then
  token=$(grep -o 'name="token" value="[^"]*"' "$BODY" | head -1 | sed 's/.*value="//;s/"$//')
  id_product=$(grep -o 'name="id_product" value="[^"]*"' "$BODY" | head -1 | sed 's/.*value="//;s/"$//')
  if [ -n "$token" ] && [ -n "$id_product" ]; then
    # Bots get no cart, so this answers without writing anything.
    check cart-endpoint "$BASE/kosik" -X POST -H 'X-Requested-With: XMLHttpRequest' \
      --data "token=$token&id_product=$id_product&qty=1&add=1&action=update&ajax=1" \
      -- '"success":true' '"products":[]'
  else
    fail cart-endpoint 'no token / id_product in the add-to-cart form'
  fi
fi

check cart "$BASE/kosik?action=show" -- 'body id="cart"' 'cart-grid'

if [ -n "$ADMIN" ]; then
  check bo-login "$BASE/$ADMIN/login" -- 'id="login_form"' 'name="passwd"'
else
  fail bo-login "admin folder not found in $ROOT (pass it as the 2nd argument)"
fi

if [ $FAILED = 0 ]; then
  echo "smoke OK"
else
  echo "smoke FAILED: do not push; fix and re-run"
fi
exit $FAILED
