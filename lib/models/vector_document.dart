import 'dart:ui';

import 'layer.dart';
import 'vector_shape.dart';

/// Dokumen gambar vektor: satu proyek.
///
/// Format JSON dokumen ini dipakai untuk:
/// - penyimpanan lokal ([ProjectStorage]),
/// - hasil import proyek web lama ([WebProjectImporter]).
///
/// Bidang kanvas mengikuti web app lama (canvasColor/canvasW/canvasH)
/// supaya migrasi bisa memindahkan ukuran & warna kanvas apa adanya.
class VectorDocument {
  VectorDocument({
    required this.id,
    required this.name,
    this.canvasColor = const Color(0xFFFFFFFF),
    this.canvasWidth = 800,
    this.canvasHeight = 600,
    List<VectorLayer>? layers,
    List<VectorShape>? shapes,
    String? activeLayerId,
    DateTime? updatedAt,
  })  : layers = layers ?? <VectorLayer>[],
        shapes = shapes ?? <VectorShape>[],
        activeLayerId = activeLayerId ??
            (layers != null && layers.isNotEmpty ? layers.first.id : null),
        updatedAt = updatedAt ?? DateTime.now();

  final String id;
  final String name;

  /// Warna latar kanvas (hex #RRGGBB di web app lama).
  final Color canvasColor;

  /// Ukuran kanvas dalam satuan dokumen (web app: 16..8000).
  final double canvasWidth;
  final double canvasHeight;

  /// Lapisan, urutan pertama = paling bawah.
  final List<VectorLayer> layers;

  /// Bentuk, urutan pertama = paling bawah (digambar lebih dulu).
  final List<VectorShape> shapes;

  final String? activeLayerId;
  final DateTime updatedAt;

  /// Layer aktif; fallback ke layer pertama bila id tidak ditemukan.
  VectorLayer? get activeLayer {
    if (layers.isEmpty) return null;
    for (final l in layers) {
      if (l.id == activeLayerId) return l;
    }
    return layers.first;
  }

  /// Bentuk-bentuk pada satu layer, sesuai urutan gambar.
  List<VectorShape> shapesInLayer(String layerId) {
    return shapes.where((s) => s.layerId == layerId).toList(growable: false);
  }

  VectorDocument copyWith({
    String? id,
    String? name,
    Color? canvasColor,
    double? canvasWidth,
    double? canvasHeight,
    List<VectorLayer>? layers,
    List<VectorShape>? shapes,
    String? activeLayerId,
    DateTime? updatedAt,
  }) {
    return VectorDocument(
      id: id ?? this.id,
      name: name ?? this.name,
      canvasColor: canvasColor ?? this.canvasColor,
      canvasWidth: canvasWidth ?? this.canvasWidth,
      canvasHeight: canvasHeight ?? this.canvasHeight,
      layers: layers ?? List<VectorLayer>.from(this.layers),
      shapes: shapes ?? List<VectorShape>.from(this.shapes),
      activeLayerId: activeLayerId ?? this.activeLayerId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'canvasColor': canvasColor.toARGB32(),
      'canvasWidth': canvasWidth,
      'canvasHeight': canvasHeight,
      'layers': layers.map((l) => l.toJson()).toList(growable: false),
      'shapes': shapes.map((s) => s.toJson()).toList(growable: false),
      'activeLayerId': activeLayerId,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory VectorDocument.fromJson(Map<String, dynamic> json) {
    final rawLayers = json['layers'] as List? ?? const [];
    final layers = <VectorLayer>[];
    for (final l in rawLayers) {
      if (l is Map<String, dynamic>) {
        try {
          final layer = VectorLayer.fromJson(l);
          if (layer.id.isNotEmpty) layers.add(layer);
        } catch (_) {
          // Layer rusak dilewati, dokumen tetap bisa dibuka.
        }
      }
    }
    final rawShapes = json['shapes'] as List? ?? const [];
    final shapes = <VectorShape>[];
    for (final s in rawShapes) {
      if (s is Map<String, dynamic>) {
        try {
          final shape = VectorShape.fromJson(s);
          if (shape.id.isNotEmpty && shape.points.isNotEmpty) {
            shapes.add(shape);
          }
        } catch (_) {
          // Bentuk rusak dilewati, dokumen tetap bisa dibuka.
        }
      }
    }
    return VectorDocument(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Proyek',
      canvasColor:
          Color((json['canvasColor'] as num? ?? 0xFFFFFFFF).toInt()),
      canvasWidth: (json['canvasWidth'] as num? ?? 800).toDouble(),
      canvasHeight: (json['canvasHeight'] as num? ?? 600).toDouble(),
      layers: layers,
      shapes: shapes,
      activeLayerId: json['activeLayerId'] as String?,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num? ?? 0).toInt(),
      ),
    );
  }

  /// Dokumen kosong baru dengan satu layer "Gambar".
  factory VectorDocument.empty({required String id, required String name}) {
    final layer = VectorLayer(id: 'layer-1', name: 'Gambar');
    return VectorDocument(
      id: id,
      name: name,
      layers: <VectorLayer>[layer],
      activeLayerId: layer.id,
    );
  }
}
