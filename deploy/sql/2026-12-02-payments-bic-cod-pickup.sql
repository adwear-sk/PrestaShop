-- Payment fixes before launch (checkout-payments, 2026-12-02).
-- 1. The PAY by square BIC was saved as 'TATRASKBX' (Tatra banka is TATRSKBX); the
--    module drops an invalid BIC, so the QR code went out without one. Only the exact
--    typo is replaced, a value set later in the module settings is kept.
UPDATE ps_configuration
SET value = 'TATRSKBX', date_upd = NOW()
WHERE name = 'ADWEAR_PBS_BIC'
  AND value COLLATE utf8mb4_bin = 'TATRASKBX';

-- 2. No cash on delivery for Osobný odber (carrier id_reference 1): pickup orders are
--    prepaid by bank transfer or start as a quote, so the shop takes no cash in person.
DELETE mc FROM ps_module_carrier mc
JOIN ps_module m ON m.id_module = mc.id_module
WHERE m.name = 'ps_cashondelivery'
  AND mc.id_reference = 1;
