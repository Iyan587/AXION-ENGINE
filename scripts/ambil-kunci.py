#!/usr/bin/env python3
"""Unduh zip cadangan kunci dari link Drive (env LINK_KUNCI) ke folder sementara.

Pakai: ambil-kunci.py <folder-keluar>
Link dan sandi tidak pernah dicetak ke log.
"""
import os
import posixpath
import re
import subprocess
import sys
import zipfile
from pathlib import Path


def gagal(pesan):
    print(f"::error::Keystore tidak bisa dibuka: {pesan}")
    sys.exit(1)


def tulis(path, isi):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(isi)


keluar = Path(sys.argv[1])
m = re.search(r"drive\.google\.com/\S*?(?:/d/|[?&]id=)([\w-]+)", os.environ.get("LINK_KUNCI", ""))
if not m:
    gagal("link_kunci harus link FILE zip di Google Drive (bukan link folder).")

arsip = keluar / "cadangan.zip"
r = subprocess.run(["gdown", "-q", f"https://drive.google.com/uc?id={m[1]}", "-O", str(arsip)],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    if r.returncode != 0 or not arsip.is_file():
        gagal("zip kunci gagal diunduh. Akses file harus 'Siapa saja yang memiliki link'.")
    if not zipfile.is_zipfile(arsip):
        gagal("file di link itu bukan zip.")
    with zipfile.ZipFile(arsip) as z:
        isi = {posixpath.basename(n): n for n in z.namelist() if not n.endswith("/")}
        jks = next((n for b, n in isi.items() if b.endswith(".jks")), None)
        if not jks or "keystore.properties" not in isi:
            gagal("zip harus berisi berkas .jks dan keystore.properties.")
        teks = z.read(isi["keystore.properties"]).decode("utf-8-sig")
        prop = dict(b.strip().split("=", 1) for b in teks.splitlines() if "=" in b and not b.startswith("#"))
        if not prop.get("storePassword") or not prop.get("keyAlias"):
            gagal("keystore.properties tidak berisi storePassword dan keyAlias.")
        tulis(keluar / "destian-release.jks", z.read(jks))
        tulis(keluar / "ks.pass", prop["storePassword"].encode())
        tulis(keluar / "ks.alias", prop["keyAlias"].encode())
finally:
    arsip.unlink(missing_ok=True)
print("Zip kunci berhasil dibaca.")
