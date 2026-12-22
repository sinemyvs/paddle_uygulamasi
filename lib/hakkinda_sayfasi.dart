// Hakkında: gizlilik, kullanılan modeller ve lisansları (seda'nın CC BY-SA lisansı kaynak göstermeyi şart koşuyor).
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'gorunum.dart';

const surum = '1.2.4'; // pubspec.yaml ile aynı (test/arayuz_test.dart)

/// (iş, model, hazırlayan, lisans, değişiklik)
const _modeller = [
  ('Yazı okuma', 'PP-OCRv6', 'PaddlePaddle', 'Apache-2.0', 'github.com/PaddlePaddle/PaddleOCR'),
  ('Sesli okuma', 'Antalia-2 Mini', 'PatientDesk', 'Apache-2.0', 'ONNX biçimine çevrildi'),
  ('Konuşma tanıma', 'seda-v0.2-tiny', 'atasoglu', 'CC BY-SA 4.0', 'huggingface.co/atasoglu/seda-v0.2-tiny'),
  ('Konuşma algılama', 'Silero VAD v6', 'Silero', 'MIT', 'Örnekleme hızı 16000 olarak sabitlendi'),
  ('Soru anlama', 'ufakzeka-karar', 'ufak AI', 'Apache-2.0',
      'Market sorularıyla yeniden eğitildi ve küçültüldü. huggingface.co/ufakai/ufakzeka-karar'),
];

void lisanslariKaydet() => LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(const ['ufakzeka-karar'],
          '${await rootBundle.loadString('assets/karar/NOTICE.txt')}\n${await rootBundle.loadString('assets/karar/LICENSE')}');
      yield LicenseEntryWithLineBreaks(const ['Silero VAD'], await rootBundle.loadString('assets/stt/VAD_LICENSE'));
    });

class HakkindaSayfasi extends StatelessWidget {
  const HakkindaSayfasi({super.key});

  @override
  Widget build(BuildContext context) {
    const yazi = TextStyle(fontSize: 16, height: 1.4);
    Widget kart(List<Widget> l) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: l),
          ),
        );
    return Scaffold(
      bottomNavigationBar: const AnaSayfaCubugu(),
      appBar: AppBar(leading: const GeriDugmesi(), title: const Text('Hakkında')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          kart(const [
            Text('Sesli Etiket $surum', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            SizedBox(height: 6),
            Text('Görme engelli kişilerin market ürünlerinin bilgilerini dinleyebilmesi için hazırlanan staj projesi.',
                style: yazi),
          ]),
          const Baslik('Gizlilik'),
          kart(const [
            Text(
                'Okuma, konuşma ve soru cevaplama telefonun içinde yapılır, internet gerekmez. Fotoğraflar, ürünler '
                've ses kayıtları yalnız bu telefonda durur; siz Dosyaları gönder demedikçe bir yere gönderilmez. '
                'Alerji listeniz gönderilen dosyaya da konmaz.',
                style: yazi),
          ]),
          const Baslik('Uyarı'),
          kart(const [
            Text(
                'Uygulama yanlış ya da eksik okuyabilir. Alerji ve sağlık kararlarında yalnız uygulamaya güvenmeyin.',
                style: yazi),
          ]),
          const Baslik('Kullanılan modeller'),
          for (final (is_, model, kim, lisans, not) in _modeller)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: MergeSemantics(
                child: kart([
                  Text('$is_: $model', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text('$kim, $lisans\n$not', style: yazi),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          RenkliDugme(
            simge: Icons.description_outlined,
            yazi: 'Bütün lisanslar',
            renkler: Renk.dinle,
            dokun: () => showLicensePage(context: context, applicationName: 'Sesli Etiket', applicationVersion: surum),
          ),
        ],
      ),
    );
  }
}
