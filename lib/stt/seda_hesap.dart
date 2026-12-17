// seda-v0.2-tiny (Türkçe konuşma tanıma) için sinir ağı dışındaki hesaplar.
//
//   16 kHz ses --Fbank--> 80 boyutlu log-mel kareler (10 ms)
//   77 kare (0.64 sn + bağlam) --encoder.onnx--> 32 çıktı karesi, her 64 karede bir
//   her çıktı karesi --joiner + decoder (greedy)--> jetonlar --Jetonlar.metin--> yazı
//
// Hepsi resmi sherpa-onnx'in yaptığının aynısı; Python karşılığı stt_dene/seda_referans.py, orada
// sherpa-onnx ile aynı sonucu verdiği, burada da Python ile aynı sonucu verdiği test edildi.
import 'dart:math' as math;
import 'dart:typed_data';

const int ornekleme = 16000;
const int pencere = 400; // 25 ms
const int kayma = 160; // 10 ms
const int fftBoyu = 512;
const int melSayisi = 80;
const int parcaKare = 77; // encoder'a bir seferde giren kare (metadata T)
const int parcaKayma = 64; // parçalar arası kayma (metadata decode_chunk_len), 0.64 sn
const int baglam = 2; // decoder bağlam boyu
const int bos = 0, bilinmeyen = 2; // <blk>, <unk>
const double sonSessizlikSn = 1.0; // konuşma bitince eklenen sessizlik (model kartındaki ölçüm gibi)

// ---------------------------------------------------------------- fbank
// kaldi fbank, sherpa-onnx ayarları: snip_edges=false, dither yok, DC çıkarma, ön vurgu 0.97,
// povey penceresi, 512 FFT, güç spektrumu, 80 mel (20 Hz .. 7600 Hz), log.

class _MelFiltre {
  final int bas;
  final Float64List agirlik;
  _MelFiltre(this.bas, this.agirlik);
}

final List<_MelFiltre> _melBankasi = () {
  double mel(double f) => 1127.0 * math.log(1.0 + f / 700.0);
  final lo = mel(20.0), hi = mel(ornekleme / 2 - 400.0);
  final delta = (hi - lo) / (melSayisi + 1);
  final m = [for (var k = 0; k < fftBoyu ~/ 2; k++) mel(k * ornekleme / fftBoyu)];
  return [
    for (var i = 0; i < melSayisi; i++)
      () {
        final sol = lo + i * delta, orta = lo + (i + 1) * delta, sag = lo + (i + 2) * delta;
        var ilk = -1, son = -1;
        final w = Float64List(fftBoyu ~/ 2);
        for (var k = 0; k < m.length; k++) {
          if (m[k] > sol && m[k] < sag) {
            w[k] = m[k] <= orta ? (m[k] - sol) / (orta - sol) : (sag - m[k]) / (sag - orta);
            if (ilk < 0) ilk = k;
            son = k;
          }
        }
        return _MelFiltre(ilk, Float64List.fromList(w.sublist(ilk, son + 1)));
      }(),
  ];
}();

final Float64List _povey = Float64List.fromList(
    [for (var i = 0; i < pencere; i++) math.pow(0.5 - 0.5 * math.cos(2 * math.pi * i / (pencere - 1)), 0.85).toDouble()]);

// 512 noktalı karmaşık FFT için ters bit sırası ve dönme çarpanları.
final Int32List _tersBit = () {
  final r = Int32List(fftBoyu);
  for (var i = 0, j = 0; i < fftBoyu; i++) {
    r[i] = j;
    var b = fftBoyu >> 1;
    while (j & b != 0) {
      j ^= b;
      b >>= 1;
    }
    j |= b;
  }
  return r;
}();
final Float64List _cos = Float64List.fromList([for (var i = 0; i < fftBoyu ~/ 2; i++) math.cos(2 * math.pi * i / fftBoyu)]);
final Float64List _sin = Float64List.fromList([for (var i = 0; i < fftBoyu ~/ 2; i++) math.sin(2 * math.pi * i / fftBoyu)]);

/// Gerçek girişin güç spektrumu: |FFT(x)|², 0..256 (x en fazla 512 örnek, gerisi sıfır).
Float64List gucSpektrumu(Float64List x) {
  final re = Float64List(fftBoyu), im = Float64List(fftBoyu);
  for (var i = 0; i < x.length; i++) {
    re[_tersBit[i]] = x[i];
  }
  for (var boy = 2; boy <= fftBoyu; boy <<= 1) {
    final yarim = boy >> 1, adim = fftBoyu ~/ boy;
    for (var i = 0; i < fftBoyu; i += boy) {
      for (var j = 0; j < yarim; j++) {
        final c = _cos[j * adim], s = -_sin[j * adim];
        final a = i + j, b = a + yarim;
        final tr = re[b] * c - im[b] * s, ti = re[b] * s + im[b] * c;
        re[b] = re[a] - tr;
        im[b] = im[a] - ti;
        re[a] += tr;
        im[a] += ti;
      }
    }
  }
  return Float64List.fromList([for (var k = 0; k <= fftBoyu ~/ 2; k++) re[k] * re[k] + im[k] * im[k]]);
}

const double _eps = 1.1920928955078125e-07; // float32 epsilon (kaldi log tabanı)

/// Sesi parça parça alır, hazır olan fbank karelerini hesaplar (kaldi OnlineFbank gibi).
/// Bitmeden önce bir kare, penceresi tamamen gelmiş sesin içindeyse hazırdır; bitince kalan kareler
/// sondan yansıtmayla tamamlanır. Böylece sonuç, sesin tamamı tek seferde verilmiş gibi aynı çıkar.
class Fbank {
  final List<double> _ses = [];
  final List<Float32List> kareler = [];
  bool _bitti = false;

  int get hazir => kareler.length;

  void ekle(Float32List ornekler) {
    assert(!_bitti);
    _ses.addAll(ornekler);
    _hesapla();
  }

  void bitir() {
    _bitti = true;
    _hesapla();
  }

  int _toplamKare() {
    final n = _ses.length;
    if (_bitti) return (n + kayma ~/ 2) ~/ kayma;
    // k. karenin son örneği k*160 - 120 + 400 <= n olmalı
    final son = n - (pencere - (pencere - kayma) ~/ 2);
    return son < 0 ? 0 : son ~/ kayma + 1;
  }

  void _hesapla() {
    final n = _ses.length, hedef = _toplamKare();
    final w = Float64List(pencere);
    while (kareler.length < hedef) {
      final bas = kareler.length * kayma + kayma ~/ 2 - pencere ~/ 2;
      var ort = 0.0;
      for (var i = 0; i < pencere; i++) {
        var s = bas + i;
        if (s < 0) s = -s - 1;
        if (s >= n) s = 2 * n - 1 - s;
        w[i] = _ses[s];
        ort += w[i];
      }
      ort /= pencere;
      for (var i = 0; i < pencere; i++) {
        w[i] -= ort;
      }
      for (var i = pencere - 1; i > 0; i--) {
        w[i] -= 0.97 * w[i - 1];
      }
      w[0] -= 0.97 * w[0];
      for (var i = 0; i < pencere; i++) {
        w[i] *= _povey[i];
      }
      final g = gucSpektrumu(w);
      final kare = Float32List(melSayisi);
      for (var m = 0; m < melSayisi; m++) {
        final f = _melBankasi[m];
        var e = 0.0;
        for (var k = 0; k < f.agirlik.length; k++) {
          e += f.agirlik[k] * g[f.bas + k];
        }
        kare[m] = math.log(e < _eps ? _eps : e);
      }
      kareler.add(kare);
    }
  }

  /// [bas] karesinden başlayan [parcaKare] karelik encoder girdisi (düz, 77*80).
  Float32List parca(int bas) {
    final x = Float32List(parcaKare * melSayisi);
    for (var t = 0; t < parcaKare; t++) {
      x.setAll(t * melSayisi, kareler[bas + t]);
    }
    return x;
  }
}

/// 16 bit PCM (küçük sonlu) baytları -> [-1, 1) örnekler.
Float32List pcm16(Uint8List b) {
  final v = ByteData.sublistView(b);
  final n = b.length ~/ 2;
  final r = Float32List(n);
  for (var i = 0; i < n; i++) {
    r[i] = v.getInt16(i * 2, Endian.little) / 32768.0;
  }
  return r;
}

// ---------------------------------------------------------------- encoder durumları
// streaming zipformer2: 6 yığın, katman sayıları 1,1,2,2,1,1. Her katmanın 6 önbelleği + embed_states
// + processed_lens. Şekiller modelin metadata'sından (encoder.int8.onnx).
const _katman = [1, 1, 2, 2, 1, 1];
const _solBaglam = [128, 64, 32, 16, 32, 64];
const _boyut = [128, 128, 128, 128, 128, 128];
const _cekirdek = [31, 31, 15, 15, 15, 31];
const _sorguBas = 32, _degerBas = 12, _basSayisi = 4;

/// Encoder'ın durum girdilerinin adları ve şekilleri (ONNX'teki sırayla). processed_lens int64, diğerleri float.
List<(String, List<int>)> durumSekilleri() {
  final r = <(String, List<int>)>[];
  var j = 0;
  for (var i = 0; i < _katman.length; i++) {
    for (var k = 0; k < _katman[i]; k++, j++) {
      final l = _solBaglam[i], d = _boyut[i], c = (_cekirdek[i] - 1) ~/ 2;
      r.add(('cached_key_$j', [l, 1, _sorguBas * _basSayisi]));
      r.add(('cached_nonlin_attn_$j', [1, 1, l, 3 * d ~/ 4]));
      r.add(('cached_val1_$j', [l, 1, _degerBas * _basSayisi]));
      r.add(('cached_val2_$j', [l, 1, _degerBas * _basSayisi]));
      r.add(('cached_conv1_$j', [1, d, c]));
      r.add(('cached_conv2_$j', [1, d, c]));
    }
  }
  r.add(('embed_states', [1, 128, 3, 19]));
  r.add(('processed_lens', [1]));
  return r;
}

// ---------------------------------------------------------------- greedy çözme

/// Greedy çözmenin durumu: yazılan jetonlar (başta sherpa-onnx gibi [-1, boş]) ve son decoder çıktısı.
class Cozum {
  final List<int> jetonlar = [for (var i = 0; i < baglam - 1; i++) -1, bos];
  Float32List? decoderCikti;
  List<int> get yazilan => jetonlar.sublist(baglam);
  List<int> get sonBaglam => jetonlar.sublist(jetonlar.length - baglam);
}

typedef DecoderCagir = Future<Float32List> Function(List<int> baglam);

/// [kareler] boyunca encoder kareleri için decoder çıktısı [dec] ile joiner'ı çalıştırıp her karenin
/// en yüksek puanlı jetonunu döner (toplu, tek çağrı).
typedef JoinerCagir = Future<List<int>> Function(List<Float32List> kareler, Float32List dec);

/// Bir parçanın encoder çıktı karelerini greedy çözer: her karede en çok bir jeton.
/// Boş kareler toplu hesaplanır; bir jeton yazılınca decoder güncellenir ve kalan kareler yeniden
/// hesaplanır. Sonuç kare kare çözmeyle aynıdır.
Future<void> greedyCoz(List<Float32List> kareler, Cozum c, DecoderCagir decoder, JoinerCagir joiner) async {
  c.decoderCikti ??= await decoder(c.sonBaglam);
  var i = 0;
  while (i < kareler.length) {
    final secim = await joiner(kareler.sublist(i), c.decoderCikti!);
    final j = secim.indexWhere((y) => y != bos && y != bilinmeyen);
    if (j < 0) return;
    c.jetonlar.add(secim[j]);
    c.decoderCikti = await decoder(c.sonBaglam);
    i += j + 1;
  }
}

/// tokens.txt: her satır "sembol numara". ▁ kelime başıdır.
class Jetonlar {
  final List<String> semboller;
  Jetonlar(this.semboller);

  factory Jetonlar.coz(String metin) {
    final m = <int, String>{};
    for (final satir in metin.split('\n')) {
      final s = satir.trimRight();
      if (s.isEmpty) continue;
      final i = s.lastIndexOf(' ');
      m[int.parse(s.substring(i + 1))] = s.substring(0, i);
    }
    return Jetonlar([for (var i = 0; i < m.length; i++) m[i]!]);
  }

  String metin(List<int> j) => j.map((x) => semboller[x]).join().replaceAll('▁', ' ').trim();
}
