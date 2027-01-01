#!/usr/bin/env bash
# Nasazení: nahraje sestavený web na VEDOS.hosting přes SFTP (spouští deploy-wedos.yml).
#   bash scripts/nasazeni/nasadit.sh react-verze/dist
# Potřebuje SFTP_USERNAME, SFTP_PASSWORD a PRACOVNI (dočasná složka). Spojení dělá scripts/kontrola-serveru/lftp.sh.
#
# Nahrají se jen nové a změněné soubory, smažou se jen ty, které nahrálo dřívější nasazení a v sestavení už nejsou.
# Co je na serveru navíc (data zákazníků v api/data, soubory hostingu), zůstává netknuté. Když se nasazení přeruší,
# příští běh zbytek dodělá (viz průběžný stav v plan.mjs).
set -euo pipefail
DIST="$(cd "${1:?použití: nasadit.sh SLOZKA_DIST}" && pwd)"
ZDE="$(cd "$(dirname "$0")" && pwd)"
SPOJENI="$ZDE/../kontrola-serveru/lftp.sh"
: "${PRACOVNI:?chybí PRACOVNI}"
P="$PRACOVNI/plan"
rm -rf "$P"; mkdir -p "$P"
trap 'rm -rf "$P"' EXIT

bash "$SPOJENI" zjistit

kod=0
bash "$SPOJENI" stahnout-jeden .ftp-deploy-sync-state.json "$P/stav-server.json" || kod=$?
case "$kod" in
  0)
    if ! node -e 'if (!Array.isArray(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).data)) process.exit(1)' "$P/stav-server.json" 2> /dev/null; then
      echo "::warning::Stav minulého nasazení na serveru je poškozený."
      rm -f "$P/stav-server.json"
    fi ;;
  3) echo "::warning::Na serveru není stav minulého nasazení." ;;
  *) echo "::error::Stav minulého nasazení se nepodařilo stáhnout – nic se nenasadilo."; exit 1 ;;
esac
if [ ! -f "$P/stav-server.json" ]; then
  echo "Nahrají se všechny soubory a nic se nesmaže. Soubory .htaccess, které na serveru už jsou, zůstanou."
  bash "$SPOJENI" vypis "$P/vypis.txt"
  { grep -oE ' \./(.+/)?\.htaccess$' "$P/vypis.txt" || true; } | sed 's#^ \./##' > "$P/nechat.txt"
  rm -f "$P/vypis.txt"
fi

node "$ZDE/plan.mjs" plan --dist "$DIST" --prace "$P"
LIMIT=1200 bash "$SPOJENI" davka "$P/prikazy.lftp"
node "$ZDE/plan.mjs" dokoncit --prace "$P"
bash "$SPOJENI" nahrat "$P/stav-novy.json" .ftp-deploy-sync-state.json
echo "Nahráno na server."
