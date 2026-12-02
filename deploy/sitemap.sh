#!/usr/bin/env bash
# Rebuilds the XML sitemap (gsitemap) and robots.txt, then checks the result.
# Install on the VPS via deploy/crontab (the deploy workflow copies this file to
# /opt/adwear/); release.sh also runs it after every recreate.
#
# Why a script and not the module's "Generate" button:
#   - gsitemap writes 1_index_sitemap.xml and 1_<lang>_<n>_sitemap.xml into the
#     web root, which is the ephemeral container layer: release.sh's
#     force-recreate wipes them, just like .htaccess and robots.txt.
#   - the catalogue changes every night (Malfini/Anda/Canis syncs, catalog
#     apply), so the sitemap has to follow. Runs after the 05:30 catalog apply.
#   - robots.txt gets its "Sitemap:" line only when the index file exists at
#     generation time, and Tools::generateRobotsFile builds the host from
#     $_SERVER['SERVER_NAME'], which php -r leaves empty ("https:///..."). So
#     robots.txt is regenerated here, after the sitemap, with SERVER_NAME set.
#
# Pages left out (GSITEMAP_DISABLE_LINKS, set here by page name so new module
# front controllers are excluded too): every module-* controller (ajax, payment
# validation, checkout endpoints), the 404 page, the brand list (404), the
# HTML sitemap (noindex), stores (302 to a 404) and the thin listings
# best-sales, new-products and prices-drop. Products, categories, brand pages,
# CMS pages marked indexable and the contact page stay in. This list wins over
# the gsitemap settings page: change it here, not in the back office.
#
# Measured on the prod clone 2026-12-02: 3.3 s, 50 MB peak, 4,093 URLs and 38k
# images in one file. gsitemap splits at 25,000 URLs or 100 MB memory and, run
# from the CLI, exits half-way through a split (it expects an HTTP redirect),
# so the checks below fail loudly if the catalogue ever grows that far.
#
# Touches logs/.ok-sitemap only when every check passes; healthcheck.sh alerts
# when that marker goes stale.
set -euo pipefail

APP_DIR="/opt/adwear"
# A sitemap with fewer URLs than this is treated as broken (the catalogue alone
# is ~4k products).
MIN_URLS="${MIN_URLS:-1000}"

cd "$APP_DIR"

php_app() {
  docker compose exec -T -u www-data app php -d memory_limit=512M "$@"
}

echo "$(date -Is) sitemap: start"

# Pass 1: exclusions, then generation. createSitemap() ends with exit() in cron
# mode, so robots.txt and the checks need a second process.
php_app <<'PHP'
<?php
require '/var/www/html/config/config.inc.php';
$shop = Context::getContext()->shop;
$_SERVER['SERVER_NAME'] = $shop->domain_ssl;

$skip = ['pagenotfound', 'manufacturer', 'sitemap', 'stores', 'best-sales', 'new-products', 'prices-drop'];
$ids = [];
foreach (Db::getInstance()->executeS('SELECT id_meta, page FROM ' . _DB_PREFIX_ . 'meta ORDER BY id_meta') as $row) {
    if (in_array($row['page'], $skip, true) || strpos($row['page'], 'module-') === 0) {
        $ids[] = (int) $row['id_meta'];
    }
}
$ids = implode(',', $ids);
if (Configuration::get('GSITEMAP_DISABLE_LINKS') !== $ids) {
    Configuration::updateValue('GSITEMAP_DISABLE_LINKS', $ids);
    echo "excluded metas updated: $ids\n";
}

$module = Module::getInstanceByName('gsitemap');
if (!$module || !$module->active) {
    fwrite(STDERR, "gsitemap is not installed or not active\n");
    exit(1);
}
$module->cron = true;
$module->emptySitemap((int) $shop->id);
// emptySitemap() keeps the index, and createSitemap() writes it only when it
// finishes. Without this, a run cut short by a split would leave yesterday's
// index in place and pass the checks.
@unlink(rtrim(_PS_ROOT_DIR_, '/') . '/' . (int) $shop->id . '_index_sitemap.xml');
$module->createSitemap((int) $shop->id);
PHP

# Pass 2: robots.txt with the Sitemap line, then the checks.
php_app -- "$MIN_URLS" <<'PHP'
<?php
require '/var/www/html/config/config.inc.php';
$shop = Context::getContext()->shop;
$_SERVER['SERVER_NAME'] = $shop->domain_ssl;
$minUrls = (int) ($argv[1] ?? 1000);
$root = rtrim(_PS_ROOT_DIR_, '/') . '/';
$index = $root . (int) $shop->id . '_index_sitemap.xml';

if (!Tools::generateRobotsFile(true)) {
    fwrite(STDERR, "robots.txt generation failed\n");
    exit(1);
}

$fail = [];
if (!is_file($index) || !filesize($index)) {
    $fail[] = 'no sitemap index';
}
$urls = 0;
foreach (glob($root . (int) $shop->id . '_*_sitemap.xml') ?: [] as $file) {
    $xml = file_get_contents($file);
    $urls += substr_count($xml, '<url>');
    if (strpos($xml, 'controller=') !== false) {
        $fail[] = basename($file) . ' contains a ?controller= URL';
    }
}
if ($urls < $minUrls) {
    $fail[] = "only $urls URLs (minimum $minUrls)";
}
$line = 'Sitemap: ' . Tools::getProtocol((bool) Configuration::get('PS_SSL_ENABLED')) . $shop->domain_ssl . __PS_BASE_URI__ . basename($index);
if (strpos((string) @file_get_contents($root . 'robots.txt'), $line . PHP_EOL) === false) {
    $fail[] = "robots.txt lacks '$line'";
}

if ($fail) {
    fwrite(STDERR, 'FAILED: ' . implode('; ', $fail) . "\n");
    exit(1);
}
echo "ok: $urls URLs, $line\n";
PHP

touch "$APP_DIR/logs/.ok-sitemap"
echo "$(date -Is) sitemap: done"
