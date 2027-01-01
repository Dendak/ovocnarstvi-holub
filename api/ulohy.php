<?php
// Běží pravidelné úlohy? HTTP 200 = ano, 503 = některá stojí. Ptá se .github/workflows/hlidani.yml, neúspěšný běh pošle e-mail.
// „minuty“ = před kolika minutami CRON hostingu naposledy spustil platby.php a upozorneni.php a kdy se naposledy povedlo
// přečíst schránku s platbami (null = ještě nikdy). Veřejné, nic jiného nevrací.
require __DIR__ . '/_spolecne.php';
header('Content-Type: application/json; charset=utf-8');
header('X-Robots-Tag: noindex');

// Úlohy běží každých 5 minut; hodina přečká krátký výpadek pošty i údržbu hostingu.
const MEZ = 60;

$pred = fn($cas): ?int => $cas ? max(0, intdiv(time() - $cas, 60)) : null;
$minuty = [
  'cron_platby' => $pred(@filemtime(data_cesta('cron-platby.txt'))),
  'cron_prehled' => $pred(@filemtime(data_cesta('cron-prehled.txt'))),
  'schranka' => $pred(strtotime((string)(nacist_json('stav.json', [])['vysledek']['cas'] ?? ''))),
];
$ok = !array_filter($minuty, fn($m) => $m === null || $m > MEZ);
http_response_code($ok ? 200 : 503);
echo json_encode(['ok' => $ok, 'minuty' => $minuty]);
