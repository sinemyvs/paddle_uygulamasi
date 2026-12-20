// Ayarlar sekmesi: ses, kamera, görünüm, kayıtları gönderme, geliştirici bölümü.
import 'dart:io';

import 'package:flutter/material.dart';

import 'ayarlar.dart';
import 'deneme_sayfasi.dart';
import 'gonder.dart';
import 'gorunum.dart';
import 'ses/ses_servisi.dart';

class AyarlarSayfasi extends StatefulWidget {
  final Directory klasor;
  const AyarlarSayfasi({super.key, required this.klasor});

  @override
  State<AyarlarSayfasi> createState() => _AyarlarSayfasiState();
}

class _AyarlarSayfasiState extends State<AyarlarSayfasi> {
  final _a = Ayarlar.ornek;
  bool _gonderiliyor = false;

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
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListenableBuilder(
        listenable: _a,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const Baslik('Ses'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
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
                _secenekler('Konuşma hızı', Icons.speed, Ayarlar.hizlar, _a.hiz, (v) {
                  _a.degistir((a) => a.hiz = v);
                  _dene();
                }),
              ]),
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
    );
  }
}
