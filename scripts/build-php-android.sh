#!/usr/bin/env bash
# Cross-compile PHP CLI untuk Android. Pakai: build-php-android.sh <abi>
# PHP_REF (opsional): SHA commit atau refs/heads/<cabang>. Bawaan: cabang PHP-8.4.
set -euo pipefail
# v11 — MODE KUMPULKAN SEMUA ERROR: kegagalan patch/konfigurasi/kompilasi dicatat dan skrip TETAP jalan sejauh
# mungkin; baru di akhir keluar dengan kode gagal. Tujuannya satu run = daftar error selengkapnya.
GAGAL=0
galat() { echo "::error::$1"; GAGAL=1; }
ABI=$1; API=24
PHP_REF=${PHP_REF:-refs/heads/PHP-8.4}
TC=$ANDROID_NDK_LATEST_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin
case $ABI in
  arm64-v8a)   HOST=aarch64-linux-android; T=$HOST ;;
  armeabi-v7a) HOST=arm-linux-androideabi; T=armv7a-linux-androideabi ;;
  x86)         HOST=i686-linux-android;    T=$HOST ;;
  x86_64)      HOST=x86_64-linux-android;  T=$HOST ;;
  *) echo "ABI tidak dikenal: $ABI"; exit 1 ;;
esac
mkdir -p php-src out

# OpenSSL statis. MySQL 9.x di paket server hanya menerima login caching_sha2_password,
# dan mysqlnd baru menyertakan plugin itu bila PHP dibangun dengan OpenSSL.
SSL_VER=3.5.10
SSL_SHA256=809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03
SSL=$PWD/openssl-src
case $ABI in
  arm64-v8a)   SSL_TARGET="android-arm64" ;;
  armeabi-v7a) SSL_TARGET="android-arm" ;;
  x86)         SSL_TARGET="android-x86 no-asm" ;;   # asm x86 32-bit rawan gagal ditautkan sebagai PIE
  x86_64)      SSL_TARGET="android-x86_64" ;;
esac
mkdir -p "$SSL"
curl -fsSL --retry 3 -o openssl.tar.gz "https://github.com/openssl/openssl/releases/download/openssl-$SSL_VER/openssl-$SSL_VER.tar.gz"
echo "$SSL_SHA256  openssl.tar.gz" | sha256sum -c -
tar -xzf openssl.tar.gz -C "$SSL" --strip-components=1
( cd "$SSL" && export ANDROID_NDK_ROOT="$ANDROID_NDK_LATEST_HOME" PATH="$TC:$PATH" \
  && ./Configure $SSL_TARGET -D__ANDROID_API__=$API no-shared no-tests no-apps no-docs no-module -fPIC \
  && make -s -j"$(nproc)" build_libs ) || { echo "::error::Build OpenSSL gagal ($ABI)"; exit 1; }

curl -fsSL --retry 3 "https://github.com/php/php-src/archive/$PHP_REF.tar.gz" | tar -xz -C php-src --strip-components=1
cd php-src
./buildconf --force
CCACHE=""; command -v ccache >/dev/null && CCACHE="ccache "
export CC="${CCACHE}$TC/${T}${API}-clang" CXX="${CCACHE}$TC/${T}${API}-clang++" AR=$TC/llvm-ar RANLIB=$TC/llvm-ranlib
export CFLAGS="-O2 -fPIE" LDFLAGS="-pie -Wl,-z,max-page-size=16384"
export OPENSSL_CFLAGS="-I$SSL/include" OPENSSL_LIBS="-L$SSL -lssl -lcrypto -ldl"
if ! ./configure --host=$HOST --build=x86_64-pc-linux-gnu \
  --disable-all --enable-cli --disable-cgi --disable-phpdbg --without-pcre-jit \
  --enable-mysqlnd --with-mysqli=mysqlnd --enable-pdo --with-pdo-mysql=mysqlnd \
  --enable-session --enable-filter --enable-ctype --enable-tokenizer \
  --enable-mbstring --disable-mbregex --with-openssl; then
  echo "::error::configure gagal. 120 baris terakhir config.log:"; tail -n 120 config.log || true
  exit 1   # tanpa configure tidak ada yang bisa dikompilasi
fi

# Perbaikan 1: bionic mengekspor simbol resolver DNS tanpa deklarasi di header, sehingga dns.c gagal.
# Fitur checkdnsrr/getmxrr/dns_get_record dimatikan; gethostbyname tetap ada.
sed -i -E '/^#define (HAVE_DNS_SEARCH|HAVE_RES_NSEARCH|HAVE_RES_SEARCH|HAVE_DN_EXPAND|HAVE_DN_SKIPNAME) /d' main/php_config.h
# Perbaikan 2: mblen() tidak tersedia di API 24; pakai mbtowc() yang setara.
H=ext/standard/php_string.h
sed -i -e 's/mblen(ptr, len)$/((int) mbtowc(NULL, ptr, len))/' -e 's/php_ignore_value(mblen(NULL, 0))/php_ignore_value(mbtowc(NULL, NULL, 0))/' "$H"
if grep -qE '(^|[^_a-z])mblen\(' "$H"; then galat "Patch mblen gagal, isi $H berubah"; fi

# Perbaikan 3 (v10): getdtablesize() tidak dideklarasikan di header bionic NDK 30 pada API 24, sedangkan
# php_fopen_wrapper.c:321 memanggilnya tanpa #ifdef. clang >= 16 menolak deklarasi implisit -> "call to undeclared
# function 'getdtablesize'". Padanan standar: batas jumlah fd = sysconf(_SC_OPEN_MAX) (unistd.h sudah di-include
# file itu; terbukti dari catatan error clang yang menunjuk unistd.h). Dipakai makro/ekspresi, bukan fungsi
# pengganti, supaya tidak ada simbol yang harus ditautkan dan tidak bentrok bila header NDK nanti mendeklarasikannya.
mapfile -t GDT < <(grep -rlE '(^|[^A-Za-z0-9_])getdtablesize[[:space:]]*\(' --include='*.c' --include='*.h' . || true)
for f in "${GDT[@]}"; do
  sed -i -E 's/(^|[^A-Za-z0-9_])getdtablesize[[:space:]]*\([[:space:]]*\)/\1((int) sysconf(_SC_OPEN_MAX))/g' "$f"
  echo "::notice::Patch getdtablesize -> sysconf: $f"
done
# (Tidak ditemukan = PHP upstream mungkin sudah memperbaikinya: cukup peringatan, bukan galat.)
if [ "${#GDT[@]}" -eq 0 ]; then echo "::warning::getdtablesize tidak ditemukan di sumber PHP, patch dilewati"; fi
if grep -rqE '(^|[^A-Za-z0-9_])getdtablesize[[:space:]]*\(' --include='*.c' --include='*.h' .; then
  galat "Patch getdtablesize tidak lengkap, masih ada pemanggilan tersisa"
fi

# -k: teruskan setelah error supaya semua error muncul dalam satu run.
# Bila make gagal, ringkasan SEMUA baris error dicetak di akhir (log mentah lengkap tetap ada di artifact).
RC=0
make -k -j"$(nproc)" cli 2>&1 | tee ../out/make.log || RC=$?   # pipefail: RC = kode keluar make
if [ "$RC" -ne 0 ]; then
  echo "::group::RINGKASAN SEMUA ERROR KOMPILASI (make exit $RC)"
  grep -E 'error:|Error [0-9]+|undefined reference|ld: error|clang(\+\+)?: error' ../out/make.log | sort -u | head -n 300 || true
  echo "::endgroup::"
  galat "make gagal (exit $RC)"
fi
if [ -f sapi/cli/php ]; then
  grep -q caching_sha2_password sapi/cli/php || galat "PHP terbentuk tanpa caching_sha2_password, tidak bisa login ke MySQL 9"
  "$TC/llvm-strip" sapi/cli/php -o ../out/libphp.so
  file ../out/libphp.so
else
  galat "sapi/cli/php tidak terbentuk, libphp.so tidak dibuat"
fi
[ "$GAGAL" -eq 0 ] || { echo "Build $ABI GAGAL (lihat ::error:: di atas)"; exit 1; }
