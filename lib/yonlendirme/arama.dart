// Rafta ürün bulma: "süt bul" denince kameradaki yazılarda o söz aranır, bulunduğu yere göre sözle yönlendirilir.
// Dayanak: ShopTalk (Kulyukin ve Kutiyanawala, 2010) "sola/sağa kaydır" sözlü yönlendirmesi; AudiVision'ın
// "Bul" modu (söz görününce titreşim ve ses); Seeing AI (yaklaştıkça sıklaşan bip); Ruan ve ark. (2026)
// ürün alındıktan sonra doğru ürün mü diye denetleme. Ayrıntı: Sesli Etiket yöntem belgesi, Aşama 6.
import 'dart:math' as math;

import '../ocr/paddle_ocr.dart' show Satir;
import '../soru/soru_cevap.dart' show katla;

/// "süt bul", "ülker bisküvi ara" → aranan söz ("süt", "ülker bisküvi"); arama komutu değilse null.
String? aramaSozu(String metin) {
  final k = metin.trim().split(RegExp(r'\s+')).where((w) => katla(w).isNotEmpty).toList();
  if (k.length < 2 || k.length > 4) return null;
  final son = katla(k.last);
  if (son != 'bul' && son != 'ara') return null;
  return k.sublist(0, k.length - 1).map((w) => w.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '')).join(' ');
}

/// Aranan sözün kökleri: belirtme eki atılır (sütü → sut, makarnayı → makarna). Karşılaştırma [katla] biçimindedir.
List<String> aramaKokleri(String soz) => [
      for (final w in katla(soz).split(' '))
        if (w.length >= 5 && (w.endsWith('yi') || w.endsWith('yu')))
          w.substring(0, w.length - 2)
        else if (w.length >= 4 && (w.endsWith('i') || w.endsWith('u')))
          w.substring(0, w.length - 1)
        else if (w.isNotEmpty)
          w,
    ];

int _uzaklik(String a, String b) {
  var onceki = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final simdi = [i, ...List.filled(b.length, 0)];
    for (var j = 1; j <= b.length; j++) {
      simdi[j] = math.min(math.min(simdi[j - 1] + 1, onceki[j] + 1), onceki[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
    }
    onceki = simdi;
  }
  return onceki[b.length];
}

/// Okunan kelime kökü içeriyor mu? Kısa köklerde tam eşleşme; 5 harf ve üstünde bir harflik okuma hatası kabul.
bool _uyar(String kelime, String kok) {
  if (kok.length < 3) return kelime == kok;
  if (kelime.contains(kok)) return true;
  if (kok.length < 5) return false;
  if (_uzaklik(kelime, kok) <= 1) return true;
  return kelime.length > kok.length && _uzaklik(kelime.substring(0, kok.length), kok) <= 1;
}

typedef Konum = ({double x, double y, double boy});
typedef AramaSonucu = ({String? soz, bool goruldu, bool bitti, bool bulundu});

class Arama {
  final String soz; // söylendiği gibi ("süt")
  final List<String> kokler;
  final int basladi;
  int _sonSoz;
  int _sonGorulen = -1;
  String? _sonYon;
  bool _gordu = false;

  /// Yazının genişliği ekranın bu oranını geçince ürün elle alınacak kadar yakındır.
  static const yakinBoy = 0.30;
  static const enUzunMs = 120000;
  static const sessizMs = 8000; // hiç görülmezse bu aralıkla hatırlatılır
  static const kaybolduMs = 4000;

  Arama(this.soz, int ms)
      : kokler = aramaKokleri(soz),
        basladi = ms,
        _sonSoz = ms;

  /// Bütün kökler karede okunduysa eşleşen satırların ortası ve genişliği (görüntünün oranı olarak).
  Konum? konum(List<Satir> satirlar, int genislik, int yukseklik) {
    if (kokler.isEmpty || genislik <= 0 || yukseklik <= 0) return null;
    final uyan = <Satir>[];
    final bulunan = <String>{};
    for (final s in satirlar) {
      if (s.guven < 0.5) continue;
      final kelimeler = katla(s.metin).split(' ');
      var bu = false;
      for (final k in kokler) {
        if (kelimeler.any((w) => _uyar(w, k))) {
          bulunan.add(k);
          bu = true;
        }
      }
      if (bu) uyan.add(s);
    }
    if (bulunan.length < kokler.toSet().length) return null;
    final x0 = uyan.map((s) => s.kutu[0]).reduce(math.min), y0 = uyan.map((s) => s.kutu[1]).reduce(math.min);
    final x1 = uyan.map((s) => s.kutu[2]).reduce(math.max), y1 = uyan.map((s) => s.kutu[3]).reduce(math.max);
    return (x: (x0 + x1) / 2 / genislik, y: (y0 + y1) / 2 / yukseklik, boy: (x1 - x0) / genislik);
  }

  static String yon(Konum p) => p.x < 0.33
      ? 'Biraz sola'
      : p.x > 0.67
          ? 'Biraz sağa'
          : p.y < 0.3
              ? 'Biraz yukarı'
              : p.y > 0.7
                  ? 'Biraz aşağı'
                  : 'Tam önünüzde, yaklaşın';

  /// Bir kare: söylenecek söz (null: sus), yazı göründü mü, arama bitti mi, bulundu mu.
  /// [konusabilir] false iken (uygulama konuşuyor ya da dinliyor) yön sözü üretilmez, bitiş yine bildirilir.
  AramaSonucu kare(int ms, List<Satir> satirlar, int genislik, int yukseklik, {bool konusabilir = true}) {
    final p = konum(satirlar, genislik, yukseklik);
    if (p != null && (p.boy >= yakinBoy || (p.boy >= 0.2 && yon(p).startsWith('Tam')))) {
      return (
        soz: 'Buldum, tam önünüzde. Ürünü alıp kameraya yakın tutun, okuyacağım.',
        goruldu: true,
        bitti: true,
        bulundu: true,
      );
    }
    if (ms - basladi > enUzunMs) {
      return (soz: 'Bulamadım, aramayı bitirdim. Yeniden aramak için ${this.soz} bul deyin.', goruldu: false, bitti: true, bulundu: false);
    }
    String? soz;
    if (p == null) {
      final kayip = _gordu && ms - _sonGorulen >= kaybolduMs && ms - _sonSoz >= kaybolduMs;
      if (konusabilir && (kayip || ms - _sonSoz >= sessizMs)) {
        soz = _gordu ? 'Yazı kayboldu. Telefonu yavaşça geri getirin.' : 'Henüz göremedim. Telefonu yavaşça sağa sola gezdirin.';
      }
    } else {
      _sonGorulen = ms;
      final y = yon(p);
      if (konusabilir) {
        if (!_gordu) {
          soz = '${this.soz} yazısını gördüm. $y.';
        } else if ((y != _sonYon && ms - _sonSoz >= 1200) || ms - _sonSoz >= 3000) {
          soz = '$y.';
        }
      }
      if (soz != null) {
        _gordu = true;
        _sonYon = y;
      }
    }
    if (soz != null) _sonSoz = ms;
    return (soz: soz, goruldu: p != null, bitti: false, bulundu: false);
  }
}
