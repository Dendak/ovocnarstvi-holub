// Plán nasazení: porovná sestavený web (dist) se stavem minulého nasazení a připraví příkazy pro lftp.
// Spouští ho nasadit.sh, zkouší test.sh.
//
//   node plan.mjs plan     --dist D --prace P   → P/prikazy.lftp (pro „lftp.sh davka“) a P/stav-prubezny.json
//   node plan.mjs dokoncit --prace P            → P/stav-novy.json, až když příkazy proběhly
//
// V P může být stav-server.json (stav minulého nasazení stažený ze serveru) a nechat.txt (soubory .htaccess, které na
// serveru už jsou; použije se jen bez stavu).
//
// Stav (.ftp-deploy-sync-state.json) má stejné jméno a tvar jako u FTP-Deploy-Action, která web nasazovala do přesunu
// na VEDOS.hosting: seznam nahraných souborů s otiskem SHA-256. Nasazení tak navazuje na to, co na serveru už je.
//
// Zásady: nahrají se jen nové a změněné soubory. Smaže se jen to, co dřív nahrálo nasazení a v sestavení už není.
// Ve složce api/data (objednávky, nastavení, mapa) patří nasazení jediný soubor – ochranný .htaccess; nic jiného se
// tam nenahrává ani nemaže, i kdyby to stálo ve stavu.
// Ještě před první změnou se na server uloží průběžný stav: soubory, kterých se nasazení dotkne, v něm mají prázdný
// otisk. Když se nasazení přeruší, příští běh je nahraje (nebo smaže) znovu – i když se mezitím v repu vrátila stará verze.
import { createHash } from 'node:crypto'
import { existsSync, lstatSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join, posix, resolve } from 'node:path'

const STAV = '.ftp-deploy-sync-state.json'
const DATA = 'api/data/'
const OCHRANA_DAT = 'api/data/.htaccess'
// Bez těchto souborů je sestavení neúplné – raději nenasadit nic.
const POVINNE = ['index.html', 'eshop.html', 'index-de.html', '.htaccess', 'api/_spolecne.php', 'api/_cenik.php', 'api/potvrzeni.php', OCHRANA_DAT]
// Jména, která smí do příkazů lftp: písmena (i s háčky), číslice, mezera a běžné znaky – žádné uvozovky, zpětná lomítka
// ani konce řádků. Části cesty nezačínají pomlčkou (lftp by je bral jako přepínač) a nejsou „.“ ani „..“.
const BEZPECNA_CESTA = /^(?!-|\.\.?(\/|$))[\p{L}\p{M}\p{N} ._@+,()-]+(\/(?!-|\.\.?(\/|$))[\p{L}\p{M}\p{N} ._@+,()-]+)*$/u
// Řádek, kterým končí úspěšný výpis složky (jméno souboru lomítkem začínat nemůže).
const KONEC_VYPISU = '/konec/'

const [, , rezim, ...zbytek] = process.argv
const a = {}
for (let i = 0; i < zbytek.length; i += 2) a[zbytek[i].replace(/^--/, '')] = zbytek[i + 1]
const prace = jmeno => resolve(a.prace, jmeno).replaceAll('\\', '/')
const konec = zprava => { console.error(`::error::${zprava}`); process.exit(1) }

// Složky nad souborem, shora dolů: 'a/b/c.js' → ['a', 'a/b'].
const nadrazene = cesta => cesta.split('/').slice(0, -1).map((_, i, casti) => casti.slice(0, i + 1).join('/'))
const polozka = (name, x) => ({ type: 'file', name, size: x?.size ?? 0, hash: x?.hash ?? '' })
const ulozitStav = (jmeno, soubory) => {
  const slozky = new Set(soubory.flatMap(({ name }) => nadrazene(name)))
  writeFileSync(prace(jmeno), JSON.stringify({
    description: 'Seznam souborů, které na server nahrálo nasazení (scripts/nasazeni). Nemazat: příští nasazení podle něj pozná, co se změnilo.',
    version: '1.0.0',
    generatedTime: Date.now(),
    data: [...[...slozky].sort().map(name => ({ type: 'folder', name })), ...soubory.sort((x, y) => (x.name < y.name ? -1 : 1))],
  }, null, 1))
}

// Stejně jako FTP-Deploy-Action se vynechávají soubory gitu (api/.gitignore) a node_modules.
function projit(slozka, predpona = '', vysledek = []) {
  for (const e of readdirSync(slozka, { withFileTypes: true })) {
    if (e.name.startsWith('.git') || e.name === 'node_modules') continue
    const cesta = predpona + e.name
    if (e.isDirectory()) projit(join(slozka, e.name), cesta + '/', vysledek)
    else if (e.isFile()) vysledek.push(cesta)
    else konec(`V sestavení je zvláštní soubor (odkaz?): ${cesta}`)
  }
  return vysledek
}

function plan() {
  const dist = new Map()
  for (const cesta of projit(a.dist)) {
    const soubor = join(a.dist, ...cesta.split('/'))
    dist.set(cesta, { size: lstatSync(soubor).size, hash: createHash('sha256').update(readFileSync(soubor)).digest('hex') })
  }
  for (const p of POVINNE) if (!dist.has(p)) konec(`Sestavení není úplné, chybí ${p} – nic se nenasadilo.`)
  for (const cesta of dist.keys()) {
    if (!BEZPECNA_CESTA.test(cesta)) konec(`Soubor má v názvu nepovolený znak, přejmenujte ho: ${JSON.stringify(cesta)}`)
    if (cesta.startsWith(DATA) && cesta !== OCHRANA_DAT) konec(`V sestavení je soubor ve složce s daty zákazníků: ${cesta}`)
  }

  // Stav minulého nasazení. Bez něj se nahraje všechno a nic se nesmaže.
  let minule = new Map()
  const bezStavu = !existsSync(prace('stav-server.json'))
  if (!bezStavu) {
    const { data } = JSON.parse(readFileSync(prace('stav-server.json'), 'utf8'))
    minule = new Map(data.filter(x => x.type === 'file').map(x => [String(x.name), x]))
  }
  // Hosting mohl .htaccess při přesunu upravit. Bez stavu se nepozná, jestli se změnil v repu, proto zůstane ten na serveru.
  const ponechat = new Set(bezStavu && existsSync(prace('nechat.txt'))
    ? readFileSync(prace('nechat.txt'), 'utf8').split('\n').filter(c => dist.has(c) && posix.basename(c) === '.htaccess') : [])

  // Pořadí: nejdřív soubory, na které se stránky odkazují, pak PHP (společné soubory před ostatními), nakonec stránky.
  const poradi = c => c.endsWith('.html') ? 4 : c.startsWith('api/_') ? 1 : c.startsWith('api/') ? 2 : c.startsWith('.') ? 3 : 0
  const nahrat = [...dist.keys()].filter(c => minule.get(c)?.hash !== dist.get(c).hash && !ponechat.has(c))
    .sort((x, y) => poradi(x) - poradi(y) || (x < y ? -1 : 1))
  // Ze souboru se v jednom nasazení nemůže stát složka stejného jména (ani naopak) – na serveru by to skončilo napůl.
  const drivejsiSlozky = new Set([...minule.keys()].flatMap(nadrazene))
  const stret = nahrat.find(c => drivejsiSlozky.has(c) || nadrazene(c).some(s => minule.has(s)))
  if (stret) konec(`„${stret}“ koliduje s dřívějším souborem nebo složkou stejného jména, dejte tomu jiný název – nic se nenasadilo.`)
  const smazat = [], preskocit = []
  for (const c of [...minule.keys()].sort()) {
    if (dist.has(c)) continue
    ;(BEZPECNA_CESTA.test(c) && !`${c}/`.startsWith(DATA) && c !== STAV ? smazat : preskocit).push(c)
  }

  // Složky nahrávaných souborů se zakládají vždy (existující není chyba). Na stav se tu spoléhat nejde: po přerušeném
  // nasazení jsou v něm i složky, ke kterým se nedostalo.
  const slozky = [...new Set(nahrat.flatMap(nadrazene))].sort()

  const dotcene = new Set(nahrat)
  ulozitStav('stav-prubezny.json', [...[...dist].map(([c, x]) => polozka(c, { size: x.size, hash: dotcene.has(c) ? '' : x.hash })), ...smazat.map(c => polozka(c))])
  // Složky smazaných souborů (i nadřazené) se pak vypíšou, aby se poznalo, že soubory opravdu zmizely (viz dokoncit).
  const poSmazani = [...new Set(smazat.flatMap(c => ['.', ...nadrazene(c)]))]
  writeFileSync(prace('plan.json'), JSON.stringify({ hotovo: [...dist].map(([c, x]) => polozka(c, x)), smazat, poSmazani }))

  const mistni = c => resolve(a.dist, ...c.split('/')).replaceAll('\\', '/')
  if (/["\\\n]/.test(mistni('x') + prace('x'))) konec('Cesta ke složce sestavení obsahuje nepovolený znak.')
  writeFileSync(prace('prikazy.lftp'), [
    `put "${prace('stav-prubezny.json')}" -o "${STAV}"`,
    'set cmd:fail-exit no',
    ...slozky.map(s => `mkdir -f "${s}"`),
    'set cmd:fail-exit yes',
    ...nahrat.map(c => `put "${mistni(c)}" -o "${c}"`),
    'set cmd:fail-exit no',
    ...smazat.map(c => `rm -f "${c}"`),
    ...poSmazani.map((s, i) => `cls -1aBF "${s}/" > "${prace(`po-smazani-${i}.txt`)}" && echo ${KONEC_VYPISU} >> "${prace(`po-smazani-${i}.txt`)}"`),
    'set cmd:fail-exit yes',
  ].join('\n') + '\n')

  // Jména souborů jsou i ve veřejném repu; z api/data sem žádné nepatří (výjimky se jen spočítají).
  const vypsat = (nadpis, pole) => {
    console.log(`${nadpis}: ${pole.length}`)
    for (const c of pole.slice(0, 60)) console.log(`  ${c}`)
    if (pole.length > 60) console.log(`  … a dalších ${pole.length - 60}`)
  }
  console.log(`Sestavení má ${dist.size} souborů, minulé nasazení ${minule.size}.`)
  vypsat('Nahrát', nahrat)
  vypsat('Smazat (v sestavení už nejsou)', smazat)
  if (ponechat.size) console.log(`::warning::Na serveru zůstává dosavadní ${[...ponechat].sort().join(', ')} (hosting ho mohl upravit). Jestli se liší od repa, ukáže „Kontrola serveru“.`)
  if (preskocit.length) console.log(`::warning::Ve stavu minulého nasazení je ${preskocit.length} položek z api/data nebo s neobvyklým názvem – nechávám je být.`)
}

// Nový stav. Soubor, u kterého není jisté, že se smazal, v něm zůstane, takže ho příští nasazení smaže znovu.
function dokoncit() {
  const { hotovo, smazat, poSmazani } = JSON.parse(readFileSync(prace('plan.json'), 'utf8'))
  const vypisy = new Map(poSmazani.map((slozka, i) => {
    const f = prace(`po-smazani-${i}.txt`)
    const radky = existsSync(f) ? readFileSync(f, 'utf8').split('\n') : []
    return [slozka, radky.includes(KONEC_VYPISU) ? new Set(radky) : null]
  }))
  // Smazaný je, když v úplném výpisu chybí on sám, nebo některá ze složek nad ním (složky končí „/“, odkazy „@“).
  const zmizel = c => c.split('/').some((cast, i, casti) => {
    const vypis = vypisy.get(casti.slice(0, i).join('/') || '.')
    return vypis && !vypis.has(cast + (i < casti.length - 1 ? '/' : '')) && !vypis.has(cast + '@')
  })
  const zbyva = smazat.filter(c => !zmizel(c))
  if (zbyva.length) console.log(`::warning::Nepodařilo se smazat ${zbyva.length} souborů, zkusí to příští nasazení: ${zbyva.slice(0, 20).join(', ')}`)
  ulozitStav('stav-novy.json', [...hotovo, ...zbyva.map(c => polozka(c))])
}

if (rezim === 'plan' && a.dist && a.prace) plan()
else if (rezim === 'dokoncit' && a.prace) dokoncit()
else konec('použití: node plan.mjs plan --dist D --prace P | dokoncit --prace P')
