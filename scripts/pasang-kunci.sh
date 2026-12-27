#!/usr/bin/env bash
# pasang-kunci.sh <zip-cadangan-kunci> [pemilik/repo]
# Menulis kunci tanda tangan ke GitHub Secrets. Sandi tidak ditampilkan.
# Termux: pkg install gh unzip && gh auth login
set -euo pipefail
ZIP=${1:?"Pakai: bash pasang-kunci.sh <zip-cadangan-kunci> [pemilik/repo]"}
REPO=${2:-Iyan587/AXION-ENGINE}
for alat in gh unzip base64; do
  command -v "$alat" >/dev/null || { echo "Pasang dulu: pkg install gh unzip coreutils"; exit 1; }
done
gh auth status >/dev/null 2>&1 || { echo "Login dulu: gh auth login"; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT      # salinan sementara selalu dihapus
unzip -q -j "$ZIP" -d "$TMP"
[ -s "$TMP/destian-release.jks" ] && [ -s "$TMP/keystore.properties" ] \
  || { echo "ZIP tidak berisi destian-release.jks dan keystore.properties"; exit 1; }
ambil() { sed -n "s/^$1=//p" "$TMP/keystore.properties" | tr -d '\r\n'; }
[ -n "$(ambil storePassword)" ] && [ -n "$(ambil keyAlias)" ] \
  || { echo "keystore.properties tidak lengkap"; exit 1; }

base64 "$TMP/destian-release.jks" | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64 -R "$REPO"
ambil storePassword | gh secret set ANDROID_KEYSTORE_PASSWORD -R "$REPO"
ambil keyAlias      | gh secret set ANDROID_KEY_ALIAS -R "$REPO"
echo "Selesai. Secret di $REPO:"
gh secret list -R "$REPO"
