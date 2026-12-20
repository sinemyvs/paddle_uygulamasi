// Ürünlerim: kaydedilen ürünler (en yenisi üstte). Dokununca ayrıntı sayfası açılır: bütün alanlar,
// kanıt fotoğrafları, "Özeti oku" ve "Ayrıntıları oku" düğmeleri, silme.
// Görme engelli kullanıcı için: satırlar büyük, her satır VoiceOver'da özetiyle okunur.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:path_provider/path_provider.dart';

import 'alan_cikar.dart';
import 'gorunum.dart';
import 'ses/ozet_cumlesi.dart';
import 'ses/ses_servisi.dart';
import 'soru/soru_cevap.dart' show katla;
import 'stt/soru_dugmesi.dart';
import 'urun_kayitlari.dart';
import 'yardim_sayfasi.dart' show SusturDugmesi;

class UrunlerSayfasi extends StatefulWidget {
  final Directory? klasor; // verilmezse uygulamanın kayıt klasörü
  const UrunlerSayfasi({super.key, this.klasor});

  @override
  State<UrunlerSayfasi> createState() => _UrunlerSayfasiState();
}

class _UrunlerSayfasiState extends State<UrunlerSayfasi> {
  Directory? _klasor;
  List<UrunKaydi> _kayitlar = [];
  String _aranan = '';
  bool _tariheGore = false;

  @override
  void initState() {
    super.initState();
    _klasor = widget.klasor;
    if (_klasor != null) {
      _kayitlar = kayitlariOku(_klasor!);
    } else {
      _yukle();
    }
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

  List<UrunKaydi> get _gorunen {
    final kelimeler = katla(_aranan).split(' ');
    final l = [
      for (final k in _kayitlar)
        if (kelimeler.every(katla(['urun_adi', 'marka', 'gramaj', 'icindekiler', 'icindekiler_ilk5']
            .map((a) => k.deger[a] ?? '')
            .join(' ')).contains)) k,
    ];
    if (_tariheGore) {
      final uzak = DateTime(9999); // tarihi okunamayanlar sona
      l.sort((a, b) =>
          (sktSonGun(a.deger['skt'] ?? '') ?? uzak).compareTo(sktSonGun(b.deger['skt'] ?? '') ?? uzak));
    }
    return l;
  }

  Future<void> _ac(UrunKaydi k) async {
    final silindi = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => UrunAyrintiSayfasi(kayit: k, klasor: _klasor!)));
    if (silindi == true) _yukle();
  }

  @override
  Widget build(BuildContext context) {
    final l = _gorunen;
    return Scaffold(
      appBar: AppBar(title: Text('Ürünlerim (${_kayitlar.length})'), actions: const [SusturDugmesi()]),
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
              : ListView(
                  padding: const EdgeInsets.all(16),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    TextField(
                      decoration: InputDecoration(
                        labelText: 'Ürün ara',
                        hintText: 'Ad, marka ya da malzeme',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onChanged: (v) => setState(() => _aranan = v),
                    ),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, children: [
                      ChoiceChip(
                        label: const Text('En yeni'),
                        selected: !_tariheGore,
                        onSelected: (_) => setState(() => _tariheGore = false),
                      ),
                      ChoiceChip(
                        label: const Text('Tarihi en yakın'),
                        selected: _tariheGore,
                        onSelected: (_) => setState(() => _tariheGore = true),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    if (l.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Aramanıza uyan ürün yok.', textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
                      ),
                    for (final k in l)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: UrunKarti(kayit: k, klasor: _klasor!, dokun: () => _ac(k)),
                      ),
                  ],
                ),
    );
  }
}

/// Listedeki ürün: fotoğraf, ad, tarih, fiyat. VoiceOver özeti okur; "Özeti oku" ek eylem olarak da var.
class UrunKarti extends StatelessWidget {
  final UrunKaydi kayit;
  final Directory klasor;
  final VoidCallback dokun;
  const UrunKarti({super.key, required this.kayit, required this.klasor, required this.dokun});

  @override
  Widget build(BuildContext context) {
    final k = kayit;
    final renk = Theme.of(context).colorScheme;
    final foto = k.fotolar.isEmpty ? null : File('${klasor.path}/${k.fotolar.first}');
    final skt = k.deger['skt'] ?? '';
    final fiyat = k.deger['fiyat'] ?? '';
    final durum = sktDurumu(skt, DateTime.now());
    final alt = [
      if (skt.isNotEmpty) 'SKT $skt',
      if (fiyat.isNotEmpty) '$fiyat TL',
    ].join('  ·  ');
    void oku() => _seslendir(context, ozetCumlesi(k.satir));
    return Semantics(
      label: '${durum == null ? '' : '$durum. '}${ozetCumlesi(k.satir)}',
      button: true,
      onTap: dokun,
      customSemanticsActions: {const CustomSemanticsAction(label: 'Özeti oku'): oku},
      excludeSemantics: true,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: dokun,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox.square(
                    dimension: 68,
                    child: foto != null && foto.existsSync()
                        ? Image.file(foto, fit: BoxFit.cover, cacheWidth: 200)
                        : ColoredBox(
                            color: renk.primaryContainer,
                            child: Icon(Icons.inventory_2_outlined, color: renk.onPrimaryContainer)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(k.baslik,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                      if (alt.isNotEmpty) Text(alt, style: TextStyle(color: renk.onSurfaceVariant)),
                      if (durum != null)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: durum == 'Tarihi geçmiş' ? const Color(0xFFFFC2C2) : const Color(0xFFFFE08A),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(durum,
                              style: const TextStyle(color: Renk.yazi, fontWeight: FontWeight.w600)),
                        ),
                    ],
                  ),
                ),
                IconButton(tooltip: 'Özeti oku', icon: Icon(Icons.volume_up, color: renk.primary), onPressed: oku),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _seslendir(BuildContext context, String metin) async {
  final m = ScaffoldMessenger.of(context);
  try {
    await SesServisi.ornek.oku(metin);
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text('Seslendirilemedi: $e')));
  }
}

String _tarih(DateTime z) =>
    '${z.day.toString().padLeft(2, '0')}.${z.month.toString().padLeft(2, '0')} ${z.hour.toString().padLeft(2, '0')}:${z.minute.toString().padLeft(2, '0')}';

class UrunAyrintiSayfasi extends StatelessWidget {
  final UrunKaydi kayit;
  final Directory klasor;
  final bool hemenSor; // açılınca mikrofon başlasın
  const UrunAyrintiSayfasi({super.key, required this.kayit, required this.klasor, this.hemenSor = false});

  Widget _alan(String a) {
    final (deger, kesin) = kayit.satir[a]!;
    return AlanSatiri(alan: a, deger: deger, kesin: kesin);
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
        actions: [
          const SusturDugmesi(),
          IconButton(tooltip: 'Sil', icon: const Icon(Icons.delete_outline), onPressed: () => _sil(context)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: ses.hazirlaniyor,
            builder: (context, mesgul, _) => Row(
              children: [
                Expanded(
                  child: RenkliDugme(
                    simge: Icons.volume_up,
                    yazi: 'Özeti oku',
                    renkler: Renk.dinle,
                    dokun: mesgul ? null : () => _seslendir(context, ozetCumlesi(kayit.satir)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RenkliDugme(
                    simge: Icons.list_alt,
                    yazi: 'Ayrıntıyı oku',
                    renkler: Renk.oku,
                    dokun: mesgul ? null : () => _seslendir(context, ayrintiCumlesi(kayit.satir)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SoruDugmesi(urun: () => (kayit.satir, ''), hemen: hemenSor),
          const SizedBox(height: 8),
          for (final a in ['urun_adi', 'marka', 'gramaj', 'skt', 'fiyat']) _alan(a),
          _alan((kayit.deger['icindekiler'] ?? '').isEmpty ? 'icindekiler_ilk5' : 'icindekiler'),
          const Baslik('Besin değerleri (100 g / 100 ml)'),
          for (final a in ['kalori', ...besinAlanlari]) _alan(a),
          if (fotolar.isNotEmpty) ...[
            const Baslik('Fotoğraflar'),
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
              child: Text('Kaydedildi: ${_tarih(kayit.zaman!)}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
        ],
      ),
    );
  }
}
