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
  StreamSubscription<void>? _pedido;
  Set<(String, int)> _pedindo = {}; // o que ainda vem do pedido em andamento
  final _conhecidos = <String>{}; // vídeos que já têm a visão geral
  bool _geral = false; // o pedido em andamento é o dela: não se troca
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

  /// Pede o que falta do que está aparecendo. Um pedido por vez, trocado só quando nada do que ele
  /// ainda traz serve: recomeçar a cada pedaço de arrasto faria nenhum terminar.
  void pedir(Iterable<(Fonte, int)> visiveis) {
    final faltam = {
      for (final (f, ms) in visiveis)
        if (!_prontos.containsKey((f.uri, ms)) && !_naoVem.contains((f.uri, ms))) (f.uri, ms): f
    };
    if (faltam.isEmpty || _geral || _pedindo.any(faltam.containsKey)) return;
    _pedido?.cancel();
    // um vídeo por vez; os dos outros são pedidos quando este terminar
    final f = faltam.values.first;
    // na primeira vez vem junto uma visão geral do vídeo, para haver sempre uma figura parecida
    _geral = _conhecidos.add(f.uri);
    final ms = {
      for (final (uri, m) in faltam.keys) if (uri == f.uri) m,
      if (_geral) for (var i = 0; i < 10; i++) (f.duracao * 100 * (i + .5)).round(),
    }.toList()
      ..sort();
    final minhas = _pedindo = {for (final m in ms) (f.uri, m)};
    void acabou() {
      if (_pedindo != minhas) return;
      _naoVem.addAll(minhas);
      _pedindo = {};
      _geral = false;
      notifyListeners();
    }

    _pedido = Motor.atual
        .quadros(f, [for (final m in ms) m / 1000], ui.Size(120 * f.tamanho.aspectRatio, 120))
        .asyncMap((q) => _guardar((f.uri, ms[q.$1]), q.$2))
        .listen((_) {}, onDone: acabou, onError: (_) => acabou(), cancelOnError: true);
  }

  Future<void> _guardar((String, int) chave, Uint8List jpg) async {
    final img = (await (await ui.instantiateImageCodec(jpg)).getNextFrame()).image;
    if (_fechado) return img.dispose();
    _prontos.remove(chave)?.dispose();
    _prontos[chave] = img;
    _pedindo.remove(chave);
    while (_prontos.length > _maximo) {
      _prontos.remove(_prontos.keys.first)!.dispose();
    }
    notifyListeners();
  }

  /// Resposta que chega depois de a tela fechar não tem a quem avisar.
  @override
  void notifyListeners() {
    if (!_fechado) super.notifyListeners();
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
