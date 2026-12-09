import 'dart:typed_data';
import 'dart:ui' as ui;

import '../models/vector_document.dart';
import 'vector_canvas.dart';

/// Ekspor dokumen menjadi PNG.
///
/// Dokumen dilukis ulang dengan [paintDocument] ke gambar raster
/// sebesar ukuran kanvas dokumen (dikalikan [pixelScale]), lalu
/// dikodekan sebagai PNG. Grid tidak ikut digambar ulang di sini —
/// [paintDocument] menggambar grid tipis; untuk ekspor, grid
/// dilewati dengan melukis langsung bentuk-bentuknya saja.
Future<Uint8List?> exportDocumentPng(
  VectorDocument doc, {
  double pixelScale = 2,
}) async {
  final width = (doc.canvasWidth * pixelScale).round();
  final height = (doc.canvasHeight * pixelScale).round();
  if (width <= 0 || height <= 0) return null;

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.scale(pixelScale);
  canvas.translate(doc.canvasWidth / 2, doc.canvasHeight / 2);

  // Latar + bentuk saja (tanpa grid, tanpa garis seleksi).
  canvas.drawRect(
    ui.Rect.fromCenter(
      center: ui.Offset.zero,
      width: doc.canvasWidth,
      height: doc.canvasHeight,
    ),
    ui.Paint()..color = doc.canvasColor,
  );
  final visibleLayers = <String>{
    for (final l in doc.layers)
      if (l.visible) l.id,
  };
  for (final shape in doc.shapes) {
    if (!visibleLayers.contains(shape.layerId)) continue;
    paintShape(canvas, shape);
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes?.buffer.asUint8List();
}
