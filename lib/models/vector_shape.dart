import 'dart:ui';

/// Jenis bentuk vektor yang didukung skeleton ini.
///
/// Bentuk disimpan sebagai polyline (daftar titik). Jalur Bézier dari
/// web app lama di-flatten jadi polyline saat migrasi, lihat
/// lib/migration/web_project_import.dart.
enum VectorShapeKind {
  /// Jalur bebas: polyline terbuka atau tertutup.
  path,

  /// Persegi (termasuk persegi panjang).
  rectangle,

  /// Elips (termasuk lingkaran).
  ellipse,
}

/// Satu bentuk vektor di atas kanvas.
///
/// Koordinat memakai sistem kanvas dokumen: titik (0,0) adalah tengah
/// kanvas, sumbu x ke kanan, sumbu y ke bawah — sama seperti web app
/// lama, supaya migrasi tidak perlu menggeser koordinat.
class VectorShape {
  VectorShape({
    required this.id,
    required this.layerId,
    required this.kind,
    required this.points,
    this.closed = false,
    this.fillColor = const Color(0xFF2F7DF6),
    this.strokeColor = const Color(0xFF17263B),
    this.strokeWidth = 3,
    this.opacity = 1,
    this.name = 'Bentuk',
  });

  final String id;

  /// id layer pemilik bentuk ini.
  final String layerId;
  final VectorShapeKind kind;

  /// Titik-titik bentuk.
  ///
  /// - [VectorShapeKind.path]: semua titik polyline (absolut).
  /// - [VectorShapeKind.rectangle] / [VectorShapeKind.ellipse]: tepat
  ///   dua titik — sudut kiri-atas dan kanan-bawah kotak pembatas.
  final List<Offset> points;

  /// True bila jalur tertutup (diisi).
  final bool closed;

  final Color fillColor;
  final Color strokeColor;
  final double strokeWidth;
  final double opacity;
  final String name;

  /// Kotak pembatas bentuk, dipakai hit-test & seleksi.
  Rect get bounds {
    if (points.isEmpty) return Rect.zero;
    var minX = points.first.dx;
    var minY = points.first.dy;
    var maxX = points.first.dx;
    var maxY = points.first.dy;
    for (final p in points) {
      if (p.dx < minX) minX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy > maxY) maxY = p.dy;
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  VectorShape copyWith({
    String? id,
    String? layerId,
    VectorShapeKind? kind,
    List<Offset>? points,
    bool? closed,
    Color? fillColor,
    Color? strokeColor,
    double? strokeWidth,
    double? opacity,
    String? name,
  }) {
    return VectorShape(
      id: id ?? this.id,
      layerId: layerId ?? this.layerId,
      kind: kind ?? this.kind,
      points: points ?? List<Offset>.from(this.points),
      closed: closed ?? this.closed,
      fillColor: fillColor ?? this.fillColor,
      strokeColor: strokeColor ?? this.strokeColor,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      opacity: opacity ?? this.opacity,
      name: name ?? this.name,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'layerId': layerId,
      'kind': kind.name,
      'points': points
          .map((p) => <double>[p.dx, p.dy])
          .toList(growable: false),
      'closed': closed,
      'fillColor': fillColor.toARGB32(),
      'strokeColor': strokeColor.toARGB32(),
      'strokeWidth': strokeWidth,
      'opacity': opacity,
      'name': name,
    };
  }

  factory VectorShape.fromJson(Map<String, dynamic> json) {
    final kindRaw = json['kind'] as String? ?? 'path';
    final kind = VectorShapeKind.values.firstWhere(
      (k) => k.name == kindRaw,
      orElse: () => VectorShapeKind.path,
    );
    final rawPoints = json['points'] as List? ?? const [];
    final points = <Offset>[];
    for (final p in rawPoints) {
      if (p is List && p.length >= 2) {
        final x = (p[0] as num?)?.toDouble();
        final y = (p[1] as num?)?.toDouble();
        if (x != null && y != null && x.isFinite && y.isFinite) {
          points.add(Offset(x, y));
        }
      }
    }
    return VectorShape(
      id: json['id'] as String? ?? '',
      layerId: json['layerId'] as String? ?? '',
      kind: kind,
      points: points,
      closed: json['closed'] as bool? ?? false,
      fillColor: Color((json['fillColor'] as num? ?? 0xFF2F7DF6).toInt()),
      strokeColor:
          Color((json['strokeColor'] as num? ?? 0xFF17263B).toInt()),
      strokeWidth: (json['strokeWidth'] as num? ?? 3).toDouble(),
      opacity: (json['opacity'] as num? ?? 1).toDouble().clamp(0, 1).toDouble(),
      name: json['name'] as String? ?? 'Bentuk',
    );
  }
}
