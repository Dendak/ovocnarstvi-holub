# Ovocnářství Holub — ovoce-holub.cz

Web a e-shop ovocnářství (CZ + DE stránka pro rakouské pálenice). Produkce běží na **VEDOS.hosting** (nový hosting Wedosu,
web přesunut 20. 12. 2026, pošta 30. 12.): LiteSpeed, PHP 8, před webem ochrana a CDN Wedosu (DNS → 185.8.237.11). Správa https://client.vedos.hosting.

## Práce napříč zařízeními
- Zdroj pravdy je GitHub (`Dendak/ovocnarstvi-holub`). Na začátku práce `git pull`, na konci commit + push.
- Rozdělaná práce, rozhodnutí a další kroky se zapisují do [docs/POZNAMKY.md](docs/POZNAMKY.md). Na konci session je aktualizuj.
- Repo **nedávat do OneDrive** (konflikty s `.git`). Lokálně: `C:\Users\holub\code\ovocnarstvi-holub`.
- **Push na `main` = okamžité nasazení do produkce** (`deploy-wedos.yml`). Každou hotovou změnu rovnou commitni a pushni na `main`,
  bez větví a PR a bez ptaní. Předtím `git pull --rebase` a `npm run build` + `npm run lint` (v `react-verze/`); když selžou, nepushovat a ohlásit.
  Po doběhnutí workflow ověřit, že se ovoce-holub.cz načte. Zastavit a ptát se jen při kolizi (konflikt, odmítnutý push,
  cizí necommitnuté změny, force-push, neúspěšné nasazení).

## Struktura
- `react-verze/` — **živý web**: React 19 + Vite 8 + Tailwind 4, plain JS/JSX, bez testů.
  - Stránky (multi-page, `vite.config.js` → `STRANKY`): `index.html` (CZ, `App.jsx`), `index-de.html` (DE, `AppDE.jsx`), `eshop.html` (`eshop/EshopApp.jsx`), `cenik.html` (`cenik.js`, tisk ceníku), `etikety.html` (`etikety.js`, tisk etiket moštů na Avery 3475), statické `gdpr*.html`, `obchodni-podminky.html`.
  - Obsah webu: `src/data.js` (`OBSAH`: ovoce, sezóny, mošty, aktuální nabídka), `src/dataDE.js`.
  - E-shop: `src/eshop/`.
- `api/` — PHP 8 backend (jen na serveru): objednávky, stav, skupiny, adresy, kontakt, párování plateb, stránka rozvozu pro farmu (`rozvoz.php`), doklady, nastavení.
  - `_*.php` jsou sdílené soubory, ne endpointy. Konstanty (e-maily, účet, SMTP/IMAP) jsou v `_spolecne.php`.
  - Data jen na serveru v `api/data/` (objednávky JSON, `nastaveni.php` s hesly). V repu je jen `.htaccess`.
    Přístup k nim: `bash scripts/data-serveru.sh nastavit|seznam|zaloha|stahni|nahraj|smaz` přes SFTP (stačí Git pro Windows;
    údaje v lokálním `.env`, vzor `.env.example`, heslo nikdy nevypisovat). Před změnou skript sám zálohuje;
    před mazáním nebo úpravou dat se zeptat. `zaloha-serveru/` je gitignorovaná a obsahuje osobní údaje – po práci smazat.
  - `api/mapa/` — mapa rozvozu do Rakouska jen pro přihlášené (e-mail + heslo, heslo si každý nastaví odkazem z e-mailu).
    Kdo smí: `MAPA_UCTY` (sha256 e-mailu). Samotnou mapu a excely nahrává soukromé repo `Dendak/mapa-rozvozu-ovoce`
    přes SFTP do `api/data/mapa/`; účty a odkazy jsou v `api/data/mapa-ucty.json`, `mapa-odkazy.json`.
- `img/` — fotky + povinné náhledy `_w480/`, `_w960/` (WebP). Surové fotky `img/Fotky*/` jsou gitignorované.
  Logo jen jako SVG v `img/logo/` (na tmavém pozadí `logo-svetle.svg`), favicony v `react-verze/public/`, zdroj a pravidla v `docs/logo/`.
- `supabase/schema.sql` — tabulka `objednavky` + RLS (spouští se ručně v SQL editoru). Účty zákazníků + přihlášení přes Seznam.
- Root `robots.txt`, `sitemap.xml`, `CNAME` se kopírují do buildu ve workflow.

## Příkazy (z `react-verze/`)
- `npm ci`, `npm run dev`, `npm run build`, `npm run lint`
- Nové fotky: `node scripts/zmensit-fotky.mjs` (vyžaduje Chrome, env `CHROME`). Bez náhledů build **schválně spadne**.
- Build Wedos: `DEPLOY_TARGET=wedos npm run build` (base `/`). Bez proměnné je base `/ovocnarstvi-holub/` (zbytek po GitHub Pages).
- PHP na PC Denise **nespouštět** (blokuje ho Smart App Control a vyskočí hlášení Windows). Zkouší se na GitHubu: push do větve spustí `test-nasazeni.yml`, před nasazením z `main` proběhne zkouška plateb sama.

## Ceny, termíny, skupiny — kde měnit
- Ceny a produkty **jen** v `react-verze/src/eshop/katalog.js` (`DRUHY_OVOCE`, mošty z `OBSAH.mosty`).
- Termíny rozvozu/odběru, svátky a dny zavřeno: `src/eshop/terminy.js`.
- `api/_cenik.php` se generuje při buildu z katalog.js + terminy.js. **Nikdy needitovat ručně.** Server přepočítá cenu objednávky podle něj.
- Zákaznické skupiny (ceny, slevy, adresy): `api/_skupiny.php` (kódy jako sha256) + klient `src/eshop/skupina.js`. Kódy skupin nikdy nepsat v čitelné podobě do repa (je veřejné).

## Tok objednávky
`Pokladna.jsx` → POST `api/potvrzeni.php` (server přepočítá cenu, uloží, pošle e-mail farmě a zákazníkovi s QR platbou) → záloha přes formsubmit.co, když server selže → přihlášenému se uloží kopie do Supabase. Platby se párují z notifikací ČS ve schránce `pavel@` (`SCHRANKA_PLATEB`, heslo se zadá v `api/nastaveni.php`; čte ji `platby.php`). Skutečný stav objednávky je v serverovém JSON (`stav.php`), ne v Supabase `stav`.
Upozornění farmě na telefon (Web Push): `api/_push.php` (`poslat_push()`), odběry zapíná `nastaveni.php` přes `push.php` + `sw.js`; večerní přehled `upozorneni.php`.
Pravidelné úlohy: `platby.php` a `upozorneni.php` spouští CRON hostingu každých 5 minut (client.vedos.hosting → Plánované úlohy, typ „PHP skript“).
Když se kontrola plateb 15 minut nedaří, zkouší ji i návštěvy e-shopu, po hodině to server napíše farmě. E-mail „PLATBA K RUČNÍ KONTROLE“ = zpráva z banky, kterou server neumí zpracovat.
Jestli úlohy běží, hlídá zvenku `hlidani.yml` přes `api/ulohy.php` (503 = něco stojí déle než hodinu → GitHub pošle e-mail). Je to jen pojistka: GitHub rozvrh spouští několikrát denně, ne každou hodinu.

## Nasazení (.github/workflows)
- `deploy-wedos.yml` — **produkce**: build + kopie `img`, robots, sitemap, `.htaccess` → zkouška kontroly plateb (`scripts/ulohy/test.sh`; když selže, nenasadí se nic) → SFTP na VEDOS.hosting → ověření, že živý web ukazuje novou verzi.
  Skripty `scripts/nasazeni/` (co nahrát) a `scripts/kontrola-serveru/lftp.sh` (spojení, klíč serveru v `known_hosts`). Nahrají se jen změněné soubory
  podle `.ftp-deploy-sync-state.json` na serveru, smaže se jen to, co dřív nahrálo nasazení. `api/data` se kromě `.htaccess` nikdy nedotkne.
- Přístup: secrets `SFTP_USERNAME`, `SFTP_PASSWORD` (případně proměnná `SFTP_SLOZKA`, když skript složku webu nenajde sám). Zakládá se na
  https://client.vedos.hosting a uloží ho `bash scripts/data-serveru.sh nastavit` (do `.env` i na GitHub pro toto repo a mapu).
  **Staré účty FTP (`w395099…`, secrets `FTP_*`) vedou na původní server** – nahrávání projde, ale na webu se nic nezmění.
- Hosting si na serveru zakládá vlastní soubory (`.vedos-*`, `api/data/objednavky/.htaccess`) – nemazat, nasazení na ně nesahá.
- Běhy, které sahají na server (nasazení, kontrola, mazání objednávek), jdou po jednom ve společné frontě `wedos`.
- Běží při každém pushi na `main` (a ručně přes workflow_dispatch). GitHub Pages se už nenasazuje.
- `kontrola-serveru.yml` — jen ručně: porovná soubory na serveru s buildem (cizí/změněné soubory, webshelly), zjistí verzi PHP a jestli PHP vidí adresu návštěvníka, nebo CDN. Logy jsou veřejné – nevypisuje obsah ani data.
- `test-nasazeni.yml` — zkouška těchto skriptů proti umělému serveru SFTP, kontroly plateb s umělou schránkou (`scripts/ulohy/`) a syntaxe PHP, běží při změně ve `scripts/` nebo `api/` (i ve větvi).

## Konvence
- Identifikátory a komentáře česky (`kosik`, `objednavka`, `skupina`, `terminy`). Commit zprávy krátce, anglicky nebo česky.
- Tajné údaje nikdy do repa. Runtime hesla se zadávají na serveru přes `api/nastaveni.php`. Supabase anon klíč a číslo účtu jsou veřejné záměrně.
- E-maily `info@` / `objednavky@ovoce-holub.cz` a povolené originy jsou natvrdo ve více PHP souborech. Při změně měnit všude.
- CDN cachuje ~10 min (libovolný parametr v adrese ji obejde). API posílá `no-store`. Po nasazení může chvíli běžet stará verze.
- Ochrana Wedosu odmítá rychlé dávky dotazů z jedné adresy (HTTP 429, pak ověřovací stránka) – živý web kontrolovat po jednom dotazu.
- Pošta běží na VEDOS.email (správa https://client.vedos.email). Servery `wes1-imap/smtp.wedos.net` v `_spolecne.php` fungují dál.
