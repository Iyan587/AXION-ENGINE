#!/usr/bin/env bash
# Kompilasi satu komponen server dari arsip sumber.
# Pakai: build-server.sh <php|mysql|httpd|phpmyadmin> <arsip>
# Hasil: rel/<nama>.tar.zst dan rel/deps-<nama>.txt
set -euo pipefail
NAME=$1
ARCHIVE=$(realpath "$2")
ROOT=$PWD
WORK=$ROOT/work
STAGE=$WORK/stage
PREFIX=/opt/server
JOBS=$(nproc)
mkdir -p "$WORK/src" "$STAGE$PREFIX" "$ROOT/rel"

case $ARCHIVE in
  *.zip) unzip -q "$ARCHIVE" -d "$WORK/src" ;;
  *) tar -xf "$ARCHIVE" -C "$WORK/src" ;;
esac
rm -f "$ARCHIVE"   # hemat disk
SRC=$WORK/src
if [ "$(ls -A "$SRC" | wc -l)" -eq 1 ]; then SRC=$SRC/$(ls -A "$SRC"); fi
cd "$SRC"

case $NAME in
  php)
    chmod +x buildconf
    ./buildconf --force
    CC="ccache gcc" CXX="ccache g++" ./configure --prefix=$PREFIX/php \
      --with-config-file-path=$PREFIX/php/etc \
      --enable-fpm --with-fpm-user=root --with-fpm-group=root \
      --with-mysqli --with-pdo-mysql --with-openssl --with-curl --with-zlib --with-zip \
      --enable-mbstring --enable-bcmath --enable-intl --enable-exif --enable-sockets \
      --enable-gd --with-jpeg --with-freetype --with-sodium
    make -k -j"$JOBS"   # -k: lanjut setelah error supaya SEMUA error muncul dalam satu run
    make install INSTALL_ROOT="$STAGE"
    DIR=php
    ;;
  httpd)
    chmod +x buildconf
    ./buildconf --with-apr=/usr/bin/apr-1-config
    CC="ccache gcc" ./configure --prefix=$PREFIX/apache \
      --with-apr=/usr/bin/apr-1-config --with-apr-util=/usr/bin/apu-1-config \
      --enable-so --enable-mpms-shared=all --with-mpm=event --enable-mods-shared=most \
      --enable-proxy --enable-proxy-fcgi --enable-rewrite --enable-ssl
    make -k -j"$JOBS"   # -k: lanjut setelah error supaya SEMUA error muncul dalam satu run
    make install DESTDIR="$STAGE"
    rm -rf "$STAGE$PREFIX/apache/manual"
    DIR=apache
    ;;
  mysql)
    cmake -S . -B "$WORK/build" -G Ninja \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX=$PREFIX/mysql \
      -DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache \
      -DWITH_SSL=system -DWITH_UNIT_TESTS=OFF -DWITH_ROUTER=OFF -DWITH_LTO=OFF \
      -DWITH_SYSTEMD=OFF -DMYSQL_MAINTAINER_MODE=OFF -DINSTALL_MYSQLTESTDIR=
    ninja -C "$WORK/build" -k 0 -j"$JOBS"   # -k 0: terus walau ada target gagal, kumpulkan semua error
    DESTDIR="$STAGE" ninja -C "$WORK/build" install
    rm -rf "$WORK/build" "$STAGE$PREFIX/mysql/include" "$STAGE$PREFIX/mysql/mysql-test"
    find "$STAGE$PREFIX/mysql" -name '*.a' -delete
    DIR=mysql
    ;;
  phpmyadmin)
    composer install --no-dev --no-interaction --prefer-dist --ignore-platform-reqs
    if [ -f package.json ]; then
      corepack enable
      export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
      if [ -f pnpm-lock.yaml ]; then PM=pnpm; else PM=yarn; fi
      $PM install
      $PM run build
    fi
    if [ -x scripts/generate-mo ]; then ./scripts/generate-mo || echo "::warning::Terjemahan gagal dibuat"; fi
    rm -rf node_modules test tests .git .github
    mkdir -p "$STAGE$PREFIX/phpmyadmin"
    cp -a . "$STAGE$PREFIX/phpmyadmin/"
    DIR=phpmyadmin
    ;;
  *) echo "Komponen tidak dikenal: $NAME"; exit 1 ;;
esac

# Buang simbol debug, lalu catat paket Ubuntu yang dibutuhkan saat dijalankan
cd "$STAGE$PREFIX"
: > "$WORK/libs.txt"
if [ "$NAME" != phpmyadmin ]; then
  while IFS= read -r -d '' f; do
    head -c4 "$f" | grep -q ELF || continue
    strip --strip-unneeded "$f" 2>/dev/null || true
    ldd "$f" 2>/dev/null | awk '$2=="=>" && $3 ~ /^\// {print $3}' | grep -v "^$STAGE" >> "$WORK/libs.txt" || true
  done < <(find "$DIR" -type f -print0)
fi
{
  echo ca-certificates
  sort -u "$WORK/libs.txt" | while read -r lib; do
    dpkg -S "*/$(basename "$lib")" 2>/dev/null | grep -v -e '-dev' -e '^diversion ' | head -n1 | cut -d: -f1 || true
  done
} | sort -u > "$ROOT/rel/deps-$NAME.txt"
tar -I 'zstd -T0 -10' -cf "$ROOT/rel/$NAME.tar.zst" "$DIR"
ls -lh "$ROOT/rel"
cat "$ROOT/rel/deps-$NAME.txt"
