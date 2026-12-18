-- GPSR (Reg. (EU) 2023/988 Art. 19, legal-audit s90): every brand's manufacturer and, where needed,
-- the EU responsible person, as PrestaShop manufacturer addresses (BO: Katalóg > Značky > Adresy).
-- alias 'GPSR'    = the manufacturer (company, postal address);
-- alias 'GPSR EU' = the EU responsible person / importer of a non-EU manufacturer (Gildan: ANDA Present Kft.).
-- `other` holds the electronic address as lines "E-mail: …", "Kontakt: <form URL>", "Web: <URL>";
-- malfini_api's ProducerPresenter reads them for the product page. Sources: .ai/work/wt3/gpsr-manufacturers.md.
-- Brands: Anda feed brands not in the shop yet (iDealBasic, LegendClassics, Sols), so their contact is ready
-- when the importer first uses them (it finds brands by name), and CANIS, the distributor brand adwear_canis
-- falls back to for Canis products whose manufacturer the feed does not name (CANIS SAFETY a.s.'s contact;
-- not the CXS own brand, so third-party goods are not labelled CXS). Anda's house brands (André Philippe,
-- Aspen, iDealBasic, LegendClassics) have ANDA Present Kft. as the manufacturer.
-- Idempotent: brands and addresses are only added when missing (an address per brand and alias); the
-- statements after the seed converge rows an earlier draft of this file wrote (match 0 rows on prod).

INSERT INTO ps_manufacturer (name, date_add, date_upd, active)
SELECT d.name, NOW(), NOW(), 1
FROM (
  SELECT 'iDealBasic' AS name UNION ALL SELECT 'LegendClassics' UNION ALL SELECT 'Sols' UNION ALL SELECT 'CANIS'
) d
WHERE NOT EXISTS (SELECT 1 FROM ps_manufacturer m WHERE m.name = d.name);

-- The earlier draft created the three Anda brands inactive: the importer would link products to a 404 brand page.
UPDATE ps_manufacturer
SET active = 1, date_upd = NOW()
WHERE name IN ('iDealBasic', 'LegendClassics', 'Sols') AND active = 0;

INSERT INTO ps_manufacturer_lang (id_manufacturer, id_lang, description, short_description, meta_title, meta_description)
SELECT m.id_manufacturer, l.id_lang, '', '', '', ''
FROM ps_manufacturer m
CROSS JOIN ps_lang l
WHERE m.name IN ('iDealBasic', 'LegendClassics', 'Sols', 'CANIS')
  AND NOT EXISTS (SELECT 1 FROM ps_manufacturer_lang x WHERE x.id_manufacturer = m.id_manufacturer AND x.id_lang = l.id_lang);

INSERT INTO ps_manufacturer_shop (id_manufacturer, id_shop)
SELECT m.id_manufacturer, s.id_shop
FROM ps_manufacturer m
CROSS JOIN ps_shop s
WHERE m.name IN ('iDealBasic', 'LegendClassics', 'Sols', 'CANIS')
  AND NOT EXISTS (SELECT 1 FROM ps_manufacturer_shop x WHERE x.id_manufacturer = m.id_manufacturer AND x.id_shop = s.id_shop);

INSERT INTO ps_address (id_country, id_state, id_customer, id_manufacturer, id_supplier, id_warehouse, alias, company,
                        lastname, firstname, address1, address2, postcode, city, other, phone, phone_mobile,
                        vat_number, dni, date_add, date_upd, active, deleted)
SELECT c.id_country, COALESCE(st.id_state, 0), 0, m.id_manufacturer, 0, 0, d.alias, d.company,
       'GPSR', IF(d.alias = 'GPSR', 'Výrobca', 'Zodpovedná osoba'), d.street, '', d.postcode, d.city,
       CONCAT_WS(CHAR(10),
         IF(d.email <> '', CONCAT('E-mail: ', d.email), NULL),
         IF(d.contact <> '', CONCAT('Kontakt: ', d.contact), NULL),
         IF(d.web <> '', CONCAT('Web: ', d.web), NULL)),
       '', '', '', '', NOW(), NOW(), 1, 0
FROM (
  SELECT 'Anda' AS brand, 'GPSR' AS alias, 'ANDA Present Kft.' AS company, 'Könyves Kálmán krt. 48-52' AS street, '1087' AS postcode, 'Budapest' AS city, 'HU' AS iso, '' AS state, 'info@andapresent.hu' AS email, '' AS contact, 'https://andapresent.com' AS web
  UNION ALL SELECT 'André Philippe', 'GPSR', 'ANDA Present Kft.', 'Könyves Kálmán krt. 48-52', '1087', 'Budapest', 'HU', '', 'info@andapresent.hu', '', 'https://andapresent.com'
  UNION ALL SELECT 'Aspen', 'GPSR', 'ANDA Present Kft.', 'Könyves Kálmán krt. 48-52', '1087', 'Budapest', 'HU', '', 'info@andapresent.hu', '', 'https://andapresent.com'
  UNION ALL SELECT 'iDealBasic', 'GPSR', 'ANDA Present Kft.', 'Könyves Kálmán krt. 48-52', '1087', 'Budapest', 'HU', '', 'info@andapresent.hu', '', 'https://andapresent.com'
  UNION ALL SELECT 'LegendClassics', 'GPSR', 'ANDA Present Kft.', 'Könyves Kálmán krt. 48-52', '1087', 'Budapest', 'HU', '', 'info@andapresent.hu', '', 'https://andapresent.com'
  UNION ALL SELECT 'CXS', 'GPSR', 'CANIS SAFETY a.s.', 'Poděbradská 260/59', '198 00', 'Praha 9', 'CZ', '', 'canis@canis.cz', '', 'https://www.canis.cz'
  UNION ALL SELECT 'CANIS', 'GPSR', 'CANIS SAFETY a.s.', 'Poděbradská 260/59', '198 00', 'Praha 9', 'CZ', '', 'canis@canis.cz', '', 'https://www.canis.cz'
  UNION ALL SELECT 'MALFINI', 'GPSR', 'MALFINI, a.s.', 'Oblouková 391', '403 40', 'Ústí nad Labem', 'CZ', '', 'info-product@malfini.com', '', 'https://www.malfini.com'
  UNION ALL SELECT 'MALFINI Premium', 'GPSR', 'MALFINI, a.s.', 'Oblouková 391', '403 40', 'Ústí nad Labem', 'CZ', '', 'info-product@malfini.com', '', 'https://www.malfini.com'
  UNION ALL SELECT 'RIMECK', 'GPSR', 'MALFINI, a.s.', 'Oblouková 391', '403 40', 'Ústí nad Labem', 'CZ', '', 'info-product@malfini.com', '', 'https://www.malfini.com'
  UNION ALL SELECT 'PICCOLIO', 'GPSR', 'MALFINI, a.s.', 'Oblouková 391', '403 40', 'Ústí nad Labem', 'CZ', '', 'info-product@malfini.com', '', 'https://www.malfini.com'
  UNION ALL SELECT '3M', 'GPSR', '3M Česko, spol. s r.o.', 'V Parku 2343/24', '148 00', 'Praha 4', 'CZ', '', '', '', 'https://www.3m.cz'
  UNION ALL SELECT 'BATA INDUSTRIALS', 'GPSR', 'Bata Nederland B.V.', 'Europaplein 1, Bldg 42', '5684 ZC', 'Best', 'NL', '', 'nl.info@bata.com', '', 'https://www.bataindustrials.com'
  UNION ALL SELECT 'TRICORP', 'GPSR', 'Tricorp B.V.', 'Hercules 22', '5126 RK', 'Gilze', 'NL', '', 'info@tricorp.com', '', 'https://www.tricorp.com'
  UNION ALL SELECT 'ALBATROS', 'GPSR', 'PIP Global Safety Germany GmbH', 'Koggenweg 1', '59557', 'Lippstadt', 'DE', '', 'ism-info@pipglobalsafety.com', '', 'https://albatroswork.com'
  UNION ALL SELECT 'PUMA', 'GPSR', 'PIP Global Safety Germany GmbH', 'Koggenweg 1', '59557', 'Lippstadt', 'DE', '', 'ism-info@pipglobalsafety.com', '', 'https://www.puma-safety.com'
  UNION ALL SELECT 'ANSELL', 'GPSR', 'Ansell Healthcare Europe NV', 'Boulevard International 55', '1070', 'Brusel', 'BE', '', 'info.europe@ansell.com', '', 'https://www.ansell.com'
  UNION ALL SELECT 'MAPA', 'GPSR', 'MAPA SAS', '420 rue d''Estienne d''Orves', '92705', 'Colombes Cedex', 'FR', '', 'mkgpro.mapaspontexfr@newellco.com', '', 'https://www.mapa-pro.com'
  UNION ALL SELECT 'OKULA', 'GPSR', 'OKULA Nýrsko a.s.', 'Klostermannova 53', '340 22', 'Nýrsko', 'CZ', '', 'recepce@okula.cz', '', 'https://www.okula.cz'
  UNION ALL SELECT 'Gildan', 'GPSR', 'Gildan Activewear Inc.', '600 de Maisonneuve West, 33rd floor', 'H3A 3J2', 'Montréal', 'CA', 'QC', 'customerserviceactivewear@gildan.com', '', 'https://gildancorp.com'
  UNION ALL SELECT 'Kariban', 'GPSR', 'KARIBAN FRANCE', '10 avenue du Girou', '31620', 'Villeneuve-lès-Bouloc', 'FR', '', '', '', 'https://www.kariban.com'
  UNION ALL SELECT 'Sols', 'GPSR', 'SOLO INVEST', '92 rue Réaumur', '75002', 'Paris', 'FR', '', '', 'https://www.sols-europe.com/page/contact-us', 'https://www.sols-europe.com'
  UNION ALL SELECT 'Gildan', 'GPSR EU', 'ANDA Present Kft.', 'Könyves Kálmán krt. 48-52', '1087', 'Budapest', 'HU', '', 'info@andapresent.hu', '', 'https://andapresent.com'
) d
JOIN ps_manufacturer m ON m.name = d.brand
JOIN ps_country c ON c.iso_code = d.iso
LEFT JOIN ps_state st ON st.iso_code = d.state AND st.id_country = c.id_country
WHERE NOT EXISTS (
  SELECT 1 FROM ps_address a WHERE a.id_manufacturer = m.id_manufacturer AND a.alias = d.alias AND a.deleted = 0
);

-- Converge the earlier draft's rows (each guarded by the draft's value, so a second run matches 0 rows).
-- 3M: the Czech 3M company the Canis feed names, instead of 3M Deutschland GmbH (the feed's e-mail is cut off).
UPDATE ps_address a
JOIN ps_manufacturer m ON m.id_manufacturer = a.id_manufacturer AND m.name = '3M'
JOIN ps_country c ON c.iso_code = 'CZ'
SET a.company = '3M Česko, spol. s r.o.', a.address1 = 'V Parku 2343/24', a.postcode = '148 00', a.city = 'Praha 4',
    a.id_country = c.id_country, a.id_state = 0, a.other = 'Web: https://www.3m.cz', a.date_upd = NOW()
WHERE a.alias = 'GPSR' AND a.deleted = 0 AND a.company = '3M Deutschland GmbH' COLLATE utf8mb4_bin;

-- ANSELL: the e-mail the Canis feed gives, instead of the contact form.
UPDATE ps_address a
JOIN ps_manufacturer m ON m.id_manufacturer = a.id_manufacturer AND m.name = 'ANSELL'
SET a.other = CONCAT('E-mail: info.europe@ansell.com', CHAR(10 USING utf8mb4), 'Web: https://www.ansell.com'), a.date_upd = NOW()
WHERE a.alias = 'GPSR' AND a.deleted = 0
  AND a.other = CONCAT('Kontakt: https://www.ansell.com/int/en/contact-us', CHAR(10 USING utf8mb4), 'Web: https://www.ansell.com') COLLATE utf8mb4_bin;

-- Gildan: Québec as the province (Canada has states), the city alone.
UPDATE ps_address a
JOIN ps_manufacturer m ON m.id_manufacturer = a.id_manufacturer AND m.name = 'Gildan'
JOIN ps_state st ON st.iso_code = 'QC' AND st.id_country = a.id_country
SET a.city = 'Montréal', a.id_state = st.id_state, a.date_upd = NOW()
WHERE a.alias = 'GPSR' AND a.deleted = 0 AND a.city = 'Montréal, Québec' COLLATE utf8mb4_bin;

-- Anda house brands: ANDA Present Kft. is their manufacturer (seeded above), so no EU responsible person row.
DELETE a FROM ps_address a
JOIN ps_manufacturer m ON m.id_manufacturer = a.id_manufacturer
WHERE m.name IN ('André Philippe', 'Aspen', 'iDealBasic', 'LegendClassics')
  AND a.alias = 'GPSR EU' AND a.company = 'ANDA Present Kft.' AND a.id_customer = 0;
