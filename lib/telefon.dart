// iPhone'a özel işler (ios/Runner/AppDelegate.swift): son kullanma tarihi bildirimleri ve Siri ile açma.
// Bildirimler telefonun içinde kurulur, internet gerekmez.
import 'dart:io';

import 'package:flutter/services.dart';

import 'ayarlar.dart';
import 'ses/ozet_cumlesi.dart' show kucukse;
import 'urun_kayitlari.dart';

class Bildirim {
  final DateTime gun;
  final String metin;
  const Bildirim(this.gun, this.metin);
}

/// Tarihi okunan her ürün için iki gün önce ve son gün saat 10'da birer bildirim. En yakın 60'ı (iPhone sınırı 64).
List<Bildirim> bildirimler(List<UrunKaydi> kayitlar, DateTime simdi) {
  final l = <Bildirim>[];
  for (final k in kayitlar) {
    final son = sktSonGun(k.deger['skt'] ?? '');
    if (son == null) continue;
    final ad = kucukse(k.baslik.replaceAll(' · ', ', '));
    final not = k.kesinler.contains('skt') ? '' : ' Tarihi okurken emin olamamıştım, paketten kontrol edin.';
    for (final (once, soz) in [(2, 'son kullanma tarihine 2 gün kaldı'), (0, 'son kullanma tarihi bugün')]) {
      final g = DateTime(son.year, son.month, son.day - once);
      if (g.add(const Duration(hours: 10)).isAfter(simdi)) l.add(Bildirim(g, '$ad: $soz.$not'));
    }
  }
  l.sort((a, b) => a.gun.compareTo(b.gun));
  return l.take(60).toList();
}

class Telefon {
  static const _kanal = MethodChannel('urun_okuyucu/telefon');

  /// Uygulama açıkken Siri'den istek gelince çağrılır.
  static void dinle(void Function() urunOku) => _kanal.setMethodCallHandler((c) async {
        if (c.method != 'istek' || c.arguments != 'oku') return false;
        urunOku();
        return true;
      });

  /// Uygulama "ürün oku" isteğiyle mi açıldı?
  static Future<bool> okumakIcinAcildi() async {
    try {
      return await _kanal.invokeMethod<String>('acilis') == 'oku';
    } catch (_) {
      return false; // Android ya da test
    }
  }

  /// Ürün tutulurken ekrana dokunulmaz; [acik] iken iPhone ekranı kendiliğinden kilitlemez.
  static Future<void> ekranAcik(bool acik) async {
    try {
      await _kanal.invokeMethod<void>('ekranAcik', acik);
    } catch (_) {}
  }

  static Future<bool> bildirimIzni() async {
    try {
      return await _kanal.invokeMethod<bool>('izin') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Bildirimleri kayıtlara göre baştan kurar; ayar kapalıysa hepsini kaldırır.
  static Future<void> bildirimleriYenile(Directory klasor) async {
    try {
      final l = Ayarlar.ornek.tarihBildirimi ? bildirimler(kayitlariOku(klasor), DateTime.now()) : <Bildirim>[];
      await _kanal.invokeMethod<void>('bildirimler', [
        for (final b in l) {'metin': b.metin, 'yil': b.gun.year, 'ay': b.gun.month, 'gun': b.gun.day},
      ]);
    } catch (_) {}
  }
}
