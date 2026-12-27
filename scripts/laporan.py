#!/usr/bin/env python3
"""Penyusun LAPORAN LOG AXION — mudah dibaca, lengkap, dan disertai log mentah.

Dua mode:

  laporan.py job   --nama "server php" --status failure [--dir laporan-log]
      Dipanggil di AKHIR tiap job (lewat action simpan-log). Menyusun
      laporan-log/LAPORAN-JOB.html + .md dari log mentah job itu sendiri.
      Berguna karena job gagal cepat (mis. 30 detik) tidak perlu menunggu job
      MySQL yang bisa berjam-jam.

  laporan.py gabung --masukan laporan-log/artefak --keluar LAPORAN-AKHIR --judul "..."
      Dipanggil di job terakhir. Menggabungkan semua artifact log-* dan
      (jika token mengizinkan) LOG RESMI GitHub tiap job lewat API, lalu menulis
      LAPORAN.html, LAPORAN.md, dan folder mentah/.

Isi laporan (urut dari yang paling penting):
  1. Vonis (berhasil/gagal) + job yang gagal
  2. DIAGNOSIS: dugaan penyebab + saran perbaikan (aturan di DIAGNOSIS_RULES)
  3. Per job: tabel langkah, daftar baris error, blok error + konteks, ekor log
  4. Berkas pendukung (isi folder Drive, diagnostik lingkungan)
  5. Daftar berkas log mentah

KENAPA SKRIP INI ADA: halaman Actions hanya menampilkan baris terakhir
("Process completed with exit code 1"); penyebab sebenarnya terkubur di
ribuan baris atau di config.log yang hilang saat runner dihapus.

Skrip ini TIDAK BOLEH menggagalkan job: semua galat ditangkap di main().
"""
import argparse
import datetime as dt
import html
import json
import os
import re
import shutil
import subprocess
import sys
import traceback
from pathlib import Path

# ----------------------------------------------------------------------------
# Konstanta & pola
# ----------------------------------------------------------------------------
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")                       # kode warna terminal
TS_RESMI = re.compile(r"^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(?:\.\d+)?Z ?")  # awalan waktu log resmi GitHub
MAKS_PANJANG_BARIS = 600     # baris lebih panjang dipotong saat ditampilkan (log mentah tetap utuh)
MAKS_BLOK = 12               # jumlah blok error per job yang ditampilkan (sisanya: lihat log mentah)
MAKS_DAFTAR_ERROR = 40       # jumlah baris pada "daftar ringkas error"
MAKS_BARIS_BLOK = 120        # blok lebih panjang dari ini dipotong tengahnya
EKOR = 60                    # jumlah baris terakhir yang ditampilkan untuk langkah gagal

# Pola error KUAT (penyebab nyata). Urutan tidak berpengaruh; satu baris cukup cocok satu pola.
POLA_ERROR = [
    ("github",     r"^##\[error\]|^::error"),
    ("make",       r"^make(\[\d+\])?: \*\*\*"),
    ("ninja",      r"^FAILED: |^ninja: build stopped"),
    ("kompiler",   r":\d+(:\d+)?: (fatal )?error:|\bfatal error:|\bclang(\+\+)?: error:|\bcc1(plus)?: (fatal )?error|"
                   r"collect2: error|\bld: error|undefined reference to|undefined symbol|ld returned"),
    ("configure",  r"configure: error|^CMake Error|^-- Configuring incomplete|^-- Generating incomplete"),
    ("python",     r"^Traceback \(most recent call last\)|^\w+(Error|Exception): "),
    ("apt",        r"^E: "),
    ("memori",     r"\bKilled\b|out of memory|Cannot allocate memory|oom-kill"),
    ("disk",       r"No space left on device"),
    ("jaringan",   r"curl: \(\d+\)|HTTP/\d(\.\d)? [45]\d\d|Could not resolve host|Connection (timed out|refused|reset)|"
                   r"Too many users have viewed"),
    ("izin",       r"Permission denied|Resource not accessible by integration|\bHTTP 40[13]\b"),
    ("berkas",     r"No such file or directory|command not found|cannot stat"),
    ("gradle",     r"^FAILURE: Build failed|BUILD FAILED|^\* What went wrong"),
    ("godot",      r"SCRIPT ERROR|Parse Error|^ERROR: "),
    ("waktu",      r"exceeded the maximum execution time|operation was canceled|The job was canceled"),
]
POLA_ERROR = [(k, re.compile(p)) for k, p in POLA_ERROR]
POLA_WARN = re.compile(r"^##\[warning\]|^::warning")

# Aturan DIAGNOSIS: (id, regex pada baris log, judul, penjelasan, saran).
# Ditulis berdasarkan kegagalan nyata di workflow ini; tambahkan aturan baru di sini.
DIAGNOSIS_RULES = [
    ("kunci-tanda-tangan", r"^::error::(Secrets? .*tanda tangan belum lengkap|Keystore tidak bisa dibuka)|"
                           r"^##\[error\](Secrets? .*tanda tangan belum lengkap|Keystore tidak bisa dibuka)",
     "Secrets kunci tanda tangan APK belum diisi atau salah",
     "Workflow tidak bisa membuka keystore, sehingga APK tidak diekspor.",
     "Isi ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS di Settings > Secrets and variables > Actions."),
    ("drive-tidak-ada", r"Arsip berawalan '([^']+)' tidak ada di folder Drive",
     "Arsip sumber tidak ditemukan di folder Google Drive",
     "Skrip fetch-server.py membaca isi folder Drive tetapi tidak ada berkas yang namanya diawali awalan yang dicari "
     "dan berekstensi arsip (.zip .tar.gz .tgz .tar.xz .tar.bz2 .tar.zst).",
     "Buka bagian 'Isi folder Drive' pada job terkait (atau berkas drive-<awalan>.txt di artifact): di sana tertulis "
     "SEMUA nama berkas yang terbaca beserta alasan tiap berkas tidak cocok. Ubah nama file di Drive agar diawali persis "
     "awalan (php-src, httpd, mysql-server, phpmyadmin) dan berekstensi .zip/.tar.gz. Jangan taruh di subfolder tersembunyi "
     "atau berupa pintasan (shortcut)."),
    ("drive-akses", r"Failed to retrieve file url|Cannot retrieve the public link|Folder Drive .* tidak terbaca|"
                    r"Gagal membaca folder Drive|gdown mengembalikan None",
     "Folder / file Google Drive tidak bisa dibaca",
     "gdown gagal mengambil daftar isi atau tautan unduhan.",
     "Pastikan akses folder dan file = 'Siapa saja yang memiliki link' (Viewer) dan link folder benar."),
    ("drive-kuota", r"Too many users have viewed or downloaded",
     "Kuota unduh Google Drive habis",
     "Drive membatasi unduhan berkas yang terlalu sering diakses.",
     "Tunggu beberapa jam lalu jalankan ulang, atau salin berkas ke Drive milik sendiri dan pakai link barunya."),
    ("drive-50", r"more than 50 files|FolderContentsMaxLimitError",
     "Folder Drive berisi lebih dari 50 berkas", "gdown tidak bisa membaca folder yang berisi lebih dari 50 berkas.",
     "Pindahkan arsip yang dibutuhkan ke folder tersendiri lalu pakai link folder itu."),
    ("disk-penuh", r"No space left on device",
     "Disk runner penuh", "Runner kehabisan ruang disk saat build.",
     "Lihat bagian DISK pada diagnostik. Tambah pembersihan di langkah 'Kosongkan disk', hapus berkas besar lebih awal."),
    ("memori-habis", r"\bKilled\b|out of memory|Cannot allocate memory|oom-kill|Killed process",
     "Proses dimatikan karena kehabisan memori (RAM)",
     "Kernel mematikan kompilator/linker. Umum terjadi pada build MySQL dengan banyak proses paralel.",
     "Lihat bagian MEMORI dan 'JEJAK OOM-KILLER' pada diagnostik. Kurangi paralelisme (mis. make/ninja -j2) atau perbesar swap."),
    ("header-hilang", r"fatal error: ([\w./+-]+): No such file or directory",
     "Header C/C++ tidak ditemukan",
     "Kompilasi butuh berkas header yang belum terpasang (biasanya paket -dev).",
     "Tambahkan paket -dev yang menyediakan header itu pada langkah 'Pasang alat kompilasi'. "
     "Cari nama paket: apt-file search <nama-header>."),
    ("tautan-gagal", r"undefined reference to|ld returned 1 exit status|collect2: error",
     "Kegagalan tahap tautan (linker)", "Ada simbol yang tidak ditemukan saat menautkan pustaka.",
     "Cari baris 'undefined reference' pertama; biasanya pustaka (-l...) belum dipasang atau flag configure salah."),
    ("configure-gagal", r"configure: error: (.*)|^CMake Error",
     "Tahap configure / cmake gagal",
     "Skrip configure atau cmake berhenti karena ada dependensi atau opsi yang tidak terpenuhi.",
     "Baca baris 'configure: error' / 'CMake Error' pada blok error. Detail lengkap ada di berkas-build/ (config.log, "
     "CMakeError.log, CMakeOutput.log) pada artifact log job tersebut."),
    ("apt-gagal", r"^E: (Unable to locate package|Package '.*' has no installation candidate|Failed to fetch|Could not get lock)",
     "Pemasangan paket apt gagal", "Nama paket salah/tidak ada di Ubuntu 24.04, atau mirror apt bermasalah.",
     "Periksa nama paket pada langkah 'Pasang alat kompilasi'; jalankan ulang bila hanya mirror yang bermasalah."),
    ("izin-github", r"Resource not accessible by integration|HTTP 403|HTTP 401",
     "Token GitHub tidak punya izin", "Perintah gh/API ditolak.",
     "Pastikan job punya 'permissions: contents: write' (Release) dan di Settings > Actions > General > Workflow permissions "
     "pilih 'Read and write permissions'."),
    ("libphp-belum-ada", r"libphp belum ada|libphp-.*\.so tidak ada di Release",
     "libphp belum diterbitkan", "Workflow 1 butuh Release komponen-libphp-android dari workflow 2.",
     "Jalankan workflow '2. Kompilasi Komponen' sampai job 'terbit' hijau (opsi 'paksa' bila perlu)."),
    ("waktu-habis", r"exceeded the maximum execution time|operation was canceled|The job was canceled",
     "Job kehabisan waktu atau dibatalkan",
     "Batas waktu job/langkah terlewati atau dibatalkan manual.",
     "Jalankan lagi: cache kompilasi (ccache) dipakai ulang sehingga kemajuan sebelumnya tidak hilang."),
    ("gradle", r"^FAILURE: Build failed|BUILD FAILED",
     "Build Gradle gagal", "Gradle menolak membangun plugin.",
     "Baca bagian '* What went wrong' pada blok error."),
    ("godot", r"SCRIPT ERROR|Parse Error",
     "Error skrip Godot", "Godot menemukan galat pada skrip GDScript saat impor/ekspor.",
     "Lihat berkas dan nomor baris pada blok error."),
    ("python", r"^Traceback \(most recent call last\)",
     "Skrip Python melempar galat", "Ada Traceback pada salah satu skrip pendukung.",
     "Baris terakhir Traceback (nama galat) pada blok error menunjukkan penyebabnya."),
    ("exit-code", r"^##\[error\]Process completed with exit code (\d+)",
     "Langkah berhenti dengan exit code bukan nol",
     "Ini AKIBAT, bukan penyebab. Penyebab sebenarnya ada di baris error SEBELUMNYA pada blok yang sama.",
     "Baca blok error di atasnya; error PERTAMA biasanya akar masalah."),
]
DIAGNOSIS_RULES = [(i, re.compile(p, re.M), j, pen, s) for i, p, j, pen, s in DIAGNOSIS_RULES]

STATUS = {  # status job/langkah GitHub -> (ikon, label, kelas CSS)
    "success": ("✅", "BERHASIL", "ok"), "failure": ("❌", "GAGAL", "gagal"),
    "cancelled": ("⏹️", "DIBATALKAN", "batal"), "skipped": ("⏭️", "DILEWATI", "lewat"),
    "timed_out": ("⌛", "HABIS WAKTU", "gagal"), "in_progress": ("⏳", "BELUM SELESAI", "jalan"),
    "queued": ("⏳", "ANTRE", "jalan"), "unknown": ("❔", "TIDAK DIKETAHUI", "jalan"),
    # istilah catat.sh (langkah.tsv)
    "berhasil": ("✅", "BERHASIL", "ok"), "gagal": ("❌", "GAGAL", "gagal"), "dibatalkan": ("⏹️", "DIBATALKAN", "batal"),
}


def st(kode):
    return STATUS.get(kode or "unknown", STATUS["unknown"])


# ----------------------------------------------------------------------------
# Utilitas
# ----------------------------------------------------------------------------
def slug(teks):
    """Nama job -> nama artifact. 'build (x86_64)' -> 'build-x86_64', 'server php' -> 'server-php'."""
    return re.sub(r"[^a-z0-9_]+", "-", teks.lower()).strip("-")


def waktu(iso):
    try:
        return dt.datetime.strptime(iso[:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=dt.timezone.utc)
    except (TypeError, ValueError):
        return None


def durasi(detik):
    if detik is None:
        return "-"
    detik = int(max(detik, 0))
    j, sisa = divmod(detik, 3600)
    m, d = divmod(sisa, 60)
    return f"{j}j {m:02d}m {d:02d}d" if j else (f"{m}m {d:02d}d" if m else f"{d}d")


def baca(path, maks_byte=60 * 1024 * 1024):
    """Baca teks tahan galat; berkas raksasa dipotong dari depan (ekor lebih penting)."""
    try:
        p = Path(path)
        if p.stat().st_size > maks_byte:
            with open(p, "rb") as f:
                f.seek(-maks_byte, 2)
                return "[...bagian awal dipotong, laporan hanya membaca ujung berkas...]\n" + f.read().decode("utf-8", "replace")
        return p.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def bersih(baris):
    """Buang kode warna dan awalan waktu log resmi; potong baris ekstrem panjang."""
    b = TS_RESMI.sub("", ANSI.sub("", baris.rstrip("\r\n")))
    return b if len(b) <= MAKS_PANJANG_BARIS else b[:MAKS_PANJANG_BARIS] + " …[dipotong, lihat log mentah]"


def tsv(path):
    """Baca langkah.tsv buatan catat.sh -> daftar langkah."""
    hasil = []
    for l in baca(path).splitlines():
        k = l.split("\t")
        if len(k) >= 6:
            hasil.append({"no": k[0], "nama": k[1], "status": k[2], "rc": k[3],
                          "detik": int(k[4]) if k[4].isdigit() else None, "berkas": k[5]})
    return hasil


# ----------------------------------------------------------------------------
# Analisis log
# ----------------------------------------------------------------------------
def indeks_sumber_skrip(baris):
    """Log resmi GitHub mencetak ISI SKRIP tiap langkah di grup '##[group]Run ...'.
    Isi itu memuat teks seperti `echo "::error::..."` yang BUKAN error sungguhan,
    jadi barisnya diabaikan saat mencari error."""
    abaikan, dalam = set(), False
    for i, b in enumerate(baris):
        if re.search(r"##\[group\]Run ", b):
            dalam = True
        if dalam:
            abaikan.add(i)
        if "##[endgroup]" in b:
            dalam = False
    return abaikan


def analisis(baris_mentah, resmi):
    """Cari baris error/warning dan susun blok konteks.
    baris_mentah: daftar baris asli. resmi: True bila log resmi GitHub (ada awalan waktu & grup)."""
    baris = [bersih(b) for b in baris_mentah]
    abaikan = indeks_sumber_skrip(baris_mentah) if resmi else set()
    hits, jenis, n_warn = [], {}, 0
    for i, b in enumerate(baris):
        if i in abaikan:
            continue
        if POLA_WARN.search(b):
            n_warn += 1
        for k, p in POLA_ERROR:
            if p.search(b):
                hits.append(i)
                jenis[i] = k
                break
    # Jendela konteks: 25 baris sebelum, 8 sesudah; jendela yang bertumpuk digabung.
    jendela = []
    for i in hits:
        a, z = max(0, i - 25), min(len(baris), i + 9)
        if jendela and a <= jendela[-1][1]:
            jendela[-1][1] = max(jendela[-1][1], z)
        else:
            jendela.append([a, z])
    set_hits = set(hits)
    blok = []
    for a, z in jendela:
        isi = [(n + 1, baris[n], "err" if n in set_hits else ("warn" if POLA_WARN.search(baris[n]) else ""))
               for n in range(a, z)]
        if len(isi) > MAKS_BARIS_BLOK:  # blok kepanjangan: potong bagian tengah
            h = MAKS_BARIS_BLOK // 2
            isi = isi[:h] + [(0, f"… {len(isi) - 2 * h} baris dilewati (lihat log mentah) …", "")] + isi[-h:]
        blok.append(isi)
    daftar = []
    for i in hits:
        t = baris[i].strip()
        if t and (not daftar or daftar[-1][1] != t):
            daftar.append((i + 1, t))
    # 'efektif' = keluaran sungguhan (tanpa teks sumber skrip YAML). Dipakai untuk DIAGNOSIS supaya
    # kalimat di dalam skrip, mis. echo "::error::libphp belum ada", tidak dianggap kejadian nyata.
    efektif = [b for i, b in enumerate(baris) if i not in abaikan]
    return {"baris": baris, "efektif": efektif, "blok": blok, "daftar": daftar, "n_error": len(hits), "n_warn": n_warn}


def diagnosa(per_job):
    """per_job: {nama_job: [baris bersih]} -> daftar diagnosis unik beserta bukti."""
    hasil = {}
    for nama, baris in per_job.items():
        teks = "\n".join(baris)
        for rid, pola, judul, pen, saran in DIAGNOSIS_RULES:
            m = pola.search(teks)
            if not m:
                continue
            d = hasil.setdefault(rid, {"judul": judul, "pen": pen, "saran": saran, "bukti": []})
            kalimat = next((b for b in baris if pola.search(b)), m.group(0))
            d["bukti"].append((nama, kalimat.strip()))
    # 'exit-code' hanya akibat: tampilkan paling akhir
    urut = [v for k, v in hasil.items() if k != "exit-code"] + ([hasil["exit-code"]] if "exit-code" in hasil else [])
    return urut


# ----------------------------------------------------------------------------
# Penulis dokumen: satu model, dua keluaran (Markdown + HTML)
# ----------------------------------------------------------------------------
CSS = """
:root{--bg:#fff;--fg:#1f2328;--mut:#656d76;--bd:#d0d7de;--kartu:#f6f8fa;--ok:#1a7f37;--gagal:#cf222e;--jalan:#9a6700;
--batal:#6e7781;--err:#ffebe9;--warn:#fff8c5;--kode:#f6f8fa}
@media(prefers-color-scheme:dark){:root{--bg:#0d1117;--fg:#e6edf3;--mut:#9198a1;--bd:#30363d;--kartu:#161b22;--ok:#3fb950;
--gagal:#ff7b72;--jalan:#d29922;--batal:#8b949e;--err:#4c1a1d;--warn:#3d3200;--kode:#0b0f14}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.5 system-ui,-apple-system,Segoe UI,Roboto,sans-serif}
main{max-width:1000px;margin:0 auto;padding:14px}
h1{font-size:1.45rem;margin:.2em 0}h2{font-size:1.2rem;margin:1.6em 0 .5em;padding-bottom:.25em;border-bottom:1px solid var(--bd)}
h3{font-size:1.05rem;margin:1.2em 0 .4em}h4{font-size:.95rem;margin:1em 0 .3em;color:var(--mut)}
.banner{padding:12px 14px;border-radius:8px;font-weight:600;margin:10px 0;border:1px solid var(--bd);background:var(--kartu)}
.banner.ok{border-color:var(--ok);color:var(--ok)}.banner.gagal{border-color:var(--gagal);color:var(--gagal)}
.banner.jalan{border-color:var(--jalan);color:var(--jalan)}
.tbl{overflow-x:auto;margin:.5em 0}table{border-collapse:collapse;width:100%;font-size:.9rem}
th,td{border:1px solid var(--bd);padding:5px 8px;text-align:left;vertical-align:top}th{background:var(--kartu)}
td.ok{color:var(--ok);font-weight:600}td.gagal{color:var(--gagal);font-weight:600}td.jalan{color:var(--jalan)}td.batal,td.lewat{color:var(--batal)}
pre{background:var(--kode);border:1px solid var(--bd);border-radius:6px;padding:8px 0;overflow-x:auto;font:12.5px/1.45 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;margin:.5em 0}
pre span{display:block;white-space:pre;padding:0 10px}
pre span::before{content:attr(data-n);display:inline-block;min-width:4.2em;margin-right:.8em;color:var(--mut);text-align:right;user-select:none}
pre span.err{background:var(--err);font-weight:600}pre span.warn{background:var(--warn)}
details{border:1px solid var(--bd);border-radius:8px;margin:.7em 0;background:var(--bg)}
details>summary{cursor:pointer;padding:9px 12px;font-weight:600;background:var(--kartu);border-radius:8px;list-style-position:inside}
details[open]>summary{border-bottom:1px solid var(--bd);border-radius:8px 8px 0 0}details>.isi{padding:4px 12px 10px}
.mut{color:var(--mut);font-size:.9rem}.saran{border-left:4px solid var(--jalan);padding:4px 10px;margin:.4em 0;background:var(--kartu)}
code{background:var(--kartu);padding:1px 5px;border-radius:4px;font-size:.9em}
"""


class Dok:
    def __init__(self, judul):
        self.judul = judul
        self.md, self.html, self._buka = [], [], 0

    # -- teks -----------------------------------------------------------
    def h(self, n, teks):
        self.md.append(f"\n{'#' * n} {teks}\n")
        self.html.append(f"<h{n}>{html.escape(teks)}</h{n}>")

    def p(self, teks, kelas=""):
        self.md.append(f"{teks}\n")
        self.html.append(f'<p class="{kelas}">{html.escape(teks)}</p>')

    def banner(self, teks, kelas):
        self.md.append(f"\n> **{teks}**\n")
        self.html.append(f'<div class="banner {kelas}">{html.escape(teks)}</div>')

    def saran(self, teks):
        self.md.append(f"> 🛠 {teks}\n")
        self.html.append(f'<div class="saran">🛠 {html.escape(teks)}</div>')

    def tabel(self, kepala, baris):
        """baris: list of list; sel boleh (teks, kelas)."""
        def t(s):
            return s[0] if isinstance(s, tuple) else str(s)
        self.md.append("\n| " + " | ".join(kepala) + " |\n|" + "---|" * len(kepala))
        for r in baris:
            self.md.append("| " + " | ".join(t(s).replace("|", "\\|").replace("\n", " ") for s in r) + " |")
        self.md.append("")
        h = ['<div class="tbl"><table><tr>' + "".join(f"<th>{html.escape(k)}</th>" for k in kepala) + "</tr>"]
        for r in baris:
            h.append("<tr>" + "".join(
                f'<td class="{s[1]}">{html.escape(s[0])}</td>' if isinstance(s, tuple) else f"<td>{html.escape(str(s))}</td>"
                for s in r) + "</tr>")
        h.append("</table></div>")
        self.html.append("".join(h))

    def kode(self, baris):
        """baris: list of (nomor, teks, penanda) — penanda 'err'/'warn'/''."""
        self.md.append("\n````text")
        for n, teks, f in baris:
            tanda = "!!" if f == "err" else ("??" if f == "warn" else "  ")
            self.md.append(f"{n:>6} {tanda} {teks}" if n else f"       {tanda} {teks}")
        self.md.append("````\n")
        self.html.append("<pre>" + "".join(
            f'<span class="{f}" data-n="{n if n else ""}">{html.escape(teks) or " "}</span>' for n, teks, f in baris) + "</pre>")

    def teks_mentah(self, teks, maks_baris=400):
        baris = teks.splitlines()
        if len(baris) > maks_baris:
            baris = baris[:maks_baris] + [f"… {len(teks.splitlines()) - maks_baris} baris lagi, lihat berkas mentah …"]
        self.kode([(i + 1, b[:MAKS_PANJANG_BARIS], "") for i, b in enumerate(baris)])

    def daftar(self, item):
        for i in item:
            self.md.append(f"- {i}")
        self.md.append("")
        self.html.append("<ul>" + "".join(f"<li>{html.escape(i)}</li>" for i in item) + "</ul>")

    # -- lipat ----------------------------------------------------------
    def buka(self, ringkas, terbuka=False):
        self.md.append(f"\n### {ringkas}\n")
        self.html.append(f'<details{" open" if terbuka else ""}><summary>{html.escape(ringkas)}</summary><div class="isi">')

    def tutup(self):
        self.html.append("</div></details>")

    # -- keluaran -------------------------------------------------------
    def tulis(self, folder, nama="LAPORAN"):
        folder = Path(folder)
        folder.mkdir(parents=True, exist_ok=True)
        (folder / f"{nama}.md").write_text(f"# {self.judul}\n" + "\n".join(self.md) + "\n", encoding="utf-8")
        (folder / f"{nama}.html").write_text(
            '<!doctype html><html lang="id"><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width,initial-scale=1">'
            f"<title>{html.escape(self.judul)}</title><style>{CSS}</style></head><body><main>"
            f"<h1>{html.escape(self.judul)}</h1>" + "\n".join(self.html) + "</main></body></html>", encoding="utf-8")


# ----------------------------------------------------------------------------
# Model data satu job
# ----------------------------------------------------------------------------
class Job:
    def __init__(self, nama):
        self.nama = nama
        self.status = "unknown"
        self.durasi = None
        self.url = ""
        self.langkah = []      # {nama, status, detik, rc?}
        self.baris = []        # baris log mentah (sumber analisis)
        self.resmi = False     # True bila baris berasal dari log resmi GitHub
        self.sumber = ""       # keterangan asal log
        self.pendukung = {}    # judul -> teks (diag, drive, ...)
        self.berkas = []       # daftar berkas mentah milik job
        self.a = None          # hasil analisis()

    @property
    def gagal(self):
        return self.status in ("failure", "timed_out", "gagal")


def muat_artifact(folder):
    """Baca isi satu folder artifact log-<slug> (hasil catat.sh + diag.sh + fetch-server.py)."""
    folder = Path(folder)
    j = Job(folder.name[4:] if folder.name.startswith("log-") else folder.name)
    j.langkah = [{"nama": l["nama"], "status": l["status"], "detik": l["detik"], "rc": l["rc"]} for l in tsv(folder / "langkah.tsv")]
    potongan = []
    for log in sorted(folder.glob("*.log")):
        potongan += [f"===== BERKAS: {log.name} ====="] + baca(log).splitlines()
    j.baris, j.sumber = potongan, "log mentah per langkah (catat.sh)"
    for f in sorted(folder.glob("diag-*.txt")) + sorted(folder.glob("drive-*.txt")):
        j.pendukung[f.name] = baca(f)
    j.berkas = sorted(str(p.relative_to(folder)) for p in folder.rglob("*") if p.is_file())
    if j.langkah:
        j.status = "failure" if any(l["status"] == "gagal" for l in j.langkah) else "success"
    return j


# ----------------------------------------------------------------------------
# Bagian laporan per job
# ----------------------------------------------------------------------------
def tulis_job(dok, j, terbuka):
    ikon, label, _ = st(j.status)
    j.a = j.a or analisis(j.baris, j.resmi)
    a = j.a
    dok.buka(f"{ikon} {j.nama} — {label}" + (f" ({durasi(j.durasi)})" if j.durasi is not None else ""), terbuka)
    if j.url:
        dok.p(f"Halaman job: {j.url}", "mut")
    dok.p(f"Sumber log: {j.sumber or '(tidak tersedia)'} · {len(a['baris'])} baris · {a['n_error']} baris error · {a['n_warn']} peringatan.", "mut")

    if j.langkah:
        dok.h(4, "Langkah")
        dok.tabel(["#", "Langkah", "Status", "Durasi"],
                  [[str(i), l["nama"], (f"{st(l['status'])[0]} {st(l['status'])[1]}", st(l["status"])[2]), durasi(l.get("detik"))]
                   for i, l in enumerate(j.langkah, 1)])
    if a["daftar"]:
        dok.h(4, f"Daftar ringkas error ({min(len(a['daftar']), MAKS_DAFTAR_ERROR)} dari {len(a['daftar'])} baris)")
        dok.p("Dibaca dari atas ke bawah: error PERTAMA biasanya akar masalah, sisanya akibat.", "mut")
        dok.daftar([f"L{n}: {t[:300]}" for n, t in a["daftar"][:MAKS_DAFTAR_ERROR]])
    if a["blok"]:
        n = len(a["blok"])
        tampil = a["blok"] if n <= MAKS_BLOK else a["blok"][:MAKS_BLOK - 4] + a["blok"][-4:]
        dok.h(4, f"Blok error dengan konteks ({len(tampil)} dari {n})")
        dok.p("Baris merah (di Markdown: tanda !!) = error; kuning (??) = peringatan; angka = nomor baris di log mentah.", "mut")
        for i, b in enumerate(tampil, 1):
            dok.p(f"Blok {i}", "mut")
            dok.kode(b)
        if n > MAKS_BLOK:
            dok.p(f"{n - MAKS_BLOK} blok di bagian tengah tidak ditampilkan; semuanya ada di log mentah.", "mut")
    elif j.gagal:
        dok.p("Tidak ada pola error yang dikenali pada log ini; lihat ekor log di bawah.", "mut")
    if j.gagal or not a["blok"]:
        dok.h(4, f"{EKOR} baris terakhir log")
        ekor = a["baris"][-EKOR:]
        awal = len(a["baris"]) - len(ekor)
        dok.kode([(awal + k + 1, b, "") for k, b in enumerate(ekor)])
    for judul, teks in j.pendukung.items():
        dok.h(4, f"Berkas pendukung: {judul}")
        dok.teks_mentah(teks)
    if j.berkas:
        dok.h(4, "Berkas mentah milik job ini")
        dok.daftar(j.berkas[:80])
    dok.tutup()


def tulis_diagnosis(dok, jobs):
    gagal = [j for j in jobs if j.gagal]
    per_job = {}
    for j in gagal:
        j.a = j.a or analisis(j.baris, j.resmi)
        per_job[j.nama] = j.a["efektif"]
    dg = diagnosa(per_job)
    dok.h(2, "Dugaan penyebab dan saran")
    if not dg:
        dok.p("Tidak ada pola diagnosis yang cocok." if gagal else "Tidak ada job yang gagal.")
        return dg
    for i, d in enumerate(dg, 1):
        dok.h(3, f"{i}. {d['judul']}")
        dok.p(d["pen"])
        dok.saran(d["saran"])
        dok.p("Bukti: " + "; ".join(f"[{n}] {b[:200]}" for n, b in d["bukti"][:4]), "mut")
    return dg


def ringkas_untuk_summary(jobs, dg):
    """Teks Markdown pendek untuk halaman ringkasan run (GITHUB_STEP_SUMMARY)."""
    out = ["## 📋 Ringkasan log", "", "| Job | Status |", "|---|---|"]
    out += [f"| {j.nama} | {st(j.status)[0]} {st(j.status)[1]} |" for j in jobs]
    for d in dg[:5]:
        out += ["", f"**{d['judul']}** — {d['saran']}"]
    for j in [j for j in jobs if j.gagal][:6]:
        a = j.a or analisis(j.baris, j.resmi)
        if a["daftar"]:
            out += ["", f"<details><summary>Error pertama di <b>{html.escape(j.nama)}</b></summary>", "", "```text"]
            out += [f"L{n}: {t[:240]}" for n, t in a["daftar"][:12]] + ["```", "</details>"]
    return "\n".join(out) + "\n"


def tambah_summary(teks):
    p = os.environ.get("GITHUB_STEP_SUMMARY")
    if p:
        try:
            with open(p, "a", encoding="utf-8") as f:
                f.write(teks[:900_000])  # batas GitHub 1 MiB per langkah
        except OSError:
            pass


def konteks_run():
    e = os.environ.get
    repo, run = e("GITHUB_REPOSITORY", ""), e("GITHUB_RUN_ID", "")
    return {"Workflow": e("GITHUB_WORKFLOW", "-"), "Repo": repo or "-", "Run": f"#{e('GITHUB_RUN_NUMBER', '-')} (id {run or '-'}, percobaan ke-{e('GITHUB_RUN_ATTEMPT', '1')})",
            "Commit": (e("GITHUB_SHA", "-") or "-")[:10], "Cabang": e("GITHUB_REF_NAME", "-"), "Pemicu": f"{e('GITHUB_EVENT_NAME', '-')} oleh {e('GITHUB_ACTOR', '-')}",
            "Halaman run": f"https://github.com/{repo}/actions/runs/{run}" if repo and run else "-",
            "Laporan dibuat": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")}


def satu_baris_konteks():
    k = konteks_run()
    return f"{k['Workflow']} · run {k['Run'].split(' ')[0]} · commit {k['Commit']} · {k['Pemicu']} · {k['Laporan dibuat']}"


def tulis_info(dok):
    """Metadata + petunjuk baca ditaruh PALING BAWAH supaya layar HP pertama langsung berisi vonis dan penyebab."""
    dok.h(2, "Informasi run")
    dok.tabel(["Keterangan", "Nilai"], [[k, v] for k, v in konteks_run().items()])
    dok.h(2, "Cara membaca laporan ini")
    dok.daftar(["Mulai dari 'Dugaan penyebab dan saran', lalu buka job yang gagal (sudah terbuka otomatis).",
                "Di tiap job: 'Daftar ringkas error' = inti masalah; 'Blok error' = baris error beserta 25 baris sebelumnya.",
                "Log mentah utuh ada di folder mentah/ (resmi/ = log GitHub apa adanya; log-<job>/ = log per langkah, "
                "config.log, CMakeError.log, diagnostik, isi folder Drive)."])


# ----------------------------------------------------------------------------
# MODE job
# ----------------------------------------------------------------------------
def mode_job(a):
    d = Path(a.dir)
    j = muat_artifact(d)
    j.nama, j.status = a.nama, (a.status or j.status)
    dok = Dok(f"Laporan job: {a.nama}")
    ikon, label, kelas = st(j.status)
    dok.banner(f"{ikon} Job '{a.nama}' {label}", kelas)
    dok.p(satu_baris_konteks(), "mut")
    dg = tulis_diagnosis(dok, [j])
    dok.h(2, "Rincian")
    tulis_job(dok, j, True)
    tulis_info(dok)
    dok.tulis(d, "LAPORAN-JOB")
    if j.gagal:  # tampilkan ringkasan di halaman run hanya bila gagal
        tambah_summary(ringkas_untuk_summary([j], dg) + f"\n> Unduh artifact **log-{slug(a.nama)}** untuk log mentah lengkap + LAPORAN-JOB.html\n")
    print(f"LAPORAN-JOB ditulis di {d} ({j.status})")


# ----------------------------------------------------------------------------
# MODE gabung
# ----------------------------------------------------------------------------
def gh(path, tulis_ke=None):
    """Panggil `gh api`; kembalikan teks atau None bila gagal (tidak melempar)."""
    try:
        r = subprocess.run(["gh", "api", path], capture_output=True, text=True, timeout=240)
    except (OSError, subprocess.TimeoutExpired) as e:
        return None, f"{type(e).__name__}: {e}"
    if r.returncode != 0 and "--allow-escape-sequences" in r.stderr:   # gh baru menolak log berwarna
        r = subprocess.run(["gh", "api", "--allow-escape-sequences", path], capture_output=True, text=True, timeout=240)
    if r.returncode != 0:
        return None, (r.stderr or r.stdout).strip()[:500]
    return r.stdout, ""


def ambil_job_resmi(catatan, keluar_resmi):
    """Ambil daftar job + LOG RESMI GitHub tiap job selesai lewat API. Gagal = lanjut tanpa."""
    repo, run, att = os.environ.get("GITHUB_REPOSITORY"), os.environ.get("GITHUB_RUN_ID"), os.environ.get("GITHUB_RUN_ATTEMPT", "1")
    if not (repo and run) or not shutil.which("gh") or not os.environ.get("GH_TOKEN"):
        catatan.append("Log resmi GitHub tidak diambil (gh/GH_TOKEN/GITHUB_RUN_ID tidak tersedia). Laporan memakai log per langkah dari artifact.")
        return {}
    jobs, hal = [], 1
    while True:
        teks, err = gh(f"repos/{repo}/actions/runs/{run}/attempts/{att}/jobs?per_page=100&page={hal}")
        if teks is None:
            catatan.append(f"Gagal membaca daftar job via API: {err}")
            return {}
        try:
            batch = json.loads(teks).get("jobs", [])
        except json.JSONDecodeError:
            catatan.append("Balasan API daftar job bukan JSON.")
            return {}
        jobs += batch
        if len(batch) < 100:
            break
        hal += 1
    keluar_resmi.mkdir(parents=True, exist_ok=True)
    (keluar_resmi / "jobs.json").write_text(json.dumps(jobs, indent=2, ensure_ascii=False), encoding="utf-8")
    hasil = {}
    ini = os.environ.get("GITHUB_JOB", "")  # id job yang sedang menjalankan laporan ini (nama = id bila tanpa `name:`)
    for jb in jobs:
        if jb.get("status") == "in_progress" and jb.get("name") == ini:
            continue  # job laporan itu sendiri: logless & selalu "berjalan", hanya membingungkan
        info = {"job": jb, "log": None}
        if jb.get("status") == "completed":  # job yang masih berjalan (termasuk job laporan ini) belum punya log
            teks, err = gh(f"repos/{repo}/actions/jobs/{jb['id']}/logs")
            if teks is None:
                catatan.append(f"Log resmi job '{jb['name']}' gagal diambil: {err}")
            else:
                f = keluar_resmi / f"{jb['id']}-{slug(jb['name'])}.log"
                f.write_text(teks, encoding="utf-8")
                info["log"] = f
        hasil[slug(jb["name"])] = info
    return hasil


def mode_gabung(a):
    masuk, keluar = Path(a.masukan), Path(a.keluar)
    mentah = keluar / "mentah"
    catatan = []
    jobs = {}

    # 1) artifact log-* hasil catat.sh / diag.sh
    if masuk.is_dir():
        # Bila hanya ADA SATU artifact log-*, download-artifact menaruh isinya langsung di folder ini
        if (masuk / "langkah.tsv").is_file():
            diag = sorted(masuk.glob("diag-*.txt"))
            daftar = [(masuk, "log-" + (diag[0].stem[5:] if diag else "job"))]
        else:
            daftar = [(d, d.name) for d in sorted(masuk.iterdir()) if d.is_dir()]
        for d, nama in daftar:
            j = muat_artifact(d)
            j.nama = nama[4:] if nama.startswith("log-") else nama
            jobs[slug(j.nama)] = j
            shutil.copytree(d, mentah / nama, dirs_exist_ok=True)
    else:
        catatan.append(f"Folder artifact '{masuk}' tidak ada: tidak ada log per langkah yang bisa digabung.")

    # 2) log resmi GitHub (superset: termasuk langkah checkout/cache/upload yang tidak dibungkus catat.sh)
    resmi = ambil_job_resmi(catatan, mentah / "resmi")
    for kunci, info in resmi.items():
        jb = info["job"]
        asli = slug(jb["name"].split(" / ")[-1])   # job dari workflow 3 bernama "apk / apk"
        if kunci not in jobs and asli in jobs and not jobs[asli].url:
            jobs[kunci] = jobs.pop(asli)
        j = jobs.get(kunci) or jobs.setdefault(kunci, Job(jb["name"]))
        j.nama, j.url = jb["name"], jb.get("html_url", "")
        j.status = jb.get("conclusion") or jb.get("status") or "unknown"
        s, e = waktu(jb.get("started_at")), waktu(jb.get("completed_at"))
        j.durasi = (e - s).total_seconds() if s and e else None
        j.langkah = []
        for sp in jb.get("steps", []):
            ss, se = waktu(sp.get("started_at")), waktu(sp.get("completed_at"))
            j.langkah.append({"nama": sp["name"], "status": sp.get("conclusion") or sp.get("status") or "unknown",
                              "detik": (se - ss).total_seconds() if ss and se else None})
        if info["log"]:
            j.baris, j.resmi, j.sumber = baca(info["log"]).splitlines(), True, "log RESMI GitHub (lengkap, termasuk langkah checkout/cache/upload)"
    if not jobs:
        catatan.append("Tidak ada data job sama sekali.")

    # 3) susun dokumen
    urut = sorted(jobs.values(), key=lambda j: (not j.gagal, j.nama))
    gagal = [j for j in urut if j.gagal]
    dok = Dok(a.judul or "Laporan log lengkap")
    if gagal:
        dok.banner(f"❌ GAGAL — {len(gagal)} dari {len(urut)} job gagal: " + ", ".join(j.nama for j in gagal), "gagal")
    elif any(j.status in ("in_progress", "queued", "unknown") for j in urut):
        dok.banner("⏳ Ada job yang belum selesai saat laporan dibuat", "jalan")
    else:
        dok.banner("✅ Semua job berhasil", "ok")
    dok.p(satu_baris_konteks(), "mut")  # metadata lengkap ada di bagian paling bawah

    dok.h(2, "Ringkasan semua job")
    dok.tabel(["Job", "Status", "Durasi", "Langkah gagal"],
              [[j.nama, (f"{st(j.status)[0]} {st(j.status)[1]}", st(j.status)[2]), durasi(j.durasi),
                ", ".join(l["nama"] for l in j.langkah if st(l["status"])[2] == "gagal") or "-"] for j in urut])
    dg = tulis_diagnosis(dok, urut)

    dok.h(2, "Rincian per job")
    for j in urut:
        tulis_job(dok, j, terbuka=j.gagal)

    tulis_info(dok)
    if catatan:
        dok.h(2, "Catatan pembuatan laporan")
        dok.daftar(catatan + ["Log resmi job 'laporan' ini sendiri tidak ikut karena masih berjalan saat laporan disusun."])
    dok.tulis(keluar)
    tambah_summary(ringkas_untuk_summary(urut, dg) + "\n> Unduh artifact **LAPORAN-LOG-LENGKAP** → buka `LAPORAN.html` di browser.\n")
    print(f"LAPORAN ditulis di {keluar}: {len(urut)} job, {len(gagal)} gagal")


# ----------------------------------------------------------------------------
def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="mode", required=True)
    pj = sub.add_parser("job")
    pj.add_argument("--nama", required=True)
    pj.add_argument("--status", default="")
    pj.add_argument("--dir", default="laporan-log")
    pg = sub.add_parser("gabung")
    pg.add_argument("--masukan", default="laporan-log/artefak")
    pg.add_argument("--keluar", default="LAPORAN-AKHIR")
    pg.add_argument("--judul", default="")
    a = ap.parse_args()
    try:
        (mode_job if a.mode == "job" else mode_gabung)(a)
    except Exception:  # noqa: BLE001 — pencatat log TIDAK boleh menggagalkan job
        print("::warning::Penyusun laporan gagal; log mentah tetap tersedia di artifact.", file=sys.stderr)
        traceback.print_exc()
    return 0


if __name__ == "__main__":
    sys.exit(main())
