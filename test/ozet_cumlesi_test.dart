// Kaydedilen ürün satırından okunacak cümleler ve kayıt dosyasının okunması.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/soru/soru_cevap.dart';
import 'package:paddle_ocr/urun_kayitlari.dart';
import 'package:paddle_ocr/ses/ozet_cumlesi.dart';

Map<String, (String, bool)> _satir(Map<String, String> m) => {for (final e in m.entries) e.key: (e.value, true)};

void main() {
  setUp(() => simdikiZaman = () => DateTime(2026, 11, 1));
  tearDown(() => simdikiZaman = DateTime.now);
  test('ürün adı söylenir; marka iki kez geçmez; uzun karışık yazı ad sayılmaz', () {
    String bas(String m, String a) => ozetCumlesi(_satir({'marka': m, 'urun_adi': a, 'gramaj': '60 g'})).split('.').first;
    expect(bas('Knorr', 'DOMATES ÇORBASI'), 'Knorr, domates çorbası, 60 g');
    expect(bas('İçim', 'ICIM RAHAT SÜT'), 'ıcım rahat süt, 60 g');
    expect(bas('Eti', 'Etimek'), 'Eti, Etimek, 60 g');
    expect(ozetCumlesi(_satir({'marka': 'X', 'urun_adi': 'a b c d e f g h i'})), contains('Ürün adını'));
    expect(ozetCumlesi({'urun_adi': ('KDV DAHİLDİR', false)}), startsWith('Ürün adını'));
    expect(ozetCumlesi(_satir({'urun_adi': 'TETT 30.07.2027'})), startsWith('Ürün adını'));
  });
  test('tarih uyarısı özette ve cevapta', () {
    String o(String t) => ozetCumlesi(_satir({'skt': t}));
    expect(o('31/10/2026'), contains('31/10/2026. Dikkat, okuduğum tarihe göre son kullanma tarihi geçmiş.'));
    expect(o('01/11/2026'), contains('Dikkat, bugün son gün.'));
    expect(o('03/11/2026'), contains('2 gün kaldı.'));
    expect(o('03/2027'), isNot(contains('kaldı')));
    expect(cevapla('son kullanma tarihi ne zaman', _satir({'skt': '10/2026'})).metin, contains('geçmiş'));
  });
  test('tam özet', () {
    expect(
        ozetCumlesi(_satir({'marka': 'UNO', 'gramaj': '450 g', 'fiyat': '101,50', 'skt': '22/12/2026', 'kalori': '239'})),
        'uno, 450 g. Fiyatı 101,50 TL. Son kullanma tarihi 22/12/2026. Ürün adını okuyamadım.');
  });
  test('okunamayanlar söylenir; birim ve ay/yıl tarihi', () {
    expect(ozetCumlesi(_satir({'marka': 'Pınar', 'gramaj': '0.06 kg', 'skt': '03/2027'})),
        'Pınar, 60 g. Son kullanma tarihi Mart 2027. Ürün adını ve fiyatı okuyamadım.');
    expect(ozetCumlesi(_satir({'gramaj': '1 l'})),
        '1 L. Ürün adını, markayı, fiyatı ve son kullanma tarihini okuyamadım.');
    expect(ozetCumlesi(_satir({})), 'Ürün adını, markayı, miktarı, fiyatı ve son kullanma tarihini okuyamadım.');
  });
  test('emin olunmayanlar adıyla söylenir', () {
    expect(
        ozetCumlesi({'marka': ('uno', true), 'gramaj': ('450 g', false), 'fiyat': ('10', true), 'skt': ('03/2027', false)}),
        'uno, 450 g. Fiyatı 10 TL. Son kullanma tarihi Mart 2027. Ürün adını okuyamadım. '
        'Şunlardan emin değilim: miktar ve son kullanma tarihi.');
    expect(ayrintiCumlesi({'icindekiler_ilk5': ('un; su', true), 'tuz': ('1 g', false)}),
        endsWith('tuz 1 g. Şundan emin değilim: tuz.'));
  });
  test('ayrıntı', () {
    expect(
        ayrintiCumlesi(_satir({
          'icindekiler_ilk5': 'TAM BUĞDAY UNU; içme suyu',
          'kalori': '239',
          'yag': '1.5 g',
          'tuz': '0.8 g',
        })),
        'İçindekiler, 2 malzeme: tam buğday unu, içme suyu. Yüz gramında 239 kilokalori, yağ 1,5 g, tuz 0,8 g.');
    expect(ayrintiCumlesi(_satir({})), 'İçindekileri okuyamadım. Besin değerlerini okuyamadım.');
  });
  test('içindekilerin tamamı okunur, yalnız ilk 5 değil', () {
    final hepsi = [for (var i = 1; i <= 17; i++) 'malzeme $i'];
    final s = _satir({'icindekiler_ilk5': hepsi.take(5).join('; '), 'icindekiler': hepsi.join('; ')});
    expect(ayrintiCumlesi(s), startsWith('İçindekiler, 17 malzeme: ${hepsi.join(', ')}.'));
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
