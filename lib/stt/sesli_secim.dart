// Sesli menü: uygulama konuşur, bitince telefon titrer ve mikrofon açılır; söylenen söz döner.
// Ekrana dokunulunca ses ve mikrofon hemen kapanır ([DokununcaSus]). VoiceOver açıkken kendiliğinden konuşulmaz:
// iki ses üst üste binmesin, mikrofon VoiceOver'ı duymasın.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ayarlar.dart';
import '../ses/ses_servisi.dart';
import 'konusma_bekcisi.dart';
import 'soru_servisi.dart';

class SesliSecim {
  static SesliSecim ornek = SesliSecim(); // testte değiştirilir

  int _no = 0;
  Completer<void>? _sustu;

  /// Sesli menü bu sayfada kendiliğinden çalışabilir mi?
  static bool acik(BuildContext context) =>
      Ayarlar.ornek.acilis != AcilisSozu.kapali && !MediaQuery.accessibleNavigationOf(context);

  /// Uygulama konuşuyor ya da konuşmaya hazırlanıyor.
  bool get konusuyor => SesServisi.ornek.caliyor || SesServisi.ornek.hazirlaniyor.value;

  Future<void> soyle(String soz) async {
    _no++;
    try {
      await SesServisi.ornek.oku(soz, sakla: true);
    } catch (_) {} // ses olmazsa düğmeler yine çalışır
  }

  /// [soz] okunur, sonra dinlenir. Dokunuldu, izin yok ya da hata: null. Konuşulmadı: ''.
  Future<String?> sor(String soz) async {
    final no = ++_no;
    final soru = SoruServisi.ornek;
    try {
      if (soz.isNotEmpty) {
        await SesServisi.ornek.oku(soz, sakla: true);
        if (no != _no || !await SesServisi.ornek.bitmesiniBekle() || no != _no) return null;
      }
      final c = _sustu = Completer<void>();
      void sustu() {
        if (!c.isCompleted) c.complete();
      }

      if (!await soru.baslat(kendiBitti: sustu, amac: 'menu')) return null;
      if (no != _no) {
        await soru.bitir();
        return null;
      }
      HapticFeedback.mediumImpact();
      await c.future;
      final metin = await soru.bitir();
      if (no != _no) return null;
      HapticFeedback.lightImpact();
      return soru.sonDurum == BekciDurumu.sessiz ? '' : metin;
    } catch (_) {
      return null;
    }
  }

  /// Konuşmayı keser, mikrofonu kapatır.
  void iptal() {
    _no++;
    SesServisi.ornek.durdur().catchError((_) {});
    final c = _sustu;
    if (c != null && !c.isCompleted) c.complete();
    _sustu = null;
  }
}

/// Sayfaya dokunulunca sesli menü susar.
class DokununcaSus extends StatelessWidget {
  final Widget child;
  const DokununcaSus({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => SesliSecim.ornek.iptal(),
        child: child,
      );
}
