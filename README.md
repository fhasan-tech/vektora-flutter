# Vektora — Flutter

Aplikasi gambar vektor, ditulis ulang native Flutter dari web app lama
(yang sebelumnya dibungkus WebView). Package: `com.geje.vectorapp`.

> **Status: skeleton v1 (tahap pertama penulisan ulang).** Bisa digambar,
> disimpan, dan dibuka lagi — belum semua fitur web app lama.

## Fitur skeleton

- Galeri proyek lokal (JSON di perangkat)
- Editor: kanvas CustomPainter, pan/zoom 2 jari
- Alat: Pilih (geser bentuk), Pen (jalur bebas), Persegi, Elips
- Warna isi/garis + ketebalan garis
- Layer: tambah/hapus, tampil/sembunyi, kunci, pilih aktif
- Undo/redo (50 langkah)
- Simpan lokal (JSON) + ekspor PNG
- **Impor proyek web lama** (`.json` dari Berkas → Unduh berkas proyek):
  lihat [`docs/migration.md`](docs/migration.md)

## Yang BELUM ada (tahap berikut)

Teks, gradien, boolean/pathfinder, warp, shape builder, kuas,
artboard, simbol, blend, AdMob, Figma/FigCraft.

## Build APK

Build lokal di VM Muse **diblokir** (Gradle butuh TCP loopback, sandbox
menolak). Build hanya lewat **GitHub Actions**: setiap push ke `main`
menjalankan `.github/workflows/build-apk.yml` (Flutter 3.50.1 + Java 17)
dan mengunggah artifact `vektora-debug-apk`.

## Struktur

```
lib/
  main.dart                  Titik masuk (tema terang/gelap, galeri)
  models/                    vector_document, layer, vector_shape
  canvas/                    vector_canvas (CustomPainter + gestur),
                             export_png
  tools/                     tool (enum alat)
  state/                     document_controller (state + undo/redo)
  screens/                   gallery_screen, editor_screen
  storage/                   project_storage (JSON lokal)
  migration/                 web_project_import (impor proyek web lama)
docs/
  migration.md               Skema format lama + cara migrasi + gap
```

## Kembangkan lokal

```sh
source ~/workspace/tools/flutter/env.sh
flutter pub get
flutter analyze
flutter test
```

> Catatan: `flutter analyze` di VM ini melaporkan 4 info
> "`package:flutter/material.dart` is deprecated, use material_ui" —
> itu **bukan** deprecation resmi Flutter. SDK Flutter di VM ini
> sudah ditempeli anotasi `@Deprecated` pada `lib/material.dart`
> (varian template `material_ui` lokal). Kode tetap memakai
> `package:flutter/material.dart` standar supaya build di GitHub
> Actions (Flutter resmi, tanpa patch) tetap jalan.
