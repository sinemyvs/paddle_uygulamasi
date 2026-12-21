// Uygulamanın tek seslendirme servisi: canlı ekran ve Ürünlerim sayfası aynı modeli ve çalıcıyı kullanır.
// Model ilk okumada yüklenir (açılışta yüklenince kamera okumasıyla işlemciyi paylaşıyordu).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../ayarlar.dart';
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

  /// Şu an ses çalıyor mu?
  bool get caliyor => _calar?.value.isPlaying ?? false;

  /// Ses hazırlanırken true (canlı ekran bu sırada kamera karelerini okumaz).
  final hazirlaniyor = ValueNotifier<bool>(false);

  /// Metni seslendirip çalar. [log] verilirse hesap süresi oraya yazılır (telefon hız ölçümü).
  /// Ses hazırlanırken yeni istek gelirse sıraya girer ve yalnız en yenisi çalınır (sorunun cevabı kaybolmasın).
  /// [sakla]: kısa, tekrarlanan sözler için ses dosyası saklanır.
  Future<void> oku(String metin, {IOSink? log, bool sakla = false}) {
    if (metin.isEmpty) return Future.value();
    if (!sakla) sonMetin = metin;
    final istek = ++_istek;
    final is_ = _sira.then((_) => _oku(metin, istek, log, sakla));
    _sira = is_.catchError((_) {});
    return is_;
  }

  Future<void> _oku(String metin, int istek, IOSink? log, bool sakla) async {
    if (istek != _istek) return;
    hazirlaniyor.value = true;
    try {
      await _calar?.pause();
      var dosya = _onbellek[metin];
      if (dosya == null || !dosya.existsSync()) {
        final model = await (_model ??= AntaliaSes.yukle());
        final s = await model.seslendir(metin);
        dosya = File('${(await getTemporaryDirectory()).path}/ses_${_no++}.wav');
        await dosya.writeAsBytes(wavBaytlari(s.ses));
        if (sakla) _onbellek[metin] = dosya;
        log?.writeln(jsonEncode({
          'zaman': DateTime.now().toIso8601String(),
          'seslendirme': metin,
          'model_metni': s.modelMetni,
          'hesap_ms': s.sureMs,
          'ses_sn': double.parse(s.saniye.toStringAsFixed(2)),
          'cihaz': 'iPhone 15',
        }));
      }
      final eski = _calar;
      final c = VideoPlayerController.file(dosya);
      await c.initialize();
      _calar = c;
      await eski?.dispose();
      hazirlaniyor.value = false;
      if (istek == _istek) {
        await c.setPlaybackSpeed(Ayarlar.ornek.hiz);
        await c.play();
      }
    } finally {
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
