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
  setUpAll(() {
    markaListesiniAyarla(File('assets/marka_listesi.txt').readAsLinesSync());
    kelimeListesiniAyarla(File('assets/kelime_listesi.txt').readAsLinesSync());
  });
  // alan_kiyas.json: ürünün fotoğrafları kare olarak; alan_kiyas_canli.json: ürün başına 8 kare,
  // her karede satırların rastgele %70'i (canlı kamera benzetimi, malzeme oylamasını sınar);
  // alan_kiyas_kanit.json: market denemesinin kanıt kareleri (raf etiketi, eğik besin tablosu).
  // alan_kiyas_sentetik.json: farklı yerleşimlerde sentetik raf etiketleri (sentetik_etiket.py).
  for (final dosya in ['alan_kiyas.json', 'alan_kiyas_canli.json', 'alan_kiyas_kanit.json', 'alan_kiyas_kanit_2.json', 'alan_kiyas_kanit_3.json', 'alan_kiyas_sentetik.json']) {
    test('Dart tablo = Python tablo ($dosya)', () => _kiyasla('test/veri/$dosya'));
  }

  // Alt alta sayıların satırlara bölünmesi (gerçek kesit: 2. market, Browni besin tablosu).
  test('Dart satirAraliklari = Python _satir_araliklari', () {
    for (final v in jsonDecode(File('test/veri/satir_araliklari.json').readAsStringSync()) as List) {
      final a = PaddleOcr.satirAraliklari(base64Decode(v['rgb'] as String), v['w'] as int, v['h'] as int);
      expect([for (final (x, y) in a) [x, y]], v['araliklar']);
    }
  });

  test('Dart keskinlik = Python keskinlik', () {
    for (final v in jsonDecode(File('test/veri/keskinlik.json').readAsStringSync()) as List) {
      final im = RgbGoruntu(base64Decode(v['rgb'] as String), v['w'] as int, v['h'] as int);
      final k = PaddleOcr.keskinlik(im, [for (final x in v['kutu'] as List) x as int]);
      final p = v['keskinlik'] as num?;
      expect(k == null, p == null, reason: '${v['kutu']}');
      if (k != null) expect((k - p!).abs(), lessThan(0.0011), reason: '${v['kutu']}');
    }
  });

  // Ürün değişimini anlama: Python'la aynı karelerde bölüp aynı tabloları vermeli.
  test('Dart UrunTakip = Python UrunTakip (takip_kiyas.json)', () {
    final v = jsonDecode(File('test/veri/takip_kiyas.json').readAsStringSync()) as Map;
    final takip = UrunTakip(otomatik: true);
    final degisim = <int>[];
    final tablolar = <Map<String, (String, bool)>>[];
    final kareler = v['kareler'] as List;
    for (var i = 0; i < kareler.length; i++) {
      final biten = takip.ekle(_satirlar(kareler[i] as List));
      if (biten != null) {
        degisim.add(i);
        tablolar.add(biten.satir());
      }
    }
    tablolar.add(takip.bitir().satir());
    expect(degisim, [for (final d in v['degisim'] as List) d as int]);
    final py = v['tablolar'] as List;
    expect(tablolar.length, py.length);
    final farklar = <String>[];
    for (var u = 0; u < py.length; u++) {
      for (final alan in alanlar) {
        final (d, dk) = tablolar[u][alan]!;
        if (d != py[u]['deger'][alan] || dk != py[u]['kesin'][alan]) {
          farklar.add('ürün $u $alan: python="${py[u]['deger'][alan]}" dart="$d"');
        }
      }
    }
    expect(farklar, isEmpty, reason: farklar.join(' | '));
  });

  // Elle kayıt: kayıttan sonra aynı etikete bakılan kareler yeni ürüne karışmamalı, başka etiket karışmalı.
  test('Kaydedilen etiketin kareleri yeni ürüne girmez', () {
    Adaylar et(String f, String ad) => {'fiyat': [(f, 5.0)], 'urun_adi': [(ad, 30.0)]};
    final t = UrunTakip();
    t.ekleAdaylar(et('79,50', 'ICIM RAHAT LAKTOZSUZ SUT'));
    expect(t.bitir().satir()['fiyat']!.$1, '79,50');
    t.ekleAdaylar(et('79,50', 'ICIM RAHAT LAKTOZSUZ S UT'));
    expect(t.tablo.kareSayisi, 0);
    t.ekleAdaylar(et('79,50', 'KARMEN BITTER CIKOLATA'));
    expect(t.tablo.satir()['fiyat']!.$1, '79,50');
    expect(t.tablo.kareSayisi, 1);
  });

  // Fotoğraf verisinde fiyat neredeyse yok; beklenen değerler Python alanlari_cikar'dan (4 Aralık 2026).
  test('Fiyat yazılışları', () {
    const beklenen = {
      '24,95 TL': ('24,95', 1.2),
      '₺24,95': ('24,95', 1.2),
      'TL 24,95': ('24,95', 1.2),
      '25 TL': ('25', 1.2),
      'Birim fiyat 99,80 TL/kg': null,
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
        t.ekle(_satirlar(kare as List));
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

List<Satir> _satirlar(List kare) => [
  for (final s in kare)
    Satir(s['metin'] as String, (s['guven'] as num).toDouble(),
        [for (final k in s['kutu'] as List) (k as num).toInt()],
        egim: (s['egim'] as num?)?.toDouble(), keskinlik: (s['keskinlik'] as num?)?.toDouble())
];
