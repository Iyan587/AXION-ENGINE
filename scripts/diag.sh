#!/usr/bin/env bash
# ============================================================================
# diag.sh — kumpulkan diagnostik lingkungan + berkas log build yang biasanya
# hilang begitu job selesai. Pakai: diag.sh <label>
# Hasil: laporan-log/diag-<label>.txt dan laporan-log/berkas-build/*
#
# KENAPA: error kompilasi (configure/cmake) sering hanya bilang "gagal"; penyebab
# sebenarnya ada di config.log / CMakeError.log yang ikut terhapus bersama runner.
# Juga mencatat disk, RAM, swap, dan jejak OOM-killer, karena build MySQL
# sering mati diam-diam ("Killed") akibat kehabisan memori.
#
# TIDAK PERNAH gagal (selalu exit 0): pencatat log tidak boleh mengubah hasil job.
# ============================================================================
set +e
LABEL="${1:-job}"
D="${GITHUB_WORKSPACE:-$PWD}/laporan-log"
mkdir -p "$D/berkas-build"
OUT="$D/diag-$LABEL.txt"
sleep 1   # beri waktu tee (catat.sh) selesai menulis baris terakhir

bagian() { printf '\n########## %s ##########\n' "$1"; }
ada() { command -v "$1" >/dev/null 2>&1; }

{
  bagian "WAKTU"
  date -u '+%Y-%m-%d %H:%M:%S UTC'

  bagian "KONTEKS WORKFLOW (hanya variabel aman, tanpa rahasia)"
  for v in GITHUB_WORKFLOW GITHUB_RUN_ID GITHUB_RUN_NUMBER GITHUB_RUN_ATTEMPT GITHUB_JOB \
           GITHUB_SHA GITHUB_REF GITHUB_EVENT_NAME GITHUB_ACTOR GITHUB_REPOSITORY \
           RUNNER_NAME RUNNER_OS RUNNER_ARCH ImageOS ImageVersion; do
    printf '%-20s = %s\n' "$v" "${!v}"
  done

  bagian "SISTEM"
  uname -a
  grep -E '^(PRETTY_NAME|VERSION)=' /etc/os-release 2>/dev/null
  echo "CPU inti : $(nproc 2>/dev/null)"
  lscpu 2>/dev/null | grep -E 'Model name|Architecture' 

  bagian "MEMORI (RAM + swap)"
  free -h 2>/dev/null
  swapon --show 2>/dev/null

  bagian "DISK"
  df -h 2>/dev/null | grep -vE 'tmpfs|udev|overlay' 
  echo
  echo "Ukuran folder kerja:"
  du -sh "${GITHUB_WORKSPACE:-.}"/* 2>/dev/null | sort -rh | head -n 15

  bagian "VERSI ALAT"
  for t in gcc g++ clang make cmake ninja autoconf bison re2c python3 pip gh ccache zstd java gradle node composer; do
    if ada "$t"; then
      printf '%-9s ' "$t"; "$t" --version 2>&1 | head -n 1
    fi
  done

  bagian "STATISTIK CCACHE"
  if ada ccache; then CCACHE_DIR="${CCACHE_DIR:-${GITHUB_WORKSPACE:-.}/.ccache}" ccache -s 2>&1; else echo "(ccache tidak terpasang)"; fi

  bagian "PROSES TERBERAT (RAM)"
  ps aux --sort=-%mem 2>/dev/null | head -n 8 | cut -c1-200

  bagian "JEJAK OOM-KILLER (kernel kehabisan memori)"
  # Jika ada baris di sini, proses dimatikan kernel: kurangi -j atau tambah swap.
  { sudo -n dmesg 2>/dev/null || dmesg 2>/dev/null; } | grep -iE 'out of memory|oom-kill|killed process' | tail -n 20
  echo "(selesai; kosong berarti tidak ada jejak OOM yang bisa dibaca)"

  bagian "ISI rel/ (hasil kompilasi) JIKA ADA"
  ls -lh "${GITHUB_WORKSPACE:-.}/rel" 2>/dev/null || echo "(tidak ada)"
  for f in "${GITHUB_WORKSPACE:-.}"/rel/deps-*.txt; do
    [ -f "$f" ] && { echo "--- $f"; cat "$f"; }
  done
} > "$OUT" 2>&1

# --- Salin log build penting (maks 8 MB terakhir per berkas) -----------------
salin() {
  local f="$1" n; n="$(printf '%s' "$f" | sed 's#^\./##; s#/#__#g')"
  if [ "$(stat -c %s "$f" 2>/dev/null || echo 0)" -gt 8388608 ]; then
    { echo "[DIPOTONG: hanya 8 MB terakhir dari $f]"; tail -c 8388608 "$f"; } > "$D/berkas-build/$n"
  else
    cp "$f" "$D/berkas-build/$n"
  fi
}
for akar in work php-src plugin/build axion_engine; do
  [ -d "$akar" ] || continue
  while IFS= read -r f; do salin "$f"; done < <(
    find "$akar" -maxdepth 6 -type f \
      \( -name config.log -o -name CMakeError.log -o -name CMakeOutput.log -o -name hs_err_pid*.log \) \
      2>/dev/null | head -n 20)
done
# --- v11: SUMBER yang disebut di baris error (versi SETELAH patch), supaya bisa dibuka & diperiksa --------------
# Cari "/jalur/berkas.c:321:16: error" di semua log mentah; salin berkasnya (hanya di dalam workspace, maks 2 MB).
mkdir -p "$D/berkas-error"
WS="${GITHUB_WORKSPACE:-$PWD}"
grep -hoE '/[^[:space:]:()]+:[0-9]+(:[0-9]+)?: (fatal )?error' "$D"/*.log "$D"/berkas-build/* 2>/dev/null \
  | sed -E 's/:[0-9]+(:[0-9]+)?: (fatal )?error$//' | sort -u | head -n 200 \
  | while IFS= read -r f; do
      case "$f" in "$WS"/*) ;; *) continue ;; esac
      [ -f "$f" ] && [ "$(stat -c %s "$f" 2>/dev/null || echo 0)" -le 2097152 ] && cp --parents "$f" "$D/berkas-error/" 2>/dev/null
    done
echo "berkas sumber ber-error disalin: $(find "$D/berkas-error" -type f 2>/dev/null | wc -l)"

# --- v11: laporan Gradle & log Godot (kegagalan APK sering hanya terlihat di sini) -----------------------------
for r in plugin/build/reports axion_engine/android/build/build/reports; do
  [ -d "$r" ] && [ "$(du -sk "$r" 2>/dev/null | cut -f1)" -le 20480 ] && { mkdir -p "$D/berkas-build/$(dirname "$r")"; cp -r "$r" "$D/berkas-build/$r" 2>/dev/null; }
done
if [ -d "$HOME/.local/share/godot" ]; then
  find "$HOME/.local/share/godot" -maxdepth 5 -type f -name '*.log' -size -8M 2>/dev/null | head -n 20 | while IFS= read -r f; do
    cp "$f" "$D/berkas-build/godot__$(basename "$f")" 2>/dev/null
  done
fi

echo "diag.sh selesai: $OUT ($(wc -l < "$OUT") baris), berkas-build: $(ls "$D/berkas-build" 2>/dev/null | wc -l) berkas"
exit 0
