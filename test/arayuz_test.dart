// Arayüz: ekranlar açılıyor mu, büyük yazıda taşıyor mu, VoiceOver etiketleri ve dokunma alanları yeterli mi.
// Ekran görüntüsü için: EKRAN_KLASORU=<klasör> flutter test test/arayuz_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/ayarlar.dart';
import 'package:paddle_ocr/gorunum.dart';
import 'package:paddle_ocr/hakkinda_sayfasi.dart';
import 'package:paddle_ocr/main.dart';
import 'package:paddle_ocr/urun_kayitlari.dart';

final _ekran = Platform.environment['EKRAN_KLASORU'];

Directory _klasor({bool bos = false}) {
  final k = Directory.systemTemp.createTempSync('arayuz');
  addTearDown(() => k.deleteSync(recursive: true));
  if (bos) return k;
  String t(int gun) {
    final z = DateTime.now().add(Duration(days: gun));
    return '${z.day.toString().padLeft(2, '0')}/${z.month.toString().padLeft(2, '0')}/${z.year}';
  }

  File('${k.path}/urun_tablosu.csv').writeAsStringSync(
      'urun_no;zaman;urun_adi;marka;gramaj;skt;kalori;fiyat;icindekiler_ilk5;icindekiler;yag;kesin_alanlar;foto\n'
      '1;2026-12-14T15:00:00;Kakaolu Bisküvi;Örnek A;150 g;${t(-3)};480;24,50;"buğday unu; şeker";"buğday unu; şeker; kakao; fındık";20 g;marka,gramaj,skt;\n'
      '2;2026-12-14T15:05:00;Süzme Yoğurt;Örnek B;750 g;${t(400)};;89,90;;;;marka;\n'
      '3;2026-12-14T15:10:00;Domates Çorbası;Örnek C;65 g;${t(12)};350;;"domates; tuz";;;gramaj,skt;\n');
  return k;
}

Future<void> _ac(WidgetTester t, Directory k, {double yazi = 1, ThemeMode tema = ThemeMode.light}) async {
  t.view.physicalSize = const Size(393 * 2, 852 * 2); // iPhone 15
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = yazi;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  Ayarlar.ornek.yukle(k);
  Ayarlar.ornek.degistir((a) => a.tema = tema);
  await t.pumpWidget(RepaintBoundary(key: const Key('ekran'), child: Uygulama(klasor: k)));
  await t.pumpAndSettle();
}

Future<void> _cek(WidgetTester t, String ad) async {
  if (_ekran == null) return;
  final r = t.renderObject<RenderRepaintBoundary>(find.byKey(const Key('ekran')));
  await t.runAsync(() async {
    final im = await r.toImage();
    final b = await im.toByteData(format: ui.ImageByteFormat.png);
    File('$_ekran/$ad.png').writeAsBytesSync(b!.buffer.asUint8List());
  });
}

Future<void> _sekme(WidgetTester t, String ad) async {
  await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(ad)));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    if (_ekran == null) return;
    final kok = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    Future<ByteData> f(String ad) async => ByteData.sublistView(File('$kok/$ad').readAsBytesSync());
    await (FontLoader('Roboto')..addFont(f('roboto-regular.ttf'))..addFont(f('roboto-bold.ttf'))).load();
    await (FontLoader('MaterialIcons')..addFont(f('materialicons-regular.otf'))).load();
  });

  for (final (yazi, tema) in [(1.0, ThemeMode.light), (1.0, ThemeMode.dark), (2.0, ThemeMode.light)]) {
    testWidgets('dört sekme: taşma yok, etiket ve dokunma alanı yeterli (yazı $yazi, ${tema.name})', (t) async {
      final s = t.ensureSemantics();
      await _ac(t, _klasor(), yazi: yazi, tema: tema);
      for (final ad in ['Ana sayfa', 'Ürünlerim', 'Yardım', 'Ayarlar']) {
        await _sekme(t, ad);
        expect(t.takeException(), isNull, reason: ad);
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline), reason: ad);
        await expectLater(t, meetsGuideline(iOSTapTargetGuideline), reason: ad);
        await _cek(t, '${tema.name}_${yazi.toInt()}_$ad');
      }
      s.dispose();
    });
  }

  for (final yazi in [1.0, 1.5]) {
    testWidgets('ürün ayrıntısı ve kamera ekranı (yazı $yazi)', (t) async {
      final s = t.ensureSemantics();
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('com.llfbandit.record/messages'), (_) async => null);
      await _ac(t, _klasor(), yazi: yazi);
      await _sekme(t, 'Ürünlerim');
      await t.ensureVisible(find.textContaining('Örnek A'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Örnek A'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.textContaining('kakao'), findsOneWidget); // listenin tamamı
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await _cek(t, 'ayrinti_$yazi');
      await t.pageBack();
      await t.pumpAndSettle();
      // Testte kamera yok: ekran hata yazısıyla açılır, düzen yine denetlenir.
      await _sekme(t, 'Ana sayfa');
      await t.tap(find.text('Ürün oku'));
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(t.takeException(), isNull);
      expect(find.text('Kaydet'), findsOneWidget);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await _cek(t, 'kamera_$yazi');
      s.dispose();
    });
  }

  testWidgets('kayıt yokken ana sayfa ve Ürünlerim', (t) async {
    await _ac(t, _klasor(bos: true));
    expect(find.text('Son ürün'), findsNothing);
    await t.tap(find.text('Nasıl kullanılır?'));
    await t.pumpAndSettle();
    expect(find.text('Ürün okuma'), findsOneWidget);
    await _sekme(t, 'Ürünlerim');
    expect(find.textContaining('Henüz kayıtlı ürün yok'), findsOneWidget);
  });

  testWidgets('arama ve tarihe göre sıralama', (t) async {
    await _ac(t, _klasor());
    await _sekme(t, 'Ürünlerim');
    double y(String s) => t.getTopLeft(find.textContaining(s)).dy;
    expect(y('Örnek C') < y('Örnek A'), isTrue); // en yeni üstte
    await t.tap(find.text('Tarihi en yakın'));
    await t.pumpAndSettle();
    expect(y('Örnek A') < y('Örnek C') && y('Örnek C') < y('Örnek B'), isTrue);
    await t.enterText(find.byType(TextField), 'FINDIK');
    await t.pumpAndSettle();
    expect(find.textContaining('Örnek A'), findsOneWidget);
    expect(find.textContaining('Örnek B'), findsNothing);
  });

  testWidgets('ses kayıtları silinir, ürünler kalır; Hakkında açılır', (t) async {
    final k = _klasor();
    final wav = File('${k.path}/soru_20261220_101112.wav')..writeAsBytesSync(List.filled(2000000, 0));
    await _ac(t, k);
    await _sekme(t, 'Ayarlar');
    await t.scrollUntilVisible(find.text('1 kayıt, 2,0 MB'), 200, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Ses kayıtlarını sil'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ses kayıtlarını sil'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sil'));
    await t.pumpAndSettle();
    expect(wav.existsSync(), isFalse);
    expect(File('${k.path}/urun_tablosu.csv').existsSync(), isTrue);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Hakkında'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hakkında'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.textContaining('Ürün Okuyucu $surum'), findsOneWidget);
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $surum+'));
    await _cek(t, 'hakkinda');
  });

  testWidgets('ayar değişince saklanır', (t) async {
    final k = _klasor();
    await _ac(t, k);
    await _sekme(t, 'Ayarlar');
    await t.tap(find.text('Sesli yönlendirme'));
    await t.pumpAndSettle();
    Ayarlar.ornek.yukle(k);
    expect(Ayarlar.ornek.yonlendirme, isFalse);
  });

  test('eski yönlendirme ayarı taşınır, bozuk ayar dosyası açılışı bozmaz', () {
    final k = _klasor(bos: true);
    final eski = File('${k.path}/yonlendirme_kapali.txt')..writeAsStringSync('');
    Ayarlar.ornek.yukle(k);
    expect(Ayarlar.ornek.yonlendirme, isFalse);
    expect(eski.existsSync(), isFalse);
    Ayarlar.ornek.yukle(k);
    expect(Ayarlar.ornek.yonlendirme, isFalse);
    File('${k.path}/ayarlar.json').writeAsStringSync('{bozuk');
    Ayarlar.ornek.yukle(k);
    expect(Ayarlar.ornek.yonlendirme, isTrue);
  });

  test('son kullanma tarihi uyarısı', () {
    final z = DateTime(2026, 12, 20, 23);
    expect(sktDurumu('19/12/2026', z), 'Tarihi geçmiş');
    expect(sktDurumu('20/12/2026', z), 'Bugün son gün');
    expect(sktDurumu('12/2026', z), '11 gün kaldı');
    expect(sktDurumu('03/2027', z), isNull);
    expect(sktDurumu('31/02/2027', z), isNull);
    expect(sktDurumu('', z), isNull);
  });

  test('pastel zeminde koyu yazı kontrastı en az 7', () {
    final yazi = Renk.yazi.computeLuminance() + 0.05;
    for (final r in [for (final l in Renk.hepsi) ...l, const Color(0xFFFFC2C2), const Color(0xFFFFE08A)]) {
      expect((r.computeLuminance() + 0.05) / yazi, greaterThanOrEqualTo(7), reason: '$r');
    }
    expect(1.05 / (Renk.dinliyor.first.computeLuminance() + 0.05), greaterThanOrEqualTo(4.5));
  });
}
