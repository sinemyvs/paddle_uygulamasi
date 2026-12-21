// Sesli sorularda tanınan gıda kelimeleri. Liste kendimiz yazmadık: Türk Gıda Kodeksi Gıda Etiketleme ve
// Tüketiciyi Bilgilendirme Yönetmeliği (Resmî Gazete 26.01.2017, sayı 29960).
//   Ek-1  "Alerjiye veya intoleransa neden olan belirli madde veya ürünler" (14 grup): grup adları ve
//         yönetmelikte sayılan türler olduğu gibi. Ek-1'deki istisnalar (ör. buğday bazlı glukoz şurubu,
//         tam rafine soya yağı) şimdilik ayrılmıyor: soruya "var" demek, yanlışlıkla "yok" demekten güvenli.
//   Madde 35 Beslenme bildirimi: zorunlu öğeler (enerji, yağ, doymuş yağ, karbonhidrat, şekerler, protein,
//         tuz) ve uygulamanın okuduğu isteğe bağlı öğe (lif). Madde metni sitede bozuk göründü; öğe
//         adları o bozuk metinden çıkarıldı, yönetmeliğin düzgün bir kopyasıyla henüz karşılaştırılmadı.

/// Bir alerjen grubu. [ad] cevapta söylenen ad, [kelimeler] soruda ve içindekilerde aranan adlar.
class AlerjenGrubu {
  final int no; // Ek-1'deki sıra
  final String ad;
  final List<String> kelimeler;

  /// Kelimeler ayrı türler mi (buğday / arpa, fındık / ceviz)? Değilse aynı alerjenin adlarıdır ve biri
  /// sorulunca hepsi aranır: "laktoz var mı?" sorusunda "süt tozu" da bulunmalı.
  final bool ayriTurler;
  const AlerjenGrubu(this.no, this.ad, this.kelimeler, {this.ayriTurler = false});
}

// Ek-1'de "kaju fıstığı" yazar; pakette yalnız "kaju" da geçtiği için ilk kelimesi aranır.
const List<AlerjenGrubu> ek1Alerjenler = [
  AlerjenGrubu(1, 'gluten içeren tahıllar',
      ['gluten', 'buğday', 'kılçıksız buğday', 'kamut', 'çavdar', 'arpa', 'yulaf'],
      ayriTurler: true),
  AlerjenGrubu(2, 'kabuklular', ['kabuklular']),
  AlerjenGrubu(3, 'yumurta', ['yumurta']),
  AlerjenGrubu(4, 'balık', ['balık']),
  AlerjenGrubu(5, 'yerfıstığı', ['yerfıstığı', 'yer fıstığı']),
  AlerjenGrubu(6, 'soya fasulyesi', ['soya fasulyesi', 'soya']),
  AlerjenGrubu(7, 'süt', ['süt', 'laktoz', 'peynir altı suyu']), // peynir altı suyu: Ek-1 madde 7'nin istisna satırında geçer
  AlerjenGrubu(8, 'sert kabuklu meyveler', [
    'sert kabuklu meyve', 'badem', 'fındık', 'ceviz', 'kaju', 'pikan cevizi', 'brezilya fındığı',
    'antep fıstığı', 'macadamia fındığı', 'queensland fındığı',
  ], ayriTurler: true),
  AlerjenGrubu(9, 'kereviz', ['kereviz']),
  AlerjenGrubu(10, 'hardal', ['hardal']),
  AlerjenGrubu(11, 'susam', ['susam tohumu', 'susam']),
  AlerjenGrubu(12, 'kükürt dioksit ve sülfitler', ['kükürt dioksit', 'sülfit']),
  AlerjenGrubu(13, 'acı bakla', ['acı bakla']),
  AlerjenGrubu(14, 'yumuşakçalar', ['yumuşakçalar']),
];

/// Bütün grup mu aranacak? Grup adı sorulunca (ör. "gluten", grubun ilk kelimesi) ya da kelimeler aynı
/// alerjenin adlarıysa evet; ayrı bir tür sorulunca (ör. "fındık") yalnız o tür aranır.
bool grupAranir(AlerjenGrubu g, String kelime) => !g.ayriTurler || g.kelimeler.first == kelime;

/// Madde 35 beslenme bildirimi öğeleri -> uygulamadaki alan adı (alan_cikar.dart).
const Map<String, String> madde35Besinler = {
  'enerji': 'kalori',
  'kalori': 'kalori', // tabloda "enerji (kcal)" olarak geçer; halk dilindeki adı
  'doymuş yağ': 'doymus_yag',
  'yağ': 'yag',
  'karbonhidrat': 'karbonhidrat',
  'şeker': 'seker',
  'lif': 'lif',
  'protein': 'protein',
  'tuz': 'tuz',
};
