// Giriş: ekranın dört köşesinde dört büyük düğme. Görmeyen kullanıcı köşeyi eliyle bulabilir; uygulama ayrıca
// düğmelerin yerini söyler ve söylenen adı açar. Parmak ekranda gezdirilirse altındaki düğmenin adı söylenir,
// kaldırılınca o düğme açılır (VoiceOver'daki gezinmeye benzer; VoiceOver açıkken onun kendi yolu çalışır). İlk üç açılışta uzun, sonra kısa konuşur (Ayarlar'dan değişir).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ayarlar.dart';
import 'ayarlar_sayfasi.dart';
import 'canli_sayfa.dart';
import 'gorunum.dart';
import 'stt/sesli_secim.dart';
import 'telefon.dart';
import 'urunler_sayfasi.dart';
import 'yardim_sayfasi.dart';
import 'yonlendirme/komut.dart';

const uzunKarsilama = 'Sesli Etiket açıldı. Ekranda dört büyük düğme var. Sol üstte Ürün oku, sağ üstte Ürünlerim, '
    'sol altta Yardım, sağ altta Ayarlar. En altta, boydan boya Söyleyerek seç. Parmağınızı gezdirirseniz düğmenin adını söylerim, kaldırınca açılır. '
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
  final _izgara = GlobalKey(), _soyle = GlobalKey();
  Komut? _parmak; // parmağın altındaki düğme
  Timer? _adSaati;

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
    _adSaati?.cancel();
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

  Komut? _altindaki(Offset p) {
    final alt = _soyle.currentContext?.findRenderObject() as RenderBox?;
    if (alt != null && (Offset.zero & alt.size).contains(alt.globalToLocal(p))) return Komut.soyle;
    final kutu = _izgara.currentContext?.findRenderObject() as RenderBox?;
    if (kutu == null) return null;
    final y = kutu.globalToLocal(p);
    if (!(Offset.zero & kutu.size).contains(y)) return null;
    final sol = y.dx < kutu.size.width / 2, ust = y.dy < kutu.size.height / 2;
    return ust ? (sol ? Komut.urunOku : Komut.urunlerim) : (sol ? Komut.yardim : Komut.ayarlar);
  }

  void _parmakta(Komut? k) {
    if (k == _parmak) return;
    setState(() => _parmak = k);
    _adSaati?.cancel();
    if (k == null) return;
    HapticFeedback.selectionClick();
    // Kısa dokunuşta ad söylenmez, hemen açılır; parmak beklerse söylenir.
    _adSaati = Timer(const Duration(milliseconds: 250), () => SesliSecim.ornek.soyle(_adlar[k]!));
  }

  void _parmakKalkti() {
    final k = _parmak;
    _parmakta(null);
    if (k == null) return;
    SesliSecim.ornek.iptal();
    k == Komut.soyle ? _sor('') : _ac(k);
  }

  Future<void> _sor(String soz) async {
    for (var i = 0; i < 2; i++) {
      final metin = await SesliSecim.ornek.sor(i == 0 ? soz : anlasilmadi);
      if (metin == null || !mounted || _acildi) return;
      if (metin.isEmpty) return SesliSecim.ornek.soyle(duyulmadi);
      final k = girisKomutu(metin);
      if (k != null) return _ac(k);
    }
    await SesliSecim.ornek.soyle('Anlayamadım. Ekrandaki düğmelere dokunabilirsiniz.');
  }

  Future<void> _ac(Komut k) async {
    if (_acildi) return;
    _acildi = true;
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => switch (k) {
                  Komut.urunOku => const CanliSayfa(),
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

  Widget _kose(Komut k, IconData simge, List<Color> renkler) => Expanded(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: KoseDugmesi(
              simge: simge, yazi: _adlar[k]!, renkler: renkler, secili: k == _parmak, dokun: () => _ac(k)),
        ),
      );

  @override
  Widget build(BuildContext context) => DokununcaSus(
        child: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => _parmakta(_altindaki(e.position)),
                  onPointerMove: (e) => _parmakta(_altindaki(e.position)),
                  onPointerUp: (_) => _parmakKalkti(),
                  onPointerCancel: (_) => _parmakta(null),
                  child: Column(children: [
                Expanded(
                    child: SizedBox(
                        key: _izgara,
                        child: Column(children: [
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _kose(Komut.urunOku, Icons.photo_camera, Renk.oku),
                    _kose(Komut.urunlerim, Icons.inventory_2, Renk.urunler),
                  ]),
                ),
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _kose(Komut.yardim, Icons.help, Renk.yardim),
                    _kose(Komut.ayarlar, Icons.settings, Renk.dinle),
                  ]),
                ),
                        ]))),
                Padding(
                  key: _soyle,
                  padding: const EdgeInsets.all(6),
                  child: RenkliDugme(
                    parmakla: true,
                    secili: _parmak == Komut.soyle,
                    simge: Icons.mic,
                    yazi: 'Söyleyerek seç',
                    aciklama: 'Dokunun, titreyince düğmenin adını söyleyin',
                    renkler: Renk.sor,
                    dokun: () => _sor(''),
                  ),
                ),
              ])),
            ),
          ),
        ),
      );
}
