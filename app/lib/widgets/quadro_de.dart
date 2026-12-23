import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../corte/motor.dart';
import '../corte/projeto.dart';
import '../theme.dart';

/// Um quadro parado de um vídeo do celular, preenchendo o espaço.
class QuadroDe extends StatefulWidget {
  final Fonte fonte;
  final double instante;
  const QuadroDe(this.fonte, this.instante, {super.key});
  @override
  State<QuadroDe> createState() => _QuadroDeState();
}

class _QuadroDeState extends State<QuadroDe> {
  ui.Image? _img;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void didUpdateWidget(QuadroDe old) {
    super.didUpdateWidget(old);
    if (old.fonte.uri != widget.fonte.uri || old.instante != widget.instante) _carregar();
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    final pedido = widget;
    final img = await Motor.atual.quadro(pedido.fonte, pedido.instante);
    if (!mounted || widget.fonte.uri != pedido.fonte.uri || widget.instante != pedido.instante) return img?.dispose();
    setState(() {
      _img?.dispose();
      _img = img;
    });
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
      color: Cores.preto,
      child: _img == null
          ? const Center(child: Icon(Icons.videocam_rounded, color: Cores.creme))
          : RawImage(image: _img, fit: BoxFit.cover, width: double.infinity, height: double.infinity));
}
