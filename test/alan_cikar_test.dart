// Dart alan_cikar.dart ile Python alan_cikar.py aynı tabloyu veriyor mu?
// Veri: paddleocr_vs/dart_kiyas_hazirla.py üretir (41 ürünün ham OCR satırları + Python sonucu).
// Çalıştırma: flutter test test/alan_cikar_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/alan_cikar.dart';
import 'package:paddle_ocr/ocr/paddle_ocr.dart';

void main() {
  test('Dart tablo = Python tablo', () {
    final vakalar = jsonDecode(File('test/veri/alan_kiyas.json').readAsStringSync()) as List;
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
  });
}
