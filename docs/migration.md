# Migrasi Proyek — Vektora Web → Vektora Flutter

Dokumen ini memetakan format proyek web app lama ke model Flutter baru,
supaya proyek lama bisa dipindahkan tanpa kehilangan gambar.

Sumber pemetaan: `~/workspace/your_files/aplikasi-gambar-vektor/aplikasi-gambar-vektor.html`
(web app v378, dibaca 9 Des 2026).

---

## 1. Tempat penyimpanan lama

| Hal | Web app lama |
| --- | --- |
| Penyimpanan | **IndexedDB** di perangkat, database `"galeriProyekV1"`, object store `"projects"`, `keyPath: "id"` |
| localStorage | **Hanya setting** — `appLangV1` (bahasa), `appThemeV1` (tema), `dockLayoutV1` (layout panel), `desktopGoneNoticeV1`. **Bukan proyek.** |
| Simpan | Otomatis saat keluar aplikasi (`pagehide`/`visibilitychange`) + manual lewat tombol Simpan |
| Cadangan | Setiap simpan menyimpan versi sebelumnya di `rec.backup` (menu "Pulihkan" menukar aktif ↔ cadangan) |

**Flutter tidak bisa membaca IndexedDB WebView secara langsung.**
Jalur migrasi yang dipakai: **ekspor berkas dari web app → impor berkas di Flutter.**

---

## 2. Skema record IndexedDB (`projects`)

```js
{
  id: "p" + Date.now().toString(36) + random,  // contoh: "pml3x9k2ab12cd"
  name: "Proyek 9 Des 2026, 20.12",             // nama tampil di galeri
  updated: 1733760000000,                        // epoch ms, untuk urutan galeri
  data: { ... },                                 // serializeProject(), lihat §3
  thumb: "data:image/jpeg;base64,...",           // thumbnail 360px lebar, JPEG q0.82
  backup: { data, thumb, updated } | undefined   // versi sebelum simpan terakhir
}
```

---

## 3. Skema dokumen (`serializeProject()`)

Satu-satunya sumber kebenaran untuk simpan galeri, unduh berkas, dan muat ulang.

```js
{
  objects: [...],        // §4 — semua bentuk di kanvas
  layers: [...],         // §5
  activeLayer: "<id layer>",
  canvasColor: "#ffffff",// hex #RRGGBB
  canvasW: 800,          // 16..8000
  canvasH: 600,          // 16..8000
  docColorMode: "rgb",   // "rgb" | "cmyk" | "lab"
  cmykPreview: false,
  gridType: "square",    // "square" | "poly"
  gridOpacity: 0.28,     // 0..1
  gridSize: 25,          // 5..100
  showGrid: false,
  blends: [],            // grup boolean live (bukan objek; lihat §4 compound)
  brushLib: [],          // definisi kuas buatan pengguna
  activeBrush: "...",
  brushSize: 12,
  symbols: [],           // definisi simbol (§6)
  xboards: [],           // artboard (§6)
  slices: [],            // slice ekspor (§6)
  guides: [],            // {axis: "x"|"y", at: number}
  assets: [],            // aset
  stylesLib: []          // pustaka gaya
}
```

### 3a. Validasi saat memuat (web app, `applyProjectData`)

- `objects` & `layers` harus array, kalau tidak proyek ditolak.
- `canvasW/H` di-clamp 16..8000; `canvasColor` harus `#RRGGBB`.
- `gridType` hanya `"square"`/`"poly"`; `gridSize` 5..100; `gridOpacity` 0..1.
- `docColorMode` hanya `"rgb"`/`"cmyk"`/`"lab"`.
- `guides` difilter: hanya `{axis: "x"|"y", at: finite}`.
- Layer `"Layar"` lama & `"Latar"` dibuang; objek gambar di dalamnya
  dipindah ke layer `"Gambar"`; kotak canvas dipertahankan.
- Objek dibersihkan (`scrubLoadedObjects`): warna tidak valid diganti
  default, `fillType`/`pattern`/`dash` tidak valid dibuang, `tg`
  (gradien transparansi) tidak valid dibuang, font teks tidak dikenal
  diganti `sans-serif`.

---

## 4. Skema objek (`objects[]`)

Semua objek punya: `id`, `kind`, `layer` (id layer), `opacity` (0..1),
`name`. Grup **bukan** jenis objek — grup disimpan sebagai
`o.group = <id>` + `o.groupName` pada tiap anggotanya.

### `kind: "path"` — bentuk utama

```js
{
  id, kind: "path", layer,
  nodes: [ {x, y, hin: {x,y}|null, hout: {x,y}|null} ], // Bézier kubik
  closed: true/false,
  fill: "#2f7df6", fill2: "#ffd23e",
  fillType: "solid"|"linear"|"radial"|"pattern"|"none",
  gradAng: 45, pattern: "dots"|"stripes"|"checker"|"cross",
  stroke: "#17263b", strokeW: 3, dash: "", opacity: 1, cornerR: 0,
  tg: {on, target: "fill"|"stroke"|"both", ang, stops: [{p:0..1, o:0..1}],
       live: {x1,y1,x2,y2}} | undefined,   // gradien transparansi
  m: [a,b,c,d,e,f] | undefined,             // matriks transform (beberapa objek)
  name: "Path",
  canvas: true | undefined,                 // KHUSUS: kotak latar kanvas
  group, groupName                            // bila masuk grup
}
```

- **Persegi, elips, poligon, bintang, panah, dsb. disimpan sebagai
  `path`** — tidak ada kind khusus; bentuknya ditentukan node-nya.
  (Contoh: persegi = 4 node sudut; kotak kanvas = path `canvas:true`.)
- Gaya default baru (`S.style`): fill `#2f7df6`, fill2 `#ffd23e`,
  stroke `#17263b`, strokeW `3`, fillType `solid`, gradAng `45`,
  pattern `dots`, cornerR `0`, opacity `1`.

### `kind: "text"`

```js
{
  id, kind: "text", layer, x, y,
  text: "...", fontSize, fontFamily, mode: "point"|"frame"|"path"|"circle",
  radius: 90, pathId: null,              // mode "path"/"circle"
  frameW: 320, frameH: 200, cols: 1, colGap: 24,  // mode "frame"
  m: [a,b,c,d,e,f],
  fill, fill2, fillType, gradAng, pattern, stroke, strokeW: 0, dash: "",
  opacity, cornerR: 0, name: "Teks"
}
```

### `kind: "image"`

```js
{ id, kind: "image", layer, x, y, w, h,
  href: "data:image/...",   // SELALU data URL (gambar disematkan)
  m: [a,b,c,d,e,f], opacity: 1, name: "Gambar" }
```

### `kind: "raw"` — SVG impor

```js
{ id, kind: "raw", layer, x, y, w, h,
  markup: "<g>...</g>",   // innerHTML SVG (sudah disanitasi)
  m: [a,b,c,d,e,f], opacity: 1, name: "SVG impor" }
```

### `kind: "measure"` — garis ukur

```js
{ id, kind: "measure", layer, x1, y1, x2, y2,
  stroke, opacity: 1, name: "Ukuran 12,5 cm" }
```

### `kind: "compound"` — gabungan live (boolean)

```js
{ id, kind: "compound", op: "union"|"subtract"|"intersect"|"exclude",
  children: [ <objek path lengkap> ], layer, name: "Gabungan live",
  fill, fill2, fillType, gradAng, pattern, stroke, strokeW, dash,
  opacity, cornerR: 0 }
```

### `kind: "sym"` — instans simbol

```js
{ id, kind: "sym", symbolId: "<id simbol>", layer, x: 0, y: 0, w, h,
  m: [a,b,c,d,e,f], opacity: 1, name: "<nama simbol>" }
```

---

## 5. Skema layer (`layers[]`)

```js
{ id, name: "Gambar", visible: true, locked: false,
  color: "<warna penanda>", expanded: true,
  screen: true | undefined }   // layer "Layar" lama — dibuang saat load
```

Proyek baru selalu mulai dengan satu layer `"Gambar"`.

---

## 6. Koleksi lain

| Bidang | Isi (web app) | Status migrasi |
| --- | --- | --- |
| `xboards` | `{id, name, x, y, w, h, color}` — artboard | Belum (TODO tahap berikut) |
| `slices` | slice ekspor | Belum |
| `guides` | `{axis, at}` | Belum |
| `symbols` | definisi simbol `{id, name, w, h, ...}` | Belum |
| `blends` | grup blend live | Belum |
| `brushLib` | definisi kuas pengguna | Belum |
| `assets` | aset | Belum |
| `stylesLib` | pustaka gaya | Belum |

---

## 7. Cara migrasi (langkah pengguna)

> **Tidak ada perubahan pada web app lama.** Fungsi ekspor sudah ada
> sejak awal (`Berkas → Unduh berkas proyek (.json)`).

1. **Di Vektora web (HP):** buka proyek yang mau dipindah →
   **Berkas → Unduh berkas proyek (.json)**. Berkas bernama
   `proyek-vektor.json` tersimpan di folder Download HP.
   (Alternatif: dari galeri, tekan lama kartu proyek → Bagikan →
   berkas `.json` dari `rec.data`.)
2. **Pindahkan berkas `.json` ke HP** (bila diunduh di perangkat lain)
   — bisa lewat Bluetooth, USB, atau kirim ke diri sendiri.
3. **Di Vektora Flutter:** buka galeri → ketuk ikon
   **Impor proyek web (.json)** (ikon upload di bar atas) → pilih
   berkas `.json` tadi.
4. Aplikasi menampilkan hasil: **berapa bentuk & layer berhasil
   diimpor**, plus daftar **yang tidak ikut terbawa**. Ketuk
   **"Buka proyek"** untuk mengedit, atau **"Nanti"** untuk melihatnya
   di galeri (sudah tersimpan sebagai proyek Flutter biasa).

Catatan: nama proyek hasil impor memakai nama record IndexedDB bila
berkasnya record lengkap; bila berkasnya hasil "Unduh berkas proyek"
(`serializeProject()` murni), namanya menjadi "Proyek web" — ganti
nama dari galeri bila perlu.

---

## 8. Yang diimpor vs yang dilewati (skeleton v1)

Implementasi: `lib/migration/web_project_import.dart`
(`WebProjectImporter.importFromJsonString`).

### Diimpor

- **Layer**: id, nama, visible, locked, warna penanda, expanded.
  Layer `"Layar"`/`"Latar"` lama dibuang (seperti web app sendiri);
  objeknya dipindah ke layer pertama.
- **Path** (`kind: "path"`): node lurus apa adanya; node Bézier
  (handle `hin`/`hout`) di-*flatten* jadi polyline (12 titik per ruas
  kubik). Warna isi/garis, ketebalan garis, opasitas ikut.
- **Persegi**: path tertutup 4 titik sejajar sumbu dikenali jadi
  `rectangle` Flutter.
- **Kanvas**: ukuran (`canvasW/H`), warna latar (`canvasColor`),
  termasuk dari objek kotak kanvas (`canvas: true`).
- **Mode warna** selain `rgb` dicatat; warna dipakai apa adanya (RGB).

### Dilewati dengan aman (dicatat di dialog hasil impor)

- **Teks** (`kind: "text"`) — belum ada alat teks di skeleton.
- **Gambar** (`kind: "image"`) — bitmap/data URL belum didukung.
- **SVG impor** (`kind: "raw"`) — markup SVG belum didukung.
- **Garis ukur** (`kind: "measure"`).
- **Gabungan live** (`kind: "compound"`) — boolean belum didukung.
  Anak-anaknya tidak diimpor terpisah (hasil boolean akan berubah).
- **Instans simbol** (`kind: "sym"`) — simbol belum didukung.
- **Gradien** (`fillType: "linear"|"radial"`) → disederhanakan jadi
  warna isi solid (warna `fill`).
- **Isi pola** (`fillType: "pattern"`) → warna isi solid.
- **Garis putus-putus** (`dash`) → garis penuh.
- **Sudut membulat** (`cornerR`) → sudut tajam.
- **Gradien transparansi** (`tg`) → diabaikan.
- **Info grup** (`group`/`groupName`) → bentuk tetap diimpor, grupnya
  hilang (grup belum didukung).
- **Artboard, slice, panduan, simbol, blend, kuas, aset, gaya** —
  dicatat jumlahnya, belum diimpor.
- **Thumbnail** (`thumb`) & **cadangan** (`backup`) record IndexedDB —
  tidak dipakai (Flutter membuat tampilannya sendiri dari dokumen).

### Prinsip keamanan import

- Berkas bukan JSON / bukan proyek Vektora → ditolak dengan pesan,
  aplikasi tidak crash.
- Layer/bentuk rusak (field hilang, koordinat tidak berhingga) →
  dilewati satu-satu; sisanya tetap diimpor.
- Import tidak pernah menghapus proyek Flutter yang sudah ada.

---

## 9. Format proyek Flutter sendiri

`lib/storage/project_storage.dart` — satu proyek = satu berkas
`<id>.json` di `<dokumen aplikasi>/vektora_projects/`. Isinya JSON
`VectorDocument` (`lib/models/vector_document.dart`): id, name,
canvasColor, canvasWidth/Height, layers, shapes, activeLayerId,
updatedAt. Proyek hasil impor disimpan dalam format ini, jadi bisa
dibuka, diedit, dan disimpan ulang seperti proyek biasa.

---

## 10. TODO tahap berikut (bukan skeleton)

1. Teks: impor `kind: "text"` (point/frame/path/circle).
2. Gambar: impor `kind: "image"` (data URL → berkas lokal).
3. Boolean: impor `compound` (butuh engine boolean/pathfinder).
4. Artboard (`xboards`), slice, panduan, simbol, blend, kuas, aset, gaya.
5. Gradien & pola isi (bukan solid saja).
6. Grup (`group`/`groupName`).
7. Thumbnail proyek di galeri Flutter (saat ini kartu hanya teks).
8. Ekspor proyek Flutter kembali ke format web app (dua arah).
