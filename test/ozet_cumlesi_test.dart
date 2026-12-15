// Kaydedilen ürün satırından okunacak cümleler ve kayıt dosyasının okunması.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/ses/ozet_cumlesi.dart';
import 'package:paddle_ocr/urun_kayitlari.dart';

Map<String, (String, bool)> _satir(Map<String, String> m) => {for (final e in m.entries) e.key: (e.value, true)};

void main() {
  test('tam özet', () {
    expect(
        ozetCumlesi(_satir({'marka': 'UNO', 'gramaj': '450 g', 'fiyat': '101,50', 'skt': '22/12/2026', 'kalori': '239'})),
        'uno, 450 g. Fiyatı 101,50 TL. Son kullanma tarihi 22/12/2026.');
  });
  test('okunamayanlar söylenir; birim ve ay/yıl tarihi', () {
    expect(ozetCumlesi(_satir({'marka': 'Pınar', 'gramaj': '0.06 kg', 'skt': '03/2027'})),
        'Pınar, 60 g. Son kullanma tarihi Mart 2027. Fiyatı okuyamadım.');
    expect(ozetCumlesi(_satir({'gramaj': '1 l'})),
        '1 L. Markayı, fiyatı ve son kullanma tarihini okuyamadım.');
    expect(ozetCumlesi(_satir({})), 'Markayı, miktarı, fiyatı ve son kullanma tarihini okuyamadım.');
  });
  test('ayrıntı', () {
    expect(
        ayrintiCumlesi(_satir({
          'icindekiler_ilk5': 'TAM BUĞDAY UNU; içme suyu',
          'kalori': '239',
          'yag': '1.5 g',
          'tuz': '0.8 g',
        })),
        'İçindekiler: tam buğday unu, içme suyu. Yüz gramında 239 kilokalori, yağ 1,5 g, tuz 0,8 g.');
    expect(ayrintiCumlesi(_satir({})), 'İçindekileri okuyamadım. Besin değerlerini okuyamadım.');
  });
  test('CSV okuma ve silme', () {
    final k = Directory.systemTemp.createTempSync('urun');
    File('${k.path}/urun_tablosu.csv').writeAsStringSync('\ufeffurun_no;zaman;marka;icindekiler_ilk5;foto\n'
        '1;2026-12-10T17:46:09;UNO;"un; su";a.jpg,b.jpg\n'
        '2;2026-12-10T17:47:12;"Ali ""B""";;\n');
    final l = kayitlariOku(k);
    expect(l.map((x) => x.no), ['2', '1']);
    expect(l[0].deger['marka'], 'Ali "B"');
    expect(l[1].deger['icindekiler_ilk5'], 'un; su');
    expect(l[1].fotolar, ['a.jpg', 'b.jpg']);
    kaydiSil(k, l[1]);
    expect(kayitlariOku(k).map((x) => x.no), ['2']);
    expect(csvCoz(File('${k.path}/silinenler.csv').readAsStringSync()).last.first, '1');
    k.deleteSync(recursive: true);
  });
}
