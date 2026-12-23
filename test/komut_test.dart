// Sesli menü komutları (lib/yonlendirme/komut.dart). veri/komutlar.json: konuşma tanımanın gerçek çıktıları
// (stt_dene/komutlar.py, yapay ses).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/yardim_sayfasi.dart';
import 'package:paddle_ocr/yonlendirme/komut.dart';

void main() {
  test('tanınan komutların hepsi doğru yere gider', () {
    final l = jsonDecode(File('test/veri/komutlar.json').readAsStringSync()) as List;
    expect(l.length, 144);
    const giris = {'urunOku', 'urunlerim', 'yardim', 'ayarlar'};
    for (final x in l) {
      final m = x['metin'] as String;
      expect((giris.contains(x['komut']) ? girisKomutu(m) : kameraKomutu(m))?.name, x['komut'], reason: m);
    }
  });

  test('ürün soruları komut sanılmaz', () {
    for (final ad in ['vizwiz_gelistirme', 'vizwiz_kontrol']) {
      final m = jsonDecode(File('test/veri/$ad.json').readAsStringSync());
      final metinler = <String>[];
      void topla(dynamic x) {
        if (x is String && x.contains(' ')) metinler.add(x);
        if (x is List) x.forEach(topla);
        if (x is Map) x.values.forEach(topla);
      }

      topla(m);
      expect(metinler, isNotEmpty);
      for (final s in metinler) {
        expect(kameraKomutu(s), isNull, reason: s);
      }
    }
    for (final s in ['fiyatı ne kadar', 'içinde fındık var mı', 'son kullanma tarihi ne zaman', 'içindekileri oku', '']) {
      expect(kameraKomutu(s), isNull, reason: s);
    }
    expect(kameraKomutu('yeni ürün'), Komut.yeniUrun);
    expect(kameraKomutu('sonraki ürüne geç'), Komut.yeniUrun);
    for (final (s, k) in [
      ('tekrar söyle', Komut.tekrar), ('tekrar', Komut.tekrar), ('bir daha söyle', Komut.tekrar),
      ('ne eksik', Komut.eksik), ('eksik ne var', Komut.eksik),
      ('ışığı aç', Komut.isikAc), ('ışığı kapat', Komut.isikKapat), ('feneri söndür', Komut.isikKapat),
      ('üşü aç', Komut.isikAc), ('üşü kapat', Komut.isikKapat), ('kapağı nasıl açılır', null),
      ('tekrar içindekileri oku', null), ('içinde süt var mı', null), ('kaç kalori', null),
      ('bilgileri aç', Komut.bilgiAc), ('bilgiler açılsın', Komut.bilgiAc), ('bilgileri göster', Komut.bilgiAc),
      ('bilgileri kapat', Komut.bilgiKapat), ('bilgiyi gizle', Komut.bilgiKapat), ('bilgi ver', null),
    ]) {
      expect(kameraKomutu(s), k, reason: s);
    }
    expect(girisKomutu('hava nasıl'), isNull);
    expect(girisKomutu(''), isNull);
  });

  test('yanlış denen bilgi ve yardım bölümü', () {
    expect(yanlisGrup('fiyat yanlış'), 'fiyat');
    expect(yanlisGrup('son kullanma tarihi yanlış'), 'skt');
    expect(yanlisGrup('yanlış okudu'), isNull);
    final b = [for (final x in yardimBolumleri) x.baslik];
    for (var i = 0; i < b.length; i++) {
      expect(baslikBul(b[i], b), i, reason: b[i]);
    }
    expect(baslikBul('bilmem', b), isNull);
  });
}
