// Dart metin_duzelt.dart, Python antalia_mini metin düzelticisiyle aynı metni veriyor mu?
// Veri: paddleocr_vs/tts_metin_hazirla.py üretir (tablo değerleri, cevap cümleleri, ham OCR satırları,
// marka/kelime listeleri, kural örnekleri, rastgele birleşimler).
// Çalıştırma: flutter test test/metin_duzelt_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/ses/metin_duzelt.dart';
import 'package:paddle_ocr/ses/nfkc_tablo.dart';

void main() {
  final veri = jsonDecode(File('test/veri/metin_duzelt.json').readAsStringSync()) as Map<String, dynamic>;

  test('Dart nfc/nfkc = Python unicodedata', () {
    final hatalar = <String>[];
    for (final v in veri['nfkc'] as List) {
      final (s, c, k) = (v[0] as String, v[1] as String, v[2] as String);
      if (nfc(s) != c) hatalar.add('NFC ${s.runes.toList()}: ${nfc(s).runes.toList()} != ${c.runes.toList()}');
      if (nfkc(s) != k) hatalar.add('NFKC ${s.runes.toList()}: ${nfkc(s).runes.toList()} != ${k.runes.toList()}');
    }
    expect(hatalar.take(20).toList(), isEmpty, reason: '${hatalar.length} fark');
  });

  test('Dart modelMetni = Python to_model_text', () {
    final hatalar = <String>[];
    for (final v in veri['model'] as List) {
      final (kaynak, girdi, beklenen) = (v[0] as String, v[1] as String, v[2] as String);
      String sonuc;
      try {
        sonuc = modelMetni(girdi);
      } catch (e) {
        sonuc = 'HATA: $e';
      }
      if (sonuc != beklenen) hatalar.add('[$kaynak] "$girdi"\n   dart:   "$sonuc"\n   python: "$beklenen"');
    }
    expect(hatalar.take(25).join('\n'), isEmpty, reason: '${hatalar.length} fark');
  });
}
