import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'motor.dart';
import 'projeto.dart';

/// As miniaturas da fita: pede ao Android só as que aparecem e guarda para o próximo arrasto.
class Quadros extends ChangeNotifier {
  static const _maximo = 260; // ~25 MB
  final _prontos = <(String, int), ui.Image>{}; // (vídeo, milésimos), do mais antigo ao mais novo
  final _naoVem = <(String, int)>{};
  StreamSubscription<(int, Uint8List)>? _pedido;
  Set<(String, int)> _pedindo = {};
  bool _fechado = false;

  /// A miniatura do instante, ou a mais próxima que já houver.
  ui.Image? pegar(Fonte f, int ms) {
    final img = _prontos.remove((f.uri, ms));
    if (img != null) return _prontos[(f.uri, ms)] = img;
    ui.Image? melhor;
    var longe = 1 << 40;
    for (final MapEntry(key: (uri, m), value: i) in _prontos.entries) {
      if (uri == f.uri && (m - ms).abs() < longe) (melhor, longe) = (i, (m - ms).abs());
    }
    return melhor;
  }

  void pedir(Iterable<(Fonte, int)> visiveis) {
    final faltam = [
      for (final (f, ms) in visiveis)
        if (!_prontos.containsKey((f.uri, ms)) && !_naoVem.contains((f.uri, ms))) (f, ms)
    ];
    if (faltam.isEmpty || faltam.every((x) => _pedindo.contains((x.$1.uri, x.$2)))) return;
    _pedido?.cancel();
    // um vídeo por vez; os dos outros são pedidos quando este terminar
    final f = faltam.first.$1;
    final ms = {for (final (g, m) in faltam) if (g.uri == f.uri) m}.toList()..sort();
    _pedindo = {for (final m in ms) (f.uri, m)};
    void acabou() {
      _naoVem.addAll(_pedindo.where((k) => !_prontos.containsKey(k)));
      _pedindo = {};
      if (!_fechado) notifyListeners();
    }

    final pedido = Motor.atual.quadros(f, [for (final m in ms) m / 1000], ui.Size(120 * f.tamanho.aspectRatio, 120));
    _pedido = pedido.asyncMap((q) async {
      await _guardar((f.uri, ms[q.$1]), q.$2);
      return q;
    }).listen((_) {}, onDone: acabou, onError: (_) => acabou(), cancelOnError: true);
  }

  Future<void> _guardar((String, int) chave, Uint8List jpg) async {
    final img = (await (await ui.instantiateImageCodec(jpg)).getNextFrame()).image;
    if (_fechado) return img.dispose();
    _prontos.remove(chave)?.dispose();
    _prontos[chave] = img;
    while (_prontos.length > _maximo) {
      _prontos.remove(_prontos.keys.first)!.dispose();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _fechado = true;
    _pedido?.cancel();
    for (final i in _prontos.values) {
      i.dispose();
    }
    super.dispose();
  }
}
