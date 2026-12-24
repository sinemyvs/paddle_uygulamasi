# Sesli Etiket

Görme engelli kişiler için iPhone ve Android uygulaması: market ürününün üzerindeki yazıları kamerayla okur, ürün adını,
markayı, miktarı, son kullanma tarihini, fiyatı, içindekileri ve besin değerlerini tabloya yazar, sesli söyler ve sesli
soruları cevaplar. Her şey telefonun içinde çalışır, internet gerekmez. Staj projesidir (Kocaeli Üniversitesi Bilgisayar
Mühendisliği, 16 Kasım – 25 Aralık 2026). Sürüm 1.2.6.

## Nasıl çalışır

| İş | Yöntem | Kod |
|---|---|---|
| Yazı okuma | PP-OCRv6 small (ONNX) | `lib/ocr/` |
| Alanları çıkarma | Kurallar, kareler arası oylama | `lib/alan_cikar.dart` |
| Sesli yönlendirme, rafta ürün bulma | Kurallar | `lib/yonlendirme/` |
| Sesli okuma | Antalia-2 Mini | `lib/ses/` |
| Konuşma tanıma | seda-v0.2-tiny, Silero VAD | `lib/stt/` |
| Soru cevaplama | Önce kurallar; anlaşılmazsa ufakzeka-karar tahmin eder ve onay sorar | `lib/soru/` |

Alerjen soruları yalnız kurallarla cevaplanır. Uygulama yanlış ya da eksik okuyabilir; alerji ve sağlık kararlarında tek
başına kullanılmamalıdır.

## Klasörler

| Klasör | İçinde ne var |
|---|---|
| `lib/` | Uygulamanın kodu. Ekranlar: `ana_sayfa.dart`, `canli_sayfa.dart` (kamerayla okuma), `urunler_sayfasi.dart`, `ayarlar_sayfasi.dart`, `yardim_sayfasi.dart` |
| `assets/` | Yapay zekâ modelleri: `modeller/` yazı okuma, `ses/` seslendirme, `stt/` konuşma tanıma, `karar/` soru tahmini |
| `test/` | Otomatik testler ve test verileri |
| `android/`, `ios/` | Telefona özel ayarlar (izinler, uygulama adı) |
| `.github/workflows/` | GitHub'da otomatik Android (`android.yml`) ve iPhone (`ios.yml`) derlemesi |

## Çalıştırma ve derleme

Gerekenler: Flutter 3.41.9. Modeller `assets/` içinde; ayrıca bir şey indirmek gerekmez.

```
flutter pub get
flutter test                 # testler
flutter run                  # bağlı telefonda çalıştırır
flutter build apk --release --target-platform android-arm64   # Android .apk
```

Android: `.apk` telefona kopyalanıp açılır ("bilinmeyen kaynaklardan yükleme" izni istenir). İlk açılışta kamera ve
mikrofon izni sorulur. GitHub Actions da her gönderimde `.apk` üretir (Actions > Android apk > Artifacts).

iPhone: GitHub Actions her gönderimde imzasız bir `.ipa` üretir (Actions > iOS ipa > Artifacts); Windows'ta Sideloadly
ile kendi Apple kimliğinizle yüklenir.

## Modellerin lisansları

PP-OCRv6, Antalia-2 Mini ve ufakzeka-karar Apache-2.0; seda-v0.2-tiny CC BY-SA 4.0; Silero VAD MIT.
Ayrıntı: `assets/karar/NOTICE.txt`, `assets/stt/VAD_LICENSE` ve uygulamada Ayarlar > Hakkında.
