<?php
// Večerní přehled na zítra do telefonů farmy (Web Push). Spouští ho CRON hostingu každých 5 minut (hlídá to ulohy.php);
// pošle se jednou denně 5 minut po uzávěrce objednávek (obvykle 18:05, výjimky v terminy.js), nejpozději do 22:00. Veřejně vrací jen {ok}.
require __DIR__ . '/_spolecne.php';
header('Content-Type: application/json; charset=utf-8');
header('X-Robots-Tag: noindex');
try {
  $vysledek = push_vecerni_prehled();
  $ok = true;
  oznacit_beh('prehled');
} catch (Throwable $e) {
  zapsat_log('push: přehled – ' . $e->getMessage());
  $vysledek = 'chyba';
  $ok = false;
}
echo json_encode(prihlasen() || z_cronu() ? ['ok' => $ok, 'vysledek' => $vysledek] : ['ok' => $ok], JSON_UNESCAPED_UNICODE);
if (z_cronu() && !$ok) exit(1); // CRON pozná neúspěch podle návratového kódu
