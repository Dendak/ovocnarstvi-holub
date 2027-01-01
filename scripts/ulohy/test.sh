#!/usr/bin/env bash
# Zkouška pravidelných úloh: api/platby.php, upozorneni.php a ulohy.php z CRONu i z webu, s umělou schránkou (imap.mjs),
# vymyšlenými objednávkami a platbami. Běží na kopii skriptů: poštovní servery jsou v ní přepsané na tento počítač
# a odchozí e-maily se jen ukládají do složky. Spouští ji test-nasazeni.yml; potřebuje php, node, jq a curl.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

W=$(mktemp -d)
IMAP=$((20000 + RANDOM % 20000)); WEB=$((IMAP + 1))
D="$W/web/api/data"; S="$W/web/api/_spolecne.php"
procesy=(); chyb=0
trap 'chmod -R u+w "$W"; kill "${procesy[@]}" 2> /dev/null || true; rm -rf "$W"' EXIT

mkdir -p "$D/objednavky" "$W/schranka" "$W/posta"
cp api/*.php "$W/web/api/"
sed -i -E "s#ssl://[a-z0-9.-]+:993#tcp://127.0.0.1:$IMAP#; s#(tcp|ssl)://[a-z0-9.-]+:(587|465)#tcp://127.0.0.1:9#g; s#^const OVEROVACI_SERVER = '';#const OVEROVACI_SERVER = 'zkouska.invalid';#" "$S"
# Pád na zvoleném místě: když existuje soubor pad-<místo>, PHP tam skončí jako při restartu serveru.
sed -i -E "s#^function (zmenit_objednavku|oznacit_vyrizene)\(.*\{\$#&\n  if (@unlink('$W/pad-\1')) posix_kill(getmypid(), 9);#" "$S"
if grep -n 'wedos\.net:' "$S" || ! grep -q "^const OVEROVACI_SERVER = 'zkouska.invalid';" "$S" || [ "$(grep -c posix_kill "$S")" != 2 ]; then
  echo "CHYBA  kopii skriptů se nepodařilo upravit pro zkoušku"; exit 1
fi

# Odchozí pošta: každý e-mail do souboru (a pád při odesílání).
cat > "$W/sendmail" << EOF
#!/bin/sh
cat > "\$(mktemp "$W/posta/XXXXXXXX")"
if rm "$W/pad-odeslani" 2> /dev/null; then pkill -9 -f "$W/web/api/platby.php"; fi
EOF
chmod +x "$W/sendmail"
PHP=(php -d "sendmail_path=$W/sendmail")

touch "$W/schranka/prikazy.log"
node scripts/ulohy/imap.mjs "$IMAP" "$W/schranka" & procesy+=($!)
"${PHP[@]}" -S "127.0.0.1:$WEB" -t "$W/web" > "$W/web.log" 2>&1 & procesy+=($!)
for _ in $(seq 50); do
  if (: < "/dev/tcp/127.0.0.1/$IMAP") 2> /dev/null && (: < "/dev/tcp/127.0.0.1/$WEB") 2> /dev/null; then break; fi
  sleep 0.1
done

# schranka <chování> = heslo v nastavení; stav <filtr jq> = upravit stav.json; pozdeji = jako by uplynulo 10 minut
schranka() { printf '<?php exit; ?>\n{"heslo_platby":"%s"}' "$1" | tee "$D/nastaveni.php" > "$D/nastaveni-zaloha.php"; }
stav() { jq "$1" "$D/stav.json" > "$W/stav" && cp "$W/stav" "$D/stav.json"; }
pozdeji() { stav '.kontrola -= 600'; }
z_cronu() { kod=0; vystup=$("${PHP[@]}" "$W/web/api/$1" 2>> "$W/cron.err") || kod=$?; }
z_webu() { kod=$(curl -s -o "$W/telo" -w '%{http_code}' "http://127.0.0.1:$WEB/api/$1"); vystup=$(cat "$W/telo"); }
kontrola() { pozdeji; z_cronu platby.php; }
over() { # over <co> <skutečnost> <vzor>
  if [[ "$2" == $3 ]]; then echo "OK     $1"; else echo "CHYBA  $1: čekáno '$3', je '$2'"; chyb=$((chyb + 1)); fi
}
objednavka() { # objednavka <VS> <částka> [úprava jq]
  jq -n --arg vs "$1" --argjson c "$2" '{cislo: "OH-\($vs[0:6])-\($vs[6:])", vs: $vs, castka: $c, celkem: $c, platba: "prevod", zaplaceno: 0, platby: [],
    jmeno: "Zkouška", email: "zkouska@example.com", souhrn: "zkouška", datum: "", vytvoreno: (now | todate)}' | jq "${3:-.}" > "$D/objednavky/$1.json"
}
zprava() { # zprava <číslo> <VS> <částka> [dkim=pass|dkim=fail]
  cat > "$W/schranka/$1.eml" << EOF
From: Ceska sporitelna <info@csas.cz>
Subject: Upozorneni na platbu
Authentication-Results: zkouska.invalid; ${4:-dkim=pass} header.d=csas.cz
Content-Type: text/plain; charset=utf-8

Směr platby: příchozí
Variabilní symbol: $2
Částka v měně účtu: $3,00 Kč
Datum a čas platby: 01.01.2027 10:00
Číslo účtu protistrany: 123456789/0100
Zpráva pro příjemce: zkouska
EOF
}
ucet() { jq -r '"\(.zaplaceno) Kč, plateb \(.platby | length)"' "$D/objednavky/$1.json"; }
posta() { # předměty e-mailů od minula
  local f; for f in "$W"/posta/*; do [ -e "$f" ] || continue; sed -n 's/^Subject: =?UTF-8?B?\([^?]*\)?=.*/\1/p' "$f" | base64 -d; echo ' #'; rm "$f"; done | sort | tr -d '\n'
}

echo "== Než cokoli poběží"
schranka funguje
z_webu ulohy.php;       over 'hlídání hlásí, že úlohy neběží' "$kod $vystup" '503 {"ok":false,*null*'

echo "== Běžný provoz"
z_cronu platby.php;     over 'CRON: kontrola plateb' "$kod $vystup" '0 {"ok":true,"zprav":0,*'
z_cronu upozorneni.php; over 'CRON: večerní přehled' "$kod $vystup" '0 {"ok":true,"vysledek":"*'
z_webu ulohy.php;       over 'hlídání je spokojené' "$kod $vystup" '200 {"ok":true,"minuty":{"cron_platby":0,"cron_prehled":0,"schranka":0}}'
z_webu upozorneni.php;  over 'web nevidí podrobnosti přehledu' "$kod $vystup" '200 {"ok":true}'
pred=$(wc -l < "$W/schranka/prikazy.log"); pozdeji
z_webu platby.php;      over 'web nevidí podrobnosti kontroly' "$kod $vystup" '200 {"ok":true}'
over 'dokud běží CRON, návštěva do schránky nesahá' "$(wc -l < "$W/schranka/prikazy.log")" "$pred"

echo "== Platba"
objednavka 270101123 500; zprava 11 270101123 500
kontrola;               over 'platba se zpracuje' "$kod $vystup" '0 {"ok":true,"zprav":1,"z_banky":1,"sparovano":1}'
over 'je připsaná' "$(ucet 270101123)" '500 Kč, plateb 1'
over 'farma dostala e-mail' "$(posta)" 'ZAPLACENO OH-270101-123 | * #'
kontrola;               over 'podruhé už se nečte' "$kod $vystup" '0 {"ok":true,"zprav":0,*'
over 'naváže za poslední zprávou' "$(grep SEARCH "$W/schranka/prikazy.log" | tail -1)" 'UID SEARCH UID 12:\* FROM "csas.cz"'
zprava 12 270101123 500; kontrola
over 'stejné upozornění podruhé nic nezmění' "$(ucet 270101123), e-maily: $(posta)" '500 Kč, plateb 1, e-maily: '
rm "$D/stav.json"; z_cronu platby.php
over 'ani po ztrátě stav.json' "$vystup $(ucet 270101123), e-maily: $(posta)" '*"zprav":2,* 500 Kč, plateb 1, e-maily: '
objednavka 270101128 300 'del(.zaplaceno) | .platby = ""'; zprava 13 270101128 300; kontrola
over 'ručně zapsaná objednávka s neúplnými poli' "$(ucet 270101128), e-maily: $(posta)" '300 Kč, plateb 1, e-maily: ZAPLACENO *'
zprava 14 270101999 700; kontrola; over 'platba bez objednávky: e-mail' "$(posta)" 'NESPÁROVANÁ PLATBA 700*'
kontrola;               over 'jen jednou' "$(posta)" ''
zprava 15 270101123 900 dkim=fail; kontrola; over 'neověřená zpráva: e-mail' "$(posta)" 'NEOVĚŘENÉ upozornění na platbu 900*'
over 'a nic se nepřipíše' "$(ucet 270101123)" '500 Kč, plateb 1'

echo "== Běh spadne uprostřed"
pad() { # pad <místo> <číslo zprávy> <e-maily>
  local vs=$((270101200 + $2))
  objednavka $vs 400; zprava "$2" $vs 400; touch "$W/pad-$1"; kontrola
  over "$1: PHP opravdu spadlo" "$kod" 137
  kontrola; over "$1: platba není ztracená ani dvakrát" "$kod $(ucet $vs), e-maily: $(posta)" "0 400 Kč, plateb 1, e-maily: $3"
}
pad zmenit_objednavku 21 'ZAPLACENO OH-270101-221 | * #'
pad oznacit_vyrizene 22 ''   # připsaná je, jen o ní nepřijde e-mail (mezi dvěma zápisy do souboru)
pad odeslani 23 'ZAPLACENO OH-270101-223 | * #'

echo "== Stav nejde uložit"
objednavka 270101125 600; zprava 31 270101125 600; pozdeji; chmod a-w "$D"
for _ in 1 2; do z_cronu platby.php; over 'nic se nepřipíše ani nepošle' "$kod $vystup $(ucet 270101125), e-maily: $(posta)" '1 {"ok":false,"duvod":"ulozeni"} 0 Kč, plateb 0, e-maily: '; done
over 'do logu serveru to zapíše' "$(sort -u "$W/cron.err")" '*stav.json se nepodařilo uložit'; : > "$W/cron.err"
chmod u+w "$D"; kontrola
over 'po opravě se platba doplní, jednou' "$(ucet 270101125), e-maily: $(posta)" '600 Kč, plateb 1, e-maily: ZAPLACENO OH-270101-125 | * #'

echo "== Poškozená objednávka"
objednavka 270101127 800; zprava 41 270101126 100; zprava 42 270101127 800; echo 'rozbité' > "$D/objednavky/270101126.json"
kontrola;               over 'nezastaví ostatní platby' "$kod $(ucet 270101127)" '0 800 Kč, plateb 1'
over 'farma o ní ví' "$(posta)" 'PLATBA K RUČNÍ KONTROLE #ZAPLACENO OH-270101-127 | * #'
kontrola;               over 'jen jednou' "$vystup $(posta)" '*"zprav":0,* '

objednavka 270101129 200; zprava 51 270101129 200
for v in spatne-heslo nejde-otevrit nejde-hledat spojeni-spadne nejde-stahnout; do
  echo "== Výpadek: $v"
  schranka "$v"
  kontrola;             over 'CRON skončí chybou' "$kod $vystup" '1 {"ok":false,*'
  z_webu platby.php;    over 'chyba se neschová' "$kod $vystup" '200 {"ok":false}'
  kontrola;             over 'opakovaná chyba je v logu jednou' "$(grep -c "$(jq -r .chyba "$D/stav.json")" "$D/log.txt")" 1
  over 'zpráva se nepřeskočila' "$(jq .posledni "$D/stav.json")" 42
done
over 'krátký výpadek farmu neruší' "$(posta)" ''
z_webu ulohy.php;       over 'ani hlídání' "$kod" 200
stav '.vypadek.od -= 3600'; kontrola
over 'po hodině přijde e-mail' "$(posta)" 'POZOR: platby se samy nepřipisují #'
kontrola;               over 'jen jeden' "$(posta)" ''
stav '.vysledek.cas = (now - 7200 | todate)'
z_webu ulohy.php;       over 'hlídání dvouhodinový výpadek hlásí' "$kod $vystup" '503 {"ok":false,*"schranka":120}}'
schranka funguje; kontrola
over 'po opravě se platba doplní' "$kod $(ucet 270101129)" '0 200 Kč, plateb 1'
over 'farma ví, že to zase jde' "$(posta)" 'V POŘÁDKU: platby se zase připisují #ZAPLACENO OH-270101-129 | * #'
kontrola;               over 'a pak je klid' "$(jq -c '[.chyba, .vypadek]' "$D/stav.json") $(posta)" '\[null,null] '
over 'bez poslední zprávy jen 7 dní, ne celá historie' "$(grep SEARCH "$W/schranka/prikazy.log" | grep -cE 'UID (0|1):' || true)" 0

echo "== CRON přestal běžet"
touch -d '2 hours ago' "$D/cron-platby.txt"; objednavka 270101130 250; zprava 61 270101130 250; pozdeji
z_webu platby.php;      over 'zaskočí návštěva e-shopu' "$kod $vystup $(ucet 270101130)" '200 {"ok":true} 250 Kč, plateb 1'
z_webu ulohy.php;       over 'hlídání to pozná i tak' "$kod $vystup" '503 {"ok":false,"minuty":{"cron_platby":120,*'

over 'PHP nic nehlásí (CRON)' "$(cat "$W/cron.err")" ''
over 'PHP nic nehlásí (web)' "$(grep -iE 'warning|notice|deprecated|fatal' "$W/web.log" || true)" ''
echo; if [ "$chyb" = 0 ]; then echo "Vše v pořádku."; else echo "Chyb: $chyb"; exit 1; fi
