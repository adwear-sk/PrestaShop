<?php
// Prepended to every e2e request: config/defines.inc.php only defines
// _PS_MODE_DEV_ when it is not defined yet, so this runs the read-only
// checkout in prod mode (prod Symfony kernel, no debug toolbar) like the shop.
define('_PS_MODE_DEV_', false);
