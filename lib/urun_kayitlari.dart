// Kaydedilen ürünler (urun_tablosu.csv): okuma ve silme. Ürünlerim sayfası kullanır.
// Silinen satır yok edilmez, silinenler.csv'ye taşınır (ölçüm verisi kaybolmasın); fotoğraflar kalır.
import 'dart:io';

import 'alan_cikar.dart';

class UrunKaydi {
  final Map<String, String> deger; // sütun adı -> değer
  UrunKaydi(this.deger);

  String get no => deger['urun_no'] ?? '';
  DateTime? get zaman => DateTime.tryParse(deger['zaman'] ?? '');
  List<String> get fotolar => [for (final f in (deger['foto'] ?? '').split(',')) if (f.trim().isNotEmpty) f.trim()];
  Set<String> get kesinler => {for (final a in (deger['kesin_alanlar'] ?? '').split(',')) if (a.isNotEmpty) a};

  /// UrunTablosu.satir() biçimi: alan -> (değer, kesin mi).
  Map<String, (String, bool)> get satir => {
        for (final a in alanlar) a: (deger[a] ?? '', kesinler.contains(a)),
        if ((deger['pisirme'] ?? '').isNotEmpty) 'pisirme': (deger['pisirme']!, false),
      };

  /// Listede görünen ad: marka + miktar, yoksa ürün adı.
  String get baslik {
    final p = [deger['marka'] ?? '', deger['gramaj'] ?? ''].where((s) => s.isNotEmpty).join(' · ');
    if (p.isNotEmpty) return p;
    final ad = deger['urun_adi'] ?? '';
    return ad.isNotEmpty ? ad : 'Ürün $no';
  }
}

/// Ürünün kullanılabileceği son gün; "03/2027" ayın son günüdür. Okunamayan biçimde null.
DateTime? sktSonGun(String skt) {
  final p = [for (final x in skt.trim().split(RegExp(r'[/.\-]'))) int.tryParse(x)];
  if (p.contains(null) || p.length < 2 || p.length > 3) return null;
  final yil = p.last! < 100 ? 2000 + p.last! : p.last!, ay = p[p.length - 2]!;
  if (ay < 1 || ay > 12) return null;
  final ayinSonu = DateTime(yil, ay + 1, 0);
  if (p.length == 2) return ayinSonu;
  final gun = p.first!;
  return gun < 1 || gun > ayinSonu.day ? null : DateTime(yil, ay, gun);
}

/// Şu an (testte sabitlenir).
DateTime Function() simdikiZaman = DateTime.now;

/// Tarihin ardından söylenecek uyarı; gerek yoksa ''.
String sktUyarisi(String skt) => switch (sktDurumu(skt, simdikiZaman())) {
      null => '',
      'Tarihi geçmiş' => ' Dikkat, okuduğum tarihe göre son kullanma tarihi geçmiş.',
      'Bugün son gün' => ' Dikkat, bugün son gün.',
      final s => ' $s.',
    };

/// Listede uyarı: tarihi geçmiş ya da en çok [yakin] gün kalmış ürün; değilse null.
String? sktDurumu(String skt, DateTime simdi, {int yakin = 30}) {
  final son = sktSonGun(skt);
  if (son == null) return null;
  // UTC: yaz saati geçişinde gün farkı bir eksik çıkmasın.
  final kalan = DateTime.utc(son.year, son.month, son.day)
      .difference(DateTime.utc(simdi.year, simdi.month, simdi.day))
      .inDays;
  if (kalan < 0) return 'Tarihi geçmiş';
  if (kalan == 0) return 'Bugün son gün';
  return kalan <= yakin ? '$kalan gün kaldı' : null;
}

/// Noktalı virgüllü CSV (tırnaklı alan, "" kaçışı, tırnak içinde satır sonu).
List<List<String>> csvCoz(String metin) {
  if (metin.startsWith('﻿')) metin = metin.substring(1);
  final satirlar = <List<String>>[];
  var satir = <String>[];
  final alan = StringBuffer();
  var tirnak = false;
  for (var i = 0; i < metin.length; i++) {
    final c = metin[i];
    if (tirnak) {
      if (c == '"') {
        if (i + 1 < metin.length && metin[i + 1] == '"') {
          alan.write('"');
          i++;
        } else {
          tirnak = false;
        }
      } else {
        alan.write(c);
      }
    } else if (c == '"') {
      tirnak = true;
    } else if (c == ';') {
      satir.add(alan.toString());
      alan.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < metin.length && metin[i + 1] == '\n') i++;
      satir.add(alan.toString());
      alan.clear();
      if (satir.length > 1 || satir.first.isNotEmpty) satirlar.add(satir);
      satir = <String>[];
    } else {
      alan.write(c);
    }
  }
  satir.add(alan.toString());
  if (satir.length > 1 || satir.first.isNotEmpty) satirlar.add(satir);
  return satirlar;
}

String _csvAlan(String s) =>
    (s.contains(';') || s.contains('"') || s.contains('\n')) ? '"${s.replaceAll('"', '""')}"' : s;

/// En yeni ürün önce.
List<UrunKaydi> kayitlariOku(Directory klasor) {
  final f = File('${klasor.path}/urun_tablosu.csv');
  if (!f.existsSync()) return [];
  final s = csvCoz(f.readAsStringSync());
  if (s.length < 2) return [];
  final baslik = s.first;
  return [
    for (final r in s.skip(1).toList().reversed)
      UrunKaydi({for (var i = 0; i < baslik.length && i < r.length; i++) baslik[i]: r[i]}),
  ];
}

/// Kayıttan sonra okunup kayıtta olmayan (ya da değişen) kesin bilgi var mı? Malzeme listesi her karede biraz
/// değiştiği için yalnız kayıtta hiç yoksa sayılır; ürün adı da öyle.
bool kayittanSonraYeni(Map<String, (String, bool)> kayit, Map<String, (String, bool)> simdi) {
  for (final a in alanlar) {
    final eski = kayit[a]?.$1 ?? '';
    final (yeni, kesin) = simdi[a] ?? ('', false);
    if (yeni.isEmpty || !kesin || yeni == eski) continue;
    if (eski.isEmpty || !const {'urun_adi', 'icindekiler', 'icindekiler_ilk5'}.contains(a)) return true;
  }
  return false;
}

/// [no] numaralı satırın yerine yenisini yazar; satır silinmişse false.
bool satiriDegistir(File csv, String no, List<String> hucreler) {
  final s = csvCoz(csv.readAsStringSync());
  final i = s.indexWhere((r) => r.first == no);
  if (i < 1) return false;
  s[i] = hucreler;
  csv.writeAsStringSync('\ufeff${s.map((r) => r.map(_csvAlan).join(';')).join('\n')}\n');
  return true;
}

/// Bu barkodla kaydedilmiş en yeni ürün.
UrunKaydi? barkodlaBul(List<UrunKaydi> kayitlar, String barkod) =>
    kayitlar.where((k) => k.deger['barkod'] == barkod).firstOrNull;

/// Ürünü tablodan çıkarıp silinenler.csv'ye ekler.
void kaydiSil(Directory klasor, UrunKaydi kayit) {
  final f = File('${klasor.path}/urun_tablosu.csv');
  if (!f.existsSync()) return;
  final s = csvCoz(f.readAsStringSync());
  if (s.isEmpty) return;
  final baslik = s.first;
  final noSutun = baslik.indexOf('urun_no');
  final kalan = [for (final r in s.skip(1)) if (r[noSutun] != kayit.no) r];
  final silinen = [for (final r in s.skip(1)) if (r[noSutun] == kayit.no) r];
  String yaz(List<List<String>> l) => l.map((r) => r.map(_csvAlan).join(';')).join('\n');
  f.writeAsStringSync('﻿${yaz([baslik, ...kalan])}\n');
  final sf = File('${klasor.path}/silinenler.csv');
  final yeni = !sf.existsSync();
  sf.writeAsStringSync('${yeni ? '﻿${yaz([baslik])}\n' : ''}${yaz(silinen)}\n', mode: FileMode.append);
}
