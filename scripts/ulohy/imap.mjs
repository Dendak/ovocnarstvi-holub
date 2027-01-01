// Umělá poštovní schránka pro test.sh: z protokolu IMAP umí jen to, co používá api/platby.php, a je v ní jedna zpráva „od banky“.
// Jak se zachová, určuje heslo, se kterým se skript přihlásí. Příkazy po přihlášení zapisuje do souboru.
import { appendFileSync } from 'node:fs'
import { createServer } from 'node:net'

const [port, zaznam] = process.argv.slice(2)
const UID = 7
const ZPRAVA = ['From: Banka <info@csas.cz>', 'Subject: Zkouska', 'Content-Type: text/plain', '', 'Zprava, ve ktere neni platba.', ''].join('\r\n')

createServer((spojeni) => {
  let prijato = '', rezim = ''
  spojeni.on('error', () => {})
  spojeni.write('* OK zkusebni schranka\r\n')
  spojeni.on('data', (kus) => {
    prijato += kus
    for (let i = prijato.indexOf('\r\n'); i >= 0; i = prijato.indexOf('\r\n')) {
      const [, tag, prikaz] = /^(\S+) (.*)$/.exec(prijato.slice(0, i))
      prijato = prijato.slice(i + 2)
      const odpovez = (selze, data = '') => spojeni.write(selze ? `${tag} NO nejde to\r\n` : `${data}${tag} OK hotovo\r\n`)
      if (prikaz.startsWith('LOGIN ')) {
        rezim = /"([^"]*)"$/.exec(prikaz)[1]
        odpovez(rezim === 'spatne-heslo')
        continue
      }
      appendFileSync(zaznam, `${prikaz}\n`)
      if (rezim === 'spojeni-spadne') return spojeni.destroy()
      if (prikaz.startsWith('SELECT ')) odpovez(rezim === 'nejde-otevrit', '* OK [UIDVALIDITY 1] platne\r\n')
      else if (prikaz.startsWith('UID SEARCH ')) odpovez(rezim === 'nejde-hledat', rezim === 'prazdna' ? '* SEARCH\r\n' : `* SEARCH ${UID}\r\n`)
      else if (prikaz.startsWith('UID FETCH ')) odpovez(rezim === 'nejde-stahnout', `* 1 FETCH (UID ${UID} BODY[] {${ZPRAVA.length}}\r\n${ZPRAVA})\r\n`)
      else return spojeni.end()
    }
  })
}).listen(Number(port), '127.0.0.1')
