#!/usr/bin/env python3
"""Ganti nilai rahasia (env SENSOR_*) dengan *** di semua berkas log.

GitHub hanya menyensor tampilan Actions, BUKAN berkas yang diunggah sebagai artifact.
"""
import os
import pathlib
import sys

rahasia = [v.encode() for k, v in os.environ.items() if k.startswith("SENSOR_") and len(v) >= 4]
akar = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "laporan-log")
for berkas in akar.rglob("*") if rahasia else []:
    if berkas.is_file() and not berkas.is_symlink():
        isi = bersih = berkas.read_bytes()
        for r in rahasia:
            bersih = bersih.replace(r, b"***")
        if bersih != isi:
            berkas.write_bytes(bersih)
            print("disensor:", berkas)
