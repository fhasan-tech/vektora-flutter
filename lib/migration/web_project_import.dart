import 'dart:convert';
import 'dart:ui';

import '../models/layer.dart';
import '../models/vector_document.dart';
import '../models/vector_shape.dart';

/// Hasil import proyek web lama.
///
/// Import TIDAK PERNAH crash pada data yang tidak dikenali: bagian yang
/// tidak didukung dilewati dengan aman dan dicatat di [skipped], supaya
/// pengguna tahu apa yang hilang.
class WebImportResult {
  WebImportResult({
    required this.document,
    required this.importedLayers,
    required this.importedShapes,
    required this.skipped,
    this.error,
  });

  /// Dokumen hasil import; null bila berkas tidak bisa dibaca sama
  /// sekali (mis. bukan JSON / bukan format proyek Vektora).
  final VectorDocument? document;

  final int importedLayers;
  final int importedShapes;

  /// Catatan bagian yang dilewati / disederhanakan selama import.
  final List<String> skipped;

  /// Pesan kesalahan bila import gagal total; null bila berhasil.
  final String? error;

  bool get success => document != null;
}

/// Import proyek Vektora web app lama (format IndexedDB
/// "galeriProyekV1" / berkas `.json` hasil "Unduh berkas proyek").
///
/// Dua bentuk berkas diterima:
/// 1. Berkas ekspor proyek (`proyek-vektor.json`): hasil
///    `serializeProject()` — berisi langsung `objects` + `layers`.
/// 2. Record IndexedDB lengkap: `{id, name, updated, data, thumb,
///    backup?}` — isi proyek ada di dalam `data`.
///
/// Flutter tidak bisa membaca IndexedDB WebView secara langsung,
/// jadi jalurnya selalu lewat berkas: di web app lama, buka proyek
/// lalu **Berkas → Unduh berkas proyek (.json)**, pindahkan berkas
/// itu ke HP, lalu pilih di sini.
class WebProjectImporter {
  static WebImportResult importFromJsonString(String text) {
    dynamic decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      return WebImportResult(
        document: null,
        importedLayers: 0,
        importedShapes: 0,
        skipped: const [],
        error: 'Berkas bukan JSON yang valid.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      return WebImportResult(
        document: null,
        importedLayers: 0,
        importedShapes: 0,
        skipped: const [],
        error: 'Berkas bukan proyek Vektora (isi utama bukan objek JSON).',
      );
    }

    // Bentuk 2: record IndexedDB lengkap — buka bungkus `data`.
    var data = decoded;
    var recordName = decoded['name'] as String?;
    var recordId = decoded['id'] as String?;
    var recordUpdated = decoded['updated'];
    if (decoded['data'] is Map<String, dynamic>) {
      data = decoded['data'] as Map<String, dynamic>;
    }

    final rawObjects = data['objects'];
    final rawLayers = data['layers'];
    if (rawObjects is! List || rawLayers is! List) {
      return WebImportResult(
        document: null,
        importedLayers: 0,
        importedShapes: 0,
        skipped: const [],
        error:
            'Berkas bukan proyek Vektora (tidak ada daftar objects/layers).',
      );
    }

    final notes = <String>[];
    void note(String message) {
      if (!notes.contains(message)) notes.add(message);
    }

    // ---------- Layer ----------
    final layerColorPalette = <Color>[
      const Color(0xFF2F7DF6),
      const Color(0xFF12B886),
      const Color(0xFFF59F00),
      const Color(0xFFE64980),
      const Color(0xFF7950F2),
      const Color(0xFF15AABF),
    ];
    final layers = <VectorLayer>[];
    final droppedLayerIds = <String>{};
    for (final raw in rawLayers) {
      if (raw is! Map<String, dynamic>) continue;
      final id = raw['id'] as String? ?? '';
      if (id.isEmpty) continue;
      // Web app sendiri membuang layer "Layar" lama & "Latar" saat
      // memuat proyek; objek di dalamnya dipindah ke layer Gambar.
      final name = raw['name'] as String? ?? 'Lapisan';
      if (raw['screen'] == true || name == 'Latar') {
        droppedLayerIds.add(id);
        continue;
      }
      final color = _parseHexColor(raw['color'] as String?) ??
          layerColorPalette[layers.length % layerColorPalette.length];
      layers.add(VectorLayer(
        id: id,
        name: name,
        visible: raw['visible'] as bool? ?? true,
        locked: raw['locked'] as bool? ?? false,
        color: color,
        expanded: raw['expanded'] as bool? ?? true,
      ));
    }
    if (droppedLayerIds.isNotEmpty) {
      note(
        'Layer lama "Layar"/"Latar" dibuang (seperti web app sendiri); '
        'isinya dipindah ke layer pertama.',
      );
    }
    if (layers.isEmpty) {
      layers.add(VectorLayer(id: 'layer-1', name: 'Gambar'));
    }
    final firstLayerId = layers.first.id;
    String layerIdOrFirst(String? id) {
      if (id != null && layers.any((l) => l.id == id)) return id;
      return firstLayerId;
    }

    // ---------- Kanvas ----------
    var canvasColor = _parseHexColor(data['canvasColor'] as String?) ??
        const Color(0xFFFFFFFF);
    final canvasWidth =
        _clampNum(data['canvasW'], 16, 8000, 800).toDouble();
    final canvasHeight =
        _clampNum(data['canvasH'], 16, 8000, 600).toDouble();
    final colorMode = data['docColorMode'] as String? ?? 'rgb';
    if (colorMode != 'rgb') {
      note(
        'Mode warna dokumen "$colorMode" tidak didukung; warna dipakai '
        'apa adanya sebagai RGB.',
      );
    }

    // ---------- Objek ----------
    final shapes = <VectorShape>[];
    final skippedByKind = <String, int>{};
    var gradientSimplified = 0;
    var dashedDropped = 0;
    var cornerDropped = 0;
    var groupDropped = 0;
    var transparencyGradientDropped = 0;

    for (final raw in rawObjects) {
      if (raw is! Map<String, dynamic>) continue;
      final kind = raw['kind'] as String? ?? '';
      final id = raw['id'] as String? ?? '';
      if (id.isEmpty) continue;

      // Kotak kanvas (objek khusus penanda latar) bukan bentuk.
      if (raw['canvas'] == true) {
        final fill = _parseHexColor(raw['fill'] as String?);
        if (fill != null) canvasColor = fill;
        continue;
      }

      if (kind != 'path') {
        skippedByKind[kind.isEmpty ? 'tanpa jenis' : kind] =
            (skippedByKind[kind.isEmpty ? 'tanpa jenis' : kind] ?? 0) + 1;
        continue;
      }

      final points = _flattenWebNodes(raw['nodes']);
      if (points.length < 2) continue;

      final fillType = raw['fillType'] as String? ?? 'solid';
      final fill = _parseHexColor(raw['fill'] as String?) ??
          const Color(0xFF2F7DF6);
      final stroke = _parseHexColor(raw['stroke'] as String?) ??
          const Color(0xFF17263B);
      final strokeWidth = (raw['strokeW'] as num? ?? 3).toDouble();
      final opacity =
          (raw['opacity'] as num? ?? 1).toDouble().clamp(0, 1).toDouble();
      final closed = raw['closed'] as bool? ?? false;
      final name = raw['name'] as String? ?? 'Path';

      if (fillType == 'linear' || fillType == 'radial') {
        gradientSimplified++;
      }
      if ((raw['dash'] as String? ?? '').isNotEmpty) dashedDropped++;
      if ((raw['cornerR'] as num? ?? 0) != 0) cornerDropped++;
      if (raw['tg'] is Map) transparencyGradientDropped++;
      if (raw['group'] != null) groupDropped++;

      // Persegi dari web app disimpan sebagai path 4 titik sudut.
      VectorShapeKind shapeKind = VectorShapeKind.path;
      var shapePoints = points;
      if (closed && points.length == 4) {
        final rect = _asAxisAlignedRect(points);
        if (rect != null) {
          shapeKind = VectorShapeKind.rectangle;
          shapePoints = <Offset>[rect.topLeft, rect.bottomRight];
        }
      }

      shapes.add(VectorShape(
        id: id,
        layerId: layerIdOrFirst(raw['layer'] as String?),
        kind: shapeKind,
        points: shapePoints,
        closed: closed,
        fillColor:
            fillType == 'none' ? const Color(0x00000000) : fill,
        strokeColor: stroke,
        strokeWidth: strokeWidth,
        opacity: opacity,
        name: name,
      ));
    }

    const kindLabels = <String, String>{
      'text': 'teks',
      'image': 'gambar (foto/bitmap)',
      'raw': 'SVG impor (raw markup)',
      'measure': 'garis ukur',
      'compound': 'gabungan live (boolean)',
      'sym': 'instans simbol',
    };
    skippedByKind.forEach((kind, count) {
      final label = kindLabels[kind] ?? 'jenis "$kind"';
      notes.add(
        '$count objek $label dilewati — belum didukung di skeleton Flutter.',
      );
    });
    if (gradientSimplified > 0) {
      note(
        '$gradientSimplified bentuk bergradien disederhanakan jadi warna '
        'isi solid (gradien belum didukung).',
      );
    }
    if (dashedDropped > 0) {
      note('$dashedDropped garis putus-putus diubah jadi garis penuh.');
    }
    if (cornerDropped > 0) {
      note('$cornerDropped sudut membulat (corner radius) diabaikan.');
    }
    if (transparencyGradientDropped > 0) {
      note(
        '$transparencyGradientDropped gradien transparansi diabaikan.',
      );
    }
    if (groupDropped > 0) {
      note(
        '$groupDropped bentuk kehilangan info grup (grup belum didukung); '
        'bentuknya tetap diimpor.',
      );
    }

    // Koleksi lain dari proyek web (bukan bentuk di kanvas).
    for (final entry in <String, String>{
      'xboards': 'artboard',
      'slices': 'slice',
      'guides': 'garis panduan',
      'symbols': 'simbol',
      'blends': 'blend live',
      'brushLib': 'pustaka kuas',
      'assets': 'aset',
      'stylesLib': 'pustaka gaya',
    }.entries) {
      final list = data[entry.key];
      if (list is List && list.isNotEmpty) {
        note(
          '${list.length} ${entry.value} tidak diimpor (belum didukung).',
        );
      }
    }

    final docId = recordId != null && recordId.isNotEmpty
        ? recordId
        : 'p${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    final updated = recordUpdated is num
        ? DateTime.fromMillisecondsSinceEpoch(recordUpdated.toInt())
        : DateTime.now();
    final activeLayer = data['activeLayer'] as String?;

    final document = VectorDocument(
      id: docId,
      name: recordName ?? 'Proyek web',
      canvasColor: canvasColor,
      canvasWidth: canvasWidth,
      canvasHeight: canvasHeight,
      layers: layers,
      shapes: shapes,
      activeLayerId: activeLayer != null &&
              layers.any((l) => l.id == activeLayer)
          ? activeLayer
          : firstLayerId,
      updatedAt: updated,
    );

    return WebImportResult(
      document: document,
      importedLayers: layers.length,
      importedShapes: shapes.length,
      skipped: notes,
    );
  }

  /// Ubah node web app jadi polyline.
  ///
  /// Node: `{x, y, hin: {x,y}|null, hout: {x,y}|null}`. Ruas lurus
  /// bila kedua handle kosong; bila keduanya ada, ruas adalah kurva
  /// Bézier kubik yang di-sample jadi 12 titik (flatten).
  static List<Offset> _flattenWebNodes(dynamic rawNodes) {
    if (rawNodes is! List) return const [];
    final nodes = <_WebNode>[];
    for (final raw in rawNodes) {
      if (raw is! Map<String, dynamic>) continue;
      final x = (raw['x'] as num?)?.toDouble();
      final y = (raw['y'] as num?)?.toDouble();
      if (x == null || y == null || !x.isFinite || !y.isFinite) continue;
      nodes.add(_WebNode(
        Offset(x, y),
        _parseHandle(raw['hin']),
        _parseHandle(raw['hout']),
      ));
    }
    if (nodes.length < 2) return const [];
    final points = <Offset>[nodes.first.point];
    for (var i = 0; i + 1 < nodes.length; i++) {
      final a = nodes[i];
      final b = nodes[i + 1];
      if (a.hout != null && b.hin != null) {
        // Bézier kubik: P0=a, P1=a.hout, P2=b.hin, P3=b.
        for (var step = 1; step <= 12; step++) {
          final t = step / 12;
          points.add(_cubic(a.point, a.hout!, b.hin!, b.point, t));
        }
      } else {
        points.add(b.point);
      }
    }
    return points;
  }

  static Offset? _parseHandle(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    final x = (raw['x'] as num?)?.toDouble();
    final y = (raw['y'] as num?)?.toDouble();
    if (x == null || y == null || !x.isFinite || !y.isFinite) return null;
    return Offset(x, y);
  }

  static Offset _cubic(Offset p0, Offset p1, Offset p2, Offset p3, double t) {
    final u = 1 - t;
    final a = u * u * u;
    final b = 3 * u * u * t;
    final c = 3 * u * t * t;
    final d = t * t * t;
    return Offset(
      a * p0.dx + b * p1.dx + c * p2.dx + d * p3.dx,
      a * p0.dy + b * p1.dy + c * p2.dy + d * p3.dy,
    );
  }

  /// Kenali 4 titik yang membentuk persegi sejajar sumbu.
  static Rect? _asAxisAlignedRect(List<Offset> points) {
    if (points.length != 4) return null;
    final xs = points.map((p) => p.dx).toSet();
    final ys = points.map((p) => p.dy).toSet();
    if (xs.length != 2 || ys.length != 2) return null;
    final xList = xs.toList()..sort();
    final yList = ys.toList()..sort();
    return Rect.fromLTRB(xList[0], yList[0], xList[1], yList[1]);
  }

  /// Parse warna hex web: "#RGB", "#RRGGBB", "#RRGGBBAA" (gaya CSS:
  /// alfa di belakang, diubah ke ARGB ala Flutter).
  static Color? _parseHexColor(String? hex) {
    if (hex == null) return null;
    var h = hex.trim();
    if (h.startsWith('#')) h = h.substring(1);
    if (h.length == 3) {
      h = h.split('').map((c) => '$c$c').join();
    }
    if (h.length == 6) h = 'FF$h';
    if (h.length == 8) {
      // #RRGGBBAA -> #AARRGGBB.
      h = h.substring(6) + h.substring(0, 6);
    }
    if (h.length != 8) return null;
    final value = int.tryParse(h, radix: 16);
    if (value == null) return null;
    return Color(value);
  }

  static num _clampNum(dynamic value, num min, num max, num fallback) {
    final n = value is num ? value : fallback;
    if (!n.isFinite) return fallback;
    return n.clamp(min, max);
  }
}

class _WebNode {
  _WebNode(this.point, this.hin, this.hout);

  final Offset point;
  final Offset? hin;
  final Offset? hout;
}
