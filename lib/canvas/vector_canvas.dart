import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/vector_document.dart';
import '../models/vector_shape.dart';
import '../state/document_controller.dart';
import '../tools/tool.dart';

/// Melukis seluruh isi dokumen dalam koordinat dokumen (0,0 = tengah
/// kanvas). Dipakai kanvas interaktif maupun ekspor PNG.
void paintDocument(ui.Canvas canvas, VectorDocument doc) {
  // Latar kanvas.
  final bgRect = Rect.fromCenter(
    center: Offset.zero,
    width: doc.canvasWidth,
    height: doc.canvasHeight,
  );
  canvas.drawRect(
    bgRect,
    Paint()..color = doc.canvasColor,
  );

  // Grid tipis (membantu posisi, seperti web app lama).
  const gridStep = 25.0;
  final gridPaint = Paint()
    ..color = const Color(0x14000000)
    ..strokeWidth = 1;
  final left = -doc.canvasWidth / 2;
  final top = -doc.canvasHeight / 2;
  for (var x = left; x <= -left; x += gridStep) {
    canvas.drawLine(Offset(x, top), Offset(x, -top), gridPaint);
  }
  for (var y = top; y <= -top; y += gridStep) {
    canvas.drawLine(Offset(left, y), Offset(-left, y), gridPaint);
  }

  // Bentuk per layer (urutan layer = urutan gambar).
  final visibleLayers = <String>{
    for (final l in doc.layers)
      if (l.visible) l.id,
  };
  for (final shape in doc.shapes) {
    if (!visibleLayers.contains(shape.layerId)) continue;
    paintShape(canvas, shape);
  }
}

/// Melukis satu bentuk (tanpa seleksi).
void paintShape(ui.Canvas canvas, VectorShape shape) {
  if (shape.points.isEmpty) return;
  final fillPaint = Paint()
    ..color = shape.fillColor.withValues(alpha: shape.opacity)
    ..style = PaintingStyle.fill;
  final strokePaint = Paint()
    ..color = shape.strokeColor.withValues(alpha: shape.opacity)
    ..style = PaintingStyle.stroke
    ..strokeWidth = shape.strokeWidth
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  switch (shape.kind) {
    case VectorShapeKind.path:
      final path = Path()..moveTo(shape.points.first.dx, shape.points.first.dy);
      for (var i = 1; i < shape.points.length; i++) {
        path.lineTo(shape.points[i].dx, shape.points[i].dy);
      }
      if (shape.closed) path.close();
      if (shape.closed) canvas.drawPath(path, fillPaint);
      if (shape.strokeWidth > 0) canvas.drawPath(path, strokePaint);
    case VectorShapeKind.rectangle:
      if (shape.points.length < 2) return;
      final rect = Rect.fromPoints(shape.points[0], shape.points[1]);
      canvas.drawRect(rect, fillPaint);
      if (shape.strokeWidth > 0) canvas.drawRect(rect, strokePaint);
    case VectorShapeKind.ellipse:
      if (shape.points.length < 2) return;
      final rect = Rect.fromPoints(shape.points[0], shape.points[1]);
      canvas.drawOval(rect, fillPaint);
      if (shape.strokeWidth > 0) canvas.drawOval(rect, strokePaint);
  }
}

class _VectorDocumentPainter extends CustomPainter {
  _VectorDocumentPainter({
    required this.document,
    required this.selectedIds,
    required this.viewScale,
    required this.viewOffset,
    this.preview,
  });

  final VectorDocument document;
  final Set<String> selectedIds;
  final double viewScale;
  final Offset viewOffset;

  /// Bentuk yang sedang digambar (pratinjau, belum masuk dokumen).
  final VectorShape? preview;

  @override
  void paint(ui.Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(viewOffset.dx, viewOffset.dy);
    canvas.scale(viewScale);
    paintDocument(canvas, document);
    if (preview != null) paintShape(canvas, preview!);

    // Garis seleksi di sekeliling bentuk terpilih.
    final selectPaint = Paint()
      ..color = const Color(0xFF2F7DF6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / viewScale;
    for (final shape in document.shapes) {
      if (!selectedIds.contains(shape.id)) continue;
      canvas.drawRect(shape.bounds, selectPaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_VectorDocumentPainter old) {
    return old.document != document ||
        old.selectedIds != selectedIds ||
        old.viewScale != viewScale ||
        old.viewOffset != viewOffset ||
        old.preview != preview;
  }
}

/// Kanvas gambar: tampilkan dokumen + tangani gestur.
///
/// - 1 jari + alat pen/rectangle/ellipse: gambar bentuk baru.
/// - 1 jari + alat select: pilih & geser bentuk.
/// - 2 jari: cubit untuk zoom, seret untuk geser tampilan.
class VectorCanvas extends StatefulWidget {
  const VectorCanvas({super.key, required this.controller});

  final DocumentController controller;

  @override
  State<VectorCanvas> createState() => _VectorCanvasState();
}

class _VectorCanvasState extends State<VectorCanvas> {
  double _scale = 1;
  Offset _offset = Offset.zero;
  bool _viewInit = false;

  // Keadaan gambar yang sedang berlangsung.
  List<Offset>? _penPoints;
  Offset? _shapeAnchor;
  Offset? _shapeCurrent;

  // Keadaan gestur tampilan (cubit/geser).
  double _startScale = 1;
  Offset _startOffset = Offset.zero;
  Offset _startFocal = Offset.zero;

  // Keadaan geser bentuk terpilih.
  String? _dragShapeId;
  Offset? _lastDocPoint;
  bool _moveHistoryPushed = false;

  DocumentController get _c => widget.controller;

  Offset _toDoc(Offset local) => (local - _offset) / _scale;

  void _initView(Size size) {
    if (_viewInit) return;
    _viewInit = true;
    final doc = _c.document;
    final fit = (size.width / doc.canvasWidth)
        .clamp(0.05, 2.0)
        .toDouble();
    final fitH = (size.height / doc.canvasHeight).clamp(0.05, 2.0).toDouble();
    _scale = (fit < fitH ? fit : fitH) * 0.9;
    _offset = Offset(size.width / 2, size.height / 2);
  }

  /// Bentuk paling atas di posisi [docPoint], atau null.
  VectorShape? _hitTest(Offset docPoint) {
    const tolerance = 10.0;
    final doc = _c.document;
    final visibleLayers = <String>{
      for (final l in doc.layers)
        if (l.visible && !l.locked) l.id,
    };
    for (var i = doc.shapes.length - 1; i >= 0; i--) {
      final shape = doc.shapes[i];
      if (!visibleLayers.contains(shape.layerId)) continue;
      final bounds = shape.bounds.inflate(tolerance / _scale);
      if (!bounds.contains(docPoint)) continue;
      if (shape.kind == VectorShapeKind.path && !shape.closed) {
        // Jalur terbuka: harus dekat dengan salah satu ruas garis.
        var near = false;
        for (var j = 0; j + 1 < shape.points.length; j++) {
          if (_distToSegment(docPoint, shape.points[j], shape.points[j + 1]) <
              tolerance / _scale) {
            near = true;
            break;
          }
        }
        if (!near) continue;
      }
      return shape;
    }
    return null;
  }

  double _distToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.distanceSquared;
    if (len2 == 0) return (p - a).distance;
    var t = ((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2;
    t = t.clamp(0, 1);
    return (p - (a + ab * t)).distance;
  }

  VectorShape? get _preview {
    final doc = _c.document;
    final layerId = doc.activeLayer?.id ?? '';
    if (_penPoints != null && _penPoints!.length >= 2) {
      return VectorShape(
        id: 'preview',
        layerId: layerId,
        kind: VectorShapeKind.path,
        points: List<Offset>.from(_penPoints!),
        fillColor: _c.fillColor,
        strokeColor: _c.strokeColor,
        strokeWidth: _c.strokeWidth,
      );
    }
    if (_shapeAnchor != null && _shapeCurrent != null) {
      final kind = _c.tool == VectorTool.rectangle
          ? VectorShapeKind.rectangle
          : VectorShapeKind.ellipse;
      return VectorShape(
        id: 'preview',
        layerId: layerId,
        kind: kind,
        points: <Offset>[_shapeAnchor!, _shapeCurrent!],
        closed: true,
        fillColor: _c.fillColor,
        strokeColor: _c.strokeColor,
        strokeWidth: _c.strokeWidth,
      );
    }
    return null;
  }

  void _onScaleStart(ScaleStartDetails details) {
    _startScale = _scale;
    _startOffset = _offset;
    _startFocal = details.localFocalPoint;
    if (details.pointerCount == 1) {
      final docPoint = _toDoc(details.localFocalPoint);
      switch (_c.tool) {
        case VectorTool.pen:
          _penPoints = <Offset>[docPoint];
        case VectorTool.rectangle:
        case VectorTool.ellipse:
          _shapeAnchor = docPoint;
          _shapeCurrent = docPoint;
        case VectorTool.select:
          final hit = _hitTest(docPoint);
          if (hit != null) {
            _dragShapeId = hit.id;
            _lastDocPoint = docPoint;
            _moveHistoryPushed = false;
            _c.selectShape(hit.id);
          } else {
            _c.selectShape(null);
            _dragShapeId = null;
          }
      }
    }
    setState(() {});
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (details.pointerCount >= 2) {
      // Batalkan gambar yang sedang berlangsung bila jari kedua masuk.
      if (_penPoints != null || _shapeAnchor != null || _dragShapeId != null) {
        _penPoints = null;
        _shapeAnchor = null;
        _shapeCurrent = null;
        _dragShapeId = null;
      }
      final newScale = (_startScale * details.scale).clamp(0.2, 8.0);
      _scale = newScale;
      _offset = details.localFocalPoint -
          (_startFocal - _startOffset) * (newScale / _startScale);
      setState(() {});
      return;
    }
    // Satu jari: aksi alat.
    final docPoint = _toDoc(details.localFocalPoint);
    switch (_c.tool) {
      case VectorTool.pen:
        if (_penPoints == null) return;
        final last = _penPoints!.last;
        if ((docPoint - last).distance > 2 / _scale) {
          _penPoints!.add(docPoint);
          setState(() {});
        }
      case VectorTool.rectangle:
      case VectorTool.ellipse:
        if (_shapeAnchor == null) return;
        _shapeCurrent = docPoint;
        setState(() {});
      case VectorTool.select:
        if (_dragShapeId == null || _lastDocPoint == null) return;
        final delta = docPoint - _lastDocPoint!;
        if (delta.distance > 0) {
          // Satu seret = satu langkah undo: snapshot dicatat sekali
          // pada gerakan pertama, bukan pada setiap frame.
          if (!_moveHistoryPushed) {
            _c.beginMove();
            _moveHistoryPushed = true;
          }
          _c.moveShape(_dragShapeId!, delta);
          _lastDocPoint = docPoint;
        }
    }
  }

  void _onScaleEnd(ScaleEndDetails details) {
    final doc = _c.document;
    final layerId = doc.activeLayer?.id ?? '';
    if (_penPoints != null && _penPoints!.length >= 2) {
      _c.addShape(VectorShape(
        id: _c.newShapeId(),
        layerId: layerId,
        kind: VectorShapeKind.path,
        points: List<Offset>.from(_penPoints!),
        fillColor: _c.fillColor,
        strokeColor: _c.strokeColor,
        strokeWidth: _c.strokeWidth,
        name: 'Jalur',
      ));
    } else if (_shapeAnchor != null && _shapeCurrent != null) {
      final rect = Rect.fromPoints(_shapeAnchor!, _shapeCurrent!);
      if (rect.width.abs() > 4 / _scale && rect.height.abs() > 4 / _scale) {
        final kind = _c.tool == VectorTool.rectangle
            ? VectorShapeKind.rectangle
            : VectorShapeKind.ellipse;
        _c.addShape(VectorShape(
          id: _c.newShapeId(),
          layerId: layerId,
          kind: kind,
          points: <Offset>[rect.topLeft, rect.bottomRight],
          closed: true,
          fillColor: _c.fillColor,
          strokeColor: _c.strokeColor,
          strokeWidth: _c.strokeWidth,
          name: kind == VectorShapeKind.rectangle ? 'Persegi' : 'Elips',
        ));
      }
    }
    _penPoints = null;
    _shapeAnchor = null;
    _shapeCurrent = null;
    _dragShapeId = null;
    _lastDocPoint = null;
    _moveHistoryPushed = false;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (!_viewInit) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _initView(size));
          });
        }
        return GestureDetector(
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
          onScaleEnd: _onScaleEnd,
          child: Container(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            child: ListenableBuilder(
              listenable: _c,
              builder: (context, _) {
                return CustomPaint(
                  size: size,
                  painter: _VectorDocumentPainter(
                    document: _c.document,
                    selectedIds: _c.selectedShapeIds,
                    viewScale: _scale,
                    viewOffset: _offset,
                    preview: _preview,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
