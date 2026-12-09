// Smoke test: aplikasi bisa dibuka ke galeri proyek.
import 'package:flutter_test/flutter_test.dart';

import 'package:vectorapp/main.dart';

void main() {
  testWidgets('Galeri proyek tampil saat aplikasi dibuka',
      (WidgetTester tester) async {
    await tester.pumpWidget(const VektoraApp());
    await tester.pump();

    // Judul galeri + tombol proyek baru harus ada.
    expect(find.text('Vektora'), findsOneWidget);
    expect(find.text('Proyek baru'), findsOneWidget);
  });
}
