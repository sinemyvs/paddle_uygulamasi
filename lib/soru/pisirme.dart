// Pişirme bilgisi: paketlerde çok farklı yazıldığı için düzenli alan çıkarılmaz, ilgili satırlar olduğu gibi okunur.
// Karelerden pişirme satırı en çok ve en net okunan tek kare seçilir (kareler karıştırılınca cümleler bozuluyordu).
import '../ocr/paddle_ocr.dart' show Satir;
import 'soru_cevap.dart' show katla;

final _pisirme = RegExp(r'pisir|kayna[tmy]|mikrodalga|\bfirin|hazirlanis|\bdakika|\bdk\b');
final _degil = RegExp(r'hazirlanmis|pisirilmis|firinlanmis'); // ürün tanımı, tarif değil
final _is = RegExp(r'pisir|kayna[tm]|mikrodalga|\bfirin');

/// Karedeki pişirme satırları ve puanı; yoksa ('', 0).
(String, double) pisirmeBul(List<Satir> satirlar) {
  final uyan = <int>[];
  for (var i = 0; i < satirlar.length; i++) {
    final k = katla(satirlar[i].metin);
    if (satirlar[i].guven >= 0.8 && _pisirme.hasMatch(k) && !_degil.hasMatch(k)) uyan.add(i);
  }
  final metinler = [for (final i in uyan) katla(satirlar[i].metin)];
  if (uyan.length < 2 || !metinler.any(_is.hasMatch)) return ('', 0);
  final alinan = <String>[];
  var puan = 0.0;
  for (var j = 0; j < uyan.length; j++) {
    // Aradaki en çok iki satır tarifin devamıdır.
    final bas = j > 0 && uyan[j] - uyan[j - 1] <= 3 ? uyan[j - 1] + 1 : uyan[j];
    for (var i = bas; i <= uyan[j]; i++) {
      final m = satirlar[i].metin.trim();
      if (m.length >= 6 && satirlar[i].guven >= 0.8) alinan.add(m);
    }
    puan += satirlar[uyan[j]].guven;
  }
  return (alinan.join(' '), puan);
}

class PisirmeToplayici {
  String metin = '';
  double _puan = 0;

  void ekle(List<Satir> satirlar) {
    final (m, p) = pisirmeBul(satirlar);
    if (p > _puan) {
      metin = m;
      _puan = p;
    }
  }

  void sifirla() {
    metin = '';
    _puan = 0;
  }
}
