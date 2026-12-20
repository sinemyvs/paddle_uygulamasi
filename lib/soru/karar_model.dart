// Yapay zekâyla soru türü bulma: ufakzeka-karar (ufak AI, Apache-2.0), bizim sorularla eğitilmiş, int8.
// Şimdilik yalnız hız denemesi kullanır; soru cevaplama kurallarla çalışır (soru_cevap.dart).
// Model GitHub'ın 100 MB dosya sınırı için iki parça; ilk kullanımda telefonda birleştirilir.
// Python karşılığı: stt_dene/karar_kucult.py (girdi) ve karar_parcala.py.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:path_provider/path_provider.dart';

/// Modelin girdisi. Jetonlar [soru][seçenek 1][seçenek 2]... diye dizilir; [parcalar] bunların uzunlukları.
/// Her seçenek yalnız soruyu ve kendini görür, öbür seçenekleri görmez.
class KararGirdisi {
  final Int64List ids, konum;
  final Float32List maske; // T x T; 0: görür, -1e9: görmez
  final Float32List havuz; // N x T; seçeneğin jetonlarının ortalaması
  final int t, n;
  KararGirdisi._(this.ids, this.konum, this.maske, this.havuz, this.t, this.n);

  factory KararGirdisi(List<int> ids, List<int> parcalar) {
    final t = ids.length, n = parcalar.length - 1, on = parcalar.first;
    final konum = Int64List(t), maske = Float32List(t * t)..fillRange(0, t * t, -1e9), havuz = Float32List(n * t);
    var bas = 0;
    for (var p = 0; p <= n; p++) {
      for (var i = bas; i < bas + parcalar[p]; i++) {
        konum[i] = p == 0 ? i : on + i - bas;
        if (p > 0) {
          maske.fillRange(i * t, i * t + on, 0);
          havuz[(p - 1) * t + i] = 1 / parcalar[p];
        }
        maske.fillRange(i * t + bas, i * t + i + 1, 0);
      }
      bas += parcalar[p];
    }
    assert(bas == t);
    return KararGirdisi._(Int64List.fromList(ids), konum, maske, havuz, t, n);
  }
}

List<double> olasiliklar(List<double> puan) {
  final enBuyuk = puan.reduce(math.max);
  final e = [for (final p in puan) math.exp(p - enBuyuk)];
  final t = e.reduce((a, b) => a + b);
  return [for (final x in e) x / t];
}

class KararModel {
  final OrtSession _s;
  KararModel._(this._s);

  static Future<KararModel> yukle({int cekirdek = 2}) async {
    final bilgi = jsonDecode(await rootBundle.loadString('assets/karar/deneme.json')) as Map<String, dynamic>;
    final crc = (bilgi['crc'] as List).cast<int>();
    final dosya = File('${(await getTemporaryDirectory()).path}/karar_int8_${crc.join('_')}.onnx');
    if (!dosya.existsSync() || dosya.lengthSync() != bilgi['boyut']) {
      final ara = File('${dosya.path}.ara');
      final y = ara.openSync(mode: FileMode.write);
      try {
        for (var i = 0; i < crc.length; i++) {
          final ad = 'assets/karar/karar_int8.$i.bin';
          final b = (await rootBundle.load(ad));
          final l = b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes);
          if (getCrc32(l) != crc[i]) throw StateError('Yapay zekâ modeli bozuk: $ad');
          await y.writeFrom(l);
        }
      } finally {
        y.closeSync();
      }
      ara.renameSync(dosya.path); // yarım kalan birleştirme kullanılmasın
    }
    return KararModel._(await OnnxRuntime().createSession(dosya.path,
        options: OrtSessionOptions(intraOpNumThreads: cekirdek, providers: [OrtProvider.CPU])));
  }

  /// Seçeneklerin puanları (modelin kendi sırasıyla).
  Future<List<double>> puanla(KararGirdisi g) async {
    final girdi = <String, OrtValue>{};
    Map<String, OrtValue>? cikti;
    try {
      girdi['ids'] = await OrtValue.fromList(g.ids, [1, g.t]);
      girdi['konum'] = await OrtValue.fromList(g.konum, [1, g.t]);
      girdi['maske'] = await OrtValue.fromList(g.maske, [1, 1, g.t, g.t]);
      girdi['havuz'] = await OrtValue.fromList(g.havuz, [1, g.n, g.t]);
      cikti = await _s.run(girdi);
      return [for (final x in await cikti['puan']!.asFlattenedList()) (x as num).toDouble()];
    } finally {
      for (final v in [...girdi.values, ...?cikti?.values]) {
        await v.dispose();
      }
    }
  }

  Future<void> kapat() => _s.close();
}

/// Hız denemesi: 8 örnek cümle, 2 ve 4 çekirdekle; sonuçlar bilgisayardakiyle karşılaştırılır.
Stream<String> kararHizDenemesi({int tur = 3}) async* {
  final b = jsonDecode(await rootBundle.loadString('assets/karar/deneme.json')) as Map<String, dynamic>;
  final turler = (b['turler'] as List).cast<String>();
  final ornekler = (b['ornekler'] as List).cast<Map<String, dynamic>>();
  final satirlar = <String>[];
  for (final cekirdek in [2, 4]) {
    yield [...satirlar, '$cekirdek çekirdek: model yükleniyor…'].join('\n');
    final yukleme = Stopwatch()..start();
    final m = await KararModel.yukle(cekirdek: cekirdek);
    final yuklemeMs = yukleme.elapsedMilliseconds;
    try {
      final sureler = <int>[];
      var ayni = 0, fark = 0.0;
      final ayrinti = <String>[];
      for (var i = 0; i <= tur; i++) { // ilk tur ısınma, süresi sayılmaz
        yield [...satirlar, '$cekirdek çekirdek: ${i == 0 ? 'ısınma' : 'ölçüm $i / $tur'}…'].join('\n');
        for (final o in ornekler) {
          final sw = Stopwatch()..start();
          final g = KararGirdisi((o['ids'] as List).cast<int>(), (o['parcalar'] as List).cast<int>());
          final p = olasiliklar(await m.puanla(g));
          if (i > 0) {
            sureler.add(sw.elapsedMilliseconds);
            continue;
          }
          final sirali = [for (final j in (o['sira'] as List).cast<int>()) p[j]];
          final pc = [for (final x in o['olasilik'] as List) (x as num).toDouble()];
          int enIyi(List<double> l) => l.indexOf(l.reduce(math.max));
          if (enIyi(sirali) == enIyi(pc)) ayni++;
          for (var j = 0; j < pc.length; j++) {
            fark = math.max(fark, (sirali[j] - pc[j]).abs());
          }
          ayrinti.add('${o['cumle']} → ${turler[enIyi(sirali)]} (%${(sirali.reduce(math.max) * 100).round()})');
        }
      }
      sureler.sort();
      satirlar.add('$cekirdek çekirdek: medyan ${sureler[sureler.length ~/ 2]} ms, en uzun ${sureler.last} ms, '
          'yükleme $yuklemeMs ms\nbilgisayarla aynı sonuç $ayni / ${ornekler.length}, '
          'en büyük fark ${fark.toStringAsFixed(3)}');
      if (cekirdek == 4) satirlar.add(ayrinti.join('\n'));
    } finally {
      await m.kapat();
    }
  }
  final sonuc = satirlar.join('\n');
  // Dosyaları gönder zip'iyle gelsin.
  File('${(await getApplicationDocumentsDirectory()).path}/yapay_zeka_hiz.txt')
      .writeAsStringSync('${DateTime.now().toIso8601String()}\n$sonuc\n\n', mode: FileMode.append);
  yield '$sonuc\n\nBitti.';
}
