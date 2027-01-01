<?php
// Párování plateb: přečte ve schránce SCHRANKA_PLATEB (pavel@) nová upozornění České spořitelny na příchozí platbu,
// podle variabilního symbolu je spáruje s objednávkami a pošle potvrzení zákazníkovi i farmě.
// Je to osobní schránka – stahují se z ní jen zprávy od banky (hledání podle odesílatele), ostatní pošta se nečte.
// Spouští ho CRON hostingu každých 5 minut a návštěva e-shopu (nejvýš jednou za INTERVAL). Jestli běží, hlídá ulohy.php.
// Veřejně vrací jen {ok} (false = poslední kontrola se nepovedla); podrobnosti dostane CRON (vidí je jen administrace
// hostingu) a přihlášená farma, která smí i ?znovu=1 = projít znovu posledních 7 dní a ?ted=1 = zkontrolovat hned
// (tlačítko v rozvoz.php).
require __DIR__ . '/_spolecne.php';

const INTERVAL = 180;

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

$zamek = fopen(data_cesta('platby.lock'), 'c');
if (!flock($zamek, LOCK_EX | LOCK_NB)) konec(['ok' => true, 'duvod' => 'bezi']);
$znovu = $farma && isset($_GET['znovu']);
$ted = $farma && isset($_GET['ted']);
$stav = nacist_json('stav.json', []);
// Kontrolovalo se nedávno: odpovědět výsledkem té kontroly, ať se její chyba neschová.
if (!$znovu && !$ted && time() - ($stav['kontrola'] ?? 0) < INTERVAL) konec(['ok' => empty($stav['chyba']), 'duvod' => 'nedavno']);
$stav['kontrola'] = time();
ulozit_json('stav.json', $stav);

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
  register_shutdown_function(function () use (&$stav) { ulozit_json('stav.json', $stav); });
  foreach ($uids as $uid) {
    [$ok, , $literaly] = $imap->prikaz("UID FETCH $uid BODY.PEEK[]");
    // Nestažená zpráva se nesmí přeskočit, může v ní být platba – zkusí se při příští kontrole.
    if (!$ok) throw new RuntimeException('Zprávu z banky nejde stáhnout');
    $stav['posledni'] = $uid;
    if (!$literaly) continue;
    // Připíše se jen ověřené upozornění přímo od banky (odesílatel + podpis), viz zpracovat_zpravu_banky().
    zpracovat_zpravu_banky($literaly[0], $stav, $vysledek);
  }
  $imap->konec();
} catch (Throwable $e) {
  // Do logu jen začátek výpadku, ne každých 5 minut.
  if (($stav['chyba'] ?? '') !== $e->getMessage()) zapsat_log('platby: kontrola se nepovedla – ' . $e->getMessage());
  $stav['chyba'] = $e->getMessage();
  ulozit_json('stav.json', $stav);
  konec(['ok' => false, 'duvod' => $imap ? 'chyba' : 'prihlaseni']);
}
unset($stav['chyba']);
$stav['vysledek'] = $vysledek + ['cas' => date('c')];
ulozit_json('stav.json', $stav);
konec($vysledek);
