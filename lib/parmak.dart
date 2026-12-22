// Dokunma düzeni (VoiceOver'a benzer): parmak gezdirilince ya da bir kez dokununca düğmenin adı söylenir, iki kez
// hızlı dokununca seçilir. Yalnız bakmak isteyen bir şeyi yanlışlıkla çalıştırmaz. Adı duyulduktan sonra çift
// dokunuş başka bir düğmeye denk gelse de adı duyulan seçilir. Mikrofon alanı ([ParmakBolgesi.tek]) tek dokunuşla
// açılır. Kayan listelerin üstünde başlayan dokunuş izlenmez. VoiceOver açıkken onun kendi yolu çalışır.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'stt/sesli_secim.dart';
import 'stt/soru_servisi.dart';

class ParmakBolgesi {
  final GlobalKey yer;
  final String ad;
  final VoidCallback sec;
  final bool tek; // tek dokunuşla çalışır
  const ParmakBolgesi(this.yer, this.ad, this.sec, {this.tek = false});
}

class ParmakGezdirme extends StatefulWidget {
  static const adMs = 250; // parmak bu kadar beklerse gezdirme sayılır, ad söylenir
  static const ciftMs = 400; // iki dokunuş arası en çok
  static const secimSn = 10; // adı duyulan düğme bu kadar süre seçili kalır
  final List<ParmakBolgesi> bolgeler;

  /// [secili]: parmağın altındaki ya da adı son söylenen bölgenin anahtarı.
  final Widget Function(GlobalKey? secili) yap;
  const ParmakGezdirme({super.key, required this.bolgeler, required this.yap});

  @override
  State<ParmakGezdirme> createState() => _ParmakGezdirmeState();
}

class _ParmakGezdirmeState extends State<ParmakGezdirme> {
  GlobalKey? _yer; // parmağın altındaki
  GlobalKey? _secili; // adı son söylenen
  int? _parmak; // izlenen dokunuş; ikinci parmak sayılmaz
  bool _gezdi = false;
  bool _ilkVar = false; // çift dokunuşun ilki yapıldı
  Timer? _adSaati, _ciftSaati, _secimSaati, _yutSaati;

  @override
  void dispose() {
    for (final s in [_adSaati, _ciftSaati, _secimSaati, _yutSaati]) {
      s?.cancel();
    }
    super.dispose();
  }

  ParmakBolgesi? _altindaki(Offset p) {
    for (final b in widget.bolgeler) {
      final k = b.yer.currentContext?.findRenderObject() as RenderBox?;
      if (k != null && k.hasSize && (Offset.zero & k.size).contains(k.globalToLocal(p))) return b;
    }
    return null;
  }

  void _sec(GlobalKey? k) {
    _secimSaati?.cancel();
    setState(() => _secili = k);
    if (k != null) _secimSaati = Timer(const Duration(seconds: ParmakGezdirme.secimSn), () => _sec(null));
  }

  void _soyle(String s) {
    if (!SoruServisi.ornek.dinliyor.value) SesliSecim.ornek.soyle(s); // mikrofon uygulamayı duymasın
  }

  void _uzerinde(ParmakBolgesi? b) {
    if (b?.yer == _yer) return;
    setState(() => _yer = b?.yer);
    _adSaati?.cancel();
    if (b == null) return;
    HapticFeedback.selectionClick();
    _adSaati = Timer(const Duration(milliseconds: ParmakGezdirme.adMs), () {
      _gezdi = true;
      _sec(b.yer);
      _soyle(b.ad);
    });
  }

  void _calistir(ParmakBolgesi b) {
    _ciftSaati?.cancel();
    _ilkVar = false;
    _sec(null);
    HapticFeedback.lightImpact();
    SesliSecim.ornek.iptal(); // söylenen ad kesilir
    b.sec();
  }

  void _dokunuldu(ParmakBolgesi b) {
    if (_ilkVar) {
      for (final x in widget.bolgeler) {
        if (x.yer == _secili) return _calistir(x);
      }
      return _calistir(b);
    }
    if (b.tek && _secili == null) {
      // Alışkanlıkla iki kez dokunulursa ikincisi mikrofonu kapatmasın.
      if (_yutSaati?.isActive ?? false) return;
      _yutSaati = Timer(const Duration(milliseconds: ParmakGezdirme.ciftMs), () {});
      return _calistir(b);
    }
    _ilkVar = true;
    _ciftSaati = Timer(const Duration(milliseconds: ParmakGezdirme.ciftMs), () {
      _ilkVar = false;
      if (b.tek) return _calistir(b);
      _sec(b.yer);
      _soyle('${b.ad}. Seçmek için iki kez dokunun.');
    });
  }

  void _birak() {
    _parmak = null;
    _uzerinde(null);
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          final b = _altindaki(e.position);
          if (_parmak != null || b == null) return;
          _ciftSaati?.cancel(); // ikinci dokunuş olabilir: kalkınca karar verilir
          _parmak = e.pointer;
          _gezdi = false;
          _uzerinde(b);
        },
        onPointerMove: (e) {
          if (e.pointer != _parmak) return;
          final b = _altindaki(e.position);
          if (b?.yer == _yer) return;
          _gezdi = true;
          _sec(null);
          _uzerinde(b);
        },
        onPointerUp: (e) {
          if (e.pointer != _parmak) return;
          final b = _altindaki(e.position);
          _birak();
          if (_gezdi || b == null) {
            _ilkVar = false;
            return;
          }
          _dokunuldu(b);
        },
        onPointerCancel: (e) {
          if (e.pointer != _parmak) return;
          _ilkVar = false;
          _birak();
        },
        child: widget.yap(_yer ?? _secili),
      );
}
