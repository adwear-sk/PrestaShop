-- GDPR documents of adwear s. r. o. (legal-gdpr-docs, 2026-12-18), published exactly as the company
-- wrote them (user decision; mistakes go back to the company as a separate list, not fixed here):
--   CMS 6 Zásady ochrany osobných údajov = "GDPR2 030 Zásady spracovania osobných údajov" + a
--         download block for the forms GDPR1 030a/b/c (original .docx files, served from
--         modules/adwear_withdrawal/views/legal/);
--   CMS 7 Zásady používania cookies = "GDPR1 031 Zásady používania súborov cookies".
-- The page text is the .docx text unchanged (checked word for word) except the contact: the shop's
-- obchod@adwear.sk and +421 947 948 180 replace info@adwear.sk and 0911771218 (owner 2026-12-18; the
-- company is asked to change its documents the same way). The markup follows the VOP and the
-- returns page: the document title is a bold subtitle line (the theme shows the CMS title as the page h1),
-- a separator before each section, the controller block in one paragraph, and paragraphs typed as
-- "- ..." / "1. ..." are real lists (the typed marker becomes the list marker).
-- Each update is keyed by id_cms and guarded by the page's Slovak slug, so a different page under that id
-- is left alone, and skips a page that already holds this version (its bold title line), so re-running
-- changes 0 rows and keeps later edits (2026-12-18-legal-texts.sql bolds „Právo namietať“ in CMS 6).
-- Titles and URLs stay as they are.

-- Zásady ochrany osobných údajov (GDPR2 030 + forms)
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = '<p><strong>Zásady spracovania osobných údajov a systém ochrany osobných údajov podľa nariadenia GDPR</strong></p>
<p>vypracované v súlade s nariadením Európskeho parlamentu a Rady (EÚ) 2016/679 o ochrane fyzických osôb pri spracúvaní osobných údajov a o voľnom pohybe takýchto údajov v zmysle článku 13 a 14 Nariadenia (ďalej len <strong>„GDPR“</strong>)  a zákonom č. 18/2018 Z. z. o ochrane osobných údajov (ďalej len <strong>„Zákon o ochrane osobných údajov“</strong>)</p>
<h3>Prevádzkovateľ:</h3>
<p>Názov spoločnosti: adwear s. r. o.<br />Adresa sídla: Staničná 659/7, 094 14 Sečovská Polianka<br />IČO: 56383410<br />V zastúpení: Štefan Ceľuch<br />Tel. č.:  +421 947 948 180<br />E – mail: obchod@adwear.sk</p>
<p>(ďalej len ako „<strong>Prevádzkovateľ</strong>“)</p>
<p>Prevádzkovateľ nemá povinnosť vymenovať/určiť  Zodpovednú Osobu.</p>
<div contenteditable="false"><hr /></div>
<h2>Základné pojmy</h2>
<p><strong>Osobnými údajmi</strong> sú údaje týkajúce sa identifikovanej fyzickej osoby, alebo identifikovateľnej fyzickej osoby, <strong>ktorú možno identifikovať priamo alebo nepriamo, najmä na základe všeobecne použiteľného identifikátora</strong>, iného identifikátora ako je napríklad meno, priezvisko, identifikačné číslo, lokalizačné údaje, alebo online identifikátor, alebo na základe jednej alebo viacerých charakteristík alebo znakov, ktoré tvoria jej fyzickú identitu, fyziologickú identitu, genetickú identitu, psychickú identitu, mentálnu identitu, ekonomickú identitu, kultúrnu identitu alebo sociálnu identitu.</p>
<p><strong>Spracúvanie osobných údajov</strong> je spracovateľská operácia alebo súbor spracovateľských operácií s osobnými údajmi alebo súbormi osobných údajov, najmä získavanie, zaznamenávanie, usporadúvanie, štruktúrovanie, uchovávanie, zmena, vyhľadávanie, prehliadanie, využívanie, poskytovanie prenosom, šírením alebo iným spôsobom, preskupovanie alebo kombinovanie, obmedzenie, vymazanie, bez ohľadu na to, či sa vykonáva automatizovanými prostriedkami alebo neautomatizovanými prostriedkami.</p>
<p><strong>Dotknutou osobou</strong> je každá fyzická osoba, ktorej osobné údaje sa spracúvajú.</p>
<p><strong>Prevádzkovateľom</strong> každý, kto sám alebo spoločne s inými určí účely a prostriedky spracúvania osobných údajov a spracúva osobné údaje vo vlastnom mene.</p>
<p><strong>Sprostredkovateľom</strong> každý, kto spracúva osobné údaje v mene prevádzkovateľa.</p>
<p><strong>Príjemcom</strong> je každý, komu sa osobné údaje poskytnú bez ohľadu na to, či je treťou stranou.</p>
<p><strong>Zodpovednou osobou</strong> osoba určená prevádzkovateľom alebo sprostredkovateľom, ktorá plní úlohy podľa tohto zákona.</p>
<p><strong>Profilovanie</strong> je akákoľvek forma automatizovaného spracúvania osobných údajov, ktoré pozostáva z použitia týchto osobných údajov na vyhodnotenie určitých osobných aspektov týkajúcich sa fyzickej osoby, predovšetkým analýzy alebo predvídania aspektov dotknutej fyzickej osoby súvisiacich s výkonnosťou v práci, majetkovými pomermi, zdravím, osobnými preferenciami, záujmami, spoľahlivosťou, správaním, polohou alebo pohybom.</p>
<p><strong>Pseudonymizácia</strong> je spracúvanie osobných údajov takým spôsobom, aby osobné údaje už nebolo možné priradiť konkrétnej dotknutej osobe bez použitia dodatočných informácií, pokiaľ sa takéto dodatočné informácie uchovávajú oddelene a vzťahujú sa na ne technické a organizačné opatrenia s cieľom zabezpečiť, aby osobné údaje neboli priradené identifikovanej alebo identifikovateľnej fyzickej osobe.</p>
<p><strong>Informačný systém</strong> je akýkoľvek usporiadaný súbor osobných údajov, ktoré sú prístupné podľa určených kritérií, bez ohľadu na to, či ide o systém centralizovaný, decentralizovaný alebo distribuovaný na funkčnom alebo geografickom základe.</p>
<p><strong>Tretia strana</strong> je fyzická alebo právnická osoba, orgán verejnej moci, agentúra alebo iný subjekt než dotknutá osoba, prevádzkovateľ, sprostredkovateľ a osoby, ktoré sú na základe priameho poverenia prevádzkovateľa alebo sprostredkovateľa poverené spracúvaním osobných údajov.</p>
<div contenteditable="false"><hr /></div>
<h2>Účel a právny základ spracúvania osobných údajov</h2>
<h3>Plnenie zákonnej povinnosti (článok 6 ods. 1 písm. c) GDPR)</h3>
<p><strong>Účtovníctvo a dane:</strong> Spracúvanie, vedenie a archivácia účtovných dokladov, faktúr, dobropisov a bankových výpisov v súlade so zákonom o účtovníctve a daňovými predpismi.</p>
<p><strong>Reklamácie, odstúpenie od zmluvy a práva dotknutých osôb:</strong> Vybavovanie reklamácií, vrátenia tovaru a žiadostí dotknutých osôb podľa čl. 15 až 22 GDPR v súlade so zákonom č. 108/2024 Z. z. o ochrane spotrebiteľa, Občianskym a Obchodným zákonníkom.</p>
<p><strong>Evidencia korešpondencie a archivácia:</strong> Vedenie evidencie prijatej a odoslanej pošty (fyzickej aj elektronickej) a archivácia zákonom určených záznamov podľa zákona o archívoch a registratúrach.</p>
<h3>Plnenie zmluvy a predzmluvné vzťahy (článok 6 ods. 1 písm. b) GDPR)</h3>
<p><strong>Vybavenie objednávok tovaru (B2C aj B2B):</strong> Spracúvanie osobných údajov fyzických osôb (spotrebiteľov) a kontaktných osôb firemných zákazníkov nevyhnutných na uzavretie kúpnej zmluvy, spracovanie a doručenie objednávky textilu, párovanie platieb a súvisiacu komunikáciu.</p>
<p><strong>Potlač a personalizácia textilu:</strong> Spracúvanie údajov poskytnutých prostredníctvom formulára pre objednávku potlače (e-mailová adresa, kontaktné údaje a nahraté súbory – logá, grafiky, mená alebo iné podklady) na účely vypracovania cenovej ponuky, grafického návrhu a samotnej realizácie personalizovanej zákazky.</p>
<p><strong>Zákaznícky účet (registrácia):</strong> Vytvorenie a správa používateľského účtu na stránke adwear.sk, ukladanie dodacích a fakturačných údajov a sprístupnenie histórie objednávok.</p>
<p><strong>Sledovanie objednávok pre návštevníkov:</strong> Overenie a zobrazenie aktuálneho stavu objednávky pre neregistrovaných návštevníkov na základe zadaného kódu objednávky a e-mailovej adresy.</p>
<p><strong>Dodávateľské vzťahy:</strong> Uzatváranie a plnenie zmlúv s dodávateľmi textilu, materiálov a služieb.</p>
<h3>Oprávnený záujem (článok 6 ods. 1 písm. f) GDPR)</h3>
<p><strong>Priamy marketing pre existujúcich zákazníkov:</strong> Zasielanie noviniek (newslettera) a ponúk týkajúcich sa obdobného tovaru a služieb existujúcim zákazníkom v súlade s § 116 zákona č. 452/2021 Z. z. o elektronických komunikáciách. Proti tomuto spracúvaniu máte právo kedykoľvek namietať a z odberu sa jednoducho odhlásiť.</p>
<p><strong>Správa pohľadávok, sťažnosti a obhajoba právnych nárokov:</strong> Evidencia a vymáhanie neuhradených pohľadávok, prešetrovanie sťažností a podnetov a preukazovanie, uplatňovanie alebo obhajovanie právnych nárokov prevádzkovateľa.</p>
<p><strong>Zákaznícka podpora, propagácia a bezpečnosť webu:</strong> Zodpovedanie dopytov, prevádzkovanie profilov e-shopu na sociálnych sieťach, prezentácia referencií a zabezpečenie technickej bezpečnosti webovej stránky.</p>
<h3>Súhlas dotknutej osoby (článok 6 ods. 1 písm. a) GDPR)</h3>
<p><strong>Odber noviniek (Newsletter):</strong> Zasielanie reklamných a informačných e-mailov (novinky, akcie, zľavy) návštevníkom stránky, ktorí sa na odber prihlásili dobrovoľne a zatiaľ nie sú zákazníkmi e-shopu. Súhlas je možné kedykoľvek odvolať kliknutím na odhlasovací odkaz v každom e-maile alebo kontaktovaním prevádzkovateľa.</p>
<div contenteditable="false"><hr /></div>
<h2>Doba uchovávania</h2>
<p>Osobné údaje sú uchovávané výlučne po dobu nevyhnutnú na dosiahnutie účelu spracúvania, na výkon práv a povinností vyplývajúcich zo zmluvných vzťahov a následne počas lehôt určených osobitnými právnymi predpismi. Napríklad:</p>
<p><strong>Účtovné a daňové doklady</strong> (faktúry, dobropisy, bankové výpisy): uchovávajú sa <strong>10 rokov</strong> nasledujúcich po roku, ktorého sa týkajú (podľa zákona o účtovníctve).</p>
<p><strong>Objednávky, reklamácie a podklady pre potlač</strong> (vrátane nahratých súborov a grafík): uchovávajú sa po dobu vybavenia objednávky a následne po dobu trvania záručnej doby a zákonných premlčacích lehôt na ochranu právnych nárokov (štandardne <strong>3 až 5 rokov</strong>). Pri nerealizovaných dopytoch z formulára pre potlač sa údaje a súbory uchovávajú najviac <strong>1 rok</strong> od poslednej komunikácie.</p>
<p><strong>Zákaznícky účet:</strong> uchováva sa po dobu trvania registrácie, najdlhšie do zrušenia účtu zo strany zákazníka (prípadne do vymazania z dôvodu dlhodobej neaktivity).</p>
<p><strong>Newsletter a marketingová komunikácia:</strong> údaje spracúvané na základe súhlasu sa uchovávajú do jeho odvolania; pri existujúcich zákazníkoch do momentu odhlásenia sa z odberu (vznesenia námietky).</p>
<div contenteditable="false"><hr /></div>
<h2>Príjemcovia osobných údajov</h2>
<p><strong>Orgány verejnej moci:</strong> Finančná správa SR, Slovenská obchodná inšpekcia (SOI), Úrad na ochranu osobných údajov SR, súdy, exekútori a orgány činné v trestnom konaní (ak nám to ukladá zákon).</p>
<p><strong>Sprostredkovatelia (na základe zmluvy podľa čl. 28 GDPR):</strong> Externí partneri, ktorí pre e-shop zabezpečujú nevyhnutné služby – najmä externá účtovná spoločnosť, poskytovatelia IT, webhostingu a e-shopového riešenia, poskytovatelia e-mailových a newsletterových nástrojov, prípadne zmluvní subdodávatelia zabezpečujúci potlač alebo výšivku textilu.</p>
<p><strong>Samostatní prevádzkovatelia (tretie strany):</strong> Bankové inštitúcie a poskytovatelia platobných brán (pri realizácii a párovaní platieb), kuriérske a poštové spoločnosti (doručenie tovaru), poisťovne a právni zástupcovia.</p>
<p><strong>Spoloční prevádzkovatelia:</strong> Prevádzkovatelia sociálnych sietí (napr. Meta Platforms Ireland Limited – Facebook/Instagram) výlučne pri interakcii s profilmi e-shopu.</p>
<div contenteditable="false"><hr /></div>
<h2>Automatizované rozhodovanie a profilovanie</h2>
<p>Vaše osobné údaje nie sú predmetom automatizovaného individuálneho rozhodovania ani profilovania v zmysle článku 22 Nariadenia GDPR.</p>
<div contenteditable="false"><hr /></div>
<h2>Cezhraničný prenos do tretích krajín</h2>
<p>Prenos osobných údajov do tretích krajín mimo EÚ/EHP sa v rámci hlavnej činnosti e-shopu nevykonáva. K prípadnému prenosu do USA môže dochádzať výlučne pri využívaní cloudových a e-mailingových nástrojov globálnych poskytovateľov (napr. Meta, Google, Microsoft). Takýto prenos je zabezpečený primeranými zárukami v súlade s kapitolou V GDPR, najmä prostredníctvom rozhodnutia Európskej komisie o primeranosti (EU–US Data Privacy Framework) a štandardných zmluvných doložiek.</p>
<div contenteditable="false"><hr /></div>
<h2>Podmienky zabezpečenia osobných údajov</h2>
<p>Prevádzkovateľ prehlasuje, že prijal vhodné personálne, technické a organizačné opatrenia k zabezpečeniu ochrany osobných údajov.</p>
<p>Prevádzkovateľ prijal technické opatrenia na zabezpečenie dátových úložísk a úložísk osobných údajov v spisovej podobe.</p>
<p>Prevádzkovateľ prehlasuje, že k osobným údajom majú prístup výlučne ním poverené osoby.</p>
<div contenteditable="false"><hr /></div>
<h2>Vaše práva:</h2>
<h3>Právo na prístup k údajom</h3>
<p>Máte právo vedieť, či spracúvame Vaše osobné údaje. Pokiaľ ich spracúvame, môžete nás požiadať o prístup k nim. Na základe Vašej žiadosti vydáme potvrdenie s informáciami o spracúvaní Vašich osobných údajov.</p>
<h3>Právo na opravu</h3>
<p>Máte právo na to, aby Vaše osobné údaje, ktoré spracúvame, boli správne, úplné a aktuálne. Pokiaľ sú Vaše osobné údaje nesprávne alebo neaktuálne, môžete nás požiadať o opravu alebo doplnenie.</p>
<h3>Právo na vymazanie (právo „na zabudnutie“)</h3>
<p>Za určitých okolností máte právo, aby sme Vaše osobné údaje vymazali. O vymazanie Vašich údajov nás môžete požiadať kedykoľvek. Vaše osobné údaje vymažeme, ak:</p>
<ul>
<li>osobné údaje už nie sú potrebné na účely, na ktoré sa získavali alebo inak spracúvali;</li>
<li>dotknutá osoba odvolá súhlas, pokiaľ sa spracúvanie vykonáva na základe súhlasu dotknutej osoby,</li>
<li>dotknutá osoba namieta voči spracúvaniu,</li>
<li>osobné údaje sa spracúvali nezákonne,</li>
<li>osobné údaje musia byť vymazané, aby sa tým splnila zákonná povinnosť,</li>
<li>ak ste dieťa, príp. rodič dieťaťa, ktoré súhlasilo so spracúvaním osobných údajov cez internet.</li>
</ul>
<h3>Právo na obmedzenie spracúvania</h3>
<p>Môžete nás požiadať, aby sme obmedzili spracúvanie vašich osobných údajov. Pokiaľ Vašej žiadosti vyhovieme, Vaše osobné údaje budeme iba uchovávať a ďalej s nimi pracovať nebudeme. K obmedzeniu spracúvania Vašich údajov dôjde, ak</p>
<ul>
<li>nám oznámite, že Vaše osobné údaje sú nesprávne, a to až dokým neoveríme ich správnosť,</li>
<li>spracúvame Vaše osobné údaje nezákonne, avšak Vy nesúhlasíte s ich vymazaním a na miesto toho žiadate, aby sme spracúvanie Vašich osobných údajov len obmedzili,</li>
<li>Vaše údaje už nepotrebujeme, ale potrebujete ich Vy na preukázanie, uplatňovanie alebo obhajovanie svojich práv</li>
<li>namietate voči spracúvaniu Vašich osobných údajov, a to až kým neoveríme, či naše oprávnené záujmy prevažujú nad vašimi dôvodmi.</li>
</ul>
<h3>Právo na prenosnosť údajov</h3>
<p>Máte právo žiadať, aby sme Vám poskytli Vaše osobné údaje v elektronickej forme (napr. súbor XML alebo CSV), ktorá Vám umožní ľahko si preniesť údaje do inej spoločnosti. Tiež nás môžete požiadať, aby sme Vaše osobné údaje preniesli vybranej spoločnosti priamo my. Vašej žiadosti vyhovieme v prípade, že ste nám poskytli osobné údaje priamo Vy a dali ste nám na ich spracúvanie súhlas.</p>
<h3>Právo namietať</h3>
<p>Máte právo namietať, že spracúvame Vaše osobné údaje. Ak Vaše osobné údaje spracúvame v nasledovných prípadoch:</p>
<ul>
<li>z dôvodu nášho oprávneného záujmu,</li>
<li>vytvárania zákazníckeho profilu,</li>
<li>môžete namietať ich spracúvanie, ak máte na to osobné dôvody.</li>
</ul>
<h3>Právo na to, aby sa na Vás nevzťahovalo automatizované individuálne rozhodovanie vrátane profilovania</h3>
<p>máte právo, aby sa na Vás nevzťahovalo rozhodnutie, ktoré je založené výlučne na automatizovanom spracúvaní a má právne účinky, ktoré sa Vás týkajú alebo Vás podobne významne ovplyvňujú.</p>
<p>Vaše právo zahŕňa:</p>
<ul>
<li>právo na ľudský zásah zo strany prevádzkovateľa</li>
<li>právo vyjadriť Vaše stanovisko</li>
<li>právo napadnúť takéto rozhodnutie</li>
</ul>
<p>výnimky z tohto práva sú možné v prípade ak je rozhodnutie:</p>
<ul>
<li>nevyhnuté na uzavretie alebo plnenie zmluvy</li>
<li>povolené právom Únie alebo členského štátu</li>
<li>založené na výslovnom súhlase</li>
</ul>
<h3>Právo odvolať súhlas</h3>
<p>ak prevádzkovateľ spracúva Vaše osobné údaje na základe súhlasu/výslovného súhlasu, máte právo kedykoľvek tento súhlas odvolať</p>
<h3>Právo podať návrh na začatie konania o ochrane osobných údajov</h3>
<p>Ak sa domnievate, že vaše osobné údaje sú spracúvané nespravodlivo alebo nezákonne, máte právo podať sťažnosť (návrh na začatie konania) dozornému orgánu, ktorým je: Úrad na ochranu osobných údajov Slovenskej republiky, Galvaniho Business Centrum II, Galvaniho 7/B, 821 04 Bratislava Tel.: +421 /2/ 3231 3214 Email: <a href="mailto:statny.dozor@pdp.gov.sk">statny.dozor@pdp.gov.sk</a> Web: <a href="https://dataprotection.gov.sk/" target="_blank" rel="noopener">https://dataprotection.gov.sk</a>“</p>
<div contenteditable="false"><hr /></div>
<h2>Ako môžete tieto práva vykonávať?</h2>
<p>S Vašou žiadosťou sa môžete na nás obrátiť niektorým z týchto spôsobov:</p>
<p>mailom: obchod@adwear.sk</p>
<p>telefonicky: +421 947 948 180</p>
<p>alebo poštou na korešpondenčnú adresu: Staničná 659/7, 094 14 Sečovská Polianka</p>
<p>Tieto Zásady ochrany osobných údajov nadobúdajú platnosť a účinnosť ich zverejnením na Webovom sídle.</p>
<div contenteditable="false"><hr /></div>
<h2>Formuláre na stiahnutie</h2>
<ul>
<li><a href="/modules/adwear_withdrawal/views/legal/gdpr-030a-ziadost-dotknutej-osoby.docx" download>Žiadosť dotknutej osoby na uplatnenie jej práv</a> (DOCX)</li>
<li><a href="/modules/adwear_withdrawal/views/legal/gdpr-030b-namietanie-spracuvania.docx" download>Namietanie spracúvania osobných údajov dotknutou osobou</a> (DOCX)</li>
<li><a href="/modules/adwear_withdrawal/views/legal/gdpr-030c-odvolanie-suhlasu.docx" download>Odvolanie súhlasu so spracúvaním osobných údajov</a> (DOCX)</li>
</ul>
'
WHERE cl.id_cms = 6 AND cl.link_rewrite = 'zasady-ochrany-osobnych-udajov'
  AND INSTR(cl.content COLLATE utf8mb4_bin, '<p><strong>Zásady spracovania osobných údajov a systém ochrany osobných údajov podľa nariadenia GDPR</strong></p>') = 0;

-- Zásady používania cookies (GDPR1 031)
UPDATE ps_cms_lang cl
JOIN ps_lang l ON l.id_lang = cl.id_lang AND l.iso_code = 'sk'
SET cl.content = '<p><strong>Zásady používania súborov cookies</strong></p>
<p>v zmysle zákona č. 452/2021 Z. z. o elektronických komunikáciách, Nariadenia Európskeho parlamentu a Rady (EÚ) 2016/679 z 27. apríla 2016 o ochrane fyzických osôb pri spracúvaní osobných údajov a o voľnom pohybe takýchto údajov, ktorým sa zrušuje smernica 95/46/ES (ďalej len „Nariadenie“).</p>
<h3>Prevádzkovateľ:</h3>
<p>Názov spoločnosti: <strong>adwear s. r. o.</strong><br />Adresa sídla: Staničná 659/7, 094 14 Sečovská Polianka<br />IČO: 56383410<br />V zastúpení: Štefan Ceľuch<br />Tel. č.:  +421 947 948 180<br />E – mail: obchod@adwear.sk</p>
<p><strong>(</strong>ďalej len <strong>„Prevádzkovateľ“)</strong></p>
<div contenteditable="false"><hr /></div>
<h2>Článok 1</h2>
<h3>Právny základ používania cookies</h3>
<ol start="1">
<li>V zmysle § 109 ods. 8 zákona č. 452/2021 Z. z. o elektronických komunikáciách je každý, kto ukladá alebo získava prístup k informáciám uloženým v koncovom zariadení užívateľa, na to oprávnený iba ak dotknutý užívateľ udelil preukázateľný súhlas. To nebráni technickému uloženiu údajov alebo prístupu k nim, ktorých jediným účelom je prenos alebo uľahčenie prenosu správy prostredníctvom siete, alebo ak je to bezpodmienečne potrebné na poskytnutie služby informačnej spoločnosti, ktorú užívateľ výslovne požaduje.</li>
<li>Právnym základom spracúvania osobných údajov v prípade voliteľných cookies (analytických a marketingových) je váš súhlas v zmysle čl. 6 ods. 1 písm. a) Nariadenia GDPR.</li>
<li>Pre nevyhnutné (technické) cookies je právnym základom oprávnený záujem Prevádzkovateľa v zmysle čl. 6 ods. 1 písm. f) Nariadenia GDPR na zabezpečení riadneho fungovania, nákupného procesu a bezpečnosti webovej stránky (súhlas sa v tomto prípade nevyžaduje).</li>
</ol>
<div contenteditable="false"><hr /></div>
<h2>Článok 2</h2>
<h3>Čo sú cookies</h3>
<ol>
<li><strong>Cookies</strong> sú malé textové súbory, ktoré webová stránka pri jej prehliadaní ukladá vo vašom počítači alebo mobilnom zariadení. Rozlišujeme:
<ul>
<li><strong>Relačné (dočasné):</strong> Vymažú sa hneď po zatvorení prehliadača.</li>
<li><strong>Trvalé:</strong> Zostávajú v zariadení až do uplynutia ich platnosti alebo kým ich manuálne nevymažete.</li>
<li><strong>Vlastné (First-party):</strong> Nastavujeme ich priamo my.</li>
<li><strong>Tretích strán (Third-party):</strong> Nastavujú ich naši partneri (napr. Google, Facebook).</li>
</ul>
</li>
</ol>
<div contenteditable="false"><hr /></div>
<h2>Článok 3</h2>
<h3>Prehľad používaných súborov cookies</h3>
<p>V základnom nastavení (bez udelenia súhlasu s voliteľnými kategóriami) ukladá e-shop <a href="http://www.adwear.sk" target="_blank" rel="noopener">www.adwear.sk</a>  výlučne nasledujúce nevyhnutné vlastné súbory cookies:</p>
<div class="table-responsive"><table class="table table-bordered"><thead><tr><th><strong>Názov súboru cookie</strong></th><th><strong>Poskytovateľ / Doména</strong></th><th><strong>Kategória</strong></th><th><strong>Účel</strong></th><th><strong>Doba platnosti</strong></th></tr></thead><tbody><tr><td data-label="Názov súboru cookie">cc_cookie</td><td data-label="Poskytovateľ / Doména">.www.adwear.sk (vlastné)</td><td data-label="Kategória">Nevyhnutné</td><td data-label="Účel">Ukladá stav a preferencie súhlasu používateľa s používaním súborov cookies (cookie lišta), čas udelenia súhlasu a zvolený jazyk.</td><td data-label="Doba platnosti">1 rok</td></tr><tr><td data-label="Názov súboru cookie">PHPSESSID</td><td data-label="Poskytovateľ / Doména">www.adwear.sk (vlastné)</td><td data-label="Kategória">Nevyhnutné</td><td data-label="Účel">Identifikuje aktuálnu reláciu (session) používateľa na serveri; nevyhnutné pre zachovanie stavu pri prechádzaní stránok e-shopu.</td><td data-label="Doba platnosti">cca 13 mesiacov (400 dní)</td></tr><tr><td data-label="Názov súboru cookie">PrestaShop-* (napr. PrestaShop-929a5fa...)</td><td data-label="Poskytovateľ / Doména">.www.adwear.sk (vlastné)</td><td data-label="Kategória">Nevyhnutné</td><td data-label="Účel">Technický súbor e-shopovej platformy PrestaShop, ktorý ukladá informácie o relácii zákazníka (obsah nákupného košíka, prihlásenie do účtu, zvolená mena a jazyk).</td><td data-label="Doba platnosti">20 – 21 dní</td></tr></tbody></table></div>
<div contenteditable="false"><hr /></div>
<h2>Článok 4</h2>
<h3>Správa súhlasov a nastavenia</h3>
<ol>
<li>Pri prvej návšteve sa zobrazí <strong>cookie banner</strong>. Predvolene sú všetky voliteľné cookies vypnuté.</li>
<li><strong>Udelenie súhlasu:</strong> Súhlas udeľujete aktívnym kliknutím na tlačidlo „Súhlasím“ alebo výberom konkrétnych kategórií.</li>
<li><strong>Odvolanie súhlasu:</strong> Kedykoľvek môžete svoje preferencie zmeniť kliknutím na ikonu cookies v dolnom rohu stránky.</li>
</ol>
<div contenteditable="false"><hr /></div>
<h2>Článok 5</h2>
<h3>Kontrola a mazanie cookies</h3>
<p>Súbory cookies, ktoré už sú uložené v zariadení, môžete kedykoľvek vymazať v nastaveniach svojho webového prehliadača:</p>
<ul>
<li><a href="https://support.google.com/chrome/answer/95647?hl=sk" target="_blank" rel="noopener">Google Chrome</a></li>
<li><a href="https://www.google.com/search?q=https://support.mozilla.org/sk/kb/povolenie-a-zakazanie-cookies" target="_blank" rel="noopener">Mozilla Firefox</a></li>
<li><a href="https://www.google.com/search?q=https://support.microsoft.com/sk-sk/microsoft-edge/odstr%C3%A1nenie-s%C3%BAborov-cookie-v-prehliada%C4%8Di-microsoft-edge-63947406-40ac-c3b8-57b9-2a346d299de4" target="_blank" rel="noopener">Microsoft Edge</a></li>
<li><a href="https://support.apple.com/sk-sk/HT201265" target="_blank" rel="noopener">Safari (iOS)</a></li>
</ul>
<p>Podrobné návody nájdete na stránkach podpory jednotlivých prehliadačov alebo na aboutcookies.org.</p>
<div contenteditable="false"><hr /></div>
<h2>Článok 6</h2>
<h3>Hlavné cookies a cookies tretích strán</h3>
<p>V prípade udelenia vášho súhlasu v príslušných kategóriách môžeme využívať služby partnerov ako Google (Analytics, Ads) a Meta (Facebook Pixel). Tieto tretie strany môžu spracúvať údaje podľa vlastných zásad ochrany súkromia. Odporúčame vám oboznámiť sa so zásadami týchto partnerov priamo v nastaveniach vášho používateľského účtu u daného poskytovateľa.</p>
<div contenteditable="false"><hr /></div>
<h2>Článok 7</h2>
<h3>Zmeny a kontakt</h3>
<p>Tieto zásady pravidelne aktualizujeme. Aktuálna verzia je vždy zverejnená na tejto stránke. V prípade otázok nás kontaktujte na e-maile: <strong>obchod@adwear.sk</strong>.</p>
'
WHERE cl.id_cms = 7 AND cl.link_rewrite = 'zasady-pouzivania-cookies'
  AND INSTR(cl.content COLLATE utf8mb4_bin, '<p><strong>Zásady používania súborov cookies</strong></p>') = 0;
