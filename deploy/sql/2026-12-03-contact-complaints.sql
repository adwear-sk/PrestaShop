-- Complaint intake in Zákaznícky servis (checkout-returns, 2026-12-03).
-- 1. Contact "Reklamácie" for the contact form.
--    Complaints arrive by e-mail, post or the contact form; with their own contact they land in
--    Zákaznícky servis tagged as complaints (customer service thread, file upload for photos) and
--    reach obchod@adwear.sk, the mailbox that also receives withdrawal notices. The owner confirms
--    each one from the order page as an order message (owner procedure, checkout-bo-flow).
--    Added only if no contact of that name exists; in one transaction, so a failed run leaves no orphan.
-- 2. The default reply text in a customer service thread was the English install default
--    ("Dear Customer, … Customer service"); Slovak instead, only while the English one is unchanged.
START TRANSACTION;

INSERT INTO ps_contact (email, customer_service, position)
SELECT 'obchod@adwear.sk', 1, 2
FROM DUAL
WHERE NOT EXISTS (
  SELECT 1 FROM ps_contact_lang x WHERE x.name COLLATE utf8mb4_bin = 'Reklamácie' COLLATE utf8mb4_bin
);

SET @adwear_claims_contact := IF(ROW_COUNT() = 1, LAST_INSERT_ID(), 0);

INSERT INTO ps_contact_lang (id_contact, id_lang, name, description)
SELECT @adwear_claims_contact, l.id_lang, 'Reklamácie',
       'Reklamácia tovaru: uveďte číslo objednávky, ktorý tovar reklamujete a popis chyby, a priložte fotografiu. Prijatie reklamácie vám potvrdíme e-mailom.'
FROM ps_lang l
WHERE @adwear_claims_contact > 0;

INSERT INTO ps_contact_shop (id_contact, id_shop)
SELECT @adwear_claims_contact, s.id_shop
FROM ps_shop s
WHERE @adwear_claims_contact > 0;

COMMIT;

UPDATE ps_configuration_lang cl
JOIN ps_configuration c ON c.id_configuration = cl.id_configuration
JOIN ps_lang l ON l.id_lang = cl.id_lang
SET cl.value = 'Dobrý deň,\n\n\nS pozdravom\nAdwear'
WHERE c.name = 'PS_CUSTOMER_SERVICE_SIGNATURE'
  AND l.iso_code = 'sk'
  AND REPLACE(cl.value, '\r', '') COLLATE utf8mb4_bin = 'Dear Customer,\n\nRegards,\nCustomer service' COLLATE utf8mb4_bin;
