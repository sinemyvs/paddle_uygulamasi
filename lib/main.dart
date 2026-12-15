// Ürün okuyucu: ana sayfadan "Ürün oku" (canlı kamera) ya da "Ürünlerim" (kaydedilen ürünler) açılır.
// Hız denemesi (gömülü fotoğrafla model/ayar karşılaştırması) geliştirici bağlantısında.
import 'package:flutter/material.dart';

import 'canli_sayfa.dart';
import 'deneme_sayfasi.dart';
import 'urunler_sayfasi.dart';

void main() => runApp(MaterialApp(
      title: 'Ürün Okuyucu',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const AnaSayfa(),
    ));

class AnaSayfa extends StatelessWidget {
  const AnaSayfa({super.key});

  Widget _dugme(BuildContext context, IconData simge, String yazi, String aciklama, Widget sayfa,
      {bool ikincil = false}) {
    void ac() => Navigator.push(context, MaterialPageRoute(builder: (_) => sayfa));
    final icerik = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(simge, size: 40),
        const SizedBox(width: 16),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(yazi, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
            Text(aciklama, style: const TextStyle(fontSize: 14)),
          ],
        ),
      ],
    );
    return Semantics(
      button: true,
      label: '$yazi. $aciklama',
      excludeSemantics: true,
      child: SizedBox(
        height: 120,
        child: ikincil ? FilledButton.tonal(onPressed: ac, child: icerik) : FilledButton(onPressed: ac, child: icerik),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ürün Okuyucu')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              _dugme(context, Icons.videocam, 'Ürün oku', 'Kamerayı ürüne tutun', const CanliSayfa()),
              const SizedBox(height: 24),
              _dugme(context, Icons.inventory_2_outlined, 'Ürünlerim', 'Kaydedilen ürünler', const UrunlerSayfasi(),
                  ikincil: true),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.speed, size: 18),
                label: const Text('Geliştirici: hız denemesi'),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DenemeSayfasi())),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
