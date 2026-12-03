// Deneme uygulaması (1. sürüm): Paddle modellerinin iPhone'da açıldığını ve süresini gösterir.
// Gömülü ürün fotoğrafı (assets/ornek.jpg) seçilen modelle okunur, satırlar ve süreler ekrana yazılır.
// "10 kez ölç" medyan süreyi verir. Kamera ve tablo sonraki sürümde.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;

import 'ocr/paddle_ocr.dart';

void main() => runApp(const MaterialApp(home: DenemeSayfasi()));

class DenemeSayfasi extends StatefulWidget {
  const DenemeSayfasi({super.key});

  @override
  State<DenemeSayfasi> createState() => _DenemeSayfasiState();
}

class _DenemeSayfasiState extends State<DenemeSayfasi> {
  String _boy = 'tiny';
  int _limit = 640;
  bool _mesgul = false;
  String _durum = 'Bir model seçip "Oku"ya bas.';
  List<Satir> _satirlar = [];
  RgbGoruntu? _gorsel;
  PaddleOcr? _ocr;

  Future<RgbGoruntu> _gorselYukle() async {
    if (_gorsel != null) return _gorsel!;
    final bayt = (await rootBundle.load('assets/ornek.jpg')).buffer.asUint8List();
    final im = img.bakeOrientation(img.decodeJpg(bayt)!);
    _gorsel = RgbGoruntu(im.getBytes(order: img.ChannelOrder.rgb), im.width, im.height);
    return _gorsel!;
  }

  Future<PaddleOcr> _model() async {
    if (_ocr != null && _ocr!.boy == _boy) {
      _ocr!.limit = _limit;
      return _ocr!;
    }
    await _ocr?.kapat();
    final sw = Stopwatch()..start();
    _ocr = await PaddleOcr.yukle(_boy, limit: _limit);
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
      await ocr.oku(g); // ısınma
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
        _durum = '$_boy / $_limit px — medyan $medyan ms (n=$tekrar)\n'
            'son: ${ocr.sonSure}  |  ${son.length} satır  |  görsel ${g.genislik}x${g.yukseklik}';
      });
    } catch (e, st) {
      setState(() => _durum = 'HATA: $e\n$st');
    } finally {
      setState(() => _mesgul = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Paddle OCR deneme')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            DropdownButton<String>(
              value: _boy,
              items: const [
                DropdownMenuItem(value: 'tiny', child: Text('tiny')),
                DropdownMenuItem(value: 'small', child: Text('small')),
              ],
              onChanged: _mesgul ? null : (v) => setState(() => _boy = v!),
            ),
            const SizedBox(width: 16),
            DropdownButton<int>(
              value: _limit,
              items: const [
                DropdownMenuItem(value: 480, child: Text('480 px')),
                DropdownMenuItem(value: 640, child: Text('640 px')),
                DropdownMenuItem(value: 960, child: Text('960 px')),
              ],
              onChanged: _mesgul ? null : (v) => setState(() => _limit = v!),
            ),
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
          SelectableText(_durum, style: const TextStyle(fontWeight: FontWeight.bold)),
          const Divider(),
          Expanded(
            child: ListView(
              children: [
                for (final s in _satirlar) Text('${s.guven.toStringAsFixed(2)}  ${s.metin}'),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}
