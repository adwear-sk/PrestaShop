-- Legal texts after the internal legal audit (legal-audit s55, 2026-12-18, owner decisions).
-- Each change replaces one exact passage; a page edited in the BO since keeps its text (the passage is not found).
-- 1. VOP čl. IV: receiving a payment is not accepting the Order; a refused Order is refunded in full
--    (only the manual "spracovávame" status mail accepts; OZ § 43a, § 43c).
-- 2. VOP čl. X and the returns page name the withdrawal function by its real label „Odstúpiť od zmluvy tu“
--    and where it is (§ 15 ods. 1 písm. f), § 20a zák. 108/2024).
-- 3. The model withdrawal form is a PDF (adwear_withdrawal views/legal, also attached to every order confirmation);
--    the inline Príloha č. 1 leaves the VOP.
-- 4. New VOP version, effective the day this migration runs (CURDATE at deploy); orders sent before
--    that day keep the 22. 10. 2026 version, which every one of them received as a PDF with its confirmation.
-- 5. Privacy policy: the „Právo namietať“ section in bold (čl. 21 ods. 4 GDPR), the company's words unchanged.
-- 6. Newsletter note: subscribers without an account withdraw by e-mail; product page delivery label in working days.
-- 7. Required acknowledgement ticks become plain notice text in the theme: the psgdpr checkboxes of the contact
--    form, product reviews and back-in-stock alerts are switched off, and ps_dataprivacy (the customer form tick)
--    is disabled for the shop. The newsletter consent checkbox (ps_emailsubscription) stays.

-- VOP čl. IV: payment is not acceptance
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, '<li><strong>Zmluva je uzavretá okamihom, keď Predávajúci Objednávku prijme</strong>, a to oznámením o prijatí Objednávky alebo o jej spracovaní zaslaným Zákazníkovi e-mailom, najneskôr však odoslaním Tovaru Zákazníkovi alebo oznámením, že je Tovar pripravený na osobný odber.</li>', '<li><strong>Zmluva je uzavretá okamihom, keď Predávajúci Objednávku prijme</strong>, a to oznámením o prijatí Objednávky alebo o jej spracovaní zaslaným Zákazníkovi e-mailom, najneskôr však odoslaním Tovaru Zákazníkovi alebo oznámením, že je Tovar pripravený na osobný odber. Prijatie platby (aj platby vopred) nie je prijatím Objednávky; ak Predávajúci Objednávku neprijme, bez zbytočného odkladu vráti Zákazníkovi celú prijatú platbu.</li>')
WHERE cl.id_cms = 3 AND cl.link_rewrite = 'vseobecne-obchodne-podmienky'
  AND INSTR(cl.content COLLATE utf8mb4_bin, '<li><strong>Zmluva je uzavretá okamihom, keď Predávajúci Objednávku prijme</strong>, a to oznámením o prijatí Objednávky alebo o jej spracovaní zaslaným Zákazníkovi e-mailom, najneskôr však odoslaním Tovaru Zákazníkovi alebo oznámením, že je Tovar pripravený na osobný odber.</li>') > 0;

-- VOP čl. X: the function is named by its real label and places
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, 'a) <strong>online funkciou „Odstúpiť od zmluvy“</strong> v internetovom obchode, ktorá je dostupná bez prihlásenia na stránke <a href="/module/adwear_withdrawal/form">Odstúpenie od zmluvy</a> a odkazom „Odstúpenie od zmluvy“ v pätičke každej stránky,', 'a) <strong>online funkciou na odstúpenie od zmluvy</strong> v internetovom obchode, ktorá je dostupná bez prihlásenia odkazom <a href="/module/adwear_withdrawal/form">„Odstúpiť od zmluvy tu“</a> v pätičke každej stránky, na stránke Kontakt a pri objednávke v zákazníckom účte,')
WHERE cl.id_cms = 3 AND cl.link_rewrite = 'vseobecne-obchodne-podmienky'
  AND INSTR(cl.content COLLATE utf8mb4_bin, 'a) <strong>online funkciou „Odstúpiť od zmluvy“</strong> v internetovom obchode, ktorá je dostupná bez prihlásenia na stránke <a href="/module/adwear_withdrawal/form">Odstúpenie od zmluvy</a> a odkazom „Odstúpenie od zmluvy“ v pätičke každej stránky,') > 0;

-- VOP čl. X: the model form is a PDF (link + order confirmation attachment)
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, 'c) vyplnením a zaslaním vzorového formulára, ktorý je Prílohou č. 1 týchto VOP.', 'c) vyplnením a zaslaním <a href="/modules/adwear_withdrawal/views/legal/vzorovy-formular-na-odstupenie-od-zmluvy.pdf">vzorového formulára na odstúpenie od zmluvy (PDF)</a>, ktorý Spotrebiteľ dostane aj ako prílohu e-mailu s potvrdením Objednávky.')
WHERE cl.id_cms = 3 AND cl.link_rewrite = 'vseobecne-obchodne-podmienky'
  AND INSTR(cl.content COLLATE utf8mb4_bin, 'c) vyplnením a zaslaním vzorového formulára, ktorý je Prílohou č. 1 týchto VOP.') > 0;

-- VOP: inline Príloha č. 1 (model form) removed
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, '<div contenteditable="false"><hr /></div>
<h2>Príloha č. 1</h2>
<h3>Vzorový formulár na odstúpenie od zmluvy</h3>
<p>(vyplňte a zašlite tento formulár len v prípade, že si želáte odstúpiť od zmluvy; odstúpiť môžete aj online funkciou na stránke <a href="/module/adwear_withdrawal/form">Odstúpenie od zmluvy</a>)</p>
<p>– Komu: adwear s. r. o., Staničná 659/7, 094 14 Sečovská Polianka, e-mail: obchod@adwear.sk</p>
<p>– Týmto oznamujem/oznamujeme (*), že odstupujem/odstupujeme (*) od zmluvy na tento tovar: ……………………………………</p>
<p>– Číslo objednávky: ……………………………………</p>
<p>– Dátum objednania/dátum prevzatia (*): ……………………………………</p>
<p>– Meno a priezvisko spotrebiteľa/spotrebiteľov: ……………………………………</p>
<p>– Adresa spotrebiteľa/spotrebiteľov: ……………………………………</p>
<p>– Podpis spotrebiteľa/spotrebiteľov (iba ak sa tento formulár podáva v listinnej podobe): ……………………………………</p>
<p>– Dátum: ……………………………………</p>
<p>(*) Nehodiace sa prečiarknite.</p>
', '<div contenteditable="false"><hr /></div>
')
WHERE cl.id_cms = 3 AND cl.link_rewrite = 'vseobecne-obchodne-podmienky'
  AND INSTR(cl.content COLLATE utf8mb4_bin, '<div contenteditable="false"><hr /></div>
<h2>Príloha č. 1</h2>
<h3>Vzorový formulár na odstúpenie od zmluvy</h3>
<p>(vyplňte a zašlite tento formulár len v prípade, že si želáte odstúpiť od zmluvy; odstúpiť môžete aj online funkciou na stránke <a href="/module/adwear_withdrawal/form">Odstúpenie od zmluvy</a>)</p>
<p>– Komu: adwear s. r. o., Staničná 659/7, 094 14 Sečovská Polianka, e-mail: obchod@adwear.sk</p>
<p>– Týmto oznamujem/oznamujeme (*), že odstupujem/odstupujeme (*) od zmluvy na tento tovar: ……………………………………</p>
<p>– Číslo objednávky: ……………………………………</p>
<p>– Dátum objednania/dátum prevzatia (*): ……………………………………</p>
<p>– Meno a priezvisko spotrebiteľa/spotrebiteľov: ……………………………………</p>
<p>– Adresa spotrebiteľa/spotrebiteľov: ……………………………………</p>
<p>– Podpis spotrebiteľa/spotrebiteľov (iba ak sa tento formulár podáva v listinnej podobe): ……………………………………</p>
<p>– Dátum: ……………………………………</p>
<p>(*) Nehodiace sa prečiarknite.</p>
') > 0;

-- VOP: new version, effective the day this runs
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, 'účinné od: 22. 10. 2026', CONCAT('účinné od: ', DATE_FORMAT(CURDATE(), '%e. %c. %Y'), ''))
WHERE cl.id_cms = 3 AND cl.link_rewrite = 'vseobecne-obchodne-podmienky'
  AND INSTR(cl.content COLLATE utf8mb4_bin, 'účinné od: 22. 10. 2026') > 0;

-- VOP: effective date
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, '<strong>Tieto VOP nadobúdajú účinnosť dňa 22. 10. 2026.</strong> Nahrádzajú znenie účinné od 24. 08. 2026, ktoré sa naďalej použije na zmluvy uzavreté na základe Objednávok odoslaných do 21. 10. 2026.', CONCAT('<strong>Tieto VOP nadobúdajú účinnosť dňa ', DATE_FORMAT(CURDATE(), '%e. %c. %Y'), '.</strong> Nahrádzajú znenie účinné od 22. 10. 2026, ktoré sa naďalej použije na zmluvy uzavreté na základe Objednávok odoslaných pred týmto dňom.'))
WHERE cl.id_cms = 3 AND cl.link_rewrite = 'vseobecne-obchodne-podmienky'
  AND INSTR(cl.content COLLATE utf8mb4_bin, '<strong>Tieto VOP nadobúdajú účinnosť dňa 22. 10. 2026.</strong> Nahrádzajú znenie účinné od 24. 08. 2026, ktoré sa naďalej použije na zmluvy uzavreté na základe Objednávok odoslaných do 21. 10. 2026.') > 0;

-- Returns page: real label of the withdrawal function
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, 'na stránke <a href="/module/adwear_withdrawal/form"><strong>Odstúpenie od zmluvy</strong></a> (bez prihlásenia; odkaz nájdete aj v pätičke každej stránky)', 'odkazom <a href="/module/adwear_withdrawal/form"><strong>„Odstúpiť od zmluvy tu“</strong></a> (bez prihlásenia; v pätičke každej stránky, na stránke Kontakt a pri objednávke v zákazníckom účte)')
WHERE cl.id_cms = 8 AND cl.link_rewrite = 'reklamacie-a-vratenie-tovaru'
  AND INSTR(cl.content COLLATE utf8mb4_bin, 'na stránke <a href="/module/adwear_withdrawal/form"><strong>Odstúpenie od zmluvy</strong></a> (bez prihlásenia; odkaz nájdete aj v pätičke každej stránky)') > 0;

-- Returns page: the model form is the PDF
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, '<li>vzorovým formulárom, ktorý je <a href="/content/3-vseobecne-obchodne-podmienky">Prílohou č. 1 Všeobecných obchodných podmienok</a>.</li>', '<li><a href="/modules/adwear_withdrawal/views/legal/vzorovy-formular-na-odstupenie-od-zmluvy.pdf">vzorovým formulárom na odstúpenie od zmluvy (PDF)</a>, ktorý dostanete aj ako prílohu e-mailu s potvrdením objednávky.</li>')
WHERE cl.id_cms = 8 AND cl.link_rewrite = 'reklamacie-a-vratenie-tovaru'
  AND INSTR(cl.content COLLATE utf8mb4_bin, '<li>vzorovým formulárom, ktorý je <a href="/content/3-vseobecne-obchodne-podmienky">Prílohou č. 1 Všeobecných obchodných podmienok</a>.</li>') > 0;

-- Returns page: point to the VOP in force, not the superseded 22. 10. 2026 version
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, '<strong>Všeobecných obchodných podmienkach</strong></a>, účinných od 22. 10. 2026.</p>', '<strong>Všeobecných obchodných podmienkach</strong></a> v platnom znení.</p>')
WHERE cl.id_cms = 8 AND cl.link_rewrite = 'reklamacie-a-vratenie-tovaru'
  AND INSTR(cl.content COLLATE utf8mb4_bin, '<strong>Všeobecných obchodných podmienkach</strong></a>, účinných od 22. 10. 2026.</p>') > 0;

-- Privacy policy: „Právo namietať“ in bold (GDPR čl. 21 ods. 4); the company's text is unchanged
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = REPLACE(cl.content, '<h3>Právo namietať</h3>
<p>Máte právo namietať, že spracúvame Vaše osobné údaje. Ak Vaše osobné údaje spracúvame v nasledovných prípadoch:</p>
<ul>
<li>z dôvodu nášho oprávneného záujmu,</li>
<li>vytvárania zákazníckeho profilu,</li>
<li>môžete namietať ich spracúvanie, ak máte na to osobné dôvody.</li>
</ul>
', '<h3>Právo namietať</h3>
<p><strong>Máte právo namietať, že spracúvame Vaše osobné údaje. Ak Vaše osobné údaje spracúvame v nasledovných prípadoch:</strong></p>
<ul>
<li><strong>z dôvodu nášho oprávneného záujmu,</strong></li>
<li><strong>vytvárania zákazníckeho profilu,</strong></li>
<li><strong>môžete namietať ich spracúvanie, ak máte na to osobné dôvody.</strong></li>
</ul>
')
WHERE cl.id_cms = 6 AND cl.link_rewrite = 'zasady-ochrany-osobnych-udajov'
  AND INSTR(cl.content COLLATE utf8mb4_bin, '<h3>Právo namietať</h3>
<p>Máte právo namietať, že spracúvame Vaše osobné údaje. Ak Vaše osobné údaje spracúvame v nasledovných prípadoch:</p>
<ul>
<li>z dôvodu nášho oprávneného záujmu,</li>
<li>vytvárania zákazníckeho profilu,</li>
<li>môžete namietať ich spracúvanie, ak máte na to osobné dôvody.</li>
</ul>
') > 0;

-- Newsletter note (NW_CONDITIONS)
UPDATE ps_configuration_lang cl
JOIN ps_configuration c ON c.id_configuration = cl.id_configuration
SET cl.value = 'Odber je dobrovoľný. Súhlas môžete kedykoľvek odvolať e-mailom na obchod@adwear.sk alebo, ak máte účet, v časti Osobné údaje.'
WHERE c.name = 'NW_CONDITIONS'
  AND cl.value COLLATE utf8mb4_bin = 'Odber je dobrovoľný. Súhlas môžete kedykoľvek odvolať v zákazníckom účte v časti Osobné údaje alebo e-mailom na obchod@adwear.sk.' COLLATE utf8mb4_bin;

-- Product page delivery label (in stock)
UPDATE ps_configuration_lang cl
JOIN ps_configuration c ON c.id_configuration = cl.id_configuration
SET cl.value = 'Dodanie do 2 – 5 pracovných dní'
WHERE c.name = 'PS_LABEL_DELIVERY_TIME_AVAILABLE'
  AND cl.value COLLATE utf8mb4_bin = 'Dodanie do 2 - 5 dní' COLLATE utf8mb4_bin;

-- Acknowledgement ticks off (the theme shows notice text instead)
UPDATE ps_psgdpr_consent c
JOIN ps_module m ON m.id_module = c.id_module
SET c.active = 0, c.date_upd = NOW()
WHERE m.name IN ('contactform', 'productcomments', 'ps_emailalerts')
  AND c.active = 1;

DELETE ms FROM ps_module_shop ms
JOIN ps_module m ON m.id_module = ms.id_module
WHERE m.name = 'ps_dataprivacy';

-- as core's Module::disable() leaves it once no shop has the module
UPDATE ps_module SET active = 0 WHERE name = 'ps_dataprivacy' AND active = 1;
