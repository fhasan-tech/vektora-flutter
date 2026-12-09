import 'dart:ui';

/// Satu lapisan (layer) dalam dokumen.
///
/// Skema ini mengikuti layer web app lama: id, name, visible, locked,
/// color, expanded.
class VectorLayer {
  VectorLayer({
    required this.id,
    required this.name,
    this.visible = true,
    this.locked = false,
    this.color = const Color(0xFF2F7DF6),
    this.expanded = true,
  });

  final String id;
  final String name;
  final bool visible;
  final bool locked;

  /// Warna penanda layer (hanya penanda di panel, bukan warna gambar).
  final Color color;

  /// True bila grup layer sedang terbuka di panel (skeleton: selalu
  /// true, disimpan untuk kompatibilitas dengan format lama).
  final bool expanded;

  VectorLayer copyWith({
    String? id,
    String? name,
    bool? visible,
    bool? locked,
    Color? color,
    bool? expanded,
  }) {
    return VectorLayer(
      id: id ?? this.id,
      name: name ?? this.name,
      visible: visible ?? this.visible,
      locked: locked ?? this.locked,
      color: color ?? this.color,
      expanded: expanded ?? this.expanded,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'visible': visible,
      'locked': locked,
      'color': color.toARGB32(),
      'expanded': expanded,
    };
  }

  factory VectorLayer.fromJson(Map<String, dynamic> json) {
    return VectorLayer(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Lapisan',
      visible: json['visible'] as bool? ?? true,
      locked: json['locked'] as bool? ?? false,
      color: Color((json['color'] as num? ?? 0xFF2F7DF6).toInt()),
      expanded: json['expanded'] as bool? ?? true,
    );
  }
}
