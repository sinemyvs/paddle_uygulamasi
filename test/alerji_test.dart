// Alerji uyarısı (lib/soru/alerji.dart) ve "Yanlış okudu" (lib/yonlendirme/yeniden_okuma.dart).
import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/alan_cikar.dart';
import 'package:paddle_ocr/soru/alerji.dart';
import 'package:paddle_ocr/soru/yonetmelik.dart';
import 'package:paddle_ocr/yonlendirme/yeniden_okuma.dart';
import 'package:paddle_ocr/yonlendirme/yonlendirme.dart';

Map<String, (String, bool)> _s(String icindekiler, {String ad = ''}) =>
    {'icindekiler': (icindekiler, true), 'urun_adi': (ad, true)};

void main() {
  test('seçenekler Ek-1: 14 grup, hepsi geçerli', () {
    expect(alerjiGruplari.length, 14);
    expect({...alerjiGruplari.map((a) => a.anahtar), ...alerjiTurleri.values.expand((l) => l)}.every(gecerliAlerji), isTrue);
    expect(alerjiAdi('gluten'), 'gluten içeren tahıllar');
    expect(alerjiAdi('buğday'), 'buğday');
  });

  test('uyarı: tek tür, grup, ek almış ve büyük harfli yazım', () {
    expect(alerjiUyarisi(alerjiBul(_s('şeker; FINDIK EZMESİ; süt tozu'), ['fındık'])),
        'Dikkat! Alerji listenizden fındık bulundu. Pakette yazan: fındık ezmesi.');
    expect(alerjiBul(_s('şeker; badem; kavrulmuş kaju'), ['sert kabuklu meyve']).values.single, ['badem', 'kavrulmuş kaju']);
    expect(alerjiBul(_s('şeker; badem'), ['fındık']), isEmpty);
    expect(alerjiBul(_s('buğday unu'), ['gluten']).keys, ['gluten']);
    expect(alerjiBul(_s('peynir altı suyu tozu'), ['süt']).keys, ['süt']);
  });

  test('ürün adı da denetlenir; "-siz" uyarı vermez', () {
    expect(alerjiBul(_s('', ad: 'Fındıklı Gofret'), ['fındık']).values.single, ['Fındıklı Gofret']);
    expect(alerjiBul(_s('pirinç unu', ad: 'Glutensiz Kek'), ['gluten']), isEmpty);
    expect(alerjiBul(_s('laktozsuz süt'), ['süt']).keys, ['süt']);
  });

  test('bulunmayınca güvenli denmez', () {
    expect(alerjiDurumu(_s('un; su'), []), '');
    expect(alerjiDurumu(_s(''), ['süt']), contains('denetleyemedim'));
    expect(alerjiDurumu(_s('un; su'), ['süt']), contains('yalnız buna güvenmeyin'));
  });

  test('her Ek-1 kelimesi kendi seçiminde bulunur', () {
    for (final g in ek1Alerjenler) {
      for (final k in g.kelimeler) {
        expect(alerjiBul(_s(k), [k]), isNotEmpty, reason: k);
        expect(alerjiBul(_s(k), [g.kelimeler.first]), isNotEmpty, reason: '$k, grup');
      }
    }
  });

  test('alanSifirla yalnız o alanı siler, yeniden oylanır', () {
    final t = UrunTablosu();
    final a = {'fiyat': [('24,50', 5.0)], 'gramaj': [('150 g', 5.0)], 'icindekiler': [('un; su', 5.0)]};
    t.ekleAdaylar(a);
    t.ekleAdaylar(a);
    t.alanSifirla('fiyat');
    t.alanSifirla('icindekiler');
    expect(t.satir()['fiyat']!.$1, '');
    expect(t.satir()['icindekiler']!.$1, '');
    expect(t.satir()['gramaj'], ('150 g', true));
    t.ekleAdaylar({'fiyat': [('29,50', 5.0)]});
    expect(t.satir()['fiyat'], ('29,50', false));
    t.ekleAdaylar({'fiyat': [('29,50', 5.0)]});
    expect(t.satir()['fiyat'], ('29,50', true));
  });

  test('yeniden okuma: yeni değer, aynı değer, okunamayan', () {
    final y = YenidenOkuma();
    y.baslat(0, 'fiyat', {'fiyat': ('24,50', true)});
    expect(y.kare(1000, {'fiyat': ('29,50', true)}), isNull); // en az 3 sn oy toplanır
    expect(y.kare(3000, {'fiyat': ('29,50', false)}), isNull);
    expect(y.kare(3500, {'fiyat': ('29,50', true)}), 'Fiyat yeniden okundu: 29,50 TL.');
    expect(y.grup, isNull);
    y.baslat(0, 'fiyat', {'fiyat': ('24,50', true)});
    expect(y.kare(3500, {'fiyat': ('24,50', true)}), 'Fiyat yine aynı okundu: 24,50 TL.');
    y.baslat(0, 'skt', {'skt': ('03/2027', true)});
    expect(y.kare(12000, const {}), contains('henüz okunmadı'));
    expect(y.kare(13000, const {}), isNull);
    expect(y.kare(30000, const {}), 'Son kullanma tarihi yeniden okunamadı.');
    expect(y.grup, isNull);
  });

  test('silinen bilgi yönlendirmede yeniden eksik sayılır', () {
    const iyi = KareOzeti(5, 0.95, false);
    final s = {'skt': ('1', true)};
    final y = Yonlendirme()..kare(0, iyi, s);
    y.unut('skt');
    y.kare(5000, iyi, s, konusabilir: false);
    y.soylendi('skt');
    expect(y.kare(5500, iyi, s).soz, isNull);
  });
}
