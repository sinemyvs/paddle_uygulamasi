// OCR satırlarından soru alanlarını çıkarır ve kareler boyunca oylar.
// paddleocr_vs/alan_cikar.py dosyasının birebir Dart karşılığıdır; kurallar orada 41 üründe sınandı.
// Değişiklik yapılırsa ikisi birlikte değiştirilmeli.
//
//   alanlariCikar(satirlar)  tek kare -> {alan: [(değer, ağırlık), ...]}
//   UrunTablosu              kareleri biriktirir, her alan için oylama yapar -> tablo satırı
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

import 'ocr/paddle_ocr.dart';

const List<String> alanlar = [
  'urun_adi', 'marka', 'gramaj', 'skt', 'kalori', 'fiyat', 'icindekiler_ilk5',
  'yag', 'doymus_yag', 'karbonhidrat', 'seker', 'lif', 'protein', 'tuz',
];

/// Besin değerleri tablosundaki alanlar (100 g/ml başına).
const List<String> besinAlanlari = ['yag', 'doymus_yag', 'karbonhidrat', 'seker', 'lif', 'protein', 'tuz'];

const Map<String, String> alanEtiketi = {
  'urun_adi': 'Ürün adı',
  'marka': 'Marka',
  'gramaj': 'Net miktar',
  'skt': 'Son kullanma tarihi',
  'kalori': 'Enerji (kcal)',
  'fiyat': 'Fiyat',
  'icindekiler_ilk5': 'İçindekiler',
  'yag': 'Yağ',
  'doymus_yag': '  Doymuş yağ',
  'karbonhidrat': 'Karbonhidrat',
  'seker': '  Şekerler',
  'lif': 'Lif',
  'protein': 'Protein',
  'tuz': 'Tuz',
};

// ------------------------------------------------------------------ normalizasyon
/// Türkçe küçük harf: I -> ı, İ -> i (toLowerCase bunu yanlış yapar).
String trKucuk(String s) =>
    s.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase().replaceAll('̇', '');

const _diyakritik = {'ç': 'c', 'ğ': 'g', 'ı': 'i', 'ö': 'o', 'ş': 's', 'ü': 'u', 'â': 'a', 'î': 'i', 'û': 'u'};

/// Karşılaştırma için: küçük harf, diyakritiksiz, yalnız harf/rakam.
String sade(String s) {
  final b = StringBuffer();
  for (final r in trKucuk(s).split('')) {
    b.write(_diyakritik[r] ?? r);
  }
  return b.toString().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

// ------------------------------------------------------------------ marka listesi
// Genel Türk market markaları. Test etiketlerinden türetilmedi; uygulamada genişletilmeli.
const List<String> markalar = [
  'Eti', 'Ülker', 'Torku', 'Pınar', 'Sütaş', 'Tat', 'Tamek', 'Dimes', 'Coca-Cola', 'Pepsi', 'Nestle',
  'Nescafe', 'Lipton', 'Doğadan', 'Çaykur', 'Filiz', 'Barilla', 'Knorr', 'Yudum', 'Komili', 'Tukaş',
  'Sek', 'İçim', 'Danone', 'Erikli', 'Uludağ', 'Bizim', 'Şölen', 'Nutella', 'Tadım', 'Peyman', 'Duru',
  'Reis', 'Yayla', 'Banvit', 'Keskinoğlu', 'Dardanel', 'SuperFresh', 'Kent', 'Haribo', 'Tadelle',
  'Kinder', 'Milka', 'Oreo', "Lay's", 'Doritos', 'Ruffles', 'Cheetos', 'Pringles', 'Algida', 'Sarelle',
  'Fiskobirlik', 'Ovomaltine', "Kellogg's", 'Nesquik', 'Fitness', 'Activia', 'Teksüt', 'Muratbey',
  'Tikveşli', 'Ekici', 'Mis', 'Altınkılıç', 'Ak Gıda', 'Sırma', 'Hayat', 'Saka', 'Beypazarı',
  'Kızılay', 'Fuse Tea', 'Cappy', 'Lavazza', 'Jacobs', 'Kurukahveci Mehmet Efendi',
  'Ülker Çikolatalı Gofret', 'Bingo', 'Solo', 'Selpak', 'Felix', 'Pril', 'Omo', 'Calve', "Hellmann's",
  'Kemal Kükrer', 'Penguen', 'Burcu', 'Öncü', 'Melis', 'Baktat', 'Arifoğlu', 'Bağdat', 'Kıraathane',
  'Efes', 'Lezita', 'Namet', 'Pınar Süt', 'Söke', 'Sinangil', 'Değirmen', 'Ankara Makarna', "Nuh'un Ankara",
  'Piyale', 'Oba', 'Mutlu', 'Çizmeci', 'Kraft', 'Albeni', 'Biscolata', 'Eker', 'Gazi', 'Torku Banada',
];
// Marka dizini: sade(marka) -> yazım; ve harf hatası toleransı için "bir harf silinmiş" dizini (6+ harf).
// Asıl liste assets/marka_listesi.txt (Open Food Facts + elle yazılanlar; paddleocr_vs/marka_listesi_hazirla.py).
// Yüklenmezse yukarıdaki elle yazılmış liste kullanılır. Python: _marka_dizini
Map<String, String> _markaTam = {};
Map<String, List<String>> _markaSilme = {};

void markaListesiniAyarla(List<String> liste) {
  final tam = <String, String>{}, silme = <String, List<String>>{};
  for (final ham in liste) {
    final ad = ham.trim();
    if (ad.isEmpty) continue;
    final k = sade(ad);
    if (k.length < 3 || tam.containsKey(k)) continue;
    tam[k] = ad;
    if (k.length >= 6) {
      for (final v in _silmeBicimleri(k)) {
        (silme[v] ??= []).add(k);
      }
    }
  }
  _markaTam = tam;
  _markaSilme = silme;
}

/// Uygulama açılırken çağrılır: assets/marka_listesi.txt (yüklenemezse elle yazılmış liste kalır).
Future<void> markaListesiniYukle() async {
  try {
    markaListesiniAyarla(const LineSplitter().convert(await rootBundle.loadString('assets/marka_listesi.txt')));
  } catch (_) {
    markaListesiniAyarla(markalar);
  }
}

void _markaDiziniHazirla() {
  if (_markaTam.isEmpty) markaListesiniAyarla(markalar);
}

/// Kelimenin kendisi ve bir harfi silinmiş biçimleri, sabit sırayla. Python: _silme_bicimleri
List<String> _silmeBicimleri(String k) {
  final s = <String>{k};
  for (var i = 0; i < k.length; i++) {
    s.add(k.substring(0, i) + k.substring(i + 1));
  }
  return s.toList(); // LinkedHashSet: ekleme sırası korunur
}

/// Levenshtein uzaklığı en fazla 1 mi? Python: _bir_harf_fark
bool _birHarfFark(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  if (a.length == b.length) {
    var fark = 0;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) fark++;
    }
    return fark <= 1;
  }
  if (a.length > b.length) {
    final t = a;
    a = b;
    b = t;
  }
  var i = 0;
  while (i < a.length && a[i] == b[i]) {
    i++;
  }
  return a.substring(i) == b.substring(i + 1);
}

/// Satırdaki 1-3 kelimelik gruplar listede aranır: önce tam, sonra (6+ harfte) 1 harf farkla.
/// (marka, tam_mi) ya da null. Uzun gruplar önce denenir. Python: _marka_bul
(String, bool)? _markaBul(String metin) {
  _markaDiziniHazirla();
  final kelimeler = [
    for (final w in metin.split(RegExp(r'[\s,.;:/()\-]+')))
      if (sade(w).isNotEmpty) sade(w)
  ];
  final gruplar = <String>[
    for (final n in [3, 2, 1])
      for (var i = 0; i + n <= kelimeler.length; i++) kelimeler.sublist(i, i + n).join()
  ];
  for (final g in gruplar) {
    final ad = _markaTam[g];
    if (ad != null) return (ad, true);
  }
  for (final g in gruplar) {
    if (g.length < 6) continue;
    for (final v in _silmeBicimleri(g)) {
      for (final k in _markaSilme[v] ?? const <String>[]) {
        if (_birHarfFark(g, k)) return (_markaTam[k]!, false);
      }
    }
  }
  return null;
}

// Üretici satırı: "Üretici: Eti Gıda San. ve Tic. A.Ş." -> "Eti". Python: _URETICI
final _uretici = RegExp(r"(?:üretici|üreten|imalatçı|üretim\s*yeri|manufacturer|produced\s*by)[^:]{0,12}[:\s]\s*"
    r"([a-zçğıöşü][a-zçğıöşü'&.\-]+(?:\s+[a-zçğıöşü][a-zçğıöşü'&.\-]+)?)\s+(?:gıda|gida|san\b|sanayi|tic\b|a\.?ş|ltd|food)");

// ------------------------------------------------------------------ desenler
final _tarih = RegExp(r'(?<!\d)(\d{1,2})[\s./:-]+(\d{1,2})[\s./:-]+(\d{2,4})');
final _ayYil = RegExp(r'(?<!\d)(\d{1,2})[\s./:-]+(20[1-4]\d)(?!\d)');
final _sktAnahtar = RegExp(r's\.?\s?k\.?\s?t|t\.?\s?e\.?\s?t\.?\s?t|son\s*kul|tavsiye|best\s*before|exp|tüketim',
    caseSensitive: false);
final _uretimAnahtar = RegExp(r'ü\.?\s?t\b|üretim|prod|imal', caseSensitive: false);
final _miktar = RegExp(r'(?<![\d.,])(\d+(?:[.,]\d+)?)\s*(kg|gr|g|ml|cl|lt|l|litre)\s*e?(?![a-zçğıöşü])',
    caseSensitive: false);
final _kcal = RegExp(r'(\d+(?:[.,]\d+)?)\s*k\s?cal', caseSensitive: false);
// Fiyat: "24,95 TL", "25 TL", "24.95₺", "₺24,95", "TL 24,95". "tl" başka bir kelimenin parçası olmamalı.
final _fiyat = RegExp(
    r'(?<![\d.,])(\d{1,4}(?:[.,]\d{2})?)\s*(?:tl|₺)(?![a-zçğıöşü])'
    r'|(?:₺|(?<![a-zçğıöşü])tl)\s*(\d{1,4}(?:[.,]\d{2})?)(?![\d.,])',
    caseSensitive: false);
// Raf etiketindeki birim fiyat ("99,80 TL/kg", "kg fiyatı") asıl fiyat değildir.
final _birimFiyat = RegExp(r'/\s*(?:kg|lt|l|gr|g|ml|adet)\b|birim|kg\s*fiyat|lt\s*fiyat', caseSensitive: false);
// "İçindekiler" çok farklı bozuk okunuyor (Iindekiler, ndekiler, içiNDEKiLER): kelimenin çekirdeği aranır.
final _icindekiler = RegExp(r'[a-zçğıöşü]{0,4}ndek[iı]ler\s*[:;.]?|bile[sş]enler\s*[:;.]?');
// Malzeme listesinin bittiği yer: cümle sonu noktası ya da sonraki başlık.
final _bitis = RegExp(
    r'\.(?=\s|$)|saklama|alerj|ingredi|net\s*miktar|üretici|uretici|besin\s*de|enerji|t\.?e\.?t\.?t|s\.?k\.?t',
    caseSensitive: false);

int? _yil(String s) {
  if (s.length >= 4) {
    final y = int.parse(s.substring(0, 4));
    if (y >= 2015 && y <= 2040) return y;
  }
  final y = 2000 + int.parse(s.substring(0, 2));
  return (y >= 2015 && y <= 2040) ? y : null;
}

String _iki(int v) => v.toString().padLeft(2, '0');

List<String> _tarihler(String metin) {
  final out = <String>[];
  for (final m in _tarih.allMatches(metin)) {
    final g = int.parse(m[1]!), a = int.parse(m[2]!), y = _yil(m[3]!);
    if (y != null && g >= 1 && g <= 31 && a >= 1 && a <= 12) out.add('${_iki(g)}/${_iki(a)}/$y');
  }
  if (out.isEmpty) {
    for (final m in _ayYil.allMatches(metin)) {
      final a = int.parse(m[1]!);
      if (a >= 1 && a <= 12) out.add('${_iki(a)}/${m[2]}');
    }
  }
  return out;
}

int _tarihAnahtari(String t) {
  final p = t.split('/').map(int.parse).toList();
  return p.last * 10000 + p[p.length - 2] * 100 + (p.length == 3 ? p[0] : 0);
}

/// Python'daki f"{x:g}": 350.0 -> "350", 24.3 -> "24.3"
String _g(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

// ------------------------------------------------------------------ tek kare
Map<String, List<(String, double)>> alanlariCikar(List<Satir> satirlar) {
  final aday = <String, List<(String, double)>>{};
  void ekle(String alan, String deger, double agirlik) => (aday[alan] ??= []).add((deger, agirlik));
  final metinler = [for (final s in satirlar) s.metin];
  final kucuk = [for (final m in metinler) trKucuk(m)];

  // SKT: anahtar kelimeli satırdaki (ya da sonraki satırdaki) tarih; yoksa en ileri tarih.
  final anahtarli = <String>[], hepsi = <String>[];
  for (var i = 0; i < kucuk.length; i++) {
    final m = kucuk[i];
    final t = _tarihler(m);
    hepsi.addAll(t);
    if (_uretimAnahtar.hasMatch(m) && !_sktAnahtar.hasMatch(m)) continue;
    if (_sktAnahtar.hasMatch(m)) {
      anahtarli.addAll(t.isNotEmpty ? t : (i + 1 < kucuk.length ? _tarihler(kucuk[i + 1]) : <String>[]));
    }
  }
  if (anahtarli.isNotEmpty) {
    for (final t in anahtarli) {
      ekle('skt', t, 2.0);
    }
  } else if (hepsi.isNotEmpty) {
    ekle('skt', hepsi.reduce((a, b) => _tarihAnahtari(a) >= _tarihAnahtari(b) ? a : b), 1.0);
  }

  // Gramaj: "100 g/ml" besin tablosu başlığıdır, atlanır. Net/℮ yazan ya da büyük yazılı miktar öne çıkar.
  for (var i = 0; i < satirlar.length; i++) {
    final m = kucuk[i];
    for (final e in _miktar.allMatches(m)) {
      var deger = double.parse(e[1]!.replaceAll(',', '.'));
      var birim = {'gr': 'g', 'lt': 'l', 'litre': 'l'}[e[2]!.toLowerCase()] ?? e[2]!.toLowerCase();
      if (deger == 100 && (birim == 'g' || birim == 'ml')) continue;
      if (birim == 'cl') {
        deger *= 10;
        birim = 'ml';
      }
      var agirlik = 1.0 + (RegExp(r'net|℮|e\b').hasMatch(m) ? 1.0 : 0) + satirlar[i].yukseklik / 200;
      if (RegExp(r'porsiyon|için|icin|serving').hasMatch(m)) agirlik *= 0.3;
      ekle('gramaj', '${_g(deger)} $birim', agirlik);
    }
  }

  // Kalori. 1 kcal = 4,184 kJ: art arda iki sayının oranı 4,0-4,3 ise ikincisi kcal'dir.
  final sayilar = [
    for (final e in RegExp(r'\d+(?:[.,]\d+)?').allMatches(kucuk.join(' | ')))
      RegExp(r'^\d{1,2}\.\d{3}$').hasMatch(e[0]!)
          ? double.parse(e[0]!.replaceAll('.', ''))
          : double.parse(e[0]!.replaceAll(',', '.'))
  ];
  // Kural yalnız karede enerji başlığı varsa uygulanır: canlı kamerada rastgele iki sayının oranı
  // 4,2 tutunca "kalori" sanılıyordu (iPhone denemesi, 3 Aralık 2026: "6").
  final enerjiVar = kucuk.any((m) => RegExp(r'k\s?j|k\s?cal|enerj|energ|kalori').hasMatch(m));
  var cift = 0;
  for (var i = 0; enerjiVar && i + 1 < sayilar.length; i++) {
    final a = sayilar[i], b = sayilar[i + 1];
    if (b > 5 && b <= 950 && a / b >= 4.0 && a / b <= 4.3) {
      ekle('kalori', _g(b), cift == 0 ? 3.0 : 0.5);
      cift++;
    }
  }
  for (final m in kucuk) {
    var j = 0;
    for (final e in _kcal.allMatches(m)) {
      final v = double.parse(e[1]!.replaceAll(',', '.'));
      if (v > 0 && v <= 950) ekle('kalori', _g(v), j == 0 ? 1.0 : 0.3);
      j++;
    }
  }

  // Fiyat (raf etiketi). Birim fiyat satırı düşük ağırlık alır; büyük yazılı fiyat öne çıkar.
  for (var i = 0; i < satirlar.length; i++) {
    final m = kucuk[i];
    for (final e in _fiyat.allMatches(m)) {
      final agirlik = (_birimFiyat.hasMatch(m) ? 0.3 : 1.0) * (1.0 + satirlar[i].yukseklik / 200);
      ekle('fiyat', (e[1] ?? e[2]!).replaceAll('.', ','), agirlik);
    }
  }

  // Marka: satırdaki 1-3 kelimelik gruplar marka listesinde aranır (tam eşleşme; 6+ harfte 1 harf farkla
  // düşük ağırlık). Bulunamazsa üretici satırındaki firma adı (daha düşük ağırlık).
  for (var i = 0; i < satirlar.length; i++) {
    final bulunan = _markaBul(metinler[i]);
    if (bulunan != null) {
      ekle('marka', bulunan.$1, (1.0 + satirlar[i].yukseklik / 100) * (bulunan.$2 ? 1.0 : 0.6));
    }
  }
  if (aday['marka'] == null) {
    for (var i = 0; i < metinler.length; i++) {
      final e = _uretici.firstMatch(kucuk[i]);
      if (e == null) continue;
      final bas = kucuk[i].indexOf(e[1]!);
      final son = math.min(bas + e[1]!.length, metinler[i].length);
      final ad = metinler[i].substring(bas, son).replaceAll(RegExp(r'^[ .\-]+|[ .\-]+$'), '');
      if (sade(ad).length >= 3) ekle('marka', ad, 0.5);
    }
  }

  // İçindekiler: anahtar kelimeden sonraki metin, nokta ya da sonraki başlığa kadar; virgülle bölünür.
  for (var i = 0; i < metinler.length; i++) {
    final m = metinler[i];
    final e = _icindekiler.firstMatch(m.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase());
    if (e == null) continue;
    var govde = m.substring(math.min(e.end, m.length));
    for (final sonraki in metinler.skip(i + 1).take(7)) {
      if (govde.length > 400 || _bitis.hasMatch(govde)) break;
      govde += ' $sonraki';
    }
    govde = govde.replaceAll(
        RegExp(r'\([^)]*\)|\[[^\]]*\]|%\s*\d+(?:[.,]\d+)?|\d+(?:[.,]\d+)?\s*%'), ' ');
    final bitis = _bitis.firstMatch(govde);
    if (bitis != null) govde = govde.substring(0, bitis.start);
    final malzemeler = <String>[];
    for (var p in govde.split(RegExp(r'[,;]|\s-\s|\.\s'))) {
      p = p
          // Python'daki \w gibi bütün harfler (OCR bazen "ş" yerine Romence "ș" okuyor).
          .replaceAll(RegExp(r"[^\p{L}\p{N}_' ]", unicode: true), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      // En az 3 harf: "35g6" gibi bozuk okumalar malzeme sayılmasın (iPhone denemesi).
      if (p.length > 2 &&
          p.length < 60 &&
          p.replaceAll(RegExp(r'[^a-zA-ZçğıöşüÇĞİÖŞÜâîû]'), '').length >= 3) {
        malzemeler.add(trKucuk(p));
      }
      if (malzemeler.length == 5) break;
    }
    if (malzemeler.isNotEmpty) ekle('icindekiler_ilk5', malzemeler.join('; '), 1.0 + malzemeler.length / 5);
  }

  // Ürün adı: markayı dışarıda bırakarak en büyük yazılı 1-2 satır (ön yüzde anlamlıdır).
  final bulunanMarka = {for (final (v, _) in aday['marka'] ?? <(String, double)>[]) sade(v)};
  final buyuk = satirlar
      .where((s) =>
          s.metin.replaceAll(RegExp(r'[^a-zA-ZçğıöşüÇĞİÖŞÜ]'), '').length >= 3 &&
          !bulunanMarka.contains(sade(s.metin)) &&
          s.guven > 0.8)
      .toList()
    ..sort((a, b) => b.yukseklik.compareTo(a.yukseklik));
  if (buyuk.isNotEmpty) {
    final ilk = buyuk[0];
    var ad = ilk.metin;
    if (buyuk.length > 1 && buyuk[1].yukseklik > 0.7 * ilk.yukseklik) {
      final ikinci = buyuk[1];
      ad = ilk.kutu[1] <= ikinci.kutu[1] ? '${ilk.metin} ${ikinci.metin}' : '${ikinci.metin} ${ilk.metin}';
    }
    ekle('urun_adi', ad.trim(), 1.0 + ilk.yukseklik / 100);
  }

  _besinDegerleri(satirlar, kucuk, ekle);
  return aday;
}

// ------------------------------------------------------------------ besin değerleri tablosu
// Başlık desenleri (Türkçe ve ambalajlardaki İngilizce karşılıklar). Sıra önemli: "doymuş yağ"
// satırı önce doymuş yağa atanır, yağa atanmaz. Python: BESINLER
final List<(String, RegExp)> _besinler = [
  ('doymus_yag', RegExp(r'doymu[sş]|doyma|saturat')),
  ('yag', RegExp(r'(?<![a-zçğıöşü])ya[gğ](?![a-zçğıöşü])|ya[gğ]\s*/|(?<![a-z])fat(?![a-z])')),
  ('karbonhidrat', RegExp(r'karbonhidrat|carbohydrat')),
  ('seker', RegExp(r'[sş]eker|sugar')),
  ('lif', RegExp(r'(?<![a-zçğıöşü])lif(?![a-zçğıöşü])|lifi|fib(?:re|er)|posa')),
  ('protein', RegExp(r'protein')),
  ('tuz', RegExp(r'(?<![a-zçğıöşü])tuz(?![a-zçğıöşü])|(?<![a-z])salt(?![a-z])')),
];
final _sayiHucre = RegExp(r'^[<~≤\-–]?\s*(\d+(?:[.,]\d+)?)\s*(m?g|gr)?\s*$');
final _sayiIcerde = RegExp(r'(?<![\d.,])(\d+(?:[.,]\d+)?)\s*(m?g|gr)?(?![\d])');

/// Besin tablosu: başlık kutusunun (Yağ, Protein...) değeri ya aynı kutuda ("Yağ 12,5 g") ya da aynı
/// hizada sağdaki ilk sayı kutusundadır; ilk sütun genellikle 100 g/ml başınadır. Yalnız kısa satırlara
/// bakılır (içindekiler listesindeki "bitkisel yağ", "şeker" karışmasın). Değer 0-100 g olmalı.
/// Python: _besin_degerleri
void _besinDegerleri(List<Satir> satirlar, List<String> kucuk, void Function(String, String, double) ekle) {
  for (var i = 0; i < satirlar.length; i++) {
    final s = satirlar[i], m = kucuk[i];
    if (m.length > 40) continue;
    for (final (alan, desen) in _besinler) {
      final e = desen.firstMatch(m);
      if (e == null) continue;
      if (alan == 'yag' && _besinler[0].$2.hasMatch(m)) break; // doymuş yağ satırı
      (String, String?)? deger;
      final ic = _sayiIcerde.allMatches(m, e.end).firstOrNull;
      if (ic != null) {
        deger = (ic[1]!, ic[2]);
      } else {
        // Tablo satırları sık ve başlık ile değer kutusu birkaç piksel kayık olabiliyor: önce dikeyde
        // en yakın satırın sayıları, onların içinden en soldaki (100 g sütunu) alınır.
        final x0 = s.kutu[0], y0 = s.kutu[1], y1 = s.kutu[3];
        final h = math.max(y1 - y0, 1);
        final cy0 = (y0 + y1) / 2;
        final adaylar = <(double, int, String, String?)>[];
        for (final t in satirlar) {
          final k = t.kutu;
          if (identical(t, s) || k[0] <= x0) continue;
          final fark = ((k[1] + k[3]) / 2 - cy0).abs();
          if (fark <= 0.6 * h) {
            final hucre = _sayiHucre.firstMatch(trKucuk(t.metin).trim());
            if (hucre != null) adaylar.add((fark, k[0], hucre[1]!, hucre[2]));
          }
        }
        if (adaylar.isNotEmpty) {
          final enYakin = adaylar.map((a) => a.$1).reduce(math.min);
          (double, int, String, String?)? secilen;
          for (final a in adaylar) {
            if (a.$1 <= enYakin + 0.25 * h && (secilen == null || a.$2 < secilen.$2)) secilen = a;
          }
          deger = (secilen!.$3, secilen.$4);
        }
      }
      if (deger != null) {
        var v = double.parse(deger.$1.replaceAll(',', '.'));
        if ((deger.$2 ?? '') == 'mg') v /= 1000;
        if (v >= 0 && v <= 100) ekle(alan, '${_g(v)} g', 1.0);
      }
      break;
    }
  }
}

// ------------------------------------------------------------------ kareleri birleştirme
/// Bir ürünün karelerini biriktirir. Her alan için aday değerler oylanır:
/// puan = ağırlıkların toplamı; değer en az [kesinKare] farklı karede görüldüyse 'kesin' sayılır.
/// Yeni ürüne geçerken [sifirla] çağrılır.
class UrunTablosu {
  final int kesinKare;
  final Map<String, Map<String, double>> _puan = {};
  final Map<String, Map<String, int>> _kare = {};
  final Map<String, String> _ornek = {};
  int kareSayisi = 0;
  // İçindekiler malzeme malzeme oylanır: sade(malzeme) -> (kare sayısı, sıra toplamı, örnek yazım)
  final Map<String, (int, int, String)> _malzeme = {};
  int _listeKare = 0; // içindekiler listesi bulunan kare sayısı

  UrunTablosu({this.kesinKare = 2});

  void sifirla() {
    _puan.clear();
    _kare.clear();
    _ornek.clear();
    _malzeme.clear();
    _listeKare = 0;
    kareSayisi = 0;
  }

  void ekle(List<Satir> satirlar) {
    kareSayisi++;
    for (final e in alanlariCikar(satirlar).entries) {
      final alan = e.key;
      final gorulen = <String>{};
      for (final (deger, agirlik) in e.value) {
        final anahtar = (alan == 'urun_adi' || alan == 'icindekiler_ilk5') ? sade(deger) : deger;
        final p = _puan[alan] ??= {};
        p[anahtar] = (p[anahtar] ?? 0) + agirlik;
        _ornek.putIfAbsent('$alan|$anahtar', () => deger);
        if (gorulen.add(anahtar)) {
          final k = _kare[alan] ??= {};
          k[anahtar] = (k[anahtar] ?? 0) + 1;
        }
      }
      if (alan == 'icindekiler_ilk5' && e.value.isNotEmpty) {
        _listeKare++;
        final gorulenM = <String>{};
        for (final (deger, _) in e.value) {
          final parcalar = deger.split('; ');
          for (var sira = 0; sira < parcalar.length; sira++) {
            final m = parcalar[sira];
            final k = sade(m);
            if (k.isEmpty || !gorulenM.add(k)) continue;
            final eski = _malzeme[k];
            _malzeme[k] = eski == null ? (1, sira, m) : (eski.$1 + 1, eski.$2 + sira, eski.$3);
          }
        }
      }
    }
  }

  /// Uzun liste iki karede harfi harfine aynı okunmaz; bu yüzden her malzeme ayrı oylanır.
  /// Yeterince karede görülen malzemeler (en az kesinKare ve en çok görülenin %30'u) ortalama
  /// sıralarına göre dizilir, ilk 5'i alınır. Python: UrunTablosu._icindekiler
  (String, bool)? _icindekiler() {
    if (_malzeme.isEmpty) return null;
    final enCok = _malzeme.values.map((v) => v.$1).reduce(math.max);
    final esik = math.max(math.min(kesinKare, _listeKare), (0.3 * enCok).ceil());
    final degerler = _malzeme.values.toList(); // ilk görülme sırasıyla
    final secilen = [
      for (var i = 0; i < degerler.length; i++)
        if (degerler[i].$1 >= esik) (degerler[i].$2 / degerler[i].$1, degerler[i].$3, degerler[i].$1, i)
    ];
    if (secilen.isEmpty) return null;
    // Dart'ın sort'u kararlı değil: eşitlikte ilk görülme sırası (Python'un kararlı sıralamasıyla aynı sonuç).
    secilen.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$4.compareTo(b.$4));
    final ilk5 = secilen.take(5).toList();
    final kesin = _listeKare >= kesinKare && ilk5.every((s) => s.$3 >= kesinKare);
    return (ilk5.map((s) => s.$2).join('; '), kesin);
  }

  /// Her alan için (değer, kesin_mi). Okunamayan alan boş kalır (uydurma yok).
  Map<String, (String, bool)> satir() {
    final sonuc = <String, (String, bool)>{};
    for (final alan in alanlar) {
      final p = _puan[alan];
      if (p == null || p.isEmpty) {
        sonuc[alan] = ('', false);
        continue;
      }
      if (alan == 'icindekiler_ilk5') {
        final m = _icindekiler();
        if (m != null) {
          sonuc[alan] = m;
          continue;
        }
      }
      final anahtar = p.entries.reduce((a, b) => b.value > a.value ? b : a).key;
      final kesin = (_kare[alan]?[anahtar] ?? 0) >= math.min(kesinKare, kareSayisi);
      sonuc[alan] = (_ornek['$alan|$anahtar']!, kesin);
    }
    return sonuc;
  }
}
