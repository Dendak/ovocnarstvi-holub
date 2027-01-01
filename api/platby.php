<?php
// Párování plateb: přečte ve schránce SCHRANKA_PLATEB (pavel@) nová upozornění České spořitelny na příchozí platbu,
// podle variabilního symbolu je spáruje s objednávkami a pošle potvrzení zákazníkovi i farmě.
// Je to osobní schránka – stahují se z ní jen zprávy od banky (hledání podle odesílatele), ostatní pošta se nečte.
// Spouští ho CRON hostingu každých 5 minut. Když se kontrola ZASKOK sekund nepovede, zkouší to i návštěvy e-shopu
// (nejvýš jednou za INTERVAL). Po VYPADEK sekundách dostane farma e-mail; jestli běží CRON, hlídá zvenku ulohy.php.
// Veřejně vrací jen {ok} (false = poslední kontrola se nepovedla); podrobnosti dostane CRON (vidí je jen administrace
// hostingu) a přihlášená farma, která smí i ?znovu=1 = projít znovu posledních 7 dní a ?ted=1 = zkontrolovat hned
// (tlačítko v rozvoz.php).
require __DIR__ . '/_spolecne.php';

const INTERVAL = 180;
const ZASKOK = 900;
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
// Odkaz z e-mailu (viz níž) otevřený bez přihlášení: nejdřív přihlásit, jinak by odpověděl ok:true a nic neprošel.
if (isset($_GET['znovu']) && !$farma) { header('Location: rozvoz.php'); exit; }

$zamek = fopen(data_cesta('platby.lock'), 'c');
if (!flock($zamek, LOCK_EX | LOCK_NB)) konec(['ok' => true, 'duvod' => 'bezi']);
$stav = nacist_json('stav.json', []);
$povedlaSe = (int)strtotime((string)($stav['vysledek']['cas'] ?? '')); // poslední kontrola bez chyby
// Kontrolovalo se nedávno: odpovědět výsledkem té kontroly, ať se její chyba neschová.
if (!$znovu && !$ted && (time() - ($stav['kontrola'] ?? 0) < INTERVAL || (!z_cronu() && time() - $povedlaSe < ZASKOK))) {
  konec(['ok' => empty($stav['chyba']), 'duvod' => 'nedavno']);
}
$stav['kontrola'] = time();
// Bez uloženého stavu by se stejné zprávy zpracovávaly při každé kontrole znovu.
if (!ulozit_json('stav.json', $stav)) konec(['ok' => false, 'duvod' => 'ulozeni']);
$pokus = $stav['pokus'] ?? [];
unset($stav['pokus']);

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
  // Dokud není na co navázat (i po přerušeném prvním průchodu), jen posledních 7 dní, po delším výpadku od poslední
  // povedené kontroly – nikdy celá historie schránky.
  $odDne = date('j-M-Y', min(strtotime('-7 days'), ($povedlaSe ?: time()) - 86400));
  $hledat = empty($stav['posledni']) ? "SINCE $odDne" : 'UID ' . ($stav['posledni'] + 1) . ':*';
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
    // Než se zpráva začne zpracovávat, poznamenat si, kolikátý je to pokus (každé další uložení stavu poznámku smaže):
    // zpráva, na které PHP pokaždé spadne, třeba na nedostatek paměti, nesmí zastavit ty další.
    $pokus = ['uid' => $uid, 'kolikaty' => ($pokus['uid'] ?? 0) === $uid ? $pokus['kolikaty'] + 1 : 1];
    if (!ulozit_json('stav.json', ['pokus' => $pokus] + $stav)) throw new RuntimeException('Stav párování plateb nejde uložit');
    try {
      if ($pokus['kolikaty'] > 3) throw new RuntimeException('třikrát na ní spadl');
      // Připíše se jen ověřené upozornění přímo od banky (odesílatel + podpis), viz zpracovat_zpravu_banky().
      if ($literaly) zpracovat_zpravu_banky($literaly[0], $stav, $vysledek);
    } catch (DocasnaChyba $e) {
      throw $e; // zkusí se při příští kontrole
    } catch (Throwable $e) {
      // Jedna zpráva nesmí zastavit ostatní ani potichu zmizet: napsat o ní farmě a pokračovat další.
      zapsat_log('platby: zprávu z banky nejde zpracovat – ' . $e->getMessage());
      // Která to je: předmět a datum. Stačí začátek zprávy, na celé už PHP mohlo spadnout.
      $hl = hlavicky_zpravy(substr($literaly[0] ?? '', 0, 20000));
      $ktera = mb_decode_mimeheader($hl['subject'][0] ?? '') . ' (' . ($hl['date'][0] ?? '') . ')';
      $znovuOdkaz = WEB . '/api/platby.php?znovu=1';
      ohlasit_farme('PLATBA K RUČNÍ KONTROLE',
        "Přišla zpráva z banky, kterou server neumí zpracovat ({$e->getMessage()}).\nZpráva: $ktera\n"
        . "Jestli jde o platbu, možná není u objednávky – zkontrolujte ji prosím v internetovém bankovnictví.\n"
        . "Až bude příčina opravená, přihlaste se k objednávkám a otevřete $znovuOdkaz – server ji zkusí připsat znovu (jde to do 7 dnů od přijetí zprávy).\n",
        email_html('Platba k ruční kontrole', '<p>Přišla zpráva z banky, kterou server neumí zpracovat (' . h($e->getMessage()) . ').<br>Zpráva: <b>' . h($ktera) . '</b></p>'
          . '<p><b>Jestli jde o platbu, možná není u objednávky</b> – zkontrolujte ji prosím v internetovém bankovnictví.</p>'
          . '<p>Až bude příčina opravená, přihlaste se k objednávkám a otevřete <a href="' . $znovuOdkaz . '" style="color:#2f5a33">tento odkaz</a> – server ji zkusí připsat znovu (jde to do 7 dnů od přijetí zprávy).</p>'));
    }
    $stav['posledni'] = $uid; // až teď – přerušenou zprávu dokončí příští kontrola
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
      'Kontrola plateb ve schránce ' . SCHRANKA_PLATEB . " se od $od nedaří ({$stav['chyba']}).\nPlatby převodem se teď samy nepřipisují k objednávkám. Nic se neztratí, doplní se po opravě.\n"
      . 'Jestli se měnilo heslo ke schránce, zadejte nové: ' . WEB . "/api/nastaveni.php\n",
      email_html('Platby se samy nepřipisují', '<p>Kontrola plateb ve schránce ' . h(SCHRANKA_PLATEB) . " se od <b>$od</b> nedaří (" . h($stav['chyba']) . ').</p>'
        . '<p>Platby převodem se teď samy nepřipisují k objednávkám. Nic se neztratí, doplní se po opravě.</p>'
        . '<p>Jestli se měnilo heslo ke schránce, zadejte nové v <a href="' . WEB . '/api/nastaveni.php" style="color:#2f5a33">nastavení</a>.</p>'), null, false)
      || poslat_push('⚠ Platby se samy nepřipisují', "Kontrola plateb se od $od nedaří.", 'nastaveni.php', 'vypadek') > 0;
  }
  $stav['vypadek'] = $v;
  ulozit_json('stav.json', $stav);
  konec(['ok' => false, 'duvod' => $imap ? 'chyba' : 'prihlaseni']);
}
$bylVypadek = !empty($stav['vypadek']['ohlaseno']);
unset($stav['chyba'], $stav['vypadek']);
$stav['vysledek'] = $vysledek + ['cas' => date('c')];
ulozit_json('stav.json', $stav);
if ($bylVypadek) poslat_email(ODESILATEL, 'V POŘÁDKU: platby se zase připisují', "Kontrola plateb zase funguje, zmeškané platby právě doplnila.\n",
  email_html('Platby se zase připisují', '<p>Kontrola plateb zase funguje, zmeškané platby právě doplnila.</p>'), null, false);
konec($vysledek);
