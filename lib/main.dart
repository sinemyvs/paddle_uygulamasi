// Paddle OCR (2. sürüm): ana sayfadan "Canlı kamera" ya da "Hız denemesi" açılır.
import 'package:flutter/material.dart';

import 'canli_sayfa.dart';
import 'deneme_sayfasi.dart';

void main() => runApp(MaterialApp(
      title: 'Paddle OCR',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const AnaSayfa(),
    ));

class AnaSayfa extends StatelessWidget {
  const AnaSayfa({super.key});

  Widget _dugme(BuildContext context, IconData simge, String yazi, Widget sayfa) => FilledButton.icon(
        icon: Icon(simge, size: 32),
        label: Padding(padding: const EdgeInsets.all(20), child: Text(yazi, style: const TextStyle(fontSize: 22))),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => sayfa)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Paddle OCR')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _dugme(context, Icons.videocam, 'Canlı kamera', const CanliSayfa()),
            const SizedBox(height: 24),
            _dugme(context, Icons.speed, 'Hız denemesi', const DenemeSayfasi()),
          ],
        ),
      ),
    );
  }
}
