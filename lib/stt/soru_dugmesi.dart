// "Soru sor" düğmesi: bir kez dokun -> dinler, bir kez daha dokun (ya da 10 sn) -> anlar.
// VoiceOver'da basılı tutmak zor olduğu için aç/kapa düğmesi. Anlaşılan soru ekranda yazılır ve
// sesli tekrarlanır (cevaplama sonraki adım; şimdilik konuşma tanımayı telefonda denemek için).
import 'package:flutter/material.dart';

import '../ses/ses_servisi.dart';
import 'soru_servisi.dart';

class SoruDugmesi extends StatefulWidget {
  const SoruDugmesi({super.key});

  @override
  State<SoruDugmesi> createState() => _SoruDugmesiState();
}

class _SoruDugmesiState extends State<SoruDugmesi> {
  final _soru = SoruServisi.ornek;
  bool _anliyor = false;
  String? _hata;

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
    if (_anliyor) return;
    setState(() => _hata = null);
    try {
      if (!_soru.dinliyor.value) {
        final izin = await _soru.baslat(sureDoldu: _dokun);
        if (!izin && mounted) setState(() => _hata = 'Mikrofon izni yok. Ayarlar > Gizlilik > Mikrofon.');
        return;
      }
      setState(() => _anliyor = true);
      final metin = await _soru.bitir();
      await SesServisi.ornek.oku(metin.isEmpty ? 'Anlayamadım, lütfen tekrar sorun.' : 'Sorunuz: $metin');
    } catch (e) {
      if (mounted) setState(() => _hata = 'Dinleme hatası: $e');
    } finally {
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
              child: Text(_anliyor ? 'Anlıyorum…' : (dinliyor ? 'Dinliyorum, bitince dokunun' : 'Soru sor'),
                  style: const TextStyle(fontSize: 18)),
            ),
            onPressed: _anliyor ? null : _dokun,
          ),
          ValueListenableBuilder<String>(
            valueListenable: _soru.canliMetin,
            builder: (context, metin, _) => metin.isEmpty && _hata == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_hata ?? 'Anlaşılan: $metin',
                        style: TextStyle(fontSize: 16, color: _hata != null ? Colors.red.shade700 : null)),
                  ),
          ),
        ],
      ),
    );
  }
}
