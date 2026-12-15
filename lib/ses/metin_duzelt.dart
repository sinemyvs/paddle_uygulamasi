// Türkçe metni seslendirme modelinin (Antalia-2 Mini) okuyacağı biçime getirir:
// "450 g, 101,50 TL, SKT 22/12/2026" -> "dört yüz elli gram, yüz bir lira elli kuruş, sekate yirmi iki aralık ...".
//
// Antalia-2 Mini'nin metin düzelticisinin (antalia_mini/text/normalize.py + foreign.py'nin sözlük kısmı,
// Apache-2.0, PatientDesk) birebir Dart karşılığı. Python'daki hedef:
//   clean_model_text(turkish_lower(normalize_for_cased_model(NFC(metin), foreign=False)))
// Otomatik İngilizce okuma (foreign=True, CMU sözlüğü, GPL) alınmadı: ürün metinlerinde 604 metinden
// 16'sını değiştiriyordu ve telefona 6,7 MB yük getiriyordu. İnsan kontrolünden geçmiş hazır sözlük alındı.
//
// Python ile aynı çıktıyı verdiği test/metin_duzelt_test.dart ile denetlenir
// (veri: paddleocr_vs/tts_metin_hazirla.py).
//
// Python düzenli ifadeleri Unicode harfleri kelime harfi sayar (\w, \b); Dart'ınkiler yalnızca ASCII.
// Bu yüzden her kalıp _r() ile çevrilir: \w, \W, \b, [^\W\d_] Unicode karşılıklarına dönüşür.
import 'nfkc_tablo.dart';

// ------------------------------------------------------------------ Python kalıbı -> Dart kalıbı
// Sınıflar nfkc_tablo.dart'ta Python'dan çıkarılmış düz aralıklar; Dart'ın \p{L} sınıfları çok yavaş.
const _kelime = kelimeSinifi; // Python \w
const _harf = harfSinifi; // Python [^\W\d_]

String _cevir(String p, {bool bh = false}) {
  final b = StringBuffer();
  var sinif = false;
  for (var i = 0; i < p.length; i++) {
    final c = p[i];
    if (c == r'\' && i + 1 < p.length) {
      final n = p[i + 1];
      i++;
      if (n == 'w') {
        b.write(sinif ? _kelime : '[$_kelime]');
      } else if (n == 'W') {
        b.write('[^$_kelime]');
      } else if (n == 'b' && !sinif) {
        b.write('(?:(?<=[$_kelime])(?![$_kelime])|(?<![$_kelime])(?=[$_kelime]))');
      } else if (n == "'") {
        b.write("'"); // unicode kipinde \' geçersiz
      } else {
        b.write('\\$n');
      }
      continue;
    }
    if (!sinif && p.startsWith(r'[^\W\d_]', i)) {
      b.write('[$_harf]');
      i += 7;
      continue;
    }
    if (!sinif && p.startsWith(r'[^\W_]', i)) {
      b.write('[$harfRakamSinifi]');
      i += 5;
      continue;
    }
    if (c == '[' && !sinif) {
      sinif = true;
      b.write(c);
      if (i + 1 < p.length && p[i + 1] == '^') {
        b.write('^');
        i++;
      }
      if (i + 1 < p.length && p[i + 1] == ']') {
        b.write(r'\]');
        i++;
      }
      continue;
    }
    if (c == ']' && sinif) sinif = false;
    if (bh && 'iıIİ'.contains(c)) {
      // Python IGNORECASE i, ı, I, İ harflerini birbirine eşit sayar
      b.write(sinif ? 'iıIİ' : '[iıIİ]');
      continue;
    }
    b.write(c);
  }
  return b.toString();
}

final _onbellek = <String, RegExp>{};
RegExp _r(String p, {bool bh = false}) =>
    _onbellek.putIfAbsent('$bh$p', () => RegExp(_cevir(p, bh: bh), unicode: true, caseSensitive: !bh));

String _sub(String metin, String kalip, Object yerine, {bool bh = false}) {
  final r = _r(kalip, bh: bh);
  if (yerine is String) return metin.replaceAll(r, yerine);
  return metin.replaceAllMapped(r, yerine as String Function(Match));
}

String _bas(String? s) => s ?? '';

// ------------------------------------------------------------------ sabitler (normalize.py ile aynı)
const _sesliler = 'aeıioöuüAEIİOÖUÜ';
bool _sesli(String c) => _sesliler.contains(c);

const _adresKelimeleri = {
  'www': 'dabılyu dabılyu dabılyu', 'com': 'kom', 'net': 'net', 'org': 'org', 'gov': 'gov', 'info': 'info',
  'gmail': 'cimeyl', 'hotmail': 'hotmeyl', 'outlook': 'autluk', 'yahoo': 'yahu', 'icloud': 'ayklaud',
};
const _birimBasina = {'sn': 'saniye', 'sa': 'saat', 'dk': 'dakika'};
const _buyukSozluk = {
  'MR': 'emar', 'SMS': 'esemes', 'NTV': 'entivi', 'YÖK': 'yök', 'BİM': 'bim', 'ŞOK': 'şok', 'COVID': 'kovid',
  'MEB': 'meb', 'İTÜ': 'itü', 'IBAN': 'iban', 'İETT': 'ietete', 'ALO': 'alo', 'MİT': 'mit', 'OK': 'okey',
  'TSH': 'teseha', 'MHRS': 'meharese', 'HES': 'hes',
  'CEO': 'siio', 'PR': 'piar', 'DJ': 'dijey', 'TV': 'tivi', 'FBI': 'efbiay', 'CNN': 'sienen', 'VIP': 'viaypi',
  'HD': 'heyçdi',
};
const _birler = ['sıfır', 'bir', 'iki', 'üç', 'dört', 'beş', 'altı', 'yedi', 'sekiz', 'dokuz'];
const _onlar = ['', 'on', 'yirmi', 'otuz', 'kırk', 'elli', 'altmış', 'yetmiş', 'seksen', 'doksan'];
const _aylar = {
  1: 'ocak', 2: 'şubat', 3: 'mart', 4: 'nisan', 5: 'mayıs', 6: 'haziran', 7: 'temmuz', 8: 'ağustos', 9: 'eylül',
  10: 'ekim', 11: 'kasım', 12: 'aralık',
};
const _kisaltmalar = {
  'dr.': 'doktor', 'prof.': 'profesör', 'vb.': 've benzeri', 'vs.': 'vesaire', 'örn.': 'örneğin', 'no.': 'numara',
  'mg': 'miligram', 'kg': 'kilogram', 'gr': 'gram', 'km': 'kilometre', 'cm': 'santimetre', 'mm': 'milimetre',
  'lt': 'litre', 'ml': 'mililitre', 'kb': 'kilobayt', 'mb': 'megabayt', 'gb': 'gigabayt', 'tb': 'terabayt',
  'tl': 'lira',
  'doç.': 'doçent', 'uzm.': 'uzman', 'op.': 'operatör', 'yrd.': 'yardımcı', 'öğr. üyesi': 'öğretim üyesi',
  'öğr. gör.': 'öğretim görevlisi', 'dt.': 'diş hekimi', 'dyt.': 'diyetisyen', 'psk.': 'psikolog',
  'fzt.': 'fizyoterapist', 'hemş.': 'hemşire', 'ecz.': 'eczacı', 'av.': 'avukat', 'müh.': 'mühendis',
  'hz.': 'hazreti', 'bkz.': 'bakınız', 'vd.': 've diğerleri',
  'mah.': 'mahallesi', 'cad.': 'caddesi', 'cd.': 'caddesi', 'sok.': 'sokak', 'sk.': 'sokak', 'bul.': 'bulvarı',
  'blv.': 'bulvarı', 'apt.': 'apartmanı', 'ltd. şti.': 'limited şirketi', 'şti.': 'şirketi',
};
const _kelimedenOnce = {
  'doç.', 'uzm.', 'op.', 'yrd.', 'dt.', 'dyt.', 'psk.', 'fzt.', 'hemş.', 'ecz.', 'av.', 'müh.', 'hz.', 'mah.',
  'cad.', 'cd.', 'sok.', 'sk.', 'bul.', 'blv.', 'apt.',
};
const _sayiBirimleri = {
  'm': 'metre', 'g': 'gram', 'cc': 'sisi', 'mcg': 'mikrogram', 'μg': 'mikrogram', 'IU': 'ünite',
  'kcal': 'kilokalori', 'mmHg': 'milimetre cıva', 'dk': 'dakika', 'sn': 'saniye', 'sa': 'saat',
  'ms': 'milisaniye', 'dl': 'desilitre',
};
const _alanBirimleri = {'m': 'metre', 'km': 'kilometre', 'cm': 'santimetre'};
const _siraBaslari =
    'Dünya|Lig|Ordu|Kolordu|Tümen|Dönem|Meclis|Kurultay|Kongre|Uluslararası|Ulusal|Olağan|Olağanüstü|Geleneksel'
    '|Yıl|Yüzyıl|Sınıf|Kat|Blok|Etap|Bölge|Asliye|Ağır|Sulh|İcra|Aile|Selim|Murat|Murad|Mehmet|Mehmed|Mahmut'
    '|Mahmud|Ahmet|Ahmed|Osman|Bayezid|Beyazıt|Süleyman|Mustafa|Abdülhamid|Abdülmecid|Louis|Henry|Napolyon';
const _gunler = {
  'Pzt': 'pazartesi', 'Sal': 'salı', 'Çar': 'çarşamba', 'Per': 'perşembe', 'Cum': 'cuma', 'Cmt': 'cumartesi',
  'Paz': 'pazar',
};
const _harfAdlari = {
  'A': 'a', 'B': 'be', 'C': 'ce', 'Ç': 'çe', 'D': 'de', 'E': 'e', 'F': 'fe', 'G': 'ge', 'Ğ': 'yumuşak ge',
  'H': 'he', 'I': 'ı', 'İ': 'i', 'J': 'je', 'K': 'ke', 'L': 'le', 'M': 'me', 'N': 'ne', 'O': 'o', 'Ö': 'ö',
  'P': 'pe', 'R': 're', 'S': 'se', 'Ş': 'şe', 'T': 'te', 'U': 'u', 'Ü': 'ü', 'V': 've', 'Y': 'ye', 'Z': 'ze',
  'Q': 'kü', 'W': 'dabılyu', 'X': 'iks',
};
final _kisaltmaHarfleri = {..._harfAdlari, 'K': 'ka', 'I': 'i'};
const _roma = '(?:XX|XIX|XVIII|XVII|XVI|XV|XIV|XIII|XII|XI|IX|VIII|VII|VI|IV|III|II)';
const _romaDeger = {'I': 1, 'V': 5, 'X': 10};
const _siraIstisna = {
  'bir': 'birinci', 'iki': 'ikinci', 'üç': 'üçüncü', 'dört': 'dördüncü', 'beş': 'beşinci', 'altı': 'altıncı',
  'yedi': 'yedinci', 'sekiz': 'sekizinci', 'dokuz': 'dokuzuncu', 'on': 'onuncu', 'yirmi': 'yirminci',
  'otuz': 'otuzuncu', 'kırk': 'kırkıncı', 'elli': 'ellinci', 'altmış': 'altmışıncı', 'yetmiş': 'yetmişinci',
  'seksen': 'sekseninci', 'doksan': 'doksanıncı', 'yüz': 'yüzüncü', 'bin': 'bininci', 'milyon': 'milyonuncu',
  'milyar': 'milyarıncı',
};
final List<String> _soylenenKokler = () {
  final s = <String>{
    ..._birler, ..._onlar.where((x) => x.isNotEmpty),
    'yüz', 'bin', 'milyon', 'milyar', 'trilyon', 'lira', 'kuruş', 'dolar', 'avro', 'sent', 'sterlin', 'peni',
    'saniye', 'dakika', 'saat', 'buçuk', 'metrekare', 'metreküp', 'kilometrekare', 'santimetrekare',
    'kilometreküp', 'santimetreküp',
    for (final v in _kisaltmalar.values) v.split(' ').last,
    for (final v in _sayiBirimleri.values) v.split(' ').last,
    ..._siraIstisna.values,
  };
  return s.toList()..sort((a, b) => b.length.compareTo(a.length));
}();
final String _kokEkKalibi =
    r'\b(' + _soylenenKokler.map(RegExp.escape).join('|') + r"|\w+(?:inci|ıncı|üncü|uncu|nci|ncı|ncü|ncu))'([a-zçğıöşü]+)\b";

const _paraKodlari = {'TL': '₺', 'USD': r'$', 'EUR': '€', 'GBP': '£'};
const _simgeler = {'&': ' ve ', '•': ' , ', '▪': ' , ', '►': ' , ', '→': ' , ', '⇒': ' , '};
const _dozBirimleri = {'mg': 'miligram', 'mcg': 'mikrogram', 'g': 'gram', 'ml': 'mililitre'};
const _dozKelimeleri = 'tablet|kapsül|şurup|ölçek|damla|doz|puf|kaşık|ampul|draje|saşe|fitil|iğne';

// foreign.py'nin data/lexicon.json'u: insan kontrolünden geçmiş okunuşlar (terim -> söyleniş).
const _sozluk = {
  'Adidas': 'Adidas', 'Airbnb': 'Airbnb', 'AirPods': 'AirPods', 'Akbank': 'Akbank', 'Amazon': 'Amazon',
  'Android': 'Android', 'Apple': 'Apple', 'Binance': 'Binance', 'Bitcoin': 'Bitcoin', 'Bluetooth': 'Bluetooth',
  'BluTV': 'Blu Ti Vi', 'Booking': 'Booking', 'Burger King': 'Burger King', 'Canva': 'Canva',
  'ChatGPT': 'Çet Ci Pi Ti', 'check-in': 'check-in', 'check-out': 'check-out', 'Chrome': 'Chrome',
  'Coca-Cola': 'Koka Kola', 'Copilot': 'Copilot', 'deadline': 'dedlayn', 'Discord': 'Diskord',
  "Domino's": "Domino's", 'Dropbox': 'Dropbox', 'e-Devlet': 'e-Devlet', 'e-mail': 'e-mail', 'Excel': 'Excel',
  'Facebook': 'Facebook', 'feedback': 'fidbek', 'Figma': 'Figma', 'Firefox': 'Fayırfoks', 'Gemini': 'Gemini',
  'Getir': 'Getir', 'Gmail': 'Gmail', 'Google': 'Google', 'Hepsiburada': 'Hepsiburada', 'Hotmail': 'Hotmail',
  'HubSpot': 'HubSpot', 'iCloud': 'Ayklaud', 'IKEA': 'IKEA', 'Instagram': 'Instagram', 'iPad': 'iPad',
  'iPhone': 'iPhone', 'iyzico': 'iyzico', 'Jira': 'Jira', 'LinkedIn': 'LinkedIn', 'mail': 'mail',
  'Mastercard': 'Mastercard', "McDonald's": 'Mekdonalds', 'meeting': 'miting', 'Microsoft': 'Microsoft',
  'Netflix': 'Netflix', 'Nike': 'Nike', 'offline': 'offline', 'OneDrive': 'Van Drayv', 'online': 'online',
  'OpenAI': 'Opın Ey Ay', 'Papara': 'Papara', 'PatientDesk': 'Peyşınt Desk', 'PayPal': 'PayPal',
  'Pegasus': 'Pegasus', 'PlayStation': 'Pleysteyşın', 'PowerPoint': 'PowerPoint', 'Safari': 'Safari',
  'Salesforce': 'Salesforce', 'Samsung': 'Samsung', 'Shopify': 'Shopify', 'Skype': 'Skayp', 'Slack': 'Slack',
  'Spotify': 'Spotifay', 'Starbucks': 'Starbucks', 'startup': 'startap', 'Teams': 'Teams',
  'Telegram': 'Telegram', 'Tesla': 'Tesla', 'TikTok': 'TikTok', 'Togg': 'Togg', 'Trello': 'Trello',
  'Trendyol': 'Trendyol', 'Turkcell': 'Turkcell', 'Twitter': 'Twitter', 'Uber': 'Uber', 'Visa': 'Visa',
  'Vodafone': 'Vodafone', 'WhatsApp': 'WhatsApp', 'Wi-Fi': 'Wi-Fi', 'Windows': 'Windows', 'Wolt': 'Wolt',
  'Word': 'Word', 'Xbox': 'Xbox', 'Yemeksepeti': 'Yemeksepeti', 'YouTube': 'YouTube', 'Zara': 'Zara',
  'Zoom': 'Zoom',
};

// ------------------------------------------------------------------ genel yardımcılar
String turkishLower(String t) =>
    t.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase().replaceAll('̇', '');

String _turkceBuyuk(String c) => c == 'i' ? 'İ' : (c == 'ı' ? 'I' : c.toUpperCase());

bool _rakamlar(String s) => s.isNotEmpty && RegExp(r'^[0-9]+$').hasMatch(s);

/// Python'un kararlı sıralaması (sorted(..., key=..., reverse=True)): eşitlerde ilk sıra korunur.
List<T> _kararliTers<T>(List<T> l, int Function(T) anahtar) {
  final ix = List.generate(l.length, (i) => i);
  ix.sort((a, b) {
    final c = anahtar(l[b]).compareTo(anahtar(l[a]));
    return c != 0 ? c : a.compareTo(b);
  });
  return [for (final i in ix) l[i]];
}

// ------------------------------------------------------------------ dış işlevler
/// Modelin okuyacağı tam karakter dizisi (Python antalia_mini.text.to_model_text, foreign=False).
String modelMetni(String ham) => temizModelMetni(turkishLower(normalizeForCasedModel(nfc(ham))));

/// text/__init__.py clean_model_text
String temizModelMetni(String t) {
  const katla = {'’': "'", '‘': "'", '`': "'", '´': "'", '–': '-', '—': '-', '…': '.', ' ': ' ', '\t': ' ', '\n': ' '};
  final b = StringBuffer();
  for (final c in t.runes) {
    final s = String.fromCharCode(c);
    b.write(katla[s] ?? s);
  }
  t = b.toString();
  t = t.replaceAll(_disari, ' ');
  t = t.replaceAllMapped(_noktalamaOncesi, (m) => m[1]!);
  return t.replaceAll(_bosluk, ' ').trim();
}

final _disari = RegExp(r"[^abcçdefgğhıijklmnoöpqrsştuüvwxyzâîû .,?!'\-:;]", unicode: true);
final _noktalamaOncesi = RegExp(r'\s+([.,?!:;])', unicode: true);
final _bosluk = RegExp(r'\s+', unicode: true);

String normalizeOrthography(String text) {
  var n = nfkc(text);
  final b = StringBuffer();
  for (final c in n.runes) {
    final s = String.fromCharCode(c);
    const kesme = {'’': "'", '‘': "'", '`': "'", '´': "'"};
    if ('"“”„«»'.contains(s)) continue;
    b.write(kesme[s] ?? s);
  }
  n = b.toString().replaceAll("''", '');
  return n.replaceAll(_bosluk, ' ').trim();
}

String normalizeForCasedModel(String text) {
  final inAddresses = _adresTerimleri(text, _sozluk);
  text = _yabanciDuzelt(text, _sozluk);
  var n = normalizeForModel(text);
  if (inAddresses.isNotEmpty) n = _yabanciDuzelt(n, inAddresses);
  n = _sub(n, r'\b[A-ZÇĞİÖŞÜQWX]{2,}\b', (Match m) => turkishLower(m[0]!));
  return n.replaceAll('I', 'ı').replaceAll('İ', 'i');
}

String normalizeForModel(String text) {
  var n = normalizeOrthography(text.replaceAll('−', '-'));
  n = _bagiriyorsaKucult(n);
  n = _romaDegistir(n);
  n = _sub(n, r"'([A-ZÇĞİÖŞÜ]+)\b", (Match m) => "'${turkishLower(m[1]!)}");
  n = _sub(
      n,
      r'(?<!\bsokak )(?<!\bsokağı )(?<!\bcadde )(?<!\bcaddesi )(?<!\bbulvarı )(?<!\bmahallesi )(?<!\bapartmanı )'
      r'(?<=[^\W\d_] )no\b\.?:?(?=\s)',
      'numarası',
      bh: true);
  n = _sub(n, r'\bno\s*[:.]\s*(?=\d)', 'numara ', bh: true);
  n = _sub(n, r'\bD\s*:\s*(?=\d)', 'daire ');
  n = _sub(n, r'\bTel\s*:', 'telefon:');
  n = _sub(n, r'\bs\.\s*(?=\d)', 'sayfa ');
  n = _sub(n, r'\b[\w.+-]+@[\w-]+(?:\.[\w-]+)+\b', _adresDegistir);
  n = _sub(n, r'\b(?:https?://)?(?:www\.)?[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:com|net|org|gov|edu|info|io|ai|tr)\b(?:/[\w./-]*)?',
      _adresDegistir,
      bh: true);
  n = _simgeleriDegistir(n);
  n = _sub(n, r'\bTR(\d{2})((?:\s?\d{4}){5})\s?(\d{2})\b', _ibanDegistir);
  n = _sub(n, r'\b(?:[A-ZÇĞİÖŞÜ]\.){2,}',
      (Match m) => [for (final c in m[0]!.split('')) if (c != '.') _kisaltmaHarfleri[c]!].join());
  n = _sub(n, r'\bpH\b', 'pe ha');
  n = _sub(n, r'\bH2O\b', 'haş iki o');
  n = _sub(n, r'\bH\.\s*pylori\b', 'ha pilori', bh: true);
  n = _sub(n, r'\bX-?ray\b', 'iksrey', bh: true);
  n = _sub(n, r'\b(hane(?:si|leri)?)\s+(\d{2,6})\b', (Match m) => '${m[1]} ${_rakamDizisi(m[2]!)}');
  n = _sub(n, r'\bHbA1c\b', 'ha be a bir ce');
  n = _sub(n, r'\b(AB|A|B|0)\s?Rh\s?\(?([+-])\)?', _kanGrubu);
  n = _sub(n, r'\b(\d{2,3})/(\d{2,3})\s*mmHg\b',
      (Match m) => '${_yonelme(sayiyiYaziya(int.parse(m[1]!)))} ${sayiyiYaziya(int.parse(m[2]!))} milimetre cıva');
  n = _sub(n, r'(\bgünde\s+)?\b(\d+)\s?[xX×]\s?(\d+)\b', _kereDegistir);
  n = _sub(n, r'(?<![\d.,])(\d+(?:,\d+)?)\s?km/(?:sa|s|h)\b', (Match m) => 'saatte ${_sayisal(m[1]!)} kilometre');
  n = _sub(n, r'(?<![\d.,])(\d+(?:,\d+)?)\s?(mg|mcg|g|ml)/kg\b',
      (Match m) => 'kilogram başına ${_sayisal(m[1]!)} ${_dozBirimleri[m[2]]}');
  n = _sub(n, r'(?<=\d) ?(km|cm|m)([23])(?!\w)',
      (Match m) => ' ${_alanBirimleri[m[1]]}${m[2] == '2' ? 'kare' : 'küp'}');
  n = _sub(n, r'(?<=\d) ?(' + _sayiBirimleri.keys.map(RegExp.escape).join('|') + r')(?![\w/])',
      (Match m) => ' ${_sayiBirimleri[m[1]]}');
  n = _sub(n, r"(?<=\d) L\b(?![/'’])(?!\s*\d)", ' litre');
  n = _sub(n, r'\b(' + _gunler.keys.join('|') + r')\b\.?(?=\s*(?:[-–,/]|\d|$))', (Match m) => _gunler[m[1]]!);
  n = _sub(
      n,
      r'\b(pazartesi|salı|çarşamba|perşembe|cuma|cumartesi|pazar)\s*[-–]\s*'
      r'(pazartesi|salı|çarşamba|perşembe|cuma|cumartesi|pazar)\b',
      (Match m) => '${m[1]} ile ${m[2]}',
      bh: true);
  n = _sub(n, r'([₺$€£])\s*((?:\d{1,3}(?:\.\d{3})+)|\d+)(?:[,.](\d{1,2}))?',
      (Match m) => _paraYazi(m[1]!, m[2]!, m[3]));
  n = _sub(n, r'(?<![\d.,])((?:\d{1,3}(?:\.\d{3})+)|\d+)(?:,(\d{1,2}))?\s?(?:([₺$€£])|(TL|USD|EUR|GBP)\b)',
      (Match m) => _paraYazi(m[3] ?? _paraKodlari[m[4]]!, m[1]!, m[2]));
  n = _sub(
      n,
      r'(?<=\d)[A-ZÇĞİÖŞÜQWX]{1,6}(?=\d|\b)|\b[A-ZÇĞİÖŞÜQWX]{1,6}(?=\d)|(?<=\d )[A-ZÇĞİÖŞÜQWX]{2,6}(?= \d)',
      (Match m) => _buyukSozluk.containsKey(m[0]) || _okunabilir(m[0]!)
          ? m[0]!
          : ' ${[for (final c in m[0]!.split('')) _kisaltmaHarfleri[c]!].join(' ')} ');
  n = _sub(n, r'(?<=[^\W\d_])(?=\d)', ' ');
  n = _sub(n, r'(?<=\d)(?=[^\W\d_])', ' ');
  n = _sub(n, r'(?<=[^\W\d_])-(?=\d)', ' ');
  n = _sub(n, r'\b([A-ZÇĞİÖŞÜQWX])(?= \d)|(?<=\d )([A-ZÇĞİÖŞÜQWX])\b', (Match m) => _harfAdlari[m[1] ?? m[2]]!);
  n = _sub(n, r'\b(\d{1,2})[./-](\d{1,2})[./-](\d{4})\b', (Match m) => _tarihParca(m[1]!, m[2]!, m[3]!, m[0]));
  n = _sub(n, r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b', (Match m) => _tarihParca(m[3]!, m[2]!, m[1]!, null));
  n = _sub(n, r'%\s*(\d+(?:[,.]\d+)?)', (Match m) => 'yüzde ${_sayisal(m[1]!)}');
  n = _sub(n, r'(?<![\d.,])(\d+(?:,\d+)?)\s?%', (Match m) => 'yüzde ${_sayisal(m[1]!)}');
  n = _sub(n, r'(?<!\d)(\+90[\s-]?)?(0?)\(?(\d{3})\)?[\s-]?(\d{3})[\s-]?(\d{2})[\s-]?(\d{2})(?!\d)', _telefon);
  n = _sub(n, r'(?<![\d\-–])(\d[\d.:,]*)\s*[-–]\s*(\d[\d.:,]*)(?![\d\-–])', _aralik);
  n = _sub(n, r'(?<![\w.,:)\]])-(?=\d)', 'eksi ');
  n = _sub(n, r'\b(\d{1,2}):([0-5]\d):([0-5]\d)\b', _sure);
  n = _sub(n, r'\b([01]?\d|2[0-3])[:.]([0-5]\d)\b', _saat);
  n = _sub(n, r'\b(\d{1,2})/(\d{1,2})\b', _bolumCifti);
  n = _sub(n, r'\b(\d+)/(\d+)\b', (Match m) => '${m[1]} bölü ${m[2]}');
  n = _sub(n, r'\b\d{1,3}(?:\.\d{3})+(?:,\d+)?\b', (Match m) => _sayisal(m[0]!));
  n = _sub(n, r'\b(\d+)[,.](\d+)\b', (Match m) => _ondalik(m[0]!));
  n = _sub(n, r"\b(\d+)'?(?:inci|ıncı|üncü|uncu|nci|ncı|ncü|ncu)\b", (Match m) => _siraYazi(int.parse(m[1]!)));
  n = _sub(n, r'\b(\d+)\.(?=[a-zçğıöşü])', (Match m) => _siraYazi(int.parse(m[1]!)));
  n = _sub(n, r'\b([1-9]\d*)\.(?=\s+(?:[a-zçğıöşü]|(?:' + _siraBaslari + r')\b))',
      (Match m) => _siraYazi(int.parse(m[1]!)));
  n = _sub(n, r'\b\d{5,}\b', (Match m) => _rakamDizisi(m[0]!));
  n = _sub(n, r'\b0\d+\b', (Match m) => _rakamGrubu(m[0]!));
  n = _sub(n, r'\b\d+\b', (Match m) => sayiyiYaziya(int.parse(m[0]!)));
  n = _sub(n, r"\bno\.'?s[ıu]\b", 'numarası', bh: true);
  n = _sub(n, r'(?<=\w)/(sn|sa|dk)\b', (Match m) => ' bölü ${_birimBasina[m[1]!.toLowerCase()]}', bh: true);
  n = _sub(n, r'\b(mg|kg|g|km|m|cm|ml)/(kg|g|m|l|lt|ml|saat|gün)\b', (Match m) => '${m[1]} bölü ${m[2]}');
  n = _sub(n, r'\bSn\.\s*(?=[A-ZÇĞİÖŞÜ])', 'sayın ');
  for (final k in _kararliTers(_kisaltmalar.keys.toList(), (s) => s.length)) {
    final acilim = _kisaltmalar[k]!;
    final kacis = RegExp.escape(k);
    String kalip;
    if (k.endsWith('.')) {
      n = _sub(n, '(?<!\\w)$kacis\\s*(?=\\w)', '$acilim ', bh: true);
      if (_kelimedenOnce.contains(k)) continue;
      kalip = '(?<!\\w)$kacis';
    } else {
      kalip = '(?<!\\w)$kacis(?!\\w)';
    }
    n = _sub(n, kalip, acilim, bh: true);
  }
  n = _sub(n, r'\b[A-ZÇĞİÖŞÜQWX]{2,6}\b', (Match m) => _kisaltmaOku(m[0]!));
  n = _sub(n, r"(?<![\w.'-])([A-ZÇĞİÖŞÜQWX])(\.(?=\s+[a-zçğıöşü]))?(?![\w-])", _tekHarf);
  n = _sub(n, _kokEkKalibi, _ekEkle);
  n = _sub(n, r'\s+/\s+', ', ');
  n = _sub(n, r'(?<=[^\W\d_])/(?=[^\W\d_])', ' ');
  n = _sub(n, r'\s+([,.;:!?])', (Match m) => m[1]!);
  n = _sub(n, r'^[\s,]+|(?<=[,.;:!?])\s*,', '');
  return n.replaceAll(_bosluk, ' ').trim();
}

// ------------------------------------------------------------------ sayılar
String sayiyiYaziya(int sayi) {
  if (sayi < 0) return 'eksi ${sayiyiYaziya(-sayi)}';
  if (sayi < 10) return _birler[sayi];
  if (sayi < 100) {
    final o = sayi ~/ 10, b = sayi % 10;
    return b == 0 ? _onlar[o] : '${_onlar[o]} ${_birler[b]}';
  }
  if (sayi < 1000) {
    final y = sayi ~/ 100, k = sayi % 100;
    final on = y == 1 ? 'yüz' : '${_birler[y]} yüz';
    return k == 0 ? on : '$on ${sayiyiYaziya(k)}';
  }
  const olcek = [(1000000000000, 'trilyon'), (1000000000, 'milyar'), (1000000, 'milyon'), (1000, 'bin')];
  for (final (o, ad) in olcek) {
    if (sayi >= o) {
      final adet = sayi ~/ o, k = sayi % o;
      final on = (o == 1000 && adet == 1) ? ad : '${sayiyiYaziya(adet)} $ad';
      return k == 0 ? on : '$on ${sayiyiYaziya(k)}';
    }
  }
  throw ArgumentError('sayı çok büyük: $sayi');
}

String _tarihParca(String gun, String ay, String yil, String? asil) {
  final g = int.parse(gun), a = int.parse(ay), y = int.parse(yil);
  if (g < 1 || g > 31 || !_aylar.containsKey(a)) return asil ?? '$yil-$ay-$gun';
  return '${sayiyiYaziya(g)} ${_aylar[a]} ${sayiyiYaziya(y)}';
}

String _simgeleriDegistir(String t) {
  t = _sub(t, r'(?<=\d)\s?°\s?C?(?![^\W\d_])', ' derece');
  t = _sub(t, r'(?<=\d)\s?\+\s?(?=\d)|(?<=\s)\+(?=\s)', ' artı ');
  t = _sub(t, r'(?<=[\d\s])=(?=[\d\s])', ' eşittir ');
  t = _sub(t, r'(?<![\w&])#(?=[^\W\d_])', 'heşteg ');
  t = _sub(t, r'\*+|_{2,}', '');
  final b = StringBuffer();
  for (final c in t.runes) {
    final s = String.fromCharCode(c);
    b.write(_simgeler[s] ?? s);
  }
  t = b.toString().replaceAll(RegExp(r'[\p{So}\p{Cs}\p{Co}]', unicode: true), '');
  return t.replaceAll('️', '').replaceAll('‍', '');
}

String _ibanDegistir(Match m) {
  final gruplar = m[2]!.contains(' ')
      ? [m[1]!, ...m[2]!.split(' ').where((x) => x.isNotEmpty), m[3]!]
      : [m[1]!, m[2]!, m[3]!];
  return 'te re, ${gruplar.map(_rakamDizisi).join(', ')}';
}

String _kanGrubu(Match m) {
  final g = m[1] == '0' ? 'sıfır' : [for (final c in m[1]!.split('')) _kisaltmaHarfleri[c]!].join();
  return '$g eraj ${m[2] == '+' ? 'pozitif' : 'negatif'}';
}

String _aralik(Match m) {
  final bas = m[1]!, son = m[2]!;
  if (RegExp(r'^\d{4}$').hasMatch(bas) &&
      RegExp(r'^\d{2}$').hasMatch(son) &&
      int.parse(son) == (int.parse(bas) + 1) % 100) {
    return '$bas ${int.parse(son)}';
  }
  if (_rakamlar(bas) && _rakamlar(son) && int.parse(bas) > int.parse(son)) return '$bas $son';
  return '$bas ile $son';
}

String _tekHarf(Match m) {
  final harf = m[0]![0];
  final metin = m.input, bas = m.start, son = m.end;
  final sonraki = son < metin.length ? metin[son] : '';
  if ('OI'.contains(harf) || ('AE'.contains(harf) && const {',', '!', '?'}.contains(sonraki))) return m[0]!;
  final basHarf = m[2] != null || sonraki == '.';
  final vitamin = _r(r'vitamin\w*\s+(?:\w+\s+ve\s+)?$', bh: true).hasMatch(metin.substring(0, bas)) ||
      _r(r'^\s+vitamin', bh: true).hasMatch(metin.substring(son));
  return ((basHarf || vitamin) ? _kisaltmaHarfleri : _harfAdlari)[harf]!;
}

String _kereDegistir(Match m) {
  final gunluk = m[1], bir = sayiyiYaziya(int.parse(m[2]!)), iki = sayiyiYaziya(int.parse(m[3]!));
  if (gunluk != null || _r('^\\s*(?:$_dozKelimeleri)', bh: true).hasMatch(m.input.substring(m.end))) {
    return '${_bas(gunluk)}$bir defa $iki';
  }
  return '${_yonelme(bir)} $iki';
}

String _sonSesli(String s) {
  for (var i = s.length - 1; i >= 0; i--) {
    if (_sesli(s[i])) return s[i];
  }
  return 'e';
}

String _yonelme(String k) {
  if (k.endsWith('dört')) return '${k.substring(0, k.length - 1)}de';
  final s = 'aıou'.contains(_sonSesli(k)) ? 'a' : 'e';
  return '$k${_sesli(k[k.length - 1]) ? 'y' : ''}$s';
}

String _paraYazi(String simge, String tam, String? kesir) {
  final (birim, alt) = switch (simge) {
    '₺' => ('lira', 'kuruş'),
    r'$' => ('dolar', 'sent'),
    '€' => ('avro', 'sent'),
    _ => ('sterlin', 'peni'),
  };
  var d = '${sayiyiYaziya(int.parse(tam.replaceAll('.', '')))} $birim';
  if (kesir != null && kesir.isNotEmpty && int.parse(kesir) != 0) {
    d += ' ${sayiyiYaziya(int.parse(kesir.padRight(2, '0')))} $alt';
  }
  return d;
}

String _telefon(Match m) {
  final ulke = m[1], trunk = m[2]!;
  final gruplar = [m[3]!, m[4]!, m[5]!, m[6]!];
  final s = <String>[if (ulke != null) 'artı doksan'];
  s.add(trunk.isNotEmpty ? 'sıfır ${_rakamGrubu(gruplar[0])}' : _rakamGrubu(gruplar[0]));
  s.addAll(gruplar.skip(1).map(_rakamGrubu));
  return s.join(', ');
}

String _rakamGrubu(String v) {
  var i = 0;
  while (i < v.length && v[i] == '0') {
    i++;
  }
  final kalan = v.substring(i);
  final sifirlar = List.filled(i, 'sıfır');
  return (kalan.isNotEmpty ? [...sifirlar, sayiyiYaziya(int.parse(kalan))] : sifirlar).join(' ');
}

String _bolumCifti(Match m) {
  final pay = int.parse(m[1]!), payda = int.parse(m[2]!);
  if (0 < pay && pay < payda && payda <= 10) return '${_bulunma(sayiyiYaziya(payda))} ${sayiyiYaziya(pay)}';
  if ({pay, payda}.length == 2 && {pay, payda}.containsAll([7, 24])) {
    return '${sayiyiYaziya(pay)} ${sayiyiYaziya(payda)}';
  }
  return '${sayiyiYaziya(pay)} bölü ${sayiyiYaziya(payda)}';
}

String _bulunma(String k) {
  final s = 'aıou'.contains(_sonSesli(k)) ? 'a' : 'e';
  final u = 'çfhkpsşt'.contains(k[k.length - 1]) ? 't' : 'd';
  return '$k$u$s';
}

String _adresDegistir(Match m) {
  var adres = m[0]!.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
  while (adres.endsWith('/')) {
    adres = adres.substring(0, adres.length - 1);
  }
  final s = <String>[];
  for (final p in _bolAyiraclarla(adres, RegExp(r'([.@/_-])'))) {
    if (const {'.', '@', '/', '_', '-'}.contains(p)) {
      s.add(const {'.': 'nokta', '@': 'et', '/': 'bölü', '_': 'alt tire', '-': 'tire'}[p]!);
    } else if (p.isNotEmpty) {
      final k = p.toLowerCase();
      if (_adresKelimeleri.containsKey(k)) {
        s.add(_adresKelimeleri[k]!);
      } else if (k.length <= 2 && RegExp(r'^\p{L}+$', unicode: true).hasMatch(k)) {
        s.add([for (final c in turkishLower(k).split('')) _harfAdlari[_turkceBuyuk(c)] ?? c].join(' '));
      } else {
        s.add(p);
      }
    }
  }
  return s.join(' ');
}

/// Python re.split(r"(ayraç)", s): parçalar ve ayraçlar sırayla.
List<String> _bolAyiraclarla(String s, RegExp r) {
  final out = <String>[];
  var son = 0;
  for (final m in r.allMatches(s)) {
    out.add(s.substring(son, m.start));
    out.add(m[0]!);
    son = m.end;
  }
  out.add(s.substring(son));
  return out;
}

String _sure(Match m) {
  final s = int.parse(m[1]!), d = int.parse(m[2]!), sn = int.parse(m[3]!);
  final p = [
    for (final (v, b) in [(s, 'saat'), (d, 'dakika')])
      if (v != 0) '${sayiyiYaziya(v)} $b'
  ];
  if (sn != 0 || p.isEmpty) p.add('${sayiyiYaziya(sn)} saniye');
  return p.join(' ');
}

String _ekEkle(Match m) {
  var kok = m[1]!, ek = m[2]!;
  if (!_sesli(kok[kok.length - 1]) && ek.length > 1 && 'yns'.contains(ek[0]) && _sesli(ek[1])) ek = ek.substring(1);
  if (_sesli(ek[0])) kok = kok.replaceFirst(RegExp(r'buçuk$'), 'buçuğ').replaceFirst(RegExp(r'dört$'), 'dörd');
  var sesli = _sonSesli(kok);
  final out = StringBuffer();
  for (var i = 0; i < ek.length; i++) {
    var c = ek[i];
    if ('ae'.contains(c)) {
      c = 'aıou'.contains(sesli) ? 'a' : 'e';
    } else if ('ıiuü'.contains(c)) {
      final kalin = 'aıou'.contains(sesli), yuvarlak = 'ouöü'.contains(sesli);
      c = kalin ? (yuvarlak ? 'u' : 'ı') : (yuvarlak ? 'ü' : 'i');
    } else if (i == 0 && 'dt'.contains(c)) {
      c = 'çfhkpsşt'.contains(kok[kok.length - 1]) ? 't' : 'd';
    }
    if (_sesli(c)) sesli = c;
    out.write(c);
  }
  return '$kok$out';
}

String _saat(Match m) {
  final s = m[1]!, d = m[2]!;
  final sy = sayiyiYaziya(int.parse(s));
  if (int.parse(d) == 0) return sy;
  return '$sy ${d.startsWith('0') ? _rakamDizisi(d) : sayiyiYaziya(int.parse(d))}';
}

String _sayisal(String v) {
  if (RegExp(r'^\d{1,3}(?:\.\d{3})+(?:,\d+)?$').hasMatch(v)) {
    final t = v.replaceAll('.', '');
    final i = t.indexOf(',');
    final tam = i < 0 ? t : t.substring(0, i), kesir = i < 0 ? '' : t.substring(i + 1);
    return kesir.isNotEmpty ? _ondalik('$tam,$kesir') : sayiyiYaziya(int.parse(tam));
  }
  return RegExp(r'[,.]').hasMatch(v) ? _ondalik(v) : sayiyiYaziya(int.parse(v));
}

String _ondalik(String v) {
  final i = v.indexOf(RegExp(r'[,.]'));
  final tam = v.substring(0, i), kesir = v.substring(i + 1);
  final ty = sayiyiYaziya(int.parse(tam));
  if (kesir == '5' && int.parse(tam) != 0) return '$ty buçuk';
  return '$ty virgül ${kesir.length <= 2 ? _rakamGrubu(kesir) : _rakamDizisi(kesir)}';
}

String _rakamDizisi(String v) => [for (final c in v.split('')) _birler[int.parse(c)]].join(' ');

String _siraYazi(int sayi) {
  final k = sayiyiYaziya(sayi).split(' ');
  k[k.length - 1] = _siraIstisna[k.last] ?? '${k.last}inci';
  return k.join(' ');
}

int _romaSayi(String r) {
  var t = 0;
  for (var i = 0; i < r.length; i++) {
    final v = _romaDeger[r[i]]!;
    t += (i + 1 < r.length && _romaDeger[r[i + 1]]! > v) ? -v : v;
  }
  return t;
}

String _romaDegistir(String t) {
  t = _sub(t, '\\b($_roma|I(?=\\.\\s+Dünya))\\.\\s+(?=[A-ZÇĞİÖŞÜ])', (Match m) => '${_siraYazi(_romaSayi(m[1]!))} ');
  return _sub(t, '\\b([A-ZÇĞİÖŞÜ][^\\W\\d_]*\\s+)($_roma)\\b(?![.\'’]?[^\\W\\d_])',
      (Match m) => '${m[1]}${sayiyiYaziya(_romaSayi(m[2]!))}');
}

String _bagiriyorsaKucult(String t) {
  final kelimeler = [for (final m in _r(r'\b[^\W\d_]{2,}\b').allMatches(t)) m[0]!];
  final buyuk = [for (final k in kelimeler) if (_r(r'^[A-ZÇĞİÖŞÜQWX]{2,}$').hasMatch(k)) k];
  final okunan = buyuk.where(_okunabilir).length;
  return (okunan >= 3 && buyuk.length >= 0.7 * kelimeler.length) ? turkishLower(t) : t;
}

String _kisaltmaOku(String k) {
  if (_buyukSozluk.containsKey(k)) return _buyukSozluk[k]!;
  if (_okunabilir(k)) return k;
  return [for (final c in k.split('')) _kisaltmaHarfleri[c]!].join();
}

bool _okunabilir(String k) {
  if (k.length < 4) return false;
  final s = k.split('').where(_sesli).length;
  return s / k.length >= 0.3 && !RegExp(r'[^AEIİOÖUÜ]{3}').hasMatch(k);
}

// ------------------------------------------------------------------ foreign.py: sözlük (auto=False)
final _korunan = RegExp(
    _cevir(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+'
        r'|(?:https?://|www\.)\S+'
        r'|\b[\w-]+(?:\.[\w-]+)*\.(?:com|net|org|ai|io|co|app|dev|gov|edu|tr|me|info)(?:\.[a-z]{2})?\b',
        bh: true),
    unicode: true,
    caseSensitive: false);

Map<String, String> _adresTerimleri(String text, Map<String, String> sozluk) {
  final parcalar = [for (final m in _korunan.allMatches(text)) m[0]!];
  if (parcalar.isEmpty) return {};
  return {
    for (final e in sozluk.entries)
      if (parcalar.any((p) => _r('(?<![^\\W_])${RegExp.escape(e.key)}(?![^\\W_])', bh: true).hasMatch(p)))
        e.key: e.value
  };
}

String _yabanciDuzelt(String text, Map<String, String> sozluk) {
  final out = StringBuffer();
  var son = 0;
  for (final m in _korunan.allMatches(text)) {
    out.write(_sozlukParca(text.substring(son, m.start), sozluk));
    final p = m[0]!;
    out.write(p.contains('@') ? p.toLowerCase() : p);
    son = m.end;
  }
  out.write(_sozlukParca(text.substring(son), sozluk));
  return out.toString();
}

String _anahtar(String t) => t.replaceAll('İ', 'i').replaceAll('I', 'i').replaceAll('ı', 'i').toLowerCase();

final _sozlukKalibi = Map<Map<String, String>, (RegExp, Map<String, String>)>.identity();

String _sozlukParca(String text, Map<String, String> sozluk) {
  if (sozluk.isEmpty) return text;
  final (r, kucuk) = _sozlukKalibi.putIfAbsent(sozluk, () {
    final terimler = _kararliTers(sozluk.keys.toList(), (s) => s.length);
    return (
      _r("(?<!\\w)(${terimler.map(RegExp.escape).join('|')})(?=['’]|[^\\w]|\$)", bh: true),
      {for (final t in terimler) _anahtar(t): sozluk[t]!},
    );
  });
  final out = StringBuffer();
  var son = 0;
  for (final m in r.allMatches(text)) {
    out.write(text.substring(son, m.start));
    final terim = m[1]!;
    final soy = kucuk[_anahtar(terim)];
    if (soy == null) {
      out.write(terim);
    } else {
      out.write(_anahtar(soy) == _anahtar(terim) ? terim : soy);
    }
    son = m.end;
  }
  out.write(text.substring(son));
  return out.toString();
}
