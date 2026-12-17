// seda-v0.2-tiny ile telefonda Türkçe konuşma tanıma (akışlı, internetsiz).
// Model: huggingface.co/atasoglu/seda-v0.2-tiny, c32/ (0.64 sn parçalar), greedy çözme.
// Lisans CC BY-SA 4.0. Hesapların ayrıntısı seda_hesap.dart'ta.
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'seda_hesap.dart';

class SedaTanima {
  final OrtSession _enc, _dec, _join;
  final Jetonlar jetonlar;
  SedaTanima._(this._enc, this._dec, this._join, this.jetonlar);

  static Future<SedaTanima> yukle({int cekirdek = 2}) async {
    final ort = OnnxRuntime();
    final secenek = OrtSessionOptions(intraOpNumThreads: cekirdek, providers: [OrtProvider.CPU]);
    Future<OrtSession> ac(String ad) => ort.createSessionFromAsset('assets/stt/$ad.onnx', options: secenek);
    return SedaTanima._(await ac('encoder.int8'), await ac('decoder'), await ac('joiner.int8'),
        Jetonlar.coz(await rootBundle.loadString('assets/stt/tokens.txt')));
  }

  Future<void> kapat() async {
    await _enc.close();
    await _dec.close();
    await _join.close();
  }

  /// Yeni bir konuşma başlatır. Sesi [SedaAkis.ekle] ile verip [SedaAkis.bitir] ile sonucu alın.
  SedaAkis akis() => SedaAkis._(this);

  Future<Float32List> _decoder(List<int> b) async {
    final y = await OrtValue.fromList(Int64List.fromList(b), [1, baglam]);
    final o = await _dec.run({'y': y});
    final r = await _f32(o['decoder_out']!);
    await _birak([y, ...o.values]);
    return r;
  }

  Future<List<int>> _joiner(List<Float32List> kareler, Float32List dec) async {
    final n = kareler.length, d = dec.length;
    final e = Float32List(n * d), dd = Float32List(n * d);
    for (var i = 0; i < n; i++) {
      e.setAll(i * d, kareler[i]);
      dd.setAll(i * d, dec);
    }
    final ev = await OrtValue.fromList(e, [n, d]), dv = await OrtValue.fromList(dd, [n, d]);
    final o = await _join.run({'encoder_out': ev, 'decoder_out': dv});
    final l = await _f32(o['logit']!);
    await _birak([ev, dv, ...o.values]);
    final v = l.length ~/ n;
    return [
      for (var i = 0; i < n; i++)
        () {
          var en = 0;
          for (var k = 1; k < v; k++) {
            if (l[i * v + k] > l[i * v + en]) en = k;
          }
          return en;
        }(),
    ];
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

class SedaAkis {
  final SedaTanima _m;
  final Fbank _fbank = Fbank();
  final Cozum _cozum = Cozum();
  Map<String, OrtValue>? _durum;
  int _islenen = 0; // encoder'a verilen ilk karenin konumu
  Future<void> _sira = Future.value();
  final Stopwatch _sure = Stopwatch();
  int _encoderParca = 0;

  SedaAkis._(this._m);

  /// Şu ana kadar anlaşılan yazı.
  String get metin => _m.jetonlar.metin(_cozum.yazilan);

  /// Hesaplamaya giden toplam süre (ms) ve işlenen parça sayısı.
  int get hesapMs => _sure.elapsedMilliseconds;
  int get parcaSayisi => _encoderParca;

  /// Mikrofondan gelen 16 kHz örnekleri ekler; hazır parçalar arka arkaya işlenir.
  Future<void> ekle(Float32List ornekler) {
    _fbank.ekle(ornekler);
    return _sira = _sira.then((_) => _isle());
  }

  /// Konuşma bitti: sona sessizlik ekler, kalan parçaları işler, yazıyı döner.
  Future<String> bitir() async {
    _fbank.ekle(Float32List((sonSessizlikSn * ornekleme).round()));
    _fbank.bitir();
    await (_sira = _sira.then((_) => _isle()));
    await kapat();
    return metin;
  }

  Future<void> kapat() async {
    final d = _durum;
    _durum = null;
    if (d != null) await SedaTanima._birak(d.values);
  }

  Future<void> _isle() async {
    while (_islenen + parcaKare <= _fbank.hazir) {
      _sure.start();
      _durum ??= await _bosDurum();
      final x = await OrtValue.fromList(_fbank.parca(_islenen), [1, parcaKare, melSayisi]);
      final o = await _m._enc.run({'x': x, ..._durum!});
      final eski = _durum!.values.toList();
      _durum = {
        for (final e in o.entries)
          if (e.key.startsWith('new_')) e.key.substring(4): e.value,
      };
      final cikti = await SedaTanima._f32(o['encoder_out']!);
      await SedaTanima._birak([x, o['encoder_out']!, ...eski]);
      const d = 256;
      final kareler = [for (var i = 0; i < cikti.length ~/ d; i++) Float32List.sublistView(cikti, i * d, (i + 1) * d)];
      await greedyCoz(kareler, _cozum, _m._decoder, _m._joiner);
      _islenen += parcaKayma;
      _encoderParca++;
      _sure.stop();
    }
  }

  static Future<Map<String, OrtValue>> _bosDurum() async {
    final r = <String, OrtValue>{};
    for (final (ad, sekil) in durumSekilleri()) {
      final n = sekil.fold(1, (a, b) => a * b);
      r[ad] = ad == 'processed_lens'
          ? await OrtValue.fromList(Int64List(n), sekil)
          : await OrtValue.fromList(Float32List(n), sekil);
    }
    return r;
  }
}
