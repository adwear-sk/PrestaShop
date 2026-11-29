-- Invoice counter restarts every January (accountant's scheme 20YYYYAW0001; format by adwear_invoicing).
INSERT INTO ps_configuration (id_shop_group, id_shop, name, value, date_add, date_upd)
SELECT NULL, NULL, 'PS_INVOICE_RESET', '1', NOW(), NOW()
FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM ps_configuration WHERE name = 'PS_INVOICE_RESET');

UPDATE ps_configuration
SET value = '1', date_upd = NOW()
WHERE name = 'PS_INVOICE_RESET' AND (value IS NULL OR value <> '1');
