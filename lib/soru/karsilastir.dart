// İki kayıtlı ürünün karşılaştırılması. Yalnız ikisinde de okunan bilgiler karşılaştırılır; hangisinin "sağlıklı"
// olduğu söylenmez, yalnız sayılar ve hangisinin az olduğu söylenir.
import '../ses/ozet_cumlesi.dart';
import '../urun_kayitlari.dart';

const _alanlar = {
  'kalori': 'kalori', 'seker': 'şeker', 'yag': 'yağ', 'doymus_yag': 'doymuş yağ', 'tuz': 'tuz', 'protein': 'protein',
};

double? _sayi(String s) => double.tryParse(RegExp(r'\d+(?:[.,]\d+)?').stringMatch(s)?.replaceAll(',', '.') ?? '');

String urunAdi(UrunKaydi k) => kucukse(k.baslik.replaceAll(' · ', ', '));

String karsilastir(UrunKaydi a, UrunKaydi b) {
  final x = urunAdi(a), y = urunAdi(b);
  // Adları aynıysa hangisinden söz edildiği karışmasın.
  final (ad1, ad2) = x == y ? ('birinci', 'ikinci') : (x, y);
  final parca = <String>['Birinci ürün $x. İkinci ürün $y.'];
  final emin = <String>[];
  var var1 = false;
  void ekle(String alan, String ad, String Function(String) oku) {
    final v1 = a.deger[alan] ?? '', v2 = b.deger[alan] ?? '';
    final s1 = _sayi(v1), s2 = _sayi(v2);
    if (s1 == null || s2 == null) return;
    var1 = true;
    if (!a.kesinler.contains(alan) || !b.kesinler.contains(alan)) emin.add(ad);
    final bas = '${ad[0] == 'i' ? 'İ' : ad[0].toUpperCase()}${ad.substring(1)}';
    parca.add(s1 == s2
        ? '$bas ikisinde de ${oku(v1)}.'
        : '$bas: birincide ${oku(v1)}, ikincide ${oku(v2)}. Az olan ${s1 < s2 ? ad1 : ad2}.');
  }

  ekle('fiyat', 'fiyat', (v) => '$v TL');
  final fiyatVar = var1;
  var1 = false;
  final yer = parca.length;
  for (final e in _alanlar.entries) {
    ekle(e.key, e.value, e.key == 'kalori' ? (v) => virgullu(v) : okunurGramaj);
  }
  if (var1) parca.insert(yer, 'Yüz gramdaki değerler.');
  if (!var1 && !fiyatVar) {
    return '${parca.first} İkisinde de okunan ortak bir fiyat ya da besin değeri yok, karşılaştıramıyorum.';
  }
  if (!var1) parca.add('Besin değerleri ikisinde de okunmadığı için karşılaştıramadım.');
  if (emin.isNotEmpty) parca.add('Şunlardan emin değilim: ${emin.join(', ')}.');
  return parca.join(' ');
}
