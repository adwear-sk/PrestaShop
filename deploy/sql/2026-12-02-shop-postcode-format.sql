-- The shop's own PSČ in Slovakia's format (checkout-zip-format, 2026-12-02): '09414' showed
-- unformatted in the footer and the JSON-LD. Only the exact old value is replaced, a value set
-- later in Shop parameters > Contact is kept.
UPDATE ps_configuration
SET value = '094 14', date_upd = NOW()
WHERE name = 'PS_SHOP_CODE'
  AND value COLLATE utf8mb4_bin = '09414';
