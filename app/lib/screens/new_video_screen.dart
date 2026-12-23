import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../api.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import 'jeito_sheet.dart';
import 'video_screen.dart';

/// Novo vídeo: a frase, a mídia e pronto. O resto vem escolhido e mora em "Mudar".
class NewVideoScreen extends StatefulWidget {
  final AppProfile? app;
  @visibleForTesting
  final (File?, List<File>)? midia; // gravação e prints já escolhidos
  const NewVideoScreen({super.key, required this.app, this.midia});
  @override
  State<NewVideoScreen> createState() => _NewVideoScreenState();
}

class _NewVideoScreenState extends State<NewVideoScreen> {
  final _frase = TextEditingController();
  late File? _video = widget.midia?.$1;
  VideoPlayerController? _quadro; // só para mostrar o primeiro quadro e a duração
  late final List<File> _prints = [...?widget.midia?.$2];
  File? _voz;
  Jeito _jeito = Store.jeito.copy();
  double? _enviando;

  @override
  void dispose() {
    _frase.dispose();
    _quadro?.dispose();
    super.dispose();
  }

  /// Copia o arquivo escolhido para a pasta privada: a galeria não a varre, então nada se duplica.
  Future<File> _guardar(XFile x) async {
    await Store.envios.create(recursive: true);
    await File('${Store.envios.path}/.nomedia').create();
    return File(x.path).copy('${Store.envios.path}/${DateTime.now().microsecondsSinceEpoch}_${x.name}');
  }

  Future<void> _escolherVideo() async {
    final x = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (x == null) return;
    final f = await _guardar(x);
    final c = VideoPlayerController.file(f);
    try {
      await c.initialize();
    } catch (_) {/* formato que o aparelho não toca: envia assim mesmo */}
    if (!mounted) return c.dispose();
    await _quadro?.dispose();
    setState(() {
      _video = f;
      _quadro = c;
    });
  }

  Future<void> _escolherPrints() async {
    final xs = await ImagePicker().pickMultiImage();
    final novos = [for (final x in xs) await _guardar(x)];
    if (mounted) setState(() => _prints.addAll(novos));
  }

  Future<void> _mudarJeito() async {
    final r = await mostrarJeito(context, _jeito, _voz);
    if (r == null || !mounted) return;
    setState(() {
      _jeito = r.$1;
      _voz = r.$2;
    });
    // "minha voz" só vale com a gravação deste vídeo: o próximo volta para a voz da IA
    await Store.saveJeito(_jeito.copy()..voice = _jeito.voice == 'mine' ? 'ai' : _jeito.voice);
  }

  bool get _temMidia => _video != null || _prints.isNotEmpty;

  Future<void> _enviar() async {
    if (!_temMidia) return avisar(context, tr('faltaMidia'));
    FocusScope.of(context).unfocus();
    setState(() => _enviando = 0);
    final arquivos = [?_video, ..._prints, if (_jeito.voice == 'mine') ?_voz];
    try {
      final id = await Api.createJob(
        files: arquivos,
        fields: {
          ..._jeito.campos,
          'objective': _frase.text.trim(),
          if (widget.app != null) 'project_id': widget.app!.projectId,
        },
        aoAndar: (p) {
          if (mounted && p - _enviando! >= .01) setState(() => _enviando = p);
        },
      );
      await Store.addJob(id,
          projectId: widget.app?.projectId ?? '', objective: _frase.text, print: _prints.firstOrNull);
      for (final f in arquivos) {
        if (f.existsSync()) f.deleteSync(); // já está no servidor
      }
      if (mounted) {
        await Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => VideoScreen(id)));
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _enviando = null);
      avisar(context, e.message);
    }
  }

  Widget _adicionar(IconData icone, String texto, VoidCallback aoTocar) => Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Cores.suave, width: 1.6)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: SizedBox(
            width: 84,
            height: Miniatura.altura,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icone, color: Cores.destaque, size: 28),
              const SizedBox(height: 7),
              Text(texto, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ideias = Store.ideasFor(widget.app).where((i) => i != _frase.text.trim()).take(3).toList();
    final q = _quadro;
    final tocavel = q != null && q.value.isInitialized;
    final seg = tocavel ? q.value.duration.inSeconds : 0;
    return PopScope(
      canPop: _enviando == null,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) avisar(context, tr('naoFeche'));
      },
      child: Scaffold(
        appBar: AppBar(actions: [
          Padding(padding: const EdgeInsets.only(right: 18), child: AppIcon(widget.app, size: 38)),
        ]),
        body: IgnorePointer(
          ignoring: _enviando != null,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 2, 20, 20), children: [
            Text(tr('oQueMostrar'), style: titulo(34)),
            const SizedBox(height: 16),
            TextField(
              controller: _frase,
              onChanged: (_) => setState(() {}),
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              cursorColor: const Color(0xFFD8642A),
              style: const TextStyle(fontSize: 18.5, height: 1.35, color: Cores.preto),
              decoration: InputDecoration(
                fillColor: Cores.creme,
                contentPadding: const EdgeInsets.all(18),
                hintText: tr('oQueMostrarDica'),
                hintMaxLines: 3,
                hintStyle: TextStyle(fontSize: 17, height: 1.35, color: Cores.preto.withValues(alpha: .5)),
              ),
            ),
            if (ideias.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(tr('ideias'), style: const TextStyle(fontSize: 14.5, color: Cores.suave)),
              for (final i in ideias)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Material(
                    color: Cores.cartao,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(() => _frase.text = i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                        child: Row(children: [
                          const Icon(Icons.lightbulb_rounded, size: 20, color: Cores.destaque),
                          const SizedBox(width: 11),
                          Expanded(
                              child: Text(i,
                                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5))),
                          const SizedBox(width: 8),
                          const Icon(Icons.north_west_rounded, size: 18, color: Cores.suave),
                        ]),
                      ),
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 24),
            Text(tr('midia'), style: titulo(21)),
            const SizedBox(height: 3),
            Text(tr('midiaDica'), style: const TextStyle(fontSize: 14.5, height: 1.35, color: Cores.suave)),
            const SizedBox(height: 13),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(spacing: 10, children: [
                if (_video == null)
                  _adicionar(Icons.videocam_rounded, tr('gravacao'), _escolherVideo)
                else
                  Miniatura(
                    rotulo: tocavel ? '${seg ~/ 60}:${'${seg % 60}'.padLeft(2, '0')}' : tr('gravacao'),
                    aoTirar: () => setState(() => _video = null),
                    child: ColoredBox(
                      color: Cores.preto,
                      child: tocavel
                          ? FittedBox(
                              fit: BoxFit.cover,
                              clipBehavior: Clip.hardEdge,
                              child: SizedBox(
                                  width: q.value.size.width, height: q.value.size.height, child: VideoPlayer(q)))
                          : const Icon(Icons.videocam_rounded, color: Cores.creme),
                    ),
                  ),
                for (final f in _prints)
                  Miniatura(aoTirar: () => setState(() => _prints.remove(f)), child: imagemLocal(f)),
                _adicionar(Icons.add_photo_alternate_rounded, tr('prints'), _escolherPrints),
              ]),
            ),
            const SizedBox(height: 20),
            Row(children: [
              const Icon(Icons.tune_rounded, size: 21, color: Cores.suave),
              const SizedBox(width: 9),
              Expanded(child: Text(_jeito.resumo, style: const TextStyle(fontSize: 15, color: Cores.suave))),
              TextButton(onPressed: _mudarJeito, child: Text(tr('mudar'))),
            ]),
          ]),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: BotaoGrande(
            _enviando == null
                ? tr('fazerVideo')
                : _enviando! >= .99
                    ? tr('quaseLa')
                    : tr('enviando', {'n': '${(_enviando! * 100).round()}'}),
            apagado: !_temMidia,
            progresso: _enviando,
            aoTocar: _enviar,
          ),
        ),
      ),
    );
  }
}
