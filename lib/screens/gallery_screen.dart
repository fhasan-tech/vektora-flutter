import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../migration/web_project_import.dart';
import '../models/vector_document.dart';
import '../state/document_controller.dart';
import '../storage/project_storage.dart';
import 'editor_screen.dart';

/// Galeri proyek: tampilan awal aplikasi.
///
/// Menampilkan proyek tersimpan lokal (JSON), plus:
/// - proyek baru,
/// - impor proyek web lama (.json),
/// - hapus / ganti nama proyek.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  final _storage = ProjectStorage();
  List<StoredProjectInfo> _projects = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final list = await _storage.listProjects();
    if (!mounted) return;
    setState(() {
      _projects = list;
      _loading = false;
    });
  }

  Future<void> _openProject(StoredProjectInfo info) async {
    final doc = await _storage.loadProject(info.id);
    if (doc == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Proyek rusak dan tidak bisa dibuka')),
      );
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditorScreen(
          controller: DocumentController(doc),
          storage: _storage,
        ),
      ),
    );
    _refresh();
  }

  Future<void> _newProject() async {
    final id = 'p${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    final doc = VectorDocument.empty(
      id: id,
      name: 'Proyek ${DateTime.now().day}/${DateTime.now().month}',
    );
    await _storage.saveProject(doc);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditorScreen(
          controller: DocumentController(doc),
          storage: _storage,
        ),
      ),
    );
    _refresh();
  }

  Future<void> _importWebProject() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: <String>['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    String? text;
    if (file.bytes != null) {
      text = String.fromCharCodes(file.bytes!);
    } else if (file.path != null) {
      try {
        text = await File(file.path!).readAsString();
      } catch (_) {
        text = null;
      }
    }
    if (text == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Berkas tidak bisa dibaca')),
      );
      return;
    }
    final importResult = WebProjectImporter.importFromJsonString(text);
    if (!mounted) return;
    if (!importResult.success || importResult.document == null) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Impor gagal'),
          content: Text(importResult.error ?? 'Berkas tidak dikenali.'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
      return;
    }
    final doc = importResult.document!;
    await _storage.saveProject(doc);
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Impor selesai'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Berhasil mengimpor ${importResult.importedShapes} bentuk '
                'dari ${importResult.importedLayers} layer.',
              ),
              if (importResult.skipped.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                const Text(
                  'Yang tidak ikut terbawa:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                for (final note in importResult.skipped)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('• $note'),
                  ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Nanti'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Buka proyek'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EditorScreen(
            controller: DocumentController(doc),
            storage: _storage,
          ),
        ),
      );
    }
    _refresh();
  }

  Future<void> _confirmDelete(StoredProjectInfo info) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus proyek?'),
        content: Text('Proyek "${info.name}" akan dihapus dari perangkat.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await _storage.deleteProject(info.id);
      _refresh();
    }
  }

  Future<void> _rename(StoredProjectInfo info) async {
    final controller = TextEditingController(text: info.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ganti nama proyek'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nama proyek'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty && name != info.name) {
      await _storage.renameProject(info.id, name.trim());
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vektora'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.file_upload_outlined),
            tooltip: 'Impor proyek web (.json)',
            onPressed: _importWebProject,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _projects.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(Icons.brush_outlined, size: 64),
                        const SizedBox(height: 16),
                        const Text(
                          'Belum ada proyek',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Buat proyek baru, atau impor proyek dari '
                          'Vektora web (Berkas → Unduh berkas proyek).',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _importWebProject,
                          icon: const Icon(Icons.file_upload_outlined),
                          label: const Text('Impor proyek web (.json)'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.builder(
                    itemCount: _projects.length,
                    itemBuilder: (context, index) {
                      final info = _projects[index];
                      return ListTile(
                        leading: const Icon(Icons.image_outlined),
                        title: Text(info.name),
                        subtitle: Text(
                          '${info.updatedAt.day}/${info.updatedAt.month}/${info.updatedAt.year} '
                          '${info.updatedAt.hour.toString().padLeft(2, '0')}:${info.updatedAt.minute.toString().padLeft(2, '0')}',
                        ),
                        onTap: () => _openProject(info),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'rename') _rename(info);
                            if (value == 'delete') _confirmDelete(info);
                          },
                          itemBuilder: (context) =>
                              const <PopupMenuEntry<String>>[
                            PopupMenuItem<String>(
                              value: 'rename',
                              child: Text('Ganti nama'),
                            ),
                            PopupMenuItem<String>(
                              value: 'delete',
                              child: Text('Hapus'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newProject,
        icon: const Icon(Icons.add),
        label: const Text('Proyek baru'),
      ),
    );
  }
}
