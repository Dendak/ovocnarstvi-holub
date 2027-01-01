<?php
// Sonda workflow kontrola-serveru.yml: nahraje se pod náhodným jménem do api/, vypíše jen verzi PHP, SAPI a adresu,
// ze které podle PHP požadavek přišel (stroj GitHubu, nebo CDN před hostingem), a hned se sama smaže.
// Workflow ji pak maže ještě jednou a ověří, že zmizela. Do api/ v repu nepatří.
header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');
header('X-Robots-Tag: noindex');
echo PHP_VERSION, "\n", php_sapi_name(), "\n";
echo $_SERVER['REMOTE_ADDR'] ?? '', "\n", $_SERVER['HTTP_X_FORWARDED_FOR'] ?? '', "\n";
@unlink(__FILE__);
