// Sesli soru cevaplayıcı (lib/soru/soru_cevap.dart).
//   soru_cevap.json: 40 soru x 5 koşulda konuşma tanımanın yazdığı metin + kafedeki gerçek kayıtlar
//   (paddleocr_vs/soru_cevap_hazirla.py). Yazılı sorular hatasız cevaplanmalı; tanıma çıktıları için
//   tutma oranı yazdırılır.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/soru/soru_cevap.dart';

const _urun = <String, (String, bool)>{
  'urun_adi': ('Fındıklı Gofret', true),
  'marka': ('ÜLKER', true),
  'gramaj': ('0.15 kg', true),
  'skt': ('03/2027', true),
  'kalori': ('520', true),
  'fiyat': ('24,50', true),
  'icindekiler_ilk5': ('şeker; buğday unu; bitkisel yağ; fındık ezmesi; kakao', true),
  'icindekiler': ('şeker; buğday unu; bitkisel yağ; fındık ezmesi; kakao; yağsız süt tozu; soya lesitini; tuz', true),
  'yag': ('28 g', true),
  'doymus_yag': ('12 g', true),
  'karbonhidrat': ('60 g', true),
  'seker': ('35 g', true),
  'lif': ('', false),
  'protein': ('6 g', true),
  'tuz': ('0.3 g', true),
};

String _tur(Cevap c) => c.terim == null ? c.tur : '${c.tur}:${c.terim == 'yerfıstığı' ? 'yer fıstığı' : c.terim}'; // iki yazım da Ek-1'de

void main() {
  test('cevap cümleleri', () {
    expect(cevapla('Fındık var mı?', _urun).metin, 'Evet. İçindekilerde fındık ezmesi var.');
    expect(cevapla('gluten var mı', _urun).metin,
        'Evet. İçindekilerde buğday unu var. Bunlar gluten içeren tahıllar grubundadır.');
    expect(cevapla('glutensiz mi', _urun).metin.startsWith('Hayır, glutensiz görünmüyor.'), isTrue);
    expect(cevapla('susam var mı', _urun).metin, 'Okuduğum 8 malzemede susam geçmiyor. Ama listenin tamamını okumamış olabilirim, yok diye güvenmeyin.');
    // Süt tozu laktoz içerir: "laktoz yok" denmemeli. Tür sorulunca yalnız o tür aranır.
    expect(cevapla('laktoz var mı', _urun).metin,
        'Evet. İçindekilerde yağsız süt tozu var. Yönetmelikte laktoz süt grubundadır.');
    expect(cevapla('süt var mı', {..._urun, 'icindekiler': ('şeker; peynir altı suyu tozu', true)}).metin,
        'Evet. İçindekilerde peynir altı suyu tozu var.');
    expect(cevapla('ceviz var mı', _urun).metin, startsWith('Okuduğum 8 malzemede ceviz geçmiyor.'));
    expect(cevapla('fiyatı ne kadar', {..._urun, 'fiyat': ('24,50', false)}).metin,
        'Fiyatı 24,50 TL. Bundan emin değilim.');
    expect(cevapla('sandık var mı', _urun).metin, 'Fındık diye anladım. Evet. İçindekilerde fındık ezmesi var.');
    expect(cevapla('son kullanma tarihi ne zaman', _urun).metin, 'Son kullanma tarihi Mart 2027.');
    expect(cevapla('kaç gram', _urun).metin, 'Net miktarı 150 g.');
    expect(cevapla('lif ne kadar', _urun).metin, 'Lif miktarını okuyamadım.');
    expect(cevapla('doymuş ya ne kadar', _urun).metin, 'Yüz gramında doymuş yağ 12 g.');
    expect(cevapla('susam var mı', {..._urun, 'icindekiler': ('', false), 'icindekiler_ilk5': ('', false)}).metin,
        'İçindekiler listesini okuyamadım; susam olup olmadığını bilemiyorum.');
    expect(cevapla('susam var mı', {..._urun, 'icindekiler': ('şeker; un', false)}).metin,
        'Okuduğum 2 malzemede susam geçmiyor. Ama listenin tamamını okumamış olabilirim, yok diye güvenmeyin.');
  });

  test('soru türü: yazılı sorular hatasız, tanıma çıktıları ölçülür', () {
    final ornekler = jsonDecode(File('test/veri/soru_cevap.json').readAsStringSync()) as List;
    final say = <String, List<int>>{}; // kaynak -> [tutan, toplam, yanlış cevap]
    final yanlis = <String>[];
    final yazili = <String>[];
    final kafe = <String>[];
    for (final o in ornekler) {
      final c = cevapla(o['yazi'] as String, _urun);
      // Pişirme soruları sonradan ayrı tür oldu (önceden "anlayamadım" bekleniyordu).
      final tuttu = _tur(c) == o['beklenen'] || (c.tur == 'pisirme' && o['beklenen'] == 'anlasilmadi');
      final s = say.putIfAbsent(o['kaynak'] as String, () => [0, 0, 0]);
      s[0] += tuttu ? 1 : 0;
      s[1]++;
      // Yanlış cevap: "anlayamadım" yerine başka bir şey söylendi (kullanıcıyı yanıltabilir).
      if (!tuttu && c.tur != 'anlasilmadi') {
        s[2]++;
        yanlis.add('${o['kaynak']}: "${o['yazi']}" (${o['soru']}) -> ${_tur(c)}');
      }
      if (!tuttu && o['kaynak'] == 'yazılı') yazili.add('${o['yazi']} -> ${_tur(c)} (beklenen ${o['beklenen']})');
      if ((o['kaynak'] as String).startsWith('kafe')) {
        kafe.add('${tuttu ? 'OK ' : 'X  '}"${o['yazi']}" -> ${c.metin}');
      }
    }
    // ignore: avoid_print
    say.forEach((k, v) => print('${v[0]}/${v[1]} doğru, ${v[2]} yanlış cevap  $k'));
    // ignore: avoid_print
    yanlis.forEach(print);
    // ignore: avoid_print
    kafe.forEach(print);
    expect(yazili, isEmpty, reason: yazili.join(' | '));
  });
}
