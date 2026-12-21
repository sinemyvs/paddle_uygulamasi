// Barkod okuma (lib/barkod.dart): üretilmiş çizgiler ve varsa market fotoğrafları (başka bir okuyucuyla karşılaştırma).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:paddle_ocr/barkod.dart';
import 'package:paddle_ocr/ocr/paddle_ocr.dart';

const _l = ['0001101', '0011001', '0010011', '0111101', '0100011', '0110001', '0101111', '0111011', '0110111', '0001011'];
const _sira = ['LLLLLL', 'LLGLGG', 'LLGGLG', 'LLGGGL', 'LGLLGG', 'LGGLLG', 'LGGGLL', 'LGLGLG', 'LGLGGL', 'LGGLGL'];

RgbGoruntu _ciz(String no, {bool yan = false, bool ters = false}) {
  String r(int d) => [for (final c in _l[d].split('')) c == '0' ? '1' : '0'].join();
  String g(int d) => r(d).split('').reversed.join();
  final n = [for (final c in no.split('')) int.parse(c)];
  final b = StringBuffer('101');
  if (n.length == 13) {
    for (var i = 0; i < 6; i++) {
      b.write(_sira[n[0]][i] == 'L' ? _l[n[i + 1]] : g(n[i + 1]));
    }
  } else {
    b.writeAll(n.take(4).map((d) => _l[d]));
  }
  b.write('01010');
  b.writeAll((n.length == 13 ? n.skip(7) : n.skip(4)).map(r));
  b.write('101');
  final kod = '${'0' * 30}$b${'0' * 30}';
  final sira = ters ? kod.split('').reversed.join() : kod;
  final u = sira.length * 3, k = 200;
  final w = yan ? k : u, h = yan ? u : k;
  final v = Uint8List(w * h * 3);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      v.fillRange((y * w + x) * 3, (y * w + x) * 3 + 3, sira[(yan ? y : x) ~/ 3] == '1' ? 40 : 210);
    }
  }
  return RgbGoruntu(v, w, h);
}

void main() {
  test('üretilmiş barkodlar: düz, ters, yan', () {
    for (final no in ['8690504117858', '4006381333931', '96385074']) {
      expect(denetimTutuyor(no), isTrue);
      expect(barkodOku(_ciz(no)), no);
      expect(barkodOku(_ciz(no, ters: true)), no);
      expect(barkodOku(_ciz(no, yan: true)), no);
    }
    expect(denetimTutuyor('8690504117857'), isFalse);
    expect(barkodOku(RgbGoruntu(Uint8List(300 * 300 * 3), 300, 300)), isNull);
  });

  final cv = File('../barkod_cv.json');
  test('market fotoğrafları', () {
    final beklenen = {for (final x in jsonDecode(cv.readAsStringSync()) as List) x[0] as String: (x[1] as List).first as String};
    var ayni = 0, yok = 0, fazla = 0, bos = 0, ms = 0, n = 0;
    final farkli = <String>[], yeni = <String>[];
    // Bütün barkodlu fotoğraflar ve barkod görülmeyenlerin her üçte biri (yanlış okuma denetimi).
    final hepsi = [
      for (final d in Directory('../telefon_dosyalari_3').listSync().whereType<File>())
        if (d.path.endsWith('.jpg')) d.path.replaceAll('\\', '/').substring(3),
    ]..sort();
    for (final (i, p) in hepsi.indexed) {
      if (!beklenen.containsKey(p) && i % 3 != 0) continue;
      final im = img.decodeJpg(File('../$p').readAsBytesSync())!;
      final g = RgbGoruntu(im.getBytes(order: img.ChannelOrder.rgb), im.width, im.height);
      final sw = Stopwatch()..start();
      final b = barkodOku(g);
      ms += sw.elapsedMilliseconds;
      n++;
      final e = beklenen[p];
      if (e == null) {
        b == null ? bos++ : yeni.add('$p $b');
        if (b != null) fazla++;
      } else if (b == e) {
        ayni++;
      } else if (b == null) {
        yok++;
      } else {
        farkli.add('$p $b / $e');
      }
    }
    // ignore: avoid_print
    print('BARKOD $n fotoğraf: aynı $ayni, okunamadı $yok, farklı $farkli, yalnız bizde $fazla $yeni, ikisi de boş $bos; '
        'ortalama ${(ms / n).toStringAsFixed(1)} ms');
    expect(farkli.where((f) => f.split(' ')[1].length == 13), isEmpty);
  }, skip: !cv.existsSync(), timeout: const Timeout(Duration(minutes: 3)));
}
