<?php
// Creates the per-run test employee in the e2e copy (SuperAdmin, Slovak):
//   E2E_EMPLOYEE_EMAIL=… E2E_EMPLOYEE_PASSWORD=… php /e2e/employee.php
// Run by bin/e2e.sh as www-data inside the app container; prints the new id only.
declare(strict_types=1);

if (PHP_SAPI !== 'cli') { // never over HTTP, whatever image it ends up in
    http_response_code(404);
    exit(1);
}

ini_set('display_errors', 'stderr'); // php.ini keeps them off for web requests

require '/var/www/html/config/config.inc.php';

$email = (string) getenv('E2E_EMPLOYEE_EMAIL');
$password = (string) getenv('E2E_EMPLOYEE_PASSWORD');
if ($email === '' || $password === '') {
    fwrite(STDERR, "E2E_EMPLOYEE_EMAIL and E2E_EMPLOYEE_PASSWORD are required\n");
    exit(1);
}

$employee = new Employee();
$employee->firstname = 'Automat';
$employee->lastname = 'Test';
$employee->email = $email;
$employee->id_lang = (int) Language::getIdByIso('sk') ?: (int) Configuration::get('PS_LANG_DEFAULT');
$employee->id_profile = _PS_ADMIN_PROFILE_;
$employee->active = true;
$employee->setWsPasswd($password);
if (!$employee->add()) {
    fwrite(STDERR, "employee add failed\n");
    exit(1);
}
echo $employee->id, "\n";
