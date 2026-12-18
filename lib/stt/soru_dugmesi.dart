// "Soru sor" düğmesi: bir kez dokun -> dinler (telefon kısa titrer); susunca kendisi durur
// (konuşma bekçisi, Silero VAD), istenirse bir kez daha dokunarak da bitirilir. VoiceOver'da basılı
// tutmak zor olduğu için basılı tutma yok. Anlaşılan soru üründen cevaplanır
// (soru/soru_cevap.dart); cevap sesli okunur, soru ve cevap ekranda yazılır.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ses/ses_servisi.dart';
import 'konusma_bekcisi.dart';
import 'soru_servisi.dart';

class SoruDugmesi extends StatefulWidget {
  /// Anlaşılan sorunun cevabı. Soru bittiği anda çağrılır: canlı ekranda o ana kadar okunanlar kullanılır.
  final String Function(String soru) cevapVer;
  const SoruDugmesi({super.key, required this.cevapVer});

  @override
  State<SoruDugmesi> createState() => _SoruDugmesiState();
}

class _SoruDugmesiState extends State<SoruDugmesi> {
  final _soru = SoruServisi.ornek;
  bool _anliyor = false;
  bool _basliyor = false; // model yüklenirken ikinci dokunuş yeni dinleme başlatmasın
  String? _hata;
  String? _cevap;

  @override
  void initState() {
    super.initState();
    _soru.canliMetin.value = ''; // önceki ürünün sorusu görünmesin
    _soru.hazirla().catchError((e) {
      if (mounted) setState(() => _hata = 'Konuşma modeli yüklenemedi: $e');
    });
  }

  @override
  void dispose() {
    if (_soru.dinliyor.value) _soru.bitir();
    super.dispose();
  }

  Future<void> _dokun() async {
    if (_anliyor || _basliyor) return;
    if (mounted) setState(() => _hata = _cevap = null);
    try {
      if (!_soru.dinliyor.value) {
        _basliyor = true;
        final izin = await _soru.baslat(kendiBitti: _dokun);
        _basliyor = false;
        if (!izin && mounted) setState(() => _hata = 'Mikrofon izni yok. Ayarlar > Gizlilik > Mikrofon.');
        if (izin) HapticFeedback.mediumImpact();
        return;
      }
      if (mounted) setState(() => _anliyor = true);
      final metin = await _soru.bitir();
      HapticFeedback.lightImpact();
      final cevap = _soru.sonDurum == BekciDurumu.sessiz
          ? 'Sizi duyamadım, lütfen tekrar sorun.'
          : (metin.isEmpty ? 'Anlayamadım, lütfen tekrar sorun.' : widget.cevapVer(metin));
      if (mounted) setState(() => _cevap = cevap);
      await SesServisi.ornek.oku(cevap);
    } catch (e) {
      if (mounted) setState(() => _hata = 'Dinleme hatası: $e');
    } finally {
      _basliyor = false;
      if (mounted) setState(() => _anliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _soru.dinliyor,
      builder: (context, dinliyor, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            style: dinliyor ? FilledButton.styleFrom(backgroundColor: Colors.red.shade700) : null,
            icon: Icon(dinliyor ? Icons.stop : Icons.mic),
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(_anliyor ? 'Anlıyorum…' : (dinliyor ? 'Dinliyorum, sorunuzu söyleyin' : 'Soru sor'),
                  style: const TextStyle(fontSize: 18)),
            ),
            onPressed: _anliyor ? null : _dokun,
          ),
          ValueListenableBuilder<String>(
            valueListenable: _soru.canliMetin,
            builder: (context, metin, _) => metin.isEmpty && _hata == null && _cevap == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_hata ?? 'Anlaşılan: $metin${_cevap == null ? '' : '\n$_cevap'}',
                        style: TextStyle(fontSize: 16, color: _hata != null ? Colors.red.shade700 : null)),
                  ),
          ),
        ],
      ),
    );
  }
}
