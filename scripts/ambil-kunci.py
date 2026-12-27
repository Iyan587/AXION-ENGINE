#!/usr/bin/env python3
"""Unduh zip cadangan kunci dari link file atau folder Drive (env LINK_KUNCI) ke folder sementara.

Pakai: ambil-kunci.py <folder-keluar>
Link dan sandi tidak pernah dicetak ke log.
"""
import os
import posixpath
import re
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path


def gagal(pesan):
    print(f"::error::Keystore tidak bisa dibuka: {pesan}")
    sys.exit(1)


def tulis(path, isi):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(isi)


def baca_zip(path):
    """(isi .jks, isi keystore.properties) dari sebuah zip, atau None bila tidak lengkap."""
    if not zipfile.is_zipfile(path):
        return None
    try:
        with zipfile.ZipFile(path) as z:
            isi = {posixpath.basename(n): n for n in z.namelist() if not n.endswith("/")}
            jks = next((n for b, n in isi.items() if b.endswith(".jks")), None)
            if not jks or "keystore.properties" not in isi:
                return None
            return z.read(jks), z.read(isi["keystore.properties"])
    except (RuntimeError, zipfile.BadZipFile, NotImplementedError):
        return None  # zip bersandi atau rusak


def cari_di_folder(akar):
    berkas = [p for p in akar.rglob("*") if p.is_file()]
    temuan = {k for k in map(baca_zip, berkas) if k}
    # tanpa zip: .jks dan keystore.properties ditaruh langsung dalam satu folder
    for p in berkas:
        prop = p.with_name("keystore.properties")
        if p.name.endswith(".jks") and prop.is_file():
            temuan.add((p.read_bytes(), prop.read_bytes()))
    if not temuan:
        gagal("folder tidak berisi zip kunci (.jks + keystore.properties), atau kedua berkas itu.")
    if len(temuan) > 1:
        gagal("folder berisi lebih dari satu kunci. Pakai link FILE zip kunci yang benar.")
    return temuan.pop()


keluar = Path(sys.argv[1])
link = os.environ.get("LINK_KUNCI", "")
folder = re.search(r"drive\.google\.com/\S*?folders/([\w-]+)", link)
file = re.search(r"drive\.google\.com/\S*?(?:/d/|[?&]id=)([\w-]+)", link)
if not folder and not file:
    gagal("link_kunci harus link Google Drive (file zip kunci, atau folder yang berisi zip itu).")

# folder sementara selalu dihapus, termasuk saat gagal
with tempfile.TemporaryDirectory(dir=keluar) as tmp:
    tmp = Path(tmp)
    if folder:
        sumber = f"https://drive.google.com/drive/folders/{folder[1]}"
        cmd = ["gdown", "-q", "--folder", sumber, "-O", f"{tmp}/"]
    else:
        cmd = ["gdown", "-q", f"https://drive.google.com/uc?id={file[1]}", "-O", str(tmp / "cadangan.zip")]
    r = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if r.returncode != 0:
        gagal("kunci gagal diunduh. Akses harus 'Siapa saja yang memiliki link'.")
    if folder:
        jks, mentah = cari_di_folder(tmp)
    else:
        kunci = baca_zip(tmp / "cadangan.zip")
        if not kunci:
            gagal("file di link itu bukan zip berisi .jks dan keystore.properties.")
        jks, mentah = kunci

teks = mentah.decode("utf-8-sig")
prop = dict(b.strip().split("=", 1) for b in teks.splitlines() if "=" in b and not b.startswith("#"))
if not prop.get("storePassword") or not prop.get("keyAlias"):
    gagal("keystore.properties tidak berisi storePassword dan keyAlias.")
tulis(keluar / "destian-release.jks", jks)
tulis(keluar / "ks.pass", prop["storePassword"].encode())
tulis(keluar / "ks.alias", prop["keyAlias"].encode())
print("Kunci berhasil dibaca.")
