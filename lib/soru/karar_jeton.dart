// ufakzeka-karar'ın jetonlayıcısı: bayt düzeyinde BPE (tokenizer.json'daki kuralların aynısı).
// Python ile aynı sonucu verdiği test/karar_model_test.dart'ta denenir.
import 'dart:convert';

class KararJeton {
  final Map<String, int> _no;
  final Map<String, int> _sira; // "a b" -> birleştirme önceliği
  final Map<String, List<int>> _bellek = {};
  KararJeton._(this._no, this._sira);

  factory KararJeton.coz(String json) {
    final j = jsonDecode(json) as Map<String, dynamic>;
    return KararJeton._(
      {for (final (i, s) in (j['jetonlar'] as List).indexed) s as String: i},
      {for (final (i, s) in (j['birlesimler'] as List).indexed) s as String: i},
    );
  }

  static final _bol = RegExp(
      r'[^\r\n\p{L}\p{N}]?\p{L}+|\p{N}| ?[^\s\p{L}\p{N}]+[\r\n]*|\s*[\r\n]+|\s+(?!\S)|\s+',
      unicode: true);

  /// GPT-2'nin bayt -> görünür harf tablosu.
  static final List<String> _bayt = () {
    final l = List<String>.filled(256, '');
    var ek = 256;
    for (var b = 0; b < 256; b++) {
      final gorunur = (b >= 33 && b <= 126) || (b >= 161 && b <= 172) || b >= 174;
      l[b] = String.fromCharCode(gorunur ? b : ek++);
    }
    return l;
  }();

  List<int> kodla(String metin) => [for (final m in _bol.allMatches(metin)) ..._parca(m[0]!)];

  List<int> _parca(String s) => _bellek[s] ??= () {
        final p = [for (final b in utf8.encode(s)) _bayt[b]];
        while (p.length > 1) {
          int? enIyi;
          for (var i = 0; i + 1 < p.length; i++) {
            final r = _sira['${p[i]} ${p[i + 1]}'];
            if (r != null && (enIyi == null || r < enIyi)) enIyi = r;
          }
          if (enIyi == null) break;
          for (var i = 0; i + 1 < p.length; i++) {
            if (_sira['${p[i]} ${p[i + 1]}'] == enIyi) {
              p[i] += p[i + 1];
              p.removeAt(i + 1);
            }
          }
        }
        return [for (final x in p) _no[x]!];
      }();
}
