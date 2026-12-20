// Dart'ın hazırladığı model girdisi Python'unkiyle aynı mı, iki parça sağlam mı.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart' show getCrc32;
import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/soru/karar_model.dart';

void main() {
  final b = jsonDecode(File('assets/karar/deneme.json').readAsStringSync()) as Map<String, dynamic>;

  test('konum, maske ve havuz Python ile aynı', () {
    final o = (b['ornekler'] as List).first as Map<String, dynamic>;
    final ref = jsonDecode(File('test/veri/karar_girdi.json').readAsStringSync()) as Map<String, dynamic>;
    final g = KararGirdisi((o['ids'] as List).cast<int>(), (o['parcalar'] as List).cast<int>());
    expect(g.konum, ref['konum']);
    expect([for (var i = 0; i < g.t; i++) [for (var j = 0; j < g.t; j++) g.maske[i * g.t + j] == 0 ? '1' : '0'].join()],
        ref['maske']);
    final h = ref['havuz_toplam'] as List;
    for (var i = 0; i < g.n; i++) {
      for (var j = 0; j < g.t; j++) {
        expect(g.havuz[i * g.t + j], closeTo((h[i] as List)[j] as num, 1e-5));
      }
    }
  });

  test('model parçaları: boyut, sağlama ve GitHub sınırı', () {
    var toplam = 0;
    for (final (i, c) in (b['crc'] as List).indexed) {
      final p = File('assets/karar/karar_int8.$i.bin').readAsBytesSync();
      toplam += p.length;
      expect(p.length, lessThan(100 * 1000 * 1000));
      expect(getCrc32(p), c);
    }
    expect(toplam, b['boyut']);
  });
}
