// Sesli sorularda tanınan gıda kelimeleri. Liste kendimiz yazmadık: Türk Gıda Kodeksi Gıda Etiketleme ve
// Tüketiciyi Bilgilendirme Yönetmeliği (Resmî Gazete 26.01.2017, sayı 29960).
//   Ek-1  "Alerjiye veya intoleransa neden olan belirli madde veya ürünler" (14 grup): grup adları ve
//         yönetmelikte sayılan türler olduğu gibi. Ek-1'deki istisnalar (ör. buğday bazlı glukoz şurubu,
//         tam rafine soya yağı) şimdilik ayrılmıyor: soruya "var" demek, yanlışlıkla "yok" demekten güvenli.
//   Madde 35 Beslenme bildirimi: zorunlu öğeler (enerji, yağ, doymuş yağ, karbonhidrat, şekerler, protein,
//         tuz) ve uygulamanın okuduğu isteğe bağlı öğe (lif). Madde metni sitede bozuk göründü; öğe adları
//         yönetmeliğin beslenme bildirimi tablosundaki adlarla aynı.

/// Bir alerjen grubu. [ad] cevapta söylenen ad, [kelimeler] soruda ve içindekilerde aranan adlar.
class AlerjenGrubu {
  final int no; // Ek-1'deki sıra
  final String ad;
  final List<String> kelimeler;
  const AlerjenGrubu(this.no, this.ad, this.kelimeler);
}

const List<AlerjenGrubu> ek1Alerjenler = [
  AlerjenGrubu(1, 'gluten içeren tahıllar',
      ['gluten', 'buğday', 'kılçıksız buğday', 'kamut', 'çavdar', 'arpa', 'yulaf']),
  AlerjenGrubu(2, 'kabuklular', ['kabuklular']),
  AlerjenGrubu(3, 'yumurta', ['yumurta']),
  AlerjenGrubu(4, 'balık', ['balık']),
  AlerjenGrubu(5, 'yerfıstığı', ['yerfıstığı', 'yer fıstığı']),
  AlerjenGrubu(6, 'soya fasulyesi', ['soya fasulyesi', 'soya']),
  AlerjenGrubu(7, 'süt', ['süt', 'laktoz']),
  AlerjenGrubu(8, 'sert kabuklu meyveler', [
    'sert kabuklu meyve', 'badem', 'fındık', 'ceviz', 'kaju fıstığı', 'pikan cevizi', 'brezilya fındığı',
    'antep fıstığı', 'macadamia fındığı', 'queensland fındığı',
  ]),
  AlerjenGrubu(9, 'kereviz', ['kereviz']),
  AlerjenGrubu(10, 'hardal', ['hardal']),
  AlerjenGrubu(11, 'susam', ['susam tohumu', 'susam']),
  AlerjenGrubu(12, 'kükürt dioksit ve sülfitler', ['kükürt dioksit', 'sülfit']),
  AlerjenGrubu(13, 'acı bakla', ['acı bakla']),
  AlerjenGrubu(14, 'yumuşakçalar', ['yumuşakçalar']),
];

/// Grup adı sorulunca (ör. "gluten var mı") bütün grup aranır; tür sorulunca (ör. "fındık") yalnız o tür.
/// Grubun ilk kelimesi grup adıdır (Ek-1'de grubun başlığı).
bool grupAdiMi(AlerjenGrubu g, String kelime) => g.kelimeler.first == kelime;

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
