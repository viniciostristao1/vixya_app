import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'projeto.dart';
import 'quadros.dart';
import 'tocador.dart';

/// A fita do vídeo, que corre debaixo de uma agulha parada no meio da tela. Arrastar procura o
/// ponto, dois dedos aproximam, um toque leva até ali, e as pontas do pedaço da agulha se puxam.
class Fita extends StatefulWidget {
  final Projeto projeto;
  final Tocador tocador;
  final Quadros quadros;

  /// Uma ponta foi puxada. [soltou] vem uma vez, no fim: é a hora de guardar o "desfazer".
  /// Sem isto, as pontas não aparecem.
  final void Function(Projeto p, {required bool soltou})? aoPuxar;

  /// Destaca este trecho (começo e fim) em vez do pedaço da agulha.
  final (double, double)? janela;
  const Fita({super.key, required this.projeto, required this.tocador, required this.quadros, this.aoPuxar, this.janela});

  static const altura = 96.0;

  @override
  State<Fita> createState() => _FitaState();
}

class _FitaState extends State<Fita> with SingleTickerProviderStateMixin {
  late final AnimationController _impulso;
  Timer? _agenda;
  double _largura = 0, _pps = 0, _escala = 1;
  // o Android só avisa do arrasto depois de alguns pixels: conta desde onde o primeiro dedo desceu
  double? _desceu;
  double _dedo = 0;
  int _dedos = 0;
  int _pedaco = 0;

  // ponta sendo puxada: a fita fica parada em [_parada] e só a ponta anda
  (int, bool)? _ponta; // (pedaço, é a da esquerda)
  double? _parada;
  bool _duvida = false; // a ponta está debaixo da agulha: o dedo pode querer uma ou outra

  @override
  void initState() {
    super.initState();
    _impulso = AnimationController.unbounded(vsync: this)..addListener(() => _levar(_impulso.value));
    widget.tocador.addListener(_agendar);
    widget.quadros.addListener(_agendar);
  }

  @override
  void didUpdateWidget(Fita old) {
    super.didUpdateWidget(old);
    // sobrou pouca fita: aproxima, para não ficar um pedacinho perdido no meio
    final d = widget.projeto.duracao;
    if (_ponta == null && old.projeto.duracao != d && d * _pps < _largura * .5) _pps = _caber(1.4);
    _agendar();
  }

  @override
  void dispose() {
    _agenda?.cancel();
    _impulso.dispose();
    widget.tocador.removeListener(_agendar);
    widget.quadros.removeListener(_agendar);
    super.dispose();
  }

  /// Pixels por segundo para o corte todo ocupar [telas] larguras.
  double _caber(double telas) => min(60, _largura * telas / widget.projeto.duracao);

  _Mapa get _mapa => _Mapa(widget.projeto, _parada ?? widget.tocador.t, _pps, _largura);

  void _agendar() => _agenda ??= Timer(const Duration(milliseconds: 90), () {
        _agenda = null;
        if (mounted && _pps > 0) {
          widget.quadros.pedir([for (final q in _mapa.quadrinhos()) (widget.projeto.trechos[q.$1].fonte, q.$2)]);
        }
      });

  void _levar(double t) {
    widget.tocador.irPara(t);
    if (widget.tocador.t != t) _impulso.stop(); // bateu no fim
    final i = widget.tocador.atual;
    if (i != _pedaco) HapticFeedback.selectionClick(); // passou por um corte
    _pedaco = i;
  }

  void _comecou(ScaleStartDetails d) {
    _impulso.stop();
    _escala = 1;
    if (widget.tocador.tocando) widget.tocador.pausar();
    _ponta = null;
    _duvida = false;
    _dedo = d.localFocalPoint.dx;
    if (d.pointerCount > 1) return;
    _dedo = _desceu ?? _dedo;
    _desceu = null;
    if (widget.aoPuxar == null) return;
    final m = _mapa, i = widget.tocador.atual, x = _dedo;
    // a área de toque fica mais para fora do pedaço: por dentro, o dedo quer é arrastar a fita
    for (final (esquerda, fora) in [(true, m.x(m.ini(i)) - x), (false, x - m.x(m.fim(i)))]) {
      if (fora < -8 || fora > 34) continue;
      _ponta = (i, esquerda);
      _duvida = fora < 12 && ((esquerda ? m.ini(i) : m.fim(i)) - m.t).abs() * _pps < 14;
    }
  }

  void _andou(ScaleUpdateDetails d) {
    if (d.pointerCount > 1) {
      final d0 = widget.projeto.duracao;
      setState(() => _pps = (_pps * d.scale / _escala).clamp(_largura * .6 / d0, max(240, _largura * .6 / d0)));
      _escala = d.scale;
      _agendar();
      return;
    }
    final dt = (d.localFocalPoint.dx - _dedo) / _pps;
    _dedo = d.localFocalPoint.dx;
    if (_duvida && dt != 0) {
      // logo depois de "Começa aqui", a ponta fica na agulha: se a fita pode andar para esse lado, é
      // ela que anda, senão o arrasto desfaria o corte
      if (dt < 0 ? widget.tocador.t < widget.projeto.duracao - .01 : widget.tocador.t > .01) _ponta = null;
      _duvida = false;
    }
    if (_ponta case (final i, final esquerda) when dt != 0) {
      final velho = widget.projeto.trechos[i];
      final p = esquerda
          ? widget.projeto.esticar(i, ini: velho.ini + dt)
          : widget.projeto.esticar(i, fim: velho.fim + dt);
      final novo = p.trechos[i], andou = esquerda ? novo.ini - velho.ini : novo.fim - velho.fim;
      if (andou.abs() > 1e-6) {
        _parada = (_parada ?? widget.tocador.t) - (esquerda ? andou : 0);
        widget.aoPuxar!(p, soltou: false);
        widget.tocador.espiar(i, esquerda ? novo.ini : novo.fim - .03);
      }
      if (_parada != null) return;
      _ponta = null; // a ponta já está no limite: quem anda é a fita
    }
    _levar(widget.tocador.t - dt);
  }

  void _soltou(ScaleEndDetails d) {
    if (_ponta case (final i, final esquerda) when _parada != null) {
      _ponta = null;
      _parada = null;
      widget.aoPuxar!(widget.projeto, soltou: true);
      final m = _mapa;
      widget.tocador.irPara(esquerda ? m.ini(i) : m.fim(i) - .02);
      return;
    }
    _ponta = null;
    final v = -d.velocity.pixelsPerSecond.dx;
    if (d.pointerCount == 0 && v.abs() > 120) {
      _impulso.animateWith(FrictionSimulation(.03, widget.tocador.t, v / _pps, tolerance: const Tolerance(velocity: .05)));
    }
  }

  void _tocou(TapUpDetails d) {
    final destino = (_mapa.t + (d.localPosition.dx - _largura / 2) / _pps).clamp(0.0, widget.projeto.duracao);
    if (widget.tocador.tocando) widget.tocador.pausar();
    _impulso
      ..value = widget.tocador.t
      ..animateTo(destino, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (_largura != c.maxWidth) {
          _largura = c.maxWidth;
          if (_pps == 0) _pps = _caber(2.2);
        }
        return Listener(
          onPointerDown: (e) => _desceu = ++_dedos == 1 ? e.localPosition.dx : null,
          onPointerUp: (_) => _dedos--,
          onPointerCancel: (_) => _dedos--,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: _comecou,
            onScaleUpdate: _andou,
            onScaleEnd: _soltou,
            onTapUp: _tocou,
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size(c.maxWidth, Fita.altura),
                painter: _Pintor(() => _mapa, widget.tocador, widget.quadros, () => _ponta?.$1 ?? widget.tocador.atual, widget.janela),
              ),
            ),
          ),
        );
      });
}

/// Onde cada coisa da fita cai na tela.
class _Mapa {
  final Projeto p;
  final double t, pps, largura;
  _Mapa(this.p, this.t, this.pps, this.largura);

  static const topo = 24.0, base = Fita.altura - 10;

  late final List<double> _inicios = p.trechos.fold([0], (l, t) => l..add(l.last + t.dur));
  double ini(int i) => _inicios[i];
  double fim(int i) => _inicios[i + 1];
  double x(double tempo) => largura / 2 + (tempo - t) * pps;

  /// De quantos em quantos milésimos há uma miniatura. Só dobra ou cai pela metade, então as que
  /// já vieram continuam servindo depois de aproximar um pouco.
  int _passo(Fonte f) {
    final minimo = ((base - topo) * f.tamanho.aspectRatio).clamp(34.0, 112.0) / pps * 1000;
    return 125 * pow(2, max(0, (log(minimo / 125) / ln2).ceil())).toInt();
  }

  /// As miniaturas que aparecem: (pedaço, milésimos do vídeo, x, largura).
  Iterable<(int, int, double, double)> quadrinhos() sync* {
    for (final (i, tr) in p.trechos.indexed) {
      final zero = x(ini(i)) - tr.ini * pps; // onde cairia o começo do vídeo
      if (x(fim(i)) < 0 || x(ini(i)) > largura) continue;
      final passo = _passo(tr.fonte), w = passo * pps / 1000;
      final de = max((tr.ini * 1000 / passo).floor(), (-zero / w).floor());
      final ate = min((tr.fim * 1000 / passo).ceil(), ((largura - zero) / w).ceil());
      for (var g = max(0, de); g < ate; g++) {
        yield (i, g * passo, zero + g * w, w);
      }
    }
  }
}

class _Pintor extends CustomPainter {
  final _Mapa Function() mapa;
  final Tocador tocador;
  final Quadros quadros;
  final int Function() atual;
  final (double, double)? janela;
  _Pintor(this.mapa, this.tocador, this.quadros, this.atual, this.janela) : super(repaint: Listenable.merge([tocador, quadros]));

  static const _ponta = 13.0;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.clipRect(Offset.zero & s);
    final m = mapa(), i = atual();
    _regua(canvas, s, m);
    RRect caixa(int k) => RRect.fromLTRBR(
        m.x(m.ini(k)) + (k == 0 ? 0 : 1.5),
        _Mapa.topo,
        max(m.x(m.ini(k)) + 2, m.x(m.fim(k)) - (k == m.p.trechos.length - 1 ? 0 : 1.5)),
        _Mapa.base,
        const Radius.circular(9));
    int? aberto;
    void fechar() {
      if (aberto == null) return;
      if (aberto != i) canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0x7312302A)); // os outros, apagados
      canvas.restore();
    }

    for (final (k, ms, x, w) in m.quadrinhos()) {
      if (k != aberto) {
        fechar();
        canvas
          ..save()
          ..clipRRect(caixa(k))
          ..drawPaint(Paint()..color = Cores.linha);
        aberto = k;
      }
      final img = quadros.pegar(m.p.trechos[k].fonte, ms);
      if (img == null) continue;
      final lugar = Rect.fromLTRB(x, _Mapa.topo, x + w + .5, _Mapa.base);
      final tudo = Size(img.width.toDouble(), img.height.toDouble());
      final corte = applyBoxFit(BoxFit.cover, tudo, lugar.size).source;
      canvas.drawImageRect(img, Alignment.center.inscribe(corte, Offset.zero & tudo), lugar,
          Paint()..filterQuality = FilterQuality.low);
    }
    fechar();
    if (janela case (final a, final b)) {
      final apagado = Paint()..color = const Color(0x9912302A);
      canvas
        ..drawRect(Rect.fromLTRB(0, _Mapa.topo, max(0, m.x(a)), _Mapa.base), apagado)
        ..drawRect(Rect.fromLTRB(m.x(b), _Mapa.topo, max(s.width, m.x(b)), _Mapa.base), apagado)
        ..drawRRect(
            RRect.fromLTRBR(m.x(a) - 1.5, _Mapa.topo - 1.5, m.x(b) + 1.5, _Mapa.base + 1.5, const Radius.circular(8)),
            Paint()
              ..color = Cores.destaque
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3);
    } else {
      _moldura(canvas, caixa(i));
    }
    // agulha
    final x = s.width / 2, tinta = Paint()..color = Cores.creme;
    canvas
      ..drawRRect(RRect.fromLTRBR(x - 1.5, 16, x + 1.5, s.height, const Radius.circular(2)), tinta)
      ..drawCircle(Offset(x, 16), 5, tinta);
  }

  /// Borda do pedaço da agulha, com as duas pontas de puxar.
  void _moldura(Canvas canvas, RRect c) {
    final cor = Paint()..color = Cores.destaque;
    final fora = RRect.fromLTRBR(c.left - _ponta, c.top - 3, c.right + _ponta, c.bottom + 3, const Radius.circular(12));
    canvas.drawDRRect(fora, RRect.fromRectAndRadius(c.outerRect, const Radius.circular(5)), cor);
    final risco = Paint()..color = Cores.preto;
    for (final x in [c.left - _ponta / 2, c.right + _ponta / 2]) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, c.center.dy), width: 2.6, height: 18), const Radius.circular(2)),
          risco);
    }
  }

  void _regua(Canvas canvas, Size s, _Mapa m) {
    const passos = [.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 1800, 3600];
    final passo = passos.firstWhere((p) => p * m.pps >= 66, orElse: () => 7200).toDouble();
    final de = max(0, (m.t - s.width / 2 / m.pps) ~/ passo);
    for (var k = de; k * passo <= m.p.duracao + .001 && m.x(k * passo) < s.width + 30; k++) {
      final x = m.x(k * passo);
      if ((x - s.width / 2).abs() < 24) continue; // debaixo da cabeça da agulha
      final texto = TextPainter(
        text: TextSpan(
            text: relogio(k * passo, decimo: passo < 1),
            style: const TextStyle(fontFamily: 'Figtree', fontSize: 11, color: Cores.suave)),
        textDirection: TextDirection.ltr,
      )..layout();
      texto
        ..paint(canvas, Offset(x - texto.width / 2, 2))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_Pintor old) => true;
}
