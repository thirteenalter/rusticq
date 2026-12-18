# Shortcut bawaan RusticQ

RusticQ menyertakan profil **RusticQ Default** dalam
[`config/shortcut-defaults.json`](../config/shortcut-defaults.json). Profil ini
berisi 117 shortcut berdasarkan kebiasaan Omarchy di laptop pengembangan,
dengan aksi shell diarahkan ke RusticQ. Daftar bawaan merupakan bagian source
rilis, sehingga tidak bergantung pada shortcut pribadi laptop saat memasang.

Profil saat ini menargetkan konfigurasi **Omarchy Quattro / Hyprland Lua** yang
didukung backend integrasi. Memerlukan Quickshell minimal 0.3.1. Profil ini
tidak memasang konfigurasi `.conf` atau konfigurasi Niri.

## Pemakaian

Integrasi permanen baru memasang default setelah backup terverifikasi. Tombol
pribadi yang sudah didefinisikan secara statis di `bindings.lua` dilewati.
Reinstall dengan shortcut/remap RusticQ yang sudah tersimpan mempertahankan
pilihan tersebut. Pembaruan source tidak mereset shortcut pengguna.

Di **RusticQ Settings → Shortcuts** maupun halaman shortcut Hyprland Settings:

- **Browse all default keys** menampilkan daftar lengkap dan pencarian.
- **Add missing defaults** mempertahankan shortcut RusticQ/remap yang ada serta
  melewati tombol yang sudah dipakai oleh binding pribadi statis.
- **Reset to RusticQ defaults** mengganti seluruh shortcut dan remap kelolaan
  RusticQ dengan profil bawaan. Binding sumber pribadi tetap tersimpan; tombol
  yang sama dapat tertutup oleh profil sampai override RusticQ dilepas.
- **Restore selected** melepas override aksi terpilih dan menampilkan kembali
  binding asalnya. Default dapat ditambahkan lagi melalui tombol Add.

Apply/reset mengikuti konfirmasi dan mekanisme backup shortcut yang sudah ada.
Jika backup atau reload/validasi Hyprland gagal, perubahan dibatalkan. Snapshot
tetap disimpan untuk pemulihan. File paket `/usr/share/omarchy` tidak ditulis.

## Aplikasi dan panel

| Tombol | Aksi |
| --- | --- |
| Super + Space | Launcher |
| Super + Enter | Terminal default melalui `xdg-terminal-exec` |
| Super + Shift + B atau Enter | Browser default |
| Super + Shift + F | Folio melalui `omarchy launch files` |
| Super + Shift + N | Editor default Omarchy |
| Super + Shift + Q | RusticQ Settings |
| Super + Ctrl + H | RusticQ Hyprland Settings |
| Super + Ctrl + O | Quick Control |
| Super + Ctrl + X | AI Workspace |
| Super + Shift + T | System Monitor |
| Super + Escape atau tombol Power | Power menu |
| Super + Ctrl + L | RusticQ Lock |
| Super + Shift + Space | Tampilkan/sembunyikan bar sepenuhnya |
| Super + K | Pengaturan shortcut |
| Super + Ctrl + T | Appearance |
| Super + Ctrl + D | Display |
| Super + Ctrl + A / B / N / P | Audio / Bluetooth / Network / Battery |
| Super + Ctrl + Alt + D / T / W | Calendar / Clock / Weather |
| Super + Ctrl + C | Menu capture/share |
| Print / Shift + Print | Screenshot region / layar |
| Alt + Print | Mulai/hentikan recording layar |

Terminal, browser, editor, dan file manager memakai launcher Omarchy. Dock dan
aksi folder juga memakai Folio ketika Omarchy tersedia. Screenshot memakai
`omarchy capture screenshot` / Omasnap; recording memakai
`omarchy capture screenrecording`, termasuk status, audio, stop, dan finalisasi.
Alat-alat tersebut menjadi dependensi inti pada profil Omarchy installer.

Jika Omarchy CLI tidak tersedia, editor membuka `hypr/bindings.lua` melalui
aplikasi default XDG, folder memakai asosiasi XDG, dan capture memiliki fallback
Grim/Slurp/WF Recorder. Terminal memiliki fallback ke `xdg-terminal-exec` atau
aplikasi terminal yang tersedia. Tidak ada path home laptop pengembangan yang
disalin ke profil.

## Jendela dan workspace

| Tombol | Aksi |
| --- | --- |
| Super + W atau Q | Tutup jendela |
| Super + J / T / F | Toggle split / floating / fullscreen |
| Super + Alt + F | Maximized |
| Super + panah | Fokus jendela sesuai arah |
| Super + Shift + panah | Tukar posisi jendela |
| Alt + Tab / Alt + Shift + Tab | Jendela berikutnya / sebelumnya |
| Ctrl + Alt + Tab (+ Shift) | Monitor berikutnya / sebelumnya |
| Super + 1–0 | Workspace 1–10 |
| Super + Shift + 1–0 | Pindah jendela ke workspace dan ikuti |
| Super + Shift + Alt + 1–0 | Pindah jendela tanpa mengikuti |
| Super + Tab / Super + Shift + Tab | Workspace berikutnya / sebelumnya |
| Super + Ctrl + Tab | Workspace sebelumnya pada monitor aktif |
| Super + Ctrl + Shift + panah | Pindah jendela ke monitor sesuai arah |
| Super + Shift + Alt + panah | Pindah workspace ke monitor sesuai arah |
| Super + S / Super + Alt + S | Toggle scratchpad / pindahkan jendela ke scratchpad |
| Super + G / Super + Alt + G | Toggle group / keluarkan jendela dari group |
| Super + Alt + panah | Pindahkan jendela ke group sesuai arah |
| Super + Alt + Tab (+ Shift) | Jendela group berikutnya / sebelumnya |
| Super + minus/equal (+ Shift) | Resize horizontal / vertikal |

Binding jendela dieksekusi langsung oleh Hyprland. Workspace memakai helper
Omarchy yang mempertahankan penomoran per monitor. Tombol angka dan resize
mempertahankan keycode fisik Omarchy; profil melepas binding lama sebelum
memasang penggantinya.

## Media dan hardware

Tombol volume, mute speaker/microphone, brightness layar/keyboard, serta
touchpad diarahkan ke kontrol/OSD RusticQ. Volume dan brightness dapat diulang
dengan menahan tombol. Tombol media memakai layanan MPRIS native Quickshell,
memilih player yang sedang aktif dan memeriksa kemampuan player sebelum aksi.
Perangkat yang tidak tersedia mengikuti fallback layanan yang sudah ada.

Shortcut khusus aplikasi, mouse, clipboard, dan fitur Omarchy lain di luar
daftar profil tetap mengikuti konfigurasi Omarchy/pengguna yang dimuat.
Dependensi inti Omarchy, fallback Arch, dan kontrol hardware mengikuti
[`DEPENDENCIES.md`](DEPENDENCIES.md).

## CLI dan pemeriksaan

```bash
python3 scripts/rustiq-desktop-integration.py shortcut-defaults
python3 scripts/rustiq-desktop-integration.py apply-shortcut-defaults --confirm 'APPLY RUSTICQ DEFAULTS'
python3 scripts/rustiq-desktop-integration.py apply-shortcut-defaults --reset --confirm 'RESET RUSTICQ DEFAULTS'
python3 -B tools/test_shortcut_defaults.py
python3 -B tools/test_shortcut_defaults_ui.py
```

Tes backend memakai HOME/Omarchy sementara. Tes QML memeriksa browse/filter,
ruang layout saat daftar ditutup, pembatalan konfirmasi, apply, perubahan
shortcut, dan reset. Tes tersebut tidak menggantikan penekanan tombol fisik
atau pemeriksaan perpindahan workspace pada beberapa monitor.
