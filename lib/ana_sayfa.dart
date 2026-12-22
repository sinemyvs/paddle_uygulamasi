// Giriş: ekranın dört köşesinde dört büyük düğme. Görmeyen kullanıcı köşeyi eliyle bulabilir; uygulama ayrıca
// düğmelerin yerini söyler ve söylenen adı açar. Parmak gezdirince ya da bir kez dokununca düğmenin adı söylenir,
// iki kez dokununca açılır (parmak.dart). İlk üç açılışta uzun, sonra kısa konuşur (Ayarlar'dan değişir).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'ayarlar.dart';
import 'ayarlar_sayfasi.dart';
import 'canli_sayfa.dart';
import 'gorunum.dart';
import 'parmak.dart';
import 'stt/sesli_secim.dart';
import 'telefon.dart';
import 'urunler_sayfasi.dart';
import 'yardim_sayfasi.dart';
import 'yonlendirme/arama.dart' show aramaSozu;
import 'yonlendirme/komut.dart';

const uzunKarsilama = 'Sesli Etiket açıldı. Ekranda dört büyük düğme var. Sol üstte Ürün oku, sağ üstte Ürünlerim, '
    'sol altta Yardım, sağ altta Ayarlar. En altta, boydan boya Söyleyerek seç. Parmağınızı gezdirirseniz düğmenin adını söylerim, seçmek için iki kez dokunun. '
    'Telefon titreyince adını da söyleyebilirsiniz.';
const mikrofonNotu = ' Telefon mikrofon izni sorarsa izin verin.';
const kisaKarsilama = 'Ne yapmak istersiniz?';
const duyulmadi = 'Hazır olunca ekranın en altına dokunup söyleyebilirsiniz.';
const anlasilmadi = 'Anlayamadım. Ürün oku, Ürünlerim, Yardım ya da Ayarlar diyebilirsiniz.';

class AnaSayfa extends StatefulWidget {
  final Directory klasor;
  const AnaSayfa({super.key, required this.klasor});

  @override
  State<AnaSayfa> createState() => _AnaSayfaState();
}

class _AnaSayfaState extends State<AnaSayfa> {
  bool _acildi = false; // başka sayfa üstte
  late final AppLifecycleListener _yasam;
  final _yerler = {for (final k in _adlar.keys) k: GlobalKey()};

  @override
  void initState() {
    super.initState();
    _yasam = AppLifecycleListener(onHide: () => SesliSecim.ornek.iptal());
    Telefon.dinle(_siridenOku);
    Telefon.bildirimleriYenile(widget.klasor);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (await Telefon.okumakIcinAcildi()) return _siridenOku();
      if (!mounted || _acildi || !SesliSecim.acik(context)) return;
      final a = Ayarlar.ornek;
      final ilk = a.acilisSayisi == 0;
      final uzun = a.acilis == AcilisSozu.uzun || (a.acilis == AcilisSozu.once && a.acilisSayisi < 3);
      if (a.acilisSayisi < 3) a.degistir((a) => a.acilisSayisi++);
      _sor(uzun ? '$uzunKarsilama${ilk ? mikrofonNotu : ''}' : kisaKarsilama);
    });
  }

  @override
  void dispose() {
    _yasam.dispose();
    super.dispose();
  }

  /// "Hey Siri, Sesli Etiket ile ürün oku". Başka bölüm açıksa dokunulmaz (kaydedilmemiş ürün kaybolmasın).
  void _siridenOku() {
    if (!mounted || _acildi) return;
    SesliSecim.ornek.iptal();
    _ac(Komut.urunOku);
  }

  static const _adlar = {
    Komut.urunOku: 'Ürün oku', Komut.urunlerim: 'Ürünlerim', Komut.yardim: 'Yardım', Komut.ayarlar: 'Ayarlar',
    Komut.soyle: 'Söyleyerek seç',
  };

  Future<void> _sor(String soz) async {
    for (var i = 0; i < 2; i++) {
      final metin = await SesliSecim.ornek.sor(i == 0 ? soz : anlasilmadi);
      if (metin == null || !mounted || _acildi) return;
      if (metin.isEmpty) return SesliSecim.ornek.soyle(duyulmadi);
      if (aramaSozu(metin) case final a?) return _ac(Komut.urunOku, aranan: a); // "süt bul"
      final k = girisKomutu(metin);
      if (k != null) return _ac(k);
    }
    await SesliSecim.ornek.soyle('Anlayamadım. Ekrandaki düğmelere iki kez dokunarak seçebilirsiniz.');
  }

  Future<void> _ac(Komut k, {String? aranan}) async {
    if (_acildi) return;
    _acildi = true;
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => switch (k) {
                  Komut.urunOku => CanliSayfa(aranan: aranan),
                  Komut.urunlerim => UrunlerSayfasi(klasor: widget.klasor),
                  Komut.yardim => const YardimSayfasi(),
                  _ => AyarlarSayfasi(klasor: widget.klasor),
                }));
    _acildi = false;
    // Çıkarken kaydedilen ürünün özeti okunuyorsa kesilmesin: yalnız ses yokken sorulur.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted || _acildi || !SesliSecim.acik(context) || SesliSecim.ornek.konusuyor) return;
    await _sor('Ana sayfa. $kisaKarsilama');
  }

  Widget _kose(Komut k, IconData simge, List<Color> renkler, GlobalKey? secili) => Expanded(
        child: Padding(
          key: _yerler[k],
          padding: const EdgeInsets.all(6),
          child: KoseDugmesi(
              simge: simge, yazi: _adlar[k]!, renkler: renkler, secili: _yerler[k] == secili, dokun: () => _ac(k)),
        ),
      );

  @override
  Widget build(BuildContext context) => DokununcaSus(
        child: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: ParmakGezdirme(
                bolgeler: [
                  for (final e in _adlar.entries)
                    ParmakBolgesi(_yerler[e.key]!, e.value, e.key == Komut.soyle ? () => _sor('') : () => _ac(e.key),
                        tek: e.key == Komut.soyle),
                ],
                yap: (secili) => Column(children: [
                  Expanded(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _kose(Komut.urunOku, Icons.photo_camera, Renk.oku, secili),
                      _kose(Komut.urunlerim, Icons.inventory_2, Renk.urunler, secili),
                    ]),
                  ),
                  Expanded(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _kose(Komut.yardim, Icons.help, Renk.yardim, secili),
                      _kose(Komut.ayarlar, Icons.settings, Renk.dinle, secili),
                    ]),
                  ),
                  Padding(
                    key: _yerler[Komut.soyle],
                    padding: const EdgeInsets.all(6),
                    child: RenkliDugme(
                      parmakla: true,
                      secili: _yerler[Komut.soyle] == secili,
                      simge: Icons.mic,
                      yazi: 'Söyleyerek seç',
                      aciklama: 'Dokunun, titreyince düğmenin adını söyleyin',
                      renkler: Renk.sor,
                      dokun: () => _sor(''),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}
