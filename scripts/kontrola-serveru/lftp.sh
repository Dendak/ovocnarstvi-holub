#!/usr/bin/env bash
# Spojení s webhostingem (VEDOS.hosting) přes SFTP – lftp pro workflow deploy-wedos.yml, kontrola-serveru.yml
# a smazat-objednavky.yml; „zjistit“ a „davka“ používá i nasazení v repu Dendak/mapa-rozvozu-ovoce.
# Cesty se píšou od kořene webu (api/x.php); složku webu na serveru si skript najde sám.
#
#   lftp.sh zjistit              přihlásí se a najde složku živého webu (uloží ji do $PRACOVNI/koren.txt)
#   lftp.sh vypis SOUBOR         rekurzivní výpis celého webu (find -l) do SOUBORU
#   lftp.sh stahnout SEZNAM CIL  stáhne soubory ze SEZNAMU do složky CIL
#   lftp.sh stahnout-jeden CESTA CIL  stáhne jeden soubor; kód 3 = na serveru není, 1 = chyba spojení
#   lftp.sh nahrat MISTNI CESTA  nahraje jeden soubor
#   lftp.sh smazat CESTA         smaže jeden soubor a ověří, že zmizel
#   lftp.sh davka PRIKAZY        provede ve složce webu příkazy lftp ze souboru PRIKAZY (nasazení, scripts/nasazeni)
#
# Heslo jde do lftp jen přes proměnnou LFTP_PASSWORD (open --env-password): není na příkazové řádce ani v žádném
# souboru. Jméno a server jsou jen v dočasném skriptu v $PRACOVNI (smaže se). Žádné set -x.
# Klíč serveru je pevně v known_hosts – k podvrženému serveru se skript nepřihlásí, heslo mu tedy ani nepošle.
set -euo pipefail
ZDE="$(cd "$(dirname "$0")" && pwd)"

: "${SFTP_USERNAME:?chybí secret SFTP_USERNAME}" "${SFTP_PASSWORD:?chybí secret SFTP_PASSWORD}"
: "${PRACOVNI:?chybí PRACOVNI}"
export LFTP_PASSWORD="$SFTP_PASSWORD"
export TZ=UTC LC_ALL=C.UTF-8
# Server, port a klíč jdou přepsat jen kvůli zkoušce proti umělému serveru (scripts/nasazeni/test.sh).
SERVER="${SFTP_SERVER:-sftp.vedos.hosting}"
PORT="${SFTP_PORT:-22}"
KLICE="${SFTP_KLICE:-$ZDE/known_hosts}"
KOREN="$PRACOVNI/koren.txt"
mkdir -p "$PRACOVNI"
umask 077

case "$SERVER$PORT$SFTP_USERNAME$KLICE" in
  *[!A-Za-z0-9._@/+-]*) echo "::error::Jméno SFTP, server nebo cesta ke klíči obsahuje nepovolený znak"; exit 1 ;;
esac

# Společná nastavení: krátké časové limity (lftp jinak zkouší spojení dlouho znovu), chyba = konec skriptu.
# Soubor se nahraje vedle pod jménem .in.* a teprve hotový se přejmenuje: web nikdy neuvidí půlku souboru.
ZAKLAD="set cmd:fail-exit yes
set cmd:interactive no
set net:timeout 30
set net:max-retries 3
set net:reconnect-interval-base 3
set net:reconnect-interval-max 10
set sftp:auto-confirm no
set sftp:connect-program \"ssh -a -x -F none -o StrictHostKeyChecking=yes -o UserKnownHostsFile=$KLICE -o GlobalKnownHostsFile=/dev/null -o PreferredAuthentications=password -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 -o ConnectTimeout=20\"
set xfer:clobber yes
set xfer:use-temp-file yes
set xfer:temp-file-name .in.*"

# Spustí příkazy ze stdin. Výstup lftp jde na stdout/stderr. LIMIT = nejdelší doba běhu v sekundách.
spustit() {
  local skript kod=0
  skript="$(mktemp "$PRACOVNI/lftp.XXXXXX")"
  {
    printf '%s\n' "$ZAKLAD"
    printf 'open -u "%s" --env-password -p %s "sftp://%s"\n' "$SFTP_USERNAME" "$PORT" "$SERVER"
    cat
  } > "$skript"
  timeout "${LIMIT:-600}" lftp --norc -f "$skript" || kod=$?
  rm -f "$skript"
  return "$kod"
}

koren() {
  [ -s "$KOREN" ] || { echo "::error::Složka webu není zjištěná (krok „Spojení“ neproběhl)." >&2; return 1; }
  cat "$KOREN"
}
# Totéž co spustit, ale příkazy ze stdin se provedou ve složce webu.
ve_webu() {
  local k
  k="$(koren)" || return 1
  { printf 'cd "%s"\n' "$k"; cat; } | spustit
}
# Chybová hláška lftp na jeden řádek, bez řídicích znaků (na začátku řádku by „::“ byl příkaz pro GitHub).
hlaska() { tr -d '\r' < "$1" | tr '\n' ' ' | tr -cd '[:print:]' | head -c 300; }
# Je ve výpisu (jedno jméno na řádek, složky končí lomítkem) položka tohoto jména?
obsahuje() { [ -f "$1" ] && sed 's#[/@]$##' "$1" | grep -qxF -- "$2"; }

case "${1:-}" in
  zjistit)
    rm -f "$KOREN"
    echo "Přihlašuji se na $SERVER (SFTP, klíč serveru ověřen)."
    if ! printf 'cls -1aBF > "%s"\n' "$PRACOVNI/uvod.txt" | spustit 2> "$PRACOVNI/chyba.txt"; then
      echo "::error::Přihlášení na $SERVER selhalo: $(hlaska "$PRACOVNI/chyba.txt")"
      echo "Zkontrolujte secrets SFTP_USERNAME a SFTP_PASSWORD (přístup se zakládá na https://client.vedos.hosting)."
      exit 1
    fi
    # Kde je web: podle účtu rovnou ve složce po přihlášení, ve www/, nebo ve složce domény. Poznává se podle souborů.
    kandidati=(. www www/domains/ovoce-holub.cz ovoce-holub.cz ovoce-holub.cz/www /www /data/web/virtuals/395099/virtual/www)
    if [ -n "${SFTP_SLOZKA:-}" ]; then
      [[ "$SFTP_SLOZKA" =~ ^[A-Za-z0-9._/-]+$ ]] || { echo "::error::SFTP_SLOZKA obsahuje nepovolený znak"; exit 1; }
      kandidati=("$SFTP_SLOZKA")
    else
      while IFS= read -r s; do
        [[ "$s" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*/$ ]] || continue
        for k in "${s%/}" "$s"www; do
          case " ${kandidati[*]} " in *" $k "*) ;; *) kandidati+=("$k") ;; esac
        done
      done < <(head -n 30 "$PRACOVNI/uvod.txt")
    fi
    {
      echo 'set cmd:fail-exit no'
      for i in "${!kandidati[@]}"; do
        printf 'cls -1aBF "%s/" > "%s"\n' "${kandidati[$i]}" "$PRACOVNI/web-$i.txt"
        printf 'cls -1aBF "%s/api/data/" > "%s"\n' "${kandidati[$i]}" "$PRACOVNI/data-$i.txt"
      done
    } | spustit 2> /dev/null || true
    nalezeno=""; bez_dat=""
    for i in "${!kandidati[@]}"; do
      if obsahuje "$PRACOVNI/web-$i.txt" eshop.html && obsahuje "$PRACOVNI/web-$i.txt" api; then
        # Živý web pozná podle nastavení v api/data – to v žádné kopii z repa není.
        if obsahuje "$PRACOVNI/data-$i.txt" nastaveni.php; then nalezeno="${kandidati[$i]}"; break; fi
        bez_dat="$bez_dat ${kandidati[$i]}"
      fi
    done
    rm -f "$PRACOVNI"/web-*.txt "$PRACOVNI"/data-*.txt
    if [ -z "$nalezeno" ]; then
      echo "::error::Po přihlášení jsem nenašel složku živého webu (eshop.html a api/data/nastaveni.php).${bez_dat:+ Web bez dat e-shopu je v:$bez_dat.}"
      echo "  Ve složce po přihlášení je: $(grep '/$' "$PRACOVNI/uvod.txt" | head -n 20 | tr '\n' ' ' | tr -cd '[:print:]')"
      echo "  Správnou složku zapište do proměnné repozitáře SFTP_SLOZKA (Settings → Secrets and variables → Actions → Variables)."
      exit 1
    fi
    printf '%s\n' "$nalezeno" > "$KOREN"
    rm -f "$PRACOVNI/uvod.txt" "$PRACOVNI/chyba.txt"
    echo "Složka webu na serveru: $nalezeno"
    ;;
  vypis)
    printf 'find -l . > "%s"\n' "$2" | ve_webu
    echo "Výpis: $(wc -l < "$2") řádků."
    ;;
  stahnout)
    seznam="$2"; cil="$3"
    mkdir -p "$cil"
    # Cesty v seznamu prošly v porovnat.mjs kontrolou BEZPECNA_CESTA – přesto znovu, skript lftp nesmí
    # dostat nic, co by bral jako příkaz.
    prikazy=""
    while IFS= read -r cesta; do
      [ -n "$cesta" ] || continue
      if ! [[ "$cesta" =~ ^[A-Za-z0-9._@+-]+(/[A-Za-z0-9._@+-]+)*$ ]] || [[ "/$cesta/" == */../* || "/$cesta/" == */./* || "/$cesta" == */-* ]]; then
        echo "  přeskočeno (neobvyklý název)"; continue
      fi
      mkdir -p "$cil/$(dirname "$cesta")"
      prikazy+="get \"$cesta\" -o \"$cil/$cesta\""$'\n'
    done < "$seznam"
    [ -n "$prikazy" ] || { echo "Nic ke stažení."; exit 0; }
    # Chyba jednoho souboru nesmí zastavit ostatní – chybějící soubor pak porovnat.mjs ohlásí.
    printf 'set cmd:fail-exit no\n%s' "$prikazy" | ve_webu || true
    echo "Staženo: $(find "$cil" -type f | wc -l) souborů."
    ;;
  stahnout-jeden)
    cesta="${2#/}"; slozka="$(dirname "$cesta")"
    rm -f "$3"
    printf 'cls -1aBF "%s/" > "%s"\n' "$slozka" "$PRACOVNI/obsah.txt" | ve_webu || exit 1
    if ! obsahuje "$PRACOVNI/obsah.txt" "$(basename "$cesta")"; then rm -f "$PRACOVNI/obsah.txt"; exit 3; fi
    rm -f "$PRACOVNI/obsah.txt"
    printf 'get "%s" -o "%s"\n' "$cesta" "$3" | ve_webu || exit 1
    ;;
  nahrat)
    printf 'put "%s" -o "%s"\n' "$2" "${3#/}" | ve_webu
    ;;
  smazat)
    cesta="${2#/}"; slozka="$(dirname "$cesta")"; jmeno="$(basename "$cesta")"; vypis="$PRACOVNI/kontrola-smazani.txt"
    # Když se nahrávání přerušilo, soubor zůstal pod dočasným jménem .in.* – pryč musí i ten.
    printf 'set cmd:fail-exit no\nrm -f "%s"\nrm -f "%s/.in.%s"\n' "$cesta" "$slozka" "$jmeno" | ve_webu || true
    printf 'cls -1aBF "%s/" > "%s"\n' "$slozka" "$vypis" | ve_webu
    if obsahuje "$vypis" "$jmeno" || obsahuje "$vypis" ".in.$jmeno"; then rm -f "$vypis"; exit 1; fi
    rm -f "$vypis"
    ;;
  davka)
    ve_webu < "$2"
    ;;
  *)
    echo "použití: lftp.sh zjistit|vypis|stahnout|stahnout-jeden|nahrat|smazat|davka …" >&2; exit 2 ;;
esac
