// Sesli soruyu kaydedilen ürünün satırından cevaplar (kural tabanlı, internet ve dil modeli yok).
//   1. Soruda yönetmelikteki bir alerjen ya da besin öğesi aranır (yonetmelik.dart): kök eşleşmesi
//      ("fındıklı", "fındığı", "glüten") ya da konuşma tanıma hatasına karşı küçük harf farkı ("sandık").
//      Harf farkıyla bulunduysa cevap "Fındık diye anladım." ile başlar: yanlış anlaşıldıysa kullanıcı duyar.
//   2. Yoksa soru türü kalıplardan bulunur: son kullanma tarihi, fiyat, miktar, marka, ad, içindekiler.
//   3. Okunamayan alan için "okuyamadım" denir; içindekilerde bulunmayan alerjen için kesin "yok" denmez;
//      tek karede okunan (kesinleşmemiş) değerin sonuna "Bundan emin değilim." eklenir.
import 'dart:math' as math;

import '../alan_cikar.dart' show trKucuk;
import '../ses/ozet_cumlesi.dart';
import '../urun_kayitlari.dart' show sktUyarisi;
import 'yonetmelik.dart';

class Cevap {
  final String tur; // alerjen, besin, skt, fiyat, gramaj, marka, urun_adi, icindekiler, pisirme, anlasilmadi
  final String metin; // sesli okunacak cevap
  final String? terim; // sorudan anlaşılan yönetmelik kelimesi (ör. "fındık")
  final bool tahmin; // terim harf farkıyla bulundu
  const Cevap(this.tur, this.metin, {this.terim, this.tahmin = false});
  @override
  String toString() => '$tur${terim == null ? '' : '($terim${tahmin ? '?' : ''})'}: $metin';
}

/// Karşılaştırma biçimi: Türkçe küçük harf, harfler sadeleşir ("glüten" = "gluten"), noktalama atılır.
String katla(String s) {
  const kaynak = 'çğıöşüâîû', hedef = 'cgiosuaiu';
  final b = StringBuffer();
  for (final c in trKucuk(s).split('')) {
    final i = kaynak.indexOf(c);
    b.write(i >= 0 ? hedef[i] : c);
  }
  return b.toString().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

int mesafe(String a, String b) {
  var onceki = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final simdi = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      simdi[j] = math.min(math.min(simdi[j - 1] + 1, onceki[j] + 1), onceki[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
    }
    onceki = simdi;
  }
  return onceki[b.length];
}

/// Soru kalıbı kelimeleri: bunlar hiçbir zaman harf farkıyla gıda adı sayılmaz ("kadar" ≠ "hardal").
const _kalip = {
  'ne', 'kadar', 'var', 'mi', 'mu', 'kac', 'bu', 'urun', 'urunde', 'urunun', 'icinde', 'iceriyor', 'icerir',
  'zaman', 'son', 'kullanma', 'tarihi', 'fiyati', 'gram', 'gramaj', 'marka', 'markasi', 'oku', 'oran', 'orani',
  'yuz', 'gramda', 'graminda', 'icindekiler', 'icindekileri', 'yok', 'mudur', 'midir', 'olan', 'tane',
  'lutfen', // "lütfen" ile "gluten" arasında yalnız 2 harf fark var
};

/// Sorudaki kelime [w] yönetmelik kelimesi [t] mi? 0: hayır, 1: kök eşleşmesi, 2: harf farkıyla (tahmin).
int _eslesir(String w, String t) {
  if (w.startsWith(t)) return 1;
  const sert = 'kcpt', yumusak = 'gcbd'; // ünsüz yumuşaması: fındık -> fındığı
  final i = sert.indexOf(t[t.length - 1]);
  if (i >= 0 && t.length > 2 && w.startsWith(t.substring(0, t.length - 1) + yumusak[i])) return 1;
  if (_kalip.contains(w) || t.length < 5 || w.length < 4) return 0;
  final sinir = t.length >= 6 ? 2 : 1;
  final bas = w.length > t.length ? w.substring(0, t.length) : w; // ekleri atarak da dene ("sandığı")
  return math.min(mesafe(w, t), mesafe(bas, t)) <= sinir ? 2 : 0;
}

class _Bulunan {
  final String terim; // yönetmelikteki yazımı
  final int bas, uzunluk; // sorudaki kelime aralığı
  final bool tahmin;
  final String sonEk; // ilk kelimeden sonra kalan ek ("siz" -> glutensiz)
  _Bulunan(this.terim, this.bas, this.uzunluk, this.tahmin, this.sonEk);
}

/// Sorudaki yönetmelik kelimeleri; çok kelimeli terim önce ("doymuş yağ" > "yağ").
List<_Bulunan> _terimleriBul(List<String> k, Iterable<String> terimler) {
  final sonuc = <_Bulunan>[];
  for (final terim in terimler) {
    final p = katla(terim).split(' ');
    for (var i = 0; i + p.length <= k.length; i++) {
      var tahmin = false, tamam = true;
      for (var j = 0; j < p.length && tamam; j++) {
        final e = _eslesir(k[i + j], p[j]);
        // Sonraki kelimeler kısaltılmış duyulabilir ("doymuş ya"): baştan en az 2 harf yeter.
        if (e == 0 && !(j > 0 && k[i + j].length >= 2 && p[j].startsWith(k[i + j]))) tamam = false;
        if (e == 2) tahmin = true;
      }
      if (!tamam) continue;
      final son = k[i + p.length - 1], tp = p.last;
      sonuc.add(_Bulunan(terim, i, p.length, tahmin, son.length > tp.length && son.startsWith(tp)
          ? son.substring(tp.length)
          : RegExp(r'(siz|suz)$').stringMatch(son) ?? '')); // "lütensiz": kök bozuk, ek sağlam
    }
  }
  sonuc.sort((a, b) => a.tahmin != b.tahmin
      ? (a.tahmin ? 1 : -1)
      : b.uzunluk != a.uzunluk
          ? b.uzunluk - a.uzunluk
          : b.terim.length - a.terim.length);
  return sonuc;
}

String _buyukBas(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// satir: alan -> (değer, kesin mi) (UrunKaydi.satir ya da UrunTablosu.satir()).
Cevap cevapla(String soru, Map<String, (String, bool)> satir) {
  String d(String alan) => (satir[alan]?.$1 ?? '').trim();
  String emin(String alan) => (satir[alan]?.$2 ?? false) ? '' : ' Bundan emin değilim.';
  final q = katla(soru);
  final k = q.isEmpty ? <String>[] : q.split(' ');
  if (k.isEmpty) return const Cevap('anlasilmadi', 'Sorunuzu duyamadım, lütfen tekrar sorun.');

  final istemek = k.any((w) => w.startsWith('icindekiler') || w.startsWith('malzeme') || w.startsWith('icerig')) ||
      q.contains('icinde ne var') ||
      q.contains('icinde neler');

  bool kelime(List<String> baslar) => k.any((w) => baslar.any(w.startsWith));

  // "Bu ne çeşit çorba?", "neli?", "sütlü mü bitter mi?": içinde gıda adı geçse de ürünün ne olduğu soruluyor.
  final varSorusu = k.any((w) => w == 'var' || w.startsWith('icer') || w.startsWith('icinde'));
  final kimlik = RegExp(r'\b(ne|hangi) (tur|cesit|aroma)|\bneli\b|\bhangi (urun|yiyecek|yemek)').hasMatch(q) ||
      (!varSorusu && k.where((w) => const {'mi', 'mu'}.contains(w)).length >= 2);

  // 1. Alerjen (Ek-1)
  final alerjenTerimleri = [for (final g in ek1Alerjenler) ...g.kelimeler];
  final alerjen = _terimleriBul(k, alerjenTerimleri);
  // 1b. Besin öğesi (Madde 35)
  final besin = _terimleriBul(k, madde35Besinler.keys);
  final ilkA = alerjen.firstOrNull, ilkB = besin.firstOrNull;
  // İkisi de varsa kesin eşleşen, o da eşitse uzun olan kazanır ("süt" alerjen; "şeker" besin).
  final alerjenSec = ilkA != null &&
      (ilkB == null || (ilkA.tahmin != ilkB.tahmin ? !ilkA.tahmin : ilkA.uzunluk >= ilkB.uzunluk));
  // "Bu süt kaç litre?", "sütün tarihi ne?" alerjen sorusu değil: alerjen için "var mı / içeriyor mu /
  // içinde" ya da "-siz / -li" eki gerekir.
  final varMi = varSorusu || (ilkA != null && const {'siz', 'suz', 'li', 'lu'}.contains(ilkA.sonEk));
  if (alerjenSec && varMi && !kimlik) return _alerjenCevabi(ilkA, satir);
  // "Alerjen var mı?", "kuruyemişe hassasiyeti olan yiyebilir mi?": tek madde yoksa listedekilerin hepsi.
  if (kelime(['alerj', 'hassas', 'intoleran'])) {
    return alerjenSec && !ilkA.tahmin ? _alerjenCevabi(ilkA, satir) : _butunAlerjenler(satir);
  }

  // 2. Alan kalıpları
  if (q.contains('son kullanma') || q.contains('ne zaman') || kelime(['tarih', 'skt', 'yenebilir', 'tuket', 'bozul', 'bayat'])) {
    final t = d('skt');
    return Cevap('skt', t.isEmpty ? 'Son kullanma tarihini okuyamadım.' : 'Son kullanma tarihi ${okunurTarih(t)}.${sktUyarisi(t)}${emin('skt')}');
  }
  if (!kimlik && kelime(['pisir', 'pisiyor', 'pisme', 'mikrodalga', 'firin', 'hazirla', 'kaynat'])) {
    final p = d('pisirme');
    return Cevap('pisirme', p.isEmpty
        ? 'Pişirme bilgisini okuyamadım. Paketin arkasında yazıyor olabilir.'
        : 'Pişirmeyle ilgili okuduğum: $p. Eksik ya da karışık okumuş olabilirim.');
  }
  if (!kimlik && kelime(['sodyum'])) {
    // Etikette sodyum değil tuz yazar (Madde 35).
    final v = d('tuz');
    return Cevap('besin', v.isEmpty
        ? 'Tuz miktarını okuyamadım.'
        : 'Etikette sodyum yerine tuz yazar. Yüz gramında tuz ${okunurGramaj(v)}.${emin('tuz')}', terim: 'tuz');
  }
  if (ilkB != null && !istemek && !kimlik && !k.contains('nerede')) return _besinCevabi(ilkB, d, emin);
  if (kelime(['fiyat', 'lira', 'para', 'ucret', 'kaca']) || k.contains('tl')) {
    final f = d('fiyat');
    return Cevap('fiyat', f.isEmpty ? 'Fiyatı okuyamadım.' : 'Fiyatı $f TL.${emin('fiyat')}');
  }
  if (istemek) {
    return Cevap('icindekiler', icindekilerCumlesi(satir));
  }
  if (kelime(['gram', 'kilo', 'litre', 'mililitre', 'agirl', 'net', 'boy'])) {
    final g = d('gramaj');
    return Cevap('gramaj', g.isEmpty ? 'Miktarını okuyamadım.' : 'Net miktarı ${okunurGramaj(g)}.${emin('gramaj')}');
  }
  if (!kimlik && kelime(['marka', 'firma', 'uret'])) {
    final m = d('marka');
    return Cevap('marka', m.isEmpty ? 'Markayı okuyamadım.' : 'Markası ${kucukse(m)}.');
  }
  if (kimlik || kelime(['adi', 'ismi']) || RegExp(r'\b(urun|bu) ne\b|\bne bu\b|\bne oldugu').hasMatch(q)) {
    final a = d('urun_adi'), m = d('marka');
    if (a.isEmpty && m.isEmpty) return const Cevap('urun_adi', 'Ürünün adını okuyamadım.');
    return Cevap('urun_adi', '${_buyukBas([kucukse(m), kucukse(a)].where((s) => s.isNotEmpty).join(' '))}.');
  }
  // Yalnız gıda adı söylendi ("fındık?"): alerjen sorusu say. Uzun cümlede sayma ("bu hangi süt?").
  if (ilkA != null && !ilkA.tahmin && k.length <= 2) return _alerjenCevabi(ilkA, satir);
  if (q.contains('ne kadar')) {
    return const Cevap('anlasilmadi',
        'Neyin ne kadar olduğunu anlayamadım. Örneğin fiyatı ne kadar ya da şeker ne kadar diye sorabilirsiniz.');
  }
  return const Cevap('anlasilmadi',
      'Sorunuzu anlayamadım. Son kullanma tarihini, fiyatı, miktarı, markayı, kaloriyi, içindekileri ya da '
      'fındık, süt, gluten gibi bir alerjeni sorabilirsiniz.');
}

List<String> malzemeler(Map<String, (String, bool)> satir) {
  var l = (satir['icindekiler']?.$1 ?? '').trim();
  if (l.isEmpty) l = (satir['icindekiler_ilk5']?.$1 ?? '').trim();
  return [for (final m in l.split(';')) if (m.trim().isNotEmpty) m.trim()];
}

/// Okunan malzemelerde Ek-1'den ne varsa hepsi.
Cevap _butunAlerjenler(Map<String, (String, bool)> satir) {
  final m = malzemeler(satir);
  if (m.isEmpty) return const Cevap('alerjen', 'İçindekiler listesini okuyamadım; alerjen olup olmadığını bilemiyorum.');
  final bulunan = <String>[
    for (final x in m)
      if (ek1Alerjenler.any((g) => g.kelimeler.any((a) => icerir(x, a)))) kucukse(x),
  ];
  const not = 'Ama listenin tamamını okumamış olabilirim, yalnız buna güvenmeyin.';
  return Cevap('alerjen', bulunan.isEmpty
      ? 'Okuduğum ${m.length} malzemede alerjen geçmiyor. $not'
      : 'Alerjen olabilecek malzemeler: ${bulunan.join(', ')}. $not');
}

/// Malzemede arama: boşluksuz karşılaştırma ("yer fıstığı" = "yerfıstığı") ve kök ("fındığı").
bool icerir(String malzeme, String kelime) {
  final mz = katla(malzeme).replaceAll(' ', ''), kz = katla(kelime).replaceAll(' ', '');
  if (mz.contains(kz)) return true;
  const sert = 'kcpt', yumusak = 'gcbd';
  final i = sert.indexOf(kz[kz.length - 1]);
  return i >= 0 && mz.contains(kz.substring(0, kz.length - 1) + yumusak[i]);
}

Cevap _alerjenCevabi(_Bulunan b, Map<String, (String, bool)> satir) {
  final grup = ek1Alerjenler.firstWhere((g) => g.kelimeler.contains(b.terim));
  final grupMu = grupAranir(grup, b.terim);
  final aranan = grupMu ? grup.kelimeler : [b.terim];
  final sizMi = ['siz', 'suz'].contains(b.sonEk); // "glutensiz mi", "sütsüz mü"
  final on = b.tahmin ? '${_buyukBas(b.terim)} diye anladım. ' : '';
  final m = malzemeler(satir);
  final bulunan = [for (final x in m) if (aranan.any((a) => icerir(x, a))) kucukse(x)];
  final adda = katla(satir['urun_adi']?.$1 ?? '');
  final adSiz = sizMi && adda.replaceAll(' ', '').contains('${katla(b.terim).replaceAll(' ', '')}${b.sonEk}');
  // Ayrı türlü grupta (gluten, sert kabuklu) grup adı, yoksa sorulan kelime söylenir ("laktoz").
  final adi = grupMu && grup.ayriTurler ? grup.ad : b.terim;
  String metin;
  if (bulunan.isNotEmpty) {
    final liste = bulunan.join(', ');
    final grupNotu = !grupMu
        ? ''
        : grup.ayriTurler
            ? ' Bunlar ${grup.ad} grubundadır.'
            : (b.terim == 'laktoz' ? ' Yönetmelikte laktoz süt grubundadır.' : '');
    metin = sizMi
        ? 'Hayır, ${b.terim}${b.sonEk} görünmüyor. İçindekilerde $liste var.$grupNotu'
        : 'Evet. İçindekilerde $liste var.$grupNotu';
  } else if (m.isEmpty) {
    metin = adSiz
        ? 'Ürünün adında ${b.terim}${b.sonEk} yazıyor. İçindekiler listesini okuyamadım.'
        : 'İçindekiler listesini okuyamadım; $adi olup olmadığını bilemiyorum.';
  } else {
    metin = '${adSiz ? 'Ürünün adında ${b.terim}${b.sonEk} yazıyor. ' : ''}Okuduğum ${m.length} malzemede $adi geçmiyor. '
        // Her zaman söylenir: malzemelerin kesin okunması listenin tam olduğunu göstermez, türev adlar
        // (ör. süt için tereyağı) da yönetmelik listesinde yok.
        'Ama listenin tamamını okumamış olabilirim, yok diye güvenmeyin.';
  }
  return Cevap('alerjen', on + metin, terim: b.terim, tahmin: b.tahmin);
}

Cevap _besinCevabi(_Bulunan b, String Function(String) d, String Function(String) emin) {
  final alan = madde35Besinler[b.terim]!;
  final on = b.tahmin ? '${_buyukBas(b.terim)} diye anladım. ' : '';
  final v = d(alan);
  if (alan == 'kalori') {
    return Cevap('besin', on + (v.isEmpty ? 'Kaloriyi okuyamadım.' : 'Yüz gramında ${virgullu(v)} kilokalori var.${emin(alan)}'),
        terim: b.terim, tahmin: b.tahmin);
  }
  return Cevap('besin', on + (v.isEmpty ? '${_buyukBas(b.terim)} miktarını okuyamadım.' : 'Yüz gramında ${b.terim} ${okunurGramaj(v)}.${emin(alan)}'),
      terim: b.terim, tahmin: b.tahmin);
}
