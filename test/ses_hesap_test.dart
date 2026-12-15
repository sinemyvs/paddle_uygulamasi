// Dart ses_hesap.dart, Python Antalia.say ile aynı hesapları yapıyor mu?
// Veri: paddleocr_vs/tts_ses_hazirla.py üretir (gerçek cümleler ONNX modelleriyle seslendirilip ara sonuçlar kaydedildi).
// Çalıştırma: flutter test test/ses_hesap_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/ses/metin_duzelt.dart';
import 'package:paddle_ocr/ses/ses_hesap.dart';

Float32List _f32(String b) => base64Decode(b).buffer.asFloat32List();
Int32List _i32(String b) => base64Decode(b).buffer.asInt32List();

double _enBuyukFark(List<double> a, List<double> b) {
  var m = 0.0;
  for (var i = 0; i < a.length; i++) {
    final f = (a[i] - b[i]).abs();
    if (f > m) m = f;
  }
  return m;
}

void main() {
  final veri = jsonDecode(File('test/veri/ses_hesap.json').readAsStringSync()) as Map<String, dynamic>;

  test('Dart parcala = Python split_model_text', () {
    var fark = 0;
    for (final v in veri['parcala'] as List) {
      final beklenen = [for (final p in v[1] as List) p as String];
      if (parcala(v[0] as String).join('|') != beklenen.join('|')) {
        fark++;
        if (fark < 4) expect(parcala(v[0] as String), beklenen, reason: v[0] as String);
      }
    }
    expect(fark, 0);
  });

  test('Dart TorchRastgele = torch.randn', () {
    for (final v in veri['gurultu'] as List) {
      final r = TorchRastgele(v['tohum'] as int);
      final beklenen = _f32(v['sayilar'] as String);
      final dart = <double>[for (final n in v['boylar'] as List) ...r.normal(n as int)];
      expect(dart.length, beklenen.length);
      expect(_enBuyukFark(dart, beklenen), lessThan(1e-5), reason: 'tohum ${v['tohum']}');
    }
  });

  for (final c in veri['zincir'] as List) {
    test('Dart seslendirme zinciri = Python Antalia.say: ${c['metin']}', () {
      final metin = modelMetni(c['metin'] as String);
      expect(metin, c['model_metni']);
      final parcalar = parcala(metin);
      final kayit = c['parcalar'] as List;
      expect(parcalar, [for (final k in kayit) k['parca']]);

      final rastgele = TorchRastgele(0);
      final zincir = CikisZinciri();
      final ses = <double>[];
      for (var i = 0; i < parcalar.length; i++) {
        final k = kayit[i] as Map<String, dynamic>;
        final g = parcaGirdisi(parcalar[i]);
        expect(g.kodlar, k['kodlar']);
        final s = sureler(g, _f32(k['logd'] as String));
        expect(s.kare.toList(), k['kare']);
        expect(s.toplam, k['toplam']);
        expect(s.harfSirasi.toList(), _i32(k['sira'] as String).toList());
        final a = s.aralik!;
        expect([a.$1, a.$2, a.$3], k['aralik']);
        final gur = gurultu(rastgele, s.toplam);
        expect(_enBuyukFark(gur, _f32(k['gurultu'] as String)), lessThan(1e-5));

        var w = kenarlariKes(_f32(k['ham_ses'] as String), a);
        if (i < parcalar.length - 1) w = Float32List.fromList([...w, ...sessizlik(parcalar[i])]);
        ses.addAll(zincir(w));
      }
      final beklenen = _f32(c['ses'] as String);
      expect(ses.length, beklenen.length);
      expect(_enBuyukFark(ses, beklenen), lessThan(1e-4));
    });
  }

  test('WAV başlığı', () {
    final b = wavBaytlari(Float32List.fromList([0, 0.5, -1]));
    expect(b.length, 44 + 6);
    expect(String.fromCharCodes(b.sublist(0, 4)), 'RIFF');
    expect(ByteData.sublistView(b).getInt16(46, Endian.little), 16384);
  });
}

