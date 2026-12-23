// "Soru sor" düğmesi: bir kez dokun -> dinler (telefon kısa titrer); susunca kendisi durur
// (konuşma bekçisi, Silero VAD), istenirse bir kez daha dokunarak da bitirilir. VoiceOver'da basılı
// tutmak zor olduğu için basılı tutma yok. Anlaşılan soru üründen cevaplanır
// (soru/soru_cevap.dart); cevap sesli okunur, soru ve cevap ekranda yazılır. Kurallar anlamazsa yapay zekâ
// tahmin eder ve sorar ("Fiyatını mı sordunuz?"); mikrofon kendiliğinden açılır, "evet" / "hayır" denir ya da
// ekrandaki düğmeye dokunulur.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ayarlar.dart';
import '../cihaz.dart';
import '../gorunum.dart';
import '../ses/ses_servisi.dart';
import '../soru/soru_cevap.dart';
import '../soru/yapay_zeka.dart';
import 'konusma_bekcisi.dart';
import 'sesli_secim.dart';
import 'soru_servisi.dart';

class SoruDugmesi extends StatefulWidget {
  /// Sorulan ürün ve cevabın başına eklenecek söz. Soru bittiği anda çağrılır: canlı ekranda o ana kadar
  /// okunanlar kullanılır.
  final (Map<String, (String, bool)>, String) Function() urun;
  final void Function(String soru, String cevap)? cevaplandi;

  /// Sayfa açılınca hemen dinlemeye başlar ("Son ürüne soru sor"). VoiceOver açıkken başlamaz: mikrofon
  /// VoiceOver'ın sayfayı okuyan sesini duyardı.
  final bool hemen;

  /// Söz bir komutsa ("kaydet") yapıp true döner; false ise söz sorudur.
  final Future<bool> Function(String metin)? komut;

  /// Parmak gezdirmede ([ParmakGezdirme]) düğmenin yeri; verilirse dokunuşu üst öğe izler.
  final GlobalKey? parmakYeri;
  final bool secili;

  /// Ana düğme gizlenir (kamera ekranında üst yarı aynı işi yapar); anlaşılan söz ve Evet / Hayır görünür.
  final bool dugmeGizli;

  /// Anlaşılan söz ve cevap kamera görüntüsünün üstünde, okunaklı bir kutuda gösterilir (kamera ekranı).
  final bool kutulu;
  const SoruDugmesi({super.key, required this.urun, this.cevaplandi, this.hemen = false, this.komut,
      this.parmakYeri, this.secili = false, this.dugmeGizli = false, this.kutulu = false});

  @override
  State<SoruDugmesi> createState() => SoruDugmesiState();
}

class SoruDugmesiState extends State<SoruDugmesi> {
  final _soru = SoruServisi.ornek;
  bool _anliyor = false;
  bool _kendiliginden = false; // mikrofonu uygulama açtı: konuşulmazsa sessizce kapanır
  bool _devam = false; // cevap verildi: okununca mikrofon yeniden açılsın
  int _anlasilmayan = 0; // art arda; gürültüde "anlayamadım" döngüsü olmasın
  bool _basliyor = false; // model yüklenirken ikinci dokunuş yeni dinleme başlatmasın
  String? _hata;
  String? _cevap;
  Oneri? _oneri; // onay bekleyen yapay zekâ tahmini
  bool _onayDuyulmadi = false; // onay bir kez anlaşılmadı; sonraki söz yeni soru sayılır
  String _onerilenSoru = '';
  (Map<String, (String, bool)>, String)? _oneriUrunu; // soru sorulduğu andaki ürün

  @override
  void initState() {
    super.initState();
    _soru.canliMetin.value = ''; // önceki ürünün sorusu görünmesin
    _soru.hazirla().catchError((e) {
      if (mounted) setState(() => _hata = 'Konuşma modeli yüklenemedi: $e');
    });
    if (widget.hemen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !MediaQuery.accessibleNavigationOf(context)) _dokun();
      });
    }
  }

  @override
  void dispose() {
    if (_soru.dinliyor.value) _soru.bitir();
    _soru.onayBekliyor = false;
    super.dispose();
  }

  /// Mikrofonu uygulama açar ("Ürün okundu" dendikten sonra).
  Future<void> kendiligindenDinle() async {
    if (!mounted || _anliyor || _basliyor || _oneri != null || _soru.dinliyor.value) return;
    _kendiliginden = true;
    await _dokun();
  }

  /// Kullanıcı dokundu: dinlemeyi başlatır, dinliyorsa bitirir.
  Future<void> dokun() {
    if (!_soru.dinliyor.value) {
      _kendiliginden = false;
      _anlasilmayan = 0;
    }
    return _dokun();
  }

  /// Söz okunup bitince mikrofon yeniden açılır; konuşulmazsa sessizce kapanır.
  Future<void> _sohbet() async {
    if (!_devam) return;
    _devam = false;
    if (!mounted || !SesliSecim.acik(context)) return;
    if (await SesServisi.ornek.bitmesiniBekle() && mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
      await kendiligindenDinle();
    }
  }

  Future<void> _dokun() async {
    if (_anliyor || _basliyor) return;
    _basliyor = true;
    await _soru.kapaniyor; // sesli menünün mikrofonu kapanıyor olabilir
    _basliyor = false;
    if (mounted) {
      setState(() {
        _hata = null;
        if (_oneri == null) _cevap = null; // onay sorusu ekranda kalsın
      });
    }
    try {
      if (!_soru.dinliyor.value) {
        _basliyor = true;
        final izin = await _soru.baslat(kendiBitti: _dokun, amac: _kendiliginden ? 'devam' : 'soru');
        _basliyor = false;
        if (!izin) {
          final soz = 'Mikrofon izni yok. $ayarYeri mikrofonu açın.';
          if (mounted) setState(() => _hata = soz);
          await SesServisi.ornek.oku(soz);
        }
        if (izin) HapticFeedback.mediumImpact();
        return;
      }
      if (mounted) setState(() => _anliyor = true);
      _soru.cevaplaniyor = true; // canlı ekran bu sırada kamera karesi okumaz
      final metin = await _soru.bitir();
      HapticFeedback.lightImpact();
      await _isle(_soru.sonDurum == BekciDurumu.sessiz ? null : metin);
    } catch (e) {
      if (mounted) setState(() => _hata = 'Dinleme hatası: $e');
    } finally {
      _soru.cevaplaniyor = false;
      _basliyor = false;
      if (mounted) setState(() => _anliyor = false);
      _sohbet(); // beklenmez
    }
  }

  /// [metin] null: hiç konuşma duyulmadı.
  Future<void> _isle(String? metin) async {
    if (_oneri != null) {
      final onay = metin == null ? null : evetMi(metin);
      if (onay != null) return _onayla(onay);
      // Evet / hayır yerine yeni bir soru sorulmuş olabilir.
      final yeniSoru = metin != null && metin.isNotEmpty &&
          (_onayDuyulmadi || cevapla(metin, _oneriUrunu!.$1).tur != 'anlasilmadi');
      if (!yeniSoru) {
        _onayDuyulmadi = true;
        _soru.onayBekliyor = false; // düğmeler kalır, yönlendirme susmaya devam etmesin
        return _soyle('Duyamadım. Ekrandaki evet ya da hayır düğmesine dokunabilirsiniz.');
      }
      _oneriyiBirak('yeni soru');
    }
    final kendiliginden = _kendiliginden;
    _kendiliginden = false;
    if (metin == null && kendiliginden) return;
    if (metin == null) return _soyle('Sizi duyamadım, lütfen tekrar sorun.');
    if (metin.isEmpty) {
      _devam = ++_anlasilmayan < 2;
      return _soyle('Anlayamadım, lütfen tekrar sorun.');
    }
    if (await widget.komut?.call(metin) ?? false) {
      _anlasilmayan = 0;
      return;
    }
    if (!mounted) return;
    final urun = widget.urun();
    var cevap = cevapla(metin, urun.$1);
    if (cevap.tur == 'anlasilmadi' && Ayarlar.ornek.yapayZeka) {
      final (oneri, pisirme) = await _tahmin(metin);
      if (!mounted) return;
      if (oneri != null) {
        setState(() {
          _oneri = oneri;
          _onayDuyulmadi = false;
          _onerilenSoru = metin;
          _oneriUrunu = urun;
        });
        _soru.onayBekliyor = true;
        await _soyle(oneri.soru);
        if (mounted) setState(() => _anliyor = false); // soru okunurken de Evet / Hayır'a dokunulabilsin
        // Soru okunup bitince mikrofon kendiliğinden açılır. VoiceOver açıksa kullanıcı düğmeyi de seçebilir.
        if (await SesServisi.ornek.bitmesiniBekle() && mounted && identical(_oneri, oneri) && !_soru.dinliyor.value) {
          await _dokun();
        }
        return;
      }
      if (pisirme) cevap = cevapla('nasıl pişirilir', urun.$1);
    }
    final soz = '${urun.$2}${cevap.metin}';
    widget.cevaplandi?.call(metin, soz);
    _anlasilmayan = cevap.tur == 'anlasilmadi' ? _anlasilmayan + 1 : 0;
    _devam = _anlasilmayan < 2;
    await _soyle(soz);
  }

  /// Yapay zekânın önerisi; yüklenemezse ya da hata verirse kuralların cevabıyla devam edilir.
  Future<(Oneri?, bool)> _tahmin(String metin) async {
    try {
      final sw = Stopwatch()..start();
      final (tur, p) = await (await YapayZeka.yukle()).turBul(metin);
      final oneri = oneriYap(tur, p);
      await yapayZekaKaydet({
        'soru': metin,
        'tur': tur,
        'olasilik': double.parse(p.toStringAsFixed(3)),
        'ms': sw.elapsedMilliseconds,
        'onerildi': oneri != null,
      });
      return (oneri, tur == 'pisirme' && p >= enAzOlasilik);
    } catch (e) {
      await yapayZekaKaydet({'soru': metin, 'hata': '$e'});
      return (null, false);
    }
  }

  void _oneriyiBirak(String yanit) {
    yapayZekaKaydet({'soru': _onerilenSoru, 'tur': _oneri?.tur, 'yanit': yanit});
    _soru.onayBekliyor = false;
    if (mounted) setState(() => _oneri = null);
  }

  Future<void> _onayla(bool evet) async {
    final oneri = _oneri, urun = _oneriUrunu;
    if (oneri == null || urun == null) return;
    final soru = _onerilenSoru;
    _oneriyiBirak(evet ? 'evet' : 'hayır');
    final soz = evet
        ? '${urun.$2}${oneri.cevap(urun.$1).metin}'
        : 'Peki. Sorunuzu başka kelimelerle yeniden sorabilirsiniz.';
    widget.cevaplandi?.call('$soru (${oneri.tur}: ${evet ? 'evet' : 'hayır'})', soz);
    _anlasilmayan = 0;
    _devam = true;
    await _soyle(soz);
  }

  /// Ekrandaki Evet / Hayır. Mikrofon açıksa önce kapatılır.
  Future<void> _onayDugmesi(bool evet) async {
    if (_anliyor || _basliyor) return;
    _soru.cevaplaniyor = true;
    try {
      if (_soru.dinliyor.value) await _soru.bitir();
      await _onayla(evet);
      _sohbet(); // beklenmez
    } catch (e) {
      if (mounted) setState(() => _hata = 'Seslendirilemedi: $e');
    } finally {
      _soru.cevaplaniyor = false;
    }
  }

  Future<void> _soyle(String s) async {
    if (mounted) setState(() => _cevap = s);
    await SesServisi.ornek.oku(s);
  }

  Widget _metinKutusu(BuildContext context, Widget yazi) {
    if (!widget.kutulu) return Padding(padding: const EdgeInsets.only(top: 6), child: yazi);
    final r = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: r.surface.withValues(alpha: 0.93), borderRadius: BorderRadius.circular(12)),
      // Uzun cevapta kutu kameranın çoğunu kapatmasın: en çok 5 satır görünür, kalanı kaydırılır.
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 120),
        child: SingleChildScrollView(reverse: true, child: yazi),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _soru.dinliyor,
      builder: (context, dinliyor, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.dugmeGizli) RenkliDugme(
            key: widget.parmakYeri,
            parmakla: widget.parmakYeri != null,
            tek: true,
            secili: widget.secili,
            simge: dinliyor ? Icons.stop : Icons.mic,
            yazi: _anliyor ? 'Anlıyorum…' : (dinliyor ? 'Dinliyorum, sorunuzu söyleyin' : 'Soru sor'),
            renkler: dinliyor ? Renk.dinliyor : Renk.sor,
            mesgul: _anliyor,
            dokun: _anliyor ? null : dokun,
          ),
          ValueListenableBuilder<String>(
            valueListenable: _soru.canliMetin,
            builder: (context, metin, _) => metin.isEmpty && _hata == null && _cevap == null
                ? const SizedBox.shrink()
                : _metinKutusu(context, Text(_hata ?? 'Anlaşılan: $metin${_cevap == null ? '' : '\n$_cevap'}',
                    style: TextStyle(
                        fontSize: widget.kutulu ? 17 : 16,
                        height: 1.3,
                        color: _hata != null ? Theme.of(context).colorScheme.error : null))),
          ),
          if (_oneri != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                for (final (yazi, simge, evet) in [('Evet', Icons.check, true), ('Hayır', Icons.close, false)]) ...[
                  if (!evet) const SizedBox(width: 8),
                  Expanded(
                    child: RenkliDugme(
                      simge: simge,
                      yazi: yazi,
                      renkler: evet ? Renk.yardim : Renk.urunler,
                      dokun: _anliyor ? null : () => _onayDugmesi(evet),
                    ),
                  ),
                ],
              ]),
            ),
        ],
      ),
    );
  }
}
