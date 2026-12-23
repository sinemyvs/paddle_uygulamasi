// Yardım sekmesi: kullanım adımları ve sorulabilecek sorular; her bölüm sesli dinlenebilir.
import 'package:flutter/material.dart';

import 'cihaz.dart';
import 'gorunum.dart';
import 'ses/ses_servisi.dart';
import 'stt/sesli_secim.dart';
import 'yonlendirme/komut.dart';

class YardimBolumu {
  final String baslik;
  final IconData simge;
  final List<Color> renkler;
  final List<String> maddeler;
  const YardimBolumu(this.baslik, this.simge, this.renkler, this.maddeler);
}

final yardimBolumleri = [
  YardimBolumu('Ürün okuma', Icons.photo_camera, Renk.oku, [
    'Ana sayfada sol üstteki Ürün oku düğmesine iki kez dokunun ya da ürün oku deyin.',
    'Ürünü kameradan yaklaşık 25 santimetre uzakta tutun.',
    'Paketi yavaşça çevirin. Uygulama neyin okunduğunu ve neyin eksik kaldığını söyler.',
    'Konuşmak için ekranın üst yarısına bir kez dokunun, telefon titreyince söyleyin.',
    'Dinle, kaydet, yeni ürün, tekrar söyle, ne eksik, ışığı aç, bilgileri aç diyebilir ya da soru sorabilirsiniz.',
    'Ortam karanlıksa uygulama ışığı kendisi açar ve söyler.',
    'Okunan bilgileri görmek için kameranın altındaki Bilgiler düğmesine dokunun ya da bilgileri aç deyin. Yeniden dokununca kapanır.',
    'Bir bilgi yanlışsa Bilgiler içindeki Yanlış okudu düğmesine dokunup onu seçin. Uygulama yeniden okur.',
    'Mikrofon siz dokununca açılır. Bir soru sorduğunuzda cevaptan sonra bir kez daha dinler, konuşmazsanız kapanır.',
    'En altta soldan sağa Dinle, Kaydet ve Yeni ürün düğmeleri vardır. Parmağınızı gezdirince adları söylenir, seçmek için iki kez dokunun.',
    'Kaydedince bilgiler silinmez, soru sormaya devam edebilirsiniz. Başka ürüne geçerken yeni ürün deyin.',
  ]),
  YardimBolumu('Rafta ürün bulma', Icons.search, Renk.oku, [
    'Aradığınız ürünün adını ve bul sözünü söyleyin. Örneğin süt bul, ya da Ülker bisküvi bul. Ana sayfada da, kamera ekranında da olur.',
    'Telefonu rafa doğru tutup yavaşça sağa sola gezdirin. Yazı görününce telefon titrer ve tık sesi gelir.',
    'Uygulama yazının yerine göre biraz sola, biraz sağa, yukarı, aşağı ya da tam önünüzde der.',
    'Yeterince yaklaşınca buldum der. Ürünü alıp kameraya yakın tutun, uygulama okumaya başlar ve üzerinde aradığınız söz yazıyorsa söyler.',
    'Aramayı bitirmek için dur deyin ya da Yeni ürün düğmesine dokunun. Uygulama yalnız yazıyı arar; resmi ya da rengi tanımaz.',
  ]),
  YardimBolumu('Sesli menü', Icons.record_voice_over, Renk.sor, [
    'Ana sayfada dört köşede dört düğme vardır: Ürün oku, Ürünlerim, Yardım ve Ayarlar.',
    'Ekranın en altında, boydan boya Söyleyerek seç düğmesi vardır. Mikrofonu yeniden açar.',
    'Parmağınızı ekranda gezdirin: altındaki düğmenin adı söylenir. Seçmek için iki kez hızlıca dokunun.',
    if (!androidMi) 'Siri ile de açabilirsiniz. Hey Siri, Sesli Etiket ile ürün oku deyin.',
    'Telefon titreyince düğmenin adını söyleyin. Ekrana dokunursanız konuşma hemen kesilir.',
    'Her sayfanın en altında boydan boya Ana sayfa düğmesi vardır. İki kez dokununca ana sayfaya dönersiniz. Ana sayfa demek de olur.',
    'Açılış konuşmasını Ayarlar bölümünden kısaltabilir ya da kapatabilirsiniz.',
  ]),
  YardimBolumu('Soru sorma', Icons.mic, Renk.sor, [
    'Kamera ekranında üst yarıya, ürün sayfasında Soru sor düğmesine bir kez dokunun, telefon titreyince konuşun.',
    'Susunca dinleme kendisi biter ve cevap sesli okunur. Sonra mikrofon yeniden açılır, konuşmazsanız kapanır.',
    'Uygulama emin olamazsa Fiyatını mı sordunuz gibi sorar. Evet ya da hayır deyin.',
    'Örnek sorular:',
    'Son kullanma tarihi ne zaman?',
    'Fiyatı ne kadar?',
    'Kaç gram?',
    'Markası ne?',
    'İçinde fındık var mı?',
    'Alerjen var mı?',
    'Kaç kalori?',
    'İçindekileri oku. Okunan bütün malzemeler söylenir, ekrana dokununca susar.',
    'Nasıl pişirilir?',
  ]),
  YardimBolumu('Alerji uyarısı', Icons.health_and_safety_outlined, Renk.yardim, [
    'Ayarlar bölümünde Alerjilerim sayfasını açın ve alerjenlerinizi seçin.',
    'Seçtiğiniz alerjen okunan üründe geçerse telefon titrer ve uygulama siz sormadan uyarır.',
    'Uyarı gelmemesi ürünün güvenli olduğunu göstermez.',
  ]),
  YardimBolumu('Kaydedilen ürünler', Icons.inventory_2, Renk.urunler, [
    'Ürünlerim bölümünde kaydettiğiniz ürünler durur.',
    'Ürünleri arayabilir, son kullanma tarihine göre sıralayabilirsiniz.',
    'Kaydettiğiniz ürünü yeniden okutursanız uygulama barkodundan tanıyabilir.',
    'Ayarlar bölümünden son kullanma tarihi bildirimini açabilirsiniz.',
    'Ürüne dokununca bütün bilgileri açılır. Orada da soru sorabilirsiniz.',
  ]),
  YardimBolumu('Dikkat', Icons.warning_amber_rounded, Renk.dinle, [
    'Uygulama yazıları yanlış ya da eksik okuyabilir.',
    'Alerjiniz varsa yalnız uygulamaya güvenmeyin, paketi birine de okutun.',
    'Pişirme bilgisi olduğu gibi okunur, eksik ya da karışık olabilir.',
  ]),
];

class YardimSayfasi extends StatefulWidget {
  const YardimSayfasi({super.key});

  @override
  State<YardimSayfasi> createState() => _YardimSayfasiState();
}

class _YardimSayfasiState extends State<YardimSayfasi> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _karsila());
  }

  Future<void> _karsila() async {
    if (!mounted || !SesliSecim.acik(context)) return;
    final basliklar = [for (final b in yardimBolumleri) b.baslik];
    final metin = await SesliSecim.ornek.sor('Yardım. Hangisini dinlemek istersiniz? ${basliklar.join(', ')}.');
    if (metin == null || metin.isEmpty || !mounted) return;
    if (kameraKomutu(metin) == Komut.anaSayfa) {
      anaSayfayaDon(context);
      return;
    }
    final i = baslikBul(metin, basliklar);
    if (i != null) return _dinle(context, yardimBolumleri[i]);
    await SesliSecim.ornek.soyle('Anlayamadım. Dinlemek istediğiniz bölümün düğmesine dokunun.');
  }

  Future<void> _dinle(BuildContext context, YardimBolumu b) async {
    final m = ScaffoldMessenger.of(context);
    try {
      await SesServisi.ornek.oku(b.maddeler.join(' '), sakla: true);
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('Seslendirilemedi: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DokununcaSus(
        child: Scaffold(
      bottomNavigationBar: const AnaSayfaCubugu(),
      appBar: AppBar(leading: const AnaSayfaDugmesi(), title: const Text('Yardım'), actions: const [SusturDugmesi()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final b in yardimBolumleri)
            Card(
              margin: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ValueListenableBuilder<bool>(
                      valueListenable: SesServisi.ornek.hazirlaniyor,
                      builder: (context, mesgul, _) => RenkliDugme(
                        simge: b.simge,
                        yazi: b.baslik,
                        aciklama: 'Dinlemek için dokunun',
                        renkler: b.renkler,
                        dokun: mesgul ? null : () => _dinle(context, b),
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final m in b.maddeler)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(m, style: const TextStyle(fontSize: 16, height: 1.35)),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ));
  }
}

/// Okunan sesi keser.
class SusturDugmesi extends StatelessWidget {
  const SusturDugmesi({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Sesi durdur',
        icon: const Icon(Icons.stop_circle_outlined),
        onPressed: () => SesServisi.ornek.durdur(),
      );
}
