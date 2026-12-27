# AXION Engine

Dua workflow saja.

| Workflow | Fungsi |
|---|---|
| **1. Build APK** | Sekali jalan menghasilkan `AXION.apk` (libphp + OpenSSL dibuat otomatis bila belum ada). |
| **2. Perintah Server** | Opsional. Mengompilasi MySQL dll. dari Google Drive (link file zip atau folder) ke cabang `hasil-kompilasi`. |

## Kunci tanda tangan (sekali saja)

Settings > Secrets and variables > Actions > New repository secret:

- `ANDROID_KEYSTORE_BASE64` (isi file `destian-release.jks` dalam base64)
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`

Atau isi kolom `link_kunci` saat menjalankan workflow 1: link Drive ke zip cadangan kunci, atau folder yang berisi zip itu.
Jangan pernah mengunggah file kunci ke repo.

## Server di HP (Perintah Server)

Pasang Termux dari F-Droid atau GitHub, simpan `perintah-server.sh` di folder Download, lalu di Termux:

```bash
termux-setup-storage
bash ~/storage/downloads/perintah-server.sh
```

Selanjutnya cukup `server`, `server stop`, `server status`. Setelah HP dimulai ulang ketik `server` lagi
(otomatis bila aplikasi Termux:Boot terpasang).

| Bagian | Alamat |
|---|---|
| PHP di aplikasi AXION | http://localhost:8080/ |
| Tes MySQL | http://localhost:8080/db.php |
| phpMyAdmin | http://127.0.0.1:8081/ |
| MySQL | `127.0.0.1:3306`, user `root`, tanpa password |

Di kode PHP pakai `127.0.0.1`, bukan `localhost`.

- Bawaan memakai MariaDB resmi Termux (kompatibel MySQL), tersedia untuk arm64, arm, dan x86.
- `bash perintah-server.sh paket` memakai MySQL 9.7 hasil workflow 2 (hanya arm64; unduh zip cabang `hasil-kompilasi` ke folder Download). Perlu APK dari workflow 1 versi ini.

## Folder htdocs di HP

`Android/data/com.destian.axionengine/htdocs`. File yang disalin ke sana muncul di tab **Files**.
Uninstall aplikasi ikut menghapus folder ini.
