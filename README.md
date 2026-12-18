# RusticQ

Shell desktop berbasis **Quickshell/QML** untuk **Hyprland di Arch Linux dan Omarchy**. RusticQ menyediakan bar, launcher, Quick Control, workspace, pengaturan desktop, dan shortcut bawaan yang mengikuti alur Omarchy. Baseline Quickshell tetap **0.3.1**.

[Fitur](FEATURES.md) · [Panduan instalasi](docs/INSTALLATION.md) · [Dependensi](docs/DEPENDENCIES.md) · [Shortcut bawaan](docs/DEFAULT-SHORTCUTS.md)

## Instalasi RusticQ dan dependensi wajib

Jalankan dari terminal pengguna biasa:

```bash
git clone https://github.com/thirteenalter/rusticq.git
cd rusticq
bash scripts/install.sh
~/.local/bin/rusticq
```

Installer langsung memeriksa dan memasang paket wajib yang belum tersedia: `quickshell` (minimal 0.3.1), `hyprland`, `python`, `ttf-material-symbols-variable`, `xdg-utils`, dan `xdg-terminal-exec`. Daftar ini dibaca dari [manifest dependensi](config/dependencies.json) yang juga digunakan oleh **Settings → Integration**. Pacman mengurus dependensi Qt Quickshell. Installer memverifikasi versi runtime sebelum menyalin RusticQ.

Pada Omarchy, dependensi inti juga mencakup **Folio** untuk file manager, **Omasnap** untuk screenshot, dan **gpu-screen-recorder/FFmpeg** melalui workflow capture Omarchy. Tool jaringan, Bluetooth, baterai, audio, brightness, clipboard, night light, dan notifikasi yang dipakai desktop juga diperiksa sebagai kebutuhan inti. Paket yang sudah tersedia langsung digunakan.

Pemasangan paket mengikuti `omarchy update` lalu pacman dengan autentikasi sudo. Source dipasang ke `~/.local/share/rusticq/source`; launcher ke `~/.local/bin/rusticq`. Instalasi sebelumnya dibackup. Setelah menguji shell, buka **Settings → Integration → Make RusticQ permanent** untuk memasang integrasi sesi.

Untuk source yang sudah diunduh atau diekstrak, cukup jalankan `bash scripts/install.sh` dari root proyek. Opsi tambahan:

```bash
bash scripts/install.sh --dry-run     # Lihat rencana tanpa perubahan
bash scripts/install.sh --deps-only   # Pasang dan periksa dependensi wajib saja
bash scripts/install.sh --skip-deps   # Salin source tanpa mengelola paket
```

**Settings → Integration → Required & optional dependencies** memakai daftar yang sama dengan installer. Profil Omarchy menggunakan repositori Omarchy yang sudah dikonfigurasi di sistem; installer tidak menambahkan repositori atau memasang ulang distribusi. Pada Arch tanpa Omarchy, tool fitur tambahan tetap tersedia sebagai opsi. Lihat [daftar dan kebutuhan layanan](docs/DEPENDENCIES.md). Aplikasi terminal pilihan pengguna harus sudah tersedia.

Setelah perubahan installer ini dipublikasikan ke `main`, installer yang sama juga bisa diunduh langsung:

```bash
curl -fsSLo /tmp/install-rusticq.sh https://raw.githubusercontent.com/thirteenalter/rusticq/refs/heads/main/scripts/install.sh
bash /tmp/install-rusticq.sh
```

Installer mengunduh source lengkap melalui HTTPS lalu menjalankan alur pemasangan dependensi yang sama. Untuk rilis dengan checksum tetap, gunakan [bootstrap rilis](docs/INSTALLATION.md#install-via-curl-github-main).

## Shortcut bawaan RusticQ

Profil **RusticQ Default** disertakan dalam source dan dipasang pada integrasi permanen baru. Instalasi dengan shortcut RusticQ yang sudah tersimpan mempertahankan pilihannya. Buka **Settings → Shortcuts → RusticQ Default** untuk melihat semua 117 shortcut, menambahkan default yang belum dipakai, atau mereset shortcut kelolaan RusticQ setelah backup.

| Shortcut | Aksi |
| --- | --- |
| Super + Space | Launcher RusticQ |
| Super + Enter | Terminal default |
| Super + Shift + B / Enter | Browser default |
| Super + Shift + F | Folio, file manager Omarchy |
| Super + Shift + Q | RusticQ Settings |
| Super + Ctrl + O | Quick Control |
| Super + Ctrl + L | Lock screen |
| Super + 1–0 | Workspace 1–10 pada monitor aktif |
| Super + Shift + Space | Tampilkan/sembunyikan bar |

Shortcut jendela, pemindahan workspace, media, volume, brightness, dan panel lainnya mengikuti [profil bawaan lengkap](docs/DEFAULT-SHORTCUTS.md). Mengekstrak source atau menjalankan installer biasa belum menerapkan binding Hyprland; terapkan profil melalui Settings atau integrasi permanen.

## RusticQ Muse · Branding Kit

Aset produksi hasil rekonstruksi manual dari konsep mata yang disetujui. SVG menggunakan path vektor dan gradien standar, bukan bitmap yang dibungkus SVG. Wordmark memakai outline Poppins dari font yang sudah ada di source RusticQ, sehingga tidak membutuhkan font baru. Tidak ada file font dalam paket ini.

### Instalasi aset branding

Ekstrak ZIP dan masuk ke folder `RusticQ-Muse/`. Ganti path target apabila konfigurasi RusticQ berada di lokasi lain. Target harus berisi `shell.qml`, `components/` dan `assets/`.

```sh
python3 install.py ~/.config/quickshell --dry-run
python3 install.py ~/.config/quickshell
```

Installer memeriksa hash ketiga file QML terhadap source ZIP yang diberikan (atau versi patch yang sudah terpasang), membuat backup di sebelah folder target, dan tidak menulis pengaturan pengguna atau mengubah fitur shell. Jika source QML sudah berubah, installer berhenti sebelum menulis file. Untuk memasang aset saja:

```sh
python3 install.py ~/.config/quickshell --assets-only
```

Setelah itu reload/restart RusticQ melalui mekanisme yang biasa dipakai. Tidak perlu memasang dependensi Python tambahan.

Rollback menggunakan path backup yang dicetak installer:

```sh
python3 install.py ~/.config/quickshell --restore /path/ke/quickshell-muse-backup-...
```

Rollback menolak menimpa file yang sudah diubah setelah instalasi. Backup asli tetap tersedia untuk pemulihan manual.

## Isi paket

- `overlay/assets/`: aset drop-in; mempertahankan nama lima aset lama, menambah alternatif dark, light, flat, monochrome, serta wordmark SVG.
- `overlay/components/RusticQIcon.qml`: opsi `monochrome`, default tetap app icon untuk pemakai komponen lama.
- `overlay/components/BarZone.qml`: mengaktifkan mode monochrome untuk ikon bar saja, memilih tinta berdasarkan foreground tema.
- `overlay/modules/settings/pages/SettingsAboutPage.qml`: memilih lockup berdasarkan kecerahan foreground Settings.
- `brand-kit/`: SVG, PNG transparan, palette JSON, dan desain konsep yang telah disetujui.
- `brand-kit/png/`: app icon persegi 16, 24, 32, 48, 64, 128, 256, 512, 1024 px; logomark lebar 64–1024 px.
- `preview.png`: pratinjau dari aset produksi yang benar-benar disertakan.

## Integrasi

| File | Penggunaan |
| --- | --- |
| `assets/rusticq-app-icon.svg` | Built-in launcher, Settings sidebar, dock Settings, komponen RusticQIcon |
| `assets/rusticq-icon.svg` | Logomark primer transparan |
| `assets/rusticq-icon-dark.svg` | Logomark untuk background gelap |
| `assets/rusticq-icon-mono-light.svg` | Tinta linen untuk background gelap |
| `assets/rusticq-icon-mono-dark.svg` | Tinta hitam untuk background terang |
| `assets/rusticq-about-icon.png` | About app icon |
| `assets/rusticq-about-lockup.png` | About terang dan README |
| `assets/rusticq-about-lockup-dark.png` | About gelap |
| `assets/rusticq-hypr-settings.svg` | Hyprland Settings (mata dengan badge slider) |

Untuk mendaftarkan nama ikon desktop yang sudah digunakan oleh `desktop/org.rusticq.HyprlandSettings.desktop`, opsional jalankan dari folder paket:

```sh
install -Dm644 overlay/assets/rusticq-hypr-settings.svg \
  ~/.local/share/icons/hicolor/scalable/apps/rusticq-hypr-settings.svg
install -Dm644 overlay/assets/rusticq-app-icon.svg \
  ~/.local/share/icons/hicolor/scalable/apps/rusticq.svg
```

Langkah opsional ini tidak mengubah file desktop entry maupun memasang aplikasi, dan tidak tercakup backup installer. Jika nama tersebut sudah digunakan, backup ikon lama dahulu.

## Palet

Forest `#0F2E26`, Sage `#2F5D51`, Terracotta `#E7A07A`, Linen `#F5F2EC`. Tambahan shade hijau digunakan di iris dan highlight glass. Palet bersifat tetap, bukan input Aether/Gruvbox/RAGE.

## Batas dan validasi

Rekonstruksi ini mengikuti siluet dan komposisi referensi tetapi menyederhanakan detail shading agar cocok untuk SVG dan ukuran kecil. Tidak identik pixel-per-pixel. Badge slider Hyprland dan pemilihan tinta bar otomatis adalah keputusan implementasi tambahan. SVG dirender dan diperiksa menggunakan CairoSVG; Quickshell/Hyprland tidak tersedia dalam lingkungan pembuatan, sehingga belum ada pengujian UI live/Qt SVG di desktop. Lakukan review visual ikon kecil serta tema terang/gelap setelah reload. Referensi desain terinspirasi Cassandra; pemeriksaan kemiripan merek secara hukum belum dilakukan.
