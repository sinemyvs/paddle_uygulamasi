// Kuralların anlamadığı soruda yapay zekâ (karar_model.dart) soru türünü tahmin eder. Tahminle doğrudan
// cevap verilmez, önce "... mı sordunuz?" denir: model yanılırsa kullanıcı yanlış bilgi değil yalnız bir soru duyar.
//   - En az [enAzOlasilik] emin değilse önermez. Değer 20 Aralık 2026 denemesinden (kontrol 79: 55 -> 62 doğru,
//     sesli 200: 1 yanlış öneri); yeni sorularla yeniden sınanacak.
//   - Alerjen hiç önerilmez, alerjen soruları yalnız kurallarla cevaplanır.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../ses/ozet_cumlesi.dart';
import 'karar_jeton.dart';
import 'karar_model.dart';
import 'soru_cevap.dart';

const double enAzOlasilik = 0.8;

/// Onay sorusu ve "evet" denince kurallara verilecek düzgün soru.
const _onerilenler = {
  'skt': ('Son kullanma tarihini mi sordunuz?', 'son kullanma tarihi ne zaman'),
  'fiyat': ('Fiyatını mı sordunuz?', 'fiyatı ne kadar'),
  'gramaj': ('Miktarını mı sordunuz?', 'kaç gram'),
  'marka': ('Markasını mı sordunuz?', 'markası ne'),
  'urun_adi': ('Ürünün ne olduğunu mu sordunuz?', 'bu ürün ne'),
  'icindekiler': ('İçindekileri mi sordunuz?', 'içindekiler neler'),
  'besin': ('Besin değerlerini mi sordunuz?', ''),
};

class Oneri {
  final String tur;
  final String soru; // sesli sorulacak onay sorusu
  const Oneri(this.tur, this.soru);

  Cevap cevap(Map<String, (String, bool)> satir) =>
      tur == 'besin' ? Cevap('besin', besinCumlesi(satir)) : cevapla(_onerilenler[tur]!.$2, satir);
}

/// Önerilecek bir şey yoksa null ("diğer", alerjen, pişirme ya da düşük olasılık).
Oneri? oneriYap(String tur, double olasilik) {
  final o = _onerilenler[tur];
  return o == null || olasilik < enAzOlasilik ? null : Oneri(tur, o.$1);
}

/// "Evet" true, "hayır" false, ikisi de değilse (ya da ikisi birden) null.
bool? evetMi(String metin) {
  final k = katla(metin).split(' ');
  final e = k.contains('evet'), h = k.contains('hayir');
  return e == h ? null : e;
}

class YapayZeka {
  YapayZeka._(this._model, this._jeton, this._s);
  final KararModel _model;
  final KararJeton _jeton;
  final Map<String, dynamic> _s;

  static Future<YapayZeka>? _tek;

  /// İlk anlaşılmayan soruda yüklenir (bellek ve açılış süresi için).
  static Future<YapayZeka> yukle() => _tek ??= _yukle().catchError((Object e) {
        _tek = null; // sonraki soruda yeniden denensin
        throw e;
      });

  static Future<YapayZeka> _yukle() async {
    final jeton = KararJeton.coz(await rootBundle.loadString('assets/karar/jeton.json', cache: false));
    final s = jsonDecode(await rootBundle.loadString('assets/karar/secenekler.json')) as Map<String, dynamic>;
    return YapayZeka._(await KararModel.yukle(), jeton, s);
  }

  Future<(String, double)> turBul(String soru) async {
    final kisa = soru.length > 300 ? soru.substring(0, 300) : soru;
    final on = _jeton.kodla('$kisa${_s['soru_eki']}');
    final g = KararGirdisi([...on, ...(_s['secenek_ids'] as List).cast<int>()],
        [on.length, ...(_s['secenek_parcalar'] as List).cast<int>()]);
    final p = olasiliklar(await _model.puanla(g));
    final sira = (_s['sira'] as List).cast<int>();
    var en = 0;
    for (var i = 1; i < sira.length; i++) {
      if (p[sira[i]] > p[sira[en]]) en = i;
    }
    return ((_s['turler'] as List)[en] as String, p[sira[en]]);
  }
}

/// Sonradan ölçmek için: hangi soruda ne önerildi, kullanıcı ne dedi (zip ile gelir).
Future<void> yapayZekaKaydet(Map<String, Object?> k) async {
  try {
    await File('${(await getApplicationDocumentsDirectory()).path}/yapay_zeka_log.jsonl').writeAsString(
        '${jsonEncode({'zaman': DateTime.now().toIso8601String(), ...k})}\n',
        mode: FileMode.append);
  } catch (_) {} // kayıt yazılamazsa soru yine cevaplanır
}
