<?php
date_default_timezone_set('Asia/Jakarta');

// Terminal memakai warna ANSI, browser memakai HTML
$web = PHP_SAPI !== 'cli';
$warna = function (string $ansi, string $hex) use ($web): string {
    return $web ? "<span style=\"color:$hex\">" : $ansi;
};

$cyan   = $warna("\033[1;36m", '#4ed8e8');
$purple = $warna("\033[1;35m", '#c78bff');
$green  = $warna("\033[1;32m", '#56e0a2');
$white  = $warna("\033[1;37m", '#ffffff');
$reset  = $web ? '</span>' : "\033[0m";

$jam = (int) date('H');

if ($jam < 11) {
    $salam = "Selamat Pagi";
} elseif ($jam < 15) {
    $salam = "Selamat Siang";
} elseif ($jam < 18) {
    $salam = "Selamat Sore";
} else {
    $salam = "Selamat Malam";
}

$banner = <<<'ASCII'
 _   _      _ _         __        __         _     _
| | | | ___| | | ___    \ \      / /__  _ __| | __| |
| |_| |/ _ \ | |/ _ \    \ \ /\ / / _ \| '__| |/ _` |
|  _  |  __/ | | (_) |    \ V  V / (_) | |  | | (_| |
|_| |_|\___|_|_|\___/      \_/\_/ \___/|_|  |_|\__,_|
ASCII;

if ($web) {
    echo '<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">';
    echo '<body style="background:#080d18;color:#f3f7ff;margin:16px"><pre style="font:bold min(2.6vw,16px) monospace">';
}

echo $purple . $banner . $reset . PHP_EOL;
echo $cyan . str_repeat("=", 55) . $reset . PHP_EOL;
echo $white . "  $salam! Selamat datang di PHP." . $reset . PHP_EOL;
echo $cyan . str_repeat("-", 55) . $reset . PHP_EOL;
echo "  Tanggal     : " . date('d-m-Y') . PHP_EOL;
echo "  Waktu       : " . date('H:i:s') . PHP_EOL;
echo "  PHP Version : " . PHP_VERSION . PHP_EOL;
echo "  Sistem      : " . PHP_OS . PHP_EOL;
echo $green . "  [OK] PHP berhasil dijalankan!" . $reset . PHP_EOL;
echo $cyan . str_repeat("=", 55) . $reset . PHP_EOL;

if ($web) {
    echo '</pre>';
}
