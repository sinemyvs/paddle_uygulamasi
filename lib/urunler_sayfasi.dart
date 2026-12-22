// Ürünlerim: kaydedilen ürünler (en yenisi üstte). Dokununca ürün sayfası açılır: dört büyük düğme ve
// açılıp kapanan bölümler (bütün alanlar, pişirme, kanıt fotoğrafları), silme.
// Görme engelli kullanıcı için: satırlar büyük, her satır VoiceOver'da özetiyle okunur.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:path_provider/path_provider.dart';

import 'alan_cikar.dart';
import 'ayarlar.dart';
import 'gorunum.dart';
import 'ses/ozet_cumlesi.dart';
import 'ses/ses_servisi.dart';
import 'soru/alerji.dart';
import 'soru/karsilastir.dart';
import 'soru/soru_cevap.dart' show katla, malzemeler;
import 'soru/yapay_zeka.dart' show evetMi;
import 'stt/sesli_secim.dart';
import 'stt/soru_dugmesi.dart';
import 'stt/soru_servisi.dart';
import 'parmak.dart';
import 'telefon.dart';
import 'urun_kayitlari.dart';
import 'yardim_sayfasi.dart' show SusturDugmesi;
import 'yonlendirme/komut.dart';

class UrunlerSayfasi extends StatefulWidget {
  final Directory? klasor; // verilmezse uygulamanın kayıt klasörü
  final bool kameradan; // kamera ekranının üstünde açıldı: geri oraya döner, sesli karşılama yok
  const UrunlerSayfasi({super.key, this.klasor, this.kameradan = false});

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
    if (!widget.kameradan) WidgetsBinding.instance.addPostFrameCallback((_) => _karsila());
  }

  Future<void> _karsila() async {
    if (!mounted || !SesliSecim.acik(context)) return;
    final son = _kayitlar.firstOrNull;
    if (son == null) return SesliSecim.ornek.soyle('Henüz kayıtlı ürün yok.');
    final metin = await SesliSecim.ornek.sor('${_kayitlar.length} kayıtlı ürününüz var. '
        'Son ürün ${son.baslik.replaceAll(' · ', ', ')}. Dinlemek ister misiniz?');
    if (metin == null || !mounted) return;
    if (evetMi(metin) == true) return _seslendir(context, urunOzeti(son.satir));
    if (kameraKomutu(metin) == Komut.anaSayfa) anaSayfayaDon(context);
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

  Future<void> _ac(UrunKaydi k, {bool hemenSor = false}) async {
    final silindi = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => UrunAyrintiSayfasi(kayit: k, klasor: _klasor!, hemenSor: hemenSor)));
    if (silindi == true) _yukle();
  }

  @override
  Widget build(BuildContext context) {
    final l = _gorunen;
    return DokununcaSus(
        child: Scaffold(
      bottomNavigationBar: const AnaSayfaCubugu(),
      appBar: AppBar(
          leading: widget.kameradan ? const GeriDugmesi() : const AnaSayfaDugmesi(),
          title: Text('Ürünlerim (${_kayitlar.length})'),
          actions: const [SusturDugmesi()]),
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
                    Row(children: [
                      Expanded(
                        child: RenkliDugme(
                          simge: Icons.volume_up,
                          yazi: 'Son ürünü dinle',
                          renkler: Renk.dinle,
                          dokun: () => _seslendir(context, urunOzeti(_kayitlar.first.satir)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: RenkliDugme(
                          simge: Icons.mic,
                          yazi: 'Son ürüne sor',
                          renkler: Renk.sor,
                          dokun: () => _ac(_kayitlar.first, hemenSor: true),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 14),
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
                      for (final (yazi, tarih) in [('En yeni', false), ('Tarihi en yakın', true)])
                        Cift(
                          ad: 'Sırala: $yazi${_tariheGore == tarih ? ', seçili' : ''}',
                          dokun: () => setState(() => _tariheGore = tarih),
                          child: ChoiceChip(label: Text(yazi), selected: _tariheGore == tarih, onSelected: (_) {}),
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
    ));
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
    void oku() => _seslendir(context, urunOzeti(k.satir));
    final uyari = alerjiUyarisi(alerjiBul(k.satir, Ayarlar.ornek.alerjiler));
    return Semantics(
      label: '${uyari.isEmpty ? '' : '$uyari '}${ozetCumlesi(k.satir)}',
      button: true,
      onTap: dokun,
      customSemanticsActions: {const CustomSemanticsAction(label: 'Özeti oku'): oku},
      excludeSemantics: true,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // Bir kez dokununca kısa adı, iki kez dokununca ürün açılır.
          onTap: () => Cift.adiniSoyle(k.baslik.replaceAll(' · ', ', ')),
          onDoubleTap: dokun,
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
                      if (uyari.isNotEmpty)
                        const Row(children: [
                          Icon(Icons.warning_amber_rounded, size: 18),
                          SizedBox(width: 4),
                          Expanded(child: Text('Alerji uyarısı', style: TextStyle(fontWeight: FontWeight.w700))),
                        ]),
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
                Cift(ad: 'Özeti oku', dokun: oku,
                    child: IconButton(tooltip: 'Özeti oku', icon: Icon(Icons.volume_up, color: renk.primary), onPressed: oku)),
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

/// Ürün sayfası, ana sayfa gibi: dört büyük düğme ekranı doldurur (gezdirince adı söylenir, iki kez dokununca
/// çalışır; Soru sor tek dokunuşla açılır). Altta boydan boya "Ayrıntılar": açınca bütün bilgiler, içindekiler,
/// besin değerleri, pişirme ve fotoğraflar alta açılır, düğmeler küçülür; yeniden basınca kapanır.
class UrunAyrintiSayfasi extends StatefulWidget {
  final UrunKaydi kayit;
  final Directory klasor;
  final bool hemenSor; // "Son ürüne sor": sayfa açılınca dinlemeye başlar
  const UrunAyrintiSayfasi({super.key, required this.kayit, required this.klasor, this.hemenSor = false});

  @override
  State<UrunAyrintiSayfasi> createState() => _UrunAyrintiSayfasiState();
}

class _UrunAyrintiSayfasiState extends State<UrunAyrintiSayfasi> {
  final _soru = GlobalKey<SoruDugmesiState>();
  final _ozetYeri = GlobalKey(), _ayrintiYeri = GlobalKey(), _soruYeri = GlobalKey(), _anaYeri = GlobalKey();
  final _acYeri = GlobalKey();
  bool _acik = false;

  UrunKaydi get kayit => widget.kayit;
  Directory get klasor => widget.klasor;
  Map<String, (String, bool)> get _satir => kayit.satir;

  @override
  void initState() {
    super.initState();
    if (!widget.hemenSor) WidgetsBinding.instance.addPostFrameCallback((_) => _karsila());
  }

  Future<void> _karsila() async {
    if (!mounted || !SesliSecim.acik(context)) return;
    await SesliSecim.ornek.soyle('${kayit.baslik.replaceAll(' · ', ', ')}. '
        'Özeti dinle, ayrıntıyı dinle ya da karşılaştır diyebilir, soru da sorabilirsiniz.');
    await _sonraDinle();
  }

  /// Söz bitince mikrofon açılır (kamera ekranındaki gibi); konuşulmazsa kapanır.
  Future<void> _sonraDinle() async {
    if (!mounted || !SesliSecim.acik(context)) return;
    if (await SesServisi.ornek.bitmesiniBekle() && mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
      await _soru.currentState?.kendiligindenDinle();
    }
  }

  Future<void> _soyle(String metin, {bool dinle = true}) async {
    await _seslendir(context, metin);
    if (dinle) _sonraDinle();
  }

  /// Mikrofona söylenen kısa söz bir düğmenin adıysa o yapılır; değilse sorudur.
  Future<bool> _komut(String metin) async {
    final k = katla(metin).split(' ');
    if (k.length > 4) return false;
    bool var_(String s) => k.any((w) => w.startsWith(s));
    if (var_('ayrinti')) {
      await _soyle(ayrintiCumlesi(_satir));
    } else if (var_('ozet') || k.first == 'dinle') {
      await _soyle(urunOzeti(_satir));
    } else if (var_('karsilastir')) {
      await _karsilastir();
    } else if (kameraKomutu(metin) == Komut.tekrar) {
      await _soyle(SesServisi.ornek.sonMetin.isEmpty ? urunOzeti(_satir) : SesServisi.ornek.sonMetin);
    } else if (kameraKomutu(metin) == Komut.anaSayfa) {
      if (mounted) anaSayfayaDon(context);
    } else if (k.length == 1 && var_('geri')) {
      if (mounted) Navigator.maybePop(context);
    } else {
      return false;
    }
    return true;
  }

  /// Alttaki düğmelerden biri: mikrofon açıksa önce kapanır.
  Future<void> _dugme(Future<void> Function() yap) async {
    if (SoruServisi.ornek.dinliyor.value) {
      try {
        await SoruServisi.ornek.bitir();
      } catch (_) {}
    }
    if (mounted) await yap();
  }

  /// İkinci ürün seçilir, fark okunur ve ekranda yazılır.
  Future<void> _karsilastir() async {
    final digerleri = [for (final k in kayitlariOku(klasor)) if (k.no != kayit.no) k];
    if (digerleri.isEmpty) return _soyle('Karşılaştırmak için en az iki kayıtlı ürün gerekir.');
    final secilen = await showModalBottomSheet<UrunKaydi>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
            const Baslik('Hangi ürünle karşılaştırılsın?'),
            for (final k in digerleri)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: RenkliDugme(
                  simge: Icons.inventory_2_outlined,
                  yazi: k.baslik,
                  renkler: Renk.urunler,
                  dokun: () => Navigator.pop(c, k),
                ),
              ),
          ]),
        ),
      ),
    );
    if (secilen == null || !mounted) return;
    final metin = karsilastir(kayit, secilen);
    _seslendir(context, metin);
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Karşılaştırma'),
        content: SingleChildScrollView(child: Text(metin)),
        actions: [Cift(ad: 'Tamam', dokun: () => Navigator.pop(c), child: FilledButton(onPressed: () {}, child: const Text('Tamam')))],
      ),
    );
    SesServisi.ornek.durdur();
  }

  Future<void> _sil() async {
    final evet = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ürün silinsin mi?'),
        content: Text('${kayit.baslik}\n\nListeden kalkar; kayıt silinenler.csv dosyasında saklanır.'),
        actions: [
          Cift(ad: 'Vazgeç', dokun: () => Navigator.pop(c, false), child: TextButton(onPressed: () {}, child: const Text('Vazgeç'))),
          Cift(ad: 'Sil', dokun: () => Navigator.pop(c, true), child: FilledButton(onPressed: () {}, child: const Text('Sil'))),
        ],
      ),
    );
    if (evet != true || !mounted) return;
    kaydiSil(klasor, kayit);
    Telefon.bildirimleriYenile(klasor);
    Navigator.pop(context, true);
  }

  Widget _alan(String a) {
    final (deger, kesin) = _satir[a]!;
    return AlanSatiri(alan: a, deger: deger, kesin: kesin);
  }

  void _ayrintilar(List<String> bolumler) {
    setState(() => _acik = !_acik);
    SesServisi.ornek.durdur();
    if (SesliSecim.acik(context)) {
      SesliSecim.ornek.soyle(_acik ? 'Ayrıntılar açıldı: ${bolumler.join(', ')}.' : 'Ayrıntılar kapandı.');
    }
  }

  Widget _buyuk(GlobalKey yer, IconData simge, String yazi, List<Color> renkler, VoidCallback dokun, GlobalKey? secili) =>
      Expanded(
        child: Padding(
          key: yer,
          padding: const EdgeInsets.all(5),
          child: KoseDugmesi(simge: simge, yazi: yazi, renkler: renkler, secili: yer == secili, dokun: dokun),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final fotolar = [
      for (final f in kayit.fotolar)
        if (File('${klasor.path}/$f').existsSync()) File('${klasor.path}/$f'),
    ];
    final icAlan = icindekilerAlani(_satir);
    final malzeme = malzemeler(_satir).length;
    final pisirme = kayit.deger['pisirme'] ?? '';
    final durum = sktDurumu(kayit.deger['skt'] ?? '', DateTime.now());
    final bolumler = [
      'ürün bilgileri', 'içindekiler', 'besin değerleri',
      if (pisirme.isNotEmpty) 'pişirme',
      if (fotolar.isNotEmpty) 'fotoğraflar',
    ];
    void ozet() => _dugme(() => _soyle(urunOzeti(_satir)));
    void ayrinti() => _dugme(() => _soyle(ayrintiCumlesi(_satir)));
    void sor() => _soru.currentState?.dokun();
    void ana() => anaSayfayaDon(context);
    void ac() => _dugme(() async => _ayrintilar(bolumler));
    return DokununcaSus(
        child: Scaffold(
      appBar: AppBar(
        leading: const GeriDugmesi(),
        title: Text(kayit.baslik, overflow: TextOverflow.ellipsis),
        actions: [
          const SusturDugmesi(),
          CiftSimge(ad: 'Ürünü sil', simge: Icons.delete_outline, dokun: _sil),
        ],
      ),
      body: ParmakGezdirme(
        bolgeler: [
          ParmakBolgesi(_ozetYeri, 'Özeti dinle', ozet),
          ParmakBolgesi(_ayrintiYeri, 'Ayrıntıyı dinle', ayrinti),
          ParmakBolgesi(_soruYeri, 'Soru sor', sor, tek: true),
          ParmakBolgesi(_acYeri, _acik ? 'Ayrıntıları kapat' : 'Ayrıntılar', ac),
          ParmakBolgesi(_anaYeri, 'Ana sayfa', ana),
        ],
        yap: (secili) {
          final dugmeler = Padding(
            padding: const EdgeInsets.fromLTRB(7, 7, 7, 0),
            child: Column(children: [
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _buyuk(_ozetYeri, Icons.volume_up, 'Özeti dinle', Renk.dinle, ozet, secili),
                  _buyuk(_ayrintiYeri, Icons.record_voice_over, 'Ayrıntıyı dinle', Renk.oku, ayrinti, secili),
                ]),
              ),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: SoruServisi.ornek.dinliyor,
                      builder: (context, dinliyor, _) => Padding(
                        key: _soruYeri,
                        padding: const EdgeInsets.all(5),
                        child: KoseDugmesi(
                            simge: dinliyor ? Icons.stop : Icons.mic,
                            yazi: dinliyor ? 'Dinliyorum' : 'Soru sor',
                            renkler: Renk.sor,
                            secili: dinliyor || secili == _soruYeri,
                            dokun: sor),
                      ),
                    ),
                  ),
                ]),
              ),
            ]),
          );
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: AlerjiBandi(alerjiUyarisi(alerjiBul(_satir, Ayarlar.ornek.alerjiler))),
            ),
            // Kapalıyken düğmeler ekranı doldurur; ayrıntı açılınca küçülür.
            if (_acik) SizedBox(height: 250, child: dugmeler) else Expanded(child: dugmeler),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SoruDugmesi(
                  key: _soru, dugmeGizli: true, urun: () => (_satir, ''), komut: _komut, hemen: widget.hemenSor),
            ),
            Padding(
              key: _acYeri,
              padding: const EdgeInsets.fromLTRB(12, 5, 12, 8),
              child: RenkliDugme(
                parmakla: true,
                secili: secili == _acYeri,
                simge: _acik ? Icons.expand_less : Icons.expand_more,
                yazi: _acik ? 'Ayrıntıları kapat' : 'Ayrıntılar',
                aciklama: _acik ? null : 'Bilgiler, içindekiler, besin değerleri, resimler',
                renkler: Renk.yardim,
                dokun: ac,
              ),
            ),
            if (_acik)
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  children: [
                    const Baslik('Ürün bilgileri'),
                    if (durum != null)
                      Text(durum, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    for (final a in ['urun_adi', 'marka', 'gramaj', 'skt', 'fiyat']) _alan(a),
                    Baslik(malzeme == 0 ? 'İçindekiler' : 'İçindekiler ($malzeme malzeme)'),
                    _alan(icAlan),
                    const Baslik('Besin değerleri (100 g / 100 ml)'),
                    for (final a in ['kalori', ...besinAlanlari]) _alan(a),
                    if (pisirme.isNotEmpty) ...[
                      const Baslik('Pişirmeyle ilgili okunanlar'),
                      Text(pisirme, style: const TextStyle(fontSize: 17, height: 1.35)),
                    ],
                    if (fotolar.isNotEmpty) ...[
                      Baslik('Fotoğraflar (${fotolar.length})'),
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
                        child: Text('Kaydedildi: ${_tarih(kayit.zaman!)}',
                            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      ),
                  ],
                ),
              ),
            SafeArea(
              top: false,
              child: Padding(
                key: _anaYeri,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: AnaSayfaCubugu(ic: true, parmakla: true, secili: secili == _anaYeri),
              ),
            ),
          ]);
        },
      ),
    ));
  }
}
