// "Yanlış okudu": kullanıcının yanlış dediği bilgi silinir, yeniden oylanır ve yeni değer sesli söylenir.
// Aynı değer yine çıkarsa bu da söylenir: hata kullanıcının beklentisinde ya da pakette olabilir.
import '../alan_cikar.dart';
import '../ses/ozet_cumlesi.dart';
import 'yonlendirme.dart';

class YenidenOkuma {
  static const enAzMs = 3000; // kamera kıpırdamadan aynı yanlış hemen yeniden okunmasın
  static const ipucuMs = 12000;
  static const vazgecMs = 30000;

  /// Yönlendirmedeki bilgi grupları (Yonlendirme.okunanGruplar) -> tablo alanları.
  static const alanlari = {
    'urun': ['urun_adi', 'marka'],
    'gramaj': ['gramaj'],
    'skt': ['skt'],
    'fiyat': ['fiyat'],
    'icindekiler': ['icindekiler_ilk5', 'icindekiler'],
    'besin': ['kalori', ...besinAlanlari],
  };
  static const adlari = {
    'urun': 'Ürün adı ve marka', 'gramaj': 'Miktar', 'skt': 'Son kullanma tarihi', 'fiyat': 'Fiyat',
    'icindekiler': 'İçindekiler', 'besin': 'Besin değerleri',
  };

  String? _grup;
  String _eski = '';
  int _bas = 0;
  bool _ipucuVerildi = false;

  String? get grup => _grup;

  static String deger(String grup, Map<String, (String, bool)> satir) {
    String d(String a) => (satir[a]?.$1 ?? '').trim();
    return switch (grup) {
      'urun' => [kucukse(d('marka')), kucukse(d('urun_adi'))].where((s) => s.isNotEmpty).join(', '),
      'gramaj' => okunurGramaj(d('gramaj')),
      'skt' => okunurTarih(d('skt')),
      'fiyat' => d('fiyat').isEmpty ? '' : '${d('fiyat')} TL',
      'icindekiler' => [for (final m in d(icindekilerAlani(satir)).split(';')) if (m.trim().isNotEmpty) kucukse(m.trim())]
          .join(', '),
      _ => ['kalori', ...besinAlanlari].every((a) => d(a).isEmpty) ? '' : besinCumlesi(satir),
    };
  }

  /// Söylenecek ilk söz. [satir] silinmeden önceki tablodur.
  String baslat(int ms, String grup, Map<String, (String, bool)> satir) {
    _grup = grup;
    _eski = deger(grup, satir);
    _bas = ms;
    _ipucuVerildi = false;
    return '${adlari[grup]} silindi, yeniden okuyorum. Paketin o yerini kameraya tutun.';
  }

  void iptal() => _grup = null;

  /// Okunan her karede, konuşulabiliyorken çağrılır; söylenecek söz ya da null.
  String? kare(int ms, Map<String, (String, bool)> satir) {
    final g = _grup;
    if (g == null || ms - _bas < enAzMs) return null;
    if (Yonlendirme.okunanGruplar(satir).contains(g)) {
      _grup = null;
      final yeni = deger(g, satir);
      final nokta = yeni.endsWith('.') ? '' : '.';
      return yeni == _eski
          ? '${adlari[g]} yine aynı okundu: $yeni$nokta'
          : '${adlari[g]} yeniden okundu: $yeni$nokta';
    }
    if (ms - _bas >= vazgecMs) {
      _grup = null;
      return '${adlari[g]} yeniden okunamadı.';
    }
    if (!_ipucuVerildi && ms - _bas >= ipucuMs) {
      _ipucuVerildi = true;
      return '${adlari[g]} henüz okunmadı. Ürünü yavaşça çevirin.';
    }
    return null;
  }
}
