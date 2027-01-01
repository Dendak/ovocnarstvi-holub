// Ověří, že živý web opravdu ukazuje právě nasazenou verzi.
//   node overit-web.mjs DIST [https://ovoce-holub.cz]
// Důvod: po přesunu na VEDOS.hosting vedly staré přístupy na starý server – nahrání prošlo bez chyby, ale na webu se nic
// nezměnilo. Stránky se proto stáhnou z webu a porovnají se sestavením (náhodný parametr obejde mezipaměť CDN)
// a zkusí se, že běží PHP s ceníkem z tohoto sestavení a že složka s daty zákazníků je z webu zavřená.
// Čas sestavení v ceníku je při každém nasazení jiný, takže se staré soubory poznají, i když se stránky nezměnily.
import { createHash, randomBytes } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const [dist, web = 'https://ovoce-holub.cz'] = process.argv.slice(2)
const POKUSU = Number(process.env.POKUSU || 10)
const PAUZA = Number(process.env.PAUZA_MS || 10000)
const SESTAVENO = /"vytvoreno":"([^"]+)"/.exec(readFileSync(join(dist, 'api/_cenik.php'), 'utf8'))?.[1]
if (!SESTAVENO) { console.error('::error::V sestaveném api/_cenik.php chybí čas vytvoření.'); process.exit(1) }
const otisk = b => createHash('sha256').update(b).digest('hex')

async function stahnout(cesta) {
  const r = await fetch(`${web}/${cesta}?nasazeni=${randomBytes(6).toString('hex')}`, {
    headers: { 'Cache-Control': 'no-cache', 'User-Agent': 'ovoce-holub.cz nasazeni' }, signal: AbortSignal.timeout(20000),
  })
  return { stav: r.status, telo: Buffer.from(await r.arrayBuffer()) }
}

// Každá kontrola vrací '' (v pořádku), nebo popis potíže.
const KONTROLY = [
  ...['index.html', 'eshop.html', 'index-de.html'].map(f => [f, async () => {
    const { stav, telo } = await stahnout(f)
    if (stav !== 200) return `web odpověděl HTTP ${stav}`
    return otisk(telo) === otisk(readFileSync(join(dist, f))) ? '' : 'na webu je jiná verze, než se právě nasadila'
  }]),
  ['api/potvrzeni.php', async () => {
    const { stav, telo } = await stahnout('api/potvrzeni.php')
    if (stav !== 200) return `server odpověděl HTTP ${stav}`
    let j = null
    try { j = JSON.parse(telo.toString('utf8')) } catch { /* chybová stránka místo JSON */ }
    if (j?.ok !== true || j.cenik !== true) return 'PHP na serveru neodpovídá, jak má (objednávky by nešly)'
    return j.sestaveno === SESTAVENO ? '' : 'na webu běží PHP z jiného sestavení, než se právě nasadilo'
  }],
  // Ochranu dat zákazníků zajišťuje api/data/.htaccess – ověří se po každém nasazení.
  ['api/data/', async () => {
    const { stav } = await stahnout('api/data/objednavky/')
    return stav === 403 ? '' : `složka s daty zákazníků má být zavřená (HTTP 403), server odpověděl HTTP ${stav}`
  }],
]

let zbyva = KONTROLY
for (let pokus = 1; pokus <= POKUSU && zbyva.length; pokus++) {
  if (pokus > 1) await new Promise(r => setTimeout(r, PAUZA))
  const potize = []
  for (const k of zbyva) {
    const potiz = await k[1]().catch(e => `web neodpověděl (${e.cause?.code || e.name})`)
    if (potiz) potize.push([...k.slice(0, 2), potiz])
    else console.log(`v pořádku: ${k[0]}`)
  }
  zbyva = potize
}
if (zbyva.length) {
  for (const [f, , potiz] of zbyva) console.error(`::error::${f}: ${potiz}`)
  console.error('Soubory se nahrály, ale živý web není v pořádku. Když ukazuje starou verzi, vede přístup nejspíš jinam, než odkud web běží – viz CLAUDE.md, Nasazení.')
  process.exit(1)
}
console.log(`Živý web ${web} ukazuje nasazenou verzi.`)
