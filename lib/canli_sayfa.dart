// Canlı kamera (1. sürüm): kamera açık kalır, bir kare okunurken gelen kareler atlanır, hep en son kare okunur.
// Ekranda: okunan satırlar, son karenin süresi ve özet (medyan, p95, 500 ms'yi aşan oran).
// "Kaydet" bütün kare sürelerini CSV olarak Dosyalar > paddle_ocr klasörüne yazar.
// Tablo (alanlar) ve sesli cevap sonraki sürümde.
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'ocr/paddle_ocr.dart';

class CanliSayfa extends StatefulWidget {
  const CanliSayfa({super.key});

  @override
  State<CanliSayfa> createState() => _CanliSayfaState();
}

class _Olcum {
  final int toplamMs, cevirmeMs, detMs, recMs, kutu, satir;
  final String ayar;
  _Olcum(this.toplamMs, this.cevirmeMs, this.detMs, this.recMs, this.kutu, this.satir, this.ayar);
}

class _CanliSayfaState extends State<CanliSayfa> {
  static const int sinirMs = 500; // Seçim kuralı: canlı modda kare başına en fazla 0,5 sn
  /// Okuma çerçevesi (görüntünün oranı olarak). Yalnız bu bölge okunur.
  static const Rect cerceve = Rect.fromLTRB(0.06, 0.25, 0.94, 0.75);

  String _boy = 'tiny';
  int _limit = 640;
  String _saglayici = 'CPU';
  // Varsayılan: bütün kare okunur. Görme engelli kullanıcı sarı çerçeveyi göremez; çerçeve yalnız
  // "ortayı okumak ne kadar hızlandırır" denemesi için. Yönlendirme sesle/titreşimle yapılacak.
  bool _cerceveAcik = false;

  CameraController? _kamera;
  PaddleOcr? _ocr;
  bool _mesgul = false;
  String _hata = '';
  String _metin = '';
  int _sonMs = 0;
  final List<_Olcum> _olcumler = [];

  @override
  void initState() {
    super.initState();
    _baslat();
  }

  Future<void> _baslat() async {
    try {
      _ocr = await PaddleOcr.yukle(_boy, limit: _limit, saglayici: _saglayici);
      final kameralar = await availableCameras();
      final arka = kameralar.firstWhere((k) => k.lensDirection == CameraLensDirection.back,
          orElse: () => kameralar.first);
      final k = CameraController(arka, ResolutionPreset.high,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.bgra8888);
      await k.initialize();
      await k.startImageStream(_kareGeldi);
      if (!mounted) return;
      setState(() => _kamera = k);
    } catch (e) {
      setState(() => _hata = 'Başlatılamadı: $e');
    }
  }

  Future<void> _modeliDegistir() async {
    _mesgul = true; // geçiş sırasında kare işlenmesin
    try {
      await _ocr?.kapat();
      _ocr = await PaddleOcr.yukle(_boy, limit: _limit, saglayici: _saglayici);
      setState(_olcumler.clear);
    } catch (e) {
      setState(() => _hata = 'Model yüklenemedi: $e');
    } finally {
      _mesgul = false;
    }
  }

  Future<void> _kareGeldi(CameraImage kare) async {
    final ocr = _ocr, kamera = _kamera;
    if (_mesgul || ocr == null || kamera == null) return;
    _mesgul = true;
    try {
      final sw = Stopwatch()..start();
      final g = kareyiCevir(kare, kamera.description.sensorOrientation, _cerceveAcik ? cerceve : null);
      final cevirme = sw.elapsedMilliseconds;
      final satirlar = await ocr.oku(g);
      final toplam = sw.elapsedMilliseconds;
      if (!mounted) return;
      setState(() {
        _sonMs = toplam;
        _metin = satirlar.map((s) => s.metin).join('\n');
        _olcumler.add(_Olcum(toplam, cevirme, ocr.sonSure['det_ms'] ?? 0, ocr.sonSure['rec_ms'] ?? 0,
            ocr.sonSure['kutu_sayisi'] ?? 0, satirlar.length,
            '$_boy;$_limit;$_saglayici;${_cerceveAcik ? 'cerceve' : 'tam'};${g.genislik}x${g.yukseklik}'));
      });
    } catch (e) {
      if (mounted) setState(() => _hata = 'Kare hatası: $e');
    } finally {
      _mesgul = false;
    }
  }

  Future<void> _kaydet() async {
    final klasor = await getApplicationDocumentsDirectory();
    final zaman = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final dosya = File('${klasor.path}/canli_olcum_$zaman.csv');
    final b = StringBuffer('kare_no;toplam_ms;cevirme_ms;det_ms;rec_ms;kutu;satir;model;limit;saglayici;bolge;boyut;cihaz\n');
    for (var i = 0; i < _olcumler.length; i++) {
      final o = _olcumler[i];
      b.writeln('${i + 1};${o.toplamMs};${o.cevirmeMs};${o.detMs};${o.recMs};${o.kutu};${o.satir};${o.ayar};iPhone 15');
    }
    await dosya.writeAsString(b.toString());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${_olcumler.length} kare kaydedildi. Dosyalar > iPhone\'umda > paddle_ocr')));
  }

  @override
  void dispose() {
    _kamera?.stopImageStream().catchError((_) {});
    _kamera?.dispose();
    _ocr?.kapat();
    super.dispose();
  }

  String _ozet() {
    if (_olcumler.isEmpty) return 'henüz ölçüm yok';
    final s = _olcumler.map((o) => o.toplamMs).toList()..sort();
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

  @override
  Widget build(BuildContext context) {
    final k = _kamera;
    return Scaffold(
      appBar: AppBar(title: const Text('Canlı'), actions: [
        IconButton(
            tooltip: 'Çerçeve',
            icon: Icon(_cerceveAcik ? Icons.crop_free : Icons.fullscreen),
            onPressed: () => setState(() {
                  _cerceveAcik = !_cerceveAcik;
                  _olcumler.clear();
                })),
        IconButton(tooltip: 'Sıfırla', icon: const Icon(Icons.restart_alt), onPressed: () => setState(_olcumler.clear)),
        IconButton(tooltip: 'Kaydet', icon: const Icon(Icons.save), onPressed: _olcumler.isEmpty ? null : _kaydet),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Wrap(spacing: 12, children: [
            _secim(_boy, {'tiny': 'tiny', 'small': 'small'}, (v) => _boy = v),
            _secim(_limit, {480: '480 px', 640: '640 px', 960: '960 px'}, (v) => _limit = v),
            _secim(_saglayici, {'CPU': 'CPU', 'CoreML': 'CoreML'}, (v) => _saglayici = v),
          ]),
        ),
        Expanded(
          flex: 3,
          child: k == null
              ? Center(child: _hata.isEmpty ? const CircularProgressIndicator() : Text(_hata))
              : Center(
                  child: CameraPreview(
                    k,
                    child: LayoutBuilder(
                      builder: (context, alan) => Stack(children: [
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
                      ]),
                    ),
                  ),
                ),
        ),
        Container(
          width: double.infinity,
          color: _sonMs > sinirMs ? Colors.red.shade100 : Colors.green.shade100,
          padding: const EdgeInsets.all(8),
          child: Text('Son kare: $_sonMs ms   |   ${_ozet()}${_hata.isEmpty ? '' : '\n$_hata'}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        Expanded(
          flex: 2,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: Text(_metin.isEmpty ? '(metin yok)' : _metin, style: const TextStyle(fontSize: 16)),
          ),
        ),
      ]),
    );
  }
}

/// Kameradan gelen BGRA kareyi dik (portre) RGB görüntüye çevirir; istenirse yalnız çerçeve bölgesini alır.
/// iPhone arka kamerası kareyi yatay verir (sensör yönü 90°), saat yönünde 90° döndürülür.
RgbGoruntu kareyiCevir(CameraImage k, int donus, Rect? bolge) {
  final p = k.planes.first;
  final b = p.bytes, adim = p.bytesPerRow;
  final w = k.width, h = k.height;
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
