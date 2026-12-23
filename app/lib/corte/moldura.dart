import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'projeto.dart';

/// O que vai por cima do vídeo: o fundo em volta dele e o título. É o mesmo desenho na tela e no
/// arquivo salvo, então o que se vê é o que sai.
class Moldura extends CustomPainter {
  final Projeto projeto;
  final Fonte fonte; // o vídeo do pedaço que está aparecendo
  final ui.Image? fundo; // um quadro dele, que vira o fundo desfocado
  const Moldura(this.projeto, this.fonte, this.fundo);

  /// Se há algo a desenhar por cima de [f] numa tela [s].
  static bool precisa(Projeto p, Fonte f, Size s) => p.titulo.isNotEmpty || _sobra(p.encaixe(f, s), s);

  static bool _sobra(Rect janela, Size s) => janela.width < s.width - 1 || janela.height < s.height - 1;

  @override
  void paint(Canvas canvas, Size size) {
    final janela = projeto.encaixe(fonte, size);
    if (_sobra(janela, size)) _fundo(canvas, size, janela);
    if (projeto.titulo.isNotEmpty) _titulo(canvas, size, janela);
  }

  void _fundo(Canvas canvas, Size s, Rect janela) {
    final tela = Offset.zero & s;
    canvas.saveLayer(tela, Paint());
    canvas.drawRect(tela, Paint()..color = Cores.fundoEscuro);
    if (fundo case final f?) {
      final img = Size(f.width.toDouble(), f.height.toDouble());
      final corte = applyBoxFit(BoxFit.cover, img, s);
      final borrao = s.shortestSide * .035;
      canvas.drawImageRect(
        f,
        Alignment.center.inscribe(corte.source, Offset.zero & img),
        tela.inflate(borrao * 2), // sem isso a borda da tela sairia mais escura
        Paint()
          ..filterQuality = FilterQuality.medium
          ..imageFilter = ui.ImageFilter.blur(sigmaX: borrao, sigmaY: borrao, tileMode: TileMode.clamp),
      );
      canvas.drawRect(tela, Paint()..color = const Color(0x4D000000));
    }
    canvas.drawRect(janela, Paint()..blendMode = BlendMode.clear); // o buraco por onde o vídeo aparece
    canvas.restore();
  }

  void _titulo(Canvas canvas, Size s, Rect janela) {
    final letra = s.shortestSide * .062;
    final texto = TextPainter(
      text: TextSpan(
          text: projeto.titulo,
          style: TextStyle(
              fontFamily: 'Figtree', fontWeight: FontWeight.w700, fontSize: letra, height: 1.18, color: Cores.creme)),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 3,
      ellipsis: '…',
    )..layout(maxWidth: s.width * .8);
    final altura = texto.height + letra * .8;
    // no meio da faixa livre, se couber; senão sobre o vídeo, longe dos botões dos Shorts e Reels
    final faixa = projeto.tituloEmbaixo ? s.height - janela.bottom : janela.top;
    final daBorda = faixa > altura * 1.2 ? faixa / 2 : max(s.height * .13, altura / 2 + letra * .6);
    final centro = Offset(s.width / 2, projeto.tituloEmbaixo ? s.height - daBorda : daBorda);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromCenter(center: centro, width: texto.width + letra * 1.3, height: altura), Radius.circular(letra * .55)),
      Paint()..color = Cores.preto.withValues(alpha: .88),
    );
    texto
      ..paint(canvas, centro - Offset(texto.width / 2, texto.height / 2))
      ..dispose();
  }

  /// A moldura como figura PNG do tamanho do vídeo pronto.
  Future<Uint8List> figura(Size s) async {
    final r = ui.PictureRecorder();
    paint(Canvas(r), s);
    final desenho = r.endRecording();
    final img = await desenho.toImage(s.width.round(), s.height.round());
    final dados = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    desenho.dispose();
    return dados!.buffer.asUint8List();
  }

  @override
  bool shouldRepaint(Moldura old) => old.projeto != projeto || old.fonte != fonte || old.fundo != fundo;
}
