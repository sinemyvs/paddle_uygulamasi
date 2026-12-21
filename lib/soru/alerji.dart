// Alerji listesi: kullanıcının Ayarlar'da seçtiği alerjenler okunan üründe geçiyorsa uygulama sormadan uyarır.
// Seçenekler yönetmeliğin Ek-1 listesinden gelir (yonetmelik.dart), kendimiz yazmadık. Bulunamayan alerjen için
// hiçbir zaman "yok" ya da "güvenli" denmez: liste eksik okunmuş olabilir.
import '../ayarlar.dart';
import '../ses/ozet_cumlesi.dart';
import 'soru_cevap.dart';
import 'yonetmelik.dart';

/// Seçim anahtarı her zaman Ek-1'deki kelimedir (ör. "süt", "fındık"; grubun hepsi için ilk kelime: "gluten").
class AlerjiSecenegi {
  final String anahtar, ad;
  const AlerjiSecenegi(this.anahtar, this.ad);
}

/// Ek-1'deki 14 grup.
List<AlerjiSecenegi> get alerjiGruplari => [for (final g in ek1Alerjenler) AlerjiSecenegi(g.kelimeler.first, g.ad)];

/// Türleri ayrı seçilebilen grup (gluten, sert kabuklu) -> türleri.
Map<AlerjenGrubu, List<String>> get alerjiTurleri => {
      for (final g in ek1Alerjenler)
        if (g.ayriTurler) g: g.kelimeler.skip(1).toList(),
    };

final Set<String> _gecerli = {for (final g in ek1Alerjenler) ...g.kelimeler};
bool gecerliAlerji(String s) => _gecerli.contains(s);

AlerjenGrubu _grup(String anahtar) => ek1Alerjenler.firstWhere((g) => g.kelimeler.contains(anahtar));
String alerjiAdi(String anahtar) => _grup(anahtar).kelimeler.first == anahtar ? _grup(anahtar).ad : anahtar;

/// Seçilen alerjen -> okunan üründe geçtiği yerler (malzeme ya da ürün adı).
Map<String, List<String>> alerjiBul(Map<String, (String, bool)> satir, Iterable<String> secilen) {
  final yerler = [...malzemeler(satir), (satir['urun_adi']?.$1 ?? '').trim()].where((s) => s.isNotEmpty);
  final sonuc = <String, List<String>>{};
  for (final s in secilen) {
    final g = _grup(s);
    final aranan = grupAranir(g, s) ? g.kelimeler : [s];
    final l = {
      for (final y in yerler)
        if (aranan.any((a) => icerir(y, a) && !_siz(y, a))) kucukse(y),
    };
    if (l.isNotEmpty) sonuc[s] = l.toList();
  }
  return sonuc;
}

/// "glutensiz", "sütsüz": kelime yalnız yokluk ekiyle geçiyor.
bool _siz(String yer, String kelime) {
  final kalan = katla(yer).replaceAll(' ', '').replaceAll(RegExp('${katla(kelime).replaceAll(' ', '')}s[iu]z'), ' ');
  return !icerir(kalan, kelime);
}

String _liste(List<String> l) => l.length == 1 ? l.first : '${l.sublist(0, l.length - 1).join(', ')} ve ${l.last}';

/// Bulunan alerjenler için uyarı; bulunmadıysa ''.
String alerjiUyarisi(Map<String, List<String>> bulunan) {
  if (bulunan.isEmpty) return '';
  final yer = {for (final l in bulunan.values) ...l}.toList();
  return 'Dikkat! Alerji listenizden ${_liste([for (final a in bulunan.keys) alerjiAdi(a)])} bulundu. '
      'Pakette yazan: ${yer.join(', ')}.';
}

/// Uyarı varsa o; yoksa ne kadarının denetlenebildiği (susmak "güvenli" sanılmasın). Liste boşsa ''.
String alerjiDurumu(Map<String, (String, bool)> satir, Iterable<String> secilen) {
  if (secilen.isEmpty) return '';
  final uyari = alerjiUyarisi(alerjiBul(satir, secilen));
  if (uyari.isNotEmpty) return uyari;
  final n = malzemeler(satir).length;
  return n == 0
      ? 'İçindekileri okuyamadım, alerji listenizi denetleyemedim.'
      : 'Okuduğum $n malzemede alerji listeniz geçmiyor. Eksik okumuş olabilirim, yalnız buna güvenmeyin.';
}

/// Sesli özet: önce alerji, sonra ürün.
String urunOzeti(Map<String, (String, bool)> satir) =>
    [alerjiDurumu(satir, Ayarlar.ornek.alerjiler), ozetCumlesi(satir)].where((s) => s.isNotEmpty).join(' ');
