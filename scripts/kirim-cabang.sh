#!/usr/bin/env bash
# kirim-cabang.sh <cabang> <folder>
# GANTI TOTAL isi cabang dengan isi folder: satu commit tanpa riwayat, lalu force push.
# File > 90 MiB dipecah, karena GitHub menolak file > 100 MiB di Git.
# Butuh env: GH_TOKEN, GH_REPO, dan izin "contents: write".
set -euo pipefail
CABANG=$1
SUMBER=$2
case $CABANG in main|master) echo "::error::Cabang $CABANG dilindungi, tidak boleh ditimpa."; exit 1 ;; esac
[ -n "$(find "$SUMBER" -type f -print -quit)" ] \
  || { echo "::error::Folder $SUMBER kosong; cabang $CABANG tidak diubah."; exit 1; }

REPO=$(mktemp -d)
cp -a "$SUMBER/." "$REPO/"
cd "$REPO"

# Sidik jari dihitung sebelum dipecah, untuk memeriksa hasil gabungan
find . -type f -printf '%P\0' | sort -z | xargs -0 sha256sum > /tmp/sha.$$
mv /tmp/sha.$$ SHA256SUMS
{
  echo "# $CABANG"
  echo
  echo "Run #${GITHUB_RUN_NUMBER:-0}, $(date -u '+%Y-%m-%d %H:%M UTC'). Isi cabang ini diganti total setiap ada hasil baru."
} > BACA.md
while IFS= read -r -d '' f; do
  split -b 90M "$f" "$f.part-"
  rm "$f"
  printf '\nUnduh semua `%s.part-*`, lalu gabungkan: `cat %s.part-* > %s`\n' "${f#./}" "${f##*/}" "${f##*/}" >> BACA.md
done < <(find . -type f -size +90M -print0)

git init -q
git symbolic-ref HEAD "refs/heads/$CABANG"
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add -A -f
git commit -qm "Hasil run #${GITHUB_RUN_NUMBER:-0}"

URL=${KIRIM_URL:-https://github.com/$GH_REPO.git}
for coba in 1 2 3; do
  # token lewat credential helper, tidak ditulis di URL atau log
  if git -c credential.helper= \
         -c credential.helper='!f() { echo username=x-access-token; echo "password=$GH_TOKEN"; }; f' \
         push -q --force "$URL" "HEAD:refs/heads/$CABANG"; then
    echo "Cabang $CABANG diperbarui:"
    find . -path ./.git -prune -o -type f -printf '  %P (%s byte)\n'
    echo "Hasil ada di cabang \`$CABANG\`" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
    exit 0
  fi
  echo "::warning::Push ke $CABANG gagal (percobaan $coba dari 3)."
  sleep $((coba * 10))
done
echo "::error::Gagal mengirim ke cabang $CABANG."
exit 1
