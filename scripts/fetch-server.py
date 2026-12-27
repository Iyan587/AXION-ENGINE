#!/usr/bin/env python3
"""Unduh SATU arsip sumber server dari folder Google Drive (tidak mengunduh seluruh folder).

Pakai: fetch-server.py <awalan> <folder_tujuan>
Contoh awalan: php-src, mysql-server, httpd, phpmyadmin
Link: env DRIVE_LINKS (kolom workflow), kalau kosong memakai links-apk.txt.
Baris terakhir STDOUT = path file hasil unduhan (dibaca workflow dengan `tail -n1`).

v10 — PAKET BERSARANG:
  Folder Drive bisa hanya berisi SATU zip pembungkus (mis. "Yang Perlu di dikompilasi.zip" di dalam subfolder)
  yang di dalamnya ada php-src, mysql-server, httpd, phpmyadmin (sebagai folder ATAU arsip). Dulu hanya NAMA
  FILE di folder yang dicocokkan, sehingga semua job server gagal "Arsip berawalan ... tidak ada". Sekarang, bila
  tidak ada nama yang cocok, zip pembungkus diunduh, isinya dipindai, lalu komponen yang dicari diambil.

v9 — DIAGNOSTIK:
  SEMUA keterangan ditulis ke STDERR (stdout dipakai workflow untuk path file),
  dan salinan lengkapnya disimpan ke laporan-log/drive-<awalan>.txt + .json
  supaya ikut terunggah ke artifact log.

  Sebelumnya, ketika arsip tidak ketemu, pesan hanya "Arsip berawalan 'x' tidak ada
  di folder Drive" tanpa memberi tahu APA yang sebenarnya ada di folder, sehingga
  tidak bisa dibedakan antara: (a) nama file beda, (b) ekstensi tidak didukung,
  (c) file ada di subfolder/pintasan, (d) folder tidak terbaca. Sekarang semuanya dicetak.
"""
import difflib, json, os, re, shutil, sys, traceback, zipfile
from pathlib import Path

import gdown

ARCHIVES = (".zip", ".tar.gz", ".tgz", ".tar.xz", ".tar.bz2", ".tar.zst")
prefix, out = sys.argv[1].lower(), Path(sys.argv[2])

# Folder log (sama dengan yang dipakai catat.sh / diag.sh)
LOG_DIR = Path(os.environ.get("GITHUB_WORKSPACE", ".")) / "laporan-log"
LOG_DIR.mkdir(parents=True, exist_ok=True)
TXT = LOG_DIR / f"drive-{prefix}.txt"
JSN = LOG_DIR / f"drive-{prefix}.json"

# Semua pesan lewat fungsi ini: tampil di log Actions (stderr) DAN masuk berkas laporan.
_baris = []


def say(msg=""):
    print(msg, file=sys.stderr, flush=True)
    _baris.append(str(msg))


def simpan(data):
    """Tulis laporan Drive ke berkas (dipanggil juga saat gagal)."""
    try:
        TXT.write_text("\n".join(_baris) + "\n", encoding="utf-8")
        JSN.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")
    except OSError as e:  # laporan tidak boleh menggagalkan unduhan
        print(f"::warning::Gagal menulis laporan Drive: {e}", file=sys.stderr)


def gagal(data, pesan):
    simpan(data)
    sys.exit(f"::error::{pesan}")


def ukuran(n):
    return f"{n / 1048576:.1f} MB"


data = {"awalan": prefix, "gdown": getattr(gdown, "__version__", "?"), "folder": [], "file": [], "terpilih": None}
say(f"== Unduh sumber '{prefix}' dari Google Drive (gdown {data['gdown']})")
say(f"   Ekstensi arsip yang dikenali: {', '.join(ARCHIVES)}")

text = os.environ.get("DRIVE_LINKS", "")
sumber = "input workflow (google_drive_links)"
if not text.strip() and Path("links-apk.txt").is_file():
    text = "\n".join(l for l in Path("links-apk.txt").read_text().splitlines() if not l.strip().startswith("#"))
    sumber = "berkas links-apk.txt"
folders = re.findall(r"/folders/([\w-]+)", text)
say(f"   Sumber link : {sumber}")
say(f"   ID folder   : {', '.join(folders) if folders else '(tidak ada)'}")
data["folder"] = folders
berkas_langsung = [] if not text.strip() else re.findall(r"drive\.google\.com/\S*?(?:file/d/|[?&]id=)([\w-]+)", text)
if not folders and not berkas_langsung:
    gagal(data, "Tidak ada link Google Drive (file atau folder). Isi kolom link_drive.")


def cari_di_paket(data, out):
    """Cari komponen `prefix` DI DALAM zip pembungkus di folder Drive.

    Mengembalikan (path_arsip, nama_asal) atau None. Dua bentuk isi yang dikenali:
      (a) arsip di dalam zip  : entri berawalan `prefix` berekstensi ARCHIVES -> diekstrak apa adanya
      (b) folder di dalam zip : direktori terdangkal berawalan `prefix` -> dikemas ulang jadi <nama>.zip
    """
    zips = [d for d in data["file"] if d["nama"].lower().endswith(".zip") and not d["cocok"]]
    # zip yang namanya mengandung 'komponen'/'kompil' diperiksa duluan; batasi supaya tidak mengunduh banyak
    zips.sort(key=lambda d: (not re.search(r"komponen|kompil|server|source|sumber", d["nama"].lower()), d["nama"]))
    zips = zips[:4]
    data["paket"] = []
    if not zips:
        say("   (tidak ada zip pembungkus di folder untuk dipindai)")
        return None
    tmp = out / "_paket"
    tmp.mkdir(parents=True, exist_ok=True)
    for d in zips:
        info = {"nama": d["nama"], "id": d["id"], "hasil": None}
        data["paket"].append(info)
        say(f"== Memindai zip pembungkus: {d['path']} (id {d['id']})")
        z = tmp / f"{len(data['paket'])}.zip"
        try:
            if d.get("lokal"):
                got = shutil.copy(d["lokal"], z)
            else:
                got = gdown.download(id=d["id"], output=str(z), quiet=True)
        except Exception as e:  # noqa: BLE001
            say(f"!! Unduh zip pembungkus gagal: {type(e).__name__}: {e}")
            info["hasil"] = f"unduh gagal: {type(e).__name__}"
            continue
        if not got or not z.is_file() or z.stat().st_size == 0:
            say("!! Unduh zip pembungkus kosong/gagal.")
            info["hasil"] = "unduh kosong"
            continue
        say(f"   Ukuran zip: {ukuran(z.stat().st_size)}")
        try:
            with zipfile.ZipFile(z) as zf:
                entri = [i for i in zf.infolist() if "__MACOSX" not in i.filename.split("/")]
                berkas = [i for i in entri if not i.filename.endswith("/")]
                info["isi"] = [i.filename for i in berkas[:200]]
                say(f"   Isi zip: {len(berkas)} berkas. Contoh entri teratas:")
                tampil = sorted({i.filename.split("/")[0] for i in entri})
                for t in tampil[:30]:
                    say(f"     - {t}")
                # (a) arsip di dalam zip
                arsip = sorted(
                    (i for i in berkas
                     if Path(i.filename).name.lower().startswith(prefix)
                     and Path(i.filename).name.lower().endswith(ARCHIVES)),
                    key=lambda i: (i.filename.count("/"), i.filename))
                if arsip:
                    i = arsip[0]
                    dest = out / Path(i.filename).name
                    say(f"   Ketemu arsip di dalam zip: {i.filename} -> {dest.name}")
                    with zf.open(i) as src, open(dest, "wb") as dst:
                        shutil.copyfileobj(src, dst, 1 << 20)
                    info["hasil"] = f"arsip: {i.filename}"
                    return dest, i.filename
                # (b) folder di dalam zip: kumpulkan semua direktori dari jalur berkas
                dirs = set()
                for i in berkas:
                    bagian = i.filename.split("/")[:-1]
                    for k in range(1, len(bagian) + 1):
                        dirs.add("/".join(bagian[:k]))
                cocok = sorted((x for x in dirs if Path(x).name.lower().startswith(prefix)),
                               key=lambda x: (x.count("/"), x))
                if cocok:
                    akar = cocok[0]
                    if len(cocok) > 1:
                        say(f"::warning::Ada {len(cocok)} folder berawalan '{prefix}' di zip: {', '.join(cocok[:5])}; dipakai: {akar}")
                    induk = akar.rsplit("/", 1)[0] + "/" if "/" in akar else ""
                    dest = out / f"{Path(akar).name}.zip"
                    n = 0
                    say(f"   Ketemu folder di dalam zip: {akar}/ -> dikemas ulang jadi {dest.name}")
                    with zipfile.ZipFile(dest, "w", zipfile.ZIP_STORED, allowZip64=True) as nz:
                        for i in berkas:
                            if i.filename.startswith(akar + "/"):
                                zi = zipfile.ZipInfo(i.filename[len(induk):], i.date_time)
                                zi.external_attr = i.external_attr   # pertahankan bit eksekusi & symlink (configure, buildconf)
                                zi.compress_type = zipfile.ZIP_STORED
                                with zf.open(i) as src, nz.open(zi, "w", force_zip64=True) as dst:
                                    shutil.copyfileobj(src, dst, 1 << 20)
                                n += 1
                    info["hasil"] = f"folder: {akar} ({n} berkas)"
                    if n == 0:
                        dest.unlink(missing_ok=True)
                        continue
                    return dest, akar
                info["hasil"] = "tidak ada yang cocok"
                say(f"   Tidak ada entri/folder berawalan '{prefix}' di zip ini.")
        except zipfile.BadZipFile as e:
            say(f"!! Zip pembungkus rusak/bukan zip valid: {e}")
            info["hasil"] = "zip rusak"
        finally:
            z.unlink(missing_ok=True)
    shutil.rmtree(tmp, ignore_errors=True)
    return None

# ---------------------------------------------------------------------------
# 1) Daftar isi folder (tanpa mengunduh)
# ---------------------------------------------------------------------------
found, seen = [], []
for fid in folders:
    url = f"https://drive.google.com/drive/folders/{fid}"
    try:
        files = gdown.download_folder(url, skip_download=True, quiet=True)
    except Exception as e:  # noqa: BLE001 — pesan gdown beragam, semuanya harus tercatat
        say(f"!! Gagal membaca folder {fid}: {type(e).__name__}: {e}")
        say(traceback.format_exc())
        hint = ("Folder lebih dari 50 file: pindahkan arsip yang dibutuhkan ke folder terpisah."
                if "50" in str(e) else
                "Pastikan akses folder = 'Siapa saja yang memiliki link' (Viewer) dan link benar.")
        data["galat"] = f"{type(e).__name__}: {e}"
        gagal(data, f"Gagal membaca folder Drive {fid} ({type(e).__name__}). {hint}")
    if files is None:  # gdown mengembalikan None bila gagal tanpa melempar galat (quiet=True)
        say(f"!! gdown mengembalikan None untuk folder {fid} (folder tidak terbaca / tidak publik).")
        data["galat"] = "gdown mengembalikan None"
        gagal(data, f"Folder Drive {fid} tidak terbaca. Cek akses 'Siapa saja yang memiliki link'.")
    say(f"   Folder {fid}: {len(files)} file terbaca")
    for f in files:
        name = Path(f.path).name
        low = name.lower()
        berawalan = low.startswith(prefix)
        berarsip = low.endswith(ARCHIVES)
        cocok = berawalan and berarsip
        if cocok:
            alasan = "COCOK"
            found.append((f.id, name))
        elif berawalan:
            alasan = "awalan cocok TAPI ekstensi tidak didukung"
        else:
            alasan = f"tidak berawalan '{prefix}'"
        seen.append(f.path)
        data["file"].append({"id": f.id, "path": f.path, "nama": name, "cocok": cocok, "alasan": alasan})

# link FILE: diunduh sekali untuk mengetahui nama aslinya
for n, fid in enumerate(berkas_langsung):
    d = out / f"_file{n}"
    d.mkdir(parents=True, exist_ok=True)
    try:
        hasil = gdown.download(id=fid, output=f"{d}/", quiet=True)
    except Exception as e:  # noqa: BLE001
        gagal(data, f"Unduhan file Drive gagal ({type(e).__name__}). Akses harus 'Siapa saja yang memiliki link'.")
    if not hasil or not Path(hasil).is_file():
        gagal(data, "File Drive tidak bisa diunduh. Akses harus 'Siapa saja yang memiliki link'.")
    name = Path(hasil).name
    cocok = name.lower().startswith(prefix) and name.lower().endswith(ARCHIVES)
    if cocok:
        found.append((fid, name))
    seen.append(name)
    data["file"].append({"id": fid, "path": name, "nama": name, "cocok": cocok,
                         "alasan": "COCOK" if cocok else "link file", "lokal": str(hasil)})

say("")
say(f"== Isi folder Drive ({len(seen)} file) — kolom 'status' menjelaskan kenapa dipilih / tidak")
for i, d in enumerate(data["file"], 1):
    say(f"  {i:>3}. {'[OK]' if d['cocok'] else '[--]'} {d['path']}    ({d['alasan']})")
say("")

# ---------------------------------------------------------------------------
# 2) Tidak ketemu: beri petunjuk yang bisa langsung ditindaklanjuti
# ---------------------------------------------------------------------------
terpilih_paket = None
if not found:
    say("== Tidak ada nama file yang cocok; mencari DI DALAM zip pembungkus ...")
    out.mkdir(parents=True, exist_ok=True)
    terpilih_paket = cari_di_paket(data, out)

if not found and not terpilih_paket:
    names = [d["nama"] for d in data["file"]]
    salah_ekstensi = [d["nama"] for d in data["file"] if d["alasan"].startswith("awalan cocok")]
    norm = lambda s: re.sub(r"[^a-z0-9]", "", s.lower())  # noqa: E731
    mirip = sorted(set(
        difflib.get_close_matches(prefix, [n.lower() for n in names], n=5, cutoff=0.4)
        + [n.lower() for n in names if norm(prefix) in norm(n)]
    ))
    asli = {n.lower(): n for n in names}
    say("== DIAGNOSIS: arsip tidak ditemukan")
    if not seen:
        say("  * Folder terbaca tapi KOSONG (0 file): akses folder kemungkinan bukan 'Siapa saja yang memiliki link',")
        say("    atau isinya berupa pintasan (shortcut) yang tidak bisa dibaca gdown.")
    if salah_ekstensi:
        say(f"  * Ada berkas berawalan '{prefix}' tetapi ekstensinya tidak didukung: {', '.join(salah_ekstensi)}")
        say(f"    Ubah jadi salah satu dari: {', '.join(ARCHIVES)}")
    if mirip:
        say(f"  * Nama yang MIRIP '{prefix}': {', '.join(asli.get(m, m) for m in mirip)}")
        say(f"    Ganti nama file di Drive agar diawali persis '{prefix}', mis. '{prefix}.zip'.")
    if seen and not salah_ekstensi and not mirip:
        say(f"  * Tidak ada nama yang mirip '{prefix}'. Periksa apakah arsipnya sudah diunggah ke folder ini,")
        say("    dan apakah ada di SUBFOLDER yang tidak terbaca (gdown hanya membaca folder yang dibagikan).")
    if data.get("paket"):
        say("  * Zip pembungkus yang sudah dipindai: " + "; ".join(f"{p['nama']} -> {p['hasil']}" for p in data["paket"]))
    say(f"  * Laporan lengkap: {TXT}")
    gagal(data, f"Arsip berawalan '{prefix}' tidak ada di folder Drive maupun di dalam zip pembungkusnya. Cek link dan nama file.")

if len(found) > 1:
    say(f"::warning::Ada {len(found)} arsip '{prefix}' ({', '.join(n for _, n in found)}), dipakai: {found[0][1]}")

# ---------------------------------------------------------------------------
# 3) Unduh arsip terpilih
# ---------------------------------------------------------------------------
if terpilih_paket:
    dest, name = terpilih_paket
    shutil.rmtree(out / "_paket", ignore_errors=True)
    data["terpilih"] = {"id": None, "nama": dest.name, "dari_paket": name}
    if not dest.is_file() or dest.stat().st_size == 0:
        gagal(data, f"Komponen '{name}' dari zip pembungkus kosong/gagal diekstrak.")
else:
    fid, name = found[0]
    data["terpilih"] = {"id": fid, "nama": name}
    out.mkdir(parents=True, exist_ok=True)
    dest = out / name
    say(f"== Mengunduh: {name} (id {fid})")
    lokal = next((d["lokal"] for d in data["file"] if d["id"] == fid and d.get("lokal")), None)
    try:
        hasil = shutil.move(lokal, dest) if lokal else gdown.download(id=fid, output=str(dest), quiet=True)
    except Exception as e:  # noqa: BLE001
        say(f"!! Unduhan gagal: {type(e).__name__}: {e}")
        say(traceback.format_exc())
        data["galat"] = f"{type(e).__name__}: {e}"
        gagal(data, f"Unduhan '{name}' gagal ({type(e).__name__}). Jika pesannya 'Too many users have viewed or downloaded', "
                    "kuota Drive habis: tunggu beberapa jam atau salin file ke Drive sendiri.")
    if not hasil or not dest.is_file() or dest.stat().st_size == 0:
        # Dulu kondisi ini baru ketahuan oleh `test -s` di workflow tanpa pesan apa pun.
        gagal(data, f"Unduhan '{name}' kosong/gagal (gdown tidak mengembalikan berkas). Cek akses file dan kuota Drive.")

data["terpilih"]["ukuran_byte"] = dest.stat().st_size
say(f"   Selesai: {dest} ({ukuran(dest.stat().st_size)})")
simpan(data)
print(dest)  # satu-satunya keluaran STDOUT: dibaca workflow dengan `tail -n1`
