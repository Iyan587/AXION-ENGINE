#!/usr/bin/env bash
# ============================================================================
# catat.sh — pencatat log MENTAH per langkah workflow.
#
# Cara pakai: taruh di BARIS PERTAMA blok `run:` sebuah langkah:
#     source scripts/catat.sh <nama-langkah>
#
# Yang dilakukan:
#   1. Semua keluaran langkah (stdout + stderr, urutan asli) tetap tampil di
#      halaman Actions DAN disalin utuh ke laporan-log/NN-<nama>.log
#   2. Saat langkah selesai (berhasil/gagal/dibatalkan) dicatat satu baris di
#      laporan-log/langkah.tsv: nomor, nama, status, exit code, durasi, berkas.
#
# KENAPA ADA (alasan bug/keterbatasan sebelumnya):
#   Sebelumnya log hanya ada di halaman Actions: tidak ada satu pun berkas yang
#   bisa diunduh per langkah, dan anotasi hanya menampilkan baris terakhir
#   ("Process completed with exit code 1"), bukan penyebabnya.
#
# AMAN: skrip ini tidak boleh membuat langkah gagal. Semua perintah di sini
# diberi `|| true`, karena langkah sudah berjalan dengan `bash -e`.
# ============================================================================

_CATAT_NAMA="${1:-langkah}"
_CATAT_DIR="${GITHUB_WORKSPACE:-$PWD}/laporan-log"
mkdir -p "$_CATAT_DIR" 2>/dev/null || true

# Nama berkas aman (huruf, angka, titik, minus, garis bawah)
_CATAT_AMAN="$(printf '%s' "$_CATAT_NAMA" | tr -c 'A-Za-z0-9._-' '_')"
# Nomor urut = jumlah log yang sudah ada + 1, supaya urutan berkas = urutan langkah
_CATAT_NO=$(( $(find "$_CATAT_DIR" -maxdepth 1 -name '*.log' 2>/dev/null | wc -l) + 1 ))
_CATAT_FILE="$_CATAT_DIR/$(printf '%02d' "$_CATAT_NO")-${_CATAT_AMAN}.log"
_CATAT_T0=$(date +%s)

# Dipanggil otomatis saat shell langkah keluar (sukses, gagal, atau exit di tengah).
_catat_selesai() {
  local rc=$?                      # exit code langkah; HARUS diambil paling awal
  local t1; t1=$(date +%s)
  local dur=$(( t1 - _CATAT_T0 ))
  local status="berhasil"
  [ "$rc" -ne 0 ] && status="gagal"
  [ "$rc" -eq 143 ] && status="dibatalkan"   # SIGTERM = dibatalkan / timeout
  echo "===== SELESAI: ${_CATAT_NAMA} | status=${status} | exit=${rc} | ${dur} detik | $(date -u '+%Y-%m-%d %H:%M:%S') UTC ====="
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$_CATAT_NO" "$_CATAT_NAMA" "$status" "$rc" "$dur" "$(basename "$_CATAT_FILE")" \
    >> "$_CATAT_DIR/langkah.tsv" 2>/dev/null || true
}
trap _catat_selesai EXIT

# Gandakan seluruh keluaran: layar Actions + berkas log mentah.
exec > >(tee -a "$_CATAT_FILE") 2>&1
echo "===== MULAI: ${_CATAT_NAMA} | $(date -u '+%Y-%m-%d %H:%M:%S') UTC | runner: ${RUNNER_NAME:-?} (${RUNNER_OS:-?}/${RUNNER_ARCH:-?}) ====="
