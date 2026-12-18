# RusticQ Default shortcuts dan installer terhubung

- Profil bawaan 117 shortcut mengikuti alur Omarchy: Super+Space untuk
  Launcher, Super+Enter untuk terminal default, serta panel RusticQ, jendela,
  workspace per monitor, media dan OSD hardware.
- Settings menyediakan daftar default yang dapat dicari, Add missing defaults,
  serta Reset to RusticQ defaults dengan backup dan rollback saat validasi gagal.
- Integrasi permanen baru memasang profil; shortcut kelolaan yang sudah ada
  dipertahankan saat reinstall dan pembaruan source.
- README menyediakan alur pemasangan RusticQ dan dependensi wajib melalui
  installer bersama. `--deps-only` menyiapkan dependensi tanpa menyalin shell.
- Manifest memasukkan XDG opener/default terminal dan minimum Quickshell 0.3.1.
  Installer memeriksa paket dan versi runtime sebelum memasang source.
- Profil Omarchy menjadikan Folio, Omasnap, workflow recording Omarchy, serta
  tool desktop jaringan/audio/hardware sebagai kebutuhan inti. Shortcut, dock,
  screenshot dan recording menggunakan launcher/backend Omarchy yang sama.

Lihat [shortcut](../docs/DEFAULT-SHORTCUTS.md),
[instalasi](../docs/INSTALLATION.md), dan
[dependensi](../docs/DEPENDENCIES.md).
