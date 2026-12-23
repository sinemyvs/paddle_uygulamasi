// Arayüz: ekranlar açılıyor mu, büyük yazıda taşıyor mu, VoiceOver etiketleri ve dokunma alanları yeterli mi.
// Ekran görüntüsü için: EKRAN_KLASORU=<klasör> flutter test test/arayuz_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/ana_sayfa.dart';
import 'package:paddle_ocr/ayarlar.dart';
import 'package:paddle_ocr/gorunum.dart';
import 'package:paddle_ocr/hakkinda_sayfasi.dart';
import 'package:paddle_ocr/main.dart';
import 'package:paddle_ocr/stt/sesli_secim.dart';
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

/// Sesli menü yerine geçer: söylenenleri toplar, sıradaki yanıtı verir.
class _SahteSes extends SesliSecim {
  final List<String?> yanitlar;
  final List<String> sozler = [];
  _SahteSes(this.yanitlar);
  @override
  bool get konusuyor => false;
  @override
  Future<void> soyle(String soz) async => sozler.add(soz);
  @override
  Future<String?> sor(String soz) async {
    sozler.add(soz);
    return yanitlar.isEmpty ? null : yanitlar.removeAt(0);
  }

  @override
  void iptal() {}
}

_SahteSes _sahte(List<String?> yanitlar) {
  final s = _SahteSes(yanitlar);
  SesliSecim.ornek = s;
  addTearDown(() => SesliSecim.ornek = SesliSecim());
  return s;
}

String? _siri; // 'oku': uygulama Siri ile açıldı

Future<void> _ac(WidgetTester t, Directory k,
    {double yazi = 1, ThemeMode tema = ThemeMode.light, AcilisSozu acilis = AcilisSozu.kapali}) async {
  t.view.physicalSize = const Size(393 * 2, 852 * 2); // iPhone 15
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = yazi;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('urun_okuyucu/telefon'), (c) async => c.method == 'acilis' ? _siri : null);
  Ayarlar.ornek.yukle(k);
  Ayarlar.ornek.degistir((a) => a
    ..tema = tema
    ..acilis = acilis);
  await t.pumpWidget(RepaintBoundary(key: const Key('ekran'), child: Uygulama(klasor: k)));
  await t.pumpAndSettle();
}

/// Kamera ekranında dönen simge bitmediği için pumpAndSettle kullanılmaz.
Future<void> _acBekleme(WidgetTester t, Directory k) async {
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('urun_okuyucu/telefon'), (c) async => c.method == 'acilis' ? _siri : null);
  Ayarlar.ornek.yukle(k);
  await t.pumpWidget(Uygulama(klasor: k));
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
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

/// Büyük düğmeler iki kez dokununca çalışır.
Future<void> _cift(WidgetTester t, Finder f) async {
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 80));
  await t.tap(f);
}

Future<void> _sekme(WidgetTester t, String ad) async {
  if (find.byTooltip('Ana sayfa').evaluate().isNotEmpty) {
    await _cift(t, find.byTooltip('Ana sayfa'));
    await t.pumpAndSettle(const Duration(milliseconds: 500));
  }
  if (ad == 'Ana sayfa') return;
  await _cift(t, find.text(ad));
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
    testWidgets('giriş ve bölümler: taşma yok, etiket ve dokunma alanı yeterli (yazı $yazi, ${tema.name})', (t) async {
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
      await t.scrollUntilVisible(find.textContaining('Örnek A'), 200, scrollable: find.byType(Scrollable).first);
      await t.ensureVisible(find.textContaining('Örnek A'));
      await t.pumpAndSettle();
      await _cift(t, find.textContaining('Örnek A'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.textContaining('kakao'), findsNothing); // ayrıntılar kapalı
      await _cift(t, find.text('Ayrıntılar'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.textContaining('kakao'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.textContaining('kakao'), findsOneWidget); // listenin tamamı
      expect(find.text('İçindekiler (4 malzeme)'), findsOneWidget);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await _cek(t, 'ayrinti_$yazi');
      await _cift(t, find.byTooltip('Geri'));
      await t.pumpAndSettle();
      // Testte kamera yok: ekran hata yazısıyla açılır, düzen yine denetlenir.
      await _sekme(t, 'Ana sayfa');
      await _cift(t, find.text('Ürün oku'));
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(t.takeException(), isNull);
      expect(find.text('Kaydet'), findsOneWidget);
      expect(find.text('Yeni ürün'), findsOneWidget);
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await _cek(t, 'kamera_$yazi');
      s.dispose();
    });
  }

  testWidgets('sesli giriş: önce uzun, üç açılıştan sonra kısa; söylenen bölüm açılır', (t) async {
    final k = _klasor();
    final s = _sahte(['ayarlar', null]);
    await _ac(t, k, acilis: AcilisSozu.once);
    expect(s.sozler.first, '$uzunKarsilama$mikrofonNotu');
    expect(find.text('Alerjilerim'), findsOneWidget);
    expect(s.sozler.last, startsWith('Ayarlar.'));
    await _cift(t, find.byTooltip('Ana sayfa'));
    await t.pumpAndSettle(const Duration(milliseconds: 500));
    expect(s.sozler.last, 'Ana sayfa. $kisaKarsilama');
    Ayarlar.ornek.degistir((a) => a.acilisSayisi = 3);
    await t.pumpWidget(const SizedBox());
    s.sozler.clear();
    await t.pumpWidget(Uygulama(klasor: k));
    await t.pumpAndSettle();
    expect(s.sozler, [kisaKarsilama]);
  });

  testWidgets('anlaşılmayan söz bir kez daha sorulur, sonra düğmeler hatırlatılır', (t) async {
    final s = _sahte(['hava nasıl', 'bilmem']);
    await _ac(t, _klasor(), acilis: AcilisSozu.kisa);
    expect(s.sozler, [kisaKarsilama, anlasilmadi, 'Anlayamadım. Ekrandaki düğmelere iki kez dokunarak seçebilirsiniz.']);
  });

  testWidgets('Ürünlerim son ürünü sorar; söylenmezse sessiz kalır', (t) async {
    final s = _sahte(['ürünlerim', '']);
    await _ac(t, _klasor(), acilis: AcilisSozu.kisa);
    expect(s.sozler.last, '3 kayıtlı ürününüz var. Son ürün Örnek C, 65 g. Dinlemek ister misiniz?');
  });

  testWidgets('parmak gezdirince ad söylenir, kaldırınca açılmaz; çift dokununca adı duyulan açılır', (t) async {
    final s = _sahte([]);
    await _ac(t, _klasor(), acilis: AcilisSozu.kisa);
    s.sozler.clear();
    final g = await t.startGesture(t.getCenter(find.text('Ürün oku')));
    await t.pump(const Duration(milliseconds: 400));
    for (final ad in ['Yardım', 'Söyleyerek seç', 'Ayarlar']) {
      await g.moveTo(t.getCenter(find.text(ad)));
      await t.pump(const Duration(milliseconds: 400));
    }
    expect(s.sozler, ['Ürün oku', 'Yardım', 'Söyleyerek seç', 'Ayarlar']);
    await _cek(t, 'parmak');
    await g.up();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Alerjilerim'), findsNothing);
    await _cift(t, find.text('Söyleyerek seç')); // başka yere denk gelse de adı duyulan seçilir
    await t.pumpAndSettle();
    expect(find.text('Alerjilerim'), findsOneWidget);
    expect(s.sozler, isNot(contains('')));
  });

  testWidgets('tek dokunuş yalnız adı söyler; seçim 10 sn sonra düşer; mikrofona çift dokunuş bir sayılır', (t) async {
    final s = _sahte([]);
    await _ac(t, _klasor(), acilis: AcilisSozu.kisa);
    s.sozler.clear();
    await t.tap(find.text('Yardım'));
    await t.pump(const Duration(milliseconds: 500));
    expect(s.sozler, ['Yardım. Seçmek için iki kez dokunun.']);
    expect(find.text('Ürün okuma'), findsNothing);
    await t.pump(const Duration(seconds: 11));
    s.sozler.clear();
    await _cift(t, find.text('Söyleyerek seç'));
    await t.pump(const Duration(seconds: 1));
    expect(s.sozler, ['']); // mikrofon bir kez açıldı
    // Gezdirip dışarıda bırakınca seçim kalmaz.
    final g = await t.startGesture(t.getCenter(find.text('Yardım')));
    await t.pump(const Duration(milliseconds: 400));
    await g.moveTo(const Offset(1, 1));
    await g.up();
    await _cift(t, find.text('Ayarlar'));
    await t.pumpAndSettle();
    expect(find.text('Alerjilerim'), findsOneWidget);
  });

  testWidgets('Siri ile açılınca karşılama yok, doğrudan kamera', (t) async {
    _siri = 'oku';
    addTearDown(() => _siri = null);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.llfbandit.record/messages'), (_) async => null);
    final s = _sahte([]);
    final k = _klasor();
    await _acBekleme(t, k);
    expect(s.sozler, isEmpty);
    expect(find.text('Kaydet'), findsOneWidget);
  });

  testWidgets('kamera ekranı: parmak gezdirince düğme adları; üst yarı Konuş; boş ürün kaydedilmez', (t) async {
    final telefon = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.llfbandit.record/messages'), (_) async => null);
    final s = _sahte([]);
    final k = _klasor();
    await _ac(t, k);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('urun_okuyucu/telefon'), (c) async {
      if (c.method == 'ekranAcik') telefon.add('${c.arguments}');
      return null;
    });
    await _cift(t, find.text('Ürün oku'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(telefon, ['true']); // ekran kilitlenmez
    s.sozler.clear();
    final g = await t.startGesture(const Offset(196, 200));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Soru sor'), findsNothing); // VoiceOver kapalı: üst yarı aynı işi yapar
    for (final ad in ['Dinle', 'Yeni ürün', 'Ana sayfa', 'Kaydet']) {
      await g.moveTo(t.getCenter(find.text(ad)));
      await t.pump(const Duration(milliseconds: 400));
    }
    expect(s.sozler, ['Konuş', 'Dinle', 'Yeni ürün', 'Ana sayfa', 'Kaydet']);
    final once = File('${k.path}/urun_tablosu.csv').readAsStringSync();
    await g.up();
    await t.pump(const Duration(milliseconds: 400));
    await _cift(t, find.text('Kaydet'));
    await t.pump(const Duration(milliseconds: 400));
    expect(File('${k.path}/urun_tablosu.csv').readAsStringSync(), once);
    expect(t.takeException(), isNull);
    // Listenin üstünde başlayan dokunuş düğme sayılmaz.
    expect(find.text('0 / 6 bilgi okundu'), findsOneWidget); // Bilgiler düğmesinde yazar
    await _cift(t, find.text('Bilgiler'));
    await t.pump(const Duration(milliseconds: 400));
    s.sozler.clear();
    final l = await t.startGesture(t.getCenter(find.text('Ürün bilgileri')));
    await t.pump(const Duration(milliseconds: 400));
    await l.moveTo(t.getCenter(find.text('Kaydet')));
    await t.pump(const Duration(milliseconds: 400));
    await l.up();
    expect(s.sozler, isEmpty);
    // En alttaki Ana sayfa çubuğu: iki kez dokununca ana sayfaya döner.
    await t.pump(const Duration(milliseconds: 500));
    await _cift(t, find.text('Ana sayfa'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(telefon, ['true', 'false']);
    expect(find.text('Ürün oku'), findsOneWidget);
  });

  testWidgets('en alttaki Söyleyerek seç: mikrofon açılır, konuşulmazsa yeri hatırlatılır', (t) async {
    await _ac(t, _klasor());
    final s = _sahte(['', 'yardım']);
    await t.tap(find.text('Söyleyerek seç'));
    await t.pumpAndSettle();
    expect(s.sozler, ['', duyulmadi]);
    await t.pump(const Duration(milliseconds: 500));
    await t.tapAt(const Offset(196, 838)); // ekranın en altı
    await t.pumpAndSettle();
    expect(find.text('Ürün okuma'), findsOneWidget);
  });

  testWidgets('ürün sayfası: sesli karşılama; tek dokunuş adı söyler; Ayrıntılar açılıp kapanır; Ayarlar çift dokunuşlu', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('com.llfbandit.record/messages'), (_) async => null);
    await _ac(t, _klasor(), acilis: AcilisSozu.kisa);
    final s = _sahte([]);
    await _sekme(t, 'Ürünlerim');
    await t.ensureVisible(find.textContaining('Örnek A'));
    await t.pumpAndSettle();
    await _cift(t, find.textContaining('Örnek A'));
    await t.pumpAndSettle();
    expect(s.sozler.last, 'Örnek A, 150 g. Özeti dinle, ayrıntıyı dinle ya da karşılaştır diyebilir, soru da sorabilirsiniz.');
    await _cek(t, 'urun_kapali');
    expect(find.text('Karşılaştır'), findsNothing); // sesle "karşılaştır" denince çalışır, düğmesi yok
    await t.tap(find.text('Ana sayfa'));
    await t.pump(const Duration(milliseconds: 500));
    expect(s.sozler.last, 'Ana sayfa. Seçmek için iki kez dokunun.');
    expect(find.text('Ürün oku'), findsNothing);
    expect(find.text('Fındık'), findsNothing);
    await t.tap(find.text('Ayrıntılar'));
    await t.pump(const Duration(milliseconds: 500));
    expect(s.sozler.last, 'Ayrıntılar. Seçmek için iki kez dokunun.');
    expect(find.text('20 g'), findsNothing);
    await _cift(t, find.text('Ayrıntılar'));
    await t.pumpAndSettle();
    expect(s.sozler.last, 'Ayrıntılar açıldı: ürün bilgileri, içindekiler, besin değerleri.');
    await _cek(t, 'urun_acik');
    await t.scrollUntilVisible(find.text('20 g'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('20 g'), findsOneWidget);
    await _cift(t, find.text('Ayrıntıları kapat'));
    await t.pumpAndSettle();
    expect(find.text('20 g'), findsNothing);
    // Ana sayfa çubuğu ürün listesini de kapatıp doğrudan ana sayfaya döner.
    await t.pump(const Duration(milliseconds: 500));
    await _cift(t, find.text('Ana sayfa'));
    await t.pumpAndSettle();
    expect(find.text('Ürün oku'), findsOneWidget);
    // Ayarlar'da tek dokunuş yalnız söyler, iki kez dokununca değişir.
    await _sekme(t, 'Ayarlar');
    expect(find.text('Ana sayfa'), findsOneWidget);
    final once = Ayarlar.ornek.bip;
    await t.ensureVisible(find.text('Okurken bip sesi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Okurken bip sesi'));
    await t.pump(const Duration(milliseconds: 500));
    expect(Ayarlar.ornek.bip, once);
    expect(s.sozler.last, 'Okurken bip sesi, ${once ? 'açık' : 'kapalı'}. Seçmek için iki kez dokunun.');
    await _cift(t, find.text('Okurken bip sesi'));
    await t.pumpAndSettle();
    expect(Ayarlar.ornek.bip, !once);
    expect(t.takeException(), isNull);
  });

  testWidgets('her bölümün altında Ana sayfa çubuğu var, iki dokunuşta ana sayfaya döner', (t) async {
    await _ac(t, _klasor());
    for (final b in ['Ürünlerim', 'Yardım', 'Ayarlar']) {
      await _sekme(t, b);
      expect(find.text('Ürün oku'), findsNothing);
      await t.pump(const Duration(milliseconds: 500));
      await _cift(t, find.text('Ana sayfa'));
      await t.pumpAndSettle(const Duration(milliseconds: 500));
      expect(find.text('Ürün oku'), findsOneWidget, reason: b);
    }
  });

  testWidgets('VoiceOver açıkken uygulama kendiliğinden konuşmaz', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final s = _sahte([]);
    await _ac(t, _klasor(), acilis: AcilisSozu.uzun);
    expect(s.sozler, isEmpty);
  });

  testWidgets('kayıt yokken Yardım ve Ürünlerim', (t) async {
    await _ac(t, _klasor(bos: true));
    await _sekme(t, 'Yardım');
    expect(find.text('Ürün okuma'), findsOneWidget);
    await _sekme(t, 'Ürünlerim');
    expect(find.textContaining('Henüz kayıtlı ürün yok'), findsOneWidget);
  });

  testWidgets('arama ve tarihe göre sıralama', (t) async {
    await _ac(t, _klasor());
    await _sekme(t, 'Ürünlerim');
    double y(String s) => t.getTopLeft(find.textContaining(s)).dy;
    expect(y('Örnek C') < y('Örnek A'), isTrue); // en yeni üstte
    await _cift(t, find.text('Tarihi en yakın'));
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
    await _cift(t, find.text('Ses kayıtlarını sil'));
    await t.pumpAndSettle();
    await _cift(t, find.text('Sil'));
    await t.pumpAndSettle();
    expect(wav.existsSync(), isFalse);
    expect(File('${k.path}/urun_tablosu.csv').existsSync(), isTrue);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Hakkında'));
    await t.pumpAndSettle();
    await _cift(t, find.text('Hakkında'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.textContaining('Sesli Etiket $surum'), findsOneWidget);
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $surum+'));
    await _cek(t, 'hakkinda');
  });

  testWidgets('alerji seçilir, saklanır; listede ve ayrıntıda uyarı görünür', (t) async {
    final s = t.ensureSemantics();
    final k = _klasor();
    await _ac(t, k);
    await _sekme(t, 'Ayarlar');
    await _cift(t, find.text('Alerjilerim'));
    await t.pumpAndSettle();
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
    await t.scrollUntilVisible(find.text('Fındık'), 300, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Fındık'));
    await t.pumpAndSettle();
    await _cift(t, find.text('Fındık'));
    await t.pumpAndSettle();
    await _cek(t, 'alerjilerim');
    Ayarlar.ornek.yukle(k);
    expect(Ayarlar.ornek.alerjiler, {'fındık'});
    await _cift(t, find.byTooltip('Geri'));
    await t.pumpAndSettle();
    await _sekme(t, 'Ürünlerim');
    await t.scrollUntilVisible(find.text('Alerji uyarısı'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Alerji uyarısı'), findsOneWidget);
    await _cek(t, 'alerji_liste');
    await t.ensureVisible(find.textContaining('Örnek A'));
    await t.pumpAndSettle();
    await _cift(t, find.textContaining('Örnek A'));
    await t.pumpAndSettle();
    expect(find.textContaining('Dikkat! Alerji listenizden fındık bulundu'), findsOneWidget);
    expect(t.takeException(), isNull);
    await _cek(t, 'alerji_ayrinti');
    s.dispose();
  });

  testWidgets('ayar değişince saklanır', (t) async {
    final k = _klasor();
    await _ac(t, k);
    await _sekme(t, 'Ayarlar');
    await t.ensureVisible(find.text('Sesli yönlendirme'));
    await t.pumpAndSettle();
    await _cift(t, find.text('Sesli yönlendirme'));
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
