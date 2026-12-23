// Sesli menü komutları: düğmelerin adları söylenince tanınır. Kısa sözlerdir; anlaşılmayan söz null döner.
// Tanıma denemesi: stt_dene/komutlar.py (yapay ses, 12 komut x 12 okuma, yarısı 10 dB gürültülü: 144/144).
import '../soru/soru_cevap.dart' show katla;
import 'arama.dart' show aramaSozu;

enum Komut { urunOku, urunlerim, yardim, ayarlar, anaSayfa, dinle, kaydet, soruSor, yanlis, yeniUrun, tekrar, eksik, isikAc, isikKapat, soyle, bul, aramaBitir, bilgiAc, bilgiKapat }

List<String> _kelimeler(String metin) => katla(metin).split(' ');

/// Giriş ekranında söylenen söz.
Komut? girisKomutu(String metin) {
  final k = _kelimeler(metin);
  bool bas(String s) => k.any((w) => w.startsWith(s));
  if (bas('yardim')) return Komut.yardim;
  if (bas('ayar')) return Komut.ayarlar;
  if (bas('urunler')) return Komut.urunlerim; // "ürünlerimi oku" da listeyi açar
  if (k.any((w) => const {'oku', 'okut', 'okuma', 'okumak', 'okutmak', 'kamera', 'kamerayi'}.contains(w))) {
    return Komut.urunOku;
  }
  return null;
}

/// Kamera ekranında söylenen söz. Uzun söz komut değil sorudur.
Komut? kameraKomutu(String metin) {
  final k = _kelimeler(metin);
  if (k.length > 4) return null;
  final soz = k.join(' ');
  bool bas(String s) => k.any((w) => w.startsWith(s));
  if (aramaSozu(metin) != null) return Komut.bul; // "süt bul", "ülker bisküvi ara"
  if (const {'dur', 'vazgec', 'iptal', 'bitir'}.contains(soz) || RegExp(r'^aramayi (bitir|birak|durdur|kes)').hasMatch(soz)) {
    return Komut.aramaBitir;
  }
  if (bas('yanlis')) return Komut.yanlis;
  if (RegExp(r'^(yeni|sonraki|siradaki|baska) urun').hasMatch(soz)) return Komut.yeniUrun;
  if (bas('kaydet')) return Komut.kaydet;
  if (RegExp(r'^(tekrar|tekrarla|tekrar (soyle|et|oku|dinle)\w*|bir daha (soyle|oku|dinle)\w*)$').hasMatch(soz)) {
    return Komut.tekrar;
  }
  if (bas('eksik')) return Komut.eksik;
  // "Bilgileri aç" ışıktan önce bakılır: iki kelimelik "… aç" aşağıda ışık sayılıyor.
  if (k.length <= 3 && bas('bilgi')) {
    if (k.any((w) => RegExp(r'^(kapat|gizle)').hasMatch(w))) return Komut.bilgiKapat;
    if (k.any((w) => RegExp(r'^(ac|goster)').hasMatch(w))) return Komut.bilgiAc;
  }
  // "Işığı aç" çoğu kez "üşü aç" diye tanınıyor (12 denemenin 9'u). Bu ekranda açılıp kapanan tek şey ışık
  // olduğundan iki kelimelik "… aç" / "… kapat" ışık sayılır.
  final kapat = k.any((w) => RegExp(r'^(kapat|sondur)').hasMatch(w));
  if (k.any((w) => RegExp(r'^(isi$|isi[kg]|fener)').hasMatch(w)) || (k.length == 2 && (k.last == 'ac' || k.last == 'kapat'))) {
    return kapat ? Komut.isikKapat : Komut.isikAc;
  }
  if (soz.startsWith('ana sayfa')) return Komut.anaSayfa;
  if (k.length <= 2 && bas('soru')) return Komut.soruSor;
  if (k.first == 'dinle' || soz == 'ozeti dinle') return Komut.dinle;
  return null;
}

/// "Fiyat yanlış": yanlış denen bilgi (YenidenOkuma.alanlari anahtarı); söylenmediyse null.
String? yanlisGrup(String metin) {
  const baslar = {
    'fiyat': 'fiyat', 'tarih': 'skt', 'miktar': 'gramaj', 'gram': 'gramaj', 'icindeki': 'icindekiler',
    'besin': 'besin', 'marka': 'urun', 'adi': 'urun', 'isim': 'urun', 'ismi': 'urun',
  };
  for (final w in _kelimeler(metin)) {
    for (final e in baslar.entries) {
      if (w.startsWith(e.key)) return e.value;
    }
  }
  return null;
}

/// Söylenen bölüm adına en çok uyan başlığın sırası; uyan yoksa ya da eşitlik varsa null.
int? baslikBul(String metin, List<String> basliklar) {
  final k = _kelimeler(metin);
  var enIyi = 0;
  int? sonuc;
  for (var i = 0; i < basliklar.length; i++) {
    final uyan = _kelimeler(basliklar[i]).where(k.contains).length;
    if (uyan > enIyi) {
      enIyi = uyan;
      sonuc = i;
    } else if (uyan == enIyi) {
      sonuc = null;
    }
  }
  return sonuc;
}
