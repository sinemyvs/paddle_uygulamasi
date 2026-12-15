// Kaydedilen ürün satırından sesli okunacak özet cümlesi.
// tts_dene/seslendir.py'deki cevap kalıbının aynısı (dinleme denemesinde kullanılan cümleler):
//   "Uno, 450 g. Fiyatı 101,50 TL. Son kullanma tarihi 22/12/2026. Yüz gramında 239 kilokalori var."
// Okunamayan alan söylenmez; son kullanma tarihi okunamadıysa bu açıkça söylenir.
import 'metin_duzelt.dart';

const _aylar = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim',
  'Kasım', 'Aralık'];

/// satir: UrunTablosu.satir() (alan -> (değer, kesin mi)).
String ozetCumlesi(Map<String, (String, bool)> satir) {
  String d(String alan) => (satir[alan]?.$1 ?? '').trim();
  final parca = <String>[];
  final marka = d('marka'), gramaj = d('gramaj');
  // Büyük harfli kısa kelimeler kısaltma gibi harf harf okunuyor ("SÜT" -> "se ü te"): küçültülür.
  final m = marka.length > 1 && marka == marka.toUpperCase() && marka != turkishLower(marka) ? turkishLower(marka) : marka;
  final g = _okunurGramaj(gramaj);
  if (m.isNotEmpty || g.isNotEmpty) parca.add('${[m, g].where((s) => s.isNotEmpty).join(', ')}.');
  if (d('fiyat').isNotEmpty) parca.add('Fiyatı ${d('fiyat')} TL.');
  final skt = d('skt');
  parca.add(skt.isNotEmpty ? 'Son kullanma tarihi ${_okunurTarih(skt)}.' : 'Son kullanma tarihini okuyamadım.');
  if (d('kalori').isNotEmpty) parca.add('Yüz gramında ${d('kalori').replaceAll('.', ',')} kilokalori var.');
  return parca.join(' ');
}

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
  return '${sayi.replaceAll('.', ',')} ${birim == 'l' ? 'L' : birim}';
}

/// "03/2027" -> "Mart 2027" ("sıfır üç bölü..." diye okunmasın); gün/ay/yıl olduğu gibi kalır.
String _okunurTarih(String t) {
  final p = t.split('/');
  final ay = p.length == 2 ? int.tryParse(p[0]) : null;
  return ay != null && ay >= 1 && ay <= 12 ? '${_aylar[ay - 1]} ${p[1]}' : t;
}
