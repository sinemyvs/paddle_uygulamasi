// Sesli yönlendirme kararları (lib/yonlendirme/yonlendirme.dart) ve 14 Aralık market kaydında oynatma.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/alan_cikar.dart';
import 'package:paddle_ocr/ocr/paddle_ocr.dart';
import 'package:paddle_ocr/urun_kayitlari.dart';
import 'package:paddle_ocr/yonlendirme/yonlendirme.dart';

const _iyi = KareOzeti(5, 0.95, false), _bos = KareOzeti(0, 0, false);
Map<String, (String, bool)> _s(List<String> kesin) => {for (final a in kesin) a: ('x', true)};
const _hepsi = ['marka', 'gramaj', 'skt', 'kalori', 'yag', 'tuz', 'icindekiler_ilk5'];

void main() {
  test('okunanlar birlikte söylenir, kesin olmayan söylenmez, tekrar edilmez', () {
    final y = Yonlendirme();
    expect(y.kare(0, _iyi, {'fiyat': ('5', false)}).soz, isNull);
    expect(y.kare(500, _iyi, _s(['fiyat', 'skt'])).soz!.metin, 'Son kullanma tarihi ve fiyat okundu.');
    expect(y.kare(4000, _iyi, _s(['fiyat', 'skt'])).soz, isNull);
    expect(y.kare(4500, _iyi, _s(['icindekiler_ilk5'])).soz!.metin, 'İçindekiler okundu.');
  });

  test('konuşulamazken söz kaybolmaz', () {
    final y = Yonlendirme();
    expect(y.kare(0, _iyi, _s(['fiyat']), konusabilir: false).soz, isNull);
    expect(y.kare(900, _iyi, _s(['fiyat'])).soz!.metin, 'Fiyat okundu.');
  });

  test('ürün bitti bir kez söylenir, sonra öneri gelmez, yeni üründe baştan başlar', () {
    final y = Yonlendirme();
    expect(y.kare(0, _iyi, _s(_hepsi)).soz!.tur, SozTuru.bitti);
    for (var t = 1000; t < 60000; t += 1000) {
      expect(y.kare(t, _bos, _s(_hepsi)).soz, isNull);
    }
    y.sifirla();
    expect(y.kare(61000, _iyi, _s(_hepsi)).soz!.tur, SozTuru.bitti);
  });

  test('yazı yoksa öneri: en çok 3 kez, en az 15 sn arayla; yazı görülünce titrer', () {
    final y = Yonlendirme();
    final zaman = <int>[];
    for (var t = 0; t < 120000; t += 500) {
      final k = y.kare(t, _bos, const {});
      expect(k.titre, isFalse);
      if (k.soz != null) {
        // Hiç yazı görülmezken eksik bilgi değil yazının görülmediği söylenir.
        expect(k.soz!.tur, SozTuru.yaziYok);
        zaman.add(t);
      }
    }
    expect(zaman, [4000, 19000, 34000]);
    expect(y.kare(120500, _iyi, const {}).titre, isTrue);
    expect(y.kare(121000, _iyi, const {}).titre, isFalse);
  });

  test('net değil / sığmıyor / eksik: tek kareyle söylenmez', () {
    final y = Yonlendirme();
    const kotu = KareOzeti(5, 0.4, false);
    expect(y.kare(0, kotu, const {}).soz, isNull);
    expect(y.kare(500, kotu, const {}).soz, isNull);
    expect(y.kare(1000, kotu, const {}).soz!.tur, SozTuru.netDegil);
    final z = Yonlendirme();
    const tasan = KareOzeti(5, 0.9, true);
    Soz? s;
    for (var t = 0; t <= 8000; t += 1000) {
      s = z.kare(t, tasan, const {}).soz;
      if (t < 8000) expect(s, isNull);
    }
    expect(s!.tur, SozTuru.tasiyor);
    final e = Yonlendirme()..kare(0, _iyi, _s(['skt', 'marka']));
    for (var t = 1000; t <= 8000; t += 1000) {
      s = e.kare(t, _iyi, _s(['skt', 'marka'])).soz;
    }
    expect(s!.metin, 'İçindekiler ve besin değerleri henüz okunmadı. Ürünü yavaşça çevirin.');
  });

  test('yeni bilgi gelmezse okunanlar ve eksikler bir kez özetlenir; en çok iki kez', () {
    final y = Yonlendirme();
    List<String> git(int bas, int son, List<String> kesin) => [
          for (var t = bas; t < son; t += 500)
            if (y.kare(t, _iyi, _s(kesin)).soz case final s? when s.tur == SozTuru.takildi) s.metin,
        ];
    expect(git(0, 90000, ['marka', 'fiyat']), ['Okuduklarım: ürün adı ve fiyat. '
        'Eksik olanlar: son kullanma tarihi, içindekiler, besin değerleri ve miktar.']);
    expect(git(90000, 150000, ['marka', 'fiyat', 'skt']), hasLength(1));
    expect(git(150000, 210000, ['marka', 'fiyat', 'skt', 'gramaj']), isEmpty);
    y.sifirla();
    expect(git(300000, 340000, ['marka']), hasLength(1));
    y.sifirla();
    y.tamam(); // kaydedildi: öneri de özet de yok
    for (var t = 400000; t < 460000; t += 500) {
      expect(y.kare(t, _bos, const {}).soz, isNull);
    }
    expect(Yonlendirme.durum(const {}), 'Henüz bir bilgi okuyamadım.');
    expect(Yonlendirme.durum(_s(_hepsi)), endsWith('Eksik yok.'));
  });

  test('karanlık: 2,5 sn sürerse bir kez; aydınlanınca süre baştan; kullanıcı karar verdiyse hiç', () {
    final k = KaranlikBekcisi();
    expect([k.kare(0, 20), k.kare(2000, 20), k.kare(2200, 90), k.kare(3000, 20), k.kare(5000, 20)], everyElement(isFalse));
    expect(k.kare(5500, 20), isTrue);
    expect(k.kare(9000, 20), isFalse);
    final b = KaranlikBekcisi()..birak();
    expect([b.kare(0, 5), b.kare(9000, 5)], everyElement(isFalse));
  });

  test('kare özeti: kenardan taşma', () {
    Satir s(int a, int b) => Satir('yazı', 0.9, [a, 0, b, 20]);
    expect(KareOzeti.satirlardan([s(0, 500), s(2, 600), s(400, 999), s(500, 1000)], 1000).tasiyor, isTrue);
    expect(KareOzeti.satirlardan([s(0, 500), s(2, 600), s(400, 700)], 1000).tasiyor, isFalse);
  });

  // Kayıt depoda yok (bilgisayarda); yoksa atlanır.
  final kayit = File('../telefon_dosyalari_3/canli_log.jsonl');
  test('14 Aralık market kaydında oynatma', () {
    final kayitlar = [
      for (final k in kayitlariOku(Directory('../telefon_dosyalari_3'))) if (k.zaman != null) k.zaman!
    ]..sort();
    final y = Yonlendirme();
    final takip = UrunTakip();
    final say = <SozTuru, int>{};
    final ornek = <String>[];
    DateTime? ilk, onceki;
    var ki = 0, kare = 0, titre = 0, biten = 0;
    var aktifSn = 0.0;
    for (final l in kayit.readAsLinesSync()) {
      final Map v;
      try {
        v = jsonDecode(l) as Map;
      } catch (_) {
        continue;
      }
      if (v['okunan'] is! List || v['boyut'] == null) continue;
      final z = DateTime.parse(v['zaman'] as String);
      ilk ??= z;
      while (ki < kayitlar.length && kayitlar[ki].isBefore(z)) {
        if (!kayitlar[ki].isBefore(ilk)) {
          if (y.bitti) biten++;
          takip.bitir();
          y.sifirla();
        }
        ki++;
      }
      if (onceki != null && z.difference(onceki).inSeconds < 10) aktifSn += z.difference(onceki).inMilliseconds / 1000;
      onceki = z;
      final s = [
        for (final x in v['okunan'] as List)
          Satir(x['metin'] as String, (x['guven'] as num).toDouble(), [for (final n in x['kutu'] as List) (n as num).toInt()],
              egim: (x['egim'] as num?)?.toDouble())
      ];
      takip.ekle(s);
      final r = y.kare(z.millisecondsSinceEpoch, KareOzeti.satirlardan(s, int.parse((v['boyut'] as String).split('x')[0])),
          takip.tablo.satir());
      kare++;
      if (r.titre) titre++;
      if (r.soz != null) {
        say[r.soz!.tur] = (say[r.soz!.tur] ?? 0) + 1;
        ornek.add('${z.toIso8601String().substring(11, 19)} ${r.soz!.metin}');
      }
    }
    final toplam = say.values.fold(0, (a, b) => a + b);
    // ignore: avoid_print
    print('OZET $kare kare, ${(aktifSn / 60).toStringAsFixed(1)} dk, kayıt ${kayitlar.where((k) => !k.isBefore(ilk!)).length}, '
        'söz $toplam, titreşim $titre, kayıttan önce bitti $biten\nOZET $say\n${ornek.take(45).map((e) => 'SOZ $e').join('\n')}');
    expect(toplam, greaterThan(0));
  }, skip: kayit.existsSync() ? false : 'market kaydı yok');
}
