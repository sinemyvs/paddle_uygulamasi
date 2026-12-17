// lib/stt/seda_hesap.dart'ı Python karşılığıyla (stt_dene/seda_referans.py) karşılaştırır.
// Veri: paddleocr_vs/stt_seda_hazirla.py -> test/veri/seda.json
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/stt/konusma_bekcisi.dart';
import 'package:paddle_ocr/stt/seda_hesap.dart';

Uint8List _b(String s) => base64Decode(s);

void main() {
  final veri = jsonDecode(File('test/veri/seda.json').readAsStringSync()) as Map<String, dynamic>;
  final ornekler = (veri['ornekler'] as List).cast<Map<String, dynamic>>();

  test('fbank Python ile aynı (tek seferde ve parça parça)', () {
    final rnd = math.Random(1);
    for (final o in ornekler) {
      final ses = pcm16(_b(o['pcm'] as String));
      final tam = Float32List.fromList([...ses, ...Float32List((sonSessizlikSn * ornekleme).round())]);
      final beklenen = _b(o['fbank'] as String).buffer.asFloat32List();

      final tek = Fbank()..ekle(tam);
      tek.bitir();
      expect(tek.hazir, o['kare']);

      // Mikrofondaki gibi rastgele boyda parçalar
      final akis = Fbank();
      var i = 0;
      while (i < tam.length) {
        final n = math.min(1 + rnd.nextInt(3000), tam.length - i);
        akis.ekle(Float32List.sublistView(tam, i, i + n));
        i += n;
      }
      akis.bitir();
      expect(akis.hazir, o['kare']);

      var enBuyuk = 0.0;
      for (var k = 0; k < tek.hazir; k++) {
        for (var m = 0; m < melSayisi; m++) {
          enBuyuk = math.max(enBuyuk, (tek.kareler[k][m] - beklenen[k * melSayisi + m]).abs());
          expect(akis.kareler[k][m], tek.kareler[k][m]);
        }
      }
      expect(enBuyuk, lessThan(1e-4), reason: o['dogru'] as String);

      final parca = tek.hazir >= parcaKare ? (tek.hazir - parcaKare) ~/ parcaKayma + 1 : 0;
      expect(parca, o['parca']);
    }
  });

  test('encoder durum şekilleri modeldekiyle aynı', () {
    final beklenen = [for (final d in veri['durum'] as List) '${d[0]} ${d[1]}'];
    expect([for (final (ad, s) in durumSekilleri()) '$ad $s'], beklenen);
  });

  test('jetonlardan yazı', () {
    final j = Jetonlar.coz(File('assets/stt/tokens.txt').readAsStringSync());
    expect(j.semboller.length, 500);
    for (final o in ornekler) {
      expect(j.metin((o['jetonlar'] as List).cast<int>()), o['metin']);
    }
  });

  test('toplu greedy, kare kare greedy ile aynı', () async {
    // Sahte model: decoder çıktısı bağlamın kodu, joiner seçimi kare + bağlamdan türetilir.
    Future<Float32List> dec(List<int> b) async => Float32List.fromList([b[0] * 1000.0 + b[1]]);
    int sec(Float32List kare, Float32List d) {
      final h = ((kare[0] * 7919 + d[0] * 31).round()) % 11;
      return h < 6 ? bos : (h == 6 ? bilinmeyen : 3 + h);
    }

    Future<List<int>> join(List<Float32List> k, Float32List d) async => [for (final x in k) sec(x, d)];

    final rnd = math.Random(3);
    for (var deneme = 0; deneme < 50; deneme++) {
      final parcalar = [
        for (var p = 0; p < 1 + rnd.nextInt(4); p++)
          [for (var t = 0; t < 1 + rnd.nextInt(32); t++) Float32List.fromList([rnd.nextInt(1000).toDouble()])],
      ];
      final toplu = Cozum();
      for (final p in parcalar) {
        await greedyCoz(p, toplu, dec, join);
      }
      // kare kare
      final tek = <int>[-1, bos];
      for (final p in parcalar) {
        for (final x in p) {
          final y = sec(x, await dec(tek.sublist(tek.length - 2)));
          if (y != bos && y != bilinmeyen) tek.add(y);
        }
      }
      expect(toplu.jetonlar, tek);
    }
  });

  test('konuşma bekçisi Python ile aynı karar (gürültülü 24 soru)', () {
    for (final o in (veri['bekci'] as List).cast<Map<String, dynamic>>()) {
      final b = KonusmaBekcisi();
      final verilen = <int>[];
      for (final p in (o['olasilik'] as List).cast<num>()) {
        verilen.addAll(b.kare(p.toDouble()));
      }
      if (b.durum == BekciDurumu.devam) {
        expect(o['durum'], 'devam');
        verilen.addAll(b.bitir());
      } else {
        expect(b.durum.name, o['durum']);
      }
      expect(verilen, (o['kareler'] as List).cast<int>());
      expect(b.verilenKare, verilen.length);
    }
  });

  test('konuşma bekçisi: sessizlik, süre, dışarıdan bitirme', () {
    final s = KonusmaBekcisi();
    for (var i = 0; i < 200; i++) {
      expect(s.kare(0.1), isEmpty);
    }
    expect(s.durum, BekciDurumu.sessiz);
    expect(s.basladi, isFalse);

    final u = KonusmaBekcisi();
    final v = <int>[];
    for (var i = 0; i < 400; i++) {
      v.addAll(u.kare(0.9));
    }
    expect(u.durum, BekciDurumu.sure);
    expect(v.first, 0);
    expect(v.last, enUzunKare - 2); // son kare sayılmadan durdu

    // 1 sn sessizlik, 0.5 sn konuşma, 0.3 sn sessizlik, dokunarak bitirme
    final d = KonusmaBekcisi();
    final w = <int>[];
    for (var i = 0; i < 31; i++) {
      w.addAll(d.kare(0.0));
    }
    for (var i = 0; i < 16; i++) {
      w.addAll(d.kare(0.95));
    }
    for (var i = 0; i < 10; i++) {
      w.addAll(d.kare(0.0));
    }
    w.addAll(d.bitir());
    expect(d.durum, BekciDurumu.bitti);
    // başlangıç: konuşmanın 8. karesinde (38), önceki 24 kare verilir (15..38); sonra 39..46; son pay 10 kare
    expect(w, [for (var i = 15; i <= 56; i++) i]);
    expect(vadGirdisi(Float32List(64)..[63] = 1, Float32List(512)..[0] = 2).sublist(63, 65), [1, 2]);
  });
}
