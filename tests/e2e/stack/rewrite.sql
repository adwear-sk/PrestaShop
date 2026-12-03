-- Applied to the e2e copy after the dump loads (never to the shared DB):
-- the shop answers as http://e2e-app/ and mails go to the stack's own maildev.
-- Same list as bin/pull-prod.sh, so the copy never depends on its source's state.
USE prestashop;
UPDATE ps_shop_url SET domain = 'e2e-app', domain_ssl = 'e2e-app';
UPDATE ps_configuration SET value = 'e2e-app' WHERE name IN ('PS_SHOP_DOMAIN', 'PS_SHOP_DOMAIN_SSL');
UPDATE ps_configuration SET value = '0' WHERE name IN ('PS_SSL_ENABLED', 'PS_SSL_ENABLED_EVERYWHERE');
UPDATE ps_configuration SET value = '2' WHERE name = 'PS_MAIL_METHOD';
UPDATE ps_configuration SET value = 'maildev' WHERE name = 'PS_MAIL_SERVER';
UPDATE ps_configuration SET value = '1025' WHERE name = 'PS_MAIL_SMTP_PORT';
UPDATE ps_configuration SET value = 'off' WHERE name = 'PS_MAIL_SMTP_ENCRYPTION';
UPDATE ps_configuration SET value = '' WHERE name IN ('PS_MAIL_USER', 'PS_MAIL_PASSWD');
UPDATE ps_configuration SET value = '0' WHERE name = 'PS_MAIL_DKIM_ENABLE';
UPDATE ps_module SET active = 0 WHERE name = 'ps_googleanalytics';
DELETE FROM ps_module_shop WHERE id_module = (SELECT id_module FROM ps_module WHERE name = 'ps_googleanalytics');
