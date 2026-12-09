import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/vector_document.dart';

/// Info ringkas proyek tersimpan (untuk daftar galeri).
class StoredProjectInfo {
  StoredProjectInfo({
    required this.id,
    required this.name,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final DateTime updatedAt;
}

/// Penyimpanan proyek lokal sebagai berkas JSON.
///
/// Setiap proyek = satu berkas `<id>.json` di
/// `<dokumen aplikasi>/vektora_projects/`. Isi berkas adalah JSON
/// [VectorDocument] — format yang sama dipakai hasil migrasi dari
/// web app lama, jadi proyek hasil import bisa dibuka & disimpan
/// lagi seperti proyek biasa.
class ProjectStorage {
  static const _dirName = 'vektora_projects';

  Future<Directory> _projectsDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/$_dirName');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  File _fileFor(Directory dir, String id) => File('${dir.path}/$id.json');

  Future<List<StoredProjectInfo>> listProjects() async {
    final dir = await _projectsDir();
    final infos = <StoredProjectInfo>[];
    await for (final entry in dir.list()) {
      if (entry is! File || !entry.path.endsWith('.json')) continue;
      try {
        final text = await entry.readAsString();
        final map = jsonDecode(text) as Map<String, dynamic>;
        final doc = VectorDocument.fromJson(map);
        if (doc.id.isEmpty) continue;
        infos.add(StoredProjectInfo(
          id: doc.id,
          name: doc.name,
          updatedAt: doc.updatedAt,
        ));
      } catch (_) {
        // Berkas rusak dilewati, tidak menggagalkan daftar.
      }
    }
    infos.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return infos;
  }

  Future<VectorDocument?> loadProject(String id) async {
    final dir = await _projectsDir();
    final file = _fileFor(dir, id);
    if (!await file.exists()) return null;
    try {
      final text = await file.readAsString();
      final map = jsonDecode(text) as Map<String, dynamic>;
      final doc = VectorDocument.fromJson(map);
      return doc.id.isEmpty ? null : doc;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveProject(VectorDocument doc) async {
    final dir = await _projectsDir();
    final file = _fileFor(dir, doc.id);
    await file.writeAsString(jsonEncode(doc.toJson()));
  }

  Future<void> deleteProject(String id) async {
    final dir = await _projectsDir();
    final file = _fileFor(dir, id);
    if (await file.exists()) await file.delete();
  }

  Future<void> renameProject(String id, String newName) async {
    final doc = await loadProject(id);
    if (doc == null) return;
    await saveProject(doc.copyWith(name: newName));
  }
}
