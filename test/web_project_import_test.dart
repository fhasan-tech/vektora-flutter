// Verifikasi importer proyek web lama dengan contoh JSON yang
// strukturnya sama seperti serializeProject() web app v378.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vectorapp/migration/web_project_import.dart';
import 'package:vectorapp/models/vector_shape.dart';

void main() {
  test('Impor proyek web: path Bézier, persegi, layer; teks/gambar dilewati',
      () {
    final webProject = <String, dynamic>{
      'objects': <dynamic>[
        // Jalur Bézier tertutup (2 ruas kubik).
        <String, dynamic>{
          'id': 'o1',
          'kind': 'path',
          'layer': 'l1',
          'nodes': <dynamic>[
            <String, dynamic>{
              'x': -100,
              'y': -50,
              'hin': null,
              'hout': <String, dynamic>{'x': -50, 'y': -100},
            },
            <String, dynamic>{
              'x': 0,
              'y': -50,
              'hin': <String, dynamic>{'x': -50, 'y': 0},
              'hout': null,
            },
          ],
          'closed': true,
          'fill': '#2f7df6',
          'fill2': '#ffd23e',
          'fillType': 'solid',
          'gradAng': 45,
          'pattern': 'dots',
          'stroke': '#17263b',
          'strokeW': 3,
          'dash': '',
          'opacity': 1,
          'cornerR': 0,
          'name': 'Path',
        },
        // Persegi (4 titik sudut) — harus dikenali jadi rectangle.
        <String, dynamic>{
          'id': 'o2',
          'kind': 'path',
          'layer': 'l1',
          'nodes': <dynamic>[
            <String, dynamic>{'x': 10, 'y': 10, 'hin': null, 'hout': null},
            <String, dynamic>{'x': 110, 'y': 10, 'hin': null, 'hout': null},
            <String, dynamic>{'x': 110, 'y': 60, 'hin': null, 'hout': null},
            <String, dynamic>{'x': 10, 'y': 60, 'hin': null, 'hout': null},
          ],
          'closed': true,
          'fill': '#12b886',
          'fill2': '#12b886',
          'fillType': 'linear',
          'gradAng': 45,
          'pattern': 'dots',
          'stroke': '#17263b',
          'strokeW': 2,
          'dash': '4 2',
          'opacity': 0.9,
          'cornerR': 8,
          'name': 'Persegi',
        },
        // Kotak kanvas — bukan bentuk, jadi warna latar.
        <String, dynamic>{
          'id': 'o0',
          'kind': 'path',
          'layer': null,
          'canvas': true,
          'nodes': <dynamic>[],
          'closed': true,
          'fill': '#fafafa',
          'fill2': '#fafafa',
          'fillType': 'solid',
          'stroke': '#fafafa',
          'strokeW': 0,
          'opacity': 1,
          'name': 'Canvas',
        },
        // Teks + gambar + gabungan live: harus dilewati.
        <String, dynamic>{
          'id': 'o3',
          'kind': 'text',
          'layer': 'l1',
          'x': 0,
          'y': 0,
          'text': 'Halo',
        },
        <String, dynamic>{
          'id': 'o4',
          'kind': 'image',
          'layer': 'l1',
          'x': 0,
          'y': 0,
          'w': 100,
          'h': 100,
          'href': 'data:image/png;base64,xxx',
        },
        <String, dynamic>{
          'id': 'o5',
          'kind': 'compound',
          'op': 'union',
          'children': <dynamic>[],
          'layer': 'l1',
        },
      ],
      'layers': <dynamic>[
        <String, dynamic>{
          'id': 'l1',
          'name': 'Gambar',
          'visible': true,
          'locked': false,
          'color': '#2f7df6',
          'expanded': true,
        },
        <String, dynamic>{
          'id': 'l2',
          'name': 'Latar',
          'visible': true,
          'locked': false,
        },
      ],
      'activeLayer': 'l1',
      'canvasColor': '#ffffff',
      'canvasW': 800,
      'canvasH': 600,
      'docColorMode': 'rgb',
      'cmykPreview': false,
      'gridType': 'square',
      'gridOpacity': 0.28,
      'gridSize': 25,
      'showGrid': false,
      'xboards': <dynamic>[
        <String, dynamic>{'id': 'xb1', 'name': 'Artboard 2'},
      ],
      'guides': <dynamic>[],
    };

    final result =
        WebProjectImporter.importFromJsonString(jsonEncode(webProject));

    expect(result.success, isTrue);
    final doc = result.document!;
    expect(result.importedLayers, 1); // "Latar" dibuang
    expect(result.importedShapes, 2); // Bézier + persegi
    expect(doc.canvasWidth, 800);
    expect(doc.canvasHeight, 600);

    // Bézier ter-flatten jadi polyline (1 ruas kubik x 12 titik + 1).
    final bezier = doc.shapes.firstWhere((s) => s.id == 'o1');
    expect(bezier.kind, VectorShapeKind.path);
    expect(bezier.points.length, 13);

    // Persegi dikenali.
    final rect = doc.shapes.firstWhere((s) => s.id == 'o2');
    expect(rect.kind, VectorShapeKind.rectangle);
    expect(rect.points.length, 2);

    // Catatan skip mencakup teks, gambar, compound, gradien, dash,
    // corner radius, artboard, dan layer Latar.
    final notes = result.skipped.join('\n');
    expect(notes, contains('teks'));
    expect(notes, contains('gambar'));
    expect(notes, contains('gabungan live'));
    expect(notes, contains('gradien'));
    expect(notes, contains('putus-putus'));
    expect(notes, contains('sudut membulat'));
    expect(notes, contains('artboard'));
  });

  test('Record IndexedDB lengkap (bungkus data) juga bisa diimpor', () {
    final record = <String, dynamic>{
      'id': 'pml3x9k2ab12cd',
      'name': 'Proyek 9 Des',
      'updated': 1733760000000,
      'thumb': 'data:image/jpeg;base64,xxx',
      'data': <String, dynamic>{
        'objects': <dynamic>[],
        'layers': <dynamic>[
          <String, dynamic>{'id': 'l1', 'name': 'Gambar'},
        ],
        'activeLayer': 'l1',
        'canvasColor': '#ffffff',
        'canvasW': 800,
        'canvasH': 600,
      },
    };
    final result =
        WebProjectImporter.importFromJsonString(jsonEncode(record));
    expect(result.success, isTrue);
    expect(result.document!.id, 'pml3x9k2ab12cd');
    expect(result.document!.name, 'Proyek 9 Des');
    expect(result.importedLayers, 1);
    expect(result.importedShapes, 0);
  });

  test('Berkas rusak ditolak dengan pesan, bukan crash', () {
    final bad = WebProjectImporter.importFromJsonString('bukan json');
    expect(bad.success, isFalse);
    expect(bad.error, isNotNull);

    final wrong = WebProjectImporter.importFromJsonString('{"a": 1}');
    expect(wrong.success, isFalse);
  });
}
