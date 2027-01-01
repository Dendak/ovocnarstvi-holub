// Umělá poštovní schránka pro test.sh: z protokolu IMAP umí jen to, co používá api/platby.php. Zprávy jsou soubory
// <číslo>.eml ve složce, příkazy po přihlášení zapisuje do prikazy.log. Jak se zachová, určuje heslo, se kterým se skript přihlásí.
import { appendFileSync, readdirSync, readFileSync } from 'node:fs'
import { createServer } from 'node:net'

const [port, slozka] = process.argv.slice(2)
const cisla = () => readdirSync(slozka).filter((f) => f.endsWith('.eml')).map((f) => parseInt(f, 10)).sort((a, b) => a - b)

// „UID 8:*“ vrátí i poslední zprávu s nižším číslem – tak to dělají skutečné servery (RFC 3501).
function najit(prikaz) {
  const vse = cisla()
  const od = Number(/ UID (\d+):\*/.exec(prikaz)?.[1] ?? 0)
  const nove = vse.filter((n) => n >= od)
  return nove.length ? nove : vse.slice(-1)
}

createServer((spojeni) => {
  let prijato = '', rezim = ''
  spojeni.on('error', () => {})
  spojeni.write('* OK zkusebni schranka\r\n')
  spojeni.on('data', (kus) => {
    prijato += kus
    for (let i = prijato.indexOf('\r\n'); i >= 0; i = prijato.indexOf('\r\n')) {
      const [, tag, prikaz] = /^(\S+) (.*)$/.exec(prijato.slice(0, i))
      prijato = prijato.slice(i + 2)
      const odpovez = (selze, data = '') => spojeni.write(selze ? `${tag} NO nejde to\r\n` : `${data}${tag} OK hotovo\r\n`, 'latin1')
      if (prikaz.startsWith('LOGIN ')) {
        rezim = /"([^"]*)"$/.exec(prikaz)[1]
        odpovez(rezim === 'spatne-heslo')
        continue
      }
      appendFileSync(`${slozka}/prikazy.log`, `${prikaz}\n`)
      if (rezim === 'spojeni-spadne') return spojeni.destroy()
      if (prikaz.startsWith('SELECT ')) odpovez(rezim === 'nejde-otevrit', '* OK [UIDVALIDITY 1] platne\r\n')
      else if (prikaz.startsWith('UID SEARCH ')) odpovez(rezim === 'nejde-hledat', `* SEARCH${najit(prikaz).map((n) => ` ${n}`).join('')}\r\n`)
      else if (prikaz.startsWith('UID FETCH ')) {
        const cislo = Number(prikaz.split(' ')[2])
        const zprava = readFileSync(`${slozka}/${cislo}.eml`, 'latin1').replace(/\r?\n/g, '\r\n') // latin1 = bajty beze změny
        odpovez(rezim === 'nejde-stahnout', `* 1 FETCH (UID ${cislo} BODY[] {${zprava.length}}\r\n${zprava})\r\n`)
      } else return spojeni.end()
    }
  })
}).listen(Number(port), '127.0.0.1')
