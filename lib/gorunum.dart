// Uygulamanın ortak görünümü: renkler, tema, büyük renkli düğme, alan satırı.
// Pastel zemin üzerine koyu yazı: en az 7:1 kontrast (WCAG AAA; test/arayuz_test.dart denetler).
import 'package:flutter/material.dart';

import 'alan_cikar.dart';
import 'stt/sesli_secim.dart';

abstract final class Renk {
  static const oku = [Color(0xFFB5EAD7), Color(0xFFBFDDF8)];
  static const sor = [Color(0xFFDCCBFA), Color(0xFFFBCFE3)];
  static const urunler = [Color(0xFFFFE0B5), Color(0xFFFFC9BD)];
  static const dinle = [Color(0xFFC3DCFB), Color(0xFFD5D0FA)];
  static const yardim = [Color(0xFFCDEFC4), Color(0xFFB5EAD7)];
  static const yazi = Color(0xFF26224A); // pastel zemindeki koyu yazı
  static const dinliyor = [Color(0xFFB91C1C), Color(0xFFB91C1C)]; // mikrofon açık: bilerek güçlü, beyaz yazılı
  static const hepsi = [oku, sor, urunler, dinle, yardim];
  static const ana = [Color(0xFFE4E0F7), Color(0xFFD3CEF4)]; // Ana sayfa çubuğu: her sayfada aynı
}

ThemeData temaYap(Brightness b) {
  final r = ColorScheme.fromSeed(seedColor: const Color(0xFF4338CA), brightness: b);
  final koyu = b == Brightness.dark;
  return ThemeData(
    colorScheme: r,
    scaffoldBackgroundColor: koyu ? const Color(0xFF101223) : const Color(0xFFFBFAFF),
    appBarTheme: AppBarTheme(
      backgroundColor: koyu ? const Color(0xFF1E1B4B) : const Color(0xFFDDD8FB),
      foregroundColor: koyu ? Colors.white : Renk.yazi,
      titleTextStyle: ThemeData(brightness: b).textTheme.titleLarge!
          .copyWith(fontSize: 22, fontWeight: FontWeight.w700, color: koyu ? Colors.white : Renk.yazi),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: koyu ? const Color(0xFF1D2036) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: r.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
  );
}

/// Uygulamanın her yerindeki dokunma kuralı: bir kez dokununca adı söylenir, iki kez dokununca çalışır (yanlışlıkla
/// basılmasın). VoiceOver açıkken onun kendi çift dokunuşu doğrudan çalıştırır. [ad] durumu da taşır ("…, açık").
/// [dokun] null ise (kapalı düğme) içteki görünüm olduğu gibi kalır.
class Cift extends StatelessWidget {
  final String ad;
  final VoidCallback? dokun;
  final Widget child;
  final bool? acik; // anahtar ya da seçim kutusu
  const Cift({super.key, required this.ad, required this.dokun, required this.child, this.acik});

  static void adiniSoyle(String ad) => SesliSecim.ornek.soyle('$ad. Seçmek için iki kez dokunun.');

  @override
  Widget build(BuildContext context) {
    final f = dokun;
    if (f == null) return child;
    return Semantics(
      container: true,
      button: acik == null,
      toggled: acik,
      label: ad,
      onTap: f,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => adiniSoyle(ad),
        onDoubleTap: f,
        child: AbsorbPointer(child: child),
      ),
    );
  }
}

/// Üst şeritteki simge düğmesi, çift dokunuşlu.
class CiftSimge extends StatelessWidget {
  final String ad;
  final IconData simge;
  final VoidCallback? dokun;
  const CiftSimge({super.key, required this.ad, required this.simge, required this.dokun});

  @override
  Widget build(BuildContext context) =>
      Cift(ad: ad, dokun: dokun, child: IconButton(tooltip: ad, iconSize: 30, icon: Icon(simge), onPressed: dokun));
}

/// Geri düğmesi (sayfanın sol üstü).
/// Ana sayfaya döner (aradaki bütün sayfalar kapanır).
void anaSayfayaDon(BuildContext context) => Navigator.of(context).popUntil((r) => r.isFirst);

/// Her sayfanın en altında, hep aynı yerde duran boydan boya "Ana sayfa" düğmesi. Ana sayfadaki
/// "Söyleyerek seç" çubuğuyla aynı yer: görmeyen kullanıcı yeri bir kez öğrenince her sayfada bulur.
/// Bir dokunuş adını söyler, iki dokunuş ana sayfaya döner. [ic]: sayfanın kendi alt boşluğu içinde (kenar boşluğu yok).
class AnaSayfaCubugu extends StatelessWidget {
  final bool parmakla, secili, ic;
  const AnaSayfaCubugu({super.key, this.parmakla = false, this.secili = false, this.ic = false});

  @override
  Widget build(BuildContext context) {
    final d = RenkliDugme(
        simge: Icons.home_rounded,
        yazi: 'Ana sayfa',
        renkler: Renk.ana,
        parmakla: parmakla,
        secili: secili,
        dokun: () => anaSayfayaDon(context));
    if (ic) return d;
    // Alt çubuk yeri (bottomNavigationBar) yükseklik sınırı vermez: düğme kendi boyunda kalsın.
    return SafeArea(
        top: false,
        child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [d])));
  }
}

class GeriDugmesi extends StatelessWidget {
  const GeriDugmesi({super.key});

  @override
  Widget build(BuildContext context) =>
      CiftSimge(ad: 'Geri', simge: Icons.arrow_back, dokun: () => Navigator.maybePop(context));
}

/// Renk geçişli büyük düğme. VoiceOver tek öğe olarak "yazı. açıklama, düğme" okur.
class RenkliDugme extends StatelessWidget {
  final IconData simge;
  final String yazi;
  final String? aciklama;
  final List<Color> renkler;
  final VoidCallback? dokun;
  final bool buyuk;
  final bool mesgul;
  final bool parmakla; // dokunuşu üst öğe izler (giriş ekranında parmak gezdirme); [dokun] VoiceOver içindir
  final bool secili;
  final bool dikey; // dar yer: simge üstte, yazı altta
  final bool tek; // tek dokunuşla çalışır (mikrofon); diğerleri iki kez dokununca ([Cift])
  const RenkliDugme({
    super.key,
    required this.simge,
    required this.yazi,
    required this.renkler,
    required this.dokun,
    this.aciklama,
    this.buyuk = false,
    this.mesgul = false,
    this.parmakla = false,
    this.secili = false,
    this.dikey = false,
    this.tek = false,
  });

  @override
  Widget build(BuildContext context) {
    final acik = dokun != null;
    final r = Theme.of(context).colorScheme;
    final yaziRengi = !acik
        ? r.onSurfaceVariant
        : renkler == Renk.dinliyor
            ? Colors.white
            : Renk.yazi;
    final baslik = Text(yazi,
        style: TextStyle(fontSize: buyuk ? 28 : 20, fontWeight: FontWeight.w700, color: yaziRengi));
    return Semantics(
      button: true,
      enabled: acik,
      label: aciklama == null ? yazi : '$yazi. $aciklama',
      onTap: dokun,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(buyuk ? 28 : 18),
            border: secili ? Border.all(color: Renk.yazi, width: 5) : null,
            color: acik ? null : r.surfaceContainerHighest,
            gradient: acik
                ? LinearGradient(colors: renkler, begin: Alignment.topLeft, end: Alignment.bottomRight)
                : null,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(buyuk ? 28 : 18),
            onTap: parmakla ? null : tek ? dokun : (dokun == null ? null : () => Cift.adiniSoyle(yazi)),
            onDoubleTap: parmakla || tek ? null : dokun,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: buyuk ? 24 : 16, vertical: buyuk ? 30 : dikey ? 26 : 20),
              child: dikey
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      if (mesgul)
                        SizedBox.square(dimension: 40, child: CircularProgressIndicator(strokeWidth: 3, color: yaziRengi))
                      else
                        Icon(simge, size: 40, color: yaziRengi),
                      const SizedBox(height: 4),
                      FittedBox(fit: BoxFit.scaleDown, child: baslik),
                    ])
                  : Row(
                children: [
                  if (mesgul)
                    SizedBox.square(
                        dimension: buyuk ? 52 : 32,
                        child: CircularProgressIndicator(strokeWidth: 3, color: yaziRengi))
                  else
                    Icon(simge, size: buyuk ? 52 : 32, color: yaziRengi),
                  SizedBox(width: buyuk ? 20 : 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Tek kelime büyük yazıda ortadan bölünmesin: sığmazsa küçülür.
                        if (yazi.contains(' ')) baslik else FittedBox(fit: BoxFit.scaleDown, child: baslik),
                        if (aciklama != null)
                          Text(aciklama!, style: TextStyle(fontSize: buyuk ? 16 : 15, color: yaziRengi)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bölüm başlığı (VoiceOver'da başlıktan başlığa atlanabilir).
class Baslik extends StatelessWidget {
  final String yazi;
  const Baslik(this.yazi, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Semantics(
          header: true,
          child: Text(yazi,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
        ),
      );
}

/// Ürün tablosunun bir satırı: yeşil kesin, sarı tek karede okundu, gri okunamadı.
class AlanSatiri extends StatelessWidget {
  final String alan;
  final String deger;
  final bool kesin;
  const AlanSatiri({super.key, required this.alan, required this.deger, required this.kesin});

  static const _simge = {
    'urun_adi': Icons.label_outline,
    'marka': Icons.storefront_outlined,
    'gramaj': Icons.scale_outlined,
    'skt': Icons.event_outlined,
    'fiyat': Icons.sell_outlined,
    'icindekiler': Icons.list_alt,
    'icindekiler_ilk5': Icons.list_alt,
    'kalori': Icons.local_fire_department_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final koyu = Theme.of(context).brightness == Brightness.dark;
    final bos = deger.isEmpty;
    final zemin = bos
        ? (koyu ? const Color(0xFF262A40) : const Color(0xFFE9E9F2))
        : kesin
            ? (koyu ? const Color(0xFF14432A) : const Color(0xFFD1FAE5))
            : (koyu ? const Color(0xFF4A3508) : const Color(0xFFFEF3C7));
    final yazi = koyu ? Colors.white : const Color(0xFF1B1B2F);
    final ad = alanEtiketi[alan]!;
    return Semantics(
      label: '${ad.trim()}: ${bos ? 'okunamadı' : deger}${bos || kesin ? '' : ', emin değilim'}',
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: zemin, borderRadius: BorderRadius.circular(14)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(_simge[alan] ?? Icons.restaurant_outlined, size: 20, color: yazi),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: Text(ad, style: TextStyle(fontWeight: FontWeight.w600, color: yazi))),
            const SizedBox(width: 8),
            Expanded(flex: 3, child: Text(bos ? '—' : deger, style: TextStyle(color: yazi))),
            if (!bos) Icon(kesin ? Icons.check_circle : Icons.help_outline, size: 18, color: yazi),
          ],
        ),
      ),
    );
  }
}

/// Alerji uyarısı; [uyari] boşsa yer kaplamaz.
class AlerjiBandi extends StatelessWidget {
  final String uyari;
  const AlerjiBandi(this.uyari, {super.key});

  @override
  Widget build(BuildContext context) => uyari.isEmpty
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFFFC2C2), borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            const Icon(Icons.warning_amber_rounded, color: Renk.yazi, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(uyari,
                  style: const TextStyle(color: Renk.yazi, fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ]),
        );
}

/// Giriş ekranında bir köşeyi dolduran düğme. Dokunuşu ana sayfa izler (parmak gezdirme); [dokun] VoiceOver içindir.
class KoseDugmesi extends StatelessWidget {
  final IconData simge;
  final String yazi;
  final List<Color> renkler;
  final VoidCallback dokun;
  final bool secili; // parmak bunun üstünde
  const KoseDugmesi(
      {super.key,
      required this.simge,
      required this.yazi,
      required this.renkler,
      required this.dokun,
      this.secili = false});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: yazi,
        onTap: dokun,
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              border: secili ? Border.all(color: Renk.yazi, width: 5) : null,
              gradient: LinearGradient(colors: renkler, begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(simge, size: 72, color: Renk.yazi),
                    const SizedBox(height: 12),
                    Text(yazi, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Renk.yazi)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Her ana bölümde aynı yerde (sol üst) duran "Ana sayfa" düğmesi.
class AnaSayfaDugmesi extends StatelessWidget {
  const AnaSayfaDugmesi({super.key});

  @override
  Widget build(BuildContext context) =>
      CiftSimge(ad: 'Ana sayfa', simge: Icons.home, dokun: () => Navigator.maybePop(context));
}
