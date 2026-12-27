#!/data/data/com.termux/files/usr/bin/bash
# ==================== PERINTAH SERVER AXION ====================
# Jalankan SEKALI di aplikasi Termux:
#     bash perintah-server.sh
# Setelah itu cukup ketik:   server          (menyalakan)
#                            server stop     (mematikan)
#                            server status
#
# Bawaan : MariaDB (kompatibel MySQL) + phpMyAdmin resmi Termux, untuk semua jenis CPU.
# Pilihan: bash perintah-server.sh paket
#          memakai MySQL 9.7 hasil workflow "2. Perintah Server" (hanya HP arm64).
# ===============================================================
set -uo pipefail

DIR=$HOME/.axion-server
LOG=$DIR/server.log
CTR=axion                                   # nama container proot-distro

info()  { echo ">> $*"; }
gagal() { echo "GAGAL: $*" >&2; [ -f "$LOG" ] && { echo "--- 15 baris terakhir $LOG"; tail -n 15 "$LOG"; } >&2; exit 1; }

[ -n "${PREFIX:-}" ] && command -v pkg >/dev/null 2>&1 || gagal "jalankan di aplikasi Termux, bukan di dalam Ubuntu."
mkdir -p "$DIR"

hidup()  { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
tunggu() { local i; for ((i = 0; i < $2; i++)); do hidup "$1" && return 0; sleep 1; done; return 1; }

pasang_paket_termux() {   # pasang_paket_termux <nama paket...>
  export DEBIAN_FRONTEND=noninteractive
  pkg update -y || gagal "tidak bisa mengambil daftar paket. Cek internet, atau jalankan: termux-change-repo"
  apt-get -y -o Dpkg::Options::=--force-confold upgrade || gagal "pembaruan Termux gagal."
  apt-get -y -o Dpkg::Options::=--force-confold install "$@" || gagal "pemasangan paket gagal: $*"
}

# ---------------- cara bawaan: paket resmi Termux ----------------
pasang_termux() {
  info "Memasang MariaDB, PHP, dan phpMyAdmin (sekali saja, butuh internet)..."
  pasang_paket_termux mariadb php phpmyadmin
  if [ ! -d "$PREFIX/var/lib/mysql/mysql" ]; then
    info "Menyiapkan database..."
    mariadb-install-db --auth-root-authentication-method=normal --datadir="$PREFIX/var/lib/mysql" >>"$LOG" 2>&1 \
      || gagal "inisialisasi database gagal."
  fi
  local cfg=$PREFIX/etc/phpmyadmin/config.inc.php
  if [ -f "$cfg" ] && ! grep -q 'AXION' "$cfg"; then
    cat >>"$cfg" <<'PHP'

// AXION: masuk otomatis sebagai root tanpa password (server hanya di 127.0.0.1)
$cfg['Servers'][1]['auth_type'] = 'config';
$cfg['Servers'][1]['host'] = '127.0.0.1';
$cfg['Servers'][1]['user'] = 'root';
$cfg['Servers'][1]['password'] = '';
$cfg['Servers'][1]['AllowNoPassword'] = true;
PHP
  fi
}

nyala_termux() {
  if ! hidup 3306; then
    local bin
    bin=$(command -v mariadbd-safe || command -v mysqld_safe) || gagal "MariaDB belum terpasang."
    nohup "$bin" --datadir="$PREFIX/var/lib/mysql" --bind-address=127.0.0.1 --port=3306 >>"$LOG" 2>&1 &
    tunggu 3306 90 || gagal "MariaDB tidak menyala."
  fi
  if ! hidup 8081; then
    PHP_CLI_SERVER_WORKERS=4 nohup php -S 127.0.0.1:8081 -t "$PREFIX/share/phpmyadmin" >>"$LOG" 2>&1 &
    tunggu 8081 20 || gagal "phpMyAdmin tidak menyala."
  fi
  if ! mariadb -h127.0.0.1 -uroot -e 'select 1' >/dev/null 2>&1; then
    echo "PERHATIAN: akun root sudah memakai password. Pakai password itu di file PHP Anda."
  fi
}

# ---------------- pilihan: MySQL 9.7 hasil kompilasi -------------
pasang_paket() {
  [ "$(uname -m)" = aarch64 ] || gagal "MySQL hasil kompilasi hanya untuk HP arm64. Jalankan: bash perintah-server.sh termux"
  [ -r "$HOME/storage/downloads" ] || { termux-setup-storage; info "Izinkan akses penyimpanan, lalu tunggu..."; sleep 10; }
  local dl=$HOME/storage/downloads src="" zip
  if [ -f "$dl/server-hp-arm64.tar.gz" ] || compgen -G "$dl/server-hp-arm64.tar.gz.part-*" >/dev/null; then
    src=$dl
  else
    zip=$(ls -t "$dl"/*hasil-kompilasi*.zip 2>/dev/null | head -n1)
    [ -n "$zip" ] || gagal "paket tidak ada di folder Download. Unduh zip cabang hasil-kompilasi dari GitHub dulu."
  fi
  info "Memasang proot-distro dan Ubuntu 24.04..."
  pasang_paket_termux proot-distro unzip
  if [ -z "$src" ]; then
    src=$DIR/unduh; rm -rf "$src"; mkdir -p "$src"
    unzip -o -j "$zip" '*server-hp-arm64.tar.gz*' -d "$src" >>"$LOG" 2>&1 || gagal "zip tidak berisi server-hp-arm64.tar.gz"
  fi
  proot-distro login "$CTR" -- true >/dev/null 2>&1 \
    || proot-distro install ubuntu:24.04 --name "$CTR" || gagal "Ubuntu tidak terpasang."
  info "Memasang MySQL, Apache, PHP, dan phpMyAdmin hasil kompilasi..."
  proot-distro login "$CTR" --bind "$src:/axion-dl" -- bash -c '
    set -e
    mkdir -p /opt/server && cd /opt/server
    if [ -f /axion-dl/server-hp-arm64.tar.gz ]; then cat /axion-dl/server-hp-arm64.tar.gz
    else cat /axion-dl/server-hp-arm64.tar.gz.part-*; fi | tar -xz
    # paket lama: bersihkan baris "diversion by ..." yang membuat apt-get gagal
    sed -i "s/^diversion by \([^ ]*\) .*$/\1/" deps/*.txt
    bash install.sh
    # tanpa ekstensi sodium, login cookie phpMyAdmin tidak jalan
    if ! php/bin/php -n -r "exit(function_exists(\"sodium_crypto_secretbox\") ? 0 : 1);"; then
      cat >>phpmyadmin/config.inc.php <<PHP
\$cfg["Servers"][1]["auth_type"] = "config";
\$cfg["Servers"][1]["user"] = "root";
\$cfg["Servers"][1]["password"] = "";
PHP
    fi
  ' || gagal "pemasangan paket di Ubuntu gagal (lihat pesan di atas)."
  rm -rf "$DIR/unduh"
}

nyala_paket() {
  hidup 3306 && return 0
  nohup proot-distro login "$CTR" -- bash /opt/server/start.sh >>"$LOG" 2>&1 &
  tunggu 3306 180 || gagal "MySQL tidak menyala. Cadangan yang pasti ada: bash perintah-server.sh termux"
}

# ---------------------------- umum -------------------------------
matikan() {
  pkill -f 'php -S 127.0.0.1:8081' 2>/dev/null
  pkill -f 'opt/server/start.sh' 2>/dev/null
  if command -v mariadb-admin >/dev/null 2>&1 && hidup 3306; then
    mariadb-admin -uroot shutdown >/dev/null 2>&1 || pkill -f mariadbd 2>/dev/null
  fi
  local i; for ((i = 0; i < 30; i++)); do hidup 3306 || break; sleep 1; done
}

status() {
  if hidup 3306; then echo "MySQL      : NYALA  127.0.0.1:3306  (user root, tanpa password)"; else echo "MySQL      : MATI"; fi
  if hidup 8081; then echo "phpMyAdmin : NYALA  http://127.0.0.1:8081"; else echo "phpMyAdmin : MATI"; fi
}

LAMA=$(cat "$DIR/mode" 2>/dev/null || true)
PERINTAH=${1:-nyala}
case $PERINTAH in
  stop)    matikan; status; exit 0 ;;
  status)  status; exit 0 ;;
  paket)   MODE=paket ;;
  termux)  MODE=termux ;;
  nyala|start) MODE=${LAMA:-termux} ;;
  *)       echo "Pakai: server [stop|status|termux|paket]"; exit 1 ;;
esac

[ -n "$LAMA" ] && [ "$LAMA" != "$MODE" ] && { info "Ganti cara: $LAMA -> $MODE (database keduanya terpisah)"; matikan; }
if [ ! -f "$DIR/terpasang-$MODE" ]; then
  "pasang_$MODE"
  touch "$DIR/terpasang-$MODE"
fi
command -v termux-wake-lock >/dev/null 2>&1 && termux-wake-lock
"nyala_$MODE"
echo "$MODE" >"$DIR/mode"

# supaya berikutnya cukup mengetik "server"; juga menyala saat HP hidup bila Termux:Boot terpasang
if [ -f "$0" ] && [ "$(readlink -f "$0")" != "$PREFIX/bin/server" ]; then
  install -m 755 "$0" "$PREFIX/bin/server"
fi
mkdir -p "$HOME/.termux/boot"
printf '#!%s/bin/sh\n%s/bin/server\n' "$PREFIX" "$PREFIX" >"$HOME/.termux/boot/axion-server"
chmod +x "$HOME/.termux/boot/axion-server"

echo
status
echo "Buka aplikasi AXION, tekan START SERVER, lalu buka http://localhost:8080/db.php"
