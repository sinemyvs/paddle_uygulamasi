// Konuşma bekçisi: Silero VAD (konuşma algılayıcı) olasılıklarına bakarak
//   - konuşma başlamadan önceki dış sesi tanımaya vermez (başlangıçtan önceki 0.5 sn hariç),
//   - kullanıcı susunca (0.8 sn) dinlemeyi kendiliğinden bitirir, sondaki dış sesi vermez,
//   - 5 sn hiç konuşma olmazsa "sessiz kaldı" der, en çok 10 sn dinler.
// Görme engelli kullanıcı ikinci kez dokunmak zorunda kalmaz. Python karşılığı: stt_dene/seda_referans.py
// (bekci); orada gürültülü 24 soruda tanıma 20/24'ten 22/24'e çıktı.
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

const int vadKare = 512; // 32 ms
const int vadBaglam = 64; // her kareye önceki karenin son 64 örneği eklenir
const double konusmaEsigi = 0.5;
const int baslamaKare = 8; // 0.26 sn üst üste konuşma -> başladı
const int onPayKare = 16; // başlangıçtan önceki 0.51 sn de verilir (ilk hece kesilmesin)
const int bitisKare = 25; // 0.8 sn sessizlik -> bitti
const int sonPayKare = 12; // bitişte sessizliğin ilk 0.38 sn'si verilir (son hece kesilmesin)
const int beklemeKare = 156; // 5 sn konuşma yoksa -> sessiz
const int enUzunKare = 312; // en çok 10 sn

enum BekciDurumu { devam, bitti, sessiz, sure }

class KonusmaBekcisi {
  final List<int> _tampon = [];
  final List<int> _sessiz = [];
  int _ustUste = 0, _n = 0;
  bool basladi = false;

  /// Tanımaya verilen toplam kare sayısı.
  int verilenKare = 0;
  BekciDurumu durum = BekciDurumu.devam;

  /// Sıradaki karenin konuşma olasılığı. Tanımaya şimdi verilecek karelerin numaralarını döner.
  List<int> kare(double p) => _say(_kare(p));

  List<int> _say(List<int> r) {
    verilenKare += r.length;
    return r;
  }

  List<int> _kare(double p) {
    if (durum != BekciDurumu.devam) return const [];
    final i = _n++;
    if (i + 1 >= enUzunKare) {
      durum = BekciDurumu.sure;
      return _son();
    }
    if (!basladi) {
      _tampon.add(i);
      if (_tampon.length > baslamaKare + onPayKare) _tampon.removeAt(0);
      _ustUste = p >= konusmaEsigi ? _ustUste + 1 : 0;
      if (_ustUste >= baslamaKare) {
        basladi = true;
        final r = List.of(_tampon);
        _tampon.clear();
        return r;
      }
      if (i + 1 >= beklemeKare) durum = BekciDurumu.sessiz;
      return const [];
    }
    if (p >= konusmaEsigi) {
      final r = [..._sessiz, i];
      _sessiz.clear();
      return r;
    }
    _sessiz.add(i);
    if (_sessiz.length >= bitisKare) {
      durum = BekciDurumu.bitti;
      return _son();
    }
    return const [];
  }

  /// Dinleme dışarıdan bitirilince (dokunma): kalan son pay.
  List<int> bitir() {
    if (durum != BekciDurumu.devam) return const [];
    durum = BekciDurumu.bitti;
    return _say(_son());
  }

  List<int> _son() {
    final r = basladi ? _sessiz.take(sonPayKare).toList() : <int>[];
    _sessiz.clear();
    return r;
  }
}

/// [baglam] (64) + [kare] (512) -> modele giren 576 örnek.
Float32List vadGirdisi(Float32List baglam, Float32List kare) =>
    Float32List(vadBaglam + vadKare)
      ..setAll(0, baglam)
      ..setAll(vadBaglam, kare);

/// Silero VAD v6 (assets/stt/vad.onnx, sr=16000 sabit). Her konuşma için yeni [VadAkis].
class Vad {
  final OrtSession _s;
  Vad._(this._s);

  static Future<Vad> yukle() async {
    final s = await OnnxRuntime().createSessionFromAsset('assets/stt/vad.onnx',
        options: OrtSessionOptions(intraOpNumThreads: 1, providers: [OrtProvider.CPU]));
    return Vad._(s);
  }

  VadAkis akis() => VadAkis._(_s);
}

class VadAkis {
  final OrtSession _s;
  Float32List _baglam = Float32List(vadBaglam);
  OrtValue? _durum;
  VadAkis._(this._s);

  Future<double> olasilik(Float32List kare) async {
    _durum ??= await OrtValue.fromList(Float32List(2 * 128), [2, 1, 128]);
    final x = await OrtValue.fromList(vadGirdisi(_baglam, kare), [1, vadBaglam + vadKare]);
    final o = await _s.run({'input': x, 'state': _durum!});
    final p = (await o['output']!.asFlattenedList()).first as num;
    await x.dispose();
    await o['output']!.dispose();
    await _durum!.dispose();
    _durum = o['stateN'];
    _baglam = Float32List.sublistView(kare, vadKare - vadBaglam);
    return p.toDouble();
  }

  Future<void> kapat() async {
    await _durum?.dispose();
    _durum = null;
  }
}
