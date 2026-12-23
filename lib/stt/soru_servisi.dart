// Sesli soru: mikrofon (16 kHz PCM) -> konuşma bekçisi (Silero VAD) -> seda-v0.2-tiny -> yazı.
// Uygulamanın tek dinleme servisi. Bekçi konuşmadan önceki ve sonraki dış sesi tanımaya vermez ve
// kullanıcı susunca dinlemeyi kendisi bitirir. Her soru, sonradan karşılaştırma yapabilmek için kayıt
// klasörüne WAV olarak (mikrofonun tamamı), sonucu da soru_log.jsonl'a yazılır (zip ile birlikte gelir).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../ayarlar.dart';
import '../cihaz.dart';
import '../ses/ses_servisi.dart';
import 'konusma_bekcisi.dart';
import 'seda_hesap.dart';
import 'seda_tanima.dart';

class SoruServisi {
  SoruServisi._();
  static final ornek = SoruServisi._();

  Future<(SedaTanima, Vad)>? _model;
  final _kayitci = AudioRecorder();
  SedaAkis? _akis;
  VadAkis? _vad;
  KonusmaBekcisi? _bekci;
  final List<Float32List> _kareler = []; // 32 ms'lik mikrofon kareleri (bekçi numaralarıyla)
  final List<double> _vadTampon = [];
  Future<void> _sira = Future.value();
  VoidCallback? _kendiBitti;
  StreamSubscription<Uint8List>? _abone;
  Completer<void>? _akisBitti;
  final _ham = BytesBuilder(copy: false);
  int? _artik; // tek kalan bayt (PCM örneği iki parçaya bölünürse)
  Timer? _zamanlayici;
  final _sure = Stopwatch();

  /// Dinlerken true.
  final dinliyor = ValueNotifier<bool>(false);

  /// Uygulama onay bekliyor ("Fiyatını mı sordunuz?"): bu sırada yönlendirme konuşmasın.
  bool onayBekliyor = false;

  /// Soru anlaşılıp cevabı hazırlanırken true (soru düğmesi açıp kapatır).
  bool cevaplaniyor = false;

  /// Son dinlemenin bittiği an (ms). Cevap okunurken kamera kareleri okunmasın diye canlı ekran bakar.
  int sonBitis = 0;

  /// Kamera okuması beklesin mi? Dinlerken, cevap hazırlanırken ve cevap okunurken (dinlemeden sonraki
  /// 20 sn içinde ses çalıyorsa) işlemci konuşmaya kalır. Canlı ekranda mikrofon açılınca kareler okunmaya devam
  /// edince ekran donuyor, ses geç işlendiği için soru anlaşılmıyordu (iPhone denemesi, 23 Aralık 2026).
  bool get kameraBeklesin =>
      dinliyor.value ||
      cevaplaniyor ||
      _bitiyor != null ||
      (SesServisi.ornek.caliyor && DateTime.now().millisecondsSinceEpoch - sonBitis < 20000);

  /// Dinlerken o ana kadar anlaşılan yazı.
  final canliMetin = ValueNotifier<String>('');

  /// Son dinlemenin nasıl bittiği (sessiz: hiç konuşma duyulmadı).
  BekciDurumu sonDurum = BekciDurumu.devam;

  /// Modelleri önceden yükler (sayfa açılınca çağrılabilir).
  Future<void> hazirla() async {
    await _modeller();
  }

  Future<(SedaTanima, Vad)> _modeller() => _model ??= _yukle();

  static Future<(SedaTanima, Vad)> _yukle() async => (await SedaTanima.yukle(), await Vad.yukle());

  /// Dinlemeye başlar. Mikrofon izni yoksa false döner. Kullanıcı susunca (ya da 5 sn hiç konuşmazsa,
  /// ya da 10 sn dolunca) [kendiBitti] çağrılır; o zaman [bitir] çağrılmalı.
  /// [amac] kayda yazılır: soru, menu ya da devam (uygulama kendiliğinden açtı).
  Future<bool> baslat({VoidCallback? kendiBitti, String amac = 'soru'}) async {
    await kapaniyor;
    if (dinliyor.value) return true;
    if (!await _kayitci.hasPermission()) return false;
    await SesServisi.ornek.durdur();
    final (seda, vad) = await _modeller();
    _akis = seda.akis();
    _vad = vad.akis();
    _bekci = KonusmaBekcisi();
    _kareler.clear();
    _vadTampon.clear();
    _sira = Future.value();
    _kendiBitti = kendiBitti;
    _amac = amac;
    _ham.clear();
    _artik = null;
    canliMetin.value = '';
    sonDurum = BekciDurumu.devam;
    _akisBitti = Completer<void>();
    final akim = await _kayitci.startStream(
        const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: ornekleme, numChannels: 1));
    _sure
      ..reset()
      ..start();
    dinliyor.value = true;
    _abone = akim.listen(_geldi, onDone: () => _akisBitti?.complete(), onError: (_) => _akisBitti?.complete());
    // bekçi 10 sn'de durdurur; mikrofon hiç ses vermezse diye yedek
    _zamanlayici = Timer(const Duration(seconds: 11), _bitti);
    return true;
  }

  void _bitti() {
    final c = _kendiBitti;
    _kendiBitti = null;
    c?.call();
  }

  void _geldi(Uint8List b) {
    var parca = b;
    if (_artik != null) {
      parca = Uint8List.fromList([_artik!, ...b]);
      _artik = null;
    }
    if (parca.length.isOdd) {
      _artik = parca.last;
      parca = Uint8List.sublistView(parca, 0, parca.length - 1);
    }
    _ham.add(parca);
    _vadTampon.addAll(pcm16(parca));
    while (_vadTampon.length >= vadKare) {
      final kare = Float32List.fromList(_vadTampon.sublist(0, vadKare));
      _vadTampon.removeRange(0, vadKare);
      _kareler.add(kare);
      _sira = _sira.then((_) => _kareIsle(kare));
    }
  }

  Future<void> _kareIsle(Float32List kare) async {
    final vad = _vad, bekci = _bekci, akis = _akis;
    if (vad == null || bekci == null || akis == null || bekci.durum != BekciDurumu.devam) return;
    final p = await vad.olasilik(kare);
    await _ver(akis, bekci.kare(p));
    if (bekci.durum != BekciDurumu.devam) _bitti();
  }

  Future<void> _ver(SedaAkis akis, List<int> no) async {
    if (no.isEmpty) return;
    final ses = Float32List(no.length * vadKare);
    for (var i = 0; i < no.length; i++) {
      ses.setAll(i * vadKare, _kareler[no[i]]);
    }
    await akis.ekle(ses);
    if (identical(akis, _akis)) canliMetin.value = akis.metin;
  }

  String _amac = 'soru';
  Future<String>? _bitiyor;

  /// Kapanmakta olan dinleme varsa bitmesi (hatası yutulur).
  Future<void> get kapaniyor async {
    try {
      await _bitiyor;
    } catch (_) {}
  }

  /// Dinlemeyi bitirir, anlaşılan yazıyı döner (boş olabilir; [sonDurum] sessiz ise hiç konuşma duyulmadı).
  Future<String> bitir() => _bitiyor ??= _bitir().whenComplete(() => _bitiyor = null);

  Future<String> _bitir() async {
    if (!dinliyor.value) return '';
    _zamanlayici?.cancel();
    _kendiBitti = null;
    await _kayitci.stop();
    await _akisBitti?.future.timeout(const Duration(seconds: 1), onTimeout: () {});
    await _abone?.cancel();
    _sure.stop();
    final konusma = _sure.elapsedMilliseconds;
    final a = _akis!, bekci = _bekci!;
    final bekleme = Stopwatch()..start();
    String metin;
    try {
      await _sira;
      if (bekci.durum == BekciDurumu.devam) await _ver(a, bekci.bitir());
      sonDurum = bekci.basladi ? bekci.durum : BekciDurumu.sessiz;
      metin = bekci.basladi ? await a.bitir() : '';
    } finally {
      await a.kapat();
      await _vad?.kapat();
      _akis = null;
      _vad = null;
      sonBitis = DateTime.now().millisecondsSinceEpoch;
      dinliyor.value = false;
    }
    canliMetin.value = metin;
    await _kaydet(metin, konusma, bekleme.elapsedMilliseconds, a, bekci);
    return metin;
  }

  Future<void> _kaydet(String metin, int konusmaMs, int beklemeMs, SedaAkis a, KonusmaBekcisi b) async {
    try {
      final klasor = await getApplicationDocumentsDirectory();
      final z = DateTime.now();
      String iki(int x) => x.toString().padLeft(2, '0');
      final ad = 'soru_${z.year}${iki(z.month)}${iki(z.day)}_${iki(z.hour)}${iki(z.minute)}${iki(z.second)}.wav';
      final pcm = _ham.takeBytes();
      // Kendiliğinden açılıp hiç konuşulmayan dinlemenin sesi saklanmaz (yer kaplamasın).
      final sakla = Ayarlar.ornek.sesSakla && !(_amac == 'devam' && sonDurum == BekciDurumu.sessiz);
      if (sakla) await File('${klasor.path}/$ad').writeAsBytes(_wav16k(pcm));
      await File('${klasor.path}/soru_log.jsonl').writeAsString(
          '${jsonEncode({
            'zaman': z.toIso8601String(),
            'amac': _amac,
            'dosya': sakla ? ad : null,
            'anlasilan': metin,
            'ses_sn': double.parse((pcm.length / 2 / ornekleme).toStringAsFixed(2)),
            'dinleme_ms': konusmaMs,
            'bitis': sonDurum.name, // bitti: sustu, sessiz: konuşma yok, sure: 10 sn
            'tanimaya_giden_sn': double.parse((b.verilenKare * vadKare / ornekleme).toStringAsFixed(2)),
            'bitis_bekleme_ms': beklemeMs, // dinleme bitince yazının gelmesi
            'hesap_ms': a.hesapMs, // toplam model süresi
            'parca': a.parcaSayisi,
            'model': 'seda-v0.2-tiny c32 greedy + silero vad v6',
            'cihaz': cihazAdi,
          })}\n',
          mode: FileMode.append);
    } catch (_) {
      // kayıt yazılamazsa soru yine de cevaplanır
    }
  }

  static Uint8List _wav16k(Uint8List pcm) {
    final b = ByteData(44);
    void yaz(int o, String s) {
      for (var i = 0; i < 4; i++) {
        b.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    yaz(0, 'RIFF');
    b.setUint32(4, 36 + pcm.length, Endian.little);
    yaz(8, 'WAVE');
    yaz(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little);
    b.setUint16(22, 1, Endian.little);
    b.setUint32(24, ornekleme, Endian.little);
    b.setUint32(28, ornekleme * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    yaz(36, 'data');
    b.setUint32(40, pcm.length, Endian.little);
    return Uint8List.fromList([...b.buffer.asUint8List(), ...pcm]);
  }
}
