import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../canvas/export_png.dart';
import '../canvas/vector_canvas.dart';
import '../state/document_controller.dart';
import '../storage/project_storage.dart';
import '../tools/tool.dart';

/// Layar editor: kanvas + toolbar alat + panel layer.
///
/// Mobile-first: toolbar di bawah, panel layer sebagai drawer kanan
/// (geser dari tepi kanan) supaya kanvas tetap lega di HP.
class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    required this.controller,
    required this.storage,
  });

  final DocumentController controller;
  final ProjectStorage storage;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  bool _saving = false;

  DocumentController get _c => widget.controller;

  static const _palette = <Color>[
    Color(0xFF2F7DF6), // biru (default web app)
    Color(0xFFFFD23E), // kuning (fill2 default web app)
    Color(0xFF17263B), // tinta gelap (stroke default web app)
    Color(0xFFE64980),
    Color(0xFF12B886),
    Color(0xFFF59F00),
    Color(0xFF7950F2),
    Color(0xFFFFFFFF),
    Color(0xFF000000),
  ];

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    await widget.storage.saveProject(_c.documentForSave);
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Proyek disimpan di perangkat ini')),
    );
  }

  Future<void> _exportPng() async {
    final bytes = await exportDocumentPng(_c.document);
    if (bytes == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ekspor PNG gagal')),
      );
      return;
    }
    final dir = await getApplicationDocumentsDirectory();
    final file = File(
      '${dir.path}/vektora-${_c.document.id}.png',
    );
    await file.writeAsBytes(bytes);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('PNG disimpan: ${file.path}')),
    );
  }

  Widget _toolButton(VectorTool tool, IconData icon, String label) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final active = _c.tool == tool;
        return IconButton(
          icon: Icon(icon),
          tooltip: label,
          isSelected: active,
          selectedIcon: Icon(icon, color: Theme.of(context).colorScheme.onPrimary),
          style: active
              ? IconButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                )
              : null,
          onPressed: () => _c.setTool(tool),
        );
      },
    );
  }

  Widget _colorChip(Color color, bool isFill) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final current = isFill ? _c.fillColor : _c.strokeColor;
        final selected = current.toARGB32() == color.toARGB32();
        return GestureDetector(
          onTap: () {
            if (isFill) {
              _c.setFillColor(color);
            } else {
              _c.setStrokeColor(color);
            }
          },
          child: Container(
            width: 28,
            height: 28,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
                width: selected ? 3 : 1,
              ),
            ),
          ),
        );
      },
    );
  }

  void _openLayersDrawer() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => _LayersPanel(controller: _c),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final doc = _c.document;
        return Scaffold(
          appBar: AppBar(
            title: Text(doc.name),
            actions: <Widget>[
              IconButton(
                icon: const Icon(Icons.undo),
                tooltip: 'Urungkan',
                onPressed: _c.canUndo ? _c.undo : null,
              ),
              IconButton(
                icon: const Icon(Icons.redo),
                tooltip: 'Ulangi',
                onPressed: _c.canRedo ? _c.redo : null,
              ),
              IconButton(
                icon: const Icon(Icons.layers_outlined),
                tooltip: 'Lapisan',
                onPressed: _openLayersDrawer,
              ),
              IconButton(
                icon: const Icon(Icons.image_outlined),
                tooltip: 'Ekspor PNG',
                onPressed: _exportPng,
              ),
              IconButton(
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                tooltip: 'Simpan',
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
          body: Column(
            children: <Widget>[
              Expanded(child: VectorCanvas(controller: _c)),
              _BottomBar(
                controller: _c,
                palette: _palette,
                toolButton: _toolButton,
                colorChip: _colorChip,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Bar bawah: alat + warna isi/garis + ketebalan garis.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.controller,
    required this.palette,
    required this.toolButton,
    required this.colorChip,
  });

  final DocumentController controller;
  final List<Color> palette;
  final Widget Function(VectorTool, IconData, String) toolButton;
  final Widget Function(Color, bool) colorChip;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
            top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                toolButton(VectorTool.select, Icons.near_me_outlined, 'Pilih'),
                toolButton(VectorTool.pen, Icons.gesture_outlined, 'Pen'),
                toolButton(
                  VectorTool.rectangle,
                  Icons.rectangle_outlined,
                  'Persegi',
                ),
                toolButton(VectorTool.ellipse, Icons.circle_outlined, 'Elips'),
                ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) {
                    return IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Hapus yang dipilih',
                      onPressed: controller.selectedShapeIds.isEmpty
                          ? null
                          : controller.deleteSelected,
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                const Text('Isi', style: TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                for (final c in palette) colorChip(c, true),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: <Widget>[
                const Text('Garis', style: TextStyle(fontSize: 12)),
                const SizedBox(width: 4),
                for (final c in palette) colorChip(c, false),
                const SizedBox(width: 8),
                Expanded(
                  child: ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) {
                      return Slider(
                        value: controller.strokeWidth,
                        min: 0,
                        max: 20,
                        divisions: 20,
                        label: controller.strokeWidth.toStringAsFixed(0),
                        onChanged: controller.setStrokeWidth,
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Panel lapisan (bottom sheet): daftar layer, tambah/hapus,
/// tampil/sembunyi, kunci, pilih aktif.
class _LayersPanel extends StatelessWidget {
  const _LayersPanel({required this.controller});

  final DocumentController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final doc = controller.document;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Text(
                      'Lapisan',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.add),
                      tooltip: 'Tambah lapisan',
                      onPressed: controller.addLayer,
                    ),
                  ],
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    // Urutan tampil: layer paling atas dulu.
                    itemCount: doc.layers.length,
                    itemBuilder: (context, index) {
                      final layer =
                          doc.layers[doc.layers.length - 1 - index];
                      final active = doc.activeLayerId == layer.id;
                      final count = doc.shapesInLayer(layer.id).length;
                      return ListTile(
                        selected: active,
                        leading: Icon(
                          Icons.layers_outlined,
                          color: layer.color,
                        ),
                        title: Text(layer.name),
                        subtitle: Text('$count bentuk'),
                        onTap: () => controller.setActiveLayer(layer.id),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            IconButton(
                              icon: Icon(
                                layer.visible
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              tooltip: layer.visible
                                  ? 'Sembunyikan'
                                  : 'Tampilkan',
                              onPressed: () =>
                                  controller.toggleLayerVisible(layer.id),
                            ),
                            IconButton(
                              icon: Icon(
                                layer.locked
                                    ? Icons.lock_outlined
                                    : Icons.lock_open_outlined,
                              ),
                              tooltip:
                                  layer.locked ? 'Buka kunci' : 'Kunci',
                              onPressed: () =>
                                  controller.toggleLayerLocked(layer.id),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: 'Hapus lapisan',
                              onPressed: doc.layers.length > 1
                                  ? () => controller.removeLayer(layer.id)
                                  : null,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
