import 'package:flutter/material.dart';

import 'screens/gallery_screen.dart';

/// Vektora — aplikasi gambar vektor (Flutter native).
///
/// Titik masuk: galeri proyek. Editor dibuka dari galeri.
void main() {
  runApp(const VektoraApp());
}

class VektoraApp extends StatelessWidget {
  const VektoraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vektora',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2F7DF6),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2F7DF6),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: const GalleryScreen(),
    );
  }
}
