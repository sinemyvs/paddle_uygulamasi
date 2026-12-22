// Rafta ürün bulma: komut, kök, eşleşme, yön sözü ve bitiş.
import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/ocr/paddle_ocr.dart' show Satir;
import 'package:paddle_ocr/yonlendirme/arama.dart';
import 'package:paddle_ocr/yonlendirme/komut.dart';

/// 1000x1000 karede [x0]..[x1] genişliğinde, dikeyde ortada bir satır.
Satir _s(String metin, int x0, int x1, {int y0 = 480, int y1 = 520, double guven = 0.95}) =>
    Satir(metin, guven, [x0, y0, x1, y1]);

void main() {
  test('arama sözü: "... bul" ve "... ara"; başka söz değil', () {
    expect(aramaSozu('süt bul'), 'süt');
    expect(aramaSozu('Ülker bisküvi bul.'), 'Ülker bisküvi');
    expect(aramaSozu('makarnayı ara'), 'makarnayı');
    expect(aramaSozu('bul'), isNull);
    expect(aramaSozu('süt nerede'), isNull);
    expect(aramaSozu('bu ürünün son kullanma tarihini bul'), isNull); // uzun söz sorudur
    expect(kameraKomutu('süt bul'), Komut.bul);
    expect(kameraKomutu('dur'), Komut.aramaBitir);
    expect(kameraKomutu('aramayı bitir'), Komut.aramaBitir);
    expect(kameraKomutu('ana sayfa'), Komut.anaSayfa);
  });

  test('kök: belirtme eki atılır', () {
    expect(aramaKokleri('sütü'), ['sut']);
    expect(aramaKokleri('makarnayı'), ['makarna']);
    expect(aramaKokleri('Ülker bisküvi'), ['ulker', 'biskuv']);
    expect(aramaKokleri('çay'), ['cay']);
  });

  test('eşleşme: büyük harf, Türkçe harf ve bir harflik okuma hatası', () {
    final a = Arama('süt', 0);
    expect(a.konum([_s('PINAR SÜT 1 L', 400, 600)], 1000, 1000), isNotNull);
    expect(a.konum([_s('Tam Yağlı Sut', 400, 600)], 1000, 1000), isNotNull);
    expect(a.konum([_s('SUTAŞ AYRAN', 400, 600)], 1000, 1000), isNotNull); // "süt" geçiyor: doğrulama bu yüzden var
    expect(a.konum([_s('YOĞURT', 400, 600)], 1000, 1000), isNull);
    expect(a.konum([_s('PINAR SÜT', 400, 600, guven: 0.3)], 1000, 1000), isNull); // güvensiz okuma sayılmaz
    final b = Arama('makarnayı', 0);
    expect(b.konum([_s('FİLİZ MAKARNA', 400, 600)], 1000, 1000), isNotNull);
    expect(b.konum([_s('MAKAPNA', 400, 600)], 1000, 1000), isNotNull); // bir harf yanlış okunmuş
    // İki kelimelik aramada ikisi de görülmeli.
    final c = Arama('Ülker bisküvi', 0);
    expect(c.konum([_s('ÜLKER ÇİKOLATA', 400, 600)], 1000, 1000), isNull);
    expect(c.konum([_s('ÜLKER', 400, 600), _s('Bisküvi', 420, 580, y0: 530, y1: 560)], 1000, 1000), isNotNull);
  });

  test('yön: yazının ekrandaki yerine göre', () {
    expect(Arama.yon((x: 0.1, y: 0.5, boy: 0.1)), 'Biraz sola');
    expect(Arama.yon((x: 0.9, y: 0.5, boy: 0.1)), 'Biraz sağa');
    expect(Arama.yon((x: 0.5, y: 0.1, boy: 0.1)), 'Biraz yukarı');
    expect(Arama.yon((x: 0.5, y: 0.9, boy: 0.1)), 'Biraz aşağı');
    expect(Arama.yon((x: 0.5, y: 0.5, boy: 0.1)), 'Tam önünüzde, yaklaşın');
  });

  test('akış: görülmeyince hatırlatır, görülünce yön söyler, sık konuşmaz, yaklaşınca biter', () {
    final a = Arama('süt', 0);
    // 8 saniye hiç görülmezse bir kez hatırlatılır.
    expect(a.kare(1000, [], 1000, 1000).soz, isNull);
    expect(a.kare(8000, [], 1000, 1000).soz, 'Henüz göremedim. Telefonu yavaşça sağa sola gezdirin.');
    expect(a.kare(9000, [], 1000, 1000).soz, isNull);
    // Solda görüldü.
    var r = a.kare(10000, [_s('SÜT', 50, 150)], 1000, 1000);
    expect(r.goruldu, isTrue);
    expect(r.soz, 'süt yazısını gördüm. Biraz sola.');
    // Aynı yön hemen tekrarlanmaz; yön değişince 1,2 sn sonra söylenir.
    expect(a.kare(10500, [_s('SÜT', 50, 150)], 1000, 1000).soz, isNull);
    expect(a.kare(10800, [_s('SÜT', 450, 550)], 1000, 1000).soz, isNull);
    expect(a.kare(11300, [_s('SÜT', 450, 550)], 1000, 1000).soz, 'Tam önünüzde, yaklaşın.');
    // Uygulama konuşurken söz üretilmez ama görülme bildirilir (titreşim için).
    r = a.kare(15000, [_s('SÜT', 450, 550)], 1000, 1000, konusabilir: false);
    expect((r.soz, r.goruldu), (null, true));
    // Kaybolunca 4 sn sonra söylenir.
    expect(a.kare(19500, [], 1000, 1000).soz, 'Yazı kayboldu. Telefonu yavaşça geri getirin.');
    // Yazı ekranın üçte birinden genişse ürün elle alınacak kadar yakındır.
    r = a.kare(20000, [_s('SÜT', 300, 700)], 1000, 1000);
    expect((r.bitti, r.bulundu), (true, true));
    expect(r.soz, startsWith('Buldum'));
  });

  test('iki dakikada bulunamazsa arama biter', () {
    final a = Arama('süt', 0);
    final r = a.kare(Arama.enUzunMs + 1, [], 1000, 1000);
    expect((r.bitti, r.bulundu), (true, false));
    expect(r.soz, 'Bulamadım, aramayı bitirdim. Yeniden aramak için süt bul deyin.');
  });
}
