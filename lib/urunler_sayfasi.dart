// Ürünlerim: kaydedilen ürünler (en yenisi üstte). Dokununca ayrıntı sayfası açılır: bütün alanlar,
// kanıt fotoğrafları, "Özeti oku" ve "Ayrıntıları oku" düğmeleri, silme.
// Görme engelli kullanıcı için: satırlar büyük, her satır VoiceOver'da özetiyle okunur.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'alan_cikar.dart';
import 'ses/ozet_cumlesi.dart';
import 'ses/ses_servisi.dart';
import 'soru/soru_cevap.dart';
import 'stt/soru_dugmesi.dart';
import 'urun_kayitlari.dart';

class UrunlerSayfasi extends StatefulWidget {
  const UrunlerSayfasi({super.key});

  @override
  State<UrunlerSayfasi> createState() => _UrunlerSayfasiState();
}

class _UrunlerSayfasiState extends State<UrunlerSayfasi> {
  Directory? _klasor;
  List<UrunKaydi> _kayitlar = [];

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  Future<void> _yukle() async {
    final k = _klasor ?? await getApplicationDocumentsDirectory();
    final l = kayitlariOku(k);
    if (!mounted) return;
    setState(() {
      _klasor = k;
      _kayitlar = l;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Ürünlerim (${_kayitlar.length})')),
      body: _klasor == null
          ? const Center(child: CircularProgressIndicator())
          : _kayitlar.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Henüz kayıtlı ürün yok.\n"Ürün oku" ekranında ürünü okutup kaydedin.',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(8),
                  itemCount: _kayitlar.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, i) => _satir(_kayitlar[i]),
                ),
    );
  }

  Widget _satir(UrunKaydi k) {
    final foto = k.fotolar.isEmpty ? null : File('${_klasor!.path}/${k.fotolar.first}');
    final skt = k.deger['skt'] ?? '';
    final fiyat = k.deger['fiyat'] ?? '';
    final alt = [
      if (skt.isNotEmpty) 'SKT $skt',
      if (fiyat.isNotEmpty) '$fiyat TL',
      if (k.zaman != null) _tarih(k.zaman!),
    ].join('  ·  ');
    return Semantics(
      label: ozetCumlesi(k.satir),
      button: true,
      excludeSemantics: true,
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            final silindi = await Navigator.push<bool>(
                context, MaterialPageRoute(builder: (_) => UrunAyrintiSayfasi(kayit: k, klasor: _klasor!)));
            if (silindi == true) _yukle();
          },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: foto != null && foto.existsSync()
                        ? Image.file(foto, fit: BoxFit.cover, cacheWidth: 160)
                        : Container(color: Colors.grey.shade200, child: const Icon(Icons.inventory_2_outlined)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(k.baslik, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      if (alt.isNotEmpty) Text(alt, style: TextStyle(color: Colors.grey.shade700)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Özeti oku',
                  icon: const Icon(Icons.volume_up),
                  onPressed: () => SesServisi.ornek.oku(ozetCumlesi(k.satir)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _tarih(DateTime z) =>
    '${z.day.toString().padLeft(2, '0')}.${z.month.toString().padLeft(2, '0')} ${z.hour.toString().padLeft(2, '0')}:${z.minute.toString().padLeft(2, '0')}';

class UrunAyrintiSayfasi extends StatelessWidget {
  final UrunKaydi kayit;
  final Directory klasor;
  const UrunAyrintiSayfasi({super.key, required this.kayit, required this.klasor});

  Widget _alan(String a) {
    final (deger, kesin) = kayit.satir[a]!;
    return Semantics(
      label: '${alanEtiketi[a]}: ${deger.isEmpty ? 'okunamadı' : deger}',
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: deger.isEmpty ? Colors.grey.shade200 : (kesin ? Colors.green.shade50 : Colors.amber.shade50),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 120, child: Text(alanEtiketi[a]!, style: const TextStyle(fontWeight: FontWeight.w600))),
            Expanded(child: Text(deger.isEmpty ? '—' : deger)),
          ],
        ),
      ),
    );
  }

  Future<void> _sil(BuildContext context) async {
    final evet = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ürün silinsin mi?'),
        content: Text('${kayit.baslik}\n\nListeden kalkar; kayıt silinenler.csv dosyasında saklanır.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
        ],
      ),
    );
    if (evet != true || !context.mounted) return;
    kaydiSil(klasor, kayit);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final fotolar = [
      for (final f in kayit.fotolar)
        if (File('${klasor.path}/$f').existsSync()) File('${klasor.path}/$f'),
    ];
    final ses = SesServisi.ornek;
    return Scaffold(
      appBar: AppBar(
        title: Text(kayit.baslik, overflow: TextOverflow.ellipsis),
        actions: [IconButton(tooltip: 'Sil', icon: const Icon(Icons.delete_outline), onPressed: () => _sil(context))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: ses.hazirlaniyor,
            builder: (context, mesgul, _) => Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.volume_up),
                    label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Özeti oku')),
                    onPressed: mesgul ? null : () => ses.oku(ozetCumlesi(kayit.satir)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.list_alt),
                    label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Ayrıntıları oku')),
                    onPressed: mesgul ? null : () => ses.oku(ayrintiCumlesi(kayit.satir)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SoruDugmesi(cevapVer: (s) => cevapla(s, kayit.satir).metin),
          const SizedBox(height: 8),
          for (final a in ['urun_adi', 'marka', 'gramaj', 'skt', 'fiyat', 'icindekiler_ilk5']) _alan(a),
          const Padding(
            padding: EdgeInsets.only(top: 14, bottom: 2),
            child: Text('Besin değerleri (100 g / 100 ml)', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (final a in ['kalori', ...besinAlanlari]) _alan(a),
          if (fotolar.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.only(top: 14, bottom: 6),
              child: Text('Fotoğraflar', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            for (final f in fotolar)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(f, cacheWidth: 900, semanticLabel: 'Ürün fotoğrafı'),
                ),
              ),
          ],
          if (kayit.zaman != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Kaydedildi: ${_tarih(kayit.zaman!)}', style: TextStyle(color: Colors.grey.shade700)),
            ),
        ],
      ),
    );
  }
}
