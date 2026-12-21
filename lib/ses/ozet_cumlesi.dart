// Kaydedilen ürün satırından sesli okunacak cümleler.
//   ozetCumlesi    : marka, ürün adı, miktar, fiyat, son kullanma tarihi; okunamayanlar açıkça söylenir.
//   ayrintiCumlesi : içindekiler ve besin değerleri (istenince okunur; hepsini baştan okumak çok uzun).
// Değer hazırlığı tts_dene/seslendir.py'deki dinleme denemesiyle aynı.
import '../soru/soru_cevap.dart' show katla;
import '../urun_kayitlari.dart' show sktUyarisi;
import 'metin_duzelt.dart';

const _aylar = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim',
  'Kasım', 'Aralık'];

const _besinAdi = {
  'yag': 'yağ', 'doymus_yag': 'doymuş yağ', 'karbonhidrat': 'karbonhidrat', 'seker': 'şeker', 'lif': 'lif',
  'protein': 'protein', 'tuz': 'tuz',
};

/// satir: alan -> (değer, kesin mi), UrunTablosu.satir() ya da UrunKaydi.satir.
String ozetCumlesi(Map<String, (String, bool)> satir) {
  String d(String alan) => (satir[alan]?.$1 ?? '').trim();
  final parca = <String>[];
  final eksik = <String>[];
  final marka = _kucukse(d('marka')), g = _okunurGramaj(d('gramaj'));
  // Emin olunmayan ad söylenmez: market kaydında bunlar hep paketteki başka yazılardı ("KDV dahildir" gibi).
  // Çok uzun ya da tarih / parti numarası içeren yazı da ad değildir.
  final hamAd = d('urun_adi');
  final adOlur = (satir['urun_adi']?.$2 ?? false) && hamAd.split(RegExp(r'\s+')).length <= 8 && !RegExp(r'\d{4}').hasMatch(hamAd);
  final ad = adOlur ? _kucukse(hamAd) : '';
  final adda = marka.isNotEmpty && ' ${katla(ad)} '.contains(' ${katla(marka)} '); // marka iki kez söylenmesin
  final bas = [if (!adda) marka, ad, g].where((s) => s.isNotEmpty).join(', ');
  if (bas.isNotEmpty) parca.add('$bas.');
  if (ad.isEmpty) eksik.add('ürün adını');
  if (marka.isEmpty) eksik.add('markayı');
  if (g.isEmpty) eksik.add('miktarı');
  if (d('fiyat').isNotEmpty) {
    parca.add('Fiyatı ${d('fiyat')} TL.');
  } else {
    eksik.add('fiyatı');
  }
  if (d('skt').isNotEmpty) {
    parca.add('Son kullanma tarihi ${_okunurTarih(d('skt'))}.${sktUyarisi(d('skt'))}');
  } else {
    eksik.add('son kullanma tarihini');
  }
  if (eksik.isNotEmpty) parca.add('${_birlestir(eksik)} okuyamadım.'.replaceFirstMapped(RegExp('^.'), (m) => m[0]!.toUpperCase()));
  parca.add(_eminDegil(satir, const {
    'marka': 'marka', 'gramaj': 'miktar', 'fiyat': 'fiyat', 'skt': 'son kullanma tarihi',
  }));
  parca.remove('');
  return parca.join(' ');
}

/// Tek karede okunan (kesinleşmemiş) bilgiler sonda, adıyla söylenir: kullanıcı neyi yeniden okutacağını bilsin.
String _eminDegil(Map<String, (String, bool)> satir, Map<String, String> adlar) {
  final l = [
    for (final e in adlar.entries)
      if (satir[e.key] case (final v, false) when v.trim().isNotEmpty) e.value,
  ];
  return l.isEmpty ? '' : '${l.length == 1 ? 'Şundan' : 'Şunlardan'} emin değilim: ${_birlestir(l)}.';
}

/// Listenin tamamı varsa o; eski kayıtlarda yalnız ilk 5 malzeme var.
String icindekilerAlani(Map<String, (String, bool)> satir) =>
    (satir['icindekiler']?.$1 ?? '').trim().isEmpty ? 'icindekiler_ilk5' : 'icindekiler';

/// Okunan bütün malzemeler, sayısıyla (kullanıcı listenin kısa kesilip kesilmediğini anlayabilsin).
String icindekilerCumlesi(Map<String, (String, bool)> satir) {
  final l = [
    for (final m in (satir[icindekilerAlani(satir)]?.$1 ?? '').split(';'))
      if (m.trim().isNotEmpty) _kucukse(m.trim()),
  ];
  return l.isEmpty ? 'İçindekileri okuyamadım.' : 'İçindekiler, ${l.length} malzeme: ${l.join(', ')}.';
}

String ayrintiCumlesi(Map<String, (String, bool)> satir) {
  final parca = <String>[];
  final alan = icindekilerAlani(satir);
  parca.add(icindekilerCumlesi(satir));
  parca.add(besinCumlesi(satir));
  parca.add(_eminDegil(satir, {alan: 'içindekiler', 'kalori': 'kalori', ..._besinAdi}));
  parca.remove('');
  return parca.join(' ');
}

String besinCumlesi(Map<String, (String, bool)> satir) {
  String d(String alan) => (satir[alan]?.$1 ?? '').trim();
  final besin = [
    if (d('kalori').isNotEmpty) '${_virgul(d('kalori'))} kilokalori',
    for (final e in _besinAdi.entries)
      if (d(e.key).isNotEmpty) '${e.value} ${_okunurGramaj(d(e.key))}',
  ];
  return besin.isEmpty ? 'Besin değerlerini okuyamadım.' : 'Yüz gramında ${besin.join(', ')}.';
}

/// "markayı, fiyatı ve son kullanma tarihini"
String _birlestir(List<String> l) => l.length == 1 ? l.first : '${l.sublist(0, l.length - 1).join(', ')} ve ${l.last}';

/// Tamamı büyük harf kelimeler kısaltma gibi harf harf okunuyor ("SÜT" -> "se ü te"): küçültülür.
String _kucukse(String s) => s.length > 1 && s == s.toUpperCase() && s != turkishLower(s) ? turkishLower(s) : s;

String _virgul(String s) => s.replaceAll('.', ',');

/// "0.06 kg" -> "60 g" (uygulamanın birim kuralı), "1 l" -> "1 L" (küçük l harf olarak okunuyor), "1.5" -> "1,5".
String _okunurGramaj(String g) {
  final p = g.split(RegExp(r'\s+'));
  if (p.length != 2) return g;
  var deger = double.tryParse(p[0].replaceAll(',', '.'));
  var birim = p[1].toLowerCase();
  if (deger == null) return g;
  if (birim == 'cl') {
    deger = deger * 10;
    birim = 'ml';
  } else if ((birim == 'kg' || birim == 'l') && deger < 1) {
    deger = deger * 1000;
    birim = birim == 'kg' ? 'g' : 'ml';
  }
  final yuvarlak = (deger * 1000).round() / 1000;
  final sayi = yuvarlak == yuvarlak.roundToDouble() ? yuvarlak.toInt().toString() : yuvarlak.toString();
  return '${_virgul(sayi)} ${birim == 'l' ? 'L' : birim}';
}

/// "03/2027" -> "Mart 2027" ("sıfır üç bölü..." diye okunmasın); gün/ay/yıl olduğu gibi kalır.
String _okunurTarih(String t) {
  final p = t.split('/');
  final ay = p.length == 2 ? int.tryParse(p[0]) : null;
  return ay != null && ay >= 1 && ay <= 12 ? '${_aylar[ay - 1]} ${p[1]}' : t;
}

// Sesli soru cevapları da aynı okunuşu kullanır (soru/soru_cevap.dart).
String okunurGramaj(String g) => _okunurGramaj(g);
String okunurTarih(String t) => _okunurTarih(t);
String kucukse(String s) => _kucukse(s);
String virgullu(String s) => _virgul(s);
