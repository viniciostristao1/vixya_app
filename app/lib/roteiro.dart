import 'dart:convert';
import 'dart:math';

/// Uma fala, presa à cena em que começa: se a cena anda, ela vai junto.
class Fala {
  String texto;
  double depois; // segundos depois do começo da cena
  double? dura; // corta a fala aí; null = inteira
  Fala(this.texto, {this.depois = 0, this.dura});
}

/// Uma cena do vídeo que o servidor monta: que pedaço de que arquivo aparece, o que se escreve
/// por cima e o que se fala.
class Cena {
  final Map<String, dynamic> _dados; // como veio no plano; o que a tela não mostra passa intacto
  final List<Map<String, dynamic>> efeitos;
  final falas = <Fala>[];
  double ini, dur; // segundos do arquivo

  Cena(this._dados)
      : efeitos = [for (final e in _dados['effects'] as List? ?? const []) e as Map<String, dynamic>],
        ini = (_dados['start'] as num? ?? 0).toDouble(),
        dur = (_dados['duration'] as num? ??
                (_dados['end'] as num? ?? 3) - (_dados['start'] as num? ?? 0))
            .toDouble();

  factory Cena.nova(String arquivo) => Cena({'source': arquivo, 'duration': 2.5});

  String get arquivo => _dados['source'] as String;
  bool get video => RegExp(r'\.(mp4|mov|mkv|webm|m4v)$', caseSensitive: false).hasMatch(arquivo);

  /// Os textos escritos na tela.
  Iterable<Map<String, dynamic>> get textos => efeitos.where((e) => e['op'] == 'text' || e['op'] == 'caption');

  /// Seta, círculo, realce e zoom: o que aponta para algo da imagem.
  Iterable<Map<String, dynamic>> get destaques =>
      efeitos.where((e) => const {'arrow', 'circle', 'highlight', 'zoom', 'pan'}.contains(e['op']));

  /// Muda o momento do vídeo que a cena mostra. Um destaque com texto para mirar o servidor procura
  /// de novo; um só com posição apontaria para o lugar errado, e sai.
  void comecarEm(double s) {
    if ((s - ini).abs() < .05) return;
    ini = s;
    efeitos.removeWhere((e) => destaques.contains(e) && '${e['target_text'] ?? ''}'.isEmpty);
    for (final e in destaques) {
      e
        ..remove('x')
        ..remove('y');
    }
  }

  Map<String, dynamic> toJson() {
    double r(num v) => double.parse(v.toStringAsFixed(2));
    return {
      ..._dados,
      'duration': r(dur),
      if (video) 'start': r(ini),
      'effects': [
        for (final e in efeitos)
          if (!textos.contains(e) || '${e['text'] ?? ''}'.trim().isNotEmpty)
            {
              ...e,
              // a cena encurtou: o que ia até depois do fim termina com ela
              if (e['start'] is num) 'start': r(min(e['start'] as num, max(0, dur - .5))),
              if (e['end'] is num) 'end': r(min(e['end'] as num, dur)),
            },
      ],
    }..remove('end');
  }
}

/// O plano do vídeo, do jeito que a tela mexe nele.
class Roteiro {
  static const maximo = 12, segundos = 60.0; // o que o servidor aceita
  final Map<String, dynamic> _plano;
  final List<Cena> cenas;
  String narracao; // fala corrida, do começo ao fim; vazia quando há falas por cena

  Roteiro._(this._plano, this.cenas, this.narracao);

  factory Roteiro.de(Map<String, dynamic> plano) {
    final p = jsonDecode(jsonEncode(plano)) as Map<String, dynamic>;
    final r = Roteiro._(p, [for (final c in p['scenes'] as List) Cena(c as Map<String, dynamic>)], '');
    for (final f in (p['voice_segments'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final ini = (f['start'] as num? ?? 0).toDouble(), fim = f['end'] as num?;
      var i = r.cenas.length - 1;
      while (i > 0 && r._inicio(i) > ini + .01) {
        i--;
      }
      r.cenas[i].falas.add(Fala('${f['text'] ?? ''}', depois: ini - r._inicio(i), dura: fim == null ? null : fim - ini));
    }
    if (r.cenas.every((c) => c.falas.isEmpty)) r.narracao = '${p['narration'] ?? ''}'.trim();
    return r;
  }

  double get _velocidade => (_plano['speed'] as num? ?? 1).toDouble();

  /// Quando a cena [i] começa no vídeo pronto.
  double _inicio(int i) => cenas.take(i).fold(0, (a, c) => a + c.dur / _velocidade);
  double get duracao => _inicio(cenas.length);

  void mover(int de, int para) => cenas.insert(para, cenas.removeAt(de));

  Map<String, dynamic> toJson() {
    double r(double v) => double.parse(v.toStringAsFixed(2));
    final falas = [
      for (final (i, c) in cenas.indexed)
        for (final f in c.falas)
          if (f.texto.trim().isNotEmpty)
            (_inicio(i) + min(f.depois, max(0, c.dur / _velocidade - .3)), f)
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return {
      ..._plano,
      'duration': r(duracao),
      'scenes': [for (final c in cenas) c.toJson()],
      'voice_segments': [
        for (final (t, f) in falas) {'text': f.texto.trim(), 'start': r(t), if (f.dura != null) 'end': r(t + f.dura!)}
      ],
      'narration': falas.isEmpty && narracao.trim().isNotEmpty ? narracao.trim() : null,
    };
  }
}
