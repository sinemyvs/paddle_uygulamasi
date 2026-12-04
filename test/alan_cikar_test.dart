// Dart alan_cikar.dart ile Python alan_cikar.py aynı tabloyu veriyor mu?
// Veri: paddleocr_vs/dart_kiyas_hazirla.py üretir (41 ürünün ham OCR satırları + Python sonucu).
// Çalıştırma: flutter test test/alan_cikar_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/alan_cikar.dart';
import 'package:paddle_ocr/ocr/paddle_ocr.dart';

void main() {
  // Uygulamadaki gibi asıl marka listesi (Python da paddleocr_vs/marka_listesi.txt'yi kullanıyor; ikisi aynı dosya).
  setUpAll(() => markaListesiniAyarla(File('assets/marka_listesi.txt').readAsLinesSync()));
  // alan_kiyas.json: ürünün fotoğrafları kare olarak; alan_kiyas_canli.json: ürün başına 8 kare,
  // her karede satırların rastgele %70'i (canlı kamera benzetimi, malzeme oylamasını sınar).
  for (final dosya in ['alan_kiyas.json', 'alan_kiyas_canli.json']) {
    test('Dart tablo = Python tablo ($dosya)', () => _kiyasla('test/veri/$dosya'));
  }

  // Fotoğraf verisinde fiyat neredeyse yok; beklenen değerler Python alanlari_cikar'dan (4 Aralık 2026).
  test('Fiyat yazılışları', () {
    const beklenen = {
      '24,95 TL': ('24,95', 1.2),
      '₺24,95': ('24,95', 1.2),
      'TL 24,95': ('24,95', 1.2),
      '25 TL': ('25', 1.2),
      'Birim fiyat 99,80 TL/kg': ('99,80', 0.36),
      '24.95₺': ('24,95', 1.2),
      'kutlu 12 kutu': null,
      'Net 350 g': null,
      'Enerji 1571 kJ': null,
    };
    beklenen.forEach((metin, b) {
      final f = alanlariCikar([Satir(metin, 0.9, [0, 0, 100, 40])])['fiyat'];
      if (b == null) {
        expect(f, isNull, reason: metin);
      } else {
        expect(f!.single.$1, b.$1, reason: metin);
        expect(f.single.$2, closeTo(b.$2, 1e-9), reason: metin);
      }
    });
  });
}

void _kiyasla(String yol) {
  {
    final vakalar = jsonDecode(File(yol).readAsStringSync()) as List;
    final farklar = <String>[];
    for (final v in vakalar) {
      final t = UrunTablosu();
      for (final kare in v['kareler'] as List) {
        t.ekle([
          for (final s in kare as List)
            Satir(s['metin'] as String, (s['guven'] as num).toDouble(),
                [for (final k in s['kutu'] as List) (k as num).toInt()])
        ]);
      }
      final dart = t.satir();
      for (final alan in alanlar) {
        final py = v['deger'][alan] as String, pyKesin = v['kesin'][alan] as bool;
        final (d, dk) = dart[alan]!;
        if (d != py || dk != pyKesin) farklar.add('${v['urun']} $alan: python="$py"($pyKesin) dart="$d"($dk)');
      }
    }
    for (final f in farklar) {
      // ignore: avoid_print
      print(f);
    }
    expect(farklar, isEmpty, reason: '${farklar.length} fark (${vakalar.length} ürün)');
  }
}
