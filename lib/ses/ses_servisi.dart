// Uygulamanın tek seslendirme servisi: canlı ekran ve Ürünlerim sayfası aynı modeli ve çalıcıyı kullanır.
// Model ilk okumada yüklenir (açılışta yüklenince kamera okumasıyla işlemciyi paylaşıyordu).
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../ayarlar.dart';
import '../cihaz.dart';
import 'antalia_ses.dart';
import 'ses_hesap.dart';

class SesServisi {
  SesServisi._();
  static final ornek = SesServisi._();

  Future<AntaliaSes>? _model;
  VideoPlayerController? _calar;
  int _no = 0;
  int _istek = 0; // en son okuma isteği; yenisi gelince ya da durdurulunca eskisi çalınmaz
  Future<void> _sira = Future.value();

  /// Hazır ses dosyaları: yönlendirme sözleri hep aynı, her seferinde yeniden hesaplanmasın.
  final Map<String, File> _onbellek = {};

  /// En son okunan cevap ya da özet ("tekrar söyle"); hazır yönlendirme sözleri sayılmaz.
  String sonMetin = '';

  /// Şu an ses çalıyor mu? Parçalı okumada iki parça arasındaki kısa boşluk da çalıyor sayılır (mikrofon cevabın
  /// ortasında açılmasın).
  bool get caliyor => _zincir || (_calar?.value.isPlaying ?? false);
  bool _zincir = false;

  /// Ses hazırlanırken true (canlı ekran bu sırada kamera karelerini okumaz).
  final hazirlaniyor = ValueNotifier<bool>(false);

  /// Metni seslendirip çalar; dönen Future ses çalmaya başlayınca biter. [log] verilirse süreler oraya yazılır.
  /// Uzun metin parça parça hazırlanır: ilk parça çalarken sonraki hesaplanır (uzun cevap ~3 kat erken başlar).
  /// Yeni istek gelince ya da durdurulunca eskisi kesilir. [sakla]: kısa, tekrarlanan sözlerin sesi saklanır.
  Future<void> oku(String metin, {IOSink? log, bool sakla = false}) {
    if (metin.isEmpty) return Future.value();
    if (!sakla) sonMetin = metin;
    final istek = ++_istek;
    final basladi = Completer<void>();
    final is_ = _sira.then((_) => _oku(metin, istek, log, sakla, basladi));
    _sira = is_.catchError((_) {});
    is_.then((_) {
      if (!basladi.isCompleted) basladi.complete();
    }, onError: (Object e, StackTrace st) {
      if (!basladi.isCompleted) basladi.completeError(e, st);
    });
    return basladi.future;
  }

  Future<VideoPlayerController> _hazirla(Float32List ses) async {
    final dosya = File('${(await getTemporaryDirectory()).path}/ses_${_no++}.wav');
    await dosya.writeAsBytes(wavBaytlari(ses));
    final c = VideoPlayerController.file(dosya);
    await c.initialize();
    return c;
  }

  Future<void> _cal(VideoPlayerController c, int istek) async {
    final eski = _calar;
    _calar = c;
    await eski?.dispose();
    if (istek == _istek) {
      await c.setPlaybackSpeed(Ayarlar.ornek.hiz);
      await c.play();
    }
  }

  Future<void> _oku(String metin, int istek, IOSink? log, bool sakla, Completer<void> basladi) async {
    if (istek != _istek) return;
    hazirlaniyor.value = true;
    try {
      await _calar?.pause();
      final hazir = _onbellek[metin];
      if (hazir != null && hazir.existsSync()) {
        final c = VideoPlayerController.file(hazir);
        await c.initialize();
        hazirlaniyor.value = false;
        return _cal(c, istek);
      }
      final sw = Stopwatch()..start();
      final model = await (_model ??= AntaliaSes.yukle());
      final tum = BytesBuilder(copy: false);
      int? ilkMs;
      var parca = 0;
      VideoPlayerController? sonraki;
      await for (final w in model.akis(metin)) {
        if (istek != _istek) break; // susturuldu ya da yeni söz geldi: kalanı hesaplanmaz
        parca++;
        if (sakla) tum.add(w.buffer.asUint8List(w.offsetInBytes, w.lengthInBytes));
        sonraki = await _hazirla(w);
        if (ilkMs == null) {
          ilkMs = sw.elapsedMilliseconds;
          _zincir = true;
        } else {
          while (istek == _istek && (_calar?.value.isPlaying ?? false)) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          if (istek != _istek) break;
        }
        await _cal(sonraki, istek);
        sonraki = null;
        if (!basladi.isCompleted) basladi.complete();
      }
      await sonraki?.dispose();
      if (sakla && istek == _istek) {
        final b = tum.takeBytes();
        final f = File('${(await getTemporaryDirectory()).path}/ses_${_no++}.wav');
        await f.writeAsBytes(wavBaytlari(b.buffer.asFloat32List(b.offsetInBytes, b.length ~/ 4)));
        _onbellek[metin] = f;
      }
      log?.writeln(jsonEncode({
        'zaman': DateTime.now().toIso8601String(),
        'seslendirme': metin,
        'hesap_ms': sw.elapsedMilliseconds,
        'ilk_ses_ms': ilkMs, // konuşmanın başlaması (ilk parça hazır)
        'parca': parca,
        'cihaz': cihazAdi,
      }));
    } finally {
      _zincir = false;
      hazirlaniyor.value = false;
    }
  }

  /// Çalan ses bitene kadar bekler (onay sorusundan sonra mikrofon açılmadan önce). Susturulduysa false.
  Future<bool> bitmesiniBekle() async {
    final istek = _istek;
    final sure = Stopwatch()..start();
    while (istek == _istek && caliyor && sure.elapsed < const Duration(seconds: 60)) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    return istek == _istek;
  }

  /// Çalanı susturur; hazırlanmakta olan ses de çalınmaz (mikrofon dinlerken uygulama konuşmasın).
  Future<void> durdur() async {
    _istek++;
    await _calar?.pause();
  }
}
