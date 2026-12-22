// Antalia-2 Mini ile telefonda Türkçe seslendirme: metin -> 48 kHz ses.
//
//   ham metin --metin_duzelt--> model metni --parcala--> parçalar, her parça için:
//     kodlar --metin.onnx--> h, log süre --sureler/kareyeYay--> cond (T, 192)
//     cond + gürültü --akustik.onnx (8 adım, cfg 2)--> log-mel (128, T) --vocoder.onnx--> ses
//     ses --kenarlariKes--> (+ sessizlik) --CikisZinciri--> çıkış
//
// Sinir ağı dışındaki her adım ses_hesap.dart'ta ve Python ile aynı sonucu verdiği test edildi.
// Modeller: tts_dene/antalia_onnx.py ile Antalia-2 Mini'den (Apache-2.0) çevrildi; aynı tohumla PyTorch
// sürümüyle aynı sesi veriyor (SNR > 43 dB).
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'metin_duzelt.dart';
import 'ses_hesap.dart';

class Seslendirme {
  final Float32List ses; // 48 kHz, [-1, 1]
  final String modelMetni;
  final int sureMs; // hesaplama süresi
  Seslendirme(this.ses, this.modelMetni, this.sureMs);
  double get saniye => ses.length / ornekleme;
}

class AntaliaSes {
  final OrtSession _metin, _akustik, _vocoder;
  AntaliaSes._(this._metin, this._akustik, this._vocoder);

  static Future<AntaliaSes> yukle({int cekirdek = 4}) async {
    final ort = OnnxRuntime();
    final secenek = OrtSessionOptions(intraOpNumThreads: cekirdek, providers: [OrtProvider.CPU]);
    Future<OrtSession> ac(String ad) => ort.createSessionFromAsset('assets/ses/$ad.onnx', options: secenek);
    return AntaliaSes._(await ac('metin'), await ac('akustik'), await ac('vocoder'));
  }

  Future<void> kapat() async {
    await _metin.close();
    await _akustik.close();
    await _vocoder.close();
  }

  /// Aynı metin ve tohum her zaman aynı sesi verir (Python Antalia.say(metin, seed=tohum) ile aynı).
  Future<Seslendirme> seslendir(String metin, {int tohum = 0}) async {
    final sw = Stopwatch()..start();
    final out = BytesBuilder(copy: false);
    await for (final w in akis(metin, tohum: tohum)) {
      out.add(w.buffer.asUint8List(w.offsetInBytes, w.lengthInBytes));
    }
    final b = out.takeBytes();
    return Seslendirme(b.buffer.asFloat32List(b.offsetInBytes, b.length ~/ 4), modelMetni(metin), sw.elapsedMilliseconds);
  }

  /// Sesi parça parça verir: ilk parça (en çok 80 harf) hazır olunca çalınmaya başlanabilir. Parçalar art arda
  /// eklenince [seslendir] ile aynı sesi verir.
  Stream<Float32List> akis(String metin, {int tohum = 0}) async* {
    final parcalar = parcala(modelMetni(metin));
    final rastgele = TorchRastgele(tohum);
    final zincir = CikisZinciri();
    for (var i = 0; i < parcalar.length; i++) {
      var w = await _parca(parcalar[i], rastgele);
      if (i < parcalar.length - 1) w = Float32List.fromList([...w, ...sessizlik(parcalar[i])]);
      yield zincir(w);
    }
  }

  /// Metin kaç parçada seslendirilir.
  static int parcaSayisi(String metin) => parcala(modelMetni(metin)).length;

  Future<Float32List> _parca(String parca, TorchRastgele rastgele) async {
    final g = parcaGirdisi(parca);
    final ids = await OrtValue.fromList(Int64List.fromList(g.kodlar), [1, g.kodlar.length]);
    final m = await _metin.run({'ids': ids});
    final h = await _f32(m['h']!), logd = await _f32(m['logd']!);
    await _birak([ids, ...m.values]);

    final s = sureler(g, logd);
    final cond = await OrtValue.fromList(kareyeYay(h, s.harfSirasi), [1, s.toplam, metinBoyu]);
    final gur = await OrtValue.fromList(gurultu(rastgele, s.toplam), [1, s.toplam ~/ yigin, melBoyu * yigin]);
    final a = await _akustik.run({'cond': cond, 'gurultu': gur});
    final v = await _vocoder.run({'mel': a['mel']!});
    final ham = await _f32(v['ses']!);
    await _birak([cond, gur, ...a.values, ...v.values]);

    final n = s.toplam * hop;
    return kenarlariKes(ham.length > n ? Float32List.sublistView(ham, 0, n) : ham, s.aralik!);
  }

  static Future<Float32List> _f32(OrtValue v) async {
    final l = await v.asFlattenedList();
    return l is Float32List ? l : Float32List.fromList([for (final x in l) (x as num).toDouble()]);
  }

  static Future<void> _birak(Iterable<OrtValue> l) async {
    for (final v in l) {
      await v.dispose();
    }
  }
}
