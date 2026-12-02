-- Courier and pickup texts before launch (checkout-carriers, 2026-12-02).
-- 1. No courier is contracted yet, so Doprava a platba (cms 1), the VOP (cms 3) and the privacy
--    policy (cms 6) stop naming Slovenská pošta; the privacy policy names the recipient category
--    instead. The courier is named again once a contract is signed.
-- 2. Pickup orders are prepaid since 2026-12-02-payments-bic-cod-pickup.sql (no COD, no cash at
--    pickup), so Doprava a platba, the VOP and Reklamácie a vrátenie (cms 8) stop offering or
--    assuming payment at pickup.
-- 3. Kuriér delivery estimate with an en dash, and its price stored as 4.99 instead of the
--    4.9938 left over from the VAT era (shown and charged as 4,99 € either way).
-- Each replacement only touches text that still reads exactly as before (COLLATE utf8mb4_bin),
-- so a page edited later in the back office is left alone.

UPDATE ps_cms_lang
SET content = REPLACE(content, '<h3>Kuriér (Slovenská pošta)</h3>', '<h3>Kuriér</h3>')
WHERE id_cms = 1
  AND content COLLATE utf8mb4_bin LIKE '%<h3>Kuriér (Slovenská pošta)</h3>%';

UPDATE ps_cms_lang
SET content = REPLACE(content, '<p>Zásielku doručí Slovenská pošta na adresu', '<p>Zásielku doručí kuriérska spoločnosť na adresu')
WHERE id_cms = 1
  AND content COLLATE utf8mb4_bin LIKE '%<p>Zásielku doručí Slovenská pošta na adresu%';

UPDATE ps_cms_lang
SET content = REPLACE(content,
  'a dohodneme čas vyzdvihnutia.</p>',
  'a dohodneme čas vyzdvihnutia. Objednávku s osobným odberom uhrádzate vopred bankovým prevodom, pri cenovej ponuke podľa jej podmienok.</p>')
WHERE id_cms = 1
  AND content COLLATE utf8mb4_bin LIKE '%ozveme sa vám e-mailom alebo telefonicky a dohodneme čas vyzdvihnutia.</p>%';

UPDATE ps_cms_lang
SET content = REPLACE(content,
  '<strong>pri prevzatí zásielky</strong> od kuriéra alebo pri osobnom odbere.</p>',
  '<strong>pri prevzatí zásielky</strong> od kuriéra. Pri osobnom odbere dobierka nie je dostupná.</p>')
WHERE id_cms = 1
  AND content COLLATE utf8mb4_bin LIKE '%<strong>pri prevzatí zásielky</strong> od kuriéra alebo pri osobnom odbere.</p>%';

UPDATE ps_cms_lang
SET content = REPLACE(content, 'alebo doručenie kuriérom (Slovenská pošta).', 'alebo doručenie kuriérom.')
WHERE id_cms = 3
  AND content COLLATE utf8mb4_bin LIKE '%alebo doručenie kuriérom (Slovenská pošta).%';

UPDATE ps_cms_lang
SET content = REPLACE(content, 'Pri Objednávke zaplatenej na dobierku alebo v hotovosti možno', 'Pri Objednávke zaplatenej na dobierku možno')
WHERE id_cms = 3
  AND content COLLATE utf8mb4_bin LIKE '%Pri Objednávke zaplatenej na dobierku alebo v hotovosti možno%';

UPDATE ps_cms_lang
SET content = REPLACE(content, 'Ak ste platili na dobierku alebo v hotovosti,', 'Ak ste platili na dobierku,')
WHERE id_cms = 8
  AND content COLLATE utf8mb4_bin LIKE '%Ak ste platili na dobierku alebo v hotovosti,%';

UPDATE ps_cms_lang
SET content = REPLACE(content, 'vyberie sumu od vás Slovenská pošta a pošle nám ju.', 'vyberie sumu od vás kuriérska spoločnosť a pošle nám ju.')
WHERE id_cms = 6
  AND content COLLATE utf8mb4_bin LIKE '%vyberie sumu od vás Slovenská pošta a pošle nám ju.%';

UPDATE ps_cms_lang
SET content = REPLACE(content,
  'Pri doručení kuriérom odovzdávame <strong>Slovenskej pošte, a. s.</strong> meno,',
  'Pri doručení kuriérom odovzdávame <strong>kuriérskej spoločnosti</strong>, ktorá zásielku doručuje, meno,')
WHERE id_cms = 6
  AND content COLLATE utf8mb4_bin LIKE '%Pri doručení kuriérom odovzdávame <strong>Slovenskej pošte, a. s.</strong> meno,%';

UPDATE ps_cms_lang
SET content = REPLACE(content,
  '<li><strong>Slovenská pošta, a. s.</strong> – doručenie zásielok a výber dobierky (bod 6),</li>',
  '<li><strong>kuriérske a prepravné spoločnosti</strong> – doručenie zásielok a výber dobierky (bod 6),</li>')
WHERE id_cms = 6
  AND content COLLATE utf8mb4_bin LIKE '%<li><strong>Slovenská pošta, a. s.</strong> – doručenie zásielok a výber dobierky (bod 6),</li>%';

UPDATE ps_carrier_lang cl
JOIN ps_carrier c ON c.id_carrier = cl.id_carrier
SET cl.delay = 'Dodanie do 2 – 5 pracovných dní'
WHERE c.id_reference = 2
  AND c.deleted = 0
  AND cl.delay COLLATE utf8mb4_bin = 'Dodanie do 2 - 5 pracovných dní';

UPDATE ps_delivery d
JOIN ps_carrier c ON c.id_carrier = d.id_carrier
SET d.price = 4.99
WHERE c.id_reference = 2
  AND c.deleted = 0
  AND d.price = 4.993800;
