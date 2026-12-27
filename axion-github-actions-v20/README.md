# AXION Engine + Server lokal HP

Upload semua isi folder ini (termasuk `.github`) ke satu repo GitHub **privat**.

Ada tiga workflow di tab **Actions**:

| Workflow | File | Tugas |
|---|---|---|
| **1. Buat APK AXION** | `build-apk.yml` | Mengambil libphp dari Release, membuat plugin, mengekspor `AXION.apk` |
| **2. Kompilasi Komponen (PHP + Gabungan)** | `komponen.yml` | Membangun `libphp.so` 4 ABI, mengompilasi server dari Drive, lalu membuat paket server. Tidak membuat APK |

**Paling mudah:** jalankan **3. APK dari Link Drive** (`otomatis.yml`), tempel link Drive sumber APK, selesai. libphp dibuat otomatis bila belum ada.

**Urutan manual pertama kali:** jalankan nomor 2 sampai job `terbit` hijau, baru nomor 1. Setelah itu nomor 2 hanya perlu dijalankan kalau komponennya mau diperbarui.

Nomor 1 juga jalan otomatis saat ada push ke `axion_engine/` atau `plugin/`. Sumber APK bisa diambil dari Drive lewat kolom `google_drive_links` atau file `links-apk.txt` (file dari Drive menimpa isi repo).

Workflow nomor 2 mengunduh `php-src*.zip`, `mysql-server*.zip`, `httpd*.zip`, dan `phpmyadmin*.zip` dari folder Drive (akses: "Siapa saja yang memiliki link"), mengompilasinya untuk arm64, lalu menerbitkannya ke Release `komponen-*`. Komponen yang arsipnya tidak berubah dilewati. Kalau MySQL kehabisan waktu, jalankan lagi: cache kompilasi dipakai ulang.

Arsip sumber boleh berada langsung di folder Drive (`php-src*.zip`, dst.) **atau** di dalam satu zip pembungkus (mis. `Yang Perlu di dikompilasi.zip`) sebagai folder/arsip berawalan nama itu; zip pembungkus dipindai otomatis (v10).

`commandlinetools` dan `ndk-master.zip` tidak dipakai: runner GitHub sudah punya Android SDK dan NDK.

`libphp.so` di APK tidak punya `checkdnsrr`, `getmxrr`, dan `dns_get_record`.

## Alur kerja 4: APK + Kunci dari Link Drive (v19)

Untuk membuat APK tanpa mengisi Secrets. Di tab **Actions** pilih **4. APK + Kunci dari Link Drive**, tempel link file zip cadangan kunci (atau folder yang berisi zip itu) di `link_kunci`, lalu jalankan.

Selama zip kunci dibagikan "Siapa saja yang memiliki link", siapa pun yang punya link bisa mengambil kunci beserta sandinya. Setelah run selesai, ubah aksesnya kembali ke **Dibatasi**.

## Tanda tangan APK (v14)

`AXION.apk` diekspor sebagai **release** dan ditandatangani dengan kunci dari GitHub Secrets:
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`.
Isi sekali dari Termux: `bash scripts/pasang-kunci.sh <zip-cadangan-kunci> pemilik/repo`.
Jangan pernah menaruh berkas `.jks` atau `keystore.properties` di repo maupun folder Drive.
APK lama (tanda tangan debug) harus dihapus dari HP sebelum memasang yang baru.

## Di mana hasilnya (v13)

| Hasil | Tempat |
|---|---|
| Paket server + `libphp-*.so` | Cabang `hasil-kompilasi`, diganti total setiap ada hasil baru |
| `AXION.apk` | Artifact (14 hari). Bila unggahan gagal: cabang `hasil-apk` |

File di atas 90 MiB dipecah menjadi `*.part-*`; cara menggabungkannya ada di `BACA.md` pada cabang itu.

## Perubahan v15

| Masalah | Perbaikan |
|---|---|
| `install.sh` gagal: `Unable to locate package diversion` | `build-server.sh` membuang baris `diversion` dari `dpkg -S`; `install.sh` juga membersihkannya untuk paket lama |
| Login phpMyAdmin butuh `sodium`, PHP server tidak punya | PHP dibangun dengan `--with-sodium`; untuk paket lama `install.sh` memakai login otomatis |

Menjalankan workflow 2 setelah v15 membangun ulang semua komponen, termasuk MySQL.

## Perubahan v12

Memperbaiki `Can't find 'action.yml' ... .github/actions/simpan-log` (folder itu tidak ada di repo). Workflow tidak lagi memakai action lokal; yang dibutuhkan hanya `.github/workflows/` dan `scripts/`.

## Perubahan v11: tidak berhenti di error pertama + arsip siap unduh

| Yang berubah | Rinciannya |
|---|---|
| Build libphp (`build-php-android.sh`) | `make -k` + ringkasan SEMUA baris error di akhir log; kegagalan patch hanya dicatat (`::error::`), skrip jalan terus lalu gagal di akhir. `configure` yang gagal otomatis mencetak 120 baris terakhir `config.log` |
| Build server (`build-server.sh`) | `make -k` (php, httpd) dan `ninja -k 0` (mysql): semua target dicoba walau ada yang gagal |
| Job `terbit` | Tetap jalan walau sebagian ABI gagal; gagal dengan pesan "hanya N dari 4 ABI" (Release tidak diterbitkan agar ABI lama/baru tidak tercampur) |
| Workflow APK | Tiap tahap `continue-on-error`; `--import`, `--check-only`, dan ekspor dijalankan semuanya; langkah "Rekap hasil" membuat job merah di akhir. Laporan Gradle & log Godot ikut disimpan |
| Artifact | Tiap job: `log-<job>` (folder log mentah) **dan** `ARSIP-<job>-percobaanN.tar.gz` (satu berkas, tanpa zip ganda). Job `laporan`: `LAPORAN-LOG-LENGKAP` + `SEMUA-LOG-runN-percobaanN.tar.gz` |
| `berkas-error/` di dalam arsip | Salinan berkas `.c/.h` yang disebut di baris error (versi setelah patch), mis. `php-src/ext/standard/php_fopen_wrapper.c` |

Yang cukup diunduh: **`SEMUA-LOG-run…tar.gz`** (semua job sekaligus) atau `ARSIP-<job>-…tar.gz` (satu job).
Isinya log mentah per langkah (`NN-*.log`), `diag-*.txt`, `berkas-build/` (config.log dll.), `berkas-error/`, dan laporan HTML.

Catatan: langkah yang tidak mungkin dilanjutkan tetap berhenti di tempatnya (mis. `configure` gagal, atau unduhan sumber dari Drive gagal), tetapi log job itu tetap dikumpulkan dan job lain tidak ikut terhenti.

## Perubahan v10 (perbaikan error run 16 Des 2026)

| Error di log | Penyebab | Perbaikan |
|---|---|---|
| `build (4 ABI)`: `call to undeclared function 'getdtablesize'` di `php_fopen_wrapper.c:321` | Header bionic NDK 30 (API 24) tidak mendeklarasikan `getdtablesize`; clang menolak deklarasi implisit | `scripts/build-php-android.sh` Perbaikan 3: diganti `sysconf(_SC_OPEN_MAX)`, dengan pengecekan otomatis bila patch tidak kena |
| `server php/mysql/phpmyadmin/httpd`: `Arsip berawalan '...' tidak ada di folder Drive` | Folder Drive hanya berisi satu zip pembungkus di subfolder; pencocokan hanya melihat nama file di folder | `scripts/fetch-server.py` memindai isi zip pembungkus (folder atau arsip di dalamnya) |
| (ditemukan saat memeriksa) nilai bawaan `google_drive_links` di `komponen.yml` | Berisi folder sumber APK, bukan folder komponen server | Diganti ke folder komponen yang dipakai di run itu |
| `paket`: "Release tidak ada" | Bukan bug: akibat job di atas gagal sehingga Release belum terbit | Hilang sendiri setelah `terbit` dan `server` berhasil |

## Log error lengkap (v9)

Setiap run kini menghasilkan artifact log yang bisa diunduh (halaman run → bagian **Artifacts** di paling bawah):

| Artifact | Isi | Kapan siap |
|---|---|---|
| **`LAPORAN-LOG-LENGKAP`** | `LAPORAN.html` (buka di browser HP, paling mudah dibaca), `LAPORAN.md`, folder `mentah/` | setelah SEMUA job selesai (job `laporan`) |
| `log-<job>` (mis. `log-server-php`) | `LAPORAN-JOB.html/.md` untuk job itu, log mentah per langkah (`NN-*.log`), `langkah.tsv`, `diag-*.txt` (RAM, disk, versi alat, jejak OOM), `drive-*.txt` (isi folder Drive), `berkas-build/` (`config.log`, `CMakeError.log`) | begitu job itu selesai, tanpa menunggu job lain |

Isi `LAPORAN.html`, urut dari yang terpenting: vonis → ringkasan semua job → **dugaan penyebab + saran** → rincian tiap job
(daftar ringkas error, blok error dengan 25 baris konteks, 60 baris terakhir, berkas pendukung). Job yang gagal terbuka otomatis.

Folder `mentah/`: `resmi/` = log resmi GitHub apa adanya (termasuk langkah checkout/cache/upload) + `jobs.json`;
`log-<job>/` = isi artifact tiap job. Di HP: unduh zip, ekstrak dengan aplikasi File, lalu buka `LAPORAN.html`.

Catatan: log resmi diambil lewat API (job `laporan` memakai `actions: read`). Bila gagal, laporan tetap dibuat dari artifact `log-*`
dan alasannya tertulis di bagian "Catatan pembuatan laporan". Semua langkah pencatat log `continue-on-error`: tidak akan menggagalkan job.

Cara kerja: `scripts/catat.sh` (dipanggil di awal tiap langkah `run:`) menggandakan keluaran ke berkas;
`scripts/diag.sh` mengumpulkan diagnostik; `scripts/laporan.py` menyusun laporan; `scripts/simpan-log.sh` (akhir tiap job) dan `scripts/laporan-akhir.sh` (job `laporan`) menjalankannya.
Untuk menambah dugaan penyebab baru, tambahkan aturan di `DIAGNOSIS_RULES` pada `scripts/laporan.py`.

## Paket server (Termux)

### Pasang di Termux
```bash
termux-setup-storage
pkg update && pkg install -y proot-distro
proot-distro install ubuntu:24.04
proot-distro login ubuntu --bind /sdcard/Download:/dl
# di dalam Ubuntu:
mkdir -p /opt/server
# unduh semua server-hp-arm64.tar.gz.part-* dari cabang hasil-kompilasi ke folder Download
cat /dl/server-hp-arm64.tar.gz.part-* > /tmp/server-hp-arm64.tar.gz
tar -xzf /tmp/server-hp-arm64.tar.gz -C /opt/server
bash /opt/server/install.sh
bash /opt/server/start.sh
```

## Sambungan
| Bagian | Alamat |
|---|---|
| PHP di aplikasi AXION | http://localhost:8080/ |
| Tes MySQL dari AXION | http://localhost:8080/db.php |
| phpMyAdmin (Termux) | http://localhost:8081/ |
| MySQL (Termux) | 127.0.0.1:3306, user `root` |

PHP di aplikasi (8.4) hanya bisa login MySQL dengan user tanpa password, karena belum memakai OpenSSL.
`debug.keystore` tidak lagi dipakai workflow (lihat bagian tanda tangan APK).
