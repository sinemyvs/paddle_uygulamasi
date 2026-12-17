// Sesli soru: mikrofon (16 kHz PCM) -> seda-v0.2-tiny -> yazı. Uygulamanın tek dinleme servisi.
// Her soru, sonradan karşılaştırma yapabilmek için kayıt klasörüne WAV olarak, sonucu da
// soru_log.jsonl'a yazılır (bunlar "Dosyaları gönder (zip)" ile birlikte gelir).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../ses/ses_servisi.dart';
import 'seda_hesap.dart';
import 'seda_tanima.dart';

class SoruServisi {
  SoruServisi._();
  static final ornek = SoruServisi._();

  static const enUzunSn = 10; // unutulursa dinleme kendiliğinden biter

  Future<SedaTanima>? _model;
  final _kayitci = AudioRecorder();
  SedaAkis? _akis;
  StreamSubscription<Uint8List>? _abone;
  Completer<void>? _akisBitti;
  final _ham = BytesBuilder(copy: false);
  int? _artik; // tek kalan bayt (PCM örneği iki parçaya bölünürse)
  Timer? _zamanlayici;
  final _sure = Stopwatch();

  /// Dinlerken true.
  final dinliyor = ValueNotifier<bool>(false);

  /// Dinlerken o ana kadar anlaşılan yazı.
  final canliMetin = ValueNotifier<String>('');

  /// Modeli önceden yükler (sayfa açılınca çağrılabilir).
  Future<void> hazirla() async {
    await (_model ??= SedaTanima.yukle());
  }

  /// Dinlemeye başlar. Mikrofon izni yoksa false döner.
  Future<bool> baslat({VoidCallback? sureDoldu}) async {
    if (dinliyor.value) return true;
    if (!await _kayitci.hasPermission()) return false;
    await SesServisi.ornek.durdur();
    final model = await (_model ??= SedaTanima.yukle());
    _akis = model.akis();
    _ham.clear();
    _artik = null;
    canliMetin.value = '';
    _akisBitti = Completer<void>();
    final akim = await _kayitci.startStream(
        const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: ornekleme, numChannels: 1));
    _sure
      ..reset()
      ..start();
    dinliyor.value = true;
    _abone = akim.listen(_geldi, onDone: () => _akisBitti?.complete(), onError: (_) => _akisBitti?.complete());
    _zamanlayici = Timer(const Duration(seconds: enUzunSn), () => sureDoldu?.call());
    return true;
  }

  void _geldi(Uint8List b) {
    var parca = b;
    if (_artik != null) {
      parca = Uint8List.fromList([_artik!, ...b]);
      _artik = null;
    }
    if (parca.length.isOdd) {
      _artik = parca.last;
      parca = Uint8List.sublistView(parca, 0, parca.length - 1);
    }
    _ham.add(parca);
    final a = _akis;
    if (a == null) return;
    a.ekle(pcm16(parca)).then((_) {
      if (identical(a, _akis)) canliMetin.value = a.metin;
    });
  }

  /// Dinlemeyi bitirir, anlaşılan yazıyı döner (boş olabilir).
  Future<String> bitir() async {
    if (!dinliyor.value) return '';
    _zamanlayici?.cancel();
    await _kayitci.stop();
    await _akisBitti?.future.timeout(const Duration(seconds: 1), onTimeout: () {});
    await _abone?.cancel();
    _sure.stop();
    final konusma = _sure.elapsedMilliseconds;
    final a = _akis!;
    final bekleme = Stopwatch()..start();
    String metin;
    try {
      metin = await a.bitir();
    } finally {
      _akis = null;
      dinliyor.value = false;
    }
    canliMetin.value = metin;
    await _kaydet(metin, konusma, bekleme.elapsedMilliseconds, a);
    return metin;
  }

  Future<void> _kaydet(String metin, int konusmaMs, int beklemeMs, SedaAkis a) async {
    try {
      final klasor = await getApplicationDocumentsDirectory();
      final z = DateTime.now();
      String iki(int x) => x.toString().padLeft(2, '0');
      final ad = 'soru_${z.year}${iki(z.month)}${iki(z.day)}_${iki(z.hour)}${iki(z.minute)}${iki(z.second)}.wav';
      final pcm = _ham.takeBytes();
      await File('${klasor.path}/$ad').writeAsBytes(_wav16k(pcm));
      await File('${klasor.path}/soru_log.jsonl').writeAsString(
          '${jsonEncode({
            'zaman': z.toIso8601String(),
            'dosya': ad,
            'anlasilan': metin,
            'ses_sn': double.parse((pcm.length / 2 / ornekleme).toStringAsFixed(2)),
            'basili_ms': konusmaMs,
            'bitis_bekleme_ms': beklemeMs, // bıraktıktan sonra yazının gelmesi
            'hesap_ms': a.hesapMs, // toplam model süresi
            'parca': a.parcaSayisi,
            'model': 'seda-v0.2-tiny c32 greedy',
            'cihaz': 'iPhone 15',
          })}\n',
          mode: FileMode.append);
    } catch (_) {
      // kayıt yazılamazsa soru yine de cevaplanır
    }
  }

  static Uint8List _wav16k(Uint8List pcm) {
    final b = ByteData(44);
    void yaz(int o, String s) {
      for (var i = 0; i < 4; i++) {
        b.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    yaz(0, 'RIFF');
    b.setUint32(4, 36 + pcm.length, Endian.little);
    yaz(8, 'WAVE');
    yaz(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little);
    b.setUint16(22, 1, Endian.little);
    b.setUint32(24, ornekleme, Endian.little);
    b.setUint32(28, ornekleme * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    yaz(36, 'data');
    b.setUint32(40, pcm.length, Endian.little);
    return Uint8List.fromList([...b.buffer.asUint8List(), ...pcm]);
  }
}
