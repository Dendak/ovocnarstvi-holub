#!/usr/bin/env bash
# Zkouška nasazení a práce s daty proti skutečnému serveru SFTP na tomto stroji (umělá data, produkce se neosloví).
#   bash scripts/nasazeni/test.sh sftpgo [data]   server SFTPGo (stejný program používá VEDOS.hosting pro FTP)
#   bash scripts/nasazeni/test.sh openssh         běžný sshd; potřebuje sudo, jen na stroji GitHubu (mění heslo uživatele)
# „data“ = zkusit jen scripts/data-serveru.sh (na Windows není lftp, nasazení tam neběží).
# Spouští workflow test-nasazeni.yml při každé změně ve scripts/.
set -euo pipefail
ZDE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$ZDE/../.." && pwd)"
LFTP="$ZDE/../kontrola-serveru/lftp.sh"
CAST="${2:-vse}"
T="$(mktemp -d)"
POZADI=""
trap '[ -z "$POZADI" ] || kill "$POZADI" 2>/dev/null || true; rm -rf "$T" 2>/dev/null || true' EXIT
chyby=0
ok() { echo "  ok: $1"; }
spatne() { echo "  CHYBA TESTU: $1"; chyby=1; }
stejne() { if [ "$2" = "$3" ]; then ok "$1"; else spatne "$1 (je „$2“, čekáno „$3“)"; fi; }
je() { if [ -e "$2" ]; then ok "$1"; else spatne "$1 – chybí $2"; fi; }
neni() { if [ ! -e "$2" ]; then ok "$1"; else spatne "$1 – $2 existuje"; fi; }
vypsat() { sed 's/^/  | /' "$T/log.txt"; }
otisk() { sha256sum "$1" | cut -d' ' -f1; }
otisk_slozky() { (cd "$1" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do sha256sum "$f"; done | sha256sum | cut -d' ' -f1); }

# ------------------------------------------------------------------------------------------------ server
export SFTP_SERVER=localhost SFTP_KLICE="$T/known_hosts" PRACOVNI="$T/prace"
# Heslo se znaky, na kterých se přenos do lftp nebo ssh láme nejčastěji.
export SFTP_PASSWORD='Zk0u$ka "hesla" \ě; #1'
SERVER_DISK="$T/server"; mkdir -p "$SERVER_DISK"
case "${1:-}" in
  sftpgo)
    export SFTP_PORT=2022 SFTP_USERNAME=zkouska
    case "$(uname -s)" in
      MINGW*|MSYS*) balik=sftpgo_v2.7.6_windows_portable.zip; otisk_baliku=af3994bb690962c7575858aee368a4c1d6fd4748b35770bb0773eb06408d504d ;;
      *) balik=sftpgo_v2.7.6_linux_x86_64.tar.xz; otisk_baliku=71f5c9ae3284fc20bb606b2cf396db49645f9bdf4dba770cd76d6fd4720d5cb4 ;;
    esac
    mkdir -p "$T/sftpgo"
    curl -sSfL --max-time 90 -o "$T/$balik" "https://github.com/drakkan/sftpgo/releases/download/v2.7.6/$balik"
    (cd "$T" && echo "$otisk_baliku  $balik" | sha256sum -c --quiet)
    # V Git Bashi není unzip; zip umí tar, který je součástí Windows.
    case "$balik" in *.zip) "$SYSTEMROOT/System32/tar.exe" -xf "$T/$balik" -C "$T/sftpgo" ;; *) tar -xJf "$T/$balik" -C "$T/sftpgo" ;; esac
    (cd "$T/sftpgo" && exec ./sftpgo portable -d "$SERVER_DISK" -u "$SFTP_USERNAME" -p "$SFTP_PASSWORD" -s "$SFTP_PORT" -g '*' > "$T/server.log" 2>&1) &
    POZADI=$!
    ;;
  openssh)
    [ "${GITHUB_ACTIONS:-}" = true ] || { echo "Režim openssh jen na stroji GitHubu (mění heslo uživatele)."; exit 2; }
    export SFTP_PORT=2222 SFTP_USERNAME="$(id -un)"
    chmod 755 "$T"
    printf '%s:%s\n' "$SFTP_USERNAME" "$SFTP_PASSWORD" | sudo chpasswd
    ssh-keygen -q -t ed25519 -N '' -f "$T/klic_serveru"
    printf '%s\n' "Port $SFTP_PORT" "HostKey $T/klic_serveru" "PidFile $T/sshd.pid" 'UsePAM yes' 'PasswordAuthentication yes' \
      'KbdInteractiveAuthentication no' 'StrictModes no' 'Subsystem sftp internal-sftp' "ForceCommand internal-sftp -d $SERVER_DISK" > "$T/sshd_config"
    sudo mkdir -p /run/sshd
    sudo /usr/sbin/sshd -f "$T/sshd_config" -E "$T/server.log"
    ;;
  *) echo "použití: test.sh sftpgo|openssh [data]"; exit 2 ;;
esac
for _ in $(seq 20); do
  ssh-keyscan -T 3 -t ed25519 -p "$SFTP_PORT" localhost > "$SFTP_KLICE" 2> "$T/keyscan.log" || true
  [ -s "$SFTP_KLICE" ] && break
  sleep 0.5
done
[ -s "$SFTP_KLICE" ] || { echo "::error::Zkušební server neběží"; cat "$T/keyscan.log"; cat "$T/server.log" 2> /dev/null || sudo cat "$T/server.log" || true; exit 1; }

# ------------------------------------------------------------------------------------------------ umělá data
# dist = právě sestavený web; server = web z minulého nasazení, jak ho přenesl hosting (i s daty e-shopu).
nove_dist() {
  rm -rf "$T/dist"; mkdir -p "$T/dist/api/data" "$T/dist/api/mapa" "$T/dist/assets" "$T/dist/img/višně/_w480"
  printf '<!doctype html>verze %s\n' "$1" | tee "$T/dist/index.html" "$T/dist/eshop.html" > "$T/dist/index-de.html"
  echo "js $1" > "$T/dist/assets/index-$1.js"
  echo 'DirectoryIndex index.html' > "$T/dist/.htaccess"
  echo '<?php // společné' > "$T/dist/api/_spolecne.php"
  echo "<?php return ['vytvoreno' => '$1'];" > "$T/dist/api/_cenik.php"
  echo "<?php // potvrzení $1" > "$T/dist/api/potvrzeni.php"
  echo '<?php // mapa' > "$T/dist/api/mapa/index.php"
  echo 'Require all denied' > "$T/dist/api/data/.htaccess"
  echo 'data/*' > "$T/dist/api/.gitignore"
  head -c 20000 /dev/urandom > "$T/dist/img/višně/_w480/Image 2026-03-15 at 13.38.50.webp"
}
# server CESTA_WEBU: složka webu na disku serveru
server() {
  local w="$SERVER_DISK/$1"
  find "$SERVER_DISK" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
  mkdir -p "$w" "$SERVER_DISK/tmp"
  nove_dist stara
  cp -r "$T/dist/." "$w/"; rm -f "$w/api/.gitignore"
  # Stav, jak ho psala FTP-Deploy-Action, + podvržené položky, které se smazat nesmějí.
  node -e '
    const fs = require("fs"), path = require("path"), crypto = require("crypto"), w = process.argv[1], data = []
    const jdi = p => { for (const e of fs.readdirSync(path.join(w, p), { withFileTypes: true })) { const n = p ? p + "/" + e.name : e.name
      if (e.isDirectory()) { data.push({ type: "folder", name: n }); jdi(n) }
      else { const b = fs.readFileSync(path.join(w, n)); data.push({ type: "file", name: n, size: b.length, hash: crypto.createHash("sha256").update(b).digest("hex") }) } } }
    jdi("")
    for (const name of ["api/data/objednavky/2026100001.json", "api/data/nastaveni.php", "../mimo.txt"]) data.push({ type: "file", name, size: 1, hash: "x" })
    fs.writeFileSync(path.join(w, ".ftp-deploy-sync-state.json"), JSON.stringify({ description: "x", version: "1.0.0", generatedTime: 1, data }))
  ' "$w"
  mkdir -p "$w/api/data/objednavky" "$w/api/data/mapa"
  echo '{"jmeno":"Jan Novák"}' > "$w/api/data/objednavky/2026100001.json"
  printf '<?php exit; ?>\n{"heslo":"x"}' > "$w/api/data/nastaveni.php"
  echo '<html>mapa' > "$w/api/data/mapa/index.html"
  echo 'cizí soubor hostingu' > "$w/cizi.txt"; echo mimo > "$SERVER_DISK/mimo.txt"
  # Hosting při přesunu upravil .htaccess – nasazení ho nesmí vrátit, dokud se nezmění v repu.
  echo 'DirectoryIndex index.html # upraveno hostingem' > "$w/.htaccess"
}
nasadit() { rm -rf "$PRACOVNI"; bash "$ZDE/nasadit.sh" "$T/dist" > "$T/log.txt" 2>&1; }

# ------------------------------------------------------------------------------------------------ nasazení
zkouska_nasazeni() {
  local W w f data_pred pred
  for W in www .; do
    echo "== Nasazení, web je v „$W“"
    server "$W"; w="$SERVER_DISK/$W"
    data_pred="$(otisk_slozky "$w/api/data")"
    nove_dist nova
    mkdir -p "$T/dist/img/nová složka/_w960"; echo foto > "$T/dist/img/nová složka/_w960/a b.webp"
    if nasadit; then ok "nasazení skončilo bez chyby"; else spatne "nasazení selhalo"; vypsat; fi
    for f in index.html eshop.html index-de.html assets/index-nova.js api/potvrzeni.php api/_cenik.php \
      "img/višně/_w480/Image 2026-03-15 at 13.38.50.webp" "img/nová složka/_w960/a b.webp"; do
      stejne "nahráno $f" "$(otisk "$w/$f" 2>/dev/null || echo chybí)" "$(otisk "$T/dist/$f")"
    done
    neni "starý soubor z minulého nasazení je pryč" "$w/assets/index-stara.js"
    neni "soubory gitu se nenahrávají" "$w/api/.gitignore"
    je "cizí soubor zůstal" "$w/cizi.txt"
    je "soubor mimo web zůstal" "$SERVER_DISK/mimo.txt"
    stejne "data zákazníků beze změny" "$(otisk_slozky "$w/api/data")" "$data_pred"
    stejne ".htaccess upravený hostingem zůstal" "$(cat "$w/.htaccess")" 'DirectoryIndex index.html # upraveno hostingem'
    # Skupinu určuje nastavení serveru (umask); důležité je, že soubor přečte webový server a nikdo cizí ho nezmění.
    case "$(stat -c %a "$w/assets/index-nova.js")" in 644|664) ok "práva nového souboru" ;; *) spatne "práva nového souboru: $(stat -c %a "$w/assets/index-nova.js")" ;; esac
    case "$(stat -c %a "$w/img/nová složka/_w960")" in 755|775) ok "práva nové složky" ;; *) spatne "práva nové složky: $(stat -c %a "$w/img/nová složka/_w960")" ;; esac
    if grep -qF "$SFTP_PASSWORD" "$T/log.txt"; then spatne "heslo je v logu"; else ok "heslo není v logu"; fi
    if grep -qE 'objednavky|nastaveni\.php' "$T/log.txt"; then spatne "v logu jsou jména z api/data"; else ok "v logu nejsou jména z api/data"; fi
    if nasadit && grep -q '^Nahrát: 0$' "$T/log.txt" && grep -q '^Smazat .*: 0$' "$T/log.txt"; then ok "druhé nasazení už nic nemění"; else spatne "druhé nasazení chtělo něco měnit"; vypsat; fi
  done

  echo "== Změna .htaccess v repu se nahraje"
  echo 'DirectoryIndex index.html # nově z repa' > "$T/dist/.htaccess"
  nasadit || spatne "nasazení selhalo"
  stejne ".htaccess z repa" "$(cat "$w/.htaccess")" 'DirectoryIndex index.html # nově z repa'

  echo "== Přerušené nasazení, pak návrat ke staré verzi"
  # Verze B mění PHP, přidává soubor, jeden maže a stránka zz.html nejde nahrát (na serveru je složka toho jména).
  rm -rf "$T/dist-a"; cp -r "$T/dist" "$T/dist-a"
  echo '<?php // potvrzení B' > "$T/dist/api/potvrzeni.php"; echo '<?php // jen v B' > "$T/dist/api/nove.php"
  rm -f "$T/dist/assets/index-nova.js"; echo zz > "$T/dist/zz.html"; mkdir "$w/zz.html"
  if nasadit; then spatne "nasazení prošlo, i když soubor nešel nahrát"; else ok "nasazení skončilo chybou"; fi
  stejne "server je napůl ve verzi B" "$(cat "$w/api/potvrzeni.php")" '<?php // potvrzení B'
  je "před smazáním se skončilo" "$w/assets/index-nova.js"
  mv "$T/dist" "$T/dist-b"; cp -r "$T/dist-a" "$T/dist"
  if nasadit; then ok "návrat ke staré verzi proběhl"; else spatne "návrat ke staré verzi selhal"; vypsat; fi
  stejne "PHP je zase ve staré verzi" "$(cat "$w/api/potvrzeni.php")" '<?php // potvrzení nova'
  neni "soubor z přerušené verze je pryč" "$w/api/nove.php"
  je "soubor staré verze zůstal" "$w/assets/index-nova.js"
  rmdir "$w/zz.html"; rm -rf "$T/dist"; mv "$T/dist-b" "$T/dist"
  if nasadit; then ok "verze B se nakonec nasadila"; else spatne "verze B se nenasadila"; vypsat; fi
  stejne "PHP je ve verzi B" "$(cat "$w/api/potvrzeni.php")" '<?php // potvrzení B'
  neni "smazaný soubor je pryč" "$w/assets/index-nova.js"
  stejne "nezůstaly dočasné soubory" "$(find "$SERVER_DISK" -name '.in.*' | wc -l | tr -d ' ')" 0

  echo "== Ze souboru je složka stejného jména"
  pred="$(otisk_slozky "$SERVER_DISK")"; mv "$T/dist/zz.html" "$T/zz.html"; mkdir "$T/dist/zz.html"; echo x > "$T/dist/zz.html/a.txt"
  if nasadit; then spatne "nasazení prošlo"; elif grep -q 'koliduje' "$T/log.txt"; then ok "nasazení se zastaví se srozumitelnou chybou"; else spatne "jiná hláška"; vypsat; fi
  stejne "server beze změny" "$(otisk_slozky "$SERVER_DISK")" "$pred"
  rm -rf "$T/dist/zz.html"; mv "$T/zz.html" "$T/dist/zz.html"

  echo "== Přerušení hned po průběžném stavu (nová složka ještě nevznikla)"
  mkdir -p "$T/dist/img/další"; echo d > "$T/dist/img/další/d.webp"
  # Průběžný stav se připraví stejně jako při nasazení, ale na server se nahraje jen on.
  rm -rf "$T/p"; mkdir "$T/p"; cp "$w/.ftp-deploy-sync-state.json" "$T/p/stav-server.json"
  node "$ZDE/plan.mjs" plan --dist "$T/dist" --prace "$T/p" > /dev/null
  cp "$T/p/stav-prubezny.json" "$w/.ftp-deploy-sync-state.json"
  if nasadit && [ -f "$w/img/další/d.webp" ]; then ok "další běh složku založí a soubor nahraje"; else spatne "další běh složku nezaložil"; vypsat; fi
  rm -rf "$w/img/další" "$T/dist/img/další"; cp "$T/p/stav-prubezny.json" "$w/.ftp-deploy-sync-state.json"
  if nasadit && ! grep -q 'Nepodařilo se smazat' "$T/log.txt"; then ok "po návratu se nehledá soubor ve složce, která nevznikla"; else spatne "soubor v neexistující složce se hlásí jako nesmazaný"; vypsat; fi
  if nasadit && grep -q '^Smazat .*: 0$' "$T/log.txt"; then ok "a ve stavu nezůstal"; else spatne "soubor v neexistující složce zůstal ve stavu"; vypsat; fi

  echo "== Soubor, který nejde smazat"
  node -e 'const fs = require("fs"), f = process.argv[1], s = JSON.parse(fs.readFileSync(f)); s.data.push({ type: "file", name: "stare/x.js", size: 1, hash: "x" }); fs.writeFileSync(f, JSON.stringify(s))' "$w/.ftp-deploy-sync-state.json"
  mkdir "$w/stare"; echo x > "$w/stare/x.js"; chmod 555 "$w/stare"
  if nasadit && grep -q 'Nepodařilo se smazat 1 souborů.*stare/x.js' "$T/log.txt"; then ok "nasazení to ohlásí"; else spatne "nesmazaný soubor se neohlásil"; vypsat; fi
  chmod 755 "$w/stare"
  if nasadit && [ ! -e "$w/stare/x.js" ]; then ok "příští nasazení ho smaže"; else spatne "příští nasazení ho nesmazalo"; vypsat; fi
  if nasadit && grep -q '^Smazat .*: 0$' "$T/log.txt"; then ok "a pak už na něj nemyslí"; else spatne "smazaný soubor zůstal ve stavu"; vypsat; fi

  echo "== Bez stavu minulého nasazení"
  rm -f "$w/.ftp-deploy-sync-state.json" "$w/api/data/.htaccess"; echo stará > "$w/assets/index-drivejsi.js"
  echo 'DirectoryIndex index.html # upraveno hostingem' > "$w/.htaccess"
  if nasadit; then ok "nasazení skončilo bez chyby"; else spatne "nasazení selhalo"; vypsat; fi
  je "neznámý soubor se nesmazal" "$w/assets/index-drivejsi.js"
  je "stav je znovu na serveru" "$w/.ftp-deploy-sync-state.json"
  stejne ".htaccess upravený hostingem zůstal" "$(cat "$w/.htaccess")" 'DirectoryIndex index.html # upraveno hostingem'
  if grep -q '::warning::Na serveru zůstává dosavadní \.htaccess ' "$T/log.txt"; then ok "a nasazení na to upozorní"; else spatne "chybí upozornění na .htaccess"; vypsat; fi
  je "chybějící api/data/.htaccess se nahrál" "$w/api/data/.htaccess"
  if nasadit && grep -q '^Nahrát: 0$' "$T/log.txt"; then ok "další nasazení už .htaccess neřeší"; else spatne "další nasazení chtělo něco nahrát"; vypsat; fi

  echo "== Poškozený stav, neúplné sestavení, data v sestavení"
  echo '{rozbité' > "$w/.ftp-deploy-sync-state.json"
  if nasadit && grep -q 'poškozený' "$T/log.txt"; then ok "poškozený stav = nahraje se vše"; else spatne "poškozený stav"; vypsat; fi
  stejne ".htaccess upravený hostingem zůstal" "$(cat "$w/.htaccess")" 'DirectoryIndex index.html # upraveno hostingem'
  pred="$(otisk_slozky "$SERVER_DISK")"
  mv "$T/dist/eshop.html" "$T/eshop.html"
  if nasadit; then spatne "neúplné sestavení se nasadilo"; else ok "neúplné sestavení se nenasadí"; fi
  mv "$T/eshop.html" "$T/dist/eshop.html"
  mkdir -p "$T/dist/api/data/objednavky"; echo x > "$T/dist/api/data/objednavky/2026100001.json"
  if nasadit; then spatne "data v sestavení se nasadila"; else ok "sestavení s daty zákazníků se nenasadí"; fi
  rm -rf "$T/dist/api/data/objednavky"
  echo x > "$T/dist/assets/zly\"nazev;.js"
  if nasadit; then spatne "soubor s uvozovkou v názvu prošel"; else ok "nebezpečný název souboru se nenasadí"; fi
  rm -f "$T/dist/assets/zly\"nazev;.js"
  stejne "server beze změny" "$(otisk_slozky "$SERVER_DISK")" "$pred"

  echo "== Chybné přihlášení, podvržený server, složka bez živého webu"
  if SFTP_PASSWORD=spatne nasadit; then spatne "špatné heslo prošlo"; elif grep -q '::error::Přihlášení' "$T/log.txt"; then ok "špatné heslo = srozumitelná chyba"; else spatne "špatné heslo: jiná hláška"; vypsat; fi
  ssh-keygen -q -t ed25519 -N '' -f "$T/cizi"; echo "[localhost]:$SFTP_PORT $(cut -d' ' -f1,2 "$T/cizi.pub")" > "$T/cizi_hosts"
  if SFTP_KLICE="$T/cizi_hosts" nasadit; then spatne "podvržený server prošel"; else ok "k serveru s jiným klíčem se nepřipojí"; fi
  mv "$w/api/data/nastaveni.php" "$T/nastaveni.php"
  if nasadit; then spatne "nasadilo se do složky bez dat e-shopu"; elif grep -q 'nenašel složku živého webu' "$T/log.txt"; then ok "složka bez dat e-shopu se odmítne"; else spatne "složka bez dat: jiná hláška"; vypsat; fi
  mv "$T/nastaveni.php" "$w/api/data/nastaveni.php"
  stejne "server beze změny" "$(otisk_slozky "$SERVER_DISK")" "$pred"
}

# ------------------------------------------------------------------------------------------------ kontrola serveru
zkouska_kontroly() {
  local w b
  echo "== Výpis a porovnání (kontrola-serveru.yml), sonda"
  rm -rf "$PRACOVNI"; server www; w="$SERVER_DISK/www"; nove_dist stara
  cp "$w/img/višně/_w480/Image 2026-03-15 at 13.38.50.webp" "$T/dist/img/višně/_w480/"; rm -f "$w/cizi.txt"; cp "$T/dist/.htaccess" "$w/.htaccess"
  {
    bash "$LFTP" zjistit
    bash "$LFTP" vypis "$PRACOVNI/vypis.txt"
    node "$ZDE/../kontrola-serveru/porovnat.mjs" plan --dist "$T/dist" --vypis "$PRACOVNI/vypis.txt" --povolene "$ZDE/../kontrola-serveru/povolene.txt" --seznam "$PRACOVNI/seznam.txt"
    bash "$LFTP" stahnout "$PRACOVNI/seznam.txt" "$PRACOVNI/stazeno"
    node "$ZDE/../kontrola-serveru/porovnat.mjs" vyhodnotit --dist "$T/dist" --vypis "$PRACOVNI/vypis.txt" --povolene "$ZDE/../kontrola-serveru/povolene.txt" --stazeno "$PRACOVNI/stazeno" --vysledky "$PRACOVNI/vysledky.tsv"
  } > "$T/log.txt" 2>&1 || { spatne "kontrola serveru skončila chybou"; vypsat; }
  for b in "Výpis serveru" "Soubory navíc" "Chybějící soubory" "Obsah souborů (SHA-256)" "Stopy webshellu" "api/data"; do
    stejne "kontrola: $b" "$(awk -F'\t' -v b="$b" '$2 == b {s=$1} END {print s}' "$PRACOVNI/vysledky.tsv" 2>/dev/null)" OK
  done
  [ "$chyby" = 0 ] || vypsat
  echo '<?php // sonda' > "$T/sonda.php"
  bash "$LFTP" nahrat "$T/sonda.php" /api/kontrola-abc.php && je "sonda nahraná" "$w/api/kontrola-abc.php"
  echo x > "$w/api/.in.kontrola-abc.php"
  bash "$LFTP" smazat /api/kontrola-abc.php && neni "sonda smazaná" "$w/api/kontrola-abc.php" && neni "i její nedokončené nahrání" "$w/api/.in.kontrola-abc.php"
  # Takhle nahrává mapu rozvozu workflow repa Dendak/mapa-rozvozu-ovoce.
  echo '<html>nová mapa' > "$T/mapa.html"
  printf 'put "%s" -o "api/data/mapa/index.html"\n' "$T/mapa.html" > "$T/mapa.lftp"
  bash "$LFTP" davka "$T/mapa.lftp" && stejne "mapa nahraná" "$(cat "$w/api/data/mapa/index.html")" '<html>nová mapa'
}

# ------------------------------------------------------------------------------------------------ data e-shopu
zkouska_dat() {
  local w D Z
  echo "== scripts/data-serveru.sh"
  server www; w="$SERVER_DISK/www"
  mkdir -p "$T/repo/scripts/kontrola-serveru" "$T/bin"; cp "$REPO/scripts/data-serveru.sh" "$T/repo/scripts/"
  D="$T/repo/scripts/data-serveru.sh"; Z="$T/repo/zaloha-serveru"
  # Místo skutečného gh náhradník: jen zapíše, s čím byl zavolán a co dostal na vstupu. Na GitHub se nic neukládá.
  printf '#!/bin/sh\n[ "$1" = auth ] && exit "${GH_KOD:-0}"\necho "$*" >> "%s"\ncat > "%s/$3-$(basename "$5")"\n' "$T/gh-volani.txt" "$T/gh" > "$T/bin/gh"
  chmod +x "$T/bin/gh"; mkdir -p "$T/gh"; export PATH="$T/bin:$PATH"

  export SFTP_CEKANI=0   # nečekat mezi pokusy s odmítnutým heslem
  printf 'DATA_FTP_HOST=x\nDATA_FTP_HESLO=stare\nJINE=zustane\n' > "$T/repo/.env"
  if bash "$D" seznam > "$T/log.txt" 2>&1; then spatne "staré údaje k FTP prošly"; else ok "staré údaje k FTP se odmítnou"; fi
  if printf '%s\n%s\n' "$SFTP_USERNAME" spatne | bash "$D" nastavit > "$T/log.txt" 2>&1; then spatne "nastavit: špatné heslo prošlo"; else ok "nastavit: špatné heslo se neuloží"; fi
  if grep -q 'server odmítl jméno nebo heslo' "$T/log.txt"; then ok "nastavit: srozumitelný důvod"; else spatne "nastavit: důvod není jasný"; vypsat; fi
  if printf '%s\n%s\n' "$SFTP_USERNAME" "$SFTP_PASSWORD" | SFTP_PORT=1 bash "$D" nastavit > "$T/log.txt" 2>&1; then spatne "nastavit: nedostupný server prošel"; elif grep -q 'odmítl jméno\|server spojení zavřel' "$T/log.txt"; then spatne "nastavit: nedostupný server se hlásí jako špatné heslo"; vypsat; else ok "nastavit: nedostupný server = jiný důvod"; fi
  if grep -q stare "$T/repo/.env"; then ok "nastavit: při chybě zůstal původní .env"; else spatne "nastavit: .env se změnil i při chybě"; fi
  neni "nastavit: při chybě se na GitHub nic neuložilo" "$T/gh-volani.txt"
  if printf '%s\n%s\na\n' "$SFTP_USERNAME" "$SFTP_PASSWORD" | bash "$D" nastavit > "$T/log.txt" 2>&1; then ok "nastavit: uloženo"; else spatne "nastavit selhalo"; vypsat; fi
  if grep -qF "$SFTP_PASSWORD" "$T/log.txt"; then spatne "nastavit vypsalo heslo"; else ok "nastavit heslo nevypisuje"; fi
  stejne "nastavit: složka s daty" "$(sed -n 's/^SFTP_DATA=//p' "$T/repo/.env")" www/api/data
  if grep -q stare "$T/repo/.env"; then spatne "nastavit: v .env zůstalo staré heslo"; else ok "nastavit: staré heslo je pryč"; fi
  if grep -q '^JINE=zustane$' "$T/repo/.env"; then ok "nastavit: ostatní řádky .env zůstaly"; else spatne "nastavit: zmizely ostatní řádky .env"; fi
  stejne "nastavit: na GitHub šlo jméno i heslo do obou rep" "$(wc -l < "$T/gh-volani.txt" | tr -d ' ')" 4
  if grep -qF "$SFTP_PASSWORD" "$T/gh-volani.txt"; then spatne "heslo je na příkazové řádce gh"; else ok "heslo není na příkazové řádce gh"; fi
  for f in ovocnarstvi-holub mapa-rozvozu-ovoce; do
    stejne "GitHub $f" "$(cat "$T/gh/SFTP_USERNAME-$f" 2>/dev/null)|$(cat "$T/gh/SFTP_PASSWORD-$f" 2>/dev/null)" "$SFTP_USERNAME|$SFTP_PASSWORD"
  done
  rm -f "$T/gh-volani.txt"
  if printf '\n%s\nn\n' "$SFTP_PASSWORD" | bash "$D" nastavit > "$T/log.txt" 2>&1; then ok "nastavit znovu, jméno z .env"; else spatne "nastavit podruhé selhalo"; vypsat; fi
  neni "nastavit: „n“ = na GitHub nic" "$T/gh-volani.txt"
  stejne "nastavit: v .env je vše jen jednou" "$(grep -c '^SFTP_' "$T/repo/.env")" 3
  if printf '\n%s\n' "$SFTP_PASSWORD" | GH_KOD=1 bash "$D" nastavit > "$T/log.txt" 2>&1; then spatne "nastavit: nepřihlášené gh prošlo mlčky"; elif grep -q 'Na GitHub jsem nic neuložil' "$T/log.txt"; then ok "nastavit: nepřihlášené gh se ohlásí"; else spatne "nastavit: gh – jiná hláška"; vypsat; fi
  # Nové heslo začne na serveru platit až po chvíli: první dvě přihlášení odmítne náhradník, třetí pustí skutečný sftp.
  printf '#!/bin/sh\necho x >> "%s"\n[ "$(wc -l < "%s")" -gt 2 ] && exec "%s" "$@"\ncat > /dev/null; echo "Permission denied (password)." >&2; exit 255\n' \
    "$T/pokusy.txt" "$T/pokusy.txt" "$(command -v sftp)" > "$T/bin/sftp"; chmod +x "$T/bin/sftp"; hash -r
  if printf '\n%s\nn\n' "$SFTP_PASSWORD" | bash "$D" nastavit > "$T/log.txt" 2>&1; then ok "nastavit: počká, než nové heslo začne platit"; else spatne "nastavit: na nové heslo nepočkal"; vypsat; fi
  stejne "nastavit: uspěl třetí pokus" "$(wc -l < "$T/pokusy.txt" | tr -d ' ')" 3
  rm -f "$T/bin/sftp"; hash -r
  cp "$T/repo/.env" "$T/env"; printf 'SFTP_USERNAME=x\nSFTP_PASSWORD="v uvozovkách"\nSFTP_DATA=x\n' > "$T/repo/.env"
  stejne "uvozovky v hesle zůstanou" "$(cd "$T/repo" && eval "$(grep '^z_env()' "$D")" && z_env SFTP_PASSWORD)" '"v uvozovkách"'
  cp "$T/env" "$T/repo/.env"

  stejne "seznam" "$(bash "$D" seznam | LC_ALL=C sort | tr '\n' ' ')" ".htaccess mapa/ nastaveni.php objednavky/ "
  stejne "seznam složky" "$(bash "$D" seznam objednavky/ | tr '\n' ' ')" "2026100001.json "
  bash "$D" stahni objednavky/2026100001.json > /dev/null; stejne "stahni" "$(cat "$Z/aktualni/objednavky/2026100001.json")" '{"jmeno":"Jan Novák"}'
  echo '{"jmeno":"Nová"}' > "$Z/aktualni/objednavky/2026100001.json"
  bash "$D" nahraj objednavky/2026100001.json > /dev/null; stejne "nahraj" "$(cat "$w/api/data/objednavky/2026100001.json")" '{"jmeno":"Nová"}'
  stejne "nahraj: záloha původní verze" "$(cat "$Z"/pred-zmenou/*/objednavky/2026100001.json)" '{"jmeno":"Jan Novák"}'
  echo '{"nova":1}' > "$Z/aktualni/objednavky/2026100009.json"
  bash "$D" nahraj objednavky/2026100009.json > /dev/null; je "nahraj nového souboru" "$w/api/data/objednavky/2026100009.json"
  mkdir "$w/api/data/objednavky/2026100010.json"; echo '{}' > "$Z/aktualni/objednavky/2026100010.json"
  if bash "$D" nahraj objednavky/2026100010.json > /dev/null 2>&1; then spatne "nahraj: chyba serveru prošla"; else ok "nahraj: chyba serveru = chyba skriptu"; fi
  rmdir "$w/api/data/objednavky/2026100010.json"
  stejne "nahraj: nezůstal dočasný soubor" "$(find "$w/api/data" -name '*.tmp' | wc -l | tr -d ' ')" 0
  bash "$D" zaloha > "$T/log.txt"; stejne "zaloha: počet souborů" "$(sed -n 's/.*(\([0-9]*\) souborů).*/\1/p' "$T/log.txt")" "$(find "$w/api/data" -type f | wc -l | tr -d ' ')"
  rm -rf "$Z/pred-zmenou"
  bash "$D" smaz objednavky/2026100009.json > /dev/null; neni "smaz" "$w/api/data/objednavky/2026100009.json"
  je "smaz: záloha" "$(ls "$Z"/pred-zmenou/*/objednavky/2026100009.json 2>/dev/null || echo /neni)"
  if bash "$D" smaz objednavky/neexistuje.json > /dev/null 2>&1; then spatne "smaz neexistujícího prošlo"; else ok "smaz neexistujícího = chyba"; fi
  if bash "$D" stahni ../../index.html > /dev/null 2>&1; then spatne "cesta s .. prošla"; else ok "cesta mimo data se odmítne"; fi
}

if [ "$CAST" = vse ]; then zkouska_nasazeni; zkouska_kontroly; fi
zkouska_dat
if [ "$chyby" = 0 ]; then echo "Zkouška: vše v pořádku."; else echo "::error::Zkouška selhala."; exit 1; fi
