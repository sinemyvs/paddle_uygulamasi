// Canlı kamera: kamera açık kalır, bir kare okunurken gelen kareler atlanır, hep en son kare okunur.
// Her karede alanlar (ad, marka, gramaj, SKT, kalori, içindekiler) çıkarılıp oylanır (alan_cikar.dart);
// aynı değer 2 karede görülen alan "kesin" olur (yeşil).
//
// Kayıt (Dosyalar > iPhone'umda > Sesli Etiket):
//   canli_log.jsonl    her okunan kare için bir satır, kendiliğinden (süre ölçümü: kare başına < 0,5 sn)
//   urun_tablosu.csv   "Kaydet / Yeni ürün" (ya da ekrana çift dokunma) ile ürün başına bir satır. Kendiliğinden kayıt
//                      kapalı (UrunTakip.otomatik): 2. market denemesinde 10 otomatik kaydın 10'u yanlıştı
//   urun_###_N_<alanlar>.jpg  kanıt kareleri: her alanın değerinin en son değiştiği kare (ürün başına
//                      birkaç foto; tablodaki her değer sonra fotoğraftan kontrol edilebilsin)
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import 'alan_cikar.dart';
import 'ayarlar.dart';
import 'barkod.dart';
import 'gonder.dart';
import 'gorunum.dart';
import 'ocr/paddle_ocr.dart';
import 'ses/ozet_cumlesi.dart' show icindekilerAlani;
import 'ses/ses_servisi.dart';
import 'soru/alerji.dart';
import 'soru/pisirme.dart';
import 'soru/yapay_zeka.dart' show evetMi;
import 'stt/sesli_secim.dart';
import 'stt/soru_dugmesi.dart';
import 'stt/soru_servisi.dart';
import 'telefon.dart';
import 'urun_kayitlari.dart' show barkodlaBul, csvCoz, kayitlariOku;
import 'urunler_sayfasi.dart';
import 'yonlendirme/komut.dart';
import 'yonlendirme/yeniden_okuma.dart';
import 'yonlendirme/yonlendirme.dart';

class CanliSayfa extends StatefulWidget {
  const CanliSayfa({super.key});

  @override
  State<CanliSayfa> createState() => _CanliSayfaState();
}

class _CanliSayfaState extends State<CanliSayfa> {
  static const int sinirMs = 500; // Seçim kuralı: canlı modda kare başına en fazla 0,5 sn
  /// Okuma çerçevesi (görüntünün oranı olarak). Varsayılan kapalı: görme engelli kullanıcı sarı
  /// çerçeveyi göremez; yalnız "ortayı okumak ne kadar hızlandırır" denemesi için.
  static const Rect cerceve = Rect.fromLTRB(0.06, 0.25, 0.94, 0.75);

  // Varsayılan small / 960 / 1080p: 720p + tiny ile içindekiler ve besin tablosu okunamadı (yazı çok küçük),
  // süre ise 56 ms ile sınırın çok altındaydı (iPhone denemesi, 3 Aralık 2026).
  // 960: 1280 telefonda medyan 722 ms (%81'i 500 ms üstü), 960 medyan 372 ms (%28). Market kanıt karelerinde
  // 960 ile 1280 tablosu 112 değerin 6'sında ayrıldı, çoğu içindekiler (biri 960'ta daha iyi); kayıp 1 tuz
  // değeri (10 Aralık 2026). 1280 ayarlardan seçilebilir.
  String _boy = 'small';
  int _limit = 960;
  String _saglayici = 'CPU';
  String _cozunurluk = '1080p';
  static const Map<String, ResolutionPreset> _cozunurlukler = {
    '720p': ResolutionPreset.high,
    '1080p': ResolutionPreset.veryHigh,
    '4K': ResolutionPreset.ultraHigh,
  };
  // Yakınlaştırma: iPhone 15 ana kamerası ~15-20 cm'den yakına odaklanamıyor (makro yok). Ürünü
  // 25-30 cm'de tutup 2x yakınlaştırmak, yaklaşıp bulanık görüntü almaktan iyi (iPhone denemesi).
  double _zoom = Ayarlar.ornek.yakinlik;
  bool _isik = false; // el feneri (loş rafta); kamera yeniden açılınca söner
  double _zoomMin = 1.0, _zoomMax = 1.0;
  bool _cerceveAcik = false;
  bool _metinGoster = false;

  CameraController? _kamera;
  PaddleOcr? _ocr;
  bool _mesgul = false;
  String _hata = '';
  String _metin = '';
  int _sonMs = 0;
  int _sonNetlik = 0;
  Uint8List? _oncekiOrnek; // hareket ölçümü için önceki karenin seyrek gri örneği
  final List<double> _sonHareketler = []; // son 30 karenin hareketi (atlama eşiği için)
  /// Hareket bu değerden VE son karelerin ortancasının [hareketKat] katından büyükse kare okunmaz: rafta
  /// yürürken / kamerayı hızla çevirirken gelen bulanık kareler (komşu ürünlerin yazısı tabloya karışmasın).
  /// Başlangıç değeri; market denemesinin "hareket" kaydına göre ayarlanacak.
  static const double hareketEsik = 25;
  static const double hareketKat = 3;
  bool _gonderiliyor = false;
  final List<int> _sureler = [];
  int _kareNo = 0;

  final UrunTakip _takip = UrunTakip();
  UrunTablosu get _tablo => _takip.tablo;
  Map<String, (String, bool)> _satir = {for (final a in alanlar) a: ('', false)};
  RgbGoruntu? _sonGoruntu;
  /// Kanıt kareleri: alan -> o alanın değerinin en son değiştiği kare. Aynı kare birkaç alanın kanıtı olabilir.
  final Map<String, RgbGoruntu> _kanit = {};

  Directory? _klasor;
  IOSink? _log;

  // Seslendirme (Antalia-2 Mini, telefonda): kaydedilen ürünün özeti kayıttan sonra okunur, düğmeyle tekrarlanır.
  // Ses hazırlanırken kamera kareleri okunmaz (işlemci seslendirmeye kalsın).
  final SesServisi _ses = SesServisi.ornek;
  String _sonOzet = '';
  Map<String, (String, bool)>? _sonKayit; // son kaydedilen ürün (kayıttan hemen sonra sorulan soru için)

  // Okurken sesli yönlendirme (yonlendirme.dart). Ayarlardan ya da menüden kapatılır.
  final Yonlendirme _yon = Yonlendirme();
  final _soruDugmesi = GlobalKey<SoruDugmesiState>();
  final YenidenOkuma _yeniden = YenidenOkuma(); // "Yanlış okudu" denen bilgi
  final PisirmeToplayici _pisirme = PisirmeToplayici();
  String _barkod = ''; // iki karede aynı okunan barkod
  String _barkodAday = '';
  String _taninan = ''; // barkoddan tanınan kayıtlı ürün için söylenecek söz
  Timer? _bipSaati;
  int? _bipMs;
  final Set<String> _uyarilan = {}; // bu üründe sesli uyarılan alerjenler

  /// Geliştirici görünümü: model/çözünürlük seçimi ve kare süresi çubuğu (ölçüm için). Varsayılan kapalı.
  bool get _gelistirici => Ayarlar.ornek.gelistirici;

  @override
  void initState() {
    super.initState();
    _baslat();
  }

  Future<void> _baslat() async {
    try {
      await markaListesiniYukle();
      _klasor = await getApplicationDocumentsDirectory();
      _log = File('${_klasor!.path}/canli_log.jsonl').openWrite(mode: FileMode.append);
      _ocr = await PaddleOcr.yukle(_boy, limit: _limit, saglayici: _saglayici);
      await _kamerayiAc();
      HapticFeedback.mediumImpact(); // kamera hazır (yönlendirme kapalıyken de anlaşılsın)
      if (mounted && Ayarlar.ornek.yonlendirme) _oku('Kamera hazır. Ürünü bir karış uzakta tutun, yavaşça çevirin.', sakla: true);
    } catch (e) {
      if (!mounted) return;
      final izin = e is CameraException && e.code.startsWith('CameraAccess');
      setState(() => _hata = izin
          ? 'Kamera izni yok. iPhone Ayarlarında Sesli Etiket bölümünden kamerayı açın.'
          : 'Kamera başlatılamadı: $e');
      await _oku(izin ? _hata : 'Kamera başlatılamadı. Geri dönüp yeniden deneyin.');
    }
  }

  /// Barkod iki karede aynı okununca kesinleşir; daha önce kaydedilen ürünse bir kez söylenir.
  void _barkodGeldi(String? b) {
    if (b == null || _barkod.isNotEmpty) return;
    if (b != _barkodAday) {
      _barkodAday = b;
      return;
    }
    _barkod = b;
    _log?.writeln(jsonEncode({'zaman': DateTime.now().toIso8601String(), 'barkod': b, 'kare_sayisi': _tablo.kareSayisi}));
    final k = _klasor == null ? null : barkodlaBul(kayitlariOku(_klasor!), b);
    if (k == null) return;
    final uyari = alerjiUyarisi(alerjiBul(k.satir, Ayarlar.ornek.alerjiler));
    _taninan = 'Barkodu tanıdım. Bu ürünü daha önce kaydetmiştiniz: ${k.baslik.replaceAll(' · ', ', ')}. '
        '${uyari.isEmpty ? '' : '$uyari '}Son kullanma tarihi bu pakette farklı olabilir.';
  }

  /// Bip: yazı netleştikçe sıklaşır; uygulama konuşurken, dinlerken ve ürün bitince susar.
  void _bipAyarla(KareOzeti o) {
    _bipMs = Ayarlar.ornek.bip && !_yon.bitti ? Yonlendirme.bipAraligi(o) : null;
    if (_bipMs != null && _bipSaati == null) _bipCal();
  }

  void _bipCal() {
    final ms = _bipMs;
    if (ms == null || !mounted) {
      _bipSaati = null;
      return;
    }
    if ((ModalRoute.of(context)?.isCurrent ?? true) && !_ses.caliyor && !_ses.hazirlaniyor.value &&
        !SoruServisi.ornek.dinliyor.value) {
      SystemSound.play(SystemSoundType.click);
    }
    _bipSaati = Timer(Duration(milliseconds: ms), _bipCal);
  }

  void _yonlendir(List<Satir> satirlar, int genislik) {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    var musait = !SoruServisi.ornek.dinliyor.value && !SoruServisi.ornek.onayBekliyor && !_ses.hazirlaniyor.value && !_ses.caliyor;
    final ms = DateTime.now().millisecondsSinceEpoch;
    if (musait) {
      // Önce alerji uyarısı, sonra "Yanlış okudu" sonucu; ikisi de yönlendirme kapalıyken de söylenir.
      final yeni = alerjiBul(_satir, Ayarlar.ornek.alerjiler.difference(_uyarilan));
      if (yeni.isNotEmpty) {
        _uyarilan.addAll(yeni.keys);
        HapticFeedback.vibrate();
        _oku(alerjiUyarisi(yeni));
        musait = false;
      } else if (_taninan.isNotEmpty) {
        _oku(_taninan);
        _taninan = '';
        musait = false;
      } else if (_yeniden.grup case final g?) {
        final soz = _yeniden.kare(ms, _satir);
        if (soz != null) {
          if (_yeniden.grup == null) _yon.soylendi(g);
          _oku(soz);
        }
        musait = false;
      }
    }
    final ozet = KareOzeti.satirlardan(satirlar, genislik);
    _bipAyarla(ozet);
    if (!Ayarlar.ornek.yonlendirme) return;
    final r = _yon.kare(ms, ozet, _satir,
        konusabilir: musait);
    if (r.titre && musait) HapticFeedback.selectionClick();
    final soz = r.soz;
    if (soz == null) return;
    _log?.writeln(jsonEncode({
      'zaman': DateTime.now().toIso8601String(),
      'yonlendirme': soz.tur.name,
      'soz': soz.metin,
      'kare_sayisi': _tablo.kareSayisi,
    }));
    soz.tur == SozTuru.bitti ? _bittiSoyle(soz.metin) : _oku(soz.metin, sakla: true);
  }

  /// "Yanlış okudu": hangi bilginin yanlış olduğu sorulur, o bilgi silinip yeniden okunur.
  Future<void> _yanlisOkudu({bool sustur = true}) async {
    final gruplar = [
      for (final g in YenidenOkuma.alanlari.keys)
        if (YenidenOkuma.deger(g, _satir).isNotEmpty) g,
    ];
    if (gruplar.isEmpty) return;
    if (sustur) await _ses.durdur();
    if (!mounted) return;
    final g = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Baslik('Hangisi yanlış?'),
              for (final g in gruplar)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: RenkliDugme(
                    simge: Icons.refresh,
                    yazi: YenidenOkuma.adlari[g]!,
                    aciklama: YenidenOkuma.deger(g, _satir),
                    renkler: Renk.urunler,
                    dokun: () => Navigator.pop(c, g),
                  ),
                ),
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
            ],
          ),
        ),
      ),
    );
    if (g != null && mounted) await _yenidenOku(g);
  }

  Future<void> _yenidenOku(String g) async {
    final alanlari = YenidenOkuma.alanlari[g]!;
    // Hata kaydı: hangi bilgi ne okunmuşken yanlış denmiş (sonradan ölçüm için).
    _log?.writeln(jsonEncode({
      'zaman': DateTime.now().toIso8601String(),
      'yanlis_okudu': g,
      'eski': {for (final a in alanlari) a: _satir[a]!.$1},
      'kesin': [for (final a in alanlari) if (_satir[a]!.$2) a],
      'kare_sayisi': _tablo.kareSayisi,
    }));
    final soz = _yeniden.baslat(DateTime.now().millisecondsSinceEpoch, g, _satir);
    for (final a in alanlari) {
      _tablo.alanSifirla(a);
      _kanit.remove(a);
    }
    _yon.unut(g);
    if (g == 'icindekiler' || g == 'urun') _uyarilan.clear();
    setState(() => _satir = _tablo.satir());
    await _oku(soz, sakla: true);
  }

  void _urunBasa() {
    _yon.sifirla();
    _yeniden.iptal();
    _uyarilan.clear();
    _pisirme.sifirla();
    _barkod = _barkodAday = _taninan = '';
  }

  Future<void> _isigiDegistir() async {
    final yeni = !_isik;
    try {
      await _kamera?.setFlashMode(yeni ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _isik = yeni);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Işık açılamadı.')));
      }
    }
  }

  /// Dinle: o ana kadar okunanlar; yeni üründen henüz bir şey okunmadıysa son kaydedilen ürün.
  String get _dinlenecek {
    if (_satir.values.every((v) => v.$1.isEmpty)) return _sonOzet;
    return urunOzeti(_satir);
  }

  /// Canlıda sorulan soru o ana kadar okunanlardan cevaplanır. Yeni ürün için henüz hiçbir şey okunmadıysa
  /// (kayıttan hemen sonra) son kaydedilen ürüne bakılır ve bu açıkça söylenir.
  (Map<String, (String, bool)>, String) _sorulanUrun() {
    final canli = {
      ..._tablo.satir(),
      if (_pisirme.metin.isNotEmpty) 'pisirme': (_pisirme.metin, false),
    };
    final son = _sonKayit;
    return son != null && canli.values.every((v) => v.$1.isEmpty)
        ? (son, 'Son kaydedilen ürün için: ')
        : (canli, '');
  }

  /// Ürün okundu: sıradaki adım söylenir, mikrofon kendiliğinden açılır.
  Future<void> _bittiSoyle(String soz) async {
    if (!SesliSecim.acik(context)) {
      return _oku('$soz Dinle, Soru sor ya da Kaydet düğmesine basabilirsiniz.', sakla: true);
    }
    await _oku('$soz Dinle, içindekileri oku, soru sor ya da kaydet diyebilirsiniz.', sakla: true);
    await _bitinceDinle();
  }

  Future<void> _bitinceDinle() async {
    if (await _ses.bitmesiniBekle() && mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
      await _soruDugmesi.currentState?.kendiligindenDinle();
    }
  }

  /// Mikrofona söylenen söz komutsa yapılır.
  Future<bool> _komut(String metin) async {
    switch (kameraKomutu(metin)) {
      case Komut.dinle:
        await _oku(_dinlenecek.isEmpty ? 'Henüz bir şey okunmadı.' : _dinlenecek);
      case Komut.kaydet:
        if (_kaydedilmemis) {
          await _kaydet();
        } else {
          await _oku('Kaydedilecek bir şey okunmadı.');
        }
      case Komut.soruSor:
        await _oku('Sorunuzu söyleyin.', sakla: true);
        _bitinceDinle(); // beklenmez: düğme önce bu sözü bitirmeli
      case Komut.yanlis:
        final g = yanlisGrup(metin);
        if (!_kaydedilmemis) {
          await _oku('Henüz bir şey okunmadı.');
        } else if (g != null && YenidenOkuma.deger(g, _satir).isNotEmpty) {
          await _yenidenOku(g);
        } else {
          await _oku('Hangisi yanlış? Listeden seçin.', sakla: true);
          _yanlisOkudu(sustur: false);
        }
      case Komut.anaSayfa:
        if (mounted) Navigator.maybePop(context);
      default:
        return false;
    }
    return true;
  }

  void _cevapKaydet(String soru, String cevap) => _log?.writeln(jsonEncode({
        'zaman': DateTime.now().toIso8601String(),
        'canli_soru': soru,
        'cevap': cevap,
        'kare_sayisi': _tablo.kareSayisi,
      }));

  /// Metni seslendirip çalar (hesap süresi canli_log.jsonl'a yazılır: telefon hız ölçümü).
  Future<void> _oku(String metin, {bool sakla = false}) async {
    if (SoruServisi.ornek.dinliyor.value) return; // mikrofon dinlerken uygulama konuşmasın
    try {
      // Alerji sağlık bilgisidir: gönderilen günlüğe yazılmaz.
      final gizli = Ayarlar.ornek.alerjiler.isNotEmpty && metin.toLowerCase().contains('alerji');
      await _ses.oku(metin, log: gizli ? null : _log, sakla: sakla);
    } catch (e) {
      if (mounted) setState(() => _hata = 'Seslendirilemedi: $e');
    }
  }

  Future<void> _kamerayiAc() async {
    final eski = _kamera;
    setState(() {
      _kamera = null;
      _isik = false;
    });
    if (eski != null) {
      await eski.stopImageStream().catchError((_) {});
      await eski.dispose();
    }
    final kameralar = await availableCameras();
    final arka = kameralar.firstWhere(
      (k) => k.lensDirection == CameraLensDirection.back,
      orElse: () => kameralar.first,
    );
    final k = CameraController(
      arka,
      _cozunurlukler[_cozunurluk]!,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.bgra8888,
    );
    await k.initialize();
    try {
      _zoomMin = await k.getMinZoomLevel();
      _zoomMax = await k.getMaxZoomLevel();
      await k.setZoomLevel(_zoom.clamp(_zoomMin, _zoomMax));
    } catch (_) {}
    await k.startImageStream(_kareGeldi);
    if (!mounted) return;
    setState(() {
      _kamera = k;
      _sureler.clear();
    });
  }

  Future<void> _modeliDegistir() async {
    _mesgul = true; // geçiş sırasında kare işlenmesin
    try {
      await _ocr?.kapat();
      _ocr = await PaddleOcr.yukle(_boy, limit: _limit, saglayici: _saglayici);
      setState(_sureler.clear);
    } catch (e) {
      setState(() => _hata = 'Model yüklenemedi: $e');
    } finally {
      _mesgul = false;
    }
  }

  Future<void> _kareGeldi(CameraImage kare) async {
    final ocr = _ocr, kamera = _kamera;
    if (_mesgul || _ses.hazirlaniyor.value || ocr == null || kamera == null) return;
    // Üstte başka sayfa ya da pencere varken okunmaz (pil; o sırada görülen başka yazılar ürüne karışmasın).
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _mesgul = true;
    try {
      final sw = Stopwatch()..start();
      final g = kareyiCevir(kare, kamera.description.sensorOrientation, _cerceveAcik ? cerceve : null);
      final net = netlik(g);
      // Hareket: önceki kareye göre ortalama parlaklık farkı (0-255). Çok büyükse kare okunmaz
      // ([hareketEsik]); her karenin değeri kaydedilir, eşik market verisiyle ayarlanacak.
      final ornek = seyrekGri(g);
      final onceki = _oncekiOrnek;
      var hareket = -1.0;
      if (onceki != null && onceki.length == ornek.length && ornek.isNotEmpty) {
        var t = 0;
        for (var i = 0; i < ornek.length; i++) {
          t += (ornek[i] - onceki[i]).abs();
        }
        hareket = t / ornek.length;
      }
      _oncekiOrnek = ornek;
      if (hareket >= 0) {
        final sirali = [..._sonHareketler]..sort();
        final ortanca = sirali.isEmpty ? 0.0 : sirali[sirali.length ~/ 2];
        _sonHareketler.add(hareket);
        if (_sonHareketler.length > 30) _sonHareketler.removeAt(0);
        if (sirali.length >= 5 && hareket > hareketEsik && hareket > hareketKat * ortanca) {
          _log?.writeln(jsonEncode({
            'zaman': DateTime.now().toIso8601String(),
            'atlandi': true,
            'hareket': double.parse(hareket.toStringAsFixed(1)),
            'hareket_ortanca': double.parse(ortanca.toStringAsFixed(1)),
            'cihaz': 'iPhone 15',
          }));
          return;
        }
      }
      final cevirme = sw.elapsedMilliseconds;
      final satirlar = await ocr.oku(g);
      _pisirme.ekle(satirlar);
      _barkodGeldi(barkodOku(g));
      final toplam = sw.elapsedMilliseconds;
      final biten = _takip.ekle(satirlar);
      if (biten != null) {
        // Ürün değişti: önceki ürün kendi kanıt kareleriyle kaydedilir, yeni ürün bu kareden başlar.
        final eskiKanit = Map.of(_kanit);
        final ek = (_barkod, _pisirme.metin);
        _kanit.clear();
        _urunBasa();
        _satir = {for (final a in alanlar) a: ('', false)};
        await _tabloyuKaydet(biten, eskiKanit, ek, otomatik: true);
      }
      final yeniSatir = _tablo.satir();
      for (final a in alanlar) {
        if (a == 'icindekiler') continue; // tam listenin ayrı kanıt karesi yok (ilk 5'inki yeter, bellek)
        final v = yeniSatir[a]!.$1;
        if (v.isEmpty) {
          _kanit.remove(a);
        } else if (v != _satir[a]!.$1 || !_kanit.containsKey(a)) {
          _kanit[a] = g;
        }
      }
      _kareNo++;
      _log?.writeln(
        jsonEncode({
          'zaman': DateTime.now().toIso8601String(),
          'kare': _kareNo,
          'toplam_ms': toplam,
          'cevirme_ms': cevirme,
          'det_ms': ocr.sonSure['det_ms'],
          'rec_ms': ocr.sonSure['rec_ms'],
          'kutu': ocr.sonSure['kutu_sayisi'],
          'satir': satirlar.length,
          'model': 'PP-OCRv6_$_boy',
          'limit': _limit,
          'saglayici': _saglayici,
          'kamera': _cozunurluk,
        'zoom': _zoom,
          'bolge': _cerceveAcik ? 'cerceve' : 'tam',
          'boyut': '${g.genislik}x${g.yukseklik}',
          'ham_boyut': '${kare.width}x${kare.height}',
          'netlik': net.round(),
          'hareket': double.parse(hareket.toStringAsFixed(1)),
          'cihaz': 'iPhone 15',
          // Okunan yazı ve konumu: kurallar sonradan bütün karelerle yeniden denenebilsin.
          'okunan': [
            for (final s in satirlar)
              {
                'metin': s.metin,
                'guven': double.parse(s.guven.toStringAsFixed(3)),
                'kutu': s.kutu,
                if (s.egim != null) 'egim': double.parse(s.egim!.toStringAsFixed(4)),
              }
          ],
        }),
      );
      if (!mounted) return;
      setState(() {
        _sonNetlik = net.round();
        _sonMs = toplam;
        _sureler.add(toplam);
        _metin = satirlar.map((s) => s.metin).join('\n');
        _satir = yeniSatir;
        _sonGoruntu = g;
      });
      _yonlendir(satirlar, g.genislik);
    } catch (e) {
      if (mounted) setState(() => _hata = 'Kare hatası: $e');
    } finally {
      _mesgul = false;
    }
  }

  /// Elle "Kaydet / Yeni ürün": mevcut ürün (bekleyen kareler dahil) kaydedilir, yeni ürün başlar.
  Future<void> _kaydet({bool oku = true}) async {
    if (_klasor == null) return;
    if (_tablo.kareSayisi == 0 && _takip.bekleyen.isEmpty) {
      HapticFeedback.heavyImpact();
      return;
    }
    final biten = _takip.bitir();
    final ek = (_barkod, _pisirme.metin);
    _urunBasa();
    final kanit = Map.of(_kanit);
    setState(() {
      _kanit.clear();
      _satir = _tablo.satir();
      _sonKayit = {...biten.satir(), if (ek.$2.isNotEmpty) 'pisirme': (ek.$2, false)};
      _sonOzet = urunOzeti(_sonKayit!);
    });
    await _tabloyuKaydet(biten, kanit, ek);
    if (!oku) return;
    await _oku(Ayarlar.ornek.kayittaOku ? 'Kaydedildi. $_sonOzet' : 'Kaydedildi. Yeni ürünü tutabilirsiniz.');
  }

  bool get _kaydedilmemis => _satir.values.any((v) => v.$1.isNotEmpty);

  /// Okunan ürün kaydedilmeden çıkılıyorsa sorar.
  Future<void> _cik() async {
    const soru = 'Okunan ürün kaydedilmedi. Kaydedilsin mi?';
    BuildContext? pencere;
    if (SesliSecim.acik(context)) {
      // "Evet" / "hayır" sesle de söylenebilir; ekrana dokununca mikrofon kapanır.
      SesliSecim.ornek.sor('$soru Evet ya da hayır deyin.').then((m) {
        final e = m == null ? null : evetMi(m);
        final p = pencere;
        if (e != null && p != null && p.mounted) Navigator.pop(p, e);
      });
    } else {
      _oku(soru, sakla: true);
    }
    final kaydet = await showDialog<bool>(
      context: context,
      builder: (c) {
        pencere = c;
        return DokununcaSus(child: AlertDialog(
        title: const Text('Ürün kaydedilmedi'),
        content: const Text('Okunan ürün kaydedilsin mi?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Kaydetmeden çık')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Kaydet')),
        ],
        ));
      },
    );
    SesliSecim.ornek.iptal();
    if (kaydet == null || !mounted) return; // pencere dışına dokunuldu: okumaya devam
    await _ses.durdur();
    if (kaydet) await _kaydet(oku: false);
    if (!mounted) return;
    final ozet = kaydet && Ayarlar.ornek.kayittaOku ? _sonOzet : '';
    Navigator.pop(context);
    _ses.oku(ozet).catchError((_) {}); // sayfa kapandı, hata gösterilecek yer yok
  }

  /// Ürünün satırını urun_tablosu.csv'ye ekler, kanıt karelerini JPG kaydeder.
  Future<void> _tabloyuKaydet(UrunTablosu tablo, Map<String, RgbGoruntu> kanit, (String, String) ek,
      {bool otomatik = false}) async {
    final klasor = _klasor;
    if (klasor == null || tablo.kareSayisi == 0) return;
    final csv = File('${klasor.path}/urun_tablosu.csv');
    final baslik =
        ['urun_no', 'zaman', ...alanlar, 'kesin_alanlar', 'kare_sayisi', 'foto', 'model', 'otomatik', 'barkod', 'pisirme'].join(';');
    // Sütunlar değiştiyse (ör. besin değerleri eklendi) eski dosya saklanır, yenisi açılır; satırlar kaymasın.
    if (csv.existsSync()) {
      final ilk = csv.readAsLinesSync().firstOrNull?.replaceAll('﻿', '') ?? '';
      final eskiSutun = ilk.split(';');
      final yeniSutun = baslik.split(';');
      if (ilk != baslik && eskiSutun.every(yeniSutun.contains)) {
        // Yalnız sütun eklendiyse (ör. icindekiler) eski satırlar yeni başlığa taşınır, Ürünlerim boşalmasın.
        final eski = csvCoz(csv.readAsStringSync());
        final b = StringBuffer('﻿$baslik\n');
        for (final r in eski.skip(1)) {
          final m = {for (var i = 0; i < eskiSutun.length && i < r.length; i++) eskiSutun[i]: r[i]};
          b.writeln([for (final s in yeniSutun) _csv(m[s] ?? '')].join(';'));
        }
        csv.writeAsStringSync(b.toString());
      } else if (ilk != baslik) {
        final zaman = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
        csv.renameSync('${klasor.path}/urun_tablosu_eski_$zaman.csv');
      }
    }
    final yeni = !csv.existsSync();
    // Numara, klasördeki en büyük fotoğraf numarasından devam eder: tablo yenilenince 1'den başlayıp eski
    // denemenin fotoğraflarının üzerine yazıyordu (10 Aralık 2026).
    var no = yeni ? 1 : csv.readAsLinesSync().where((l) => l.trim().isNotEmpty).length; // başlık dahil
    for (final f in klasor.listSync()) {
      final e = RegExp(r'urun_(\d{3,})[_.][^/\\]*$').firstMatch(f.path);
      if (e != null) no = math.max(no, int.parse(e[1]!) + 1);
    }
    // Kanıt kareleri: aynı kare birkaç alanın kanıtıysa tek dosya, adı o alanları taşır.
    final on = 'urun_${no.toString().padLeft(3, '0')}';
    final kareler = <RgbGoruntu, List<String>>{};
    for (final a in alanlar) {
      final k = kanit[a];
      if (k != null) kareler.putIfAbsent(k, () => []).add(a);
    }
    final son = _sonGoruntu;
    if (kareler.isEmpty && son != null) kareler[son] = ['son'];
    final fotolar = <String, RgbGoruntu>{};
    var sira = 0;
    kareler.forEach((k, a) => fotolar['${on}_${++sira}_${a.join('-')}.jpg'] = k);
    final foto = fotolar.keys.join(',');
    final satir = tablo.satir();
    final kesinler = [
      for (final a in alanlar)
        if (satir[a]!.$2 && satir[a]!.$1.isNotEmpty) a,
    ].join(',');
    final alanlarCsv = [for (final a in alanlar) _csv(satir[a]!.$1)];
    final b = StringBuffer();
    if (yeni) {
      b.write('﻿'); // Excel'in Türkçe karakterleri doğru açması için
      b.writeln(baslik);
    }
    b.writeln(
      [
        no,
        DateTime.now().toIso8601String().split('.').first,
        ...alanlarCsv,
        _csv(kesinler),
        tablo.kareSayisi,
        foto,
        'PP-OCRv6_$_boy/$_limit/$_saglayici/$_cozunurluk',
        otomatik ? 1 : 0,
        ek.$1,
        _csv(ek.$2),
      ].join(';'),
    );
    await csv.writeAsString(b.toString(), mode: FileMode.append, encoding: utf8);

    for (final f in fotolar.entries) {
      final g = f.value;
      final im = img.Image.fromBytes(width: g.genislik, height: g.yukseklik, bytes: g.veri.buffer, numChannels: 3);
      await File('${klasor.path}/${f.key}').writeAsBytes(img.encodeJpg(im, quality: 85));
    }
    Telefon.bildirimleriYenile(klasor);
    // Güçlü titreşim: hafif dokunuş (mediumImpact) markette hissedilmedi.
    HapticFeedback.vibrate();
    if (otomatik) {
      await Future<void>.delayed(const Duration(milliseconds: 600));
      HapticFeedback.vibrate();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(otomatik
            ? 'Yeni ürün algılandı, önceki ürün $no kaydedildi (${fotolar.length} foto).'
            : 'Ürün $no kaydedildi (${fotolar.length} foto).'),
      ),
    );
  }

  Future<void> _gonder() async {
    final klasor = _klasor;
    if (klasor == null || _gonderiliyor) return;
    setState(() => _gonderiliyor = true);
    try {
      await _log?.flush();
      if (!mounted) return;
      final oldu = await dosyalariGonder(context, klasor);
      if (!oldu && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Gönderilecek dosya yok.')));
      }
    } catch (e) {
      if (mounted) setState(() => _hata = 'Gönderilemedi: $e');
    } finally {
      if (mounted) setState(() => _gonderiliyor = false);
    }
  }

  static String _g1(double z) => z == z.roundToDouble() ? z.toInt().toString() : z.toString();

  static String _csv(String s) =>
      (s.contains(';') || s.contains('"') || s.contains('\n')) ? '"${s.replaceAll('"', '""')}"' : s;

  @override
  void dispose() {
    _bipSaati?.cancel();
    _kamera?.stopImageStream().catchError((_) {});
    _kamera?.dispose();
    _ocr?.kapat();
    _log?.close();
    super.dispose();
  }

  String _ozet() {
    if (_sureler.isEmpty) return 'henüz ölçüm yok';
    final s = [..._sureler]..sort();
    final medyan = s[s.length ~/ 2];
    final p95 = s[((s.length - 1) * 0.95).round()];
    final asan = s.where((x) => x > sinirMs).length * 100 / s.length;
    return 'n=${s.length}  medyan=$medyan  p95=$p95 ms  >500ms: %${asan.toStringAsFixed(0)}';
  }

  Widget _secim<T>(T deger, Map<T, String> secenekler, void Function(T) degisti) => DropdownButton<T>(
    value: deger,
    isDense: true,
    items: [for (final e in secenekler.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
    onChanged: (v) {
      setState(() => degisti(v as T));
      _modeliDegistir();
    },
  );

  Widget _alanSatiri(String a) => AlanSatiri(alan: a, deger: _satir[a]!.$1, kesin: _satir[a]!.$2);

  Widget _tabloGorunumu() {
    final ana = ['urun_adi', 'marka', 'gramaj', 'skt', 'fiyat', icindekilerAlani(_satir)];
    final okunan = ana.where((a) => _satir[a]!.$1.isNotEmpty).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      children: [
        AlerjiBandi(alerjiUyarisi(alerjiBul(_satir, Ayarlar.ornek.alerjiler))),
        Text('$okunan / ${ana.length} bilgi okundu',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        ExcludeSemantics(
          child: LinearProgressIndicator(
              value: okunan / ana.length, minHeight: 8, borderRadius: BorderRadius.circular(4)),
        ),
        if (_kaydedilmemis) ...[
          const SizedBox(height: 8),
          RenkliDugme(
            simge: Icons.refresh,
            yazi: 'Yanlış okudu',
            aciklama: 'Bir bilgiyi yeniden okutun',
            renkler: Renk.urunler,
            dokun: _yanlisOkudu,
          ),
        ],
        for (final a in ana) _alanSatiri(a),
        const Baslik('Besin değerleri (100 g / 100 ml)'),
        for (final a in ['kalori', ...besinAlanlari]) _alanSatiri(a),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = _kamera;
    return PopScope(
      canPop: !_kaydedilmemis,
      onPopInvokedWithResult: (cikti, _) {
        if (!cikti) _cik();
      },
      child: DokununcaSus(child: _sayfa(k)),
    );
  }

  Widget _sayfa(CameraController? k) {
    return Scaffold(
      appBar: AppBar(
        leading: const AnaSayfaDugmesi(),
        title: const Text('Ürün oku'),
        actions: [
          IconButton(
            tooltip: _isik ? 'Işığı kapat' : 'Işığı aç',
            icon: Icon(_isik ? Icons.flashlight_on : Icons.flashlight_off),
            onPressed: k == null ? null : _isigiDegistir,
          ),
          IconButton(
            tooltip: 'Ürünlerim',
            icon: const Icon(Icons.inventory_2_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => UrunlerSayfasi(klasor: _klasor, kameradan: true))),
          ),
          if (_gonderiliyor)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          PopupMenuButton<String>(
            tooltip: 'Diğer',
            onSelected: (v) => setState(() {
              switch (v) {
                case 'gonder':
                  _gonder();
                case 'metin':
                  _metinGoster = !_metinGoster;
                case 'yonlendirme':
                  Ayarlar.ornek.degistir((a) => a.yonlendirme = !a.yonlendirme);
                  _yon.sifirla();
                case 'gelistirici':
                  Ayarlar.ornek.degistir((a) => a.gelistirici = !a.gelistirici);
                case 'cerceve':
                  _cerceveAcik = !_cerceveAcik;
                  _sureler.clear();
                case 'sifirla':
                  _sureler.clear();
              }
            }),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'gonder', child: Text('Dosyaları gönder (zip)')),
              PopupMenuItem(value: 'metin', child: Text(_metinGoster ? 'Tabloyu göster' : 'Okunan metni göster')),
              CheckedPopupMenuItem(value: 'yonlendirme', checked: Ayarlar.ornek.yonlendirme, child: const Text('Sesli yönlendirme')),
              CheckedPopupMenuItem(value: 'gelistirici', checked: _gelistirici, child: const Text('Geliştirici görünümü')),
              if (_gelistirici) ...[
                CheckedPopupMenuItem(value: 'cerceve', checked: _cerceveAcik, child: const Text('Çerçeve (hız denemesi)')),
                const PopupMenuItem(value: 'sifirla', child: Text('Süre özetini sıfırla')),
              ],
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_gelistirici)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              spacing: 12,
              children: [
                _secim(_boy, {'tiny': 'tiny', 'small': 'small'}, (v) => _boy = v),
                _secim(_limit, {640: '640 px', 960: '960 px', 1280: '1280 px', 1920: '1920 px'},
                    (v) => _limit = v),
                _secim(_saglayici, {'CPU': 'CPU', 'CoreML': 'CoreML'}, (v) => _saglayici = v),
                DropdownButton<String>(
                  value: _cozunurluk,
                  isDense: true,
                  items: [for (final c in _cozunurlukler.keys) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) {
                    if (v == null || v == _cozunurluk) return;
                    setState(() => _cozunurluk = v);
                    _kamerayiAc();
                  },
                ),
                DropdownButton<double>(
                  value: _zoom,
                  isDense: true,
                  items: [
                    for (final z in [1.0, 1.5, 2.0, 3.0]) DropdownMenuItem(value: z, child: Text('${_g1(z)}x')),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _zoom = v);
                    _kamera?.setZoomLevel(v.clamp(_zoomMin, _zoomMax)).catchError((_) {});
                  },
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            // Ekrana çift dokunma = Kaydet / Yeni ürün. VoiceOver'da çift dokunma "seçili öğeye bas" demektir ve
            // burada odaklama olurdu: kamera görüntüsü VoiceOver'a kapalı, orada Kaydet düğmesi kullanılır.
            child: ExcludeSemantics(
              excluding: k != null,
              child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: _kaydet,
              child: k == null
                  ? Center(child: _hata.isEmpty ? const CircularProgressIndicator() : Text(_hata))
                  : Center(
                      child: CameraPreview(
                        k,
                        child: LayoutBuilder(
                          builder: (context, alan) => GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            // Tek dokunma: o noktaya odaklan ve pozlamayı ayarla. Çift dokunma: Kaydet.
                            onTapUp: (d) {
                              final p = Offset(d.localPosition.dx / alan.maxWidth, d.localPosition.dy / alan.maxHeight);
                              // Odak kilitli kalmasın: noktaya odaklandıktan sonra sürekli otomatik odak.
                              k.setFocusMode(FocusMode.auto).catchError((_) {});
                              k.setFocusPoint(p).catchError((_) {});
                              k.setExposurePoint(p).catchError((_) {});
                            },
                            onDoubleTap: _kaydet,
                            child: Stack(
                              children: [
                                if (_cerceveAcik)
                                  Positioned(
                                    left: cerceve.left * alan.maxWidth,
                                    top: cerceve.top * alan.maxHeight,
                                    width: cerceve.width * alan.maxWidth,
                                    height: cerceve.height * alan.maxHeight,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        border: Border.all(color: Colors.yellowAccent, width: 3),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
              ),
            ),
          ),
          if (_gelistirici)
          Container(
            width: double.infinity,
            color: _sonMs > sinirMs ? Colors.red.shade800 : Colors.green.shade800,
            padding: const EdgeInsets.all(6),
            child: Text(
              'Son kare: $_sonMs ms, netlik $_sonNetlik   |   ${_ozet()}${_hata.isEmpty ? '' : '\n$_hata'}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
            ),
          )
          else if (_hata.isNotEmpty)
            Container(
              width: double.infinity,
              color: Colors.red.shade800,
              padding: const EdgeInsets.all(6),
              child: Text(_hata, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
            ),
          Expanded(
            flex: 3,
            child: _metinGoster
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(8),
                    child: Text(_metin.isEmpty ? '(metin yok)' : _metin, style: const TextStyle(fontSize: 15)),
                  )
                : _tabloGorunumu(),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
              SoruDugmesi(key: _soruDugmesi, komut: _komut, urun: _sorulanUrun, cevaplandi: _cevapKaydet),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: RenkliDugme(
                        simge: Icons.save_alt, yazi: 'Kaydet', renkler: Renk.yardim, dokun: _kaydet),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _ses.hazirlaniyor,
                      builder: (context, mesgul, _) => RenkliDugme(
                        simge: Icons.volume_up,
                        yazi: 'Dinle',
                        renkler: Renk.dinle,
                        mesgul: mesgul,
                        dokun: mesgul || _dinlenecek.isEmpty ? null : () => _oku(_dinlenecek),
                      ),
                    ),
                  ),
                ],
              ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kameradan gelen BGRA kareyi dik (portre) RGB görüntüye çevirir; istenirse yalnız çerçeve bölgesini alır.
/// iPhone arka kamerası kareyi yatay verir (sensör yönü 90°), saat yönünde 90° döndürülür.
RgbGoruntu kareyiCevir(CameraImage k, int donus, Rect? bolge) {
  final p = k.planes.first;
  final b = p.bytes, adim = p.bytesPerRow;
  final w = k.width, h = k.height;
  // iOS kamera eklentisi kareyi zaten dik (portre) veriyor; sensör yönü yine 90° görünüyor.
  // Dik kareyi bir daha döndürmek yazıyı yan yatırıyordu (iPhone denemesi: içindekiler okunamadı).
  if (h > w) donus = 0;
  final dik = donus == 90 || donus == 270;
  final pw = dik ? h : w, ph = dik ? w : h;
  var x0 = 0, y0 = 0, x1 = pw, y1 = ph;
  if (bolge != null) {
    x0 = (bolge.left * pw).round();
    y0 = (bolge.top * ph).round();
    x1 = (bolge.right * pw).round();
    y1 = (bolge.bottom * ph).round();
  }
  final ow = x1 - x0, oh = y1 - y0;
  final c = Uint8List(ow * oh * 3);
  var o = 0;
  for (var yo = 0; yo < oh; yo++) {
    final py = yo + y0;
    for (var xo = 0; xo < ow; xo++) {
      final px = xo + x0;
      int sx, sy;
      switch (donus) {
        case 90:
          sx = py;
          sy = h - 1 - px;
        case 270:
          sx = w - 1 - py;
          sy = px;
        case 180:
          sx = w - 1 - px;
          sy = h - 1 - py;
        default:
          sx = px;
          sy = py;
      }
      final i = sy * adim + sx * 4; // B, G, R, A
      c[o++] = b[i + 2];
      c[o++] = b[i + 1];
      c[o++] = b[i];
    }
  }
  return RgbGoruntu(c, ow, oh);
}

/// Karenin seyrek gri örneği (yaklaşık 36 x 64 nokta); art arda iki karenin farkı hareketi verir.
Uint8List seyrekGri(RgbGoruntu g) {
  final w = g.genislik, h = g.yukseklik, v = g.veri;
  final adim = (w / 36).ceil().clamp(1, 1 << 20);
  final out = BytesBuilder(copy: false);
  for (var y = adim ~/ 2; y < h; y += adim) {
    for (var x = adim ~/ 2; x < w; x += adim) {
      final i = (y * w + x) * 3;
      out.addByte((v[i] + v[i + 1] + v[i + 2]) ~/ 3);
    }
  }
  return out.takeBytes();
}

/// Netlik puanı: gri görüntüde Laplace değerlerinin varyansı (seyrek örneklenmiş, birkaç ms).
/// Bulanık karede düşük çıkar, ama az yazılı düz yüzeyde de düşük çıkıyor: market denemesinde işe yarar
/// karelerin (raf etiketi 18, ön yüz 4-9) puanı bulanık karelerle aynı aralıktaydı. Bu yüzden kare atlamak
/// için kullanılmıyor; yalnız gösterilip kaydediliyor.
double netlik(RgbGoruntu g) {
  final w = g.genislik, h = g.yukseklik, v = g.veri;
  final adim = (w / 360).ceil().clamp(1, 1 << 20); // ~360 örnek genişlik
  double gri(int x, int y) {
    final i = (y * w + x) * 3;
    return (v[i] + v[i + 1] + v[i + 2]) / 3.0;
  }

  var toplam = 0.0, kare = 0.0;
  var n = 0;
  for (var y = adim; y < h - adim; y += adim) {
    for (var x = adim; x < w - adim; x += adim) {
      // Komşular 1 piksel uzaklıkta: odak bulanıklığı ince ayrıntıyı (1-2 px) siler.
      final l = 4 * gri(x, y) - gri(x - 1, y) - gri(x + 1, y) - gri(x, y - 1) - gri(x, y + 1);
      toplam += l;
      kare += l * l;
      n++;
    }
  }
  if (n == 0) return 0;
  final ort = toplam / n;
  return kare / n - ort * ort;
}
