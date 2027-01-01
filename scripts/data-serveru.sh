#!/usr/bin/env bash
# Data e-shopu na serveru (složka api/data na VEDOS.hosting) přes SFTP.
# Přihlašovací údaje jsou v .env v kořeni repa (je v .gitignore, vzor .env.example) a nikde se nevypisují.
# Stačí Git pro Windows (obsahuje bash i sftp). V PowerShellu se místo „bash“ píše:
#   & 'C:\Program Files\Git\bin\bash.exe' scripts/data-serveru.sh seznam
#
# Použití (z kořene repa):
#   bash scripts/data-serveru.sh nastavit           – zeptá se na jméno a heslo SFTP, vyzkouší je a uloží do .env;
#                                                     na přání i na GitHub, aby se nasazoval web a mapa
#   bash scripts/data-serveru.sh seznam [složka/]   – výpis souborů (např. objednavky/)
#   bash scripts/data-serveru.sh zaloha             – stáhne celou api/data do zaloha-serveru/<datum-čas>/
#   bash scripts/data-serveru.sh stahni <soubor>    – stáhne jeden soubor do zaloha-serveru/aktualni/<soubor>
#   bash scripts/data-serveru.sh nahraj <soubor>    – nahraje zaloha-serveru/aktualni/<soubor> zpět na server
#   bash scripts/data-serveru.sh smaz <soubor>      – smaže soubor na serveru
# Před „nahraj“ a „smaz“ se serverová verze souboru vždy uloží do zaloha-serveru/pred-zmenou/<datum-čas>/.
# Stažená data obsahují osobní údaje zákazníků – po práci složku zaloha-serveru/ smazat.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077

# Server, port a klíč jdou přepsat jen kvůli zkoušce proti umělému serveru (scripts/nasazeni/test.sh).
SERVER="${SFTP_SERVER:-sftp.vedos.hosting}"
PORT="${SFTP_PORT:-22}"
KLICE="${SFTP_KLICE:-$PWD/scripts/kontrola-serveru/known_hosts}"
REPA="Dendak/ovocnarstvi-holub Dendak/mapa-rozvozu-ovoce"
CAS="$(date +%Y-%m-%d_%H%M%S)"

chyba() { echo "$*" >&2; exit 1; }
# Hodnota z .env doslova do konce řádku – heslo smí obsahovat cokoli, i uvozovky.
z_env() { [ ! -f .env ] || sed -n "s/^$1=//p" .env | tr -d '\r' | head -n 1; }

command -v sftp > /dev/null || chyba "Chybí program sftp (je součástí Gitu pro Windows a OpenSSH)."
DOCASNE="$(mktemp -d)"
trap 'rm -rf "$DOCASNE"' EXIT
# Heslo dostane ssh přes pomocný skript z proměnné prostředí – není na příkazové řádce ani v žádném souboru.
printf '#!/bin/sh\nprintf "%%s\\n" "$SFTP_HESLO_PRO_SSH"\n' > "$DOCASNE/heslo.sh"
chmod 700 "$DOCASNE/heslo.sh"

# Spustí příkazy sftp ze stdin, vypíše jen jejich výstup (bez ozvěny příkazů). Chyba příkazu = konec s chybou;
# příkaz s pomlčkou na začátku smí selhat. BatchMode=no musí být před -b, jinak by se ssh na heslo nezeptalo.
davka() {
  local kod=0
  SFTP_HESLO_PRO_SSH="$HESLO" SSH_ASKPASS="$DOCASNE/heslo.sh" SSH_ASKPASS_REQUIRE=force DISPLAY="${DISPLAY:-:0}" \
    sftp -F none -oLogLevel=ERROR -oBatchMode=no -oUser="$JMENO" -oStrictHostKeyChecking=yes -oUserKnownHostsFile="\"$KLICE\"" \
      -oGlobalKnownHostsFile=/dev/null -oPreferredAuthentications=password -oPubkeyAuthentication=no \
      -oNumberOfPasswordPrompts=1 -oConnectTimeout=20 -P "$PORT" -b - "$SERVER" > "$DOCASNE/vystup.txt" || kod=$?
  grep -v '^sftp> ' "$DOCASNE/vystup.txt" || true
  return "$kod"
}
# Totéž ve složce s daty.
v_datech() { { printf 'cd "%s"\n' "$DATA"; cat; } | davka; }

# Proč se spojení nepovedlo: poslední věcná hláška ssh (sftp za ni vždy přidá „Connection closed“).
duvod() {
  local r
  r="$(grep -vE '^Connect(ion closed|ed to )' "$DOCASNE/chyba.txt" | tail -n 1 | tr -cd '[:print:]' | head -c 200 || true)"
  case "$r" in
    *"Permission denied"*) echo "server odmítl jméno nebo heslo" ;;
    *"Host key verification failed"*) echo "server má jiný klíč, než je v known_hosts – heslo jsem neposlal" ;;
    *) echo "${r:-server spojení zavřel}" ;;
  esac
}

# Složka s daty podle toho, kam účet vidí: celý hosting (www/…), jen web, nebo rovnou api/data.
najit_data() {
  local k
  for k in "" api/data/ www/api/data/ www/domains/ovoce-holub.cz/api/data/ ovoce-holub.cz/api/data/ ovoce-holub.cz/www/api/data/ \
    /www/api/data/ /data/web/virtuals/395099/virtual/www/api/data/; do
    printf -- '-ls -1 "%snastaveni.php"\n' "$k"
  done | davka > "$DOCASNE/kde.txt" 2> "$DOCASNE/chyba.txt" || return 1
  DATA="$(grep 'nastaveni\.php$' "$DOCASNE/kde.txt" | head -n 1)"
  [ -n "$DATA" ] || return 2
  DATA="${DATA%nastaveni.php}"; DATA="${DATA%/}"; DATA="${DATA:-.}"
}

if [ "${1:-}" = nastavit ]; then
  JMENO="$(z_env SFTP_USERNAME)"
  echo "Přístup SFTP k webu ovoce-holub.cz (založíte ho na https://client.vedos.hosting u svého webu)."
  IFS= read -rp "Uživatelské jméno SFTP [${JMENO}]: " x; JMENO=${x:-$JMENO}
  IFS= read -rsp "Heslo (při psaní se nezobrazuje): " HESLO; echo
  JMENO="${JMENO%$'\r'}"; HESLO="${HESLO%$'\r'}"
  [ -n "$JMENO" ] && [ -n "$HESLO" ] || chyba "Chybí jméno nebo heslo – nic jsem neuložil."
  case "$JMENO" in *[!A-Za-z0-9._@+-]*) chyba "Jméno obsahuje neobvyklý znak – nic jsem neuložil." ;; esac
  echo "Zkouším přihlášení…"
  # Nové heslo začne na serveru platit až do 2 minut od nastavení, proto ho při odmítnutí ještě chvíli zkouší.
  pokus=1
  while kod=0; najit_data || kod=$?; [ "$kod" = 1 ] && [ "$pokus" -lt 4 ] && [[ "$(duvod)" == *"odmítl jméno"* ]]; do
    [ "$pokus" -gt 1 ] || echo "Server heslo zatím nebere. Nové začne platit až do 2 minut, zkouším to dál – nechte okno otevřené…"
    sleep "${SFTP_CEKANI:-45}"; pokus=$((pokus + 1))
  done
  case "$kod" in
    0) ;;
    2) chyba "Přihlášení funguje, ale nenašel jsem složku api/data. Účet asi vidí jen jinou část hostingu – nic jsem neuložil." ;;
    *) chyba "Přihlášení se nepovedlo: $(duvod). Nic jsem neuložil." ;;
  esac
  # Ostatní řádky .env zůstanou, staré údaje k FTP se odeberou.
  ostatni="$( [ -f .env ] && grep -vE '^(DATA_FTP_|SFTP_)[A-Z_]*=|^# Přístup k' .env || true)"
  printf '%s\n' '# Přístup k serveru přes SFTP (vzor a popis v .env.example).' \
    "SFTP_USERNAME=$JMENO" "SFTP_PASSWORD=$HESLO" "SFTP_DATA=$DATA" ${ostatni:+"$ostatni"} > .env
  echo "Přihlášení funguje, data e-shopu jsou v „$DATA“. Uloženo do .env."
  if ! command -v gh > /dev/null || ! gh auth status > /dev/null 2>&1; then
    echo "Na GitHub jsem nic neuložil (program gh chybí nebo není přihlášený) – web se zatím nenasadí." >&2
    echo "Spusťte „gh auth login“ a pak znovu „nastavit“, nebo vložte secrets SFTP_USERNAME a SFTP_PASSWORD ručně: $REPA" >&2
    exit 1
  fi
  IFS= read -rp "Uložit stejný přístup i na GitHub, aby se zase nasazoval web a mapa rozvozu? [A/n] " x || x=n
  case "${x%$'\r'}" in n|N|ne|Ne|NE) echo "Na GitHub jsem nic neuložil, web se zatím nenasadí."; exit 0 ;; esac
  kod=0
  for r in $REPA; do
    if printf '%s' "$JMENO" | gh secret set SFTP_USERNAME --repo "$r" > /dev/null && printf '%s' "$HESLO" | gh secret set SFTP_PASSWORD --repo "$r" > /dev/null; then
      echo "Uloženo na GitHub: $r"
    else
      echo "Na GitHub se nepodařilo uložit: $r" >&2; kod=1
    fi
  done
  exit "$kod"
fi

prikaz="${1:-}"
case "$prikaz" in
  seznam|zaloha|stahni|nahraj|smaz) ;;
  *) awk 'NR >= 7 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "$0"; exit 1 ;;
esac
JMENO="$(z_env SFTP_USERNAME)"; HESLO="$(z_env SFTP_PASSWORD)"; DATA="$(z_env SFTP_DATA)"
if [ -z "$JMENO" ] || [ -z "$HESLO" ] || [ -z "$DATA" ]; then
  chyba "V .env chybí přístup SFTP k novému hostingu (údaje k FTP vedou na starý server). Spusťte: bash scripts/data-serveru.sh nastavit"
fi
case "$DATA" in *[!A-Za-z0-9._/-]*) chyba "SFTP_DATA v .env obsahuje neobvyklý znak." ;; esac

# Cesta na serveru: relativní, bez „..“ a jen s běžnými znaky.
overit_cestu() {
  [ -n "${1:-}" ] || chyba "Chybí název souboru (např. objednavky/12345678.json)."
  [[ "$1" =~ ^[A-Za-z0-9._@+-]+(/[A-Za-z0-9._@+-]+)*$ && "/$1/" != */../* && "/$1" != */-* ]] || chyba "Neplatná cesta: $1"
}
# Serverová verze souboru do zaloha-serveru/pred-zmenou/<čas>/. 0 = uložená, 3 = na serveru není, 1 = chyba.
zalohovat() {
  local cil="zaloha-serveru/pred-zmenou/$CAS/$1"
  printf -- '-ls -1 "%s"\n' "$1" | v_datech > "$DOCASNE/je.txt" 2> /dev/null || return 1
  [ -s "$DOCASNE/je.txt" ] || return 3
  mkdir -p "$(dirname "$cil")"
  printf 'get "%s" "%s"\n' "$1" "$cil" | v_datech > /dev/null || return 1
  echo "Záloha: $cil"
}

f="${2:-}"
case "$prikaz" in
  seznam)
    if [ -n "$f" ]; then overit_cestu "${f%/}"; fi
    # Dlouhý výpis (-n = tvar nezávislý na serveru): práva, odkazy, vlastník, skupina, velikost, datum (3 pole), jméno.
    printf 'ls -lan "%s"\n' "${f:-.}" | v_datech > "$DOCASNE/seznam.txt" || chyba "Výpis se nepovedl: ${f:-api/data}"
    awk '/^[-dl]/ { n = $9; for (i = 10; i <= NF; i++) n = n " " $i; sub(/.*\//, "", n); if (n != "." && n != "..") print n ($1 ~ /^d/ ? "/" : "") }' "$DOCASNE/seznam.txt"
    ;;
  zaloha)
    mkdir -p zaloha-serveru
    printf 'get -r . "zaloha-serveru/%s"\n' "$CAS" | v_datech > /dev/null || chyba "Stažení selhalo – záloha v zaloha-serveru/$CAS není úplná."
    echo "Staženo do zaloha-serveru/$CAS ($(find "zaloha-serveru/$CAS" -type f | wc -l | tr -d ' ') souborů)."
    ;;
  stahni)
    overit_cestu "$f"; cil="zaloha-serveru/aktualni/$f"
    mkdir -p "$(dirname "$cil")"
    printf 'get "%s" "%s"\n' "$f" "$cil" | v_datech > /dev/null || chyba "Stažení selhalo: $f"
    echo "Staženo: $cil"
    ;;
  nahraj)
    overit_cestu "$f"; zdroj="zaloha-serveru/aktualni/$f"
    [ -f "$zdroj" ] || chyba "Chybí $zdroj (nejdřív: stahni $f)."
    kod=0; zalohovat "$f" || kod=$?
    [ "$kod" = 0 ] || [ "$kod" = 3 ] || chyba "Serverovou verzi se nepodařilo zálohovat – nic jsem nenahrál: $f"
    # Nahraje se vedle a hotový soubor se přejmenuje: web nikdy nečte půlku souboru a při chybě zůstane původní.
    vedle="$f.$(printf '%08x' "$((RANDOM * RANDOM))").tmp"
    if ! printf 'put "%s" "%s"\nrename "%s" "%s"\n' "$zdroj" "$vedle" "$vedle" "$f" | v_datech > /dev/null; then
      printf -- '-rm "%s"\n' "$vedle" | v_datech > /dev/null 2>&1 || true
      chyba "Nahrání selhalo, na serveru zůstala původní verze: $f"
    fi
    echo "Nahráno: $f"
    ;;
  smaz)
    overit_cestu "$f"
    kod=0; zalohovat "$f" || kod=$?
    [ "$kod" != 3 ] || chyba "Na serveru není: $f"
    [ "$kod" = 0 ] || chyba "Serverovou verzi se nepodařilo zálohovat – nic jsem nesmazal: $f"
    printf 'rm "%s"\n' "$f" | v_datech > /dev/null || chyba "Smazání selhalo: $f"
    echo "Smazáno na serveru: $f"
    ;;
esac
