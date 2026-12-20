// Kayıt klasöründeki bütün dosyaları (canli_log.jsonl, urun_tablosu.csv, fotoğraflar) tek zip yapıp paylaşım
// ekranını açar (AirDrop, Dosyalar, e-posta, WhatsApp...). Bilgisayara kabloyla aktarma uğraşını kaldırmak için.
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Gönderilecek dosya yoksa false. [context] yalnız paylaşım penceresinin yeri için.
Future<bool> dosyalariGonder(BuildContext context, Directory klasor) async {
  final kutu = context.findRenderObject() as RenderBox?;
  final yer = kutu == null ? null : kutu.localToGlobal(Offset.zero) & const Size(1, 1);
  final arsiv = Archive();
  for (final f in klasor.listSync().whereType<File>()) {
    final ad = f.uri.pathSegments.last;
    if (ad.endsWith('.zip') || ad == 'ayarlar.json') continue;
    arsiv.addFile(ArchiveFile.bytes(ad, await f.readAsBytes()));
  }
  if (arsiv.isEmpty) return false;
  final zaman = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
  final zip = File('${(await getTemporaryDirectory()).path}/paddle_ocr_$zaman.zip');
  await zip.writeAsBytes(ZipEncoder().encode(arsiv));
  await SharePlus.instance.share(ShareParams(files: [XFile(zip.path)], sharePositionOrigin: yer));
  return true;
}
