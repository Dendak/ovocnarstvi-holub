// Vyhodnocení sondy (scripts/kontrola-serveru/sonda.php): verze PHP a adresa návštěvníka, jak ji vidí PHP.
//   MOJE_IP=… node verze-php.mjs ODPOVED HTTP_KOD VYSLEDKY
// ODPOVED = soubor s tělem odpovědi (řádky: PHP_VERSION, php_sapi_name(), REMOTE_ADDR, X-Forwarded-For).
// Tělo se vypíše jen tehdy, když přesně odpovídá očekávanému tvaru – chybovou stránku serveru do logu nedáváme.
//
// PHP2Shell (CVE-2026-109618, CVE-2026-109619): opraveno v 8.5.12, 8.4.27, 8.3.36, 8.2.35 (21. 10. 2026).
// Starší větve (8.1 a níž) opravu nedostaly → nezáplatované.
import { appendFileSync, readFileSync } from 'node:fs'

export const OPRAVENO = { '8.5': 12, '8.4': 27, '8.3': 36, '8.2': 35 }
const NEJNOVEJSI_VETEV = [8, 5]

// → { stav: 'OK' | 'PODEZŘELÉ' | 'CHYBA', popis }
export function posoudit(text, kod) {
  const radky = String(text).replace(/\r/g, '').trim().split('\n')
  if (kod !== '200' || radky.length < 2) return { stav: 'CHYBA', popis: `sonda neodpověděla očekávaně (HTTP ${kod})` }
  const [verze, sapi] = radky
  const m = /^(\d+)\.(\d+)\.(\d+)([-+~.\w]*)$/.exec(verze)
  if (!m || !/^[\w-]{1,40}$/.test(sapi)) return { stav: 'CHYBA', popis: `odpověď sondy nemá očekávaný tvar (HTTP ${kod})` }
  const [, hlavni, vedlejsi, oprava, pripona] = m
  const vetev = `${hlavni}.${vedlejsi}`
  const info = `PHP ${verze}, SAPI ${sapi}`
  if (/(alpha|beta|rc|dev)/i.test(pripona)) return { stav: 'PODEZŘELÉ', popis: `${info} – testovací verze, oprava nejistá` }
  if (vetev in OPRAVENO) {
    return Number(oprava) >= OPRAVENO[vetev]
      ? { stav: 'OK', popis: `${info} – záplatováno (≥ ${vetev}.${OPRAVENO[vetev]})` }
      : { stav: 'PODEZŘELÉ', popis: `${info} – NEZÁPLATOVÁNO proti PHP2Shell (potřeba ≥ ${vetev}.${OPRAVENO[vetev]}), požádat Wedos / přepnout verzi PHP v administraci` }
  }
  const novejsi = Number(hlavni) > NEJNOVEJSI_VETEV[0] || (Number(hlavni) === NEJNOVEJSI_VETEV[0] && Number(vedlejsi) > NEJNOVEJSI_VETEV[1])
  return novejsi
    ? { stav: 'OK', popis: `${info} – novější větev než opravené (ověřit v oznámení PHP)` }
    : { stav: 'PODEZŘELÉ', popis: `${info} – větev ${vetev} už opravy nedostává, NEZÁPLATOVÁNO` }
}

// Limity proti zneužití (limit() v api/_spolecne.php) počítají podle REMOTE_ADDR. Když tam je adresa CDN místo adresy
// návštěvníka, platí pro všechny zákazníky dohromady. $mojeIp = adresa stroje, který se sondy ptal.
export function posouditAdresu(text, kod, mojeIp) {
  const [, , adresa = '', predane = ''] = String(text).replace(/\r/g, '').split('\n').map(r => r.trim())
  const ip = /^[0-9a-f.:]{3,45}$/i
  if (kod !== '200' || !ip.test(adresa)) return { stav: 'CHYBA', popis: 'sonda adresu nevrátila' }
  if (!ip.test(mojeIp || '')) return { stav: 'UPOZORNĚNÍ', popis: 'adresu tohoto stroje se nepodařilo zjistit, není s čím porovnat' }
  if (adresa === mojeIp) return { stav: 'OK', popis: 'PHP vidí skutečnou adresu návštěvníka, limity platí pro každého zvlášť' }
  const vHlavicce = predane.split(',').map(x => x.trim()).includes(mojeIp)
  return { stav: 'UPOZORNĚNÍ', popis: `PHP vidí místo návštěvníka adresu ${adresa} (CDN) – limity platí pro všechny dohromady. `
    + (vHlavicce ? 'Skutečná adresa je v X-Forwarded-For: rozsah CDN patří do DUVERYHODNE_PROXY v api/_spolecne.php' : 'V X-Forwarded-For skutečná adresa není') }
}

if (process.argv[1]?.endsWith('verze-php.mjs')) {
  const [soubor, kod, vysledky] = process.argv.slice(2)
  if (soubor) {
    let text = ''
    try { text = readFileSync(soubor, 'utf8').slice(0, 1000) } catch { /* žádná odpověď */ }
    for (const [bod, { stav, popis }] of [['Verze PHP', posoudit(text, kod)], ['Adresa návštěvníka', posouditAdresu(text, kod, process.env.MOJE_IP)]]) {
      console.log(`==> [${stav}] ${bod}: ${popis}`)
      appendFileSync(vysledky, `${stav}\t${bod}\t${popis}\n`)
    }
  }
}
