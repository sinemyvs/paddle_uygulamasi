// Sesli Etiket. Giriş ekranı: ana_sayfa.dart (Ürün oku, Ürünlerim, Yardım, Ayarlar).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'ana_sayfa.dart';
import 'ayarlar.dart';
import 'hakkinda_sayfasi.dart' show lisanslariKaydet;
import 'gorunum.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final klasor = await getApplicationDocumentsDirectory();
  Ayarlar.ornek.yukle(klasor);
  lisanslariKaydet();
  runApp(Uygulama(klasor: klasor));
}

class Uygulama extends StatelessWidget {
  final Directory klasor;
  const Uygulama({super.key, required this.klasor});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Ayarlar.ornek,
        builder: (context, _) => MaterialApp(
          title: 'Sesli Etiket',
          debugShowCheckedModeBanner: false,
          theme: temaYap(Brightness.light),
          darkTheme: temaYap(Brightness.dark),
          themeMode: Ayarlar.ornek.tema,
          home: AnaSayfa(klasor: klasor),
        ),
      );
}
