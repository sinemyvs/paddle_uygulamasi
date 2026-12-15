// Antalia-2 Mini seslendirmesinin sinir ağı dışındaki bütün hesapları (saf Dart, test edilebilir):
// metni parçalara bölme, harf kodları, süreler, kareye yayma, gürültü (PyTorch ile aynı sayılar),
// ön/son ek sesinin kesilmesi ve çıkış zinciri (EQ, ıslık sesi kısıcı, ses yüksekliği, tepe sınırlayıcı).
//
// Python karşılığı: antalia_mini/api.py (_synth, _acoustic, _edges, _render, split_model_text) ve post.py.
// Sinir ağı kısımları (metin.onnx, akustik.onnx, vocoder.onnx) antalia_ses.dart'ta çalıştırılır.
// Python ile aynı sonucu verdiği test/ses_hesap_test.dart ile denetlenir (veri: paddleocr_vs/tts_ses_hazirla.py).
import 'dart:math' as math;
import 'dart:typed_data';

import 'nfkc_tablo.dart';

// ------------------------------------------------------------------ model ayarları (config.json)
const ornekleme = 48000; // Hz
const hop = 512; // bir mel karesindeki ses örneği
const yigin = 2; // üretecin bir adımda işlediği kare sayısı (stack)
const melBoyu = 128;
const metinBoyu = 192; // d_text
const enUzunKare = 60; // bir harfin en uzun süresi (max_dur_frames)
const hiz = 0.95;
const sicaklik = 0.6; // gürültü ölçeği (temperature)
const onEk = 'ee, '; // parçanın ilk kelimesi cümle ortasındaki gibi söylensin diye önce söylenip kesilir
const onEkHarfleri = 'öı'; // ön ek yalnız bu harflerle başlayan parçalarda
const sonEk = ' ee.';
const ciftUzatma = 1.3; // Türkçe'de çift sesler uzun okunur (berrak, alerjim mahvediyor)
const yumusatmaMs = 5.0;

// ------------------------------------------------------------------ harf kodları (text/__init__.py)
const _semboller = [
  '<pad>', '<bos>', '<eos>', ' ', '.', ',', '?', '!', "'", '-', ':', ';', //
  'a', 'b', 'c', 'ç', 'd', 'e', 'f', 'g', 'ğ', 'h', 'ı', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'ö', 'p', 'q', 'r',
  's', 'ş', 't', 'u', 'ü', 'v', 'w', 'x', 'y', 'z', 'â', 'î', 'û',
];
final _kod = {for (var i = 0; i < _semboller.length; i++) _semboller[i]: i};
const _bos = 1, _son = 2;

/// encode(): başta bos, sonda eos kodu; tanınmayan karakter atlanır.
List<int> kodla(String metin) => [_bos, for (final c in metin.split('')) ?_kod[c], _son];

// ------------------------------------------------------------------ parçalara bölme (split_model_text)
final _cumleSonu = RegExp(r'(?<=[.?!])\s+');
final _yanCumle = RegExp(r'(?<=[,;:])\s+');
final _harf = RegExp('[$harfSinifi]', unicode: true);

List<String> _paketle(List<String> parcalar, int enFazla, [String ayrac = ' ']) {
  final out = <String>[];
  var cur = '';
  for (final p in parcalar) {
    if (p.length > enFazla) {
      if (cur.isNotEmpty) {
        out.add(cur);
        cur = '';
      }
      if (ayrac == ' ' && p.contains(' ')) {
        out.addAll(_paketle(p.split(' '), enFazla));
      } else {
        for (var i = 0; i < p.length; i += enFazla) {
          out.add(p.substring(i, math.min(i + enFazla, p.length)));
        }
      }
      continue;
    }
    if (cur.isNotEmpty && cur.length + 1 + p.length > enFazla) {
      out.add(cur);
      cur = p;
    } else {
      cur = cur.isNotEmpty ? '$cur $p' : p;
    }
  }
  if (cur.isNotEmpty) out.add(cur);
  return out;
}

/// Model metnini tek tek seslendirilecek parçalara böler: cümleler 300 karaktere kadar birleştirilir,
/// ilk parça 80 karaktere kadar (ilk cümle hemen başlasın diye).
List<String> parcala(String metin, {int enFazla = 300, int ilk = 80}) {
  final cumleler = [for (final s in metin.trim().split(_cumleSonu)) if (s.trim().isNotEmpty) s.trim()];
  final parcalar = <String>[];
  for (final s in cumleler) {
    if (s.length > enFazla) {
      parcalar.addAll(_paketle([for (final c in s.split(_yanCumle)) if (c.isNotEmpty) c], enFazla));
    } else {
      parcalar.add(s);
    }
  }
  if (parcalar.isEmpty) return [];
  var bas = '';
  var kullanilan = 0;
  for (final p in parcalar) {
    if (bas.isNotEmpty && bas.length + 1 + p.length > ilk) break;
    bas = bas.isNotEmpty ? '$bas $p' : p;
    kullanilan++;
  }
  final out = [bas, ..._paketle(parcalar.sublist(kullanilan), enFazla)];
  return [for (final c in out) if (_harf.hasMatch(c)) c];
}

// ------------------------------------------------------------------ bir parçanın girdisi
class ParcaGirdisi {
  final List<int> kodlar; // ön ek + parça + son ek
  final int onEkUzunlugu, sonEkUzunlugu;
  final bool onEkVar;
  ParcaGirdisi(this.kodlar, this.onEkUzunlugu, this.sonEkUzunlugu, this.onEkVar);
}

ParcaGirdisi parcaGirdisi(String parca) {
  final on = parca.isNotEmpty && onEkHarfleri.contains(parca[0]) ? onEk : '';
  return ParcaGirdisi(kodla('$on$parca$sonEk'), on.isEmpty ? 0 : kodla(on).length - 2, kodla(sonEk).length - 2,
      on.isNotEmpty);
}

// ------------------------------------------------------------------ süreler ve kareye yayma
double _f32(double x) => (Float32List(1)..[0] = x)[0];

/// numpy/torch round: yarımlar çifte yuvarlanır.
int _yuvarla(double x) {
  final t = x.floorToDouble();
  final k = x - t;
  if (k > 0.5) return t.toInt() + 1;
  if (k < 0.5) return t.toInt();
  return t.toInt().isEven ? t.toInt() : t.toInt() + 1;
}

class Sureler {
  final Int32List kare; // her harfin kare sayısı
  final int toplam; // T: yigin'in katına yuvarlanmış toplam kare
  final Int32List harfSirasi; // her karenin ait olduğu harf
  final (int, int, bool)? aralik; // parçanın kendi metninin kareleri (ön ek sonrası, son ek öncesi)
  Sureler(this.kare, this.toplam, this.harfSirasi, this.aralik);
}

/// logd: metin.onnx'in harf başına log süresi. Python: _acoustic (gem_stretch, dur, mel_len, expand, spans).
Sureler sureler(ParcaGirdisi g, Float32List logd) {
  final ids = g.kodlar, n = ids.length;
  final l = Float32List.fromList(logd);
  final bosluk = _kod[' ']!;
  final u = _f32(math.log(ciftUzatma));
  for (var j = 2; j < n - 1; j++) {
    if (ids[j] == ids[j - 1] && ids[j] != bosluk) {
      l[j] = _f32(l[j] + u); // kelime içinde: çiftin ikincisi
    } else if (ids[j - 1] == bosluk && ids[j] == ids[j - 2]) {
      l[j - 1] = _f32(l[j - 1] + u); // kelime arasında: aradaki boşluk
    }
  }
  final h = _f32(hiz);
  final kare = Int32List(n);
  var top = 0;
  for (var j = 0; j < n; j++) {
    kare[j] = _yuvarla(_f32(_f32(math.exp(l[j])) / h)).clamp(1, enUzunKare);
    top += kare[j];
  }
  final t = (top + yigin - 1) ~/ yigin * yigin;
  final sira = Int32List(t);
  var j = 0, birikim = kare[0];
  for (var k = 0; k < t; k++) {
    while (j < n - 1 && birikim <= k) {
      j++;
      birikim += kare[j];
    }
    sira[k] = j;
  }
  final cum = Int32List(n);
  var c = 0;
  for (var i = 0; i < n; i++) {
    c += kare[i];
    cum[i] = c;
  }
  return Sureler(kare, t, sira, (cum[g.onEkUzunlugu], cum[n - 2 - g.sonEkUzunlugu], g.onEkVar));
}

/// h (L, 192) -> cond (T, 192): her kare kendi harfinin vektörünü alır.
Float32List kareyeYay(Float32List h, Int32List harfSirasi) {
  final out = Float32List(harfSirasi.length * metinBoyu);
  for (var k = 0; k < harfSirasi.length; k++) {
    out.setRange(k * metinBoyu, (k + 1) * metinBoyu, h, harfSirasi[k] * metinBoyu);
  }
  return out;
}

// ------------------------------------------------------------------ gürültü: torch.randn ile aynı
/// torch.Generator().manual_seed(tohum) + torch.randn: mt19937 ve 16'lık Box-Muller (aten normal_fill).
class TorchRastgele {
  final _d = Uint32List(624);
  var _i = 624;

  TorchRastgele(int tohum) {
    _d[0] = tohum & 0xffffffff;
    for (var j = 1; j < 624; j++) {
      final p = _d[j - 1] ^ (_d[j - 1] >> 30);
      _d[j] = (1812433253 * p + j) & 0xffffffff; // 64 bit tamsayıda taşmaz
    }
  }

  int _sonraki() {
    if (_i >= 624) {
      for (var k = 0; k < 624; k++) {
        final y = (_d[k] & 0x80000000) | (_d[(k + 1) % 624] & 0x7fffffff);
        _d[k] = _d[(k + 397) % 624] ^ (y >> 1) ^ ((y & 1) != 0 ? 0x9908b0df : 0);
      }
      _i = 0;
    }
    var y = _d[_i++];
    y ^= y >> 11;
    y ^= (y << 7) & 0x9d2c5680;
    y ^= (y << 15) & 0xefc60000;
    y ^= y >> 18;
    return y & 0xffffffff;
  }

  /// n >= 16 sayı (n 16'nın katı değilse son 16'sı yeniden üretilir, torch'taki gibi).
  Float32List normal(int n) {
    final d = Float32List(n);
    for (var i = 0; i < n; i++) {
      d[i] = (_sonraki() & 0xffffff) / 16777216.0;
    }
    void on6(int b) {
      for (var j = 0; j < 8; j++) {
        final u1 = 1.0 - d[b + j], u2 = d[b + j + 8];
        final r = math.sqrt(-2.0 * math.log(u1)), a = 2.0 * math.pi * u2;
        d[b + j] = r * math.cos(a);
        d[b + j + 8] = r * math.sin(a);
      }
    }

    for (var i = 0; i + 16 <= n; i += 16) {
      on6(i);
    }
    if (n % 16 != 0) {
      for (var i = n - 16; i < n; i++) {
        d[i] = (_sonraki() & 0xffffff) / 16777216.0;
      }
      on6(n - 16);
    }
    return d;
  }
}

/// akustik.onnx'in 'gurultu' girdisi: (T/yigin, 256) * sıcaklık.
Float32List gurultu(TorchRastgele r, int toplamKare) {
  final g = r.normal(toplamKare ~/ yigin * melBoyu * yigin);
  final s = _f32(sicaklik);
  for (var i = 0; i < g.length; i++) {
    g[i] = g[i] * s;
  }
  return g;
}

// ------------------------------------------------------------------ ön/son ek sesini kesme (_edges)
Float32List kenarlariKes(Float32List ses, (int, int, bool) aralik) {
  final (a, b, onVar) = aralik;
  final s0 = onVar ? math.max(0, a * hop) : 0;
  final s1 = math.min(ses.length, b * hop);
  final w = Float32List.fromList(ses.sublist(s0, math.max(s0, s1)));
  final f = (yumusatmaMs * ornekleme / 1000).toInt();
  if (f > 0 && w.length > 2 * f) {
    // np.linspace(0, 1, f) ve np.linspace(1, 0, f), float32
    final adim = 1.0 / (f - 1);
    for (var i = 0; i < f; i++) {
      final artan = i == f - 1 ? 1.0 : i * adim, azalan = i == f - 1 ? 0.0 : i * -adim + 1.0;
      if (onVar) w[i] = w[i] * _f32(artan);
      w[w.length - f + i] = w[w.length - f + i] * _f32(azalan);
    }
  }
  return w;
}

/// Parçadan sonraki sessizlik: cümle sonunda 0,12 s, yan cümlede 0,06 s.
Float32List sessizlik(String parca) {
  final t = parca.trimRight();
  final son = t.isEmpty ? '' : t[t.length - 1];
  final saniye = son.isNotEmpty && '.?!'.contains(son) ? 0.12 : 0.06;
  return Float32List((saniye * ornekleme).toInt());
}

// ------------------------------------------------------------------ çıkış zinciri (post.py OutputChain)
typedef _Biquad = (double, double, double, double, double); // b0 b1 b2 a1 a2 (a0 = 1)

_Biquad _norm(double b0, double b1, double b2, double a0, double a1, double a2) =>
    (b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0);

_Biquad _yuksekGeciren(double f0, double q, int fs) {
  final w0 = 2 * math.pi * f0 / fs, al = math.sin(w0) / (2 * q), c = math.cos(w0);
  return _norm((1 + c) / 2, -(1 + c), (1 + c) / 2, 1 + al, -2 * c, 1 - al);
}

_Biquad _rafAlt(double f0, double db, double q, int fs) {
  final a = math.pow(10, db / 40).toDouble(), w0 = 2 * math.pi * f0 / fs;
  final al = math.sin(w0) / (2 * q), c = math.cos(w0), s = 2 * math.sqrt(a) * al;
  return _norm(a * ((a + 1) - (a - 1) * c + s), 2 * a * ((a - 1) - (a + 1) * c), a * ((a + 1) - (a - 1) * c - s),
      (a + 1) + (a - 1) * c + s, -2 * ((a - 1) + (a + 1) * c), (a + 1) + (a - 1) * c - s);
}

_Biquad _rafUst(double f0, double db, double q, int fs) {
  final a = math.pow(10, db / 40).toDouble(), w0 = 2 * math.pi * f0 / fs;
  final al = math.sin(w0) / (2 * q), c = math.cos(w0), s = 2 * math.sqrt(a) * al;
  return _norm(a * ((a + 1) + (a - 1) * c + s), -2 * a * ((a - 1) + (a + 1) * c), a * ((a + 1) + (a - 1) * c - s),
      (a + 1) - (a - 1) * c + s, 2 * ((a - 1) - (a + 1) * c), (a + 1) - (a - 1) * c - s);
}

_Biquad _tepe(double f0, double db, double q, int fs) {
  final a = math.pow(10, db / 40).toDouble(), w0 = 2 * math.pi * f0 / fs;
  final al = math.sin(w0) / (2 * q), c = math.cos(w0);
  return _norm(1 + al * a, -2 * c, 1 - al * a, 1 + al / a, -2 * c, 1 - al / a);
}

/// config.json "curve": 80 Hz alçak kesme, 200 Hz -4 dB, 350 Hz -2,5 dB, 3,2 kHz +3 dB, 8 kHz +2 dB.
final _egri = [
  _yuksekGeciren(80, 0.707, ornekleme),
  _rafAlt(200, -4, 0.707, ornekleme),
  _tepe(350, -2.5, 1.2, ornekleme),
  _tepe(3200, 3, 0.9, ornekleme),
  _rafUst(8000, 2, 0.707, ornekleme),
];

/// Islık sesi (s, ş) kısıcı: 5,5 kHz üstü bant yalnız yüksekken kısılır (post.py DeEsser).
class _IslikKisici {
  static const _f0 = 5500.0, _esikDb = -34.0, _oran = 3.0, _atakMs = 1.5, _birakmaMs = 60.0, _uzunluk = 127;
  final Float64List _fir = () {
    const m = _uzunluk;
    final lp = Float64List(m);
    var top = 0.0;
    for (var i = 0; i < m; i++) {
      final n = i - (m - 1) / 2;
      final x = 2 * _f0 / ornekleme * n;
      final sinc = x == 0 ? 1.0 : math.sin(math.pi * x) / (math.pi * x);
      final pencere = 0.5 - 0.5 * math.cos(2 * math.pi * i / (m - 1));
      lp[i] = 2 * _f0 / ornekleme * sinc * pencere;
      top += lp[i];
    }
    final hp = Float64List(m);
    for (var i = 0; i < m; i++) {
      hp[i] = -lp[i] / top;
    }
    hp[(m - 1) ~/ 2] += 1.0;
    return hp;
  }();
  final _gecmis = Float64List(_uzunluk - 1); // FIR girdi geçmişi
  final _gecikme = Float64List((_uzunluk - 1) ~/ 2);
  final _esik = math.pow(10, _esikDb / 20).toDouble();
  final _blok = (0.002 * ornekleme).toInt();
  late final _atak = math.exp(-_blok / (_atakMs * 1e-3 * ornekleme));
  late final _birakma = math.exp(-_blok / (_birakmaMs * 1e-3 * ornekleme));
  var _zarf = 0.0, _kazanc = 1.0;

  Float64List call(Float64List y) {
    final n = y.length, l = _uzunluk;
    if (n == 0) return y;
    // bant: geçmiş + y üzerinde doğrusal evrişim
    final ext = Float64List(l - 1 + n)
      ..setRange(0, l - 1, _gecmis)
      ..setRange(l - 1, l - 1 + n, y);
    final bant = Float64List(n);
    for (var i = 0; i < n; i++) {
      var s = 0.0;
      for (var k = 0; k < l; k++) {
        s += _fir[k] * ext[i + l - 1 - k];
      }
      bant[i] = s;
    }
    _gecmis.setRange(0, l - 1, ext, ext.length - (l - 1));
    // girdi aynı miktar geciktirilir
    final d = _gecikme.length;
    final ext2 = Float64List(d + n)
      ..setRange(0, d, _gecikme)
      ..setRange(d, d + n, y);
    _gecikme.setRange(0, d, ext2, n);
    final out = Float64List(n);
    for (var i = 0; i < n; i += _blok) {
      final m = math.min(_blok, n - i);
      var e = 0.0;
      for (var k = i; k < i + m; k++) {
        e += bant[k] * bant[k];
      }
      final seviye = math.sqrt(e / m);
      final k = seviye > _zarf ? _atak : _birakma;
      _zarf = k * _zarf + (1 - k) * seviye;
      final hedef = _zarf <= _esik ? 1.0 : math.pow(_esik / _zarf, 1 - 1 / _oran).toDouble();
      for (var j = 0; j < m; j++) {
        final g = m > 1 ? _kazanc + (hedef - _kazanc) * j / m : hedef;
        out[i + j] = ext2[i + j] + (g - 1.0) * bant[i + j];
      }
      _kazanc = hedef;
    }
    return out;
  }
}

/// Bir konuşmanın çıkış zinciri; parçalar sırayla verilir, durum parçalar arasında korunur.
/// Python'da EQ, süzgecin dürtü yanıtıyla (FIR) uygulanıyor; burada aynı süzgeç doğrudan (IIR) çalışır,
/// sonuç aynıdır ve telefonda çok daha hızlıdır.
class CikisZinciri {
  final _durum = [for (final _ in _egri) Float64List(4)]; // x1 x2 y1 y2
  final _islik = _IslikKisici();
  static final _kazanc = math.pow(10, 1.6 / 20).toDouble();
  static final _esik = math.pow(10, -1.0 / 20).toDouble(), _tavan = math.pow(10, -0.1 / 20).toDouble();

  Float32List call(Float32List parca) {
    var y = Float64List.fromList(parca);
    for (var s = 0; s < _egri.length; s++) {
      final (b0, b1, b2, a1, a2) = _egri[s];
      final st = _durum[s];
      var x1 = st[0], x2 = st[1], y1 = st[2], y2 = st[3];
      for (var i = 0; i < y.length; i++) {
        final v = y[i];
        final o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
        x2 = x1;
        x1 = v;
        y2 = y1;
        y1 = o;
        y[i] = o;
      }
      st
        ..[0] = x1
        ..[1] = x2
        ..[2] = y1
        ..[3] = y2;
    }
    y = _islik(y);
    final out = Float32List(y.length);
    final oda = _tavan - _esik;
    for (var i = 0; i < y.length; i++) {
      final v = y[i] * _kazanc, a = v.abs();
      out[i] = a > _esik ? v.sign * (_esik + oda * _tanh((a - _esik) / oda)) : v;
    }
    return out;
  }

  static double _tanh(double x) {
    final e = math.exp(-2 * x);
    return (1 - e) / (1 + e);
  }
}

// ------------------------------------------------------------------ WAV
/// 16 bit PCM tek kanal WAV dosyası baytları (çalmak ya da kaydetmek için).
Uint8List wavBaytlari(Float32List ses, {int hz = ornekleme}) {
  final b = ByteData(44 + ses.length * 2);
  void yaz(int o, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  yaz(0, 'RIFF');
  b.setUint32(4, 36 + ses.length * 2, Endian.little);
  yaz(8, 'WAVE');
  yaz(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, hz, Endian.little);
  b.setUint32(28, hz * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  yaz(36, 'data');
  b.setUint32(40, ses.length * 2, Endian.little);
  for (var i = 0; i < ses.length; i++) {
    b.setInt16(44 + i * 2, (ses[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  return b.buffer.asUint8List();
}
