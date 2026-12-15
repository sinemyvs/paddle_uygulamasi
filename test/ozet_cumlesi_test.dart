// Kaydedilen ürün satırından okunacak özet cümlesi (tts_dene/seslendir.py'deki kalıpla aynı).
import 'package:flutter_test/flutter_test.dart';
import 'package:paddle_ocr/ses/ozet_cumlesi.dart';

Map<String, (String, bool)> _satir(Map<String, String> m) => {for (final e in m.entries) e.key: (e.value, true)};

void main() {
  test('tam satır', () {
    expect(
        ozetCumlesi(_satir({'marka': 'UNO', 'gramaj': '450 g', 'fiyat': '101,50', 'skt': '22/12/2026', 'kalori': '239'})),
        'uno, 450 g. Fiyatı 101,50 TL. Son kullanma tarihi 22/12/2026. Yüz gramında 239 kilokalori var.');
  });
  test('birim ve ay/yıl tarihi', () {
    expect(ozetCumlesi(_satir({'marka': 'Pınar', 'gramaj': '0.06 kg', 'skt': '03/2027'})),
        'Pınar, 60 g. Son kullanma tarihi Mart 2027.');
    expect(ozetCumlesi(_satir({'gramaj': '1 l', 'kalori': '45.5'})),
        '1 L. Son kullanma tarihini okuyamadım. Yüz gramında 45,5 kilokalori var.');
    expect(ozetCumlesi(_satir({'gramaj': '1.5 l'})), '1,5 L. Son kullanma tarihini okuyamadım.');
  });
}
