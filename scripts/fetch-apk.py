#!/usr/bin/env python3
"""Ambil sumber APK (axion_engine + plugin) dari Google Drive, lalu timpa ke folder kerja.

Membaca links-apk.txt (satu link per baris, folder atau file, maksimal 5).
Yang dikenali di dalam Drive (arsip diekstrak otomatis):
  - folder berisi project.godot                                   -> axion_engine/
  - folder berisi build.gradle + src/main/AndroidManifest.xml     -> plugin/
File dari Drive menimpa file di repo; file repo yang tidak ada di Drive dibiarkan.
Tanpa link, atau tidak ada yang dikenali: isi repo dipakai apa adanya (peringatan tampil di ringkasan).
"""
import os, re, shutil, subprocess, sys
from pathlib import Path

ARCHIVES = (".zip", ".tar", ".tar.gz", ".tgz", ".tar.xz", ".tar.bz2", ".tar.zst", ".7z", ".rar")
# Sumber server (php/mysql/phpmyadmin/httpd) dan alat Android tidak dipakai di sini.
NOT_FOR_APK = ("php-src", "mysql", "phpmyadmin", "httpd", "commandlinetools", "ndk")
MAX_ARCHIVE_MB = int(os.environ.get("MAX_ARCHIVE_MB", "300"))  # sumber APK kecil; arsip besar = sumber server gabungan
TARGETS = {"axion_engine": Path("axion_engine"), "plugin": Path("plugin")}
DL = Path("dl-apk").resolve()
done = {}


def classify(d):
    if (d / "project.godot").is_file(): return "axion_engine"
    if (d / "build.gradle").is_file() and (d / "src/main/AndroidManifest.xml").is_file(): return "plugin"
    return None


def extract(f, out):
    out.mkdir(parents=True, exist_ok=True)
    n = f.name.lower()
    if n.endswith(".zip"): cmd = ["unzip", "-q", "-o", str(f), "-d", str(out)]
    elif n.endswith((".7z", ".rar")): cmd = ["unar", "-q", "-f", "-o", str(out), str(f)]
    else: cmd = ["tar", "-xf", str(f), "-C", str(out)]
    return subprocess.run(cmd).returncode == 0


def take(kind, src, label):
    if kind in done: return
    dest = TARGETS[kind]
    dest.mkdir(parents=True, exist_ok=True)
    shutil.copytree(src, dest, dirs_exist_ok=True, symlinks=True, ignore=shutil.ignore_patterns(".git"))
    n = sum(1 for _ in src.rglob("*") if _.is_file())
    done[kind] = f"{label} ({n} file)"
    print(f"OK {kind}/ <- {label} ({n} file)", flush=True)


def scan(p, label, depth=0):
    if len(done) == len(TARGETS) or p.is_symlink(): return
    if p.is_dir():
        kind = classify(p)
        if kind:
            take(kind, p, label)
            return
        for child in sorted(p.iterdir()): scan(child, label, depth)
    elif p.name.lower().endswith(ARCHIVES) and depth < 3:
        mb = p.stat().st_size / 1048576
        n = p.name.lower()
        if n.startswith(("commandlinetools", "ndk")) or len([h for h in NOT_FOR_APK[:4] if h in n]) == 1:
            print(f"Lewati {p.name} (bukan sumber APK)", flush=True); p.unlink(); return
        if mb > MAX_ARCHIVE_MB:
            print(f"Lewati {p.name} ({mb:.0f} MB > {MAX_ARCHIVE_MB} MB, bukan sumber APK)", flush=True); p.unlink(); return
        print(f"Ekstrak {p.name}", flush=True)
        out = p.parent / (p.name + ".x")
        if extract(p, out):
            p.unlink()
            scan(out, label, depth + 1)
        else:
            print(f"::warning::Gagal ekstrak {p.name}")
        shutil.rmtree(out, ignore_errors=True)


links = re.findall(r"https?://[^\s,;]+", os.environ.get("DRIVE_LINKS", ""))  # kolom google_drive_links
if links:
    print(f"Link Drive dari input workflow: {len(links)}", flush=True)
elif Path("links-apk.txt").is_file():
    for l in open("links-apk.txt"):
        l = l.strip()
        if l and not l.startswith("#"): links.append(l)

if not links:
    msg = "links-apk.txt kosong: APK dibuild dari isi repo."
    print(msg)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        open(os.environ["GITHUB_STEP_SUMMARY"], "a").write(msg + "\n")
    sys.exit(0)

for i, url in enumerate(links[:5], 1):
    if len(done) == len(TARGETS): break
    d = DL / f"link{i}"
    d.mkdir(parents=True, exist_ok=True)
    folder = re.search(r"/folders/([\w-]+)", url)
    file = re.search(r"(?:/d/|[?&]id=)([\w-]+)", url)
    if folder:
        cmd = ["gdown", "--folder", f"https://drive.google.com/drive/folders/{folder[1]}", "-O", f"{d}/"]
    elif file:
        cmd = ["gdown", f"https://drive.google.com/uc?id={file[1]}", "-O", f"{d}/"]
    else:
        print(f"::warning::Link {i} tidak dikenali"); continue
    print(f"== Link {i}", flush=True)
    if subprocess.run(cmd).returncode != 0:
        print(f"::warning::Link {i} gagal/tidak lengkap, file yang terunduh tetap diproses")
    scan(d, f"Drive link {i}")
    shutil.rmtree(d, ignore_errors=True)

report = ["| Bagian APK | Asal |", "|---|---|"]
for k in TARGETS:
    report.append(f"| {k} | {done.get(k, 'isi repo (tidak ditemukan di Drive)')} |")
missing = [k for k in TARGETS if k not in done]
if missing:
    print(f"::warning::Tidak ditemukan di Drive: {', '.join(missing)}. Dipakai: isi repo.")
print("\n".join(report))
if os.environ.get("GITHUB_STEP_SUMMARY"):
    open(os.environ["GITHUB_STEP_SUMMARY"], "a").write("\n".join(report) + "\n")
if not done and os.environ.get("WAJIB_DRIVE") == "true":
    sys.exit("::error::Link Drive tidak berisi project.godot atau plugin (atau aksesnya belum publik).")
