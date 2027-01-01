#!/usr/bin/env bash
# Zkouška pravidelných úloh: api/platby.php, upozorneni.php a ulohy.php z CRONu i z webu, s umělou schránkou (imap.mjs),
# vymyšlenými objednávkami a platbami. Běží na kopii skriptů: poštovní servery jsou v ní přepsané na tento počítač,
# odchozí e-maily se jen ukládají do složky a klíč banky se místo z DNS vezme odsud, takže si zprávy jde podepsat.
# Spouští ji test-nasazeni.yml a před každým nasazením deploy-wedos.yml; potřebuje php, node, jq, openssl a curl.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

W=$(mktemp -d)
IMAP=$((20000 + RANDOM % 20000)); WEB=$((IMAP + 1))
D="$W/web/api/data"; S="$W/web/api/_spolecne.php"
procesy=(); chyb=0
trap 'chmod -R u+w "$W"; kill "${procesy[@]}" 2> /dev/null || true; rm -rf "$W"' EXIT

mkdir -p "$D/objednavky" "$W/schranka" "$W/posta"
cp api/*.php "$W/web/api/"
openssl genrsa -out "$W/klic" 2048 2> /dev/null
verejny=$(openssl rsa -in "$W/klic" -pubout -outform DER 2> /dev/null | base64 -w0)
sed -i -E "s#ssl://[a-z0-9.-]+:993#tcp://127.0.0.1:$IMAP#; s#(tcp|ssl)://[a-z0-9.-]+:(587|465)#tcp://127.0.0.1:9#g; s#@dns_get_record\([^)]*\)#[['txt' => 'v=DKIM1; p=$verejny']]#" "$S"
# Pád na zvoleném místě: když existuje soubor pad-<místo>, PHP tam skončí jako při restartu serveru.
sed -i -E "s#^function (zmenit_objednavku|oznacit_vyrizene|poslat_email)\(.*\{\$#&\n  if (@unlink('$W/pad-\1')) posix_kill(getmypid(), 9);#" "$S"
if grep -nE '(tcp|ssl|tls)://[a-z0-9]' "$S" | grep -v '//127\.0\.0\.1:' || grep -n 'dns_get_record' "$S" || [ "$(grep -c posix_kill "$S")" != 3 ]; then
  echo "CHYBA  kopii skriptů se nepodařilo upravit pro zkoušku"; exit 1
fi

# Odchozí pošta: každý e-mail do souboru. Soubor posta-nejde (posta-jednou-nejde) = odeslání selže, pad-odeslani = pád těsně po něm.
cat > "$W/sendmail" << EOF
#!/bin/sh
if [ -e "$W/posta-nejde" ] || rm "$W/posta-jednou-nejde" 2> /dev/null; then cat > /dev/null; exit 1; fi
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
# zprava <číslo> <VS> <částka> [úprava textu pro sed] [podepsaná doména]: upozornění banky s podpisem DKIM v nejjednodušší
# podobě (simple, h=from). Při úpravě dkim_pole() nebo dkim_telo() přidat i podpis relaxed.
zprava() {
  local od='From: Ceska sporitelna <info@csas.cz>' telo podpis
  telo=$(sed "${4:-}" << EOF
Směr platby: příchozí
Variabilní symbol: $2
Částka v měně účtu: $3,00 Kč
Datum a čas platby: 01.01.2027 10:00
Číslo účtu protistrany: 123456789/0100
Zpráva pro příjemce: zkouska
EOF
  )
  podpis="DKIM-Signature: v=1; a=rsa-sha256; d=${5:-csas.cz}; s=zkouska; h=from; bh=$(sed 's/$/\r/' <<< "$telo" | openssl dgst -sha256 -binary | base64); b="
  podpis+=$(printf '%s\r\n%s' "$od" "$podpis" | openssl dgst -sha256 -sign "$W/klic" | base64 -w0)
  printf '%s\n' "$podpis" "$od" 'Subject: Upozorneni na platbu' 'Content-Type: text/plain; charset=utf-8' '' "$telo" > "$W/schranka/$1.eml"
}
ucet() { jq -r '"\(.zaplaceno) Kč, plateb \(.platby | length)"' "$D/objednavky/$1.json"; }
posta() { # předměty e-mailů od minula
  local f; for f in "$W"/posta/*; do [ -e "$f" ] || continue; sed -n 's/^Subject: =?UTF-8?B?\([^?]*\)?=.*/\1/p' "$f" | base64 -d; echo ' #'; rm "$f"; done | sort | tr -d '\n'
}
hledani() { grep SEARCH "$W/schranka/prikazy.log" | tail -1; }
datum() { TZ=Europe/Prague LC_ALL=C date -d "$1" +%-d-%b-%Y; }

echo "== Než cokoli poběží"
schranka funguje
z_webu ulohy.php;       over 'hlídání hlásí, že úlohy neběží' "$kod $vystup" '503 {"ok":false,*null*'

echo "== Běžný provoz"
z_cronu platby.php;     over 'CRON: kontrola plateb' "$kod $vystup" '0 {"ok":true,"zprav":0,*'
over 'napoprvé jen posledních 7 dní, ne celá historie' "$(hledani)" "UID SEARCH SINCE $(datum '7 days ago') FROM \"csas.cz\""
z_cronu upozorneni.php; over 'CRON: večerní přehled' "$kod $vystup" '0 {"ok":true,"vysledek":"*'
z_webu ulohy.php;       over 'hlídání je spokojené' "$kod $vystup" '200 {"ok":true,"minuty":{"cron_platby":0,"cron_prehled":0,"schranka":0}}'
z_webu upozorneni.php;  over 'web nevidí podrobnosti přehledu' "$kod $vystup" '200 {"ok":true}'
pred=$(wc -l < "$W/schranka/prikazy.log"); pozdeji
z_webu platby.php;      over 'web nevidí podrobnosti kontroly' "$kod $vystup" '200 {"ok":true}'
z_webu 'platby.php?znovu=1'; over 'odkaz z e-mailu bez přihlášení pošle na přihlášení' "$kod $vystup" '302 '
over 'dokud kontrola z CRONu funguje, návštěva do schránky nesahá' "$(wc -l < "$W/schranka/prikazy.log")" "$pred"

echo "== Platba"
objednavka 270101123 500; zprava 11 270101123 500
kontrola;               over 'platba se zpracuje' "$kod $vystup" '0 {"ok":true,"zprav":1,"z_banky":1,"sparovano":1}'
over 'je připsaná' "$(ucet 270101123)" '500 Kč, plateb 1'
over 'farma dostala e-mail' "$(posta)" 'ZAPLACENO OH-270101-123 | 500 Kč | Zkouška #'
kontrola;               over 'podruhé už se nečte' "$kod $vystup" '0 {"ok":true,"zprav":0,*'
over 'naváže za poslední zprávou' "$(hledani)" 'UID SEARCH UID 12:\* FROM "csas.cz"'
zprava 12 270101123 500; kontrola
over 'stejné upozornění podruhé nic nezmění' "$(ucet 270101123), e-maily: $(posta)" '500 Kč, plateb 1, e-maily: '
rm "$D/stav.json"; z_cronu platby.php
over 'ani po ztrátě stav.json' "$vystup $(ucet 270101123), e-maily: $(posta)" '*"zprav":2,* 500 Kč, plateb 1, e-maily: '
objednavka 270101128 300 'del(.zaplaceno) | .platby = ""'; zprava 13 270101128 300; kontrola
over 'ručně zapsaná objednávka s neúplnými poli' "$(ucet 270101128), e-maily: $(posta)" '300 Kč, plateb 1, e-maily: ZAPLACENO OH-270101-128 | 300 Kč | Zkouška #'
objednavka 270101131 500; zprava 14 270101131 300; kontrola
over 'první část platby' "$(ucet 270101131), e-maily: $(posta)" '300 Kč, plateb 1, e-maily: NEÚPLNÁ PLATBA OH-270101-131 | 300 Kč z 500 Kč | Zkouška #'
zprava 15 270101131 200; kontrola
over 'doplatek se přičte' "$(ucet 270101131), e-maily: $(posta)" '500 Kč, plateb 2, e-maily: ZAPLACENO OH-270101-131 | 500 Kč | Zkouška #'

echo "== Platba, která se nepřipíše"
zprava 16 270101999 700; kontrola
over 'neznámý VS: farma dostane e-mail' "$(posta)" 'NESPÁROVANÁ PLATBA 700 Kč | VS 270101999 #'
kontrola;               over 'jen jednou' "$(posta)" ''
objednavka 270101132 333; objednavka 270101133 333; zprava 17 '' 333; kontrola
over 'bez VS, částka sedí na dvě objednávky' "$(posta)" 'MOŽNÁ PLATBA ZA OH-270101-132 nebo OH-270101-133 | 333 Kč bez VS #'
zprava 18 27010113 333; kontrola
over 'VS bez jedné číslice' "$(posta)" 'MOŽNÁ PLATBA ZA OH-270101-132 nebo OH-270101-133 | 333 Kč s VS 27010113 #'
zprava 19 270101123 950; sed -i 's/; b=......../; b=AAAAAAAA/' "$W/schranka/19.eml"
zprava 20 270101123 900; sed -i 's/900,00/960,00/' "$W/schranka/20.eml"
zprava 21 270101123 970 '' podvod.cz
zprava 22 270101123 980; LC_ALL=C sed -i 's/^From: .*/From: "info@csas.cz" <x@podvod.\xC9x>/' "$W/schranka/22.eml"
kontrola;               over 'falešný podpis, změněná částka, podpis někoho jiného, cizí odesílatel s poškozeným znakem' "$kod $(posta)" \
  '0 NEOVĚŘENÉ upozornění na platbu 950 Kč #NEOVĚŘENÉ upozornění na platbu 960 Kč #NEOVĚŘENÉ upozornění na platbu 970 Kč #NEOVĚŘENÉ upozornění na platbu 980 Kč #'
over 'a nic se nepřipíše' "$(ucet 270101123)" '500 Kč, plateb 1'
zprava 23 270101123 700 's/příchozí/odchozí/'; zprava 24 '' 0 's/.*/Novinky z banky/'; kontrola
over 'odchozí platba a jiná pošta z banky nikoho neruší' "$vystup $(posta)" '*"zprav":2,"z_banky":2,"sparovano":0} '
stav '.uidvalidity = "0" | .vysledek.cas = (now - 864000 | todate)'; kontrola
over 'nová schránka po delším výpadku: čte se od poslední povedené kontroly' "$(hledani)" "UID SEARCH SINCE $(datum '264 hours ago') FROM \"csas.cz\""
over 'a nic se neopakuje' "$vystup $(ucet 270101123), e-maily: $(posta)" '{"ok":true,"zprav":14,"z_banky":10,"sparovano":0} 500 Kč, plateb 1, e-maily: '
zprava 25 270101123 800 's/ Kč/ CZK/'; kontrola
over 'banka změní podobu upozornění: farma to ví' "$kod $(posta)" '0 PLATBA K RUČNÍ KONTROLE #'
kontrola;               over 'jen jednou' "$(posta)" ''

echo "== Běh spadne uprostřed"
pad() { # pad <místo> <číslo zprávy> <e-maily>
  local vs=$((270101200 + $2))
  objednavka $vs 400; zprava "$2" $vs 400; touch "$W/pad-$1"; kontrola
  over "$1: PHP opravdu spadlo" "$kod" 137
  kontrola; over "$1: platba není ztracená ani dvakrát" "$kod $(ucet $vs), e-maily: $(posta)" "0 400 Kč, plateb 1, e-maily: $3"
}
pad zmenit_objednavku 31 'ZAPLACENO OH-270101-231 | 400 Kč | Zkouška #'
pad oznacit_vyrizene 32 ''   # připsaná je, jen o ní nepřijde e-mail (mezi dvěma zápisy do souboru)
pad odeslani 33 'ZAPLACENO OH-270101-233 | 400 Kč | Zkouška #'
zprava 34 270101999 650; touch "$W/pad-poslat_email"; kontrola; kontrola
over 'o platbě bez objednávky se farma dozví i po pádu' "$kod $(posta)" '0 NESPÁROVANÁ PLATBA 650 Kč | VS 270101999 #'
objednavka 270101235 400; zprava 35 270101235 400; objednavka 270101236 150; zprava 36 270101236 150
for _ in 1 2 3; do touch "$W/pad-zmenit_objednavku"; kontrola; done
over 'třikrát spadne na stejné zprávě' "$kod $(ucet 270101236)" '137 0 Kč, plateb 0'
kontrola;               over 'počtvrté ji odloží a pokračuje další' "$kod $(ucet 270101236), e-maily: $(posta)" \
  '0 150 Kč, plateb 1, e-maily: PLATBA K RUČNÍ KONTROLE #ZAPLACENO OH-270101-236 | 150 Kč | Zkouška #'
rm "$W/schranka/25.eml"; stav '.posledni = 0'; kontrola
over 'nové projití schránky (?znovu=1) ji připíše, ostatní ne' "$vystup $(ucet 270101235), e-maily: $(posta)" '*"sparovano":1} 400 Kč, plateb 1, e-maily: ZAPLACENO OH-270101-235 | 400 Kč | Zkouška #'
over 'PHP nic nehlásí' "$(cat "$W/cron.err")" ''

echo "== Stav nejde uložit"
objednavka 270101125 600; zprava 41 270101125 600; pozdeji; chmod a-w "$D"
for _ in 1 2; do z_cronu platby.php; over 'nic se nepřipíše ani nepošle' "$kod $vystup $(ucet 270101125), e-maily: $(posta)" '1 {"ok":false,"duvod":"ulozeni"} 0 Kč, plateb 0, e-maily: '; done
over 'do logu serveru to zapíše' "$(sort -u "$W/cron.err")" 'ovoce-holub: soubor data/stav.json se nepodařilo uložit'
chmod u+w "$D"; kontrola
over 'po opravě se platba doplní, jednou' "$(ucet 270101125), e-maily: $(posta)" '600 Kč, plateb 1, e-maily: ZAPLACENO OH-270101-125 | 600 Kč | Zkouška #'

echo "== E-maily nejdou odeslat"
zprava 42 270101999 750; objednavka 270101143 90; zprava 43 270101143 90; touch "$W/posta-jednou-nejde"; kontrola
over 'kontrola skončí chybou a zprávu si nechá' "$kod $(jq -r .chyba "$D/stav.json"), e-maily: $(posta)" '1 E-mail farmě nejde odeslat, e-maily: '
touch "$W/posta-nejde"; for _ in 1 2 3; do kontrola; done
rm "$W/posta-nejde" "$W/cron.err"; kontrola
over 'po opravě se farma dozví všechno' "$kod $(ucet 270101143), e-maily: $(posta)" \
  '0 90 Kč, plateb 1, e-maily: NESPÁROVANÁ PLATBA 750 Kč | VS 270101999 #ZAPLACENO OH-270101-143 | 90 Kč | Zkouška #'

echo "== Poškozená objednávka"
echo 'rozbité' > "$D/objednavky/270101126.json"; objednavka 270101127 800
zprava 51 270101126 100; zprava 52 270101127 800; zprava 53 270101126 110
kontrola;               over 'nezastaví ostatní platby' "$kod $(ucet 270101127)" '0 800 Kč, plateb 1'
over 'farma o ní ví' "$(posta)" 'PLATBA K RUČNÍ KONTROLE #PLATBA K RUČNÍ KONTROLE #ZAPLACENO OH-270101-127 | 800 Kč | Zkouška #'
kontrola;               over 'jen jednou' "$vystup $(posta)" '*"zprav":0,* '

objednavka 270101129 200; zprava 61 270101129 200
for v in spatne-heslo nejde-otevrit nejde-hledat spojeni-spadne nejde-stahnout; do
  echo "== Výpadek: $v"
  schranka "$v"
  kontrola;             over 'CRON skončí chybou' "$kod $vystup" '1 {"ok":false,*'
  z_webu platby.php;    over 'chyba se neschová' "$kod $vystup" '200 {"ok":false}'
  kontrola;             over 'opakovaná chyba je v logu jednou' "$(grep -c "$(jq -r .chyba "$D/stav.json")" "$D/log.txt")" 1
  over 'zpráva se nepřeskočila' "$(jq .posledni "$D/stav.json")" 53
done
over 'krátký výpadek farmu neruší' "$(posta)" ''
z_webu ulohy.php;       over 'ani hlídání' "$kod" 200
stav '.vypadek.od -= 3600'; kontrola
over 'po hodině přijde e-mail' "$(posta)" 'POZOR: platby se samy nepřipisují #'
stav '.vypadek.pokus -= 3600'; kontrola
over 'jen jeden' "$(posta)" ''
stav '.vysledek.cas = (now - 7200 | todate)'
z_webu ulohy.php;       over 'hlídání dvouhodinový výpadek hlásí' "$kod $vystup" '503 {"ok":false,*"schranka":120}}'
schranka funguje; kontrola
over 'po opravě se platba doplní' "$kod $(ucet 270101129)" '0 200 Kč, plateb 1'
over 'farma ví, že to zase jde' "$(posta)" 'V POŘÁDKU: platby se zase připisují #ZAPLACENO OH-270101-129 | 200 Kč | Zkouška #'
kontrola;               over 'a pak je klid' "$(jq -c '[.chyba, .vypadek]' "$D/stav.json") $(posta)" '\[null,null] '

echo "== Kontrola z CRONu se nedaří nebo neběží"
objednavka 270101171 250; zprava 71 270101171 250; stav '.vysledek.cas = (now - 1200 | todate)'; pozdeji
z_webu platby.php;      over 'zaskočí návštěva e-shopu' "$kod $vystup $(ucet 270101171)" '200 {"ok":true} 250 Kč, plateb 1'
touch -d '2 hours ago' "$D/cron-platby.txt"
z_webu ulohy.php;       over 'hlídání pozná, že CRON neběží' "$kod $vystup" '503 {"ok":false,"minuty":{"cron_platby":120,"cron_prehled":0,"schranka":0}}'

over 'PHP nic nehlásí (CRON)' "$(cat "$W/cron.err")" ''
over 'PHP nic nehlásí (web)' "$(grep -iE 'warning|notice|deprecated|fatal' "$W/web.log" || true)" ''
echo; if [ "$chyb" = 0 ]; then echo "Vše v pořádku."; else echo "Chyb: $chyb"; exit 1; fi
