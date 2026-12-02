-- Credit slip mail for guests too (checkout-returns, 2026-12-02). The "new credit slip" mail told
-- every customer to download it from "Dobropisy" in their account, which guests (most buyers)
-- don't have; adwear_invoicing 1.0.3 now attaches the PDF. Slovak override of the core line
-- (domain EmailsBody, used by mails/themes/modern/core/credit_slip.html.twig; release.sh
-- regenerates mails/sk). Added only where no override exists.
INSERT INTO ps_translation (id_lang, `key`, translation, domain, theme)
SELECT l.id_lang,
       'Review this credit slip and download your invoice on our store, go to the <a href="{history_url}" target="_blank">%credit_slips_label%</a> section of your customer account.',
       'Dobropis nájdete v prílohe tohto e-mailu. Ak máte účet, nájdete ho po prihlásení aj v časti <a href="{order_slip_url}" target="_blank">%credit_slips_label%</a>.',
       'EmailsBody', NULL
FROM ps_lang l
WHERE l.iso_code = 'sk'
  AND NOT EXISTS (
    SELECT 1 FROM ps_translation x
    WHERE x.id_lang = l.id_lang AND x.domain = 'EmailsBody'
      AND x.`key` COLLATE utf8mb4_bin = 'Review this credit slip and download your invoice on our store, go to the <a href="{history_url}" target="_blank">%credit_slips_label%</a> section of your customer account.' COLLATE utf8mb4_bin
  );
