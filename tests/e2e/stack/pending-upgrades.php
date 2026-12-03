<?php
// The module work a deploy hands to main, for the custom modules only (each is its
// own git repo under modules/; native modules follow the PS release, not this push):
//   upgrade <name>  code version newer than the DB -> `prestashop:module upgrade`
//   missing <name>  on disk but not installed -> needs a manual install on prod
// CLI only.
declare(strict_types=1);

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit(1);
}

require '/var/www/html/config/config.inc.php';
ini_set('display_errors', 'stderr'); // after config: prod mode turns it off

$installed = [];
foreach (Db::getInstance()->executeS('SELECT name, version FROM ' . _DB_PREFIX_ . 'module') ?: [] as $row) {
    $installed[$row['name']] = (string) $row['version'];
}
foreach (glob(_PS_MODULE_DIR_ . '*/.git') ?: [] as $git) {
    $name = basename(dirname($git));
    if (!is_file(_PS_MODULE_DIR_ . $name . '/' . $name . '.php')) {
        continue;
    }
    if (!isset($installed[$name])) {
        echo 'missing ', $name, "\n";
        continue;
    }
    $module = Module::getInstanceByName($name);
    if ($module && version_compare((string) $module->version, $installed[$name], '>')) {
        echo 'upgrade ', $name, "\n";
    }
}
