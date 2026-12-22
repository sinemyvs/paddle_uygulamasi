// Kamera karesinin RGB'ye çevrilmesi: iPhone (BGRA) ve Android (YUV420, NV21) biçimleri aynı sonucu vermeli.
// ignore_for_file: deprecated_member_use

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/canli_sayfa.dart';
import 'package:paddle_ocr/ocr/paddle_ocr.dart' show RgbGoruntu;

/// 4x2 piksellik kare: sol yarı kırmızı, sağ yarı gri. Kırmızı YUV: Y=76, U=85, V=255; gri: Y=128, U=V=128.
const _g = 4, _y = 2;
const _kirmizi = (76, 85, 255), _gri = (128, 128, 128);
(int, int, int) _renk(int x) => x < 2 ? _kirmizi : _gri;

/// Biçim kodu platforma göre yorumlandığı için kare o platform seçiliyken kurulur.
CameraImage _kare(int bicim, List<Map<String, Object?>> duzlemler) {
  debugDefaultTargetPlatformOverride = bicim == 1111970369 ? TargetPlatform.iOS : TargetPlatform.android;
  try {
    return CameraImage.fromPlatformData({'format': bicim, 'width': _g, 'height': _y, 'planes': duzlemler});
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

Map<String, Object?> _duzlem(List<int> b, int satir, [int? piksel]) =>
    {'bytes': Uint8List.fromList(b), 'bytesPerRow': satir, 'bytesPerPixel': piksel, 'width': null, 'height': null};

void _kirmiziVeGri(RgbGoruntu g) {
  expect((g.genislik, g.yukseklik), (_g, _y));
  final p = g.veri;
  // Sol üst kırmızı (yaklaşık 255, 0, 0), sağ üst gri (128, 128, 128).
  expect(p[0], greaterThan(240));
  expect(p[1], lessThan(15));
  expect(p[2], lessThan(15));
  expect(p.sublist(9, 12), [128, 128, 128]);
}

void main() {
  test('Android YUV420: üç düzlem, U ve V iç içe (piksel adımı 2)', () {
    final y = [for (var r = 0; r < _y; r++) for (var x = 0; x < _g; x++) _renk(x).$1];
    // Yarım çözünürlük: 2x1. CameraX'te U ve V aynı belleği paylaşır, piksel adımı 2'dir.
    final u = <int>[], v = <int>[];
    for (var x = 0; x < _g ~/ 2; x++) {
      final r = _renk(x * 2);
      u.addAll([r.$2, r.$3]);
      v.addAll([r.$3, r.$2]);
    }
    final k = _kare(35, [_duzlem(y, _g, 1), _duzlem(u, _g, 2), _duzlem(v, _g, 2)]);
    expect(k.format.group, ImageFormatGroup.yuv420);
    _kirmiziVeGri(kareyiCevir(k, 0, null));
  });

  test('Android NV21: tek düzlem, Y ardından V,U', () {
    final b = [for (var r = 0; r < _y; r++) for (var x = 0; x < _g; x++) _renk(x).$1];
    for (var x = 0; x < _g ~/ 2; x++) {
      final r = _renk(x * 2);
      b.addAll([r.$3, r.$2]);
    }
    final k = _kare(17, [_duzlem(b, _g, 1)]);
    expect(k.format.group, ImageFormatGroup.nv21);
    _kirmiziVeGri(kareyiCevir(k, 0, null));
  });

  test('iPhone BGRA değişmedi', () {
    final b = <int>[];
    for (var r = 0; r < _y; r++) {
      for (var x = 0; x < _g; x++) {
        b.addAll(x < 2 ? [0, 0, 255, 255] : [128, 128, 128, 255]);
      }
    }
    final k = _kare(1111970369, [_duzlem(b, _g * 4, 4)]);
    expect(k.format.group, ImageFormatGroup.bgra8888);
    _kirmiziVeGri(kareyiCevir(k, 0, null));
  });

  test('Android yatay kare 90° döndürülünce dik olur', () {
    final y = [for (var r = 0; r < _y; r++) for (var x = 0; x < _g; x++) _renk(x).$1];
    final u = <int>[], v = <int>[];
    for (var x = 0; x < _g ~/ 2; x++) {
      final r = _renk(x * 2);
      u.addAll([r.$2, r.$3]);
      v.addAll([r.$3, r.$2]);
    }
    final g = kareyiCevir(_kare(35, [_duzlem(y, _g, 1), _duzlem(u, _g, 2), _duzlem(v, _g, 2)]), 90, null);
    expect((g.genislik, g.yukseklik), (_y, _g));
    // Saat yönünde 90°: kaynağın sol (kırmızı) yarısı dik görüntünün üst yarısına gelir.
    expect(g.veri[0], greaterThan(240));
    expect(g.veri.sublist(g.veri.length - 3), [128, 128, 128]);
  });
}
