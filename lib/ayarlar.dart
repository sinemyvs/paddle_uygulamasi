// Kullanıcı ayarları: ayarlar.json (kayıt klasöründe). Ayarlar sekmesi değiştirir, ekranlar dinler.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'soru/alerji.dart' show gecerliAlerji;

/// Sesli menünün açılış konuşması. [once]: ilk üç açılışta uzun, sonra kısa.
enum AcilisSozu { once, uzun, kisa, kapali }

class Ayarlar extends ChangeNotifier {
  Ayarlar._();
  static final ornek = Ayarlar._();

  static final hizlar = {0.8: 'Yavaş', 1.0: 'Normal', 1.25: 'Hızlı', 1.5: 'Çok hızlı'};
  static const yakinliklar = [1.0, 1.5, 2.0, 3.0];

  Directory? _klasor;
  bool yonlendirme = true; // okurken sesli yönlendirme
  bool kayittaOku = true; // kaydedince özeti oku
  bool yapayZeka = true; // kuralların anlamadığı soruda yapay zekâ önerisi
  bool sesSakla = true; // sorulan soruların ses kaydı (sonradan ölçüm için)
  bool gelistirici = false; // süre ölçümü ve model seçimi
  double hiz = 1.0; // konuşma hızı
  double yakinlik = 2.0; // kamera yakınlaştırması (neden 2x: canli_sayfa.dart)
  ThemeMode tema = ThemeMode.system;
  bool tarihBildirimi = false; // son kullanma tarihi yaklaşınca bildirim
  bool bip = false; // okurken yazı netleştikçe sıklaşan ses
  AcilisSozu acilis = AcilisSozu.once; // sesli menü
  int acilisSayisi = 0; // en çok 3'e kadar sayılır
  final Set<String> alerjiler = {}; // Ek-1 kelimeleri (soru/alerji.dart)

  File get _dosya => File('${_klasor!.path}/ayarlar.json');

  /// Dosya yoksa ya da bozuksa varsayılanlar kalır.
  void yukle(Directory klasor) {
    _klasor = klasor;
    yonlendirme = kayittaOku = yapayZeka = sesSakla = true;
    gelistirici = tarihBildirimi = bip = false;
    hiz = 1.0;
    yakinlik = 2.0;
    tema = ThemeMode.system;
    alerjiler.clear();
    acilis = AcilisSozu.once;
    acilisSayisi = 0;
    try {
      // Önceki sürüm yalnız yönlendirmeyi, boş bir dosyayla hatırlıyordu.
      final eski = File('${klasor.path}/yonlendirme_kapali.txt');
      final eskiKapali = eski.existsSync();
      if (eskiKapali) yonlendirme = false;
      if (_dosya.existsSync()) {
        final j = jsonDecode(_dosya.readAsStringSync());
        if (j is Map) {
          if (j['yonlendirme'] case final bool v when !eskiKapali) yonlendirme = v;
          if (j['kayitta_oku'] case final bool v) kayittaOku = v;
          if (j['yapay_zeka'] case final bool v) yapayZeka = v;
          if (j['ses_sakla'] case final bool v) sesSakla = v;
          if (j['gelistirici'] case final bool v) gelistirici = v;
          if (j['tarih_bildirimi'] case final bool v) tarihBildirimi = v;
          if (j['bip'] case final bool v) bip = v;
          if (j['hiz'] case final num v when hizlar.containsKey(v.toDouble())) hiz = v.toDouble();
          if (j['yakinlik'] case final num v when yakinliklar.contains(v.toDouble())) yakinlik = v.toDouble();
          acilis = AcilisSozu.values.asNameMap()[j['acilis']] ?? AcilisSozu.once;
          if (j['acilis_sayisi'] case final int v) acilisSayisi = v;
          if (j['alerjiler'] case final List v) alerjiler.addAll(v.whereType<String>().where(gecerliAlerji));
          tema = ThemeMode.values.asNameMap()[j['tema']] ?? ThemeMode.system;
        }
      }
      if (eskiKapali) {
        _yaz();
        eski.deleteSync();
      }
    } catch (_) {}
    notifyListeners();
  }

  void degistir(void Function(Ayarlar a) f) {
    f(this);
    notifyListeners();
    try {
      _yaz();
    } catch (_) {} // yazılamazsa yalnız bu açılışta geçerli
  }

  void _yaz() {
    if (_klasor == null) return;
    _dosya.writeAsStringSync(jsonEncode({
      'yonlendirme': yonlendirme,
      'kayitta_oku': kayittaOku,
      'yapay_zeka': yapayZeka,
      'ses_sakla': sesSakla,
      'gelistirici': gelistirici,
      'hiz': hiz,
      'yakinlik': yakinlik,
      'tema': tema.name,
      'tarih_bildirimi': tarihBildirimi,
      'bip': bip,
      'acilis': acilis.name,
      'acilis_sayisi': acilisSayisi,
      'alerjiler': alerjiler.toList(),
    }));
  }
}
