-- Legal pages give info@adwear.sk, the address in the company's GDPR documents (legal-audit, 2026-12-18, user).
-- Terms (VOP), complaints and returns, and shipping and payment named obchod@adwear.sk; the privacy and cookie
-- policies (2026-12-18-cms-gdpr-docs.sql) name info@. The newsletter consent text (NW_CONDITIONS), where the
-- customer is told how to withdraw consent, follows the privacy policy. Only the text changes: the "Obchod" and
-- "Reklamácie" contacts and the shop's own mail settings stay on obchod@ (2026-12-03-mail-addresses.sql).
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, 'obchod@adwear.sk', 'info@adwear.sk')
WHERE (cl.id_cms, cl.link_rewrite) IN (
    (1, 'doprava-a-platba'),
    (3, 'vseobecne-obchodne-podmienky'),
    (8, 'reklamacie-a-vratenie-tovaru')
  )
  AND cl.content LIKE '%obchod@adwear.sk%';

UPDATE ps_configuration_lang cl
JOIN ps_configuration c ON c.id_configuration = cl.id_configuration
SET cl.value = REPLACE(cl.value, 'obchod@adwear.sk', 'info@adwear.sk')
WHERE c.name = 'NW_CONDITIONS'
  AND cl.value COLLATE utf8mb4_bin LIKE '%obchod@adwear.sk%';
