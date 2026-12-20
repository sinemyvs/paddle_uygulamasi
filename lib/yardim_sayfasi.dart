// Yardım sekmesi: kullanım adımları ve sorulabilecek sorular; her bölüm sesli dinlenebilir.
import 'package:flutter/material.dart';

import 'gorunum.dart';
import 'ses/ses_servisi.dart';

class YardimBolumu {
  final String baslik;
  final IconData simge;
  final List<Color> renkler;
  final List<String> maddeler;
  const YardimBolumu(this.baslik, this.simge, this.renkler, this.maddeler);
}

const yardimBolumleri = [
  YardimBolumu('Ürün okuma', Icons.photo_camera, Renk.oku, [
    'Ana sayfada Ürün oku düğmesine dokunun.',
    'Ürünü kameradan yaklaşık 25 santimetre uzakta tutun.',
    'Paketi yavaşça çevirin. Uygulama neyin okunduğunu ve neyin eksik kaldığını söyler.',
    'Bitince Kaydet düğmesine ya da kamera görüntüsüne iki kez dokunun.',
  ]),
  YardimBolumu('Soru sorma', Icons.mic, Renk.sor, [
    'Soru sor düğmesine bir kez dokunun, telefon titreyince konuşun.',
    'Susunca dinleme kendisi biter ve cevap sesli okunur.',
    'Uygulama emin olamazsa Fiyatını mı sordunuz gibi sorar. Evet ya da hayır deyin.',
    'Örnek sorular:',
    'Son kullanma tarihi ne zaman?',
    'Fiyatı ne kadar?',
    'Kaç gram?',
    'Markası ne?',
    'İçinde fındık var mı?',
    'Alerjen var mı?',
    'Kaç kalori?',
  ]),
  YardimBolumu('Kaydedilen ürünler', Icons.inventory_2, Renk.urunler, [
    'Ürünlerim bölümünde kaydettiğiniz ürünler durur.',
    'Ürünleri arayabilir, son kullanma tarihine göre sıralayabilirsiniz.',
    'Ürüne dokununca bütün bilgileri açılır. Orada da soru sorabilirsiniz.',
  ]),
  YardimBolumu('Dikkat', Icons.warning_amber_rounded, Renk.dinle, [
    'Uygulama yazıları yanlış ya da eksik okuyabilir.',
    'Alerjiniz varsa yalnız uygulamaya güvenmeyin, paketi birine de okutun.',
    'Pişirme bilgisi henüz okunamıyor.',
  ]),
];

class YardimSayfasi extends StatelessWidget {
  const YardimSayfasi({super.key});

  Future<void> _dinle(BuildContext context, YardimBolumu b) async {
    final m = ScaffoldMessenger.of(context);
    try {
      await SesServisi.ornek.oku(b.maddeler.join(' '), sakla: true);
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('Seslendirilemedi: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Yardım'), actions: const [SusturDugmesi()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final b in yardimBolumleri)
            Card(
              margin: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ValueListenableBuilder<bool>(
                      valueListenable: SesServisi.ornek.hazirlaniyor,
                      builder: (context, mesgul, _) => RenkliDugme(
                        simge: b.simge,
                        yazi: b.baslik,
                        aciklama: 'Dinlemek için dokunun',
                        renkler: b.renkler,
                        dokun: mesgul ? null : () => _dinle(context, b),
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final m in b.maddeler)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(m, style: const TextStyle(fontSize: 16, height: 1.35)),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Okunan sesi keser.
class SusturDugmesi extends StatelessWidget {
  const SusturDugmesi({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Sesi durdur',
        icon: const Icon(Icons.stop_circle_outlined),
        onPressed: () => SesServisi.ornek.durdur(),
      );
}
