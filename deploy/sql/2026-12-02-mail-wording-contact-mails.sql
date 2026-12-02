-- Order mail wording for guests and pickup, and contact form mails (checkout-emails, 2026-12-02).
-- 1. Slovak overrides of core mail strings (domain EmailsBody, used by the mail layouts in
--    mails/themes/modern; release.sh regenerates mails/sk on deploy). Most orders are placed
--    without an account, yet the mails sent everyone to "your customer account"; the bank
--    transfer mail promised delivery, also for pickup orders. Added only where no override exists.
-- 2. contactform had no CONTACTFORM_SEND_* settings, i.e. both off: a message from the contact
--    form reached neither the shop's mailbox nor the customer. Both on, unless already set.
INSERT INTO ps_translation (id_lang, `key`, translation, domain, theme)
SELECT l.id_lang, t.k, t.v, 'EmailsBody', NULL
FROM ps_lang l
JOIN (
  SELECT 'Follow your order and download your invoice on our store, go to the <a href="{history_url}" target="_blank">%order_history_label%</a> section of your customer account.' AS k,
         'Ak máte účet, stav objednávky a faktúru nájdete po prihlásení v časti <a href="{history_url}" target="_blank">%order_history_label%</a>.' AS v
  UNION ALL SELECT 'If you have a guest account, you can follow your order via the <a href="{guest_tracking_url}" target="_blank">%guest_tracking_label%</a> section on our shop.',
         'Nakupovali ste bez registrácie? Objednávku nájdete v časti <a href="{guest_tracking_url}" target="_blank">%guest_tracking_label%</a> podľa čísla objednávky a e-mailu.'
  UNION ALL SELECT 'Go to your customer account to learn more about it.',
         'Podrobnosti nájdete po prihlásení v časti História a detaily objednávok.'
  UNION ALL SELECT 'Your order with the reference [1]{order_name}[/1] has been placed successfully. You can expect [1]delivery as soon as your payment is received[/1].',
         'Vaša objednávka s označením [1]{order_name}[/1] bola úspešne zadaná. Objednávku [1]vybavíme hneď po prijatí platby[/1].'
  UNION ALL SELECT 'You can expect delivery as soon as your payment is received.',
         'Objednávku vybavíme hneď po prijatí platby.'
  UNION ALL SELECT 'Order customer comment', 'Komentár k objednávke od zákazníka'
  UNION ALL SELECT 'Order merchant comment', 'Správa k objednávke od predajcu'
) t
WHERE l.iso_code = 'sk'
  AND NOT EXISTS (
    SELECT 1 FROM ps_translation x
    WHERE x.id_lang = l.id_lang AND x.domain = 'EmailsBody' AND x.`key` COLLATE utf8mb4_bin = t.k COLLATE utf8mb4_bin
  );

INSERT INTO ps_configuration (id_shop_group, id_shop, name, value, date_add, date_upd)
SELECT NULL, NULL, c.name, '1', NOW(), NOW()
FROM (
  SELECT 'CONTACTFORM_SEND_NOTIFICATION_EMAIL' AS name
  UNION ALL SELECT 'CONTACTFORM_SEND_CONFIRMATION_EMAIL'
) c
WHERE NOT EXISTS (SELECT 1 FROM ps_configuration x WHERE x.name = c.name);
