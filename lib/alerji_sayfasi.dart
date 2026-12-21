// Alerjilerim: Ek-1 listesinden seçim. Seçilenler yalnız bu telefonda (ayarlar.json) durur, gönderilen dosyaya girmez.
import 'package:flutter/material.dart';

import 'ayarlar.dart';
import 'gorunum.dart';
import 'soru/alerji.dart';

class AlerjiSayfasi extends StatelessWidget {
  const AlerjiSayfasi({super.key});

  @override
  Widget build(BuildContext context) {
    final a = Ayarlar.ornek;
    Widget kutu(String anahtar, String ad) => CheckboxListTile(
          title: Text(ad[0] == 'i' ? 'İ${ad.substring(1)}' : ad[0].toUpperCase() + ad.substring(1)),
          value: a.alerjiler.contains(anahtar),
          onChanged: (v) => a.degistir((a) => v! ? a.alerjiler.add(anahtar) : a.alerjiler.remove(anahtar)),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Alerjilerim')),
      body: ListenableBuilder(
        listenable: a,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            const Text(
              'Seçtikleriniz okunan üründe geçerse uygulama siz sormadan uyarır.\n\n'
              'Uyarı gelmemesi ürünün güvenli olduğunu göstermez: yazı eksik okunabilir, tereyağı gibi adlar '
              'sütü ayrıca yazmayabilir. Paketi birine de okutun.',
              style: TextStyle(fontSize: 16, height: 1.35),
            ),
            const Baslik('Alerjenler'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [for (final s in alerjiGruplari) kutu(s.anahtar, s.ad)]),
            ),
            for (final e in alerjiTurleri.entries)
              if (!a.alerjiler.contains(e.key.kelimeler.first)) ...[
                Baslik('Yalnız biri: ${e.key.ad}'),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [for (final t in e.value) kutu(t, t)]),
                ),
              ],
            const SizedBox(height: 12),
            const Text('Liste: Türk Gıda Kodeksi Gıda Etiketleme Yönetmeliği, Ek-1.'),
          ],
        ),
      ),
    );
  }
}
