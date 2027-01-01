<?php
// Párování plateb: přečte ve schránce SCHRANKA_PLATEB (pavel@) nová upozornění České spořitelny na příchozí platbu,
// podle variabilního symbolu je spáruje s objednávkami a pošle potvrzení zákazníkovi i farmě.
// Je to osobní schránka – stahují se z ní jen zprávy od banky (hledání podle odesílatele), ostatní pošta se nečte.
// Spouští ho CRON hostingu každých 5 minut. Když CRON neběží, zaskočí návštěva e-shopu (nejvýš jednou za INTERVAL).
// Schránka, která nejde číst déle než VYPADEK, se ohlásí farmě e-mailem; jestli běží CRON, hlídá zvenku ulohy.php.
// Veřejně vrací jen {ok} (false = poslední kontrola se nepovedla); podrobnosti dostane CRON (vidí je jen administrace
// hostingu) a přihlášená farma, která smí i ?znovu=1 = projít znovu posledních 7 dní a ?ted=1 = zkontrolovat hned
// (tlačítko v rozvoz.php).
require __DIR__ . '/_spolecne.php';

const INTERVAL = 180;
const VYPADEK = 3600;

header('Content-Type: application/json; charset=utf-8');
header('X-Robots-Tag: noindex');
oznacit_beh('platby');
$farma = prihlasen();
function konec(array $d): void {
  global $farma;
  $ok = $d['ok'] ?? false;
  echo json_encode($farma || z_cronu() ? $d : ['ok' => $ok], JSON_UNESCAPED_UNICODE);
  if (z_cronu() && !$ok) exit(1); // CRON pozná neúspěch podle návratového kódu
  exit;
}

$n = nastaveni();
if (empty($n['heslo_platby'])) konec(['ok' => false, 'duvod' => 'nenastaveno']);

$znovu = $farma && isset($_GET['znovu']);
$ted = $farma && isset($_GET['ted']);
if (!z_cronu() && !$znovu && !$ted && time() - (int)@filemtime(data_cesta('cron-platby.txt')) < 900) {
  konec(['ok' => empty(nacist_json('stav.json', [])['chyba']), 'duvod' => 'cron']);
}

$zamek = fopen(data_cesta('platby.lock'), 'c');
if (!flock($zamek, LOCK_EX | LOCK_NB)) konec(['ok' => true, 'duvod' => 'bezi']);
$stav = nacist_json('stav.json', []);
// Kontrolovalo se nedávno: odpovědět výsledkem té kontroly, ať se její chyba neschová.
if (!$znovu && !$ted && time() - ($stav['kontrola'] ?? 0) < INTERVAL) konec(['ok' => empty($stav['chyba']), 'duvod' => 'nedavno']);
$stav['kontrola'] = time();
// Bez uloženého stavu by se stejné zprávy zpracovávaly při každé kontrole znovu.
if (!ulozit_json('stav.json', $stav)) konec(['ok' => false, 'duvod' => 'ulozeni']);

$imap = null;
try {
  $imap = new Imap(SCHRANKA_PLATEB, $n['heslo_platby']);
  [$ok, $radky] = $imap->prikaz('SELECT INBOX');
  if (!$ok) throw new RuntimeException('Schránku nejde otevřít');
  $uidValidity = preg_match('/UIDVALIDITY (\d+)/', implode('', $radky), $m) ? $m[1] : '';
  // Jiná schránka nebo nová UIDVALIDITY = čísla zpráv neplatí, začít znovu
  // (už připsané platby se podle 'zpracovane' nepřipíšou podruhé).
  if (($stav['schranka'] ?? '') !== SCHRANKA_PLATEB || ($stav['uidvalidity'] ?? '') !== $uidValidity || $znovu) {
    $stav = ['schranka' => SCHRANKA_PLATEB, 'uidvalidity' => $uidValidity, 'posledni' => 0] + $stav;
  }
  // Dokud není na co navázat (i po přerušeném prvním průchodu), jen posledních 7 dní – nikdy celá historie schránky.
  $hledat = empty($stav['posledni']) ? 'SINCE ' . date('j-M-Y', strtotime('-7 days')) : 'UID ' . ($stav['posledni'] + 1) . ':*';
  [$ok, $radky] = $imap->prikaz("UID SEARCH $hledat FROM \"" . DOMENA_BANKY . '"');
  if (!$ok) throw new RuntimeException('Ve schránce nejde hledat');
  $uids = [];
  foreach ($radky as $r) if (preg_match('/^\* SEARCH ([\d ]+)/', $r, $m)) $uids = array_map('intval', preg_split('/\s+/', trim($m[1])));
  $uids = array_values(array_filter($uids, fn($u) => $u > ($stav['posledni'] ?? 0)));
  sort($uids);

  $vysledek = ['ok' => true, 'zprav' => count($uids), 'z_banky' => 0, 'sparovano' => 0];
  foreach ($uids as $uid) {
    [$ok, , $literaly] = $imap->prikaz("UID FETCH $uid BODY.PEEK[]");
    // Nestažená zpráva se nesmí přeskočit, může v ní být platba – zkusí se při příští kontrole.
    if (!$ok) throw new RuntimeException('Zprávu z banky nejde stáhnout');
    try {
      // Připíše se jen ověřené upozornění přímo od banky (odesílatel + podpis), viz zpracovat_zpravu_banky().
      if ($literaly) zpracovat_zpravu_banky($literaly[0], $stav, $vysledek);
      $stav['posledni'] = $uid; // až teď – přerušenou zprávu dokončí příští kontrola
    } catch (Throwable $e) {
      // Jedna zpráva nesmí zastavit ostatní ani potichu zmizet: odložit ji a jednou o ní napsat farmě.
      // Když nejde uložit ani to, skončit a zkusit ji příště znovu.
      $odlozeno = ['posledni' => $uid] + $stav;
      if (!ulozit_json('stav.json', $odlozeno)) throw $e;
      $stav = $odlozeno;
      zapsat_log('platby: zprávu z banky nejde zpracovat – ' . $e->getMessage());
      poslat_email(ODESILATEL, 'PLATBA K RUČNÍ KONTROLE',
        "Přišla zpráva z banky, kterou server neumí zpracovat ({$e->getMessage()}).\nPlatba z ní možná není u objednávky. Zkontrolujte ji prosím v internetovém bankovnictví.\n",
        email_html('Platba k ruční kontrole', '<p>Přišla zpráva z banky, kterou server neumí zpracovat (' . h($e->getMessage()) . ').</p>'
          . '<p><b>Platba z ní možná není u objednávky.</b> Zkontrolujte ji prosím v internetovém bankovnictví.</p>'), null, false);
    }
  }
  $imap->konec();
} catch (Throwable $e) {
  // Do logu jen začátek výpadku, ne každých 5 minut.
  if (($stav['chyba'] ?? '') !== $e->getMessage()) zapsat_log('platby: kontrola se nepovedla – ' . $e->getMessage());
  $stav['chyba'] = $e->getMessage();
  // Delší výpadek ohlásit farmě, jednou; když neodejde e-mail ani upozornění do telefonu, zkusit to za hodinu znovu.
  $v = $stav['vypadek'] ?? ['od' => time(), 'ohlaseno' => false, 'pokus' => 0];
  if (!$v['ohlaseno'] && time() - max($v['od'], $v['pokus']) >= VYPADEK) {
    $od = date('j. n. H:i', $v['od']);
    $v['pokus'] = time();
    $v['ohlaseno'] = poslat_email(ODESILATEL, 'POZOR: platby se samy nepřipisují',
      "Server od $od nepřečte schránku " . SCHRANKA_PLATEB . " ({$stav['chyba']}).\nPlatby převodem se teď samy nepřipisují k objednávkám. Nic se neztratí, doplní se po opravě.\n"
      . 'Jestli se měnilo heslo ke schránce, zadejte nové: ' . WEB . "/api/nastaveni.php\n",
      email_html('Platby se samy nepřipisují', "<p>Server od <b>$od</b> nepřečte schránku " . h(SCHRANKA_PLATEB) . ' (' . h($stav['chyba']) . ').</p>'
        . '<p>Platby převodem se teď samy nepřipisují k objednávkám. Nic se neztratí, doplní se po opravě.</p>'
        . '<p>Jestli se měnilo heslo ke schránce, zadejte nové v <a href="' . WEB . '/api/nastaveni.php" style="color:#2f5a33">nastavení</a>.</p>'), null, false)
      || poslat_push('⚠ Platby se samy nepřipisují', "Schránku s platbami nejde od $od přečíst.", 'nastaveni.php', 'vypadek') > 0;
  }
  $stav['vypadek'] = $v;
  ulozit_json('stav.json', $stav);
  konec(['ok' => false, 'duvod' => $imap ? 'chyba' : 'prihlaseni']);
}
$bylVypadek = !empty($stav['vypadek']['ohlaseno']);
unset($stav['chyba'], $stav['vypadek']);
$stav['vysledek'] = $vysledek + ['cas' => date('c')];
ulozit_json('stav.json', $stav);
if ($bylVypadek) poslat_email(ODESILATEL, 'V POŘÁDKU: platby se zase připisují', "Server zase čte schránku s platbami, zmeškané platby právě doplnil.\n",
  email_html('Platby se zase připisují', '<p>Server zase čte schránku s platbami, zmeškané platby právě doplnil.</p>'), null, false);
konec($vysledek);
