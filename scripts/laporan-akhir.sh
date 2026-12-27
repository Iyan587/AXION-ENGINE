#!/usr/bin/env bash
# laporan-akhir.sh — dipanggil di job "laporan" setelah artifact log-* diunduh.
# Pakai: laporan-akhir.sh <judul>   (butuh env GH_TOKEN untuk log resmi)
# v12: menggantikan action lokal .github/actions/laporan-akhir.
# TIDAK PERNAH menggagalkan run.
set +e
JUDUL="${1:-Laporan log}"
cd "${GITHUB_WORKSPACE:-$PWD}" || exit 0

mkdir -p laporan-log/artefak
python3 scripts/laporan.py gabung --masukan laporan-log/artefak --keluar LAPORAN-AKHIR --judul "$JUDUL"

mkdir -p arsip-semua
tar -czf "arsip-semua/SEMUA-LOG-run${GITHUB_RUN_NUMBER:-0}-percobaan${GITHUB_RUN_ATTEMPT:-1}.tar.gz" \
  LAPORAN-AKHIR laporan-log/artefak 2>/dev/null
ls -lh arsip-semua
exit 0
