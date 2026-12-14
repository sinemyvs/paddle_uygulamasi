// PP-OCRv6 (ONNX) okuma motoru. paddleocr_vs/paddle_onnx.py içindeki "--duz" (telefon) yolunun
// birebir Dart karşılığıdır; değişiklik yapılırsa ikisi birlikte değiştirilmeli ve
// paddleocr_vs/dart_python_kiyas.py ile sonuçların aynı kaldığı kontrol edilmelidir.
//
// Adımlar:
//   det   görsel uzun kenarı `limit` piksele küçültülür (32'nin katı), model yazı olasılık haritası verir
//   kutu  harita eşiklenir, bağlı bileşenler bulunur, her bileşenin eğimi piksel momentlerinden
//         hesaplanıp döndürülmüş kutu çıkarılır ve kenarlardan genişletilir
//   kırp  her kutu bilineer örneklemeyle düz bir şeride çevrilir, dikey şerit 90° döndürülür
//   rec   şeritler 48 piksel yüksekliğe getirilir; model her zaman adımı için en olası karakterin
//         sırasını ve puanını verir (telefon_modeli_hazirla.py modele ArgMax ekledi), CTC çözülür

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

/// Okunan bir satır. Kayıt biçimi Python tarafıyla aynıdır: {"metin", "guven", "kutu"}.
class Satir {
  final String metin;
  final double guven;
  final List<int> kutu; // [x0, y0, x1, y1]
  /// Satırın yataydan sapması (sağa doğru 1 pikselde kaç piksel aşağı); bilinmiyorsa null.
  /// Eğik tutulan ambalajda besin tablosu satırlarını doğru eşlemek için (alan_cikar.dart).
  final double? egim;
  /// Satırın netliği (PaddleOcr.keskinlik); ölçülemediyse null. Odak dışı arka plan yazısını ayırmak için.
  final double? keskinlik;
  Satir(this.metin, this.guven, this.kutu, {this.egim, this.keskinlik});

  /// Yazının harf yüksekliği. Dik yazıda (kutu eninden 1,5 kat uzun) harf yüksekliği kutunun enidir.
  /// Python: _yukseklik
  int get yukseklik {
    final w = kutu[2] - kutu[0], h = kutu[3] - kutu[1];
    if (h >= 1.5 * w) return w;
    // Eğri/çapraz yazıda kutu harften çok yüksektir: harf yüksekliği yazının boyundan kestirilir.
    final n = metin.trim().length;
    final boy = ((w > h ? w : h) / (0.25 * (n < 1 ? 1 : n))).toInt();
    return boy < h ? boy : h;
  }

  Map<String, dynamic> toJson() =>
      {'metin': metin, 'guven': double.parse(guven.toStringAsFixed(4)), 'kutu': kutu, 'egim': egim, 'keskinlik': keskinlik};
}

/// RGB görüntü: satır satır, piksel başına 3 bayt (R, G, B).
class RgbGoruntu {
  final Uint8List veri;
  final int genislik, yukseklik;
  RgbGoruntu(this.veri, this.genislik, this.yukseklik);
}

class _Kutu {
  final List<double> x, y; // 4 köşe: sol-üst, sağ-üst, sağ-alt, sol-alt
  _Kutu(this.x, this.y);
}

class _Kesit {
  final Uint8List veri; // RGB
  final int w, h;
  _Kesit(this.veri, this.w, this.h);
}

class PaddleOcr {
  /// Okuma şeridinin en az genişliği (dolguyla). 320 yerine 160: okuma süresi ~%25 azaldı, 41 ürünün
  /// tablosunda kayıp olmadı (11 Aralık 2026). Python: EN_AZ_GENISLIK
  static const enAzGenislik = 160;

  final OrtSession _det, _rec;
  final List<String> _karakterler; // 0 = CTC boşluğu, sonra sözlük, en sonda boşluk karakteri
  final double detEsik, kutuEsik, genisletme;
  final String boy;
  int limit;
  final int recYigin;

  /// Son okumanın süreleri (ms) ve kutu sayısı.
  Map<String, int> sonSure = {};

  PaddleOcr._(this._det, this._rec, this._karakterler, this.detEsik, this.kutuEsik, this.genisletme,
      this.boy, this.limit, this.recYigin);

  /// saglayici: 'CPU' ya da 'CoreML' (Apple'ın yapay zekâ altyapısı; desteklemediği katmanlar CPU'da çalışır).
  /// kleidiKapali: ONNX Runtime'ın ARM hızlandırma kütüphanesini (KleidiAI) kapatır; iPhone'da tiny modelin
  /// bozuk okuması bununla ilgili mi diye denemek için.
  static Future<PaddleOcr> yukle(String boy,
      {int limit = 640, int recYigin = 6, String saglayici = 'CPU', bool kleidiKapali = false}) async {
    final ort = OnnxRuntime();
    final secenek = OrtSessionOptions(
      intraOpNumThreads: 4,
      providers: saglayici == 'CoreML' ? [OrtProvider.CORE_ML, OrtProvider.CPU] : [OrtProvider.CPU],
      sessionConfigs: kleidiKapali ? {'mlas.disable_kleidiai': '1'} : null,
    );
    final det = await ort.createSessionFromAsset('assets/modeller/${boy}_det.onnx', options: secenek);
    final rec = await ort.createSessionFromAsset('assets/modeller/${boy}_rec.onnx', options: secenek);
    final sozluk = await rootBundle.loadString('assets/modeller/${boy}_sozluk.txt');
    final ayar = jsonDecode(await rootBundle.loadString('assets/modeller/${boy}_ayar.json')) as Map<String, dynamic>;
    final karakterler = ['<blank>', ...const LineSplitter().convert(sozluk), ' '];
    return PaddleOcr._(det, rec, karakterler, (ayar['det_esik'] as num).toDouble(),
        (ayar['kutu_esik'] as num).toDouble(), (ayar['genisletme'] as num).toDouble(), boy, limit, recYigin);
  }

  String get surum => 'PP-OCRv6_$boy ONNX (flutter_onnxruntime 1.9.0, onnxruntime 1.28)';

  Future<void> kapat() async {
    await _det.close();
    await _rec.close();
  }

  // =============================================================== tümü
  Future<List<Satir>> oku(RgbGoruntu im) async {
    final sw = Stopwatch()..start();
    final kutular = await _bul(im);
    final detMs = sw.elapsedMilliseconds;

    // Okuma sırası: yukarıdan aşağı, aynı satırda soldan sağa (Python ile aynı anahtar).
    kutular.sort((a, b) {
      final c = (a.y[0] ~/ 20).compareTo(b.y[0] ~/ 20);
      return c != 0 ? c : a.x[0].compareTo(b.x[0]);
    });
    final kesitler = [for (final k in kutular) _kirp(im, k)];

    // Benzer genişliktekiler aynı yığına (dolgu azalır).
    final sira = List<int>.generate(kesitler.length, (i) => i)
      ..sort((a, b) => (kesitler[a].w / kesitler[a].h).compareTo(kesitler[b].w / kesitler[b].h));
    final okunan = List<(String, double)?>.filled(kesitler.length, null);
    for (var i = 0; i < sira.length; i += recYigin) {
      final parca = sira.sublist(i, math.min(i + recYigin, sira.length));
      final sonuc = await _okuYigin([for (final j in parca) kesitler[j]]);
      for (var k = 0; k < parca.length; k++) {
        okunan[parca[k]] = sonuc[k];
      }
    }
    // Alt alta duran sayılar tek dik kutu bulunduysa satırlara bölünüp yeniden okunur.
    final sonuc = <(String, double, _Kutu)>[];
    for (var i = 0; i < kutular.length; i++) {
      final k = kutular[i], kes = kesitler[i];
      List<(String, double, _Kutu)>? parca;
      if (okunan[i]!.$2 < 0.85 &&
          kes.w >= 3 * kes.h &&
          _uzunluk(k.x[3] - k.x[0], k.y[3] - k.y[0]) >= 1.5 * _uzunluk(k.x[1] - k.x[0], k.y[1] - k.y[0])) {
        parca = await _sayiSutunu(kes, k);
      }
      sonuc.addAll(parca ?? [(okunan[i]!.$1, okunan[i]!.$2, k)]);
    }
    sonSure = {'det_ms': detMs, 'rec_ms': sw.elapsedMilliseconds - detMs, 'kutu_sayisi': kutular.length};

    final satirlar = <Satir>[];
    for (final (metin, guven, k) in sonuc) {
      if (metin.trim().isEmpty) continue;
      // Köşeler sol-üst, sağ-üst, sağ-alt, sol-alt: üst kenarın eğimi satırın eğimidir.
      final dx = k.x[1] - k.x[0], dy = k.y[1] - k.y[0];
      final kutu = [
        k.x.reduce(math.min).toInt(),
        k.y.reduce(math.min).toInt(),
        k.x.reduce(math.max).toInt(),
        k.y.reduce(math.max).toInt(),
      ];
      satirlar.add(Satir(metin, guven, kutu,
          egim: dx.abs() > dy.abs() ? (dy / dx * 10000).round() / 10000 : null, keskinlik: keskinlik(im, kutu)));
    }
    return satirlar;
  }

  // =============================================================== det
  Future<List<_Kutu>> _bul(RgbGoruntu im) async {
    final h = im.yukseklik, w = im.genislik;
    final oran = math.min(1.0, limit / math.max(h, w));
    final yh = math.max(32, (h * oran / 32).round() * 32);
    final yw = math.max(32, (w * oran / 32).round() * 32);
    final kucuk = boyutlandir(im.veri, w, h, yw, yh);

    // ImageNet ortalama/sapması, BGR kanal sırasıyla (PaddleOCR bu sırayı kullanır).
    const ort = [0.485, 0.456, 0.406], sap = [0.229, 0.224, 0.225];
    final n = yh * yw;
    final x = Float32List(3 * n);
    for (var i = 0; i < n; i++) {
      final r = kucuk[i * 3], g = kucuk[i * 3 + 1], b = kucuk[i * 3 + 2];
      x[i] = (b / 255.0 - ort[0]) / sap[0];
      x[n + i] = (g / 255.0 - ort[1]) / sap[1];
      x[2 * n + i] = (r / 255.0 - ort[2]) / sap[2];
    }
    final girdi = await OrtValue.fromList(x, [1, 3, yh, yw]);
    final cikti = await _det.run({'x': girdi});
    final deger = cikti['harita']!;
    final hs = deger.shape; // [1, 1, H, W]
    final mh = hs[2], mw = hs[3];
    final liste = await deger.asFlattenedList();
    final harita = Uint8List(liste.length);
    for (var i = 0; i < liste.length; i++) {
      harita[i] = liste[i] as int;
    }
    await girdi.dispose();
    for (final v in cikti.values) {
      await v.dispose();
    }
    return _kutular(harita, mw, mh, h / yh, w / yw);
  }

  /// Bağlı bileşenler (8 komşu) + moment tabanlı döndürülmüş kutu. Python: PaddleOnnx._kutular_duz
  List<_Kutu> _kutular(Uint8List harita, int mw, int mh, double sy, double sx) {
    // uint8 harita = round(olasılık * 255); olasılık > eşik  <=>  değer > eşik*255 (51)
    final esik = (detEsik * 255).floor();
    final etiket = Int32List(mw * mh);
    final kuyruk = Int32List(mw * mh);
    final kutular = <_Kutu>[];
    var sonEtiket = 0;
    for (var bas = 0; bas < mw * mh; bas++) {
      if (harita[bas] <= esik || etiket[bas] != 0) continue;
      if (sonEtiket >= 3000) break;
      sonEtiket++;
      // Genişlik öncelikli arama; bileşenin pikselleri kuyrukta [0, uzunluk) aralığında kalır.
      var basK = 0, sonK = 0;
      kuyruk[sonK++] = bas;
      etiket[bas] = sonEtiket;
      while (basK < sonK) {
        final p = kuyruk[basK++];
        final px = p % mw, py = p ~/ mw;
        for (var dy = -1; dy <= 1; dy++) {
          final ny = py + dy;
          if (ny < 0 || ny >= mh) continue;
          for (var dx = -1; dx <= 1; dx++) {
            final nx = px + dx;
            if (nx < 0 || nx >= mw) continue;
            final q = ny * mw + nx;
            if (harita[q] > esik && etiket[q] == 0) {
              etiket[q] = sonEtiket;
              kuyruk[sonK++] = q;
            }
          }
        }
      }
      final k = _bilesenKutusu(harita, kuyruk, sonK, mw, sx, sy);
      if (k != null) kutular.add(k);
    }
    return kutular;
  }

  /// Python: PaddleOnnx._kutular_duz + dissal_zarf + en_kucuk_dikdortgen
  _Kutu? _bilesenKutusu(Uint8List harita, Int32List pik, int n, int mw, double sx, double sy) {
    var minX = 1 << 30, maxX = -1, minY = 1 << 30, maxY = -1;
    var toplam = 0.0;
    final satirMin = <int, int>{}, satirMax = <int, int>{};
    for (var i = 0; i < n; i++) {
      final p = pik[i];
      final x = p % mw, y = p ~/ mw;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
      toplam += harita[p];
      if (x < (satirMin[y] ?? 1 << 30)) satirMin[y] = x;
      if (x > (satirMax[y] ?? -1)) satirMax[y] = x;
    }
    if (math.min(maxX - minX + 1, maxY - minY + 1) < 3) return null;
    if (toplam / n / 255.0 < kutuEsik) return null;
    final noktalar = <(int, int)>{
      for (final y in satirMin.keys) ...[(satirMin[y]!, y), (satirMax[y]!, y)]
    };
    final dik = _enKucukDikdortgen(_dissalZarf(noktalar.toList()));
    if (dik == null) return null;
    final (cx, cy, ux, uy, w0, h0) = dik;
    if (math.min(w0, h0) < 3) return null;
    final d = w0 * h0 * genisletme / (2 * (w0 + h0));
    final rw = w0 + 2 * d, rh = h0 + 2 * d;
    if (math.min(rw, rh) < 5) return null;
    final kose = [(-rw / 2, -rh / 2), (rw / 2, -rh / 2), (rw / 2, rh / 2), (-rw / 2, rh / 2)];
    final xs = [for (final (a, b) in kose) (cx + a * ux - b * uy) * sx];
    final ys = [for (final (a, b) in kose) (cy + a * uy + b * ux) * sy];
    return _sirala(xs, ys);
  }

  /// Dışbükey zarf (Andrew'un monoton zinciri).
  static List<(int, int)> _dissalZarf(List<(int, int)> noktalar) {
    final p = [...noktalar]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
    if (p.length <= 2) return p;
    int capraz((int, int) o, (int, int) a, (int, int) b) =>
        (a.$1 - o.$1) * (b.$2 - o.$2) - (a.$2 - o.$2) * (b.$1 - o.$1);
    final alt = <(int, int)>[], ust = <(int, int)>[];
    for (final q in p) {
      while (alt.length >= 2 && capraz(alt[alt.length - 2], alt.last, q) <= 0) {
        alt.removeLast();
      }
      alt.add(q);
    }
    for (final q in p.reversed) {
      while (ust.length >= 2 && capraz(ust[ust.length - 2], ust.last, q) <= 0) {
        ust.removeLast();
      }
      ust.add(q);
    }
    return [...alt.sublist(0, alt.length - 1), ...ust.sublist(0, ust.length - 1)];
  }

  /// Zarfın her kenarına hizalı kutuyu dener, en küçük alanlıyı döndürür: (cx, cy, ux, uy, genişlik, yükseklik)
  static (double, double, double, double, double, double)? _enKucukDikdortgen(List<(int, int)> z) {
    if (z.isEmpty) return null;
    if (z.length == 1) return (z[0].$1.toDouble(), z[0].$2.toDouble(), 1.0, 0.0, 0.0, 0.0);
    (double, double, double, double, double, double)? enIyi;
    var enAlan = double.infinity;
    for (var i = 0; i < z.length; i++) {
      final (x0, y0) = z[i];
      final (x1, y1) = z[(i + 1) % z.length];
      final L = _uzunluk((x1 - x0).toDouble(), (y1 - y0).toDouble());
      if (L == 0) continue;
      final ux = (x1 - x0) / L, uy = (y1 - y0) / L;
      var u0 = double.infinity, u1 = -double.infinity, v0 = double.infinity, v1 = -double.infinity;
      for (final (px, py) in z) {
        final u = px * ux + py * uy, v = -px * uy + py * ux;
        if (u < u0) u0 = u;
        if (u > u1) u1 = u;
        if (v < v0) v0 = v;
        if (v > v1) v1 = v;
      }
      final alan = (u1 - u0) * (v1 - v0);
      if (alan < enAlan - 1e-9) {
        enAlan = alan;
        final um = (u0 + u1) / 2, vm = (v0 + v1) / 2;
        enIyi = (um * ux - vm * uy, um * uy + vm * ux, ux, uy, u1 - u0, v1 - v0);
      }
    }
    return enIyi;
  }

  /// Dört köşeyi sol-üst, sağ-üst, sağ-alt, sol-alt sırasına koyar. Python: PaddleOnnx._sirala
  static _Kutu _sirala(List<double> xs, List<double> ys) {
    final idx = [0, 1, 2, 3]..sort((a, b) => xs[a].compareTo(xs[b]));
    var sol = idx.sublist(0, 2), sag = idx.sublist(2);
    sol.sort((a, b) => ys[a].compareTo(ys[b]));
    sag.sort((a, b) => ys[a].compareTo(ys[b]));
    final s = [sol[0], sag[0], sag[1], sol[1]];
    return _Kutu([for (final i in s) xs[i]], [for (final i in s) ys[i]]);
  }

  // =============================================================== kırp
  /// Python: PaddleOnnx._kirp_duz (cv2.warpAffine, INTER_LINEAR, BORDER_REPLICATE).
  static _Kesit _kirp(RgbGoruntu im, _Kutu k) {
    final w = math.max(1, _uzunluk(k.x[1] - k.x[0], k.y[1] - k.y[0]).round());
    final h = math.max(1, _uzunluk(k.x[3] - k.x[0], k.y[3] - k.y[0]).round());
    // Hedef (x, y) -> kaynak p0 + ex*x + ey*y
    final exx = (k.x[1] - k.x[0]) / w, exy = (k.y[1] - k.y[0]) / w;
    final eyx = (k.x[3] - k.x[0]) / h, eyy = (k.y[3] - k.y[0]) / h;
    final cikti = Uint8List(w * h * 3);
    final W = im.genislik, H = im.yukseklik, v = im.veri;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final sxk = k.x[0] + exx * x + eyx * y;
        final syk = k.y[0] + exy * x + eyy * y;
        final x0f = sxk.floorToDouble(), y0f = syk.floorToDouble();
        final fx = sxk - x0f, fy = syk - y0f;
        final x0 = _sinirla(x0f.toInt(), W), x1 = _sinirla(x0f.toInt() + 1, W);
        final y0 = _sinirla(y0f.toInt(), H), y1 = _sinirla(y0f.toInt() + 1, H);
        for (var c = 0; c < 3; c++) {
          final a = v[(y0 * W + x0) * 3 + c], b = v[(y0 * W + x1) * 3 + c];
          final cc = v[(y1 * W + x0) * 3 + c], dd = v[(y1 * W + x1) * 3 + c];
          final deger = (a * (1 - fx) + b * fx) * (1 - fy) + (cc * (1 - fx) + dd * fx) * fy;
          cikti[(y * w + x) * 3 + c] = deger.round().clamp(0, 255);
        }
      }
    }
    if (h / w >= 1.5) return _dondur90(_Kesit(cikti, w, h));
    return _Kesit(cikti, w, h);
  }

  /// np.rot90 (saat yönünün tersine 90°): yeni[r][c] = eski[c][w-1-r]
  static _Kesit _dondur90(_Kesit k) {
    final yw = k.h, yh = k.w;
    final c = Uint8List(k.veri.length);
    for (var r = 0; r < yh; r++) {
      for (var col = 0; col < yw; col++) {
        final kaynak = (col * k.w + (k.w - 1 - r)) * 3;
        final hedef = (r * yw + col) * 3;
        c[hedef] = k.veri[kaynak];
        c[hedef + 1] = k.veri[kaynak + 1];
        c[hedef + 2] = k.veri[kaynak + 2];
      }
    }
    return _Kesit(c, yw, yh);
  }

  /// Dik kesitteki yazı satırlarının (başlangıç, bitiş) aralıkları: satır boyunca yatay parlaklık değişimi
  /// olan yerler yazı, olmayan yerler boşluktur. Python: PaddleOnnx._satir_araliklari
  /// Yazı satırının netliği: kenarlardaki en dik parlaklık geçişi / yazının karşıtlığı. Net yazıda 0,4-1,
  /// bulanık (odak dışı) yazıda 0,1-0,3; harf boyundan bağımsız. Kamera elde tutulan ürüne odaklanınca arkadaki
  /// raf bulanık çıkar; alan_cikar.dart onun yazılarını bununla ayırır. Ölçülemiyorsa null.
  /// Python: keskinlik (paddle_onnx.py), birebir.
  static double? keskinlik(RgbGoruntu im, List<int> kutu) {
    final x0 = math.max(kutu[0], 0), y0 = math.max(kutu[1], 0);
    final x1 = math.min(kutu[2], im.genislik), y1 = math.min(kutu[3], im.yukseklik);
    if (x1 - x0 < 4 || y1 - y0 < 4) return null;
    final w = x1 - x0, h = y1 - y0;
    final g = Int32List(w * h), hg = Int32List(256);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = ((y0 + y) * im.genislik + x0 + x) * 3;
        final v = (im.veri[i] + im.veri[i + 1] + im.veri[i + 2]) ~/ 3;
        g[y * w + x] = v;
        hg[v]++;
      }
    }
    final karsit = _yuzdelik(hg, 0.95) - _yuzdelik(hg, 0.05);
    if (karsit < 25) return null;
    final hd = Int32List(256);
    for (var y = 0; y < h - 1; y++) {
      for (var x = 0; x < w - 1; x++) {
        final v = g[y * w + x];
        final a = (g[y * w + x + 1] - v).abs(), b = (g[(y + 1) * w + x] - v).abs();
        hd[a > b ? a : b]++;
      }
    }
    return (_yuzdelik(hd, 0.98) / karsit * 1000).round() / 1000;
  }

  /// 256 kutulu histogramda q oranındaki değer: toplamı en az q*n olan ilk kutu. Python: _yuzdelik
  static int _yuzdelik(Int32List hist, double q) {
    var n = 0;
    for (final c in hist) {
      n += c;
    }
    if (n == 0) return 0;
    final hedef = q * n;
    var t = 0;
    for (var i = 0; i < 256; i++) {
      t += hist[i];
      if (t >= hedef) return i;
    }
    return 255;
  }

  static List<(int, int)> satirAraliklari(Uint8List v, int W, int H) {
    final pay = W ~/ 10;
    final enerji = Float64List(H);
    int gri(int y, int x) {
      final p = (y * W + x) * 3;
      return (v[p] + v[p + 1] + v[p + 2]) ~/ 3;
    }

    for (var y = 0; y < H; y++) {
      var t = 0;
      for (var x = pay; x < math.min(W - pay, W - 1); x++) {
        t += (gri(y, x + 1) - gri(y, x)).abs();
      }
      enerji[y] = t.toDouble();
    }
    final n = math.max(1, W ~/ 20);
    final e = Float64List(H);
    for (var y = 0; y < H; y++) {
      var t = 0.0;
      for (var j = math.max(0, y - n); j <= math.min(H - 1, y + n); j++) {
        t += enerji[j];
      }
      e[y] = t / (2 * n + 1);
    }
    final esik = 0.30 * (Float64List.fromList(e)..sort())[(0.8 * (H - 1)).toInt()];
    final out = <(int, int)>[];
    for (var y = 0; y < H;) {
      if (e[y] > esik) {
        final b = y;
        while (y < H && e[y] > esik) {
          y++;
        }
        if (y - b >= 0.25 * W) out.add((b, y));
      } else {
        y++;
      }
    }
    return out;
  }

  /// Besin tablosunda alt alta duran sayılar ("24 / 14 / 0 / 53") tek dik kutu bulunup yan çevrilince anlamsız
  /// okunuyor. Kutu satırlara bölünüp yeniden okunur; parçaların hepsi net sayı değilse null.
  /// Python: PaddleOnnx._sayi_sutunu
  Future<List<(String, double, _Kutu)>?> _sayiSutunu(_Kesit yan, _Kutu k) async {
    // _dondur90'ın tersi: dik[r][c] = yan[w-1-c][r]
    final W = yan.h, H = yan.w;
    final dik = Uint8List(yan.veri.length);
    for (var r = 0; r < H; r++) {
      for (var c = 0; c < W; c++) {
        final kaynak = ((W - 1 - c) * yan.w + r) * 3, hedef = (r * W + c) * 3;
        dik[hedef] = yan.veri[kaynak];
        dik[hedef + 1] = yan.veri[kaynak + 1];
        dik[hedef + 2] = yan.veri[kaynak + 2];
      }
    }
    var ara = satirAraliklari(dik, W, H);
    if (ara.length < 3 || ara.length > 12) return null;
    final boy = [for (final (a, b) in ara) b - a]..sort();
    ara = [
      for (final (a, b) in ara)
        if (b - a <= 1.5 * boy[boy.length ~/ 2]) (a, b)
    ];
    if (ara.length < 3) return null;
    final pay = (0.12 * W).toInt();
    ara = [for (final (a, b) in ara) (math.max(0, a - pay), math.min(H, b + pay))];
    final okunan = <(String, double)>[];
    for (var i = 0; i < ara.length; i += recYigin) {
      okunan.addAll(await _okuYigin([
        for (final (a, b) in ara.sublist(i, math.min(i + recYigin, ara.length)))
          _Kesit(Uint8List.sublistView(dik, a * W * 3, b * W * 3), W, b - a)
      ]));
    }
    final desen = RegExp(r'^[<~]?\s*\d{1,4}(?:[.,]\d{1,2})?\s*(?:g|gr|mg)?$');
    if (!okunan.every((o) => o.$2 >= 0.85 && desen.hasMatch(o.$1.trim()))) return null;
    final ux = (k.x[3] - k.x[0]) / H, uy = (k.y[3] - k.y[0]) / H;
    return [
      for (var i = 0; i < ara.length; i++)
        (
          okunan[i].$1,
          okunan[i].$2,
          _Kutu(
            [k.x[0] + ux * ara[i].$1, k.x[1] + ux * ara[i].$1, k.x[1] + ux * ara[i].$2, k.x[0] + ux * ara[i].$2],
            [k.y[0] + uy * ara[i].$1, k.y[1] + uy * ara[i].$1, k.y[1] + uy * ara[i].$2, k.y[0] + uy * ara[i].$2],
          )
        )
    ];
  }

  static double _uzunluk(double dx, double dy) => math.sqrt(dx * dx + dy * dy);
  static int _sinirla(int v, int n) => v < 0 ? 0 : (v >= n ? n - 1 : v);

  // =============================================================== rec
  Future<List<(String, double)>> _okuYigin(List<_Kesit> kesitler) async {
    final oranlar = [for (final k in kesitler) k.w / k.h];
    final gen = math.max(enAzGenislik, (48 * oranlar.reduce(math.max)).ceil());
    final n = kesitler.length;
    final x = Float32List(n * 3 * 48 * gen); // dolgu = 0
    final kanal = 48 * gen;
    for (var i = 0; i < n; i++) {
      final yw = math.min(gen, (48 * oranlar[i]).ceil());
      final r = boyutlandir(kesitler[i].veri, kesitler[i].w, kesitler[i].h, yw, 48);
      final taban = i * 3 * kanal;
      for (var yy = 0; yy < 48; yy++) {
        for (var xx = 0; xx < yw; xx++) {
          final p = (yy * yw + xx) * 3;
          final o = yy * gen + xx;
          // BGR sırası, (x/255 - 0.5) / 0.5
          x[taban + o] = r[p + 2] / 127.5 - 1.0;
          x[taban + kanal + o] = r[p + 1] / 127.5 - 1.0;
          x[taban + 2 * kanal + o] = r[p] / 127.5 - 1.0;
        }
      }
    }
    final girdi = await OrtValue.fromList(x, [n, 3, 48, gen]);
    final cikti = await _rec.run({'x': girdi});
    final siraD = cikti['sira']!, puanD = cikti['puan']!;
    final t = siraD.shape[1];
    final siralar = await siraD.asFlattenedList();
    final puanlar = await puanD.asFlattenedList();
    await girdi.dispose();
    for (final v in cikti.values) {
      await v.dispose();
    }
    final sonuc = <(String, double)>[];
    for (var i = 0; i < n; i++) {
      final b = StringBuffer();
      var toplam = 0.0, adet = 0, onceki = -1;
      for (var j = 0; j < t; j++) {
        final c = (siralar[i * t + j] as num).toInt();
        if (c != 0 && c != onceki) {
          b.write(c < _karakterler.length ? _karakterler[c] : '');
          toplam += (puanlar[i * t + j] as num).toDouble();
          adet++;
        }
        onceki = c;
      }
      sonuc.add((b.toString(), adet == 0 ? 0.0 : toplam / adet));
    }
    return sonuc;
  }
}

/// cv2.resize(INTER_LINEAR) ile aynı: yarım piksel merkezli bilineer, kenarda kenar pikseli tekrarlanır.
/// RGB (3 kanal) uint8 girdi ve çıktı.
Uint8List boyutlandir(Uint8List v, int w, int h, int yw, int yh) {
  if (w == yw && h == yh) return v;
  final c = Uint8List(yw * yh * 3);
  final ox = w / yw, oy = h / yh;
  final x0s = Int32List(yw), x1s = Int32List(yw);
  final fxs = Float64List(yw);
  for (var x = 0; x < yw; x++) {
    var s = (x + 0.5) * ox - 0.5;
    if (s < 0) s = 0;
    var x0 = s.floor();
    if (x0 >= w - 1) {
      x0 = w - 1;
      s = x0.toDouble();
    }
    x0s[x] = x0;
    x1s[x] = math.min(x0 + 1, w - 1);
    fxs[x] = s - x0;
  }
  for (var y = 0; y < yh; y++) {
    var s = (y + 0.5) * oy - 0.5;
    if (s < 0) s = 0;
    var y0 = s.floor();
    if (y0 >= h - 1) {
      y0 = h - 1;
      s = y0.toDouble();
    }
    final y1 = math.min(y0 + 1, h - 1);
    final fy = s - y0;
    for (var x = 0; x < yw; x++) {
      final a0 = (y0 * w + x0s[x]) * 3, a1 = (y0 * w + x1s[x]) * 3;
      final b0 = (y1 * w + x0s[x]) * 3, b1 = (y1 * w + x1s[x]) * 3;
      final fx = fxs[x];
      final o = (y * yw + x) * 3;
      for (var k = 0; k < 3; k++) {
        final ust = v[a0 + k] * (1 - fx) + v[a1 + k] * fx;
        final alt = v[b0 + k] * (1 - fx) + v[b1 + k] * fx;
        c[o + k] = (ust * (1 - fy) + alt * fy).round().clamp(0, 255);
      }
    }
  }
  return c;
}
