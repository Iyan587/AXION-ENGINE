#!/usr/bin/env bash
# simpan-log.sh — dipanggil di akhir setiap job (if: always()).
# Pakai: simpan-log.sh <nama> <judul> <status>
# v12: menggantikan action lokal .github/actions/simpan-log.
# TIDAK PERNAH menggagalkan job.
set +e
NAMA="${1:-job}"
JUDUL="${2:-$NAMA}"
STATUS="${3:-unknown}"
WS="${GITHUB_WORKSPACE:-$PWD}"
cd "$WS" || exit 0

bash scripts/diag.sh "$NAMA"
python3 scripts/laporan.py job --nama "$JUDUL" --status "$STATUS" --dir "$WS/laporan-log"
# Sensor sandi sebelum diarsipkan; kalau penyensoran gagal, log tidak diunggah
python3 scripts/sensor.py "$WS/laporan-log" || { rm -rf "$WS/laporan-log"; exit 0; }

# Satu berkas siap unduh: log mentah per langkah + diagnostik + config.log + sumber ber-error
mkdir -p arsip-log
tar -czf "arsip-log/ARSIP-${NAMA}-percobaan${GITHUB_RUN_ATTEMPT:-1}.tar.gz" laporan-log
ls -lh arsip-log
exit 0
