# Pracovní poznámky

Deník práce na webu, aby šlo navázat z jakéhokoli zařízení. Nejnovější nahoře.
Na konci každé session: co je hotové, co je rozdělané, co dál.

## Rozdělané / další kroky
- [ ] **Úklid po starém FTP:** staré účty FTP na původním hostingu zrušit, hlavně `w395099_data` (secrets `FTP_*` jsou z obou rep smazané).
- [ ] **DNS pro poštu** (zóna je u Wedosu): chybí DKIM `p01._domainkey` (CNAME → `p01._domainkey.vedos.email`) a v SPF `include:_spf.vedos.email`
  (celé: `v=spf1 mx include:_spf.wedos.com include:_spf.vedos.email ~all`). Nastavit v administraci, nebo odpovědět na e-mail Wedosu, ať to doplní.
- [ ] **Po přesunu vyzkoušet naostro:** zkušební objednávka na vlastní e-mail (přijde potvrzení? v Gmailu „Zobrazit originál“ = SPF a DKIM PASS). Od přesunu zatím žádná nová nepřišla.
  Z provozního logu (1. 1.) je vidět, že odesílání e-mailů i zpracování upozornění z banky na novém serveru funguje.
- [ ] **MCP & AI v administraci Wedosu** (konektor pro Claude) – zvažováno 1. 1., zatím ne: nasazování z GitHubu nenahradí a podle popisu umí číst, zapisovat i mazat
  soubory webu, tedy i objednávky v `api/data`. Ani „Git deploy“ Wedosu se nehodí: neumí sestavení (npm) a nasazoval by do složky, kde jsou i data.
- [ ] **Etikety moštů** (`react-verze/etikety.html`, arch Avery 3475, nasazeno 31. 10.): návrh „Čistá bílá“ z konceptů a poroty.
  Na etiketě je název, zákonný název, složení s podílem, trvanlivost, objem, QR kód na e-shop a Pavel Holub s adresou. Věta o lhůtě po otevření je od 4. 11. pryč.
  SISPO, telefon a e-mail jsou pryč. Názvy a složení jsou v `src/etikety.js` (`PRICHUTE`), podíly v `src/data.js` (`OBSAH.mosty`, stejná čísla tiskne ceník a ukazuje web). Panel hlásí, co ještě chybí.
  Tisk se zastaví jen u 3 l bez data, u příchuti bez záznamu v `PRICHUTE`, u řádku nebo razítka, které by vjely do QR kódu, a dokud se nenačte písmo. Svislé polohy etikety jsou v celých px, jinak se rozestupy liší podle řádku archu.
  **Čeká na moštárnu (písemně):** přímo lisováno bez vody, cukru a aromat; v jaké podobě je příchuť; skutečné podíly místo odhadů (Vánoční 16 % višní a 8 % třešní má zatím jen od majitele, k tomu složení směsi koření: celer nebo hořčice by se musely ve Složení zvýraznit, souhrnné „koření“ jen do 2 %);
  zda se skořice a květ louhují přímo ve šťávě (99 % platí jen bez přidané vody, asi do 1 kg suroviny na 100 kg šťávy);
  receptura skořice, květu bezu a Vánočního; výživové údaje na 100 ml; razítko na 5 l (stěna, den a měsíc, nebo jen
  měsíc a rok); datum pro 3 l ke každé várce; siřičitany u limetky. Výživové údaje se na etiketu nevejdou: až budou čísla, přidat druhou etiketu
  na stejnou stěnu, nebo si od SZPI (Tábor) nechat písemně potvrdit výjimku. Na skutečné archy farma tiskne od 6. 11. (viz Sharp níže), sken QR kódu telefonem zatím nikdo nepotvrdil.
  Bez věty o otevření je riziko střední (rešerše 4. 11.): levná náprava je „Po otevření uchovávejte v chladničce.“ jinde na krabici (předtisk, druhá etiketa, razítko), lhůta s číslem jen písemně od moštárny.
- [ ] **Tisk etiket na Sharp MX-3640 (farma):** Lukášovi se 6. 11. od 3. archu za sebou maže toner a jsou dvojité obrazy, po 2 arších to jde.
  Rešerše 8. 11. (příručka MX-2640N/3140N/3640N, ověřeno druhým agentem): štítky a lesklý papír jen z ručního podavače, lícem dolů, zásuvka typ štítky ani nenabízí.
  Typ musí být stejný na tiskárně (Settings → System Settings → Paper Tray Settings → ruční podavač → Labels, česky nejspíš „Samolepky“; „Štítkový papír“ jsou rozdružovače)
  i v ovladači (Chrome: Ctrl+Shift+P → Předvolby → Paper: Bypass Tray + Labels), jinak tiskárna úlohu nevytiskne. Bez toho jdou archy jako obyčejný papír (výchozí u zásuvky i podavače,
  Chrome bere výchozí předvolby ovladače) s teplem fixace na 60–89 g/m², nejspíš proto se toner nezapeče. Když se i s Labels stírá, zkusit Heavy paper 1.
  Lesklé archy nejsou Avery 3475: na obalu ověřit „Laser“, lesklá média pro inkoust Sharp zakazuje. Čištění fixace: Device Control → Fusing Cleaning Mode (heslo správce).
  Duchové i na obyčejném papíře se správným typem = servis. Náhrada 70 × 36 mm: Avery 3475, HERMA 4453, Rayfilm R0100.0527A (matné), lesklé pro laser Rayfilm R0119.0527A,
  do vlhka laserová fólie Rayfilm R0502/R0503.0527A.
  **5. 12.:** archy jsou Rayfilm R0100.0527A (matné, laser, stejné rozložení jako Avery 3475). Na PC s uživatelem `info` je tiskárna **SHARP MX-3640N ETIKETY**
  (stejný ovladač PCL6 a IP 192.168.0.226, výchozí boční zásobník a jednostranně; Typ papíru Štítky jde nastavit jen ručně v Předvolbách tisku, PrintTicket ho nemá).
  Běžná SHARP MX-3640N PCL6 zůstala beze změny. Na tiskárně měl ruční podavač pořád typ Obyčejný (http://192.168.0.226 → Stav zařízení), přepnout na panelu.
  V Edge byl v okně tisku papír A3: stránka A4 se pak vycentruje, etikety vyšly zmenšené uprostřed listu. **Čeká:** zkouška na A4 se Štítky, 5 archů za sebou.
- [ ] **Texty webu k moštům** podle rešerše z 31. 10., čeká na rozhodnutí: pryč „bez přidaného cukru“, „bez konzervantů“, „domácí“, „čerstvě
  lisovaná“, „lisujeme“; cena za litr na webu a v ceníku; v e-shopu u každé příchutě údaje o potravině (čl. 14 nařízení 1169/2011). Při přejmenování
  nechat `druhNazev: 'Mošty'`, jinak `sazba_radku()` v `_spolecne.php` počítá 12 % DPH místo 21 %, a upravit `katalog.js` ř. 144, `cenik.js` ř. 39–45 a klíč v `PRICHUTE` v `etikety.js` (jinak se příchuť přestane tisknout).
- [ ] **EET 2.0 od 1. 1. 2027** – zákon č. 180/2026 Sb. (vyhlášen 7. 10. 2026, bez novel a bez návrhu u ÚS k 29. 11.). Rozhodnuto 27. 10.: výjimka pro prvovýrobu není, EET OFF ne (plátce DPH), Rakousko se neeviduje. Evidují se platby na místě: **ze dvora** a **při rozvozu** (hotově, QR u auta). Stánek zatím ne. Eviduje táta, později musí jít přidat další (Lukáš, Denis) – vlastní přihlášení, u každé evidence kdo.
  **Oprava podle rešerše 29. 11.** (ověřeno na eet.gov.cz a psp.cz): povinnost platí už **od 1. 1.**, „ostrý provoz 1. 2.“ je ze starých materiálů FS; v lednu FS jen „nebude vymáhat“ (prohlášení MF 2. 11. a ministryně 19. 11., ne zákon, celní správa se nevyjádřila). **Účtenka se nemění** – EET 2.0 žádné FIK/BKP nepředepisuje, odpověď vrací POK (lze dobrovolně tisknout). Posílá se jen celková částka vč. DPH, bez rozpisu 12/21 % a bez způsobu platby.
  Eviduje se hotovost vždy a karta/QR/převod zaplacený na místě (dvůr, vyzvednutí, u auta). Neeviduje se platba předem z domova (e-shop převodem/QR) ani faktura převodem. Doplatek na místě = jen doplatek. QR u auta: tržba vzniká, když ho zákazník zaplatí, ne až při spárování z banky (`platby.php` je pozdě) → evidovat při ukázání QR, nezaplacené stornovat. Evidence předem při sestavení rozvozu je přípustná (FS dotaz 588), jinak jen online a při výpadku do 48 h.
  Jednotky v DIS+: farma (provozovna, tržby ANO), auto rozvozu (dopravní prostředek + SPZ; nejasné, ověřit na lince FS 953 109 109), web e-shopu (tržby NE). Certifikát zdarma (.p12, 366 dní) → `api/data/` přes `data-serveru.sh`, heslo v `nastaveni.php`, nikdy do repa. Playground (SOAP v4, eet.gov.cz Vývojáři) má sdílené testovací certifikáty, napojení jde vyvíjet i bez certifikátu farmy.
  MOJE eet od 1. 12. (2 jednotky, 4 pracovníci, 42 položek, neumí DPH) = záloha. Pokuta až 500 000 Kč (§ 24). Sleva na dani až 5 000 Kč v přiznání za 2027. Zvážit výchozí platbu v e-shopu „Převodem předem“ (dnes `prevzeti`, `Pokladna.jsx` ř. 139) – méně evidovaných tržeb.
  Plán: v přehledu objednávek „Zaplaceno na místě“ → zpráva EET (zrušení → storno) + nový „Prodej ze dvora“ (částka, DPH ovoce 12 % / mošty 21 % pro vlastní doklady). **Čeká:** má táta EET v DIS+ aktivované, jednotky oznámené a certifikát (plán byl 1. 11.)? Do poloviny 12. rozhodnout: vlastní napojení, nebo jen MOJE eet.
- [ ] **Objednávky mimo oblast rozvozu:** e-shop je přijme s poznámkou „Mimo oblast rozvozu – termín dovozu zákazníkovi potvrďte telefonem“. V listopadu musela být taková objednávka (Táborsko) zrušena a peníze vráceny. Návrh: mimo oblast nabídnout jen vyzvednutí na farmě. Čeká na rozhodnutí.
- [ ] **Upozornění na telefonu:** na tátově iPhonu (aplikace z plochy) přihlásit heslem, Nastavení → Zapnout upozornění → Poslat zkušební. Ověřit, že dorazí.
**Další krok:** další zdražení moštů (návrh níže) čeká na rozhodnutí táty a Lukáše – 17. 10.: „zatím jak chtěl Lukáš“.
Nic rozpracovaného v kódu není, main = produkce je čistá.

- [ ] **Ceny moštů** – platí od 17. 10. 2026 podle Lukáše: jablko 160/110 · hruška-řepa-mrkev 170/120 · skořice-bez-
  limetka(vyprodaná)-zázvor 180/125 · višeň-červený rybíz 190/130 · Vánoční mošt 240/170 · rakytník 250/175; černý rybíz
  letos nebude (smazán). Můj návrh dalšího zdražení: 180/125 · 195/135 · 205/140 · 215/150 · Vánoční 240/170 · rakytník 260/185.
  Průzkum 10. 10. 2026 (workflow s kritikem): Holub je nejlevnější z nalezených farem.
  Konkurence 5 l / 3 l: Lhenická ovocná šťáva (soused, ovocnastava.cz) jablko 200 / 110 za 2,5 l, skořice a zázvor 230,
  rakytník 270, višeň 200 · Moštárna Pacov 190 / 130 · Frydrych 190 / 120, ochucené 3 l 150 · Sady Nebílovy 199 / 145,
  směsi 239 · Úherce 210 / 150 · Zelený košík (ČB, BIO) 3 l 210. Levné: Steinocher 150 (2025, neověřeno), Katovice 135,
  akce řetězců 139–150. Ovoce: jablka nechat (farma 28, e-shop 40),
  hrušky farma 32, e-shop 55. Lisujeme v moštárně, jsme plátci DPH (mošt 21 %, ovoce 12 %).
  Moštárna: 5 l za 91 Kč vč. obalu (uživatel 31. 10., nejspíš s DPH = 75 Kč bez DPH; 8 kg jablek na 5 l, moštová jablka jinak 3–5 Kč/kg) → marže 5 l při 160 Kč ≈ 54 Kč (132 bez DPH − 78), při 180 Kč ≈ 71 Kč, z toho
  jablka, dovoz, práce. Mošt se vyplatí jen z jablek II. jakosti / padaných (≈ 6–8 Kč/kg). Obaly BIB (Packshop):
  5 l sáček 12,80 + krabice 15 Kč, 3 l 10,70 + 8,85 Kč bez DPH.
  **Chybí od uživatele:** název moštárny, cena 3 l, cena ochucených (a zda příchuť přidává moštárna, nebo vlastní
  suroviny), zda je 75–78 Kč s DPH. Před zdražením ověřit telefonem Steinocher a ZEMCHEBA, spočítat receptury
  (višeň, rybíz, rakytník, limetka), zákazníkům oznámit předem. Změna = `src/data.js` (`OBSAH.mosty`, `platnostOd`)
  + `katalog.js` (cenaKg); web, e-shop, `_cenik.php` i tištěný ceník se přepočítají samy.
- [ ] **Posílání ovoce/moštu balíkem** (e-shop zatím jen odběr a rozvoz ČB). Krabice: eobaly.cz „Kartonová krabice
  5VVL standardní“ – 400×300×200 (≈ 5 kg ovoce ve 2 vrstvách, 22,24 Kč bez DPH, min. 15 ks), 600×400×400 pro velký
  balík (KKB 5 17, 45,98 Kč); proložky eobaly.cz/prolozky nebo balimespolu.cz; tvarované podnosy na jablka v ČR
  e-shopově nejsou (Westpak UK, Moosmann DE). Dopravci: TOPTRANS 1 balík 39 kg 60×40×40 Hluboká → Příbramsko
  801 Kč s DPH (11. 10.); PPL do 31,5 kg na soukromou adresu 481 Kč bez DPH + příplatky; Zásilkovna max. 15 kg/balík.
  Mošt je těžký (5 l ≈ 5,4 kg) → dopravu účtovat zákazníkovi. Návrh: doprava v e-shopu s cenou podle váhy
  (`katalog.js` DORUCENI, obchodní podmínky). Rozhodne uživatel.
- [ ] **Meruňky a Broskve**: data na webu (1. 7.–31. 8., 1. 8.–30. 9.) jsou obecný odhad, uživatel neví. Zeptat se Pavla
  na skutečné termíny, nebo je z tištěného ceníku vynechat (ve starém PDF nebyly).
- [ ] **Nové logo – zbývá:** německý popisek „OBSTBAU“ (`docs/logo/logo-de-navrh.svg`) čeká na rozhodnutí, DE stránka
  zatím má české logo. Před tiskem štítků / bedýnek nátisk a CMYK s tiskárnou (pravidla v `docs/logo/specifikace.png`).
- [ ] **Jonaprince** je v nabídce (zpráva farmy ho uváděla „na uskladnění“ i mezi zmrzlými) – potvrdit u Pavla.
- [ ] **Párování plateb z `pavel@` běží od 10. 10.** (heslo zadané, `platby.php` vrací `{"ok":true}`).
  První kontrola prošla jen posledních 7 dní (od ~3. 10.). Platby z 1.–2. 10. zkontrolovat a spárovat ručně.
  Na nastaveni.php ověřit, že není „Poslední nepřijaté upozornění … chybí platný podpis DKIM“.
- [ ] **Potvrzení o platbě zákazníkům je pozastavené** (`POTVRZENI_PLATBY_ZAKAZNIKOVI = false` v `api/_spolecne.php`,
  od 8. 10.). Farma dál dostává „ZAPLACENO …“. Zapnout, až majitel rozhodne.
- [ ] **Mapa rozvozu na Wedos** (`api/mapa/`): nasazeno 7. 10., bez přihlášení otestováno (401/403, CDN BYPASS).
  Zbývá: založit schránku `denis@ovoce-holub.cz` (od 30. 12. 2026 na https://client.vedos.email), první přihlášení Pavla i Denise (odkaz z e-mailu → heslo → mapa s daty).
  Kdyby po přihlášení stálo „Mapa ještě není nahraná“, spustit v repu mapy nasazení znovu (od 1. 1. 2027 přes SFTP, složku webu si najde samo).
  Pak repo `mapa-rozvozu-ovoce` přepnout na soukromé a vypnout Pages.
- [ ] **Kód skupiny Elektron je `elektron`** (stejný jako id, dřív i v komentářích ve veřejném repu, je v git historii). Kdokoli se může přidat a obsadit 10 míst. Změnit kód = nový sha256 v `api/_skupiny.php`, stávající členové musí zadat nový kód (klient ho denně ověřuje). Čeká na rozhodnutí.
- [ ] GitHub Pages je v nastavení repa pořád zapnuté (stará verze, CNAME ovoce-holub.cz). Případně vypnout v Settings → Pages.
- [ ] Větev `origin/eshop` — zjistit, jestli je ještě potřeba.
- [ ] `react-verze/README.md` je šablona Vite. Případně nahradit odkazem na CLAUDE.md.
- [ ] **Přihlášení přes Microsoft** (`api/microsoft.php`) funguje (ověřeno 22. 10.). Tajný klíč Entra aplikace „Ovocnářství Holub – objednávky (farma)“
  vyprší **v říjnu 2028** – pak v Entra vytvořit nový a vložit v nastaveni.php.
- [ ] Tátovi nastavit „Heslo k objednávkám“ a ikonu přehledu na plochu telefonu i PC (návod v chatu 22. 10.).

## Historie
### 2027-01-01
- **Kontrola plateb a večerní přehled běží z CRONu hostingu** každých 5 minut (administrace → Zobrazit celé menu → Plánované úlohy, typ „PHP skript“: `api/platby.php`, `api/upozorneni.php`;
  výsledek posledního běhu je vidět po novém načtení celé stránky). Předtím je spouštěl jen GitHub (`platby.yml`), místo každých 10 minut 1–8× denně.
  `platby.yml` nahradil `hlidani.yml`: zeptá se `api/ulohy.php`, a když úloha nebo kontrola plateb stojí déle než hodinu, běh selže (GitHub pošle e-mail) a úlohy se spustí odsud.
  GitHub ho ale spouští jen několikrát denně (mezery i přes 20 hodin), proto delší výpadek kontroly plateb hlásí farmě e-mailem i sám server.
  Vyzkoušeno naostro 1. 1. ve 20:50: obě úlohy běží (kontrola plateb trvá 0,3 s), `api/ulohy.php` vrací 200. Hlídání skončilo chybou, dokud kontrola plateb z CRONu neběžela, a po zapnutí zeleně.
  Nová verze kontroly zatím neviděla skutečnou platbu (od nasazení žádné upozornění z banky nepřišlo). Po první platbě zkontrolovat, že je u objednávky a přišel e-mail „ZAPLACENO …“.
  Přehled zatím nemá komu chodit: na serveru není `push.json`, upozornění si nezapnul žádný telefon (viz „Upozornění na telefonu“ výš).
- **Kontrola plateb přepsaná tak, aby se platba neztratila ani nepřipsala dvakrát**, i když server uprostřed spadne: připsat → označit jako vyřízené → e-mail; co se nepřipíše, se označí až po e-mailu farmě.
  Dřív mohla platba potichu zmizet při pádu PHP, u poškozené objednávky, po změně podoby upozornění banky, nebo bez použitelného VS, když částka seděla na víc objednávek. Teď o tom vždycky přijde e-mail.
  Chyba se neschová (dřív `ok:true` při dotazu do 3 minut po ní), nestažená zpráva se nepřeskočí, zprávu, na které PHP třikrát spadne, server odloží a ohlásí. Po změně schránky se čte 7 dní zpět
  (po delším výpadku od poslední povedené kontroly), nikdy celá historie. `platby.php?znovu=1` po přihlášení k objednávkám projde posledních 7 dní znovu, už připsané platby nezdvojí.
  Zkouška `scripts/ulohy/test.sh` má umělou schránku a zprávy podepsané jako od banky (DKIM). Běží jen na GitHubu, i před každým nasazením: když selže, nenasadí se nic.
- **Nasazování na nový server funguje** (první nasazení přes SFTP 1. 1. večer, web i mapa). Přístup je v secrets `SFTP_*` obou rep a v `.env` na PC Denise.
  Kontrola serveru: PHP 8.5.14 (záplatované), PHP vidí skutečnou adresu návštěvníka (limity platí pro každého zvlášť, `DUVERYHODNE_PROXY` netřeba), `.htaccess` Wedos nezměnil, webshell nic.
  Wedos si na serveru zakládá vlastní soubory: `.vedos-404.php`, `.vedos-html-prvni`, prázdné `.vedos-pristup` a `api/data/objednavky/.htaccess` (jen navíc zakazuje objednávky z webu). Nechat být, kontrola je zná.
  Složka `api/data/mapa/` na novém serveru chyběla (k mapě se zatím nikdo nepřihlásil), nasazení mapy ji teď založí samo.
  Nové heslo SFTP začne platit až do 2 minut, `data-serveru.sh nastavit` na to počká.
- **Přesun na VEDOS.hosting** (web 20. 12., pošta 30. 12.). Zkontrolováno bez objednávky a bez přihlášení na farmu: stránky, e-shop, „Moje objednávky“,
  API, přesměrování na https a zákaz `api/data` fungují, kontrola plateb běží (od 30. 12. bez chyby). Poslední nasazení (7. 12.) bylo před přesunem, nic se neztratilo.
- Nasazování přepsáno z FTP na SFTP (`scripts/nasazeni/`, `lftp.sh`), po nahrání se ověří živý web (podle času sestavení, který vrací `api/potvrzeni.php`).
  Dřív by nahrání na starý server prošlo bez chyby. Soubor se nahraje vedle a hotový se přejmenuje; přerušené nasazení dodělá nebo vrátí příští běh.
  `data-serveru.sh` jede přes SFTP z Gitu pro Windows (PHP netřeba, php.exe na PC stejně blokuje zásada řízení aplikací). Vyzkoušeno proti SFTPGo a OpenSSH, i na Windows.
- Smazán `uklid-serveru.yml`: mazal složku `/www`, na novém hostingu je v ní celý web.
- `potvrzeni.php` umí `litespeed_finish_request()` – zákazník nečeká, než se odešlou e-maily.
- Pošta: servery `wes1-*.wedos.net` vedou na nové servery VEDOS.email, v kódu není co měnit. `/.ftp-deploy-sync-state.json` už web nevydává (403).

### 2026-12-05
- Etikety: v návodu Rayfilm R0100.0527A, tiskárna ETIKETY, papír A4 (ne A3) a uložení do PDF přes okno tisku, tlačítko „Tisknout / uložit PDF“. Rozložení archu beze změny.
- Ceník: „Otevřeno červenec–listopad po–pá 14:00–17:00, jindy po domluvě“ (`SEZONA_PRODEJE` v `terminy.js`). Web (Kontakt) a e-shop (osobní odběr) sezónu zatím neuvádějí.
- Ceník bez řádku „Právě nabízíme“ (po sezóně, rozhodnutí majitele). `aktuality.nabidka` v data.js zůstává, web a e-shop dál nabízejí Gala, Jonaprince, Idared.
- Na PC s uživatelem `info` není git identita (commit jen s `-c user.name/user.email`), do GitHubu se přihlásilo přes Git Credential Manager 5. 12.
- Tiskárny Sharp na tomto PC (5. 12.): PCL6 (výchozí, Windows už výchozí tiskárnu sám nemění), ETIKETY (boční podavač, jednostranně)
  a **A5 BOČNÍ** (boční podavač, A5, oboustranně po delší straně). Všechny tři jsou stejný ovladač PCL6 na 192.168.0.226. PS a WSD jsou pryč.
  7. 12. etikety znovu s dvojitým obrazem a stíráním: boční podavač měl typ Obyčejný. Přepnut přes web tiskárny na **Samolepky**; při A5 do podavače vrátit
  Obyčejný (Samolepky ani těžký papír oboustranně netisknou). Ovladač ETIKETY má od 7. 12. v Předvolbách Typ papíru
  **Samolepky** a jednostranně. V ovladači jsou „Samolepky“ etikety, „Štítky“ jsou rozdružovače (na tiskárně „Tab. papír“). Zásobníky: 1 = A4, 2 = A3, 3 = **A5R Těžký papír 1** (papír 100 g/m², na přání majitele
  po zaseknutí 5. 12.; nastavuje se přes web tiskárny bez hesla: Systémová nastavení → Nastavení zásobníku papíru). S tímto typem tiskárna zásobník při automatickém
  výběru přeskočí („Došel papír“, „Vložte A5R“) a netiskne oboustranně: v ovladači je nutné zvolit Zdroj papíru Zásobník 3. S typem Obyčejný obojí jde. Zásobníky nabízejí nejvýš Těžký papír 1 a z A5 jen A5R,
  karton 280 g/m² proto jen z bočního podavače (nabízí Těžký papír 1–3, Samolepky). Ovladač PCL6 načetl zásobníky 5. 12. (Vlastnosti → Konfigurace → Automatická konfigurace).

### 2026-11-29
- Rešerše EET 2.0 (13 agentů s ověřením, klíčové body zkontrolované na eet.gov.cz a psp.cz). Závěry a opravy plánu z 27. 10. jsou v Rozdělaných (EET 2.0), kód beze změny.

### 2026-11-27
- Golden Delicious vyprodaný (v nabídce jablka Gala, Jonaprince, Idared). Nedostupné zboží (vyprodané, mimo sezónu) je v e-shopu bez ceny (`ProduktKarta.jsx`).
- Objednávka mimo oblast rozvozu (Táborsko) zrušena, peníze vráceny – návrh v Rozdělaných.

### 2026-11-23
- Hrušky vyprodané, z nabídky pryč. Přehled objednávek: „bez termínu“ v proužku jen s neodvezenou objednávkou, jinak ve výběru Jiný den.

### 2026-11-19
- Supabase 18. 11. poslal varování „scheduled to be paused“, i když budík od 6. 11. denně uspěl. `/auth/v1/health` do databáze nesahá a jeden prázdný anonymní dotaz denně Supabase nestačí (docs: „pár dotazů do databáze denně“, bez záruky; rešerše a stejné případy z 10.–11. 2026).
  Nově jednořádková tabulka `budik` + funkce `budik_zazvonit()` (SECURITY DEFINER, volá jen anon, zapisuje nejvýš 1× za minutu, tabulka přes API zamčená), SQL je v `supabase/schema.sql` a 19. 11. je v Supabase spuštěné.
  `supabase-budik.yml` běží 6× denně: zápis přes `POST /rest/v1/rpc/budik_zazvonit` a čtení `objednavky`. Security Advisor hlásí u funkce „executable by anon“ – záměr, neopravovat.
  **Hlídat:** přijde-li další varování po 26. 11., zbývá přihlašování testovacího účtu z GitHubu, nebo placený Pro (jediná jistota).

### 2026-11-08
- Rešerše, proč se na Sharp MX-3640 od 3. archu maže tisk etiket a jak ho nastavit. Závěry a postup jsou v Rozdělaných (Tisk etiket na Sharp), kód beze změny.

### 2026-11-05
- Supabase (projekt ovoce-holub-eshop) se uspal, bezplatný se uspí po týdnu bez provozu. E-shop pak bral přihlášené jako odhlášené a skupině Elektron zmizely bedýnky. Probuzen v 17:21 (supabase.com → Resume project). Nově ho budí `.github/workflows/supabase-budik.yml` jednou denně, když neodpoví, přijde e-mail z GitHubu.
- Uzávěrka 5. 11. výjimečně do 21:00 (na pátek): `UZAVERKA_VYJIMKY` v `terminy.js`, server (`hodina_uzaverky()`) i večerní přehled do telefonu (dnes v 21:05) se podle ní řídí. Nasazení teď kontroluje syntaxi PHP, chybné PHP se na server nedostane.

### 2026-11-04
- Etikety bez věty „Po otevření chlaďte a spotřebujte do __ týdnů.“ (rozhodnutí majitele) a s větším písmem: údaje 9,5 pt místo 8 pt (střední výška 1,63 mm), adresa 8,5 pt na jednom řádku pod QR kódem, kód o 3 px níž, ať má kolem dokola 4 moduly volna. Vybráno ze tří konceptů s porotou (čitelnost, předpisy a tisk): menší QR kód dával jen 8,5 pt. Aby se při 9,5 pt vešel výčet ovoce („šťáva z jablek a hrušek“), zmizelo u šťáv slovo „pasterovaná“, povinné není. Pole týdnů je z panelu pryč. Stránka hlídá přetečení všech řádků a tiskne až s načteným písmem.
- Vánoční punč (jen na etiketě, web, ceník a e-shop dál „Vánoční mošt“): název „Ovocný nápoj s kořením“, složení „jablečná šťáva 76 %, višňová šťáva 16 %, třešňová šťáva 8 %, koření“ podle majitele, koření se jen louhuje, cukr není. Čísla jsou v `data.js` (`rozpis`, `rozpis()`), web a ceník je ukazují taky.
- Zázvor má podle majitele 1 % zázvoru: etiketa „jablečná šťáva 99 %, zázvor 1 %“, stejně ceník a web (`data.js`). Upozornění „složení je zatím odhad“ už u zázvoru není.

### 2026-11-01
- Účtenka umí slevu na celou objednávku: pole `sleva` v % v JSON objednávky, řádky zůstávají v běžných cenách, `celkem` a `castka` jsou po slevě (`po_sleve()`, `rozpis_dph()` rozdělí slevu mezi sazby DPH). U kupujícího ukáže `dic` a `fakturacni_adresa`, jsou-li vyplněné. Formulář na to není, zapisuje se přes `scripts/data-serveru.sh`.
- Podíly z etiket jsou i v ceníku: tištěný má „Jablko 65 % + Hruška 35 %“, blok Ceník na webu „Hruška 35 %“. Stojí u názvu, vedle ceny by se četly jako sleva. Čísla se přesunula z `PRICHUTE` do `data.js` (`podil`, `vyluh`, `podilJablka()`), etikety se tím nezměnily. Vánoční číslo nemá. Až bude znám podíl třešňové šťávy, nestačí ho doplnit do `data.js`: ceník u něj podíl nečte a web by napsal jen „Vánoční mošt 15 %“.
- Etikety: podíly příchutí jsou pevně v `PRICHUTE`, průměr odhadu moštárny zaokrouhlený na 5 (hruška 35, mrkev 25, řepa, višeň a rybíz 20, rakytník 10, limetka a zázvor 5). Sloupec s podílem je z panelu pryč. Skořice a květ bezu jsou jen vylouhované: 99 % jablečné šťávy, příchuť bez procenta. Vánoční má třešňovou šťávu: „Ovocný nápoj s kořením, pasterovaný, ze šťávy z jablek a třešní“ (§ 5 odst. 3 vyhlášky 248/2018 dává „jablečný“ jen u jednoho druhu ovoce). Limetka a rakytník jsou „Jablko + …“ bez slova příchuť.

### 2026-10-31
- Nové etikety moštů (`etikety.html`, Avery 3475). Rozestupy a QR kód změřené z PDF na všech 24 pozicích, QR přečtený strojově, ne telefonem. Hlášky v panelu jsou vedle tabulky, aby se pod kurzorem nehýbala; do 860 px jsou nad ní, a proto tam u čísel v tabulce nejsou šipky. Firefox a Safari nezkoušené.
- Oblast rozvozu: Českobudějovicko a obce na cestě z Krtel (Hluboká, Vodňany, Netolicko). Bez „po domluvě“ jsou adresy s PSČ 370–375, 384, 389 (`vOblastiRozvozu` v `terminy.js`, `v_oblasti_rozvozu` v `_spolecne.php`). Volat se má jen mimo otevírací dobu.
- Plochy podle LPIS: sad 19,14 ha, orná 9,5 ha, TTP 1,45 ha, celkem 30 ha. Web (CZ i DE) psal 30 ha sadu, opraveno na 19 ha.
- Otevírací doba po–pá 14:00–17:00 (`terminy.js`): osobní odběr v e-shopu jen po–pá a čas příjezdu výběrem 14:00–16:45, na webu v Kontaktu, v tištěném ceníku, v obchodních podmínkách a ve strukturovaných datech.
- Stornované objednávky (6 z 28.–30. 9., nezaplacené, bez účtenek) přesunuty na serveru z `api/data/objednavky/` do `api/data/storna-archiv/`: z přehledu zmizely, data zůstala uložená (web je nevidí, přístup zvenku 403).
- Golden Delicious: nová fotka bez samolepky (Ivar Leidus, CC BY-SA 4.0, `img/odrudy/golden-delicious.jpg`).
- Aktuální nabídka: jablka Gala, Golden Delicious, Jonaprince, Idared (Bohemia ven), hrušky Novembra (v popisu i názvy Nojabrskaja, Xenia).

### 2026-10-30
- Jablka: sklizeň začíná 15. 8. (v datech bylo 1. 9.), web ani tištěný ceník už neukazují „ze skladu“ před začátkem sklizně.

### 2026-10-29
- Vánoční mošt 250 / 175 (dřív 240 / 170), ceník platí od 29. 10. 2026.

### 2026-10-26
- Smazány testovací objednávky (OH-261001-9249, OH-261025-6960, účtenka E20260001) ručním workflow `smazat-objednavky.yml` (podle sha256 e-mailu, nejdřív „vypis“, pak „smazat“). Řada účtenek přepočítána – první ostrá bude zase E20260001.

### 2026-10-25 (2)
- Nové ceny moštů od 25. 10. 2026 (5 l / 3 l): jablko 180/125 · hruška-řepa-mrkev 195/135 · skořice-bez-limetka-zázvor 205/140 · višeň-červený rybíz 215/150 · Vánoční 240/170 · rakytník 260/185. Web, e-shop, `_cenik.php` i tištěný ceník z `data.js`.

### 2026-10-25
- Upozornění na telefon (Web Push) pro farmu: nová objednávka, platby (zaplaceno / neúplná / k vyřízení / nespárovaná / neověřená), večer po 18:05 přehled na zítra (`upozorneni.php`, volá `platby.yml`). Bez knihoven: `api/_push.php` (RFC 8291 + VAPID, ověřeno testovacím vektorem RFC a Node), `push.php`, `sw.js`, `manifest.json`. Zapíná se v Nastavení → „Upozornění na telefonu“, na iPhonu jen v aplikaci z plochy (přihlásit heslem). „Odhlásit všechna zařízení“ smaže i odběry. Odběry v `api/data/push.json`, klíč VAPID v nastavení.

### 2026-10-22
- Telefon i počítač (audit screenshoty 390 / 1366 px): stránky farmy mají stejné záhlaví (Objednávky, Účtenky, Skupiny,
  Nastavení – `hlavicka_farmy()` v `_spolecne.php`, zarovnané s obsahem přes `--sirka`). Na počítači je přehled objednávek
  přes celou šířku (nejvýš 2400 px): mapa rozvozu 40 % a na výšku okna, karty v tolika sloupcích, kolik se vejde (min. 380 px);
  lišta dnů + kontrola plateb v jednom řádku, „Co připravit“ ve dvou sloupcích, nastavení ve dvou sloupcích (log dole).
  Telefon: u skupin už nepřetéká „Odebrat“, tlačítka mapy nepřekrývají záhlaví, účtenka nedělí data a čísla. E-shop: stín zavřeného košíku
  už neprosvítá u pravého okraje, s „Jen dostupné“ jen druhy, které jsou (filtry na telefonu v jednom řádku).
- Mošt Jablko + Limetka zase dostupný (`data.js`: `dostupne: true`) – web, e-shop i tištěný ceník.
- Přihlášení farmy přes Microsoft: Entra adresář účtu `info@ovoce-holub.cz` (tenant f691f4a4-…), nová aplikace
  „Ovocnářství Holub – objednávky (farma)“ (client 79bf5af5-…, jen moje organizace, redirect `/api/microsoft.php`).
  Stará aplikace „Ovocnářství Holub“ (30. 9.) je Microsoft přihlášení zákazníků e-shopu přes Supabase – nesahat.
  Pustí jen `MICROSOFT_UCTY` (sha256 e-mailu) v `_spolecne.php`; heslo a odkaz z e-mailu zůstávají.

### 2026-10-17 až 21
- Náhled účtenky (bez uložení, číslo jako by účtenku dostala každá objednávka), účtenky s předponou E (E20260001),
  zkušební účtenka 20260001 smazána, řada prázdná. Nemocnice (po, st, pá) jako pravidelná zastávka N v mapě rozvozu.
- Přístup k datům na serveru: FTP účet `w395099_data` (kořen `/www/api/data`), `scripts/data-serveru.sh`
  (přenosy PHP/FTPS), údaje v lokálním `.env`. Statistika 2.–16. 10.: 14 objednávek, 13 705 Kč, 326 kg ovoce, 45 l moštů.
- Ceny moštů podle Lukáše (17. 10.), PDF ceníku vygenerované přes Edge (headless). Od 15. 10. do 21. 10. žádná objednávka.

### 2026-10-21
- PHP2Shell (CVE-2026-109618/109619): server běží na PHP 8.5.12 fpm-fcgi = záplatováno (ověřeno sondou). npm aktualizace (audit 0), verze PHP v `nastaveni.php?diagnostika`, nový ruční workflow `kontrola-serveru.yml` (FTPS funguje, obsah 50 souborů shodný, žádné webshelly, api/data čisté). Smazáno veřejné `/info.php` a stará složka `/www/` (workflow `uklid-serveru.yml`); druhá kontrola celá OK. Wedos e-mailem potvrdil záplatu na všech serverech.

### 2026-10-21
- Tištěný ceník (`cenik.html`): mošty zase po jednom na řádek („Jablko + Hruška …… 170,– 120,–“). Důvod: zákaznice
  četla „Hruška · Červená řepa · Mrkev“ jako jeden míchaný mošt; bratr: minulý ceník byl přehlednější.
  Vybráno ze 4 konceptů (porota zákazník / grafik / provoz, 3 dopracované varianty, uživatel zvolil „Řádky s tečkami“).
  Zelené štítky 5 l / 3 l s podbarvenými sloupci, větší písmo (17/18,5 pt), vyprodaná velikost „vyprodáno“ ve sloupci,
  dlouhé názvy se zmenší místo zalomení (`vejitNazvy`), datum platnosti z `OBSAH.mosty.platnostOd`.
  Strana 2 (kalendář) jen sladěná písmem a podbarvením. A5 i A4 = 2 strany bez zmenšení.
- Kotrouš (OH-261006-1097): upozornění „dvojí platba 1 650 Kč vrátit“ je planý poplach – první platbu 1 300 Kč
  uživatel vrátil sám, systém vrácení neeviduje (na stránce rozvozu kliknout „Vyřízeno“). Případně přidat
  tlačítko „Vráceno X Kč“ do `rozvoz.php`.

### 2026-10-18
- Nové logo „H-jablko“ (červené jablko, drážky tvoří H, vedle „OVOCNÁŘSTVÍ / Holub“ v Newsreader). Vybrané z 5 konceptů
  (porota 3 pohledů, 3 finalisté). Vektor v `img/logo/` (světlé, tmavé, na výšku, kompaktní, jednobarevné, znak),
  favicony a `logo-512.png` (JSON-LD) v `react-verze/public/`. Lišta, patička, e-shop a ceník mají `logo-svetle.svg`.
  Staré `img/logo.png` / `logo.svg` smazané. Zdroj a návod na úpravu: `docs/logo/` (README, `build.mjs`).

### 2026-10-13
- E-shop: u osobního odběru zákazník povinně vyplní přibližný čas příjezdu (PR #4). Čas je v e-mailu farmě,
  v předmětu, v potvrzení zákazníkovi a na kartě v `rozvoz.php` (odběry seřazené podle času).
- Přehled objednávek na týden pro tátu (WhatsApp) sestaven z `rozvoz.php`. Kotrouš (OH-261006-1097, termín 7. 10.,
  zaplaceno) se posílá poštou 13. 10. – po odeslání označit v přehledu „Doručeno“, jinak svítí jako nevyřízená.

### 2026-10-11 až 13
- Tištěný ceník přepracovaný: záhlaví v barvě loga, mošty po cenových hladinách s kreslenými bag-in-boxy 5 l / 3 l,
  štítek „jen 5 l“, kalendář sezón (sklizeň plně / ze skladu světleji, čára „dnes“), „Právě nabízíme“, kontakt
  a QR kód na e-shop (`import('qrcode')`), odkazy klikací v PDF. Výběr papíru A5 / A4 / A3 (`?format=a4`),
  obsah se při přetečení sám zmenší. Soubory `react-verze/cenik.html`, `src/cenik.js`, `src/cenik.css`.
- Aktuální nabídka (10. 10.): jablka Bohemia, Gala, Jonaprince, Idared; hrušky Novembra; švestky pryč. Ceny e-shopu beze změny.
- Přehled objednávek a nastavení mají rozvržení pro počítač (≥ 1100 / 1000 px): mapa vlevo sticky, karty vpravo,
  odběr ve 2 sloupcích; nastavení ve 2 sloupcích. Telefon beze změny. PHP zkontrolované dvěma nezávislými recenzenty.
- Průzkum cen moštů a ovoce + nákladů moštárny (viz „Ceny moštů“), průzkum obalů a dopravců (viz „Posílání balíkem“).
- Na tomto zařízení (Windows, druhý PC) není Node.js, Chrome ani PHP – build a lint jen přes GitHub Actions při nasazení.

### 2026-10-10
- Nové zařízení (Windows) nastavené. Chybí Node.js 22 + npm, Chrome (zmenšování fotek), případně PHP. Lokální tajné soubory nejsou potřeba.
- `nastaveni.php` od 1. 10. odmítal každý formulář („Formulář odeslaný z cizí stránky“): `Referrer-Policy: no-referrer`
  → prohlížeč posílá `Origin: null` → `cizi_puvod()` = cizí. Změněno na `same-origin`. Heslo k `pavel@` proto nešlo zadat.
- Po opravě heslo k `pavel@` zadané, párování plateb zapnuté a ověřené (`platby.php` → `{"ok":true}`).
- Mošty podle nového ceníku: přidán Květ bezu, Černý rybíz vyprodaný, Mrkev jen 5 l (`vyprodano: ['3l']` – nové pole,
  e-shop vyprodanou velikost nenabídne). Vánoční mošt dostupný.
- Tištěný ceník místo LaTeXu: `ovoce-holub.cz/cenik.html` (A5, 2 strany, data z `data.js`, noindex). PR #3.
  Kontakt na ceníku z `OBSAH.kontakt` (info@, nové `telDE`). `holous25@seznam.cz` už nikde být nemá (na webu není).
  Adresa podle ARES: Krtely 70, 384 11 Malovice (PSČ pošty Netolice), na ceníku s „(u Netolic)“.
- Přehled objednávek (`rozvoz.php`): tlačítko „Zkontrolovat platby“ → `platby.php?ted=1` (jen farma, bez 3min. intervalu).
  Cron na Wedosu neběžel (umí max. 1× za hodinu). Místo něj `.github/workflows/platby.yml` volá `platby.php` každých 10 min
  (GitHub ho po 60 dnech bez commitu vypne – pak v Actions znovu zapnout).

### 2026-10-08
- Platby se nepárovaly: `platby.php` četl jen `objednavky@`, upozornění ČS ale chodí do `pavel@`.
  Párování teď čte `pavel@` (`SCHRANKA_PLATEB`, vlastní heslo `heslo_platby` v nastavení), jen zprávy od csas.cz.

### 2026-10-07
- Přidána `api/mapa/`: mapa rozvozu z repa `mapa-rozvozu-ovoce` za přihlášením e-mailem a heslem
  (pavel@ a denis@ovoce-holub.cz). Excely se vydávají jen přihlášeným, bez cache.
- Heslo hlavního FTP účtu `w395099` změněno (používá ho jen repo mapy). Toto repo nasazuje jiným účtem
  (secrets z 27. 3. fungují dál).

### 2026-10-06 (2)
- Smazán `deploy.yml` (GitHub Pages). Produkce jen Wedos.
- Smazán starý root `index-de.html`.
- Z komentářů odstraněn čitelný kód skupiny. Kód rodinné skupiny ověřen: není triviální slovo.

### 2026-10-06
- Repo naklonováno do `C:\Users\holub\code\ovocnarstvi-holub` (mimo OneDrive).
- Přidán `CLAUDE.md` (přehled projektu) a tento soubor pro práci napříč zařízeními.
- Stav při převzetí: poslední commit 2aa7f65 (2026-10-01): rakouské adresy doručení přes OSM, rodinná skupina s nulovými cenami.
