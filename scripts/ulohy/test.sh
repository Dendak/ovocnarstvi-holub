#!/usr/bin/env bash
# Zkouška pravidelných úloh: api/platby.php, upozorneni.php a ulohy.php z CRONu i z webu, s umělou schránkou (imap.mjs)
# a vymyšlenými daty. Běží na kopii skriptů, ve které jsou poštovní servery přepsané na tento počítač – nic neodešle.
# Spouští ji test-nasazeni.yml; potřebuje php, node, jq a curl.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

W=$(mktemp -d)
IMAP=$((20000 + RANDOM % 20000)); WEB=$((IMAP + 1))
D="$W/web/api/data"
procesy=(); chyb=0
trap 'kill "${procesy[@]}" 2> /dev/null || true; rm -rf "$W"' EXIT

mkdir -p "$D"
cp api/*.php "$W/web/api/"
sed -i -E "s#ssl://[a-z0-9.-]+:993#tcp://127.0.0.1:$IMAP#; s#(tcp|ssl)://[a-z0-9.-]+:(587|465)#tcp://127.0.0.1:9#g" "$W/web/api/_spolecne.php"
if grep -n 'wedos\.net:' "$W/web/api/_spolecne.php"; then echo "CHYBA  v kopii zůstal skutečný poštovní server"; exit 1; fi

: > "$W/imap.log"
node scripts/ulohy/imap.mjs "$IMAP" "$W/imap.log" & procesy+=($!)
php -d disable_functions=mail -S "127.0.0.1:$WEB" -t "$W/web" > "$W/web.log" 2>&1 & procesy+=($!)
for _ in $(seq 50); do
  if (: < "/dev/tcp/127.0.0.1/$IMAP") 2> /dev/null && (: < "/dev/tcp/127.0.0.1/$WEB") 2> /dev/null; then break; fi
  sleep 0.1
done

# schranka <chování> = heslo v nastavení; stav <filtr jq> = upravit stav.json; pozdeji = jako by mezitím uplynulo 10 minut
schranka() { printf '<?php exit; ?>\n{"heslo_platby":"%s"}' "$1" | tee "$D/nastaveni.php" > "$D/nastaveni-zaloha.php"; }
stav() { jq "$1" "$D/stav.json" > "$W/stav" && cp "$W/stav" "$D/stav.json"; }
pozdeji() { stav '.kontrola -= 600'; }
z_cronu() { kod=0; vystup=$(php -d disable_functions=mail "$W/web/api/$1" 2>> "$W/cron.err") || kod=$?; }
z_webu() { kod=$(curl -s -o "$W/telo" -w '%{http_code}' "http://127.0.0.1:$WEB/api/$1"); vystup=$(cat "$W/telo"); }
over() { # over <co> <skutečnost> <vzor>
  if [[ "$2" == $3 ]]; then echo "OK     $1"; else echo "CHYBA  $1: čekáno '$3', je '$2'"; chyb=$((chyb + 1)); fi
}

echo "== Než cokoli poběží"
schranka prazdna
z_webu ulohy.php;      over 'hlídání hlásí, že úlohy neběží' "$kod $vystup" '503 {"ok":false,*null*'

echo "== Běžný provoz"
z_cronu platby.php;    over 'CRON: kontrola plateb' "$kod $vystup" '0 {"ok":true,"zprav":0,*'
z_cronu upozorneni.php; over 'CRON: večerní přehled' "$kod $vystup" '0 {"ok":true,"vysledek":"*'
z_webu ulohy.php;      over 'hlídání je spokojené' "$kod $vystup" '200 {"ok":true,"minuty":{"cron_platby":0,"cron_prehled":0,"schranka":0}}'
z_webu platby.php;     over 'web nevidí podrobnosti' "$kod $vystup" '200 {"ok":true}'
z_webu upozorneni.php; over 'web nevidí podrobnosti přehledu' "$kod $vystup" '200 {"ok":true}'

for v in spatne-heslo nejde-otevrit nejde-hledat spojeni-spadne nejde-stahnout; do
  echo "== Výpadek: $v"
  schranka "$v"; pozdeji
  z_cronu platby.php;  over 'CRON skončí chybou' "$kod $vystup" '1 {"ok":false,*'
  z_webu platby.php;   over 'chyba se neschová ani těsně po kontrole' "$kod $vystup" '200 {"ok":false}'
  pozdeji; z_cronu platby.php
  over 'opakovaná chyba je v logu jednou' "$(grep -c "$(jq -r .chyba "$D/stav.json")" "$D/log.txt")" 1
  over 'zpráva se nepřeskočila' "$(jq .posledni "$D/stav.json")" 0
done
z_webu ulohy.php;      over 'krátký výpadek hlídání nehlásí' "$kod" 200
stav '.vysledek.cas = (now - 7200 | todate)'
z_webu ulohy.php;      over 'dvouhodinový výpadek schránky hlásí' "$kod $vystup" '503 {"ok":false,*"schranka":120}}'

echo "== Zpráva od banky po výpadku"
schranka funguje; pozdeji
z_cronu platby.php;    over 'zpráva se zpracuje' "$kod $vystup" '0 {"ok":true,"zprav":1,*'
over 'chyba zmizela' "$(jq .chyba "$D/stav.json")" null
pozdeji; z_cronu platby.php; over 'podruhé už ne' "$kod $vystup" '0 {"ok":true,"zprav":0,*'
over 'naváže za poslední zprávou' "$(grep SEARCH "$W/imap.log" | tail -1)" 'UID SEARCH UID 8:\* FROM "csas.cz"'
over 'bez poslední zprávy jen 7 dní, ne celá historie' "$(grep SEARCH "$W/imap.log" | grep -v 'UID 8:' | grep -vc SINCE || true)" 0

echo "== CRON přestal běžet"
touch -d '2 hours ago' "$D/cron-platby.txt"; pozdeji
z_webu platby.php;     over 'volání z webu schránku přečte' "$kod $vystup" '200 {"ok":true}'
z_webu ulohy.php;      over 'hlídání to pozná i tak' "$kod $vystup" '503 {"ok":false,"minuty":{"cron_platby":120,*'

over 'PHP nic nehlásí (CRON)' "$(cat "$W/cron.err")" ''
over 'PHP nic nehlásí (web)' "$(grep -iE 'warning|notice|deprecated|fatal' "$W/web.log" || true)" ''
echo; if [ "$chyb" = 0 ]; then echo "Vše v pořádku."; else echo "Chyb: $chyb"; exit 1; fi
