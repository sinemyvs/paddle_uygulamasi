// Görme engellilerin gerçek soruları (VizWiz örneklemi, Türkçeye çevrildi; veri: stt_dene/vizwiz_*.json).
// gelistirme: kurallar bu sorulara bakılarak düzeltildi. kontrol: düzeltmeden önce ayrıldı, yalnız ölçülür.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/soru/soru_cevap.dart';

void main() {
  const u = <String, (String, bool)>{
    'urun_adi': ('Gofret', true), 'icindekiler': ('şeker; un; süt tozu', true), 'tuz': ('0.3 g', true),
  };
  for (final ad in ['gelistirme', 'kontrol']) {
    test('soru türü: $ad', () {
      var dogru = 0, anlamadi = 0;
      final yanlis = <String>[];
      final l = jsonDecode(File('test/veri/vizwiz_$ad.json').readAsStringSync()) as List;
      for (final x in l) {
        final t = cevapla(x['soru'] as String, u).tur;
        final b = x['beklenen'] as List;
        if (b.contains(t == 'anlasilmadi' ? 'diger' : t)) {
          dogru++;
        } else if (t == 'anlasilmadi') {
          anlamadi++;
        } else {
          yanlis.add('${x['soru']} -> $t');
        }
      }
      // ignore: avoid_print
      print('$ad: $dogru/${l.length} doğru, $anlamadi anlamadı, ${yanlis.length} yanlış\n${yanlis.join('\n')}');
      expect(dogru / l.length, greaterThan(ad == 'gelistirme' ? 0.8 : 0.6));
    });
  }
  test('düzeltilen hatalar', () {
    expect(cevapla('Sütün son kullanma tarihi ne?', u).tur, 'skt');
    expect(cevapla('Lütfen sodyum oranını söyle', u).metin, contains('tuz 0,3 g'));
    expect(cevapla('Alerjen var mı?', u).metin, startsWith('Alerjen olabilecek malzemeler: süt tozu.'));
    expect(cevapla('Bu hangi süt?', u).tur, isNot('alerjen'));
  });
}
