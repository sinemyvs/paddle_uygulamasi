// Tarih bildirimi, karşılaştırma, pişirme satırları, barkoddan tanıma, yön ve bip.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/ocr/paddle_ocr.dart';
import 'package:paddle_ocr/soru/karsilastir.dart';
import 'package:paddle_ocr/soru/pisirme.dart';
import 'package:paddle_ocr/soru/soru_cevap.dart';
import 'package:paddle_ocr/telefon.dart';
import 'package:paddle_ocr/urun_kayitlari.dart';
import 'package:paddle_ocr/yonlendirme/yonlendirme.dart';

void main() {
  final a = UrunKaydi({'marka': 'Pınar', 'gramaj': '1 l', 'skt': '25/12/2026', 'seker': '4.7 g', 'fiyat': '40,00',
      'kesin_alanlar': 'skt,seker,fiyat', 'barkod': '8690504117858'});
  final b = UrunKaydi({'marka': 'Sütaş', 'gramaj': '1 l', 'skt': '03/2027', 'seker': '5 g', 'fiyat': '35,50',
      'kesin_alanlar': 'fiyat'});

  test('bildirim: iki gün önce ve son gün; geçmiş olan kurulmaz', () {
    final l = bildirimler([b, a], DateTime(2026, 12, 21, 12));
    expect([for (final x in l) (x.gun.month, x.gun.day)], [(12, 23), (12, 25), (3, 29), (3, 31)]);
    expect(l.first.metin, 'Pınar, 1 l: son kullanma tarihine 2 gün kaldı.');
    expect(l.last.metin, contains('emin olamamıştım'));
    expect(bildirimler([a], DateTime(2026, 12, 25, 11)), isEmpty);
    expect(bildirimler([UrunKaydi({})], DateTime(2026)), isEmpty);
  });

  test('karşılaştırma', () {
    final s = karsilastir(a, b);
    expect(s, contains('Fiyat: birincide 40,00 TL, ikincide 35,50 TL. Az olan Sütaş, 1 l.'));
    expect(s, contains('Yüz gramdaki değerler. Şeker: birincide 4,7 g, ikincide 5 g. Az olan Pınar, 1 l.'));
    expect(s, endsWith('Şunlardan emin değilim: şeker.'));
    expect(karsilastir(a, UrunKaydi({'marka': 'X'})), contains('karşılaştıramıyorum'));
  });

  test('kayıttan sonra yeni bilgi: boşken okunan ya da değişen kesin değer', () {
    final k = {'marka': ('Pınar', true), 'fiyat': ('', false), 'icindekiler': ('süt', true)};
    expect(kayittanSonraYeni(k, k), isFalse);
    expect(kayittanSonraYeni(k, {...k, 'fiyat': ('40,00', false)}), isFalse); // tek karede okundu
    expect(kayittanSonraYeni(k, {...k, 'fiyat': ('40,00', true)}), isTrue);
    expect(kayittanSonraYeni(k, {...k, 'marka': ('Sütaş', true)}), isTrue);
    expect(kayittanSonraYeni(k, {...k, 'icindekiler': ('süt; tuz', true)}), isFalse);
  });

  test('aynı kayıt güncellenir, ikinci satır oluşmaz', () {
    final d = Directory.systemTemp.createTempSync('kayit');
    final f = File('${d.path}/urun_tablosu.csv')..writeAsStringSync('\ufeffurun_no;marka;foto\n1;A;a.jpg\n2;B;\n');
    expect(satiriDegistir(f, '1', ['1', 'A; "yeni"', 'b.jpg']), isTrue);
    expect(satiriDegistir(f, '9', ['9', '', '']), isFalse);
    final l = kayitlariOku(d);
    expect([for (final k in l) (k.no, k.deger['marka'])], [('2', 'B'), ('1', 'A; "yeni"')]);
    d.deleteSync(recursive: true);
  });

  test('barkoddan tanıma', () {
    expect(barkodlaBul([b, a], '8690504117858'), a);
    expect(barkodlaBul([b, a], '1'), isNull);
  });

  Satir s(String m) => Satir(m, 0.95, [0, 0, 10, 10]);
  test('pişirme satırları', () {
    final l = [s('Kazandibini 3,5 su bardağı süt ile karıştırarak pişirin.'), s('Ocaktan alın.'), s('önceden 180°C ısıtılmış fırında 20 dakika')];
    expect(pisirmeBul(l).$1, 'Kazandibini 3,5 su bardağı süt ile karıştırarak pişirin. Ocaktan alın. önceden 180°C ısıtılmış fırında 20 dakika');
    expect(pisirmeBul([s('100 g tarifine göre hazırlanmış'), s('Enerji 5')]).$1, '');
    expect(cevapla('nasıl pişirilir', {'pisirme': ('5 dakika kaynatın', false)}).metin, contains('5 dakika kaynatın'));
    expect(cevapla('nasıl pişirilir', {}).metin, contains('okuyamadım'));
  });

  test('yön: tek kenardan kesilen yazı; bip netleştikçe sıklaşır', () {
    List<Satir> l(int x0, int x1) => [for (var i = 0; i < 5; i++) Satir('yazı', 0.95, [x0, i * 20, x1, i * 20 + 15])];
    expect(KareOzeti.satirlardan(l(0, 500), 1000).solKesik, isTrue);
    expect(KareOzeti.satirlardan(l(500, 1000), 1000).sagKesik, isTrue);
    final iki = KareOzeti.satirlardan(l(0, 1000), 1000);
    expect((iki.solKesik, iki.sagKesik, iki.tasiyor), (false, false, true));
    final y = Yonlendirme();
    Soz? soz;
    for (var t = 0; t < 7000 && soz == null; t += 500) {
      soz = y.kare(t, KareOzeti.satirlardan(l(0, 500), 1000), const {}).soz;
    }
    expect(soz!.tur, SozTuru.sola);
    expect(soz.metin, contains('sola kaydırın'));
    int bip(int n) => Yonlendirme.bipAraligi(KareOzeti(n, 0.95, false))!;
    expect(bip(2) > bip(8) && bip(8) > bip(30), isTrue);
    expect(Yonlendirme.bipAraligi(const KareOzeti(0, 0, false)), isNull);
  });

  final kayit = File('../telefon_dosyalari_3/canli_log.jsonl');
  test('market kaydında pişirme satırları', () {
    final t = PisirmeToplayici();
    final gorulen = <String>{};
    for (final x in kayit.readAsLinesSync()) {
      if (!x.contains('"okunan"')) continue;
      final o = (jsonDecode(x) as Map)['okunan'];
      if (o is! List) continue;
      final l = [for (final y in o) if (y is Map) Satir(y['metin'] as String, (y['guven'] as num).toDouble(), (y['kutu'] as List).cast<int>())];
      if (pisirmeBul(l).$1.isNotEmpty) gorulen.add(pisirmeBul(l).$1.substring(0, 25));
      t.ekle(l);
    }
    // ignore: avoid_print
    print('PISIRME ${gorulen.length} kare; en iyisi: ${t.metin}');
    expect(t.metin, contains('dakika'));
  }, skip: !kayit.existsSync());
}
