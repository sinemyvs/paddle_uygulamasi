// Parmak gezdirme: parmağın altındaki düğmenin adı söylenir, kaldırılınca o düğme çalışır. Kısa dokunuşta ad
// söylenmez. Kayan listelerin üstünde başlayan dokunuş izlenmez. VoiceOver açıkken onun kendi gezinmesi çalışır.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'stt/sesli_secim.dart';
import 'stt/soru_servisi.dart';

class ParmakBolgesi {
  final GlobalKey yer;
  final String ad;
  final VoidCallback sec;
  const ParmakBolgesi(this.yer, this.ad, this.sec);
}

class ParmakGezdirme extends StatefulWidget {
  final List<ParmakBolgesi> bolgeler;

  /// [secili]: parmağın altındaki bölgenin anahtarı.
  final Widget Function(GlobalKey? secili) yap;
  const ParmakGezdirme({super.key, required this.bolgeler, required this.yap});

  @override
  State<ParmakGezdirme> createState() => _ParmakGezdirmeState();
}

class _ParmakGezdirmeState extends State<ParmakGezdirme> {
  GlobalKey? _yer;
  int? _parmak; // izlenen dokunuş; ikinci parmak sayılmaz
  Timer? _adSaati;

  @override
  void dispose() {
    _adSaati?.cancel();
    super.dispose();
  }

  ParmakBolgesi? _altindaki(Offset p) {
    for (final b in widget.bolgeler) {
      final k = b.yer.currentContext?.findRenderObject() as RenderBox?;
      if (k != null && k.hasSize && (Offset.zero & k.size).contains(k.globalToLocal(p))) return b;
    }
    return null;
  }

  void _uzerinde(ParmakBolgesi? b) {
    if (b?.yer == _yer) return;
    setState(() => _yer = b?.yer);
    _adSaati?.cancel();
    if (b == null) return;
    HapticFeedback.selectionClick();
    _adSaati = Timer(const Duration(milliseconds: 250), () {
      if (!SoruServisi.ornek.dinliyor.value) SesliSecim.ornek.soyle(b.ad); // mikrofon uygulamayı duymasın
    });
  }

  void _birak() {
    _parmak = null;
    _uzerinde(null);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (e) {
          final b = _altindaki(e.position);
          if (_parmak != null || b == null) return;
          _parmak = e.pointer;
          _uzerinde(b);
        },
        onPointerMove: (e) {
          if (e.pointer == _parmak) _uzerinde(_altindaki(e.position));
        },
        onPointerUp: (e) {
          if (e.pointer != _parmak) return;
          final b = _altindaki(e.position);
          _birak();
          if (b == null) return;
          SesliSecim.ornek.iptal(); // söylenen ad kesilir
          b.sec();
        },
        onPointerCancel: (e) {
          if (e.pointer == _parmak) _birak();
        },
        child: widget.yap(_yer),
      );
}
