import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../api.dart';
import '../corte/motor.dart';
import '../corte/projeto.dart';
import '../i18n.dart';
import '../roteiro.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import '../widgets/quadro_de.dart';
import 'apps_screen.dart';
import 'scene_screen.dart';

String segundosCurto(double s) => tr('segundosCurto', {'n': s.toStringAsFixed(1).replaceAll('.', ',')});

/// As cenas do vídeo que o servidor montou, com imagem, texto e fala. Nada aqui pesa no servidor:
/// as imagens vêm da cópia que ficou no celular. Devolve true se mandou refazer a prévia.
class EditVideoScreen extends StatefulWidget {
  final String jobId;
  final Map<String, dynamic> plano;
  const EditVideoScreen({super.key, required this.jobId, required this.plano});
  @override
  State<EditVideoScreen> createState() => _EditVideoScreenState();
}

class _EditVideoScreenState extends State<EditVideoScreen> {
  late final Roteiro _r = Roteiro.de(widget.plano);
  late final _original = jsonEncode(_r);
  late final _narracao = TextEditingController(text: _r.narracao);
  final _videos = <String, Fonte>{}; // os vídeos mandados que ainda estão no celular
  bool _enviando = false;

  File _arquivo(String nome) => Store.midiaDe(widget.jobId, nome);
  bool get _temMidia => _r.cenas.any((c) => _arquivo(c.arquivo).existsSync());

  @override
  void initState() {
    super.initState();
    _abrirVideos();
  }

  @override
  void dispose() {
    _narracao.dispose();
    super.dispose();
  }

  Future<void> _abrirVideos() async {
    for (final nome in {for (final c in _r.cenas) if (c.video) c.arquivo}) {
      final f = _arquivo(nome);
      if (!f.existsSync()) continue;
      try {
        _videos[nome] = await Motor.atual.abrir(f.path, nome);
      } on MotorErro {/* sem imagem: o cartão mostra o desenho padrão */}
      if (!mounted) return;
      setState(() {});
    }
  }

  Future<void> _abrirCena(int i) async {
    final c = _r.cenas[i];
    final fica = await abrir<bool>(
        context, SceneScreen(cena: c, numero: i + 1, arquivo: _arquivo(c.arquivo), video: _videos[c.arquivo]));
    if (!mounted) return;
    setState(() {
      if (fica == false && _r.cenas.length > 1) _r.cenas.remove(c);
    });
  }

  Future<void> _novaCena() async {
    final pasta = _arquivo('.').parent;
    final nomes = [
      for (final f in pasta.listSync().whereType<File>())
        if (Cena.nova(f.uri.pathSegments.last).video || RegExp(r'\.(png|jpe?g|webp)$').hasMatch(f.path))
          f.uri.pathSegments.last
    ]..sort();
    final nome = nomes.length == 1
        ? nomes.single
        : await folha<String>(
            context,
            'deQualArquivo',
            (c) => Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Wrap(spacing: 12, runSpacing: 12, children: [
                for (final n in nomes)
                  GestureDetector(
                    onTap: () => Navigator.pop(c, n),
                    child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(width: 84, height: 150, child: _figura(Cena.nova(n)))),
                  ),
              ]),
            ),
          );
    if (nome == null || !mounted) return;
    setState(() => _r.cenas.add(Cena.nova(nome)));
    await _abrirCena(_r.cenas.length - 1);
  }

  Widget _figura(Cena c) {
    final f = _arquivo(c.arquivo);
    if (_videos[c.arquivo] case final v?) return QuadroDe(v, c.ini);
    if (!c.video && f.existsSync()) return imagemLocal(f);
    return ColoredBox(
        color: Cores.fundoEscuro, child: Icon(c.video ? Icons.videocam_rounded : Icons.image_rounded, color: Cores.suave));
  }

  Future<void> _refazer() async {
    if (jsonEncode(_r) == _original) return avisar(context, tr('nadaMudou'));
    if (_r.duracao > Roteiro.segundos) return avisar(context, tr('passouDoTempo'));
    setState(() => _enviando = true);
    try {
      await Api.requestVersion(widget.jobId, plan: _r.toJson());
      if (mounted) Navigator.pop(context, true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _enviando = false);
      avisar(context, e.message);
    }
  }

  Widget _cartao(int i) {
    final c = _r.cenas[i];
    final textos = [for (final t in c.textos) '${t['text'] ?? ''}'.trim()].where((t) => t.isNotEmpty);
    final falas = [for (final f in c.falas) f.texto.trim()].where((t) => t.isNotEmpty);
    return Padding(
      key: ObjectKey(c),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: ReorderableDelayedDragStartListener(
        index: i,
        child: Material(
          color: Cores.cartao,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _abrirCena(i),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
              child: Row(children: [
                ClipRRect(
                    borderRadius: BorderRadius.circular(13), child: SizedBox(width: 64, height: 110, child: _figura(c))),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${tr('cenaN', {'n': '${i + 1}'})}  ·  ${segundosCurto(c.dur)}',
                        style: const TextStyle(fontSize: 14, color: Cores.suave)),
                    if (textos.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(textos.join('  '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16.5, height: 1.25, fontWeight: FontWeight.w600)),
                      ),
                    if (falas.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Padding(
                              padding: EdgeInsets.only(top: 1, right: 6),
                              child: Icon(Icons.volume_up_rounded, size: 16, color: Cores.destaque)),
                          Expanded(
                            child: Text(falas.join('  '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14.5, height: 1.25, color: Cores.suave)),
                          ),
                        ]),
                      ),
                  ]),
                ),
                ReorderableDragStartListener(
                  index: i,
                  child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 34),
                      child: Icon(Icons.drag_handle_rounded, color: Cores.suave)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mudou = jsonEncode(_r) != _original;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('editarCenas')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Center(
                child: Text(relogio(_r.duracao),
                    style: TextStyle(
                        fontSize: 16, color: _r.duracao > Roteiro.segundos ? Cores.erro : Cores.suave))),
          ),
        ],
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.only(bottom: 20),
        buildDefaultDragHandles: false,
        proxyDecorator: (c, _, _) => Material(color: Colors.transparent, child: c),
        itemCount: _r.cenas.length,
        onReorderItem: (de, para) => setState(() => _r.mover(de, para)),
        itemBuilder: (_, i) => _cartao(i),
        header: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr(_temMidia ? 'editarCenasTexto' : 'semMidia'),
                style: const TextStyle(fontSize: 15, height: 1.4, color: Cores.suave)),
            if (_r.narracao.isNotEmpty)
              Grupo(
                'narracao',
                TextField(
                  controller: _narracao,
                  minLines: 1,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (v) => setState(() => _r.narracao = v),
                ),
              ),
          ]),
        ),
        footer: !_temMidia || _r.cenas.length >= Roteiro.maximo
            ? null
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Contorno(tr('novaCena'), Icons.add_rounded, _novaCena)),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 14),
        child: BotaoGrande(tr('refazerPrevia'),
            icone: Icons.refresh_rounded, apagado: !mudou, progresso: _enviando ? 1 : null, aoTocar: _refazer),
      ),
    );
  }
}
