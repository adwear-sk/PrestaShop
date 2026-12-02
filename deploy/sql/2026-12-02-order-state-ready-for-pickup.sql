-- Order state "Pripravená na osobný odber" (checkout-carriers, 2026-12-02).
-- Pickup orders (Osobný odber) had no way to tell the customer the goods are ready: the only
-- candidate was "Odoslaná", whose mail says the order was sent. The VOP treat this notice as
-- the moment the contract is concluded at the latest, so it is a state with a logged mail.
-- Flags as "Prebieha príprava" (paid, valid, delivery slip available), not shipped. The mail
-- template ready_for_pickup lives in the theme (themes/adwear/mails/sk/), which PrestaShop
-- checks before the core mails. Only added once: guarded on the template name.
-- Use it only after payment (paid=1 records the payment and issues the invoice, as state 3 does).
-- Don't save this state in Objednávky > Stavy: the BO template list doesn't see theme mails, so a
-- save would switch it to another template. Change name/colour here with a new migration instead.
-- The theme mail is a static copy of the generated "preparation" layout: regenerate and re-apply
-- it (like mails/sk/order_conf) when the mail layouts change.
INSERT INTO ps_order_state
  (invoice, send_email, module_name, color, unremovable, hidden, logable, delivery, shipped, paid, pdf_invoice, pdf_delivery, deleted)
SELECT 1, 1, '', '#4B9F3F', 1, 0, 1, 1, 0, 1, 0, 0, 0
FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM ps_order_state_lang WHERE template COLLATE utf8mb4_bin = 'ready_for_pickup');
SET @ready_state = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);

INSERT INTO ps_order_state_lang (id_order_state, id_lang, name, template)
SELECT @ready_state, l.id_lang, 'Pripravená na osobný odber', 'ready_for_pickup'
FROM ps_lang l
WHERE @ready_state IS NOT NULL;
