import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../models/layer.dart';
import '../models/vector_document.dart';
import '../models/vector_shape.dart';
import '../tools/tool.dart';

String _newId(String prefix) {
  final now = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final rnd = math.Random().nextInt(1 << 20).toRadixString(36);
  return '$prefix$now$rnd';
}

/// Warna default gaya gambar baru (sama seperti web app lama).
const defaultFillColor = Color(0xFF2F7DF6);
const defaultStrokeColor = Color(0xFF17263B);

/// State dokumen + undo/redo untuk editor.
///
/// Undo/redo memakai snapshot JSON dokumen (maks 50 langkah). Ini
/// sederhana dan cukup untuk skeleton; riwayat tidak ikut disimpan
/// ke berkas proyek.
class DocumentController extends ChangeNotifier {
  DocumentController(VectorDocument document) : _document = document;

  VectorDocument _document;
  VectorDocument get document => _document;

  VectorTool _tool = VectorTool.select;
  VectorTool get tool => _tool;

  Color _fillColor = defaultFillColor;
  Color get fillColor => _fillColor;

  Color _strokeColor = defaultStrokeColor;
  Color get strokeColor => _strokeColor;

  double _strokeWidth = 3;
  double get strokeWidth => _strokeWidth;

  /// id bentuk yang sedang dipilih (boleh lebih dari satu).
  final Set<String> selectedShapeIds = <String>{};

  final List<String> _undoStack = <String>[];
  final List<String> _redoStack = <String>[];

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void _pushHistory() {
    _undoStack.add(jsonEncode(_document.toJson()));
    if (_undoStack.length > 50) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _applySnapshot(String snapshot) {
    final map = jsonDecode(snapshot) as Map<String, dynamic>;
    _document = VectorDocument.fromJson(map);
    selectedShapeIds.removeWhere(
      (id) => !_document.shapes.any((s) => s.id == id),
    );
  }

  void undo() {
    if (!canUndo) return;
    _redoStack.add(jsonEncode(_document.toJson()));
    _applySnapshot(_undoStack.removeLast());
    notifyListeners();
  }

  void redo() {
    if (!canRedo) return;
    _undoStack.add(jsonEncode(_document.toJson()));
    _applySnapshot(_redoStack.removeLast());
    notifyListeners();
  }

  void setTool(VectorTool tool) {
    if (_tool == tool) return;
    _tool = tool;
    if (tool != VectorTool.select) selectedShapeIds.clear();
    notifyListeners();
  }

  void setFillColor(Color color) {
    _fillColor = color;
    _applyStyleToSelection(fillColor: color);
    notifyListeners();
  }

  void setStrokeColor(Color color) {
    _strokeColor = color;
    _applyStyleToSelection(strokeColor: color);
    notifyListeners();
  }

  void setStrokeWidth(double width) {
    _strokeWidth = width;
    _applyStyleToSelection(strokeWidth: width);
    notifyListeners();
  }

  void _applyStyleToSelection({
    Color? fillColor,
    Color? strokeColor,
    double? strokeWidth,
  }) {
    if (selectedShapeIds.isEmpty) return;
    _pushHistory();
    final shapes = _document.shapes.map((s) {
      if (!selectedShapeIds.contains(s.id)) return s;
      return s.copyWith(
        fillColor: fillColor ?? s.fillColor,
        strokeColor: strokeColor ?? s.strokeColor,
        strokeWidth: strokeWidth ?? s.strokeWidth,
      );
    }).toList(growable: false);
    _document = _document.copyWith(shapes: shapes);
  }

  /// Tambah bentuk baru (dipakai alat pen/rectangle/ellipse).
  void addShape(VectorShape shape) {
    _pushHistory();
    final shapes = List<VectorShape>.from(_document.shapes)..add(shape);
    _document = _document.copyWith(shapes: shapes);
    selectedShapeIds
      ..clear()
      ..add(shape.id);
    notifyListeners();
  }

  /// Pindah satu bentuk sejauh [delta] (dalam koordinat dokumen).
  void moveShape(String shapeId, Offset delta) {
    final index = _document.shapes.indexWhere((s) => s.id == shapeId);
    if (index < 0) return;
    final shape = _document.shapes[index];
    final moved = shape.copyWith(
      points: shape.points.map((p) => p + delta).toList(growable: false),
    );
    final shapes = List<VectorShape>.from(_document.shapes);
    shapes[index] = moved;
    _document = _document.copyWith(shapes: shapes);
    notifyListeners();
  }

  /// Catat satu langkah undo sebelum drag dimulai (supaya satu seret
  /// = satu langkah undo, bukan puluhan).
  void beginMove() => _pushHistory();

  void selectShape(String? shapeId) {
    selectedShapeIds.clear();
    if (shapeId != null) selectedShapeIds.add(shapeId);
    notifyListeners();
  }

  void deleteSelected() {
    if (selectedShapeIds.isEmpty) return;
    _pushHistory();
    final shapes = _document.shapes
        .where((s) => !selectedShapeIds.contains(s.id))
        .toList(growable: false);
    _document = _document.copyWith(shapes: shapes);
    selectedShapeIds.clear();
    notifyListeners();
  }

  void addLayer() {
    _pushHistory();
    final layer = VectorLayer(
      id: _newId('layer-'),
      name: 'Lapisan ${_document.layers.length + 1}',
    );
    final layers = List<VectorLayer>.from(_document.layers)..add(layer);
    _document = _document.copyWith(
      layers: layers,
      activeLayerId: layer.id,
    );
    notifyListeners();
  }

  void removeLayer(String layerId) {
    if (_document.layers.length <= 1) return;
    _pushHistory();
    final layers = _document.layers
        .where((l) => l.id != layerId)
        .toList(growable: false);
    final shapes = _document.shapes
        .where((s) => s.layerId != layerId)
        .toList(growable: false);
    final activeId = _document.activeLayerId == layerId
        ? layers.first.id
        : _document.activeLayerId;
    _document = _document.copyWith(
      layers: layers,
      shapes: shapes,
      activeLayerId: activeId,
    );
    selectedShapeIds.clear();
    notifyListeners();
  }

  void setActiveLayer(String layerId) {
    if (_document.activeLayerId == layerId) return;
    _document = _document.copyWith(activeLayerId: layerId);
    notifyListeners();
  }

  void toggleLayerVisible(String layerId) {
    _pushHistory();
    final layers = _document.layers.map((l) {
      if (l.id != layerId) return l;
      return l.copyWith(visible: !l.visible);
    }).toList(growable: false);
    _document = _document.copyWith(layers: layers);
    notifyListeners();
  }

  void toggleLayerLocked(String layerId) {
    _pushHistory();
    final layers = _document.layers.map((l) {
      if (l.id != layerId) return l;
      return l.copyWith(locked: !l.locked);
    }).toList(growable: false);
    _document = _document.copyWith(layers: layers);
    notifyListeners();
  }

  /// Ganti seluruh dokumen (buka proyek / import / proyek baru).
  void loadDocument(VectorDocument document) {
    _document = document;
    _undoStack.clear();
    _redoStack.clear();
    selectedShapeIds.clear();
    _tool = VectorTool.select;
    notifyListeners();
  }

  String newShapeId() => _newId('shape-');
  String newDocumentId() => _newId('p');

  /// Dokumen siap simpan (updatedAt diperbarui).
  VectorDocument get documentForSave =>
      _document.copyWith(updatedAt: DateTime.now());
}
