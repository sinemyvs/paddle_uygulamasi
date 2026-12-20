# Ürün Okuyucu

Görme engelli kişiler için iPhone uygulaması: market ürününün üzerindeki yazıları kamerayla okur, ürün adını, markayı,
miktarı, son kullanma tarihini, fiyatı, içindekileri ve besin değerlerini tabloya yazar, sesli söyler ve sesli soruları
cevaplar. Her şey telefonun içinde çalışır, internet gerekmez. Staj projesidir.

## Nasıl çalışır

| İş | Yöntem | Kod |
|---|---|---|
| Yazı okuma | PP-OCRv6 small (ONNX) | `lib/ocr/` |
| Alanları çıkarma | Kurallar, kareler arası oylama | `lib/alan_cikar.dart` |
| Sesli yönlendirme | Kurallar | `lib/yonlendirme/` |
| Sesli okuma | Antalia-2 Mini | `lib/ses/` |
| Konuşma tanıma | seda-v0.2-tiny, Silero VAD | `lib/stt/` |
| Soru cevaplama | Önce kurallar; anlaşılmazsa ufakzeka-karar tahmin eder ve onay sorar | `lib/soru/` |

Alerjen soruları yalnız kurallarla cevaplanır. Uygulama yanlış ya da eksik okuyabilir; alerji ve sağlık kararlarında tek
başına kullanılmamalıdır.

## Derleme

Her gönderimde GitHub Actions imzasız bir `.ipa` üretir (Actions > iOS ipa > Artifacts). Testler: `flutter test`.

## Modellerin lisansları

PP-OCRv6, Antalia-2 Mini ve ufakzeka-karar Apache-2.0; seda-v0.2-tiny CC BY-SA 4.0; Silero VAD MIT.
Ayrıntı: `assets/karar/NOTICE.txt`, `assets/stt/VAD_LICENSE` ve uygulamada Ayarlar > Hakkında.
