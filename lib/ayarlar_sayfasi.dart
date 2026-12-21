// Ayarlar sekmesi: ses, kamera, görünüm, kayıtları gönderme, geliştirici bölümü.
import 'dart:io';

import 'package:flutter/material.dart';

import 'alerji_sayfasi.dart';
import 'ayarlar.dart';
import 'deneme_sayfasi.dart';
import 'gonder.dart';
import 'gorunum.dart';
import 'hakkinda_sayfasi.dart';
import 'ses/ses_servisi.dart';
import 'soru/alerji.dart' show alerjiAdi;
import 'stt/sesli_secim.dart';
import 'telefon.dart';

class AyarlarSayfasi extends StatefulWidget {
  final Directory klasor;
  const AyarlarSayfasi({super.key, required this.klasor});

  @override
  State<AyarlarSayfasi> createState() => _AyarlarSayfasiState();
}

class _AyarlarSayfasiState extends State<AyarlarSayfasi> {
  final _a = Ayarlar.ornek;
  bool _gonderiliyor = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && SesliSecim.acik(context)) {
        SesliSecim.ornek.soyle('Ayarlar. En üstte alerjileriniz, altında sesli menü ve konuşma hızı var.');
      }
    });
  }

  void _bildir(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _gonder() async {
    setState(() => _gonderiliyor = true);
    try {
      final oldu = await dosyalariGonder(context, widget.klasor);
      if (!oldu && mounted) _bildir('Gönderilecek dosya yok.');
    } catch (e) {
      if (mounted) _bildir('Gönderilemedi: $e');
    } finally {
      if (mounted) setState(() => _gonderiliyor = false);
    }
  }

  List<File> get _sesKayitlari => [
        for (final f in widget.klasor.listSync().whereType<File>())
          if (RegExp(r'soru_\d{8}_\d{6}\.wav$').hasMatch(f.path)) f,
      ];

  Future<void> _sesleriSil(List<File> l) async {
    final evet = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ses kayıtları silinsin mi?'),
        content: Text('${l.length} soru kaydı kalıcı olarak silinir. Ürünleriniz silinmez.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
        ],
      ),
    );
    if (evet != true || !mounted) return;
    try {
      for (final f in l) {
        f.deleteSync();
      }
      _bildir('Ses kayıtları silindi.');
    } catch (e) {
      _bildir('Silinemedi: $e');
    }
    setState(() {});
  }

  Future<void> _tarihBildirimi(bool ac) async {
    if (ac && !await Telefon.bildirimIzni()) {
      if (mounted) _bildir('Bildirim izni yok. iPhone Ayarlarında Sesli Etiket bölümünden açabilirsiniz.');
      return;
    }
    _a.degistir((a) => a.tarihBildirimi = ac);
    await Telefon.bildirimleriYenile(widget.klasor);
  }

  Future<void> _dene() async {
    try {
      await SesServisi.ornek.oku('Konuşma hızı böyle.');
    } catch (e) {
      if (mounted) _bildir('Seslendirilemedi: $e');
    }
  }

  Widget _secenekler<T>(String ad, IconData simge, Map<T, String> l, T secili, void Function(T) sec) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(simge),
              const SizedBox(width: 16),
              Expanded(child: Text(ad, style: const TextStyle(fontSize: 16))),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final e in l.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: e.key == secili,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (_) => sec(e.key),
                ),
            ]),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final sesler = _sesKayitlari;
    final mb = sesler.fold(0, (t, f) => t + f.lengthSync()) / 1e6;
    return DokununcaSus(
        child: Scaffold(
      appBar: AppBar(leading: const AnaSayfaDugmesi(), title: const Text('Ayarlar')),
      body: ListenableBuilder(
        listenable: _a,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const Baslik('Alerji uyarısı'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded),
                title: const Text('Alerjilerim'),
                subtitle: Text(_a.alerjiler.isEmpty
                    ? 'Seçerseniz üründe geçince uygulama uyarır'
                    : _a.alerjiler.map(alerjiAdi).join(', ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AlerjiSayfasi())),
              ),
            ),
            const Baslik('Hatırlatma'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                secondary: const Icon(Icons.notifications_outlined),
                title: const Text('Son kullanma tarihi bildirimi'),
                subtitle: const Text('Kayıtlı ürünler için 2 gün önce ve son gün saat 10.00'),
                value: _a.tarihBildirimi,
                onChanged: _tarihBildirimi,
              ),
            ),
            const Baslik('Ses'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                _secenekler(
                    'Sesli menü (açılışta konuşma)',
                    Icons.campaign_outlined,
                    const {
                      AcilisSozu.once: 'Önce uzun, sonra kısa',
                      AcilisSozu.uzun: 'Hep uzun',
                      AcilisSozu.kisa: 'Kısa',
                      AcilisSozu.kapali: 'Kapalı',
                    },
                    _a.acilis,
                    (v) => _a.degistir((a) => a.acilis = v)),
                SwitchListTile(
                  secondary: const Icon(Icons.record_voice_over_outlined),
                  title: const Text('Sesli yönlendirme'),
                  subtitle: const Text('Okurken neyin okunduğunu, neyin eksik kaldığını söyler'),
                  value: _a.yonlendirme,
                  onChanged: (v) => _a.degistir((a) => a.yonlendirme = v),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.volume_up_outlined),
                  title: const Text('Kaydedince özeti oku'),
                  value: _a.kayittaOku,
                  onChanged: (v) => _a.degistir((a) => a.kayittaOku = v),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.graphic_eq),
                  title: const Text('Okurken bip sesi'),
                  subtitle: const Text('Yazı ne kadar net görünüyorsa o kadar sık çalar'),
                  value: _a.bip,
                  onChanged: (v) => _a.degistir((a) => a.bip = v),
                ),
                _secenekler('Konuşma hızı', Icons.speed, Ayarlar.hizlar, _a.hiz, (v) {
                  _a.degistir((a) => a.hiz = v);
                  _dene();
                }),
              ]),
            ),
            const Baslik('Soru sorma'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                secondary: const Icon(Icons.psychology_outlined),
                title: const Text('Yapay zekâ yardımı'),
                subtitle: const Text('Soru anlaşılmazsa tahmin eder ve "Fiyatını mı sordunuz?" gibi sorar'),
                value: _a.yapayZeka,
                onChanged: (v) => _a.degistir((a) => a.yapayZeka = v),
              ),
            ),
            const Baslik('Kamera'),
            Card(
              child: _secenekler(
                'Yakınlaştırma (önerilen 2 kat)',
                Icons.zoom_in,
                {for (final y in Ayarlar.yakinliklar) y: '${y.toString().replaceAll('.0', '').replaceAll('.', ',')} kat'},
                _a.yakinlik,
                (v) => _a.degistir((a) => a.yakinlik = v),
              ),
            ),
            const Baslik('Görünüm'),
            Card(
              child: _secenekler(
                'Renk düzeni',
                Icons.palette_outlined,
                const {ThemeMode.system: 'Telefonla aynı', ThemeMode.light: 'Açık', ThemeMode.dark: 'Koyu'},
                _a.tema,
                (v) => _a.degistir((a) => a.tema = v),
              ),
            ),
            const Baslik('Kayıtlar'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.ios_share),
                title: const Text('Dosyaları gönder'),
                subtitle: const Text('Ürün tablosu, fotoğraflar, sorular ve ses kayıtları tek dosyada'),
                trailing: _gonderiliyor
                    ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.chevron_right),
                onTap: _gonderiliyor ? null : _gonder,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                SwitchListTile(
                  secondary: const Icon(Icons.mic_none),
                  title: const Text('Sorularımın sesini sakla'),
                  subtitle: const Text('Yalnız bu telefonda durur; siz göndermedikçe çıkmaz'),
                  value: _a.sesSakla,
                  onChanged: (v) => _a.degistir((a) => a.sesSakla = v),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Ses kayıtlarını sil'),
                  subtitle: Text(sesler.isEmpty
                      ? 'Kayıt yok'
                      : '${sesler.length} kayıt, ${mb.toStringAsFixed(1).replaceAll('.', ',')} MB'),
                  onTap: sesler.isEmpty ? null : () => _sesleriSil(sesler),
                ),
              ]),
            ),
            const Baslik('Uygulama'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('Hakkında'),
                subtitle: const Text('Gizlilik, kullanılan modeller ve lisanslar'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HakkindaSayfasi())),
              ),
            ),
            const Baslik('Geliştirici'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                SwitchListTile(
                  secondary: const Icon(Icons.developer_mode),
                  title: const Text('Geliştirici görünümü'),
                  subtitle: const Text('Kamera ekranında süre ölçümü ve model seçimi'),
                  value: _a.gelistirici,
                  onChanged: (v) => _a.degistir((a) => a.gelistirici = v),
                ),
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Hız denemesi'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const DenemeSayfasi())),
                ),
              ]),
            ),
          ],
        ),
      ),
    ));
  }
}
