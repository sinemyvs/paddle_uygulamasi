// Barkod (EAN-13 / EAN-8): kamera karesinden, internetsiz ve ek paket olmadan okunur. Kullanıcı barkodu aramaz;
// ürünü çevirirken görülen karede bulunur. Amaç yalnız daha önce kaydedilen ürünü tanımak.
// Yöntem: görüntüden aralıklı satırlar (ve yan duran barkod için sütunlar) alınır, siyah-beyaz çizgi genişlikleri
// rakam kalıplarıyla karşılaştırılır. Denetim rakamı tutmalı ve aynı numara en az iki satırda görülmeli.
import 'dart:typed_data';

import 'ocr/paddle_ocr.dart' show RgbGoruntu;

// Rakamların çizgi genişlikleri (L kodu); G kodu bunun tersidir.
const _l = [
  [3, 2, 1, 1], [2, 2, 2, 1], [2, 1, 2, 2], [1, 4, 1, 1], [1, 1, 3, 2],
  [1, 2, 3, 1], [1, 1, 1, 4], [1, 3, 1, 2], [1, 2, 1, 3], [3, 1, 1, 2],
];
// EAN-13'te ilk rakam, soldaki altı rakamın L/G sırasından çıkar (G = 1).
const _ilk = {
  0x00: 0, 0x0B: 1, 0x0D: 2, 0x0E: 3, 0x13: 4, 0x19: 5, 0x1C: 6, 0x15: 7, 0x16: 8, 0x1A: 9,
};

/// Dört çizgi genişliğine en yakın rakam; G kodu için +10. Uymuyorsa -1.
int _rakam(List<int> k, int i, bool gOlabilir) {
  final t = k[i] + k[i + 1] + k[i + 2] + k[i + 3];
  if (t < 7) return -1;
  var enIyi = 1e9, ikinci = 1e9;
  var sonuc = -1;
  for (var r = 0; r < (gOlabilir ? 20 : 10); r++) {
    final d = _l[r % 10];
    var f = 0.0;
    for (var j = 0; j < 4; j++) {
      f += (k[i + j] * 7 / t - (r < 10 ? d[j] : d[3 - j])).abs();
    }
    if (f < enIyi) {
      ikinci = enIyi;
      enIyi = f;
      sonuc = r;
    } else if (f < ikinci) {
      ikinci = f;
    }
  }
  return enIyi < 1.6 && ikinci - enIyi > 0.25 ? sonuc : -1;
}

bool denetimTutuyor(String s) {
  var t = 0;
  for (var i = 0; i < s.length; i++) {
    t += (s.codeUnitAt(s.length - 1 - i) - 48) * (i.isOdd ? 3 : 1);
  }
  return t % 10 == 0;
}

bool _esit(List<int> k, int i, int n, double birim) {
  for (var j = i; j < i + n; j++) {
    if (k[j] < birim * 0.4 || k[j] > birim * 1.9) return false;
  }
  return true;
}

/// Çizgi genişliklerinde [i]'den (siyah) başlayan barkod.
String? _coz(List<int> k, int i, int yariSayisi) {
  final n = 3 + yariSayisi * 4 + 5 + yariSayisi * 4 + 3;
  if (i + n > k.length) return null;
  var toplam = 0;
  for (var j = i; j < i + n; j++) {
    toplam += k[j];
  }
  final birim = toplam / (yariSayisi * 14 + 11);
  final orta = i + 3 + yariSayisi * 4;
  if (!_esit(k, i, 3, birim) || !_esit(k, orta, 5, birim) || !_esit(k, i + n - 3, 3, birim)) return null;
  // Barkodun iki yanında boşluk olmalı.
  if (k[i - 1] < birim * 4 || (i + n < k.length && k[i + n] < birim * 4)) return null;
  final b = StringBuffer();
  var g = 0;
  for (var r = 0; r < yariSayisi; r++) {
    final x = _rakam(k, i + 3 + r * 4, yariSayisi == 6);
    if (x < 0) return null;
    g = g << 1 | (x >= 10 ? 1 : 0);
    b.write(x % 10);
  }
  for (var r = 0; r < yariSayisi; r++) {
    final x = _rakam(k, orta + 5 + r * 4, false);
    if (x < 0) return null;
    b.write(x);
  }
  if (yariSayisi == 6) {
    final ilk = _ilk[g];
    return ilk == null ? null : '$ilk$b';
  }
  return '$b';
}

/// Bir gri satırdaki barkod (iki yönde de denenir).
String? satirdanBarkod(Uint8List s) {
  // Çevreye göre eşik: gölge ve parlama satır boyunca değişir.
  final n = s.length;
  const pencere = 48;
  final on = Int32List(n + 1);
  for (var i = 0; i < n; i++) {
    on[i + 1] = on[i] + s[i];
  }
  final k = <int>[];
  var siyah = false; // ilk parça beyaz sayılır: tek sıralar siyah
  var boy = 0;
  for (var i = 0; i < n; i++) {
    final a = i < pencere ? 0 : i - pencere, b = i + pencere >= n ? n : i + pencere + 1;
    final esik = (on[b] - on[a]) / (b - a);
    final sy = s[i] < esik - 6;
    if (sy == siyah) {
      boy++;
    } else {
      k.add(boy);
      siyah = sy;
      boy = 1;
    }
  }
  k.add(boy);
  if (k.length < 44) return null;
  for (final l in [k, if (k.length.isOdd) k.reversed.toList() else [0, ...k.reversed]]) {
    for (var i = 1; i + 43 <= l.length; i += 2) {
      final a = _coz(l, i, 6) ?? _coz(l, i, 4);
      if (a != null && denetimTutuyor(a) && int.parse(a) != 0) return a;
    }
  }
  return null;
}

/// Karedeki barkod; yoksa ya da emin olunamıyorsa null. [adim]: kaç pikselde bir satır denenecek.
String? barkodOku(RgbGoruntu g, {int adim = 7}) {
  final w = g.genislik, h = g.yukseklik, v = g.veri;
  final sayac = <String, int>{};
  String? say(Uint8List s) {
    final b = satirdanBarkod(s);
    if (b == null) return null;
    final n = sayac[b] = (sayac[b] ?? 0) + 1;
    // EAN-8 kısa: rastgele çizgilere daha kolay uyar, daha çok satır istenir.
    return n >= (b.length == 8 ? 5 : 2) ? b : null;
  }

  final yatay = Uint8List(w), dikey = Uint8List(h);
  for (var y = adim; y < h; y += adim) {
    var i = y * w * 3 + 1; // yeşil kanal yeter
    for (var x = 0; x < w; x++, i += 3) {
      yatay[x] = v[i];
    }
    final b = say(yatay);
    if (b != null) return b;
  }
  for (var x = adim; x < w; x += adim) {
    var i = x * 3 + 1;
    for (var y = 0; y < h; y++, i += w * 3) {
      dikey[y] = v[i];
    }
    final b = say(dikey);
    if (b != null) return b;
  }
  return null;
}
