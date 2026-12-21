// Okurken sesli yönlendirme: hangi bilgi okundu, hangisi eksik, görüntüde ne sorun var, ürün bitti mi.
// Yalnız karar verir (saf Dart, test edilebilir); seslendirme ve titreşim canli_sayfa.dart'ta.
// Makalelerden alınan kurallar (18 Aralık 2026 özeti):
//   - Kısa konuşma, bip değil (Vázquez ve Steinfeld 2012); yazı görülünce kısa titreşim (Neat ve ark. 2019).
//   - Tek kareye güvenilmez, birkaç kare birlikte değerlendirilir (EasySnap, White ve ark. 2010).
//   - En sık sorun kadraj ve bulanıklık (Chiu ve ark. 2020); kullanıcılar fazla yakın tutuyor (Cutter ve
//     Manduchi 2015), bu yüzden öneri "uzaklaştırın".
// Süreler ve eşikler başlangıç değeridir; 14 Aralık market kaydında denendi (test/yonlendirme_test.dart),
// görme engelli kullanıcıyla denenmedi.
import '../alan_cikar.dart' show besinAlanlari;
import '../ocr/paddle_ocr.dart' show Satir;

/// Bir karenin yönlendirme için özeti.
class KareOzeti {
  final int satir; // okunan satır sayısı
  final double guven; // satırların ortalama okuma güveni
  final bool tasiyor; // yazı hem soldan hem sağdan kesiliyor
  final bool solKesik, sagKesik; // yazı yalnız bu kenardan kesiliyor
  const KareOzeti(this.satir, this.guven, this.tasiyor, {this.solKesik = false, this.sagKesik = false});

  factory KareOzeti.satirlardan(List<Satir> s, int genislik) {
    if (s.isEmpty) return const KareOzeti(0, 0, false);
    final pay = genislik * 0.01;
    var sol = 0, sag = 0, degen = 0;
    var guven = 0.0;
    for (final x in s) {
      final a = x.kutu[0] <= pay, b = x.kutu[2] >= genislik - pay;
      if (a) sol++;
      if (b) sag++;
      if (a || b) degen++;
      guven += x.guven;
    }
    return KareOzeti(s.length, guven / s.length, sol >= 2 && sag >= 2 && degen * 2 >= s.length,
        solKesik: s.length >= 4 && sag == 0 && sol * 2 >= s.length,
        sagKesik: s.length >= 4 && sol == 0 && sag * 2 >= s.length);
  }
}

enum SozTuru { bitti, takildi, okundu, yaziYok, tasiyor, sola, saga, netDegil, eksik }

class Soz {
  final SozTuru tur;
  final String metin;
  const Soz(this.tur, this.metin);
}

class Yonlendirme {
  static const sozArasiMs = 3000; // iki söz arasında en az
  static const ipucuArasiMs = 6000; // son sözden sonra düzeltme önerisi için en az
  static const ayniIpucuMs = 15000; // aynı öneri en erken bu kadar sonra tekrarlanır
  static const enCokTekrar = 3; // aynı öneri ürün başına en çok (sürekli konuşmasın)
  static const yaziYokMs = 4000;
  static const ilerlemeYokMs = 8000; // bu kadar süre yeni bilgi okunmazsa eksikler söylenir
  /// Bu kadar süre yeni bilgi gelmezse okunanlar ve eksikler özetlenir, söz kullanıcıya bırakılır. Marketteki
  /// 32 kaydın 20'sinde bilgilerin hepsi okunamamıştı; "Ürün okundu" beklenirse mikrofon hiç açılmazdı.
  static const takilmaMs = 20000;
  static const enCokTakilma = 2;
  static const titresimMs = 2000; // bu kadar aradan sonra yeniden yazı görülünce titrer
  static const dusukGuven = 0.6;
  static const pencere = 3; // görüntü sorunu son bu kadar karenin hepsinde görülmeli

  /// Ürünün bitmesi için gereken bilgiler, söylenme sırasıyla. Fiyat yok: ambalajda değil rafta yazar.
  static const zorunlu = ['skt', 'icindekiler', 'besin', 'gramaj', 'urun'];
  static const _ad = {
    'urun': 'ürün adı', 'gramaj': 'miktar', 'skt': 'son kullanma tarihi', 'fiyat': 'fiyat',
    'besin': 'besin değerleri', 'icindekiler': 'içindekiler',
  };

  final Set<String> _okunan = {};
  final List<String> _soylenecek = [];
  final List<KareOzeti> _son = [];
  final Map<SozTuru, (int, int)> _ipucu = {}; // tür -> (son söylenme, kaç kez)
  int? _bas;
  int _sonSoz = -1 << 40;
  int _sonYazi = -1 << 40;
  int _sonIlerleme = 0;
  bool _bitti = false;
  int _takilma = 0;
  int? _takilanIlerleme; // aynı duraklama bir kez söylenir

  bool get bitti => _bitti;

  /// Yeni ürün (kayıttan sonra).
  void sifirla() {
    _okunan.clear();
    _soylenecek.clear();
    _son.clear();
    _ipucu.clear();
    _bas = null;
    _bitti = false;
    _takilma = 0;
    _takilanIlerleme = null;
  }

  /// Ürün kaydedildi: artık eksik ve kadraj önerisi verilmez.
  void tamam() {
    _bitti = true;
    _soylenecek.clear();
  }

  /// "Ne eksik?": okunanlar ve eksikler.
  static String durum(Map<String, (String, bool)> satir) {
    final okunan = okunanGruplar(satir);
    final var_ = [for (final g in _ad.keys) if (okunan.contains(g)) _ad[g]!];
    final yok = [for (final g in zorunlu) if (!okunan.contains(g)) _ad[g]!];
    if (var_.isEmpty) return 'Henüz bir bilgi okuyamadım.';
    return 'Okuduklarım: ${_birlestir(var_)}. ${yok.isEmpty ? 'Eksik yok.' : 'Eksik olanlar: ${_birlestir(yok)}.'}';
  }

  /// Bilgi silindi ("Yanlış okudu"): yeniden eksik sayılır.
  void unut(String grup) {
    _okunan.remove(grup);
    _soylenecek.remove(grup);
    _bitti = false;
  }

  /// Bilginin okunduğu başka bir sözle söylendi, "okundu" ayrıca denmesin.
  void soylendi(String grup) => _soylenecek.remove(grup);

  static Set<String> okunanGruplar(Map<String, (String, bool)> satir) {
    bool k(String a) => (satir[a]?.$2 ?? false) && satir[a]!.$1.isNotEmpty;
    return {
      if (k('urun_adi') || k('marka')) 'urun',
      if (k('gramaj')) 'gramaj',
      if (k('skt')) 'skt',
      if (k('fiyat')) 'fiyat',
      if (['kalori', ...besinAlanlari].where(k).length >= 3) 'besin',
      if (k((satir['icindekiler']?.$1 ?? '').isEmpty ? 'icindekiler_ilk5' : 'icindekiler')) 'icindekiler',
    };
  }

  /// Okunan her karede çağrılır. [konusabilir] false ise (soru dinleniyor, ses çalıyor) söz saklanır.
  ({Soz? soz, bool titre}) kare(int ms, KareOzeti o, Map<String, (String, bool)> satir, {bool konusabilir = true}) {
    if (_bas == null) {
      _bas = ms;
      _sonIlerleme = ms;
    }
    final titre = o.satir > 0 && ms - _sonYazi >= titresimMs;
    if (o.satir > 0) _sonYazi = ms;
    _son.add(o);
    if (_son.length > pencere) _son.removeAt(0);
    // Yazı yeniden düzenli görülüyorsa "yazı yok" önerisinin hakkı yenilenir.
    if (_hepsi((x) => x.satir > 0)) _ipucu.remove(SozTuru.yaziYok);
    for (final g in okunanGruplar(satir)) {
      if (_okunan.add(g)) {
        _soylenecek.add(g);
        _sonIlerleme = ms;
      }
    }
    final soz = konusabilir ? _sec(ms, satir) : null;
    if (soz != null) _sonSoz = ms;
    return (soz: soz, titre: titre);
  }

  bool _hepsi(bool Function(KareOzeti) f) => _son.length == pencere && _son.every(f);

  Soz? _sec(int ms, Map<String, (String, bool)> satir) {
    if (ms - _sonSoz < sozArasiMs) return null;
    if (!_bitti && zorunlu.every(_okunan.contains)) {
      _bitti = true;
      _soylenecek.clear();
      return const Soz(SozTuru.bitti, 'Ürün okundu.');
    }
    if (_soylenecek.isNotEmpty) {
      final s = _birlestir([for (final g in _soylenecek) _ad[g]!]);
      _soylenecek.clear();
      return Soz(SozTuru.okundu, '${_buyuk(s)} okundu.');
    }
    if (!_bitti && _okunan.isNotEmpty && ms - _sonIlerleme >= takilmaMs && _takilanIlerleme != _sonIlerleme &&
        _takilma < enCokTakilma) {
      _takilanIlerleme = _sonIlerleme;
      _takilma++;
      return Soz(SozTuru.takildi, durum(satir));
    }
    if (_bitti || ms - _sonSoz < ipucuArasiMs) return null;
    if (ms - (_sonYazi > _bas! ? _sonYazi : _bas!) >= yaziYokMs) {
      return _oneri(ms, SozTuru.yaziYok, 'Yazı göremiyorum. Ürünü yavaşça çevirin.');
    }
    if (_hepsi((x) => x.satir > 0 && x.guven < dusukGuven)) {
      return _oneri(ms, SozTuru.netDegil, 'Yazı net değil. Sabit tutun, biraz uzaklaştırın.');
    }
    // Hangi kenarın kesildiği değil ne yapılacağı söylenir (Alharbi ve ark. 2024).
    if (_hepsi((x) => x.solKesik)) {
      final s = _oneri(ms, SozTuru.sola, 'Yazının solu kesiliyor. Telefonu biraz sola kaydırın.');
      if (s != null) return s;
    }
    if (_hepsi((x) => x.sagKesik)) {
      final s = _oneri(ms, SozTuru.saga, 'Yazının sağı kesiliyor. Telefonu biraz sağa kaydırın.');
      if (s != null) return s;
    }
    if (ms - _sonIlerleme < ilerlemeYokMs) return null;
    if (_hepsi((x) => x.tasiyor)) {
      final s = _oneri(ms, SozTuru.tasiyor, 'Yazı ekrana sığmıyor. Biraz uzaklaştırın.');
      if (s != null) return s;
    }
    final eksik = [for (final g in zorunlu) if (!_okunan.contains(g)) _ad[g]!];
    return _oneri(ms, SozTuru.eksik,
        '${_buyuk(_birlestir(eksik.take(2).toList()))} henüz okunmadı. Ürünü yavaşça çevirin.');
  }

  Soz? _oneri(int ms, SozTuru t, String metin) {
    final (son, kac) = _ipucu[t] ?? (-1 << 40, 0);
    if (kac >= enCokTekrar || ms - son < ayniIpucuMs) return null;
    _ipucu[t] = (ms, kac + 1);
    return Soz(t, metin);
  }

  /// Bip sesinin aralığı: ne kadar çok yazı ne kadar net görülüyorsa o kadar sık. Yazı yoksa null (susar).
  static int? bipAraligi(KareOzeti o) =>
      o.satir == 0 ? null : (1400 - 1150 * (o.satir * o.guven / 12).clamp(0.0, 1.0)).round();

  static String _birlestir(List<String> l) =>
      l.length == 1 ? l.first : '${l.sublist(0, l.length - 1).join(', ')} ve ${l.last}';

  static String _buyuk(String s) => (s[0] == 'i' ? 'İ' : s[0].toUpperCase()) + s.substring(1);
}

/// Ortam karanlık mı? Görmeyen kullanıcı bunu bilemez; ışık bir kez kendiliğinden açılır.
/// Eşik: üç market denemesinin 455 kanıt karesinde ortalama parlaklık en az 68, tek karanlık kare (3 kopya) 18-19.
class KaranlikBekcisi {
  static const esik = 45.0;
  static const sureMs = 2500; // kamera açılırken ilk kareler de karanlık
  int? _bas;
  bool _bitti = false;

  /// Işığa kullanıcı karar verdi: artık karışılmaz.
  void birak() => _bitti = true;

  /// Işık şimdi açılmalı mı?
  bool kare(int ms, double parlaklik) {
    if (_bitti) return false;
    if (parlaklik >= esik) {
      _bas = null;
      return false;
    }
    _bas ??= ms;
    if (ms - _bas! < sureMs) return false;
    return _bitti = true;
  }
}
