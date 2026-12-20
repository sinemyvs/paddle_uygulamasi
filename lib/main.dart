// Ürün okuyucu. Altta dört sekme: Ana sayfa, Ürünlerim, Yardım, Ayarlar. Kamera ekranı ana sayfadan açılır.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'ayarlar.dart';
import 'ayarlar_sayfasi.dart';
import 'hakkinda_sayfasi.dart' show lisanslariKaydet;
import 'canli_sayfa.dart';
import 'gorunum.dart';
import 'ses/ozet_cumlesi.dart';
import 'ses/ses_servisi.dart';
import 'urun_kayitlari.dart';
import 'urunler_sayfasi.dart';
import 'yardim_sayfasi.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final klasor = await getApplicationDocumentsDirectory();
  Ayarlar.ornek.yukle(klasor);
  lisanslariKaydet();
  runApp(Uygulama(klasor: klasor));
}

class Uygulama extends StatelessWidget {
  final Directory klasor;
  const Uygulama({super.key, required this.klasor});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Ayarlar.ornek,
        builder: (context, _) => MaterialApp(
          title: 'Ürün Okuyucu',
          debugShowCheckedModeBanner: false,
          theme: temaYap(Brightness.light),
          darkTheme: temaYap(Brightness.dark),
          themeMode: Ayarlar.ornek.tema,
          home: Kabuk(klasor: klasor),
        ),
      );
}

class Kabuk extends StatefulWidget {
  final Directory klasor;
  const Kabuk({super.key, required this.klasor});

  @override
  State<Kabuk> createState() => _KabukState();
}

class _KabukState extends State<Kabuk> {
  int _sekme = 0;

  @override
  Widget build(BuildContext context) {
    // Sekme her açılışta yeniden kurulur: yeni kaydedilen ürün hemen görünür.
    return Scaffold(
      body: switch (_sekme) {
        0 => AnaSayfa(
            klasor: widget.klasor,
            urunlereGit: () => setState(() => _sekme = 1),
            yardimaGit: () => setState(() => _sekme = 2),
          ),
        1 => UrunlerSayfasi(klasor: widget.klasor),
        2 => const YardimSayfasi(),
        _ => AyarlarSayfasi(klasor: widget.klasor),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _sekme,
        onDestinationSelected: (i) => setState(() => _sekme = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Ana sayfa'),
          NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Ürünlerim'),
          NavigationDestination(icon: Icon(Icons.help_outline), selectedIcon: Icon(Icons.help), label: 'Yardım'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Ayarlar'),
        ],
      ),
    );
  }
}

class AnaSayfa extends StatefulWidget {
  final Directory klasor;
  final VoidCallback urunlereGit, yardimaGit;
  const AnaSayfa({super.key, required this.klasor, required this.urunlereGit, required this.yardimaGit});

  @override
  State<AnaSayfa> createState() => _AnaSayfaState();
}

class _AnaSayfaState extends State<AnaSayfa> {
  late List<UrunKaydi> _kayitlar = kayitlariOku(widget.klasor);

  Future<void> _ac(Widget sayfa) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => sayfa));
    if (mounted) setState(() => _kayitlar = kayitlariOku(widget.klasor));
  }

  Future<void> _oku(UrunKaydi k) async {
    try {
      await SesServisi.ornek.oku(ozetCumlesi(k.satir));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Seslendirilemedi: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final son = _kayitlar.firstOrNull;
    final yaklasan = [for (final k in _kayitlar.skip(1)) if (sktDurumu(k.deger['skt'] ?? '', DateTime.now()) != null) k];
    return Scaffold(
      appBar: AppBar(title: const Text('Ürün Okuyucu'), actions: const [SusturDugmesi()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          RenkliDugme(
            simge: Icons.photo_camera,
            yazi: 'Ürün oku',
            aciklama: 'Kamerayı ürüne tutun',
            renkler: Renk.oku,
            buyuk: true,
            dokun: () => _ac(const CanliSayfa()),
          ),
          const SizedBox(height: 16),
          RenkliDugme(
            simge: Icons.inventory_2,
            yazi: 'Ürünlerim',
            aciklama: _kayitlar.isEmpty ? 'Henüz kayıtlı ürün yok' : '${_kayitlar.length} kayıtlı ürün',
            renkler: Renk.urunler,
            buyuk: true,
            dokun: widget.urunlereGit,
          ),
          if (son != null) ...[
            const Baslik('Son ürün'),
            UrunKarti(kayit: son, klasor: widget.klasor, dokun: () => _ac(UrunAyrintiSayfasi(kayit: son, klasor: widget.klasor))),
            const SizedBox(height: 10),
            ValueListenableBuilder<bool>(
              valueListenable: SesServisi.ornek.hazirlaniyor,
              builder: (context, mesgul, _) => RenkliDugme(
                simge: Icons.volume_up,
                yazi: 'Son ürünü dinle',
                renkler: Renk.dinle,
                mesgul: mesgul,
                dokun: mesgul ? null : () => _oku(son),
              ),
            ),
            const SizedBox(height: 10),
            RenkliDugme(
              simge: Icons.mic,
              yazi: 'Son ürüne soru sor',
              renkler: Renk.sor,
              dokun: () => _ac(UrunAyrintiSayfasi(kayit: son, klasor: widget.klasor, hemenSor: true)),
            ),
          ] else ...[
            const SizedBox(height: 16),
            RenkliDugme(
              simge: Icons.help_outline,
              yazi: 'Nasıl kullanılır?',
              aciklama: 'Adımları okuyun ya da dinleyin',
              renkler: Renk.yardim,
              dokun: widget.yardimaGit,
            ),
          ],
          if (yaklasan.isNotEmpty) ...[
            const Baslik('Tarihi yaklaşan ya da geçen diğer ürünler'),
            for (final k in yaklasan.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: UrunKarti(
                    kayit: k, klasor: widget.klasor, dokun: () => _ac(UrunAyrintiSayfasi(kayit: k, klasor: widget.klasor))),
              ),
          ],
        ],
      ),
    );
  }
}
