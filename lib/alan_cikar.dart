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
  'yag', 'doymus_yag', 'karbonhidrat', 'seker', 'lif', 'protein', 'tuz', 'icindekiler',
];

/// Malzeme malzeme oylanan alanlar: ilk 5 (ekranda, özette) ve listenin tamamı (sesli soru).
const List<String> listeAlanlari = ['icindekiler_ilk5', 'icindekiler'];

/// Bir karede en çok bu kadar malzeme (bozuk uzun okumalara sınır).
const icindekilerEnCok = 40;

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
  'icindekiler': 'İçindekiler (tamamı)',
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
// "ł" Türkçede yok; Paddle "l"yi bazen böyle okuyor ("1 ł" -> 1 l).
String trKucuk(String s) =>
    s.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase().replaceAll('̇', '').replaceAll('ł', 'l').replaceAll('í', 'i').replaceAll('ì', 'i');

// Yabancı aksanlı harfler de sadeleşir ("Calvé" ile "Calve" aynı marka). Python: sade
const _diyakritik = {'ç': 'c', 'ğ': 'g', 'ı': 'i', 'ö': 'o', 'ş': 's', 'ü': 'u', 'â': 'a', 'î': 'i', 'û': 'u', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'á': 'a', 'à': 'a', 'ä': 'a', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'ú': 'u', 'ù': 'u', 'í': 'i', 'ì': 'i', 'ï': 'i', 'ñ': 'n'};

/// Karşılaştırma için: küçük harf, diyakritiksiz, yalnız harf/rakam.
String sade(String s) {
  final b = StringBuffer();
  for (final r in trKucuk(s).split('')) {
    b.write(_diyakritik[r] ?? r);
  }
  return b.toString().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

// ------------------------------------------------------------------ marka listesi
// Marka dizini: sade(marka) -> yazım; ve harf hatası toleransı için "bir harf silinmiş" dizini (6+ harf).
// Liste assets/marka_listesi.txt: Open Food Facts verisinden otomatik üretilir (paddleocr_vs/marka_listesi_hazirla.py).
// Python: _marka_dizini
Map<String, String> _markaTam = {};
Map<String, List<String>> _markaSilme = {};
Map<int, List<String>> _markaBoy = {}; // uzunluğa göre markalar (Python: _MARKA_BOY)

void markaListesiniAyarla(List<String> liste) {
  final tam = <String, String>{}, silme = <String, List<String>>{};
  for (final ham in liste) {
    final ad = ham.trim();
    if (ad.isEmpty) continue;
    final k = sade(ad);
    if (k.length < 3 || tam.containsKey(k)) continue;
    // Listede küçük harfle yazılmış marka ("tat") baş harfi büyük gösterilir.
    tam[k] = (ad == ad.toLowerCase() && ad != ad.toUpperCase()) ? _baslik(ad) : ad;
    if (k.length >= 6) {
      for (final v in _silmeBicimleri(k)) {
        (silme[v] ??= []).add(k);
      }
    }
  }
  _markaTam = tam;
  _markaSilme = silme;
  _markaBoy = {};
  for (final k in tam.keys) {
    (_markaBoy[k.length] ??= []).add(k);
  }
}

/// Uygulama açılırken çağrılır: assets/marka_listesi.txt (yüklenemezse marka listesiz çalışır).
Future<void> markaListesiniYukle() async {
  try {
    markaListesiniAyarla(const LineSplitter().convert(await rootBundle.loadString('assets/marka_listesi.txt')));
  } catch (_) {} // liste yoksa marka yalnız raf etiketinden ya da üretici satırından bulunur
  try {
    kelimeListesiniAyarla(const LineSplitter().convert(await rootBundle.loadString('assets/kelime_listesi.txt')));
  } catch (_) {} // sözlük yoksa düzeltme yapılmaz
}

void _markaDiziniHazirla() {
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
final _sktAnahtar = RegExp(
    r's\.?\s?k\.?\s?t|s\.?\s?t\.?\s?t|t\.?\s?e\.?\s?t\.?\s?t|son\s*kul|son\s*t[üu]k|tavsiye|best\s*before|exp|tüketim',
    caseSensitive: false);
final _uretimAnahtar = RegExp(r'ü\.?\s?t\b|üretim|prod|imal', caseSensitive: false);
// Sayıdan önce tarih/kod işareti (/ : -) olmamalı, birimden sonra harf ya da rakam gelmemeli:
// "TETT:10/06/2027 L3" içindeki "2027 L" gramaj değildir (market denemesi, 7 Aralık 2026).
final _miktar = RegExp(r'(?<![\d.,/:\-])(\d+(?:[.,]\d+)?)\s*(kg|gr|g|ml|cl|lt|l|litre)\s*e?(?![a-zçğıöşü\d])',
    caseSensitive: false);
// "Net:24,3 g", "Net Miktar:500 g": iki noktadan sonraki miktar. Python: _NET_MIKTAR
final _netMiktar = RegExp(
    r'net\s*(?:miktar[ıi]?|a[gğ][ıi]rl[ıi][gğk][ıi]?|weight|wt\.?)?\s*[:.]?\s*(\d+(?:[.,]\d+)?)\s*'
    r'(kg|gr|g|ml|cl|lt|l|litre)\s*e?(?![a-zçğıöşü\d])',
    caseSensitive: false);
// Hazırlama suyu ("(900 ml) soğuk su") ürünün miktarı değildir. Python: _HAZIRLAMA
final _hazirlama = RegExp(r'\s*\)?\s*(?:so[gğ]uk|s[ıi]cak|[ıi]l[ıi]k|kaynar)?\s*(?:su|suyu|s[üu]t)(?![a-zçğıöşü])');
final _porsiyon = RegExp(r'porsiyon|portion|serving|porsi');
final _besinKelime = RegExp(
    r'ya[gğ]|protein|karbonhidrat|[sş]eker|(?<![a-zçğıöşü])lif|(?<![a-zçğıöşü])tuz|enerj|energ|fat\b|salt|sugar');
final _yalinMiktar = RegExp(r'^(?:\(?\s*[<~]?\s*\d+(?:[.,]\d+)?\s*(?:g|gr|ml|mg)\s*\)?)$');
final _besinKaresi = RegExp(r'enerj|energ|besin|nutrition|k\s?cal|(?<![a-z])kj(?![a-z])');
final _net = RegExp(r'net|℮|\de\b|\d\s?(?:g|gr|ml|l|kg)\s?e\b');
final _kcal = RegExp(r'(\d+(?:[.,]\d+)?)\s*k\s?cal', caseSensitive: false);
// Fiyat: "24,95 TL", "25 TL", "24.95₺", "₺24,95", "TL 24,95". "tl" başka bir kelimenin parçası olmamalı.
final _fiyat = RegExp(
    r'(?<![\d.,])(\d{1,4}(?:[.,]\d{2})?)\s*(?:tl|₺)(?![a-zçğıöşü])'
    r'|(?:₺|(?<![a-zçğıöşü])tl)\s*(\d{1,4}(?:[.,]\d{2})?)(?![\d.,])',
    caseSensitive: false);
// Raf etiketindeki birim fiyat ("99,80 TL/kg", "kg fiyatı") asıl fiyat değildir.
final _birimFiyat = RegExp(
    r'[/\\|]\s*(?:kg|lt|l|gr|g|ml|adet)\b|tl\s*[il1]\s*(?:kg|\d)|r[ıi]m\s*f[ıi]yat|birim|kg\s*fiyat|lt\s*fiyat',
    caseSensitive: false);
// Raf etiketi satırları: "Birim Fiyatı:346,49TL\KG", "Fiyat D.T:17.04.2026" (fiyat değişim tarihi),
// "16-1011667-05" (ürün kodu). Baş harf kesik okunabiliyor ("irim Fiyatı", "iyat D.T").
// Raf etiketi satırları: yönetmelikle zorunlu birim fiyat, fiyat değişiklik tarihi, üretim yeri; zincirler farklı
// yazar ("Br. Fiyat", "F.D.T", "Fiyat Değ. Tarihi", "Menşei"). Python: _ETIKET (sentetik_etiket.py ile sınandı)
final _etiket = RegExp(r'[ıi]r[ıi]m\s*f[ıi]yat|(?<![a-zçğıöşü])br\.?\s*f[ıi]yat|f?[ıi]?yat[ıi]?\s*d\.?\s*t'
    r'|f[ıi]y(?:at)?\.?\s*de[gğ]|f\.\s?d\.\s?t|[üu]retim\s*yer|men[sş]e'
    r'|(?<![a-zçğıöşü])f\.\s*de[gğ]|de[gğ]\s*[:;.]\s*\d{1,2}[-./]\d'
    r'|^\s*[üu]ret[ıi]m\s*[:;]\s*[a-zçğıöşü]+\s*$|kdv\s*dah'
    r'|^\s*\d{2}-\d{6,8}-\d{2}\s*$');
// Yalnız raf etiketinde bulunan yazılar ("menşei" ve "üretim yeri" ambalajda da yazar). Python: _ETIKET_KESIN
final _etiketKesin = RegExp(r'[ıi]r[ıi]m\s*f[ıi]yat|(?<![a-zçğıöşü])br\.?\s*f[ıi]yat|f[ıi]?yat[ıi]?\s*d\.?\s*t'
    r'|f[ıi]y(?:at)?\.?\s*de[gğ]|(?<![a-zçğıöşü])f\.\s*de[gğ]|kdv\s*dah'
    r'|de[gğ]\s*[:;.]\s*\d{1,2}[-./]\d');
final _birimSatiri = RegExp(r'[ıi]r[ıi]m\s*f[ıi][yv]at|(?<![a-zçğıöşü])br\.?\s*f[ıi]yat');
// Etiket fiyatı: başında/sonunda tanınmayan en çok 2 işaret ("₺" -> "も", "292'"); kuruş aynı kutuda olabilir.
final _etiketFiyat = RegExp(r'^\s*\D{0,2}?\s*(\d{1,4})(?:[.,](\d{2}))?\s*(?:tl|₺)?\s*\D{0,2}\s*$');
// Ürün adı cümle değildir: ":", "!", "%" içeren ya da nokta/ünlemle biten satır açıklama ya da slogandır;
// 5'ten çok kelimeli satır da ad değildir. Python: _CUMLE
final _cumle = RegExp(r'[:!%]|[.!]\s*$');
final _etiketDisi =
    RegExp(r'dah[ıi]ld[ıi]r|[ıi]nd[ıi]r[ıi]m|kampanya|f[ıi]rsat|f[ıi][yv]at|^\s*.{0,2}[üu]ret[ıi]m\s*$|^\s*tl\s*$|^\s*yerl[ıi]\s*(?:[üu]ret[ıi]m)?\s*$');
final _etiketTarih = RegExp(r'f?[ıi]yat|d\.\s?t\s*[:.]');
final _kurus = RegExp(r'^\s*[,.]?\s*(\d{2})\s*(?:tl|₺|t|b|£|e)?\s*$');
final _firma = RegExp(
    r'g[ıi]da|san\b|sanayi|tic\b|a\.?\s?[sş](?![a-zçğıöşü0-9])|ltd|konserve|ma[gğ]aza|pazarlama|üretici|üretim|imalat');
// "İçindekiler" çok farklı bozuk okunuyor (Iindekiler, ndekiler, içiNDEKiLER): kelimenin çekirdeği aranır.
final _icindekiler = RegExp(r'[a-zçğıöşü]{0,4}ndek[iı]ler\s*[:;.]?|bile[sş]enler\s*[:;.]?');
// Malzeme listesinin bittiği yer: cümle sonu noktası ya da sonraki başlık.
final _bitis = RegExp(
    r'\.(?=\s|$)|saklama|saklay[ıi]n|sizin\s*i[çc]in|[üu]retilmi[sş]tir|servis|referans|yeti[sş]kin|ortalama\s+bir|alerj|ingredi|net\s*miktar|üretici|uretici|eser\s*mi|besin\s*de|enerji|t\.?e\.?t\.?t|s\.?k\.?t',
    caseSensitive: false);

// Gıdada bundan uzak tarih yanlış okumadır ("2027" parlamada "2037" okundu). Python: EN_UZAK_YIL
const enUzakYil = 8;

int? _yil(String s) {
  final son = DateTime.now().year + enUzakYil;
  if (s.length >= 4) {
    final y = int.parse(s.substring(0, 4));
    if (y >= 2015 && y <= son) return y;
  }
  final y = 2000 + int.parse(s.substring(0, 2));
  return (y >= 2015 && y <= son) ? y : null;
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

// Ayraçsız tarih ("21082027"), yalnız SKT anahtar kelimesi olan karede. Python: _BITISIK_TARIH
final _bitisikTarih = RegExp(r'(?<!\d)(\d{2})(\d{2})(20\d{2})(?!\d)');

List<String> _bitisikTarihler(String metin) {
  final out = <String>[];
  for (final m in _bitisikTarih.allMatches(metin)) {
    final g = int.parse(m[1]!), a = int.parse(m[2]!), y = _yil(m[3]!);
    if (y != null && g >= 1 && g <= 31 && a >= 1 && a <= 12) out.add('${_iki(g)}/${_iki(a)}/$y');
  }
  return out;
}

int _tarihAnahtari(String t) {
  final p = t.split('/').map(int.parse).toList();
  return p.last * 10000 + p[p.length - 2] * 100 + (p.length == 3 ? p[0] : 0);
}

/// Kare yan tutulmuşsa (satırların çoğu dik) kutuları 90 derece çevirir. Python: _duzelt
List<Satir> _duzelt(List<Satir> satirlar) {
  var uzun = 0, dik = 0;
  for (final s in satirlar) {
    if (s.metin.length < 3) continue;
    uzun++;
    if (s.kutu[3] - s.kutu[1] >= 1.5 * (s.kutu[2] - s.kutu[0])) dik++;
  }
  if (uzun < 3 || dik <= 0.6 * uzun) return satirlar;
  final w = satirlar.map((s) => s.kutu[2]).reduce(math.max);
  return [
    for (final s in satirlar) Satir(s.metin, s.guven, [s.kutu[1], w - s.kutu[2], s.kutu[3], w - s.kutu[0]])
  ];
}

/// Karedeki yazıların ortanca eğimi (uzun satırlardan; en az 3 satır). Python: _kare_egimi
double? _kareEgimi(List<Satir> satirlar) {
  final e = [
    for (final s in satirlar)
      if (s.egim != null && s.metin.length >= 6 && s.egim!.abs() < 0.5) s.egim!
  ]..sort();
  return e.length >= 3 ? e[e.length ~/ 2] : null;
}

/// Eğimin kare boyunca değişimi: egim = a + b*y (en küçük kareler). Python: _egim_dogrusu
(double?, double?) _egimDogrusu(List<Satir> satirlar) {
  var n = [
    for (final s in satirlar)
      if (s.egim != null && s.metin.length >= 8 && s.egim!.abs() < 0.5) ((s.kutu[1] + s.kutu[3]) / 2, s.egim!)
  ];
  if (n.length < 6) return (null, null);
  final sirali = [for (final x in n) x.$2]..sort();
  final orta = sirali[n.length ~/ 2];
  n = [
    for (final x in n)
      if ((x.$2 - orta).abs() <= 0.1) x
  ];
  if (n.length < 6) return (null, null);
  var my = 0.0, me = 0.0;
  for (final x in n) {
    my += x.$1;
    me += x.$2;
  }
  my /= n.length;
  me /= n.length;
  var payda = 0.0, pay = 0.0;
  for (final x in n) {
    payda += (x.$1 - my) * (x.$1 - my);
    pay += (x.$1 - my) * (x.$2 - me);
  }
  if (payda < 1) return (null, null);
  final b = pay / payda;
  return (me - b * my, b);
}

/// Levenshtein uzaklığı. Python: _mesafe
int _mesafe(String a, String b) {
  var onceki = [for (var j = 0; j <= b.length; j++) j];
  for (var i = 1; i <= a.length; i++) {
    final simdi = [i];
    for (var j = 1; j <= b.length; j++) {
      simdi.add(math.min(math.min(onceki[j] + 1, simdi[j - 1] + 1), onceki[j - 1] + (a[i - 1] != b[j - 1] ? 1 : 0)));
    }
    onceki = simdi;
  }
  return onceki.last;
}

// ------------------------------------------------------------------ kelime sözlüğü
// assets/kelime_listesi.txt (kelime_listesi_hazirla.py, Open Food Facts): "kelime<TAB>güven" satırları.
// İçindekiler ve etiket adındaki bozuk okunan kelimeleri düzeltmek için.
const hedefGuven = 10; // bozuk kelime yalnız en az bu güvende (yaygın) bir kelimeye düzeltilir
const nadirKat = 50; // sözlükteki nadir kelime ancak bu kat daha yaygın bir kelimeye düzeltilir
const yayginlikKat = 3; // eşit yakın iki adaydan biri ancak bu kat daha yaygınsa seçilir
final Map<String, (String, int)> _kelime = {};
final Map<int, List<String>> _kelimeBoy = {};

void kelimeListesiniAyarla(List<String> satirlar) {
  _kelime.clear();
  _kelimeBoy.clear();
  for (final s in satirlar) {
    if (s.trim().isEmpty || s.startsWith('#')) continue;
    final sekme = s.indexOf('\t');
    final w = (sekme < 0 ? s : s.substring(0, sekme)).trim();
    final gs = sekme < 0 ? '' : s.substring(sekme + 1).trim();
    final g = gs.isEmpty ? hedefGuven : int.parse(gs);
    final k = sade(w);
    if (k.length >= 2 && !_kelime.containsKey(k)) {
      _kelime[k] = (trKucuk(w), g);
      if (g >= hedefGuven) (_kelimeBoy[k.length] ??= []).add(k);
    }
  }
}

/// Bitişik okunmuş 2-3 sözlük kelimesinin bölme noktaları; bölünemezse null. Python: _bol
/// Az parçalı bölme önce denenir ("domatessalçası" -> domates + salçası, "dom + ateş + salçası" değil).
List<int>? _bol(String k) {
  for (var i = 3; i < k.length - 2; i++) {
    if (_kelime.containsKey(k.substring(0, i)) && _kelime.containsKey(k.substring(i))) return [i];
  }
  for (var i = 3; i < k.length - 2; i++) {
    if (_kelime.containsKey(k.substring(0, i))) {
      for (var j = i + 3; j < k.length - 2; j++) {
        if (_kelime.containsKey(k.substring(i, j)) && _kelime.containsKey(k.substring(j))) return [i, j];
      }
    }
  }
  return null;
}

List<String> _parcala(String s, List<int> noktalar) {
  final sinirlar = [0, ...noktalar, s.length];
  return [for (var i = 0; i + 1 < sinirlar.length; i++) s.substring(sinirlar[i], sinirlar[i + 1])];
}

/// Sözlükte varsa doğru yazımı; 1 harf (9+ harfte 2) farkla yaygın bir kelimeye yakınsa o (eşit yakın
/// adaylardan biri ancak [yayginlikKat] kat yaygınsa); bitişikse ayrılmış hali; rakamlıysa null (atılır);
/// yoksa kendisi. Python: _kelime_duzelt
String? _kelimeDuzelt(String w) {
  final k = sade(w);
  if (RegExp(r'\d').hasMatch(k)) return null;
  final tam = _kelime[k];
  // Sözlükte az görülen kelime OFF'taki bir yazım hatası olabilir ("eker" 3 ürün, "şeker" 263): bir harf
  // farkla çok daha yaygın bir kelime varsa o alınır.
  if (tam != null && (tam.$2 >= hedefGuven || k.length < 4)) return tam.$1;
  if (k.length < 4) return w;
  if (tam != null) {
    final yaygin = [
      for (var n = k.length - 1; n <= k.length + 1; n++)
        for (final a in _kelimeBoy[n] ?? const <String>[])
          if (_kelime[a]!.$2 >= nadirKat * tam.$2 && _mesafe(k, a) <= 1) a
    ];
    return yaygin.length == 1 ? _kelime[yaygin[0]]!.$1 : tam.$1;
  }
  final sinir = k.length <= 8 ? 1 : 2;
  final adaylar = <(int, int, String)>[]; // (mesafe, güven, kelime)
  for (var n = k.length - sinir; n <= k.length + sinir; n++) {
    for (final aday in _kelimeBoy[n] ?? const <String>[]) {
      final m = _mesafe(k, aday);
      if (m <= sinir) adaylar.add((m, _kelime[aday]!.$2, aday));
    }
  }
  if (adaylar.isNotEmpty) {
    final enAz = adaylar.map((a) => a.$1).reduce(math.min);
    // Python: sorted((mesafe, -güven, kelime)) -> güven çoktan aza, eşitse kelime sırası
    final yakin = adaylar.where((a) => a.$1 == enAz).toList()
      ..sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$3.compareTo(b.$3));
    if (yakin.length == 1 || yakin[0].$2 >= yayginlikKat * yakin[1].$2) return _kelime[yakin[0].$3]!.$1;
    return w;
  }
  final noktalar = k.length >= 6 ? _bol(k) : null;
  if (noktalar != null) return [for (final x in _parcala(k, noktalar)) _kelime[x]!.$1].join(' ');
  return w;
}

String _malzemeDuzelt(String p) => [
  for (final x in p.split(RegExp(r'\s+')).where((x) => x.isNotEmpty))
    ?_kelimeDuzelt(x)
].join(' ');

/// Raf etiketindeki bitişik ad kelimelerini ayırır ("FASULYESIRA" -> "FASULYE SIRA"). Python: _ad_bol
String _adBol(String tanim) {
  final out = <String>[];
  for (final w in tanim.split(RegExp(r'\s+')).where((x) => x.isNotEmpty)) {
    final k = sade(w);
    List<int>? noktalar;
    if (k.length >= 6 && k.length == w.length && !_kelime.containsKey(k) &&
        RegExp(r'^\p{L}+$', unicode: true).hasMatch(w)) {
      noktalar = _bol(k);
    }
    if (noktalar != null) {
      out.addAll(_parcala(w, noktalar));
    } else {
      out.add(w);
    }
  }
  return out.join(' ');
}

/// Sözlükte kaç üründe görüldüğü (yoksa 0). Python: _guven
int _sozlukGuveni(String k) => _kelime[k]?.$2 ?? 0;

/// OCR'ın böldüğü kelimeyi birleştirir ("DOM ATES" -> "DOMATES"): iki komşu parça birlikte yaygın bir sözlük
/// kelimesiyse ve parçalardan biri yaygın bir kelime değilse. Python: _bolunmus_birlestir
List<String> _bolunmusBirlestir(List<String> kelimeler) {
  final out = <String>[];
  for (final w in kelimeler) {
    if (out.isNotEmpty) {
      final k = sade(out.last + w);
      if (_sozlukGuveni(k) >= hedefGuven &&
          (_sozlukGuveni(sade(out.last)) < hedefGuven || _sozlukGuveni(sade(w)) < hedefGuven)) {
        out[out.length - 1] = out.last + w;
        continue;
      }
    }
    out.add(w);
  }
  return out;
}

/// Miktarı okunur birime çevirir: cl -> ml; 1'den küçük kg/l -> g/ml ("0,060 KG" -> 60 g). Python: _birim
(double, String) _birim(double deger, String birim) {
  if (birim == 'cl') return ((deger * 10 * 1000).round() / 1000, 'ml');
  if ((birim == 'kg' || birim == 'l') && deger < 1) {
    return ((deger * 1000 * 1000).round() / 1000, birim == 'kg' ? 'g' : 'ml');
  }
  return (deger, birim);
}

/// "RENÇBER" -> "Rençber". Python: _baslik
String _baslik(String s) => trKucuk(s)
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w.substring(0, 1).replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase() + w.substring(1))
    .join(' ');

double _guven(Satir s) => s.guven == 0 ? 1 : s.guven;

/// Python'daki f"{x:g}": 350.0 -> "350", 24.3 -> "24.3"
String _g(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

// ------------------------------------------------------------------ tek kare
const rafKopya = 7;

/// Kare elde tutulan ürün değil raf mı? Rafta aynı ürün yan yana dizilir: aynı kısa yazı benzer boyda
/// çok kez okunur (market denemesi: 9 kez "Bizim"). Elde tutulan üründe en çok 6 görüldü. Python: _raf_gorunumu
bool _rafGorunumu(List<Satir> satirlar) {
  final gruplar = <String, List<int>>{};
  for (final s in satirlar) {
    final m = trKucuk(s.metin).trim();
    if (s.kutu.length == 4 &&
        m.split(RegExp(r'\s+')).length <= 2 &&
        m.replaceAll(RegExp(r'[^a-zçğıöşü]'), '').length >= 4) {
      (gruplar[sade(m)] ??= []).add(s.yukseklik);
    }
  }
  for (final hs in gruplar.values) {
    for (final h in hs) {
      if (hs.where((x) => h <= x && x <= 1.4 * h).length >= rafKopya) return true;
    }
  }
  return false;
}

/// "İçindekiler" başlığının satırda bittiği yer; yoksa null. Başlık bozuk okunmuşsa ("Iindeiler") harf
/// farkıyla aranır: en çok 2 harf, ardından ":" geliyorsa 3. Python: _icindekiler_basligi
int? _icindekilerBasligi(String m) {
  final e = _icindekiler.firstMatch(m.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase());
  if (e != null) return e.end;
  for (final w in RegExp(r'(\p{L}{8,13})(\s*[:;.])?', unicode: true).allMatches(m)) {
    final k = sade(w[1]!);
    if ((k.length - 11).abs() <= 3 && _mesafe(k, 'icindekiler') <= (w[2] != null ? 3 : 2)) return w.end;
  }
  return null;
}

/// Büyük harfli kelimede I/İ ayrımı ("KIMYON" -> "KİMYON"): sözlükteki yazımın büyük harflisi.
/// Python: _buyuk_harf_duzelt
String _buyukHarfDuzelt(String w) {
  final k = sade(w);
  if (w != w.toUpperCase() || w == w.toLowerCase() || k.length < 3 || !_kelime.containsKey(k)) return w;
  final dogru = _kelime[k]!.$1;
  if (dogru.length != w.length) return w;
  return dogru.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
}

/// Kelime (en az 5 harf) bir markanın kendisi ya da (sözlükte yoksa) bir harf farklı okunuşu mu?
/// Python: _marka_kelimesi
bool _markaKelimesi(String w) {
  final k = sade(w);
  if (k.length < 5) return false;
  if (_markaTam.containsKey(k)) return true;
  if (_kelime.containsKey(k)) return false;
  for (final n in [k.length - 1, k.length, k.length + 1]) {
    for (final v in _markaBoy[n] ?? const <String>[]) {
      if (_birHarfFark(k, v)) return true;
    }
  }
  return false;
}

/// [i]. satırın hemen altındaki (3 satır boyu içinde, yatayda örtüşen) en yakın [kac] satır. Python: _alttakiler
List<int> _alttakiler(List<Satir> satirlar, int i, [int kac = 2]) {
  final a = satirlar[i].kutu;
  final h = math.max(a[3] - a[1], 1);
  final alt = <(int, int)>[
    for (var j = 0; j < satirlar.length; j++)
      if (j != i &&
          satirlar[j].kutu[1] >= a[3] - 0.5 * h &&
          satirlar[j].kutu[1] <= a[3] + 3 * h &&
          satirlar[j].kutu[0] < a[2] &&
          satirlar[j].kutu[2] > a[0])
        (satirlar[j].kutu[1], j)
  ]..sort((x, y) => x.$1 != y.$1 ? x.$1.compareTo(y.$1) : x.$2.compareTo(y.$2));
  return [for (final x in alt.take(kac)) x.$2];
}

/// Parantez ve köşeli parantez içleri atılır; kapanışı okunamayanda atılan kısım ilk virgülde biter.
/// Python: _parantezsiz
String _parantezsiz(String m) => m
    .replaceAll(RegExp(r'\([^()\[\]]*[)\]]'), ' ')
    .replaceAll(RegExp(r'\[[^\[\]]*[\])]'), ' ')
    .replaceAll(RegExp(r'[(\[][^,;()\[\]]*'), ' ');

/// Eğik satırda kutu yüksekliğinden eğim payı çıkarılmış satır yüksekliği. Python: _harf_boyu
double _harfBoyu(List<int> k, double e) {
  final h = (k[3] - k[1]).toDouble();
  return math.max(math.max(h - e.abs() * (k[2] - k[0]), 0.4 * h), 1.0);
}

/// [i]. satırdan başlayan paragrafın devam satırları, konumdan bulunur (hemen altta, aynı hizada, benzer boyda):
/// yan yana iki sütunun satırları birbirine karışmasın. Python: _blok
List<int> _blok(List<Satir> satirlar, int i) {
  final kare = _kareEgimi(satirlar) ?? 0.0;
  double egim(int n) => satirlar[n].egim ?? kare;
  double cx(List<int> k) => (k[0] + k[2]) / 2;
  double cy(List<int> k) => (k[1] + k[3]) / 2;
  bool benzerBoy(int j, double h) {
    final o = _harfBoyu(satirlar[j].kutu, egim(j)) / h;
    return o >= 0.5 && o <= 2;
  }

  List<int> sagdakiler(int no, Set<int> kullanilan) {
    final out = <int>[];
    while (true) {
      final a = satirlar[no].kutu;
      final e = egim(no), h = _harfBoyu(a, e);
      int? en;
      for (var j = 0; j < satirlar.length; j++) {
        final b = satirlar[j].kutu;
        if (kullanilan.contains(j) || b[0] < a[2] - h || b[0] > a[2] + 1.5 * h) continue;
        final fark = cy(b) - (cy(a) + e * (cx(b) - cx(a)));
        if (fark.abs() <= 0.4 * h && benzerBoy(j, h) && (en == null || b[0] < satirlar[en].kutu[0])) en = j;
      }
      if (en == null) return out;
      out.add(en);
      kullanilan.add(en);
      no = en;
    }
  }

  final kullanilan = {i};
  final sonuc = sagdakiler(i, kullanilan);
  var satir = [i, ...sonuc];
  var sol = satirlar[i].kutu[0];
  var sag = satir.map((j) => satirlar[j].kutu[2]).reduce(math.max);
  for (var tur = 0; tur < 9; tur++) {
    final a = satirlar[satir[0]].kutu;
    final e = egim(satir[0]), h = _harfBoyu(a, e);
    (double, int, int)? en; // (dikey uzaklık, sol kenar, no)
    for (var j = 0; j < satirlar.length; j++) {
      final b = satirlar[j].kutu;
      if (kullanilan.contains(j)) continue;
      if (math.min(sag, b[2]) - math.max(sol, b[0]) < 0.5 * math.min(sag - sol, b[2] - b[0])) continue;
      if (!benzerBoy(j, h)) continue;
      final fark = cy(b) - (cy(a) + e * (cx(b) - cx(a)));
      if (0.5 * h < fark &&
          fark <= 2.5 * h &&
          (en == null || fark < en.$1 || (fark == en.$1 && b[0] < en.$2))) {
        en = (fark, b[0], j);
      }
    }
    if (en == null) break;
    // Aynı satırın parçalarından en soldakinden başla.
    var ilk = en.$3;
    for (var j = 0; j < satirlar.length; j++) {
      final b = satirlar[j].kutu, c = satirlar[ilk].kutu;
      if (kullanilan.contains(j) || b[2] > c[0] + h || b[2] < c[0] - 1.5 * h) continue;
      final fark = cy(c) - (cy(b) + egim(j) * (cx(c) - cx(b)));
      if (fark.abs() <= 0.4 * h && benzerBoy(j, h) && b[0] >= sol - 2 * h) ilk = j;
    }
    kullanilan.add(ilk);
    satir = [ilk, ...sagdakiler(ilk, kullanilan)];
    sonuc.addAll(satir);
    sol = math.min(sol, satirlar[ilk].kutu[0]);
    for (final j in satir) {
      sag = math.max(sag, satirlar[j].kutu[2]);
    }
  }
  return sonuc;
}

// Odak dışı (bulanık) satırlar: kamera elde tutulan ürüne odaklanınca arkadaki raf bulanık çıkar. Satırın
// netliği karedeki net yazıların (%75'lik değer) odakOran katından azsa satır arka plandır, atılır. Karenin
// tamamı bulanıksa (en netler bile odakEnAz altında: el titremesi) hiçbiri atılmaz. Python: ODAK_ORAN, ODAK_EN_AZ
const odakOran = 0.4;
const odakEnAz = 0.3;

List<Satir> _odaktakiler(List<Satir> satirlar) {
  final v = [for (final s in satirlar) if (s.keskinlik != null) s.keskinlik!]..sort();
  if (v.length < 3) return satirlar;
  final ref = v[(0.75 * (v.length - 1)).toInt()];
  if (ref < odakEnAz) return satirlar;
  return [for (final s in satirlar) if (s.keskinlik == null || s.keskinlik! >= odakOran * ref) s];
}

Map<String, List<(String, double)>> alanlariCikar(List<Satir> satirlar) {
  final aday = <String, List<(String, double)>>{};
  void ekle(String alan, String deger, double agirlik) => (aday[alan] ??= []).add((deger, agirlik));
  satirlar = _duzelt(_odaktakiler(satirlar));
  final metinler = [for (final s in satirlar) s.metin];
  final kucuk = [for (final m in metinler) trKucuk(m)];
  final raf = _rafGorunumu(satirlar);
  final besinKaresi = kucuk.any(_besinKaresi.hasMatch);

  // SKT: anahtar kelimeli satırdaki (ya da sonraki satırdaki) tarih; yoksa en ileri tarih (bu yıl ya da sonrası).
  // Raf etiketi karesinde anahtar kelimesiz tarihe bakılmaz: etiketin fiyat değişim tarihidir.
  final etiketKaresi = kucuk.any(_etiketKesin.hasMatch);
  final anahtarli = <String>[], hepsi = <String>[], bitisik = <String>[];
  var anahtarVar = false;
  for (var i = 0; i < kucuk.length; i++) {
    final m = kucuk[i];
    if (_etiketTarih.hasMatch(m)) continue; // raf etiketindeki fiyat değişim tarihi
    final t = _tarihler(m);
    hepsi.addAll(t);
    bitisik.addAll(_bitisikTarihler(m));
    if (_uretimAnahtar.hasMatch(m) && !_sktAnahtar.hasMatch(m)) continue;
    final e = _sktAnahtar.firstMatch(m);
    if (e != null) {
      anahtarVar = true;
      // Anahtar kelimeden sonraki tarih: aynı satırdaki üretim tarihi SKT sanılmasın. Satırda tarih yoksa
      // konumca altındaki iki satırın en ileri tarihi (üretim ve son tüketim alt alta olabilir).
      final sonra = _tarihler(m.substring(e.start));
      final alt = <String>[
        for (final j in _alttakiler(satirlar, i))
          if (!_etiketTarih.hasMatch(kucuk[j]))
            ...(_tarihler(kucuk[j]).isNotEmpty ? _tarihler(kucuk[j]) : _bitisikTarihler(kucuk[j]))
      ];
      anahtarli.addAll(sonra.isNotEmpty
          ? sonra
          : t.isNotEmpty
              ? t
              : alt.isNotEmpty
                  ? [alt.reduce((a, b) => _tarihAnahtari(b) > _tarihAnahtari(a) ? b : a)]
                  : <String>[]);
    }
  }
  // Anahtar kelime var ama yakınında tarih yok: ayraçsız basılmış tarih ("21082027") bu yıl ya da sonrasıysa.
  if (anahtarli.isEmpty && anahtarVar) {
    anahtarli.addAll(bitisik.where((x) => _tarihAnahtari(x) ~/ 10000 >= DateTime.now().year));
  }
  if (anahtarli.isNotEmpty) {
    // Karede birden çok anahtarlı tarih varsa en ileri olanı (son tüketim tarihi üretimden sonradır).
    ekle('skt', anahtarli.reduce((a, b) => _tarihAnahtari(b) > _tarihAnahtari(a) ? b : a), 2.0);
  } else if (hepsi.isNotEmpty && !etiketKaresi) {
    final enIleri = hepsi.reduce((a, b) => _tarihAnahtari(b) > _tarihAnahtari(a) ? b : a);
    if (_tarihAnahtari(enIleri) ~/ 10000 >= DateTime.now().year) ekle('skt', enIleri, 1.0);
  }

  // Gramaj: "100 g/ml" besin tablosu başlığıdır, atlanır. Net/℮ yazan ya da büyük yazılı miktar öne çıkar.
  // Porsiyon miktarı, besin tablosu hücresi ve 5 g/ml'den küçük değerler gramaj değildir (market denemesi).
  for (var i = 0; i < satirlar.length; i++) {
    final m = kucuk[i];
    if (_porsiyon.hasMatch(m) || _besinKelime.hasMatch(m) || _etiket.hasMatch(m)) continue;
    final yalin = _yalinMiktar.hasMatch(m.trim());
    // Net miktarı ("Net:24,3 g") ve porsiyon/hazırlama suyu olmayan miktarlar.
    final bulunan = <(String, String)>[for (final e in _netMiktar.allMatches(m)) (e[1]!, e[2]!)];
    for (final e in _miktar.allMatches(m)) {
      if ((m.substring(0, e.start).trimRight().endsWith('(') && !m.contains('net')) ||
          _hazirlama.matchAsPrefix(m, e.end) != null) {
        continue;
      }
      final basta = m.substring(0, e.start).trim().isEmpty;
      // Karenin sol kenarına değen satırın başındaki miktarın ilk rakamları kesik olabilir ("55ge" <- 155 g℮).
      if (satirlar[i].kutu[0] <= 0 && basta) continue;
      // Satır başındaki miktarın ardından küçük harfle kelime geliyorsa malzeme/tarif miktarıdır ("25 g tereyağı").
      final ham = metinler[i];
      if (!m.contains('net') &&
          basta &&
          e.end <= ham.length &&
          RegExp(r'^\s*[a-zçğıöşü]{2,}').hasMatch(ham.substring(e.end))) {
        continue;
      }
      // Cümle içindeki miktar (arkasından en az 3 kelime, en az 6 kelimelik satır) tarif/açıklamadır.
      if (!m.contains('net') &&
          m.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).length >= 6 &&
          RegExp(r'[a-zçğıöşü]{2,}').allMatches(m.substring(e.end)).length >= 3) {
        continue;
      }
      if (!bulunan.contains((e[1]!, e[2]!))) bulunan.add((e[1]!, e[2]!));
    }
    for (final (sayi, birimHam) in bulunan) {
      var deger = double.parse(sayi.replaceAll(',', '.'));
      var birim = {'gr': 'g', 'lt': 'l', 'litre': 'l'}[birimHam.toLowerCase()] ?? birimHam.toLowerCase();
      if (deger == 100 && (birim == 'g' || birim == 'ml')) continue;
      (deger, birim) = _birim(deger, birim);
      if ((birim == 'g' || birim == 'ml') && deger < 5) continue;
      final net = _net.hasMatch(m);
      if (besinKaresi && yalin && deger <= 100 && !net) continue;
      var agirlik = 1.0 + (net ? 1.0 : 0) + satirlar[i].yukseklik / 200;
      if (RegExp(r'için|icin').hasMatch(m)) agirlik *= 0.3;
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
  final ciftler = <double>[
    for (var i = 0; enerjiVar && i + 1 < sayilar.length; i++)
      if (sayilar[i + 1] > 5 && sayilar[i + 1] <= 950 && sayilar[i] / sayilar[i + 1] >= 4.0 &&
          sayilar[i] / sayilar[i + 1] <= 4.3)
        sayilar[i + 1]
  ];
  // Porsiyon ve 100 g sütunu birlikteyse 100 g olanı porsiyon miktarından anlaşılır: porsiyon 30 g ise
  // porsiyon kalorisi / 100 g kalorisi = 0,30 ("608/145" ve "2026/483"). Yoksa ilk çift alınır.
  final porsiyon = <double>[
    for (final m in kucuk)
      if (_porsiyon.hasMatch(m))
        for (final e in _miktar.allMatches(m))
          if (double.parse(e[1]!.replaceAll(',', '.')) >= 5 && double.parse(e[1]!.replaceAll(',', '.')) != 100)
            double.parse(e[1]!.replaceAll(',', '.'))
  ];
  double? yuz;
  ara:
  for (final b in ciftler) {
    for (final c in ciftler) {
      for (final p in porsiyon) {
        if (b != c && (c / b - p / 100).abs() <= 0.03 * p / 100) {
          yuz = b;
          break ara;
        }
      }
    }
  }
  for (var cift = 0; cift < ciftler.length; cift++) {
    final b = ciftler[cift];
    ekle('kalori', _g(b), b == yuz ? 4.0 : (cift == 0 && yuz == null ? 3.0 : 0.5));
  }
  for (final m in kucuk) {
    var j = 0;
    for (final e in _kcal.allMatches(m)) {
      final v = double.parse(e[1]!.replaceAll(',', '.'));
      if (v > 0 && v <= 950 && v != 2000) ekle('kalori', _g(v), j == 0 ? 1.0 : 0.3);
      j++;
    }
  }

  // Fiyat. Birim fiyat ("346,49 TL/KG") hiç alınmaz; raf etiketindeki büyük fiyat _rafEtiketi'nde okunur.
  for (var i = 0; i < satirlar.length; i++) {
    final m = kucuk[i];
    if (_birimFiyat.hasMatch(m)) continue;
    for (final e in _fiyat.allMatches(m)) {
      ekle('fiyat', (e[1] ?? e[2]!).replaceAll('.', ','), 1.0 + satirlar[i].yukseklik / 200);
    }
  }
  final etiket = _rafEtiketi(satirlar, kucuk, ekle, () => aday['marka'] != null);
  // Raf görüntüsü (ürün elde değil): komşu ürünlerin bilgisi tabloya karışmasın; raf etiketi varsa kalır.
  if (raf && !etiket) return {};

  // Marka: satırdaki 1-3 kelimelik gruplar marka listesinde aranır. Uzun satırlara (içindekiler) bakılmaz;
  // harf farkıyla eşleşme yalnız net okunan satırda; firma satırı düşük ağırlık; aynı marka karede bir kez.
  final karede = <String, double>{};
  // Raf etiketi karesinde marka etiketten alınır; çevredeki yazılar komşu ürünlerindir.
  for (var i = 0; !etiket && i < satirlar.length; i++) {
    if (metinler[i].length > 45) continue;
    final bulunan = _markaBul(metinler[i]);
    if (bulunan == null) continue;
    if (!bulunan.$2 && _guven(satirlar[i]) < 0.9) continue;
    var agirlik = (1.0 + satirlar[i].yukseklik / 100) *
        (bulunan.$2 ? 1.0 : 0.6) *
        (_firma.hasMatch(kucuk[i]) ? 0.3 : 1.0);
    // Sözlükte de olan marka ("Eti", "Bizim", "İçim") başka kelimelerle aynı satırdaysa çoğu kez marka değildir.
    final ms = sade(bulunan.$1);
    if (_kelime.containsKey(ms) && sade(metinler[i]) != ms) agirlik *= 0.2;
    karede[bulunan.$1] = math.max(karede[bulunan.$1] ?? 0, agirlik);
  }
  karede.forEach((ad, agirlik) => ekle('marka', ad, agirlik));
  if (aday['marka'] == null && !etiket) {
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
    final son = _icindekilerBasligi(m);
    if (son == null) continue;
    var govde = m.substring(math.min(son, m.length));
    for (final j in _blok(satirlar, i)) {
      if (govde.length > 400 || _bitis.hasMatch(_parantezsiz(govde))) break;
      govde += ' ${metinler[j]}';
    }
    govde = _parantezsiz(govde).replaceAll(RegExp(r'%\s*\d+(?:[.,]\d+)?|\d+(?:[.,]\d+)?\s*%'), ' ');
    final bitis = _bitis.firstMatch(govde);
    if (bitis != null) govde = govde.substring(0, bitis.start);
    final malzemeler = <String>[];
    for (var p in govde.split(RegExp(r'[,;]|\s-\s|\.\s'))) {
      p = p
          // Python'daki \w gibi bütün harfler (OCR bazen "ş" yerine Romence "ș" okuyor).
          .replaceAll(RegExp(r"[^\p{L}\p{N}_' ]", unicode: true), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (sade(p).contains('icerebilir')) continue; // alerjen uyarısı ("susam içerebilir") malzeme değildir
      // En az 3 harf: "35g6" gibi bozuk okumalar malzeme sayılmasın (iPhone denemesi).
      // "su" tek istisna (iki harfli gerçek malzeme).
      // Kelimeler sözlükle düzeltilir ("piinç" -> pirinç, "süttozu" -> süt tozu), rakamlı parçalar atılır.
      p = _malzemeDuzelt(trKucuk(p));
      if (p == 'su' ||
          (p.length > 2 &&
              p.length < 60 &&
              p.replaceAll(RegExp(r'[^a-zA-ZçğıöşüÇĞİÖŞÜâîû]'), '').length >= 3)) {
        malzemeler.add(p);
      }
      if (malzemeler.length == icindekilerEnCok) break;
    }
    if (malzemeler.isNotEmpty) {
      final ilk5 = malzemeler.take(5).toList();
      ekle('icindekiler_ilk5', ilk5.join('; '), 1.0 + ilk5.length / 5);
      // Listenin tamamı (sesli soru "fındık var mı?" bütün listeye bakar).
      ekle('icindekiler', malzemeler.join('; '), 1.0);
    }
  }

  // Ürün adı: markayı dışarıda bırakarak en büyük yazı ve onun en az yarısı kadar büyük olanlar (en çok 3
  // satır), yukarıdan aşağı. Raf etiketi karesinde ad etiketten alınır.
  final bulunanMarka = {for (final (v, _) in aday['marka'] ?? <(String, double)>[]) sade(v)};
  final buyuk = <(Satir, int)>[];
  for (var i = 0; !etiket && i < satirlar.length; i++) {
    final s = satirlar[i];
    if (s.metin.replaceAll(RegExp(r'[^a-zA-ZçğıöşüÇĞİÖŞÜ]'), '').length >= 3 &&
        !bulunanMarka.contains(sade(s.metin)) &&
        _guven(s) > 0.8 &&
        !(s.metin.trim().split(RegExp(r'\s+')).length <= 2 && _markaBul(s.metin) != null) &&
        !_cumle.hasMatch(s.metin) &&
        s.metin.trim().split(RegExp(r'\s+')).length <= 5) {
      buyuk.add((s, i));
    }
  }
  // Dart'ın sort'u kararlı değil: eşitlikte satır sırası (Python'un kararlı sıralamasıyla aynı sonuç).
  buyuk.sort((a, b) => a.$1.yukseklik != b.$1.yukseklik ? b.$1.yukseklik.compareTo(a.$1.yukseklik) : a.$2.compareTo(b.$2));
  if (buyuk.isNotEmpty) {
    final ilk = buyuk[0].$1;
    final secilen = [
      for (var j = 0; j < buyuk.length && j < 3; j++)
        if (buyuk[j].$1.yukseklik >= 0.5 * ilk.yukseklik) (buyuk[j].$1, j)
    ]..sort((a, b) => a.$1.kutu[1] != b.$1.kutu[1] ? a.$1.kutu[1].compareTo(b.$1.kutu[1]) : a.$2.compareTo(b.$2));
    // Bozuk okunmuş marka adı ("Rnorr KIMYON") baştan/sondan atılır; büyük harfte I/İ düzeltilir.
    // Karenin sol kenarına değen satırın ilk kelimesi kesiktir ("MET Füme" <- NAMET): atılır.
    var ad = <String>[];
    for (final (s, _) in secilen) {
      final w = s.metin.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
      ad.addAll(s.kutu[0] <= 0 ? w.skip(1) : w);
    }
    ad = _bolunmusBirlestir(ad);
    while (ad.length > 1 && _markaKelimesi(ad.first)) {
      ad = ad.sublist(1);
    }
    while (ad.length > 1 && _markaKelimesi(ad.last)) {
      ad = ad.sublist(0, ad.length - 1);
    }
    if (ad.isNotEmpty) ekle('urun_adi', ad.map(_buyukHarfDuzelt).join(' '), 1.0 + ilk.yukseklik / 100);
  }

  // Yatay tablo, "Enerji" başlığı bozuk okunsa da denenir: kendi enerji hesabı kontrolü var.
  final yatay = _yatayTablo(satirlar, kucuk);
  for (final (alan, v) in yatay) {
    alan == 'kalori' ? ekle(alan, _g(v), 3.0) : ekle(alan, '${_g(v)} g', 2.0);
  }
  if (besinKaresi && yatay.isEmpty) _besinDegerleri(satirlar, kucuk, ekle);
  return aday;
}

/// Etiket adının satırları. ŞOK uzun adı kelimenin ortasından böler ("KARABUGDAY PATL" / "AGI 100 G"): iki
/// parça birleşince sözlük kelimesi oluyorsa ve ilk parça kelime değilse birleşir. Python: _satirlari_birlestir
String _satirlariBirlestir(List<String> parcalar) {
  var out = '';
  for (final p in parcalar) {
    if (out.isNotEmpty && p.isNotEmpty) {
      final a = sade(out.split(RegExp(r'\s+')).last), b = sade(p.split(RegExp(r'\s+')).first);
      if (a.isNotEmpty && b.isNotEmpty && _kelime.containsKey(a + b) && !_kelime.containsKey(a)) {
        out += p;
        continue;
      }
    }
    out = '$out $p'.trim();
  }
  return out;
}

/// Raf fiyat etiketi: büyük rakam + sağ üstünde küçük kuruş ("39" + ",50", TL işaretsiz); solda marka,
/// ürün tanımı (içinde gramaj), ürün kodu, birim fiyat alt alta. Etiket bulunduysa true. Python: _raf_etiketi
bool _rafEtiketi(List<Satir> satirlar, List<String> kucuk, void Function(String, String, double) ekle,
    bool Function() markaVar) {
  Satir? ref;
  // Birim fiyat satırı her zincirde adın altındadır; tarih satırı Migros'ta adın üstünde. Önce o aranır.
  for (var i = 0; ref == null && i < satirlar.length; i++) {
    if (_birimSatiri.hasMatch(kucuk[i])) ref = satirlar[i];
  }
  final birimVar = ref != null;
  for (var i = 0; !birimVar && i < satirlar.length; i++) {
    if (_etiket.hasMatch(kucuk[i]) && (ref == null || kucuk[i].contains('f'))) {
      ref = satirlar[i];
      if (kucuk[i].contains('f')) break;
    }
  }
  if (ref == null) return false;
  final rx0 = ref.kutu[0], ry0 = ref.kutu[1], ry1 = ref.kutu[3];
  final hh = math.max(ref.yukseklik, 1);
  var boy = 0;
  for (final s in satirlar) {
    boy = math.max(boy, math.max(s.kutu[2], s.kutu[3]));
  }
  // Kullanıcının gösterdiği etikette fiyat rakamı büyüktür (kare boyunun en az %6'sı); raf genel
  // görünümündeki küçük etiket başka ürünündür, sayılmaz. Kuruş aynı kutuda ya da sağ üstte ayrı.
  Satir? buyuk;
  for (final s in satirlar) {
    if (_etiketFiyat.hasMatch(trKucuk(s.metin)) &&
        !_miktar.hasMatch(trKucuk(s.metin)) && // "300g ℮" fiyat değildir
        s.yukseklik >= 2 * hh &&
        s.kutu[3] >= ry0 - 8 * hh &&
        s.kutu[1] <= ry1 + 8 * hh &&
        s.yukseklik >= 0.06 * boy &&
        (buyuk == null || s.yukseklik > buyuk.yukseklik)) {
      buyuk = s;
    }
  }
  if (buyuk == null) return false;
  final bx0 = buyuk.kutu[0], by0 = buyuk.kutu[1], bx1 = buyuk.kutu[2], bh = buyuk.kutu[3] - buyuk.kutu[1];
  final fm = _etiketFiyat.firstMatch(trKucuk(buyuk.metin))!;
  final lira = int.parse(fm[1]!);
  if (fm[2] != null) {
    ekle('fiyat', '$lira,${fm[2]}', 5.0);
  } else {
    // Virgüllü okunan (",50") önceliklidir; virgülsüz sayı ("00") ancak net okunduysa alınır.
    String? virgullu, virgulsuz;
    for (final s in satirlar) {
      final k = s.kutu;
      final e = _kurus.firstMatch(trKucuk(s.metin));
      if (e != null &&
          !identical(s, buyuk) &&
          k[3] - k[1] <= 0.75 * bh &&
          k[0] >= bx1 - 0.3 * (bx1 - bx0) &&
          k[0] <= bx1 + bh &&
          k[1] >= by0 - 0.5 * bh &&
          k[1] <= by0 + 0.6 * bh) {
        if (RegExp(r'^\s*[,.]').hasMatch(s.metin)) {
          virgullu ??= e[1];
        } else if (_guven(s) >= 0.9) {
          virgulsuz ??= e[1];
        }
      }
    }
    final kurus = virgullu ?? virgulsuz;
    if (kurus != null) ekle('fiyat', '$lira,$kurus', 5.0);
  }
  if (rx0 <= 3) return true; // etiketin solu kare dışında: yazılar kesik, ad/marka alınmaz
  // Marka / ürün tanımı: birim fiyatın üstünde, etiketin genişliği içindeki yazı satırları (fiyatın solunda
  // ya da sağında; büyük ya da küçük harfli). Etiketin gerçek kenarı bilinmiyor: pay bırakılır.
  final etiketSatirlari = [
    for (var i = 0; i < satirlar.length; i++)
      if (_etiket.hasMatch(kucuk[i]) && (satirlar[i].kutu[1] - ry0).abs() <= 6 * hh) satirlar[i].kutu,
    buyuk.kutu,
  ];
  var sol = etiketSatirlari.map((k) => k[0]).reduce(math.min).toDouble();
  var sag = etiketSatirlari.map((k) => k[2]).reduce(math.max).toDouble();
  final pay = math.max(2.0 * hh, 0.5 * (sag - sol));
  sol -= pay;
  sag += pay;
  // Ad, birim fiyatın en çok 9 satır üstünde ya da büyük fiyatın 1,5 boyu üstüne kadar
  final tavan = math.min(ry0 - 9.0 * hh, buyuk.kutu[1] - 1.5 * bh);
  var ust = <(Satir, int)>[];
  for (var i = 0; i < satirlar.length; i++) {
    final s = satirlar[i], k = s.kutu;
    if (identical(s, ref) ||
        identical(s, buyuk) ||
        _etiket.hasMatch(kucuk[i]) ||
        _etiketDisi.hasMatch(kucuk[i]) ||
        _guven(s) <= 0.8 ||
        s.yukseklik >= math.max(2 * hh, 0.45 * buyuk.yukseklik)) {
      continue;
    }
    final harf = s.metin.replaceAll(RegExp(r'[^a-zA-ZçğıöşüÇĞİÖŞÜ]'), '');
    if (harf.length < 3 && !_miktar.hasMatch(kucuk[i])) continue; // gramaj ayrı satırda olabilir ("114 g")
    if (k[3] <= ry0 + hh && k[3] >= tavan && sol <= k[0] && k[0] <= sag) ust.add((s, i));
  }
  ust.sort((a, b) => a.$1.kutu[1] != b.$1.kutu[1] ? a.$1.kutu[1].compareTo(b.$1.kutu[1]) : a.$2.compareTo(b.$2));
  // Etiket satırları soldan hizalı ve art ardadır; raftaki kutunun yazısı ("intense") ya da logo
  // ("MIGROSKOP") ada karışmasın: en geniş satıra göre hizasız ya da araya boşluk giren satır atılır.
  if (ust.isNotEmpty) {
    var genis = ust[0].$1;
    for (final (s, _) in ust) {
      if (s.kutu[2] - s.kutu[0] > genis.kutu[2] - genis.kutu[0]) genis = s;
    }
    final kayma = math.max(3 * hh, genis.yukseklik);
    ust = [
      for (final u in ust)
        if ((u.$1.kutu[0] - genis.kutu[0]).abs() <= kayma || u.$1.kutu[1] > genis.kutu[1]) u
    ];
    for (var i = ust.length - 1; i > 0; i--) {
      final alt = ust[i].$1, on = ust[i - 1].$1;
      if (alt.kutu[1] - on.kutu[3] > 1.2 * math.max(alt.yukseklik, on.yukseklik)) {
        ust = ust.sublist(i);
        break;
      }
    }
  }
  if (ust.length > 4) ust = ust.sublist(ust.length - 4);
  if (ust.isEmpty) return true;
  // Ad satırları karenin sol kenarına değiyor: ilk harfler kesik ("ÜME 60 GR"), ad/marka alınmaz.
  if (ust.any((x) => x.$1.kutu[0] <= 0)) return true;
  final ilk = ust[0].$1.metin;
  // Marka satırı tek ve kısa bir kelimedir; boşlukları yutulmuş uzun tanım değil. Sözlük kelimesi (ya da bitişik
  // yazılmış sözlük kelimeleri: "DOMATESSALÇASI") marka değil ürün tanımıdır.
  final k0 = sade(ilk);
  final sozluk = _kelime.containsKey(k0) || _bol(k0) != null;
  if (ust.length >= 2 &&
      ilk.trim().split(RegExp(r'\s+')).length == 1 &&
      !RegExp(r'\d').hasMatch(ilk) &&
      ilk.trim().length <= 14 &&
      (_markaBul(ilk) != null || !sozluk)) {
    ust.removeAt(0);
    final bulunan = _markaBul(ilk.trim());
    ekle('marka', bulunan != null ? bulunan.$1 : _baslik(ilk.trim()), 15.0);
  }
  var tanim = _satirlariBirlestir([for (final (s, _) in ust) s.metin.trim()]);
  tanim = tanim.replaceAll(RegExp(r'(?<=\d)[Oo](?=\s?[\dOoGgMmKkLl])'), '0'); // "8OG" -> "80G"
  tanim = tanim.replaceAll('ł', 'l').replaceAll('Ł', 'L');
  // Gramaj genellikle sonda ("KRAKER ÇUBUK 80G"), bazen ortada ve bitişik ("114GBURÇAK").
  final e = RegExp(r'(?<![\d.,])(\d+(?:[.,]\d+)?)\s*(KG|GR|ML|CL|LT|G|L)(?=\s|$|[A-ZÇĞİÖŞÜ]{3})', caseSensitive: false)
      .firstMatch(tanim);
  if (e != null) {
    final (deger, birim) = _birim(double.parse(e[1]!.replaceAll(',', '.')),
        {'gr': 'g', 'lt': 'l'}[e[2]!.toLowerCase()] ?? e[2]!.toLowerCase());
    ekle('gramaj', '${_g(deger)} $birim', 10.0);
    tanim = '${tanim.substring(0, e.start)} ${tanim.substring(e.end)}'.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
  tanim = _adBol(tanim);
  final w = tanim.split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  if (!markaVar() && w.isNotEmpty) {
    // Marka adın başındadır ("ETI BROWNI INTENSE"). Listede yoksa ve bir gıda sözlüğü kelimesi değilse ilk
    // kelime düşük ağırlıkla marka sayılır ("FOLIFE KARABUGDAY PATLAGI").
    _markaDiziniHazirla();
    String? bas;
    for (final n in [3, 2, 1]) {
      if (w.length >= n) bas ??= _markaTam[sade(w.sublist(0, n).join(' '))];
    }
    if (bas != null) {
      ekle('marka', bas, 15.0);
    } else if (w.length >= 2 &&
        sade(w[0]).length >= 4 &&
        !_kelime.containsKey(sade(w[0])) &&
        RegExp(r'^\p{L}+$', unicode: true).hasMatch(w[0])) {
      // Etiket Türkçe harfsiz yazılmışsa "I" büyük olasılıkla "i"dir ("FOLIFE" -> Folife).
      final ham = RegExp(r'[ÇĞİÖŞÜçğıöşü]').hasMatch(tanim) ? w[0] : w[0].replaceAll('I', 'İ');
      ekle('marka', _baslik(ham), 5.0);
    }
  }
  if (tanim.length >= 3) ekle('urun_adi', tanim, 30.0);
  return true;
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
final _sayiIcerde = RegExp(r'(?<![\d.,])(\d+(?:[.,]\d+)?)\s*(m?g|gr)?(?![\da-zçğıöşü])');
final _enerjiCift = RegExp(r'^\s*(\d+(?:[.,]\d+)?)\s*(?:kj)?\s*[/\-|]\s*(\d+(?:[.,]\d+)?)\s*(?:kcal)?\s*$');
final _yuzGram = RegExp(r'100\s*(?:g|gr|ml)(?![a-z])');

/// 100 g/ml sütununun yatay merkezi (ve enerji hücresinden bulunduysa o hücrenin dikey merkezi). Önce enerji
/// hücresi ("2064/493": kJ/kcal oranı 4,0-4,3), yoksa "100 g için" başlığı (%RA sütunu değil). Python: _sutun
(double?, double?) _sutun(List<Satir> satirlar, List<String> kucuk) {
  (int, double, double?)? enSol;
  for (var i = 0; i < satirlar.length; i++) {
    final k = satirlar[i].kutu;
    final e = _enerjiCift.firstMatch(kucuk[i]);
    if (e == null) continue;
    final x = double.parse(e[1]!.replaceAll(',', '.')), y = double.parse(e[2]!.replaceAll(',', '.'));
    if (y > 0 && x / y >= 4.0 && x / y <= 4.3 && (enSol == null || k[0] < enSol.$1)) {
      enSol = (k[0], (k[0] + k[2]) / 2, (k[1] + k[3]) / 2);
    }
  }
  if (enSol != null) return (enSol.$2, enSol.$3);
  for (var i = 0; i < satirlar.length; i++) {
    final k = satirlar[i].kutu, m = kucuk[i];
    if (m.length <= 25 &&
        _yuzGram.hasMatch(m) &&
        !m.contains('ra') &&
        !m.contains('%') &&
        (enSol == null || k[0] < enSol.$1)) {
      enSol = (k[0], (k[0] + k[2]) / 2, null);
    }
  }
  return enSol != null ? (enSol.$2, null) : (null, null);
}

final _sayiParca = RegExp(r'(?<![\d.,])(\d+(?:[.,]\d+)?)(?![\d.,]*\d)');

/// Yatay besin tablosu: başlıklar yan yana, değerler altlarında. Sonuç yalnız enerji hesabı tutarsa kabul
/// edilir: 9 x yağ + 4 x karbonhidrat + 4 x protein + 2 x lif, okunan kcal'e yakın olmalı. Python: _yatay_tablo
List<(String, double)> _yatayTablo(List<Satir> satirlar, List<String> kucuk) {
  final egim = _kareEgimi(satirlar) ?? 0.0;
  final baslik = <(double, double, double, String)>[]; // (cx, cy, h, alan)
  final sayi = <(double, double, double, double)>[]; // (cx, cy, h, değer)
  for (var i = 0; i < satirlar.length; i++) {
    final k = satirlar[i].kutu, m = kucuk[i];
    if (m.isEmpty) continue;
    final e = satirlar[i].egim ?? egim;
    final h = _harfBoyu(k, e);
    final mx = (k[0] + k[2]) / 2, my = (k[1] + k[3]) / 2, gen = k[2] - k[0];
    (double, double) yer(int a, int b) {
      final x = k[0] + gen * (a + b) / 2 / m.length;
      return (x, my + e * (x - mx));
    }

    if (m.length <= 90) {
      for (final (alan, desen) in _besinler) {
        for (final g in desen.allMatches(m)) {
          if (alan == 'yag' && RegExp(r'(?:doymu[sş]|trans)\s*$').hasMatch(m.substring(0, g.start))) continue;
          final (x, y) = yer(g.start, g.end);
          baslik.add((x, y, h, alan));
        }
      }
    }
    if (m.replaceAll(RegExp(r'[^a-zçğıöşü]'), '').length <= 6) {
      for (final g in _sayiParca.allMatches(m)) {
        if (RegExp(r'^\s*%').hasMatch(m.substring(g.end))) continue;
        final (x, y) = yer(g.start, g.end);
        sayi.add((x, y, h, double.parse(g[1]!.replaceAll(',', '.'))));
      }
    }
  }

  var enIyi = <(double, double, double, String)>[];
  int cesit(List<(double, double, double, String)> r) => {for (final b in r) b.$4}.length;
  for (final a in baslik) {
    final r = [
      for (final b in baslik)
        if ((b.$2 - (a.$2 + egim * (b.$1 - a.$1))).abs() <= 0.8 * a.$3) b
    ];
    if (cesit(r) > cesit(enIyi)) enIyi = r;
  }
  if (cesit(enIyi) < 4) return [];
  final ust = enIyi[0];
  final alt = [
    for (final a in sayi) (a.$2 - (ust.$2 + egim * (a.$1 - ust.$1)), a)
  ].where((q) => 0.5 * ust.$3 < q.$1 && q.$1 <= 6 * ust.$3).toList()
    ..sort((p, q) => p.$1 != q.$1 ? p.$1.compareTo(q.$1) : p.$2.$1.compareTo(q.$2.$1));
  for (final (_, a) in alt) {
    final r = [
      for (final b in sayi)
        if ((b.$2 - (a.$2 + egim * (b.$1 - a.$1))).abs() <= 0.5 * a.$3) b
    ]..sort((p, q) => p.$1 != q.$1 ? p.$1.compareTo(q.$1) : p.$2.compareTo(q.$2));
    if (r.length < 4) continue;
    double? kcal;
    for (var j = 0; j + 1 < r.length && kcal == null; j++) {
      final y = r[j + 1].$4;
      if (5 < y && y <= 950 && r[j].$4 / y >= 4.0 && r[j].$4 / y <= 4.3) kcal = y;
    }
    if (kcal == null) continue;
    final ara = [for (var j = 0; j + 1 < r.length; j++) r[j + 1].$1 - r[j].$1]..sort();
    final sinir = 0.6 * ara[ara.length ~/ 2];
    final deger = <String, double>{};
    final gram = [for (final q in r) if (q.$4 <= 100 && q.$4 != kcal) q]; // kJ ve kcal hücreleri besin değeri olamaz
    if (gram.isEmpty) continue;
    for (final b in enIyi) {
      var v = gram[0];
      for (final q in gram) {
        if ((q.$1 - b.$1).abs() < (v.$1 - b.$1).abs()) v = q;
      }
      // Karşılıklı en yakın: sayının en yakın başlığı da bu başlık olmalı.
      var yb = enIyi[0];
      for (final q in enIyi) {
        final uz = (q.$1 - v.$1).abs(), uzY = (yb.$1 - v.$1).abs();
        if (uz < uzY || (uz == uzY && q.$1 < yb.$1)) yb = q;
      }
      if ((v.$1 - b.$1).abs() <= sinir && yb == b) deger[b.$4] = v.$4;
    }
    if (!['yag', 'karbonhidrat', 'protein'].every(deger.containsKey)) continue;
    final hesap = 9 * deger['yag']! + 4 * deger['karbonhidrat']! + 4 * deger['protein']! + 2 * (deger['lif'] ?? 0);
    if ((hesap - kcal).abs() <= 0.08 * kcal + 5 && deger.values.every((v) => v <= 100)) {
      return [
        ('kalori', kcal),
        for (final (x, _) in _besinler)
          if (deger[x] != null) (x, deger[x]!)
      ];
    }
  }
  return [];
}

/// Besin tablosu: başlık kutusunun (Yağ, Protein...) değeri ya aynı kutuda ("Yağ 12,5 g") ya da aynı
/// satırda sağdaki sayı kutusundadır. Yalnız kısa satırlara bakılır. Değer 0-100 g olmalı. Yalnız
/// enerji/besin başlığı olan karede çağrılır. Python: _besin_degerleri
void _besinDegerleri(List<Satir> satirlar, List<String> kucuk, void Function(String, String, double) ekle) {
  var genislik = 0;
  for (final s in satirlar) {
    genislik = math.max(genislik, s.kutu[2]);
  }
  final (sutun, enerjiCy) = _sutun(satirlar, kucuk);
  // Eğim: ambalaj eğik tutulunca tablo satırları yatay durmaz, başlığın hizasındaki sayı bir alt/üst
  // satırın değeri olur. Eğim yazı satırlarının kendi eğiminden, o yoksa enerji başlığı ile enerji
  // hücresi arasındaki dikey farktan bulunur.
  var egim = _kareEgimi(satirlar);
  if (egim == null && enerjiCy != null) {
    for (var i = 0; i < satirlar.length; i++) {
      final k = satirlar[i].kutu, m = kucuk[i];
      if (m.length <= 40 &&
          RegExp(r'enerj|energ').hasMatch(m) &&
          !RegExp(r'besin|ö[gğ]e|nutrition|de[gğ]er').hasMatch(m)) {
        final dx = sutun! - (k[0] + k[2]) / 2;
        if (dx > 0) egim = math.max(-0.3, math.min(0.3, (enerjiCy - (k[1] + k[3]) / 2) / dx));
        break;
      }
    }
  }
  egim ??= 0.0;
  final (egimA, egimB) = _egimDogrusu(satirlar);
  final basliklar = <(int, String, RegExpMatch)>[];
  for (var i = 0; i < satirlar.length; i++) {
    final m = kucuk[i];
    if (m.length > 40) continue;
    var bulundu = false;
    for (final (alan, desen) in _besinler) {
      final e = desen.firstMatch(m);
      if (e == null) continue;
      if (!(alan == 'yag' && _besinler[0].$2.hasMatch(m))) basliklar.add((i, alan, e)); // doymuş yağ satırı yağ değildir
      bulundu = true;
      break;
    }
    if (bulundu) continue;
    // Enerji satırı yalnız kcal sütunluysa kalori de hücreden okunur (kJ/kcal çiftleri oran kuralıyla okunuyor).
    final e = RegExp(r'enerj|energ').firstMatch(m);
    if (e != null && !RegExp(r'besin|ö[gğ]e|nutrition|de[gğ]er').hasMatch(m)) {
      final k = satirlar[i].kutu;
      final h = math.max(k[3] - k[1], 1);
      final sira = [
        for (var j = 0; j < satirlar.length; j++)
          if (((satirlar[j].kutu[1] + satirlar[j].kutu[3]) - (k[1] + k[3])).abs() <= 1.2 * h) kucuk[j]
      ].join(' ');
      // 100 g sütunu bulunamadıysa okunmaz (yoksa porsiyon değeri alınıyordu).
      if (sutun != null && sira.contains('kcal') && !RegExp(r'k\s?j').hasMatch(sira)) basliklar.add((i, 'kalori', e));
    }
  }
  int ySirasi(int i) => satirlar[i].kutu[1] + satirlar[i].kutu[3];
  basliklar.sort((a, b) => ySirasi(a.$1) != ySirasi(b.$1) ? ySirasi(a.$1).compareTo(ySirasi(b.$1)) : a.$1.compareTo(b.$1));

  // Tablo başlıkları alt alta durur. Ön yüzdeki yan yana porsiyon simgeleri (Yağ | Şeker | Tuz) tablo değildir.
  bool altAlta(int i) {
    final k = satirlar[i].kutu;
    final h = math.max(k[3] - k[1], 1);
    var n = 0;
    for (final (j, _, _) in basliklar) {
      final t = satirlar[j].kutu;
      if (j != i && (t[0] - k[0]).abs() <= 0.15 * genislik && ((t[1] + t[3]) - (k[1] + k[3])).abs() > h) n++;
    }
    return n >= 2;
  }

  var bulunan = <(String, double, int?, String, String?)>[]; // (alan, dikey fark, hücre no, sayı, birim)
  for (final (i, alan, e) in basliklar) {
    final s = satirlar[i], m = kucuk[i];
    final ic = _sayiIcerde.allMatches(m, e.end).firstOrNull;
    if (ic != null) {
      // Yüzde değeri besin değeri değildir: "tuz (%3,5)", "tuz hariç briks en az %28".
      if (!m.substring(math.max(ic.start - 2, 0), math.min(ic.end + 2, m.length)).contains('%')) {
        bulunan.add((alan, 0.0, null, ic[1]!, ic[2]));
      }
      continue;
    }
    if (!altAlta(i)) continue;
    final x0 = s.kutu[0], y0 = s.kutu[1], x1 = s.kutu[2], y1 = s.kutu[3];
    final h = math.max(y1 - y0, 1);
    final cy0 = (y0 + y1) / 2, cx0 = (x0 + x1) / 2;
    // Perspektifte alt satırlar üsttekilerden daha eğiktir: eğim, satırın yüksekliğine göre alınır.
    final egimS = egimB != null ? egimA! + egimB * cy0 : egim;
    var adaylar = <(double, int, String, String?, int, double)>[]; // (fark, x0, sayı, birim, hücre no, cx)
    for (var j = 0; j < satirlar.length; j++) {
      final k = satirlar[j].kutu;
      if (j == i || k[0] <= x0) continue;
      final cx = (k[0] + k[2]) / 2;
      final fark = ((k[1] + k[3]) / 2 - (cy0 + egimS * (cx - cx0))).abs();
      if (fark <= 0.6 * h) {
        final hucre = _sayiHucre.firstMatch(kucuk[j].trim());
        if (hucre != null) adaylar.add((fark, k[0], hucre[1]!, hucre[2], j, cx));
      }
    }
    if (sutun != null) {
      // Kalori hücresi sütunun tam altında olmalı (yan yana porsiyon sütununun değeri alınıyordu).
      final pay = alan == 'kalori' ? 0.03 : 0.08;
      adaylar = [
        for (final a in adaylar)
          if ((a.$6 - sutun).abs() <= pay * genislik) a
      ];
    }
    if (adaylar.isEmpty) continue;
    final enYakin = adaylar.map((a) => a.$1).reduce(math.min);
    (double, int, String, String?, int, double)? sec;
    for (final a in adaylar) {
      if (a.$1 > enYakin + 0.25 * h) continue;
      if (sec == null || (sutun != null ? (a.$6 - sutun).abs() < (sec.$6 - sutun).abs() : a.$2 < sec.$2)) sec = a;
    }
    bulunan.add((alan, sec!.$1, sec.$5, sec.$3, sec.$4));
  }
  // Ayrı hücreden okunan değerler ancak karede en az 3 tablo satırı eşleştiyse kabul edilir: buruşuk ya da
  // bulanık karede tek tük eşleşme çoğu kez yanlış satırdır.
  if ({
        for (final b in bulunan)
          if (b.$3 != null) b.$3
      }.length <
      3) {
    bulunan = [
      for (final b in bulunan)
        if (b.$3 == null) b
    ];
  }
  // Bir hücre tek başlığa aittir (dikeyde en yakınına).
  final enIyi = <int, (double, String)>{};
  for (final b in bulunan) {
    if (b.$3 != null && (!enIyi.containsKey(b.$3) || b.$2 < enIyi[b.$3]!.$1)) enIyi[b.$3!] = (b.$2, b.$1);
  }
  for (final b in bulunan) {
    if (b.$3 != null && enIyi[b.$3]!.$2 != b.$1) continue;
    var v = double.parse(b.$4.replaceAll(',', '.'));
    if (b.$1 == 'kalori') {
      if (v > 5 && v <= 950) ekle(b.$1, _g(v), 1.0);
      continue;
    }
    if ((b.$5 ?? '') == 'mg') v /= 1000;
    if (v >= 0 && v <= 100) ekle(b.$1, '${_g(v)} g', 1.0);
  }
}

/// İki malzeme anahtarı (sade) aynı malzemenin farklı okunuşu mu? Python: _benzer
bool _benzer(String a, String b) {
  if (math.min(a.length, b.length) < 4) return false;
  // Biri ötekinin başına/sonuna bir kelime eklenmişi ise ayrı malzemedir ("buğday unu" / "tam buğday unu").
  final (kisa, uzun) = a.length < b.length ? (a, b) : (b, a);
  final ek = uzun.length - kisa.length;
  if (ek >= 2 &&
      (uzun.endsWith(kisa) && _kelime.containsKey(uzun.substring(0, ek)) ||
          uzun.startsWith(kisa) && _kelime.containsKey(uzun.substring(kisa.length)))) {
    return false;
  }
  final sinir = math.max(1, math.max(a.length, b.length) ~/ 4);
  return (a.length - b.length).abs() <= sinir && _mesafe(a, b) <= sinir;
}

double _gram(String d) => double.parse(d.split(' ')[0]);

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
  final Map<String, Map<String, (int, int, String)>> _malzeme = {for (final a in listeAlanlari) a: {}};
  final Map<String, int> _listeKare = {for (final a in listeAlanlari) a: 0}; // liste bulunan kare sayısı
  (String, String)? etiket; // son okunan raf etiketi: (fiyat, sade ad)

  UrunTablosu({this.kesinKare = 2});

  void sifirla() {
    _puan.clear();
    _kare.clear();
    _ornek.clear();
    for (final a in listeAlanlari) {
      _malzeme[a]!.clear();
      _listeKare[a] = 0;
    }
    etiket = null;
    kareSayisi = 0;
  }

  /// "Yanlış okudu": alanın oyları silinir, baştan oylanır (diğer alanlar kalır).
  void alanSifirla(String alan) {
    _puan.remove(alan);
    _kare.remove(alan);
    _ornek.removeWhere((k, _) => k.startsWith('$alan|'));
    if (listeAlanlari.contains(alan)) {
      _malzeme[alan]!.clear();
      _listeKare[alan] = 0;
    }
    if (alan == 'fiyat') etiket = null;
  }

  void ekle(List<Satir> satirlar) => ekleAdaylar(alanlariCikar(satirlar));

  /// [alanlariCikar] sonucunu ekler ([UrunTakip] kareyi önce inceleyip sonra ekliyor).
  void ekleAdaylar(Map<String, List<(String, double)>> adaylar) {
    kareSayisi++;
    final et = UrunTakip.etiketi(adaylar);
    if (et != null && (et.$2.isNotEmpty || etiket == null || et.$1 != etiket!.$1)) etiket = et;
    for (final e in adaylar.entries) {
      final alan = e.key;
      final gorulen = <String>{};
      for (final (deger, agirlik) in e.value) {
        final anahtar = (alan == 'urun_adi' || listeAlanlari.contains(alan)) ? sade(deger) : deger;
        final p = _puan[alan] ??= {};
        p[anahtar] = (p[anahtar] ?? 0) + agirlik;
        _ornek.putIfAbsent('$alan|$anahtar', () => deger);
        if (gorulen.add(anahtar)) {
          final k = _kare[alan] ??= {};
          k[anahtar] = (k[anahtar] ?? 0) + 1;
        }
      }
      if (listeAlanlari.contains(alan) && e.value.isNotEmpty) {
        _listeKare[alan] = _listeKare[alan]! + 1;
        final malzeme = _malzeme[alan]!;
        final gorulenM = <String>{};
        for (final (deger, _) in e.value) {
          final parcalar = deger.split('; ');
          for (var sira = 0; sira < parcalar.length; sira++) {
            final m = parcalar[sira];
            final k = sade(m);
            if (k.isEmpty || !gorulenM.add(k)) continue;
            final eski = malzeme[k];
            malzeme[k] = eski == null ? (1, sira, m) : (eski.$1 + 1, eski.$2 + sira, eski.$3);
          }
        }
      }
    }
  }

  /// Uzun liste iki karede harfi harfine aynı okunmaz; bu yüzden her malzeme ayrı oylanır.
  /// Yeterince karede görülen malzemeler (en az kesinKare ve en çok görülenin %30'u) ortalama
  /// sıralarına göre dizilir; icindekiler_ilk5 için ilk 5'i, icindekiler için hepsi alınır.
  /// Python: UrunTablosu._icindekiler
  (String, bool)? _icindekiler(String alan) {
    final malzeme = _malzeme[alan]!, listeKare = _listeKare[alan]!;
    if (malzeme.isEmpty) return null;
    // Aynı malzemenin bozuk okunmuş biçimleri ("modifye nişasta" / "modifiye nişasta") tek malzemedir:
    // çok görülenden aza doğru gidilir, öncekine benzeyen ona katılır.
    final sirali = malzeme.entries.toList();
    final sira = [for (var i = 0; i < sirali.length; i++) i]
      ..sort((a, b) => sirali[a].value.$1 != sirali[b].value.$1
          ? sirali[b].value.$1.compareTo(sirali[a].value.$1)
          : a.compareTo(b));
    final kume = <List<Object>>[]; // [anahtar, kare sayısı, sıra toplamı, örnek]
    for (final i in sira) {
      final k = sirali[i].key, v = sirali[i].value;
      var katildi = false;
      for (final c in kume) {
        if (_benzer(k, c[0] as String)) {
          c[1] = (c[1] as int) + v.$1;
          c[2] = (c[2] as int) + v.$2;
          katildi = true;
          break;
        }
      }
      if (!katildi) kume.add([k, v.$1, v.$2, v.$3]);
    }
    final enCok = kume.map((c) => c[1] as int).reduce(math.max);
    final esik = math.max(math.min(kesinKare, listeKare), (0.3 * enCok).ceil());
    final secilen = [
      for (var i = 0; i < kume.length; i++)
        if ((kume[i][1] as int) >= esik)
          ((kume[i][2] as int) / (kume[i][1] as int), kume[i][3] as String, kume[i][1] as int, i)
    ];
    if (secilen.isEmpty) return null;
    // Dart'ın sort'u kararlı değil: eşitlikte ilk görülme sırası (Python'un kararlı sıralamasıyla aynı sonuç).
    secilen.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$4.compareTo(b.$4));
    final alinan = alan == 'icindekiler_ilk5' ? secilen.take(5).toList() : secilen;
    final kesin = listeKare >= kesinKare && alinan.every((s) => s.$3 >= kesinKare);
    return (alinan.map((s) => s.$2).join('; '), kesin);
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
      if (listeAlanlari.contains(alan)) {
        final m = _icindekiler(alan);
        if (m != null) {
          sonuc[alan] = m;
          continue;
        }
      }
      final anahtar = p.entries.reduce((a, b) => b.value > a.value ? b : a).key;
      final kesin = (_kare[alan]?[anahtar] ?? 0) >= math.min(kesinKare, kareSayisi);
      sonuc[alan] = (_ornek['$alan|$anahtar']!, kesin);
    }
    // Tutarlılık: doymuş yağ yağdan, şeker karbonhidrattan büyük olamaz. Büyükse sınırı aşmayan en çok
    // oy alan aday alınır, o da yoksa alan boş kalır.
    for (final (cocuk, ebeveyn) in [('doymus_yag', 'yag'), ('seker', 'karbonhidrat')]) {
      final e = sonuc[ebeveyn]!.$1, c = sonuc[cocuk]!.$1;
      if (e.isEmpty || c.isEmpty || _gram(c) <= _gram(e)) continue;
      final ust = _gram(e);
      MapEntry<String, double>? iyi;
      for (final x in _puan[cocuk]!.entries) {
        if (_gram(x.key) <= ust && (iyi == null || x.value > iyi.value)) iyi = x;
      }
      sonuc[cocuk] = iyi == null
          ? ('', false)
          : (_ornek['$cocuk|${iyi.key}']!, (_kare[cocuk]?[iyi.key] ?? 0) >= math.min(kesinKare, kareSayisi));
    }
    return sonuc;
  }
}

// ------------------------------------------------------------------ ürün değişimini anlama
const etiketAd = 30.0; // raf etiketinden okunan adın ağırlığı
const etiketFiyat = 5.0; // raf etiketinden okunan fiyatın ağırlığı
const markaEsik = 1.0; // karedeki markanın kimlik sayılması için en az ağırlık
const beklemeSiniri = 8; // ikinci çelişen kare bu kadar kare içinde gelmezse bekleyenler eski ürüne eklenir

typedef Adaylar = Map<String, List<(String, double)>>;

/// Ürün değişimini kendiliğinden anlar (görme engelli kullanıcı "Yeni ürün"e basmayı unutabilir).
/// Kare mevcut ürünle çelişiyorsa (başka marka ya da başka fiyatlı raf etiketi) tabloya eklenmez, bekletilir.
/// Aynı yeni marka/fiyat bekleyen karelerin ikisinde görülünce eski ürün biter, yeni ürün bekleyen karelerle
/// başlar. Arada eski ürünle uyuşan kare gelirse bekleyenler eski ürüne eklenir (tek karelik yanlış okuma
/// ürünü bölmesin). Kimlik bilgisi olmayan kareler beklerken bekleyenlere katılır. Python: UrunTakip
class UrunTakip {
  final int kesinKare;
  UrunTablosu tablo;
  final List<(Adaylar, Set<String>?)> bekleyen = [];

  /// false (varsayılan): ürün yalnız elle kayıtla biter. 2. market denemesinde (10 Aralık 2026) kendiliğinden
  /// yapılan 10 kaydın 10'u da yanlıştı (yürürken görülen raf, aynı ürünün bölünmesi).
  final bool otomatik;
  (String, String)? sonEtiket; // son kaydedilen ürünün raf etiketi

  UrunTakip({this.kesinKare = 2, this.otomatik = false}) : tablo = UrunTablosu(kesinKare: kesinKare);

  /// Karedeki raf etiketi: (fiyat, sade ad ya da ''). Python: _etiket
  static (String, String)? etiketi(Adaylar adaylar) {
    String? fiyat, ad;
    for (final (f, a) in adaylar['fiyat'] ?? const <(String, double)>[]) {
      if (a >= etiketFiyat) fiyat ??= f;
    }
    for (final (d, a) in adaylar['urun_adi'] ?? const <(String, double)>[]) {
      if (a >= etiketAd) ad ??= sade(d);
    }
    return fiyat == null ? null : (fiyat, ad ?? '');
  }

  /// Kayıttan sonra kamera hâlâ eski ürünün etiketindeyse o kare yeni ürüne karışmasın. Aynı fiyatlı başka
  /// ürün elenmesin diye ad da karşılaştırılır. Python: _kaydedilen_etiket
  bool _kaydedilenEtiket(Adaylar adaylar) {
    final e = etiketi(adaylar), s = sonEtiket;
    if (e == null || s == null || e.$1 != s.$1) return false;
    return e.$2.isEmpty || s.$2.isEmpty || e.$2 == s.$2 || _benzer(e.$2, s.$2);
  }

  static (Set<String>, String?, String?) _kimlik(Adaylar adaylar) {
    final markalar = {for (final (m, _) in adaylar['marka'] ?? const <(String, double)>[]) m};
    String? marka;
    double enIyi = -1;
    for (final (m, a) in adaylar['marka'] ?? const <(String, double)>[]) {
      if (a < markaEsik) continue;
      if (a > enIyi || (a == enIyi && m.compareTo(marka!) > 0)) {
        enIyi = a;
        marka = m;
      }
    }
    String? fiyat;
    for (final (f, a) in adaylar['fiyat'] ?? const <(String, double)>[]) {
      if (a >= etiketFiyat) {
        fiyat = f;
        break;
      }
    }
    return (markalar, marka, fiyat);
  }

  static String? _enCok(Map<String, double>? p) {
    String? k;
    for (final e in (p ?? const <String, double>{}).entries) {
      if (k == null || e.value > p![k]!) k = e.key;
    }
    return k;
  }

  (String?, String?) _eski() {
    String? marka;
    final m = _enCok(tablo._puan['marka']);
    if (m != null && ((tablo._kare['marka']?[m] ?? 0) >= 2 || tablo._puan['marka']![m]! >= 15)) marka = m;
    String? fiyat;
    final f = _enCok(tablo._puan['fiyat']);
    if (f != null && tablo._puan['fiyat']![f]! >= etiketFiyat) fiyat = f;
    return (marka, fiyat);
  }

  (String, Set<String>?) _durum(Adaylar adaylar) {
    final (markalar, marka, fiyat) = _kimlik(adaylar);
    final (eskiMarka, eskiFiyat) = _eski();
    final yeni = <String>{};
    if (fiyat != null && eskiFiyat != null && fiyat != eskiFiyat) yeni.add('fiyat:$fiyat');
    if (marka != null && eskiMarka != null && !markalar.contains(eskiMarka)) yeni.add('marka:$marka');
    if (yeni.isNotEmpty) {
      if (marka != null) yeni.add('marka:$marka');
      return ('celisir', yeni);
    }
    if ((eskiMarka != null && markalar.contains(eskiMarka)) || (fiyat != null && fiyat == eskiFiyat)) {
      return ('uyar', null);
    }
    return ('yok', null);
  }

  void _bosalt(UrunTablosu hedef) {
    for (final (a, _) in bekleyen) {
      hedef.ekleAdaylar(a);
    }
    bekleyen.clear();
  }

  UrunTablosu? ekle(List<Satir> satirlar) => ekleAdaylar(alanlariCikar(satirlar));

  /// Kareyi işler. Ürün değiştiyse biten ürünün tablosunu döndürür, yoksa null.
  UrunTablosu? ekleAdaylar(Adaylar adaylar) {
    if (_kaydedilenEtiket(adaylar)) return null;
    if (!otomatik) {
      tablo.ekleAdaylar(adaylar);
      return null;
    }
    final (durum, yeni) = _durum(adaylar);
    if (durum == 'uyar' || (durum == 'yok' && bekleyen.isEmpty)) {
      _bosalt(tablo);
      tablo.ekleAdaylar(adaylar);
      return null;
    }
    bekleyen.add((adaylar, yeni));
    if (durum == 'celisir') {
      // Aynı yeni marka ya da fiyat bekleyen karelerin ikisinde görüldüyse ürün değişmiştir.
      final sayac = <String, int>{};
      for (final (_, d) in bekleyen) {
        for (final v in d ?? const <String>{}) {
          sayac[v] = (sayac[v] ?? 0) + 1;
        }
      }
      if (sayac.values.any((n) => n >= 2)) {
        final biten = tablo;
        tablo = UrunTablosu(kesinKare: kesinKare);
        _bosalt(tablo);
        return biten;
      }
    }
    if (bekleyen.length > beklemeSiniri) _bosalt(tablo);
    return null;
  }

  /// Elle "Kaydet / Yeni ürün": bekleyen kareler mevcut ürüne eklenir, tablo döner, yenisi başlar.
  UrunTablosu bitir() {
    _bosalt(tablo);
    final biten = tablo;
    sonEtiket = biten.etiket;
    tablo = UrunTablosu(kesinKare: kesinKare);
    return biten;
  }
}
