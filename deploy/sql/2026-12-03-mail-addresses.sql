-- Mail addresses (ops-mail-addresses, 2026-12-03). podpora@ was deleted in Websupport and info@ is the owners'
-- account address, not for shop mail:
-- 1. Contact "Zákaznícka podpora" goes to kontakt@ instead of podpora@ (kept if already changed in the BO).
-- 2. Customer messages from the order page go to the "Obchod" contact (obchod@), the first contact with that
--    address; "Reklamácie" shares it but is newer. Only while they still point to the contact of step 1.
-- 3. Stock alerts (MA_MERCHANT_MAILS) and error-log alerts (PS_LOGS_EMAIL_RECEIVERS) go to obchod@ instead of
--    info@. A value set to something else in the BO is kept.
UPDATE ps_contact
SET email = 'kontakt@adwear.sk'
WHERE email COLLATE utf8mb4_bin = 'podpora@adwear.sk' COLLATE utf8mb4_bin;

UPDATE ps_configuration
SET value = (SELECT MIN(id_contact) FROM ps_contact WHERE email = 'obchod@adwear.sk'), date_upd = NOW()
WHERE name = 'PS_MAIL_EMAIL_MESSAGE'
  AND value IN (SELECT CAST(id_contact AS CHAR) FROM ps_contact WHERE email = 'kontakt@adwear.sk')
  AND EXISTS (SELECT 1 FROM ps_contact WHERE email = 'obchod@adwear.sk');

UPDATE ps_configuration
SET value = 'obchod@adwear.sk', date_upd = NOW()
WHERE name IN ('MA_MERCHANT_MAILS', 'PS_LOGS_EMAIL_RECEIVERS')
  AND value COLLATE utf8mb4_bin = 'info@adwear.sk' COLLATE utf8mb4_bin;
