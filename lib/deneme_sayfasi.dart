// Hız/doğruluk denemesi: gömülü ürün fotoğrafı (assets/ornek.jpg) seçilen ayarlarla okunur.
// Ayarlar: model (tiny/small), görsel boyu, sağlayıcı (CPU/CoreML), KleidiAI kapalı mı.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;

import 'ocr/paddle_ocr.dart';
import 'soru/karar_model.dart';

class DenemeSayfasi extends StatefulWidget {
  const DenemeSayfasi({super.key});

  @override
  State<DenemeSayfasi> createState() => _DenemeSayfasiState();
}

class _DenemeSayfasiState extends State<DenemeSayfasi> {
  String _boy = 'tiny';
  int _limit = 640;
  String _saglayici = 'CPU';
  bool _kleidiKapali = false;
  bool _mesgul = false;
  String _durum = 'Ayarları seçip "Oku"ya bas.';
  List<Satir> _satirlar = [];
  RgbGoruntu? _gorsel;
  PaddleOcr? _ocr;
  String _ocrAnahtar = '';

  Future<RgbGoruntu> _gorselYukle() async {
    if (_gorsel != null) return _gorsel!;
    final bayt = (await rootBundle.load('assets/ornek.jpg')).buffer.asUint8List();
    final im = img.bakeOrientation(img.decodeJpg(bayt)!);
    _gorsel = RgbGoruntu(im.getBytes(order: img.ChannelOrder.rgb), im.width, im.height);
    return _gorsel!;
  }

  Future<PaddleOcr> _model() async {
    final anahtar = '$_boy|$_saglayici|$_kleidiKapali';
    if (_ocr != null && _ocrAnahtar == anahtar) {
      _ocr!.limit = _limit;
      return _ocr!;
    }
    await _ocr?.kapat();
    final sw = Stopwatch()..start();
    _ocr = await PaddleOcr.yukle(_boy, limit: _limit, saglayici: _saglayici, kleidiKapali: _kleidiKapali);
    _ocrAnahtar = anahtar;
    setState(() => _durum = 'Model yüklendi: ${sw.elapsedMilliseconds} ms');
    return _ocr!;
  }

  Future<void> _calistir(int tekrar) async {
    setState(() {
      _mesgul = true;
      _durum = 'Çalışıyor...';
    });
    try {
      final g = await _gorselYukle();
      final ocr = await _model();
      await ocr.oku(g); // ısınma (CoreML ilk çalıştırmada modeli derler, uzun sürebilir)
      final sureler = <int>[];
      List<Satir> son = [];
      for (var i = 0; i < tekrar; i++) {
        final sw = Stopwatch()..start();
        son = await ocr.oku(g);
        sureler.add(sw.elapsedMilliseconds);
      }
      sureler.sort();
      final medyan = sureler[sureler.length ~/ 2];
      setState(() {
        _satirlar = son;
        _durum = '$_boy / $_limit px / $_saglayici${_kleidiKapali ? ' / KleidiAI kapalı' : ''}\n'
            'medyan $medyan ms (n=$tekrar)  |  ${ocr.sonSure}  |  ${son.length} satır';
      });
    } catch (e, st) {
      setState(() => _durum = 'HATA: $e\n$st');
    } finally {
      setState(() => _mesgul = false);
    }
  }

  Future<void> _yapayZeka() async {
    setState(() {
      _mesgul = true;
      _satirlar = [];
    });
    try {
      await _ocr?.kapat(); // bellek yapay zekâya kalsın
      _ocr = null;
      await for (final s in kararHizDenemesi()) {
        if (!mounted) return;
        setState(() => _durum = s);
      }
    } catch (e) {
      if (mounted) setState(() => _durum = 'HATA: $e');
    } finally {
      if (mounted) setState(() => _mesgul = false);
    }
  }

  Widget _secim<T>(T deger, Map<T, String> secenekler, void Function(T) degisti) => DropdownButton<T>(
        value: deger,
        items: [for (final e in secenekler.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: _mesgul ? null : (v) => setState(() => degisti(v as T)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hız denemesi')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _secim(_boy, {'tiny': 'tiny', 'small': 'small'}, (v) => _boy = v),
            _secim(_limit, {480: '480 px', 640: '640 px', 960: '960 px'}, (v) => _limit = v),
            _secim(_saglayici, {'CPU': 'CPU', 'CoreML': 'CoreML'}, (v) => _saglayici = v),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Checkbox(
                  value: _kleidiKapali,
                  onChanged: _mesgul ? null : (v) => setState(() => _kleidiKapali = v ?? false)),
              const Text('KleidiAI kapalı'),
            ]),
          ]),
          Row(children: [
            Expanded(
                child: FilledButton(onPressed: _mesgul ? null : () => _calistir(1), child: const Text('Oku'))),
            const SizedBox(width: 8),
            Expanded(
                child: OutlinedButton(
                    onPressed: _mesgul ? null : () => _calistir(10), child: const Text('10 kez ölç'))),
          ]),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.psychology_outlined),
            label: const Text('Yapay zekâ hızını ölç'),
            onPressed: _mesgul ? null : _yapayZeka,
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                SelectableText(_durum, style: const TextStyle(fontWeight: FontWeight.bold)),
                const Divider(),
                for (final s in _satirlar) Text('${s.guven.toStringAsFixed(2)}  ${s.metin}')],
            ),
          ),
        ]),
      ),
    );
  }
}
