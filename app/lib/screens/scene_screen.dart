import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../corte/fita.dart';
import '../corte/projeto.dart';
import '../corte/quadros.dart';
import '../corte/tocador.dart';
import '../i18n.dart';
import '../roteiro.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import 'edit_video_screen.dart';

/// Uma cena: o momento do vídeo que ela mostra, quanto dura, o que se escreve e o que se fala.
/// Mexe direto em [cena]. Devolve false se a pessoa mandou apagar.
class SceneScreen extends StatefulWidget {
  final Cena cena;
  final int numero;
  final File arquivo;
  final Fonte? video; // null: é imagem, ou o arquivo não está no celular
  const SceneScreen({super.key, required this.cena, required this.numero, required this.arquivo, this.video});
  @override
  State<SceneScreen> createState() => _SceneScreenState();
}

class _SceneScreenState extends State<SceneScreen> with SingleTickerProviderStateMixin {
  Cena get _c => widget.cena;
  Tocador? _tocador;
  final _quadros = Quadros();
  late final List<TextEditingController> _textos, _falas;
  bool _voltando = false;

  @override
  void initState() {
    super.initState();
    if (widget.video case final v?) {
      _tocador = Tocador(this, Projeto.de(v))
        ..irPara(_c.ini)
        ..addListener(_ouvir);
    }
    // sempre um campo de cada, mesmo vazio: escrever nele é o jeito de acrescentar
    _textos = [for (final t in _c.textos) TextEditingController(text: '${t['text'] ?? ''}')];
    if (_textos.isEmpty) _textos.add(TextEditingController());
    _falas = [for (final f in _c.falas) TextEditingController(text: f.texto)];
    if (_falas.isEmpty) _falas.add(TextEditingController());
  }

  @override
  void dispose() {
    _tocador?.dispose();
    _quadros.dispose();
    for (final c in [..._textos, ..._falas]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Parado, a agulha é o começo da cena. Tocando, volta ao começo quando a cena acaba.
  void _ouvir() {
    final t = _tocador!;
    if (_voltando) return;
    if (t.tocando) {
      if (t.t >= _c.ini + _c.dur) _parar();
    } else {
      _c.comecarEm(min(t.t, max(0, widget.video!.duracao - _c.dur)));
    }
    if (mounted) setState(() {});
  }

  void _parar() {
    _voltando = true;
    _tocador!.pausar();
    _tocador!.irPara(_c.ini);
    _voltando = false;
    setState(() {});
  }

  void _durar(double quanto) {
    final maximo = widget.video == null ? 20.0 : min(20.0, widget.video!.duracao - _c.ini);
    setState(() => _c.dur = (_c.dur + quanto).clamp(1.0, max(1.0, maximo)));
  }

  void _escrever(int i, String v) {
    final e = _c.textos.elementAtOrNull(i);
    setState(() => e == null ? _c.efeitos.add({'op': 'caption', 'text': v}) : e['text'] = v);
  }

  void _falar(int i, String v) {
    if (i < _c.falas.length) {
      _c.falas[i].texto = v;
    } else {
      _c.falas.add(Fala(v));
    }
    setState(() {});
  }

  Widget _palco() {
    final p = _tocador?.player;
    final figura = p != null && p.value.isInitialized
        ? AspectRatio(aspectRatio: widget.video!.tamanho.aspectRatio, child: VideoPlayer(p))
        : widget.video == null && !_c.video && widget.arquivo.existsSync()
            ? Image.file(widget.arquivo, cacheWidth: 700)
            : AspectRatio(
                aspectRatio: 9 / 16,
                child: ColoredBox(
                    color: Cores.fundoEscuro,
                    child: Icon(_c.video ? Icons.videocam_rounded : Icons.image_rounded, size: 40, color: Cores.suave)));
    return SizedBox(
      height: min(320, MediaQuery.sizeOf(context).height * .36),
      child: Center(child: ClipRRect(borderRadius: BorderRadius.circular(16), child: figura)),
    );
  }

  Widget _campo(TextEditingController c, String dica, ValueChanged<String> f) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: c,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          onChanged: f,
          decoration: InputDecoration(hintText: tr(dica)),
        ),
      );

  Widget _redondo(IconData i, VoidCallback f) => Material(
        color: Cores.cartao,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: f, child: SizedBox(width: 46, height: 46, child: Icon(i, color: Cores.destaque))),
      );

  static const _icones = {
    'arrow': Icons.arrow_downward_rounded,
    'circle': Icons.circle_outlined,
    'highlight': Icons.crop_16_9_rounded,
    'zoom': Icons.zoom_in_rounded,
    'pan': Icons.open_with_rounded,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(tr('cenaN', {'n': '${widget.numero}'})),
          actions: [
            IconButton(
                tooltip: tr('apagarCena'),
                onPressed: () => Navigator.pop(context, false),
                icon: const Icon(Icons.delete_rounded)),
            const SizedBox(width: 8),
          ],
        ),
        body: ListView(padding: const EdgeInsets.only(bottom: 20), children: [
          _palco(),
          const SizedBox(height: 14),
          if (_tocador case final t?) ...[
            ColoredBox(
              color: Cores.fundoEscuro,
              child: Fita(
                  projeto: Projeto.de(widget.video!), tocador: t, quadros: _quadros, janela: (_c.ini, _c.ini + _c.dur)),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr('cenaComeca'),
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Cores.suave)),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (_tocador case final t?) ...[
                  _redondo(t.tocando ? Icons.pause_rounded : Icons.play_arrow_rounded, t.tocando ? _parar : t.tocar),
                  const Spacer(),
                ],
                Text(tr('dura'), style: const TextStyle(fontSize: 16, color: Cores.suave)),
                const SizedBox(width: 12),
                _redondo(Icons.remove_rounded, () => _durar(-.5)),
                SizedBox(
                  width: MediaQuery.textScalerOf(context).scale(66),
                  child: Text(segundosCurto(_c.dur),
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                ),
                _redondo(Icons.add_rounded, () => _durar(.5)),
              ]),
              Grupo(
                'naTela',
                Column(children: [
                  for (final (i, c) in _textos.indexed) _campo(c, 'nadaEscrito', (v) => _escrever(i, v)),
                ]),
              ),
              Grupo(
                'falado',
                Column(children: [for (final (i, c) in _falas.indexed) _campo(c, 'nadaFalado', (v) => _falar(i, v))]),
              ),
              if (_c.destaques.isNotEmpty)
                Grupo(
                  'destaques',
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final e in _c.destaques.toList())
                      InputChip(
                        avatar: Icon(_icones[e['op']], size: 18, color: Cores.destaque),
                        label: Text('${e['target_text'] ?? ''}'.isEmpty ? tr(e['op'] as String) : '${e['target_text']}'),
                        onDeleted: () => setState(() => _c.efeitos.remove(e)),
                        backgroundColor: Cores.cartao,
                        deleteIconColor: Cores.suave,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        labelStyle: const TextStyle(
                            fontFamily: 'Figtree', fontSize: 14.5, fontWeight: FontWeight.w600, color: Cores.creme),
                      ),
                  ]),
                ),
            ]),
          ),
        ]),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: BotaoGrande(tr('pronto'), aoTocar: () => Navigator.pop(context, true)),
        ),
      );
}
