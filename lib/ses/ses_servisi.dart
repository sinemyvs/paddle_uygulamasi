// Uygulamanın tek seslendirme servisi: canlı ekran ve Ürünlerim sayfası aynı modeli ve çalıcıyı kullanır.
// Model ilk okumada yüklenir (açılışta yüklenince kamera okumasıyla işlemciyi paylaşıyordu).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'antalia_ses.dart';
import 'ses_hesap.dart';

class SesServisi {
  SesServisi._();
  static final ornek = SesServisi._();

  Future<AntaliaSes>? _model;
  VideoPlayerController? _calar;
  int _no = 0;

  /// Ses hazırlanırken true (canlı ekran bu sırada kamera karelerini okumaz).
  final hazirlaniyor = ValueNotifier<bool>(false);

  /// Metni seslendirip çalar. [log] verilirse hesap süresi oraya yazılır (telefon hız ölçümü).
  Future<void> oku(String metin, {IOSink? log}) async {
    if (metin.isEmpty || hazirlaniyor.value) return;
    hazirlaniyor.value = true;
    try {
      await _calar?.pause();
      final model = await (_model ??= AntaliaSes.yukle());
      final s = await model.seslendir(metin);
      final dosya = File('${(await getTemporaryDirectory()).path}/ses_${_no++}.wav');
      await dosya.writeAsBytes(wavBaytlari(s.ses));
      log?.writeln(jsonEncode({
        'zaman': DateTime.now().toIso8601String(),
        'seslendirme': metin,
        'model_metni': s.modelMetni,
        'hesap_ms': s.sureMs,
        'ses_sn': double.parse(s.saniye.toStringAsFixed(2)),
        'cihaz': 'iPhone 15',
      }));
      final eski = _calar;
      final c = VideoPlayerController.file(dosya);
      await c.initialize();
      _calar = c;
      await eski?.dispose();
      hazirlaniyor.value = false;
      await c.play();
    } finally {
      hazirlaniyor.value = false;
    }
  }

  Future<void> durdur() async => _calar?.pause();
}
