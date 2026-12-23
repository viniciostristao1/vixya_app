import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../api.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import 'adjust_screen.dart';
import 'apps_screen.dart';
import 'new_video_screen.dart';

/// Um vídeo, do pedido ao arquivo pronto. A tela muda com o estado que o servidor informa.
class VideoScreen extends StatefulWidget {
  final String id;
  const VideoScreen(this.id, {super.key});
  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  Timer? _relogio;
  Map<String, dynamic> _status = {};
  VideoPlayerController? _player;
  String _tocando = ''; // qual arquivo está no player
  String? _erro;
  bool _ocupado = false;

  Job? get _job => Store.job(widget.id);

  @override
  void initState() {
    super.initState();
    _perguntar();
  }

  @override
  void dispose() {
    _relogio?.cancel();
    _player?.dispose();
    super.dispose();
  }

  /// Pergunta o estado e marca a próxima pergunta: 4 s enquanto monta, 12 s esperando uma pessoa.
  Future<void> _perguntar() async {
    _relogio?.cancel();
    try {
      _status = await Api.status(widget.id);
      await Store.applyStatus(widget.id, _status);
      _erro = null;
    } on ApiError catch (e) {
      if (_status.isEmpty) _erro = e.message;
    }
    if (!mounted) return;
    setState(() {});
    final j = _job;
    if (j == null) return;
    if (j.temPrevia || j.pronto) unawaited(_carregar(j));
    if (j.andando || j.esperaRoteiro || _erro != null) {
      _relogio = Timer(Duration(seconds: j.andando ? 4 : 12), _perguntar);
    }
  }

  /// Baixa a prévia (temporária) ou o vídeo final (fica guardado no app) e põe para tocar.
  Future<void> _carregar(Job j) async {
    final qual = j.pronto ? 'final' : 'v${j.version}';
    if (_tocando == qual) return;
    _tocando = qual;
    final f = j.pronto ? Store.videoFile(j.id) : File('${Store.temp}/previa_${j.id}_$qual.mp4');
    try {
      if (!f.existsSync()) await Api.download('/jobs/${j.id}/${j.pronto ? 'video' : 'preview'}', f);
      final c = VideoPlayerController.file(f);
      await c.initialize();
      await c.setLooping(true);
      if (!mounted) return c.dispose();
      final velho = _player;
      setState(() => _player = c);
      await velho?.dispose();
      await c.play();
    } on ApiError catch (e) {
      _tocando = '';
      if (mounted) setState(() => _erro = e.message);
    } catch (_) {/* o aparelho não toca: a capa fica no lugar, e salvar continua valendo */}
  }

  /// Roda uma ação do servidor com o botão travado, e volta a perguntar o estado.
  Future<void> _agir(Future<void> Function() f) async {
    setState(() => _ocupado = true);
    try {
      await f();
      await _player?.pause();
      await _perguntar();
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.message);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _copiar(String texto) async {
    await Clipboard.setData(ClipboardData(text: texto));
    if (mounted) avisar(context, tr('copiado'));
  }

  Future<void> _mudarTextos() async {
    final plano = await Api.getPlan(widget.id).onError<ApiError>((e, _) {
      if (mounted) avisar(context, e.message);
      return null;
    });
    if (plano == null || !mounted) return;
    await _player?.pause();
    if (!mounted) return;
    if (await abrir<bool>(context, AdjustScreen(jobId: widget.id, plan: plano)) ?? false) await _perguntar();
  }

  Future<void> _pedirMudanca() async {
    final campo = TextEditingController();
    final texto = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('pedirMudanca'), style: titulo(25)),
          const SizedBox(height: 7),
          Text(tr('pedirMudancaTexto'), style: const TextStyle(fontSize: 15.5, height: 1.4, color: Cores.suave)),
          const SizedBox(height: 15),
          TextField(
            controller: campo,
            autofocus: true,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(fillColor: Cores.fundoEscuro, hintText: tr('pedirMudancaDica'), hintMaxLines: 2),
          ),
          const SizedBox(height: 16),
          BotaoGrande(tr('copiarPedido'),
              icone: Icons.content_copy_rounded, aoTocar: () => Navigator.pop(c, campo.text.trim())),
        ]),
      ),
    );
    if (texto != null && texto.isNotEmpty) await _copiar(tr('pedidoMudanca', {'id': widget.id, 'o': texto}));
  }

  Future<File?> _arquivoFinal() async {
    final f = Store.videoFile(widget.id);
    try {
      return f.existsSync() ? f : await Api.download('/jobs/${widget.id}/video', f);
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.message);
      return null;
    }
  }

  Future<void> _salvarNaGaleria() async {
    final f = await _arquivoFinal();
    if (f == null) return;
    try {
      if (!await Gal.hasAccess()) await Gal.requestAccess();
      await Gal.putVideo(f.path, album: 'Vixya');
      if (mounted) avisar(context, tr('salvoGaleria'));
    } on GalException {
      if (mounted) avisar(context, tr('galeriaFalhou'));
    }
  }

  Future<void> _compartilhar() async {
    final f = await _arquivoFinal();
    if (f != null) await Share.shareXFiles([XFile(f.path)]);
  }

  Future<void> _apagar() async {
    if (!await confirmar(context, tr('apagarVideoPergunta'), tr('apagar'))) return;
    try {
      await Store.deleteJob(_job!);
      if (mounted) Navigator.pop(context);
    } on ApiError catch (e) {
      if (mounted) avisar(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final j = _job;
    if (j == null) return const Scaffold();
    final app = Store.profile(j.projectId);
    return Scaffold(
      appBar: AppBar(actions: [
        AppIcon(app, size: 36),
        PopupMenuButton<void>(
          color: Cores.cartao,
          icon: const Icon(Icons.more_vert_rounded),
          itemBuilder: (_) => [PopupMenuItem(onTap: _apagar, child: Text(tr('apagarVideo')))],
        ),
      ]),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
          child: switch (j.state) {
            'WAITING_SCRIPT' => _esperandoRoteiro(j, app),
            'WAITING_APPROVAL' || 'COMPLETED' => _video(j, app),
            'FAILED' => _falhou(j),
            _ => _montando(j, app),
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- cada estado
  Widget _esperandoRoteiro(Job j, AppProfile? app) {
    final pedido = tr('pedidoRoteiro', {'n': app?.name ?? tr('videoAvulso').toLowerCase(), 'id': j.id});
    Widget passo(IconData i, String t, String s, {required bool feito, bool agora = false, Widget? extra, bool fim = false}) =>
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Column(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: agora ? Cores.destaque : feito ? const Color(0xFFA6DDB8) : Cores.cartao),
                child: Icon(i, size: 24, color: agora || feito ? Cores.preto : Cores.suave),
              ),
              if (!fim)
                Expanded(child: Container(width: 3, margin: const EdgeInsets.symmetric(vertical: 5), color: Cores.linha)),
            ]),
            const SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3, bottom: 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  Text(s, style: const TextStyle(fontSize: 15, height: 1.4, color: Cores.suave)),
                  ?extra,
                ]),
              ),
            ),
          ]),
        );
    return ListView(children: [
      Text(tr('recebiTudo'), style: titulo(34)),
      const SizedBox(height: 9),
      Text(tr('recebiTudoTexto'), style: const TextStyle(fontSize: 16.5, height: 1.4, color: Cores.suave)),
      const SizedBox(height: 26),
      passo(Icons.check_rounded, tr('passoEnviado'), tr('passoEnviadoTexto'), feito: true),
      passo(
        Icons.edit_note_rounded,
        tr('passoRoteiro'),
        tr('passoRoteiroTexto'),
        feito: false,
        agora: true,
        extra: Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Cores.cartao, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('“$pedido”', style: const TextStyle(fontSize: 16.5, height: 1.35, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            BotaoGrande(tr('copiarPedido'), icone: Icons.content_copy_rounded, aoTocar: () => _copiar(pedido)),
          ]),
        ),
      ),
      passo(Icons.movie_rounded, tr('passoPrevia'), tr('passoPreviaTexto'), feito: false, fim: true),
    ]);
  }

  Widget _montando(Job j, AppProfile? app) {
    final posicao = (_status['queue_position'] as num?)?.toInt() ?? 0;
    final pct = (_status['progress'] as num?)?.toInt() ?? 0;
    final (t, s) = switch (j.state) {
      'QUEUED' when _status['wait_reason'] != null => (tr('naFila'), tr('esperandoServidor')),
      'QUEUED' => (tr('naFila'), posicao > 1 ? tr('naFilaPosicao', {'pos': '$posicao'}) : tr('podeFechar')),
      'RENDERING' => (tr('montando'), tr('podeFechar')),
      _ => (tr('olhandoTelas'), tr('podeFechar')),
    };
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Cover(job: j, cor: app?.cores ?? '', width: 172),
      const SizedBox(height: 30),
      Text(j.state == 'RENDERING' && pct > 0 ? '$t, $pct%' : t, textAlign: TextAlign.center, style: titulo(26)),
      const SizedBox(height: 14),
      SizedBox(
        width: 230,
        child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: LinearProgressIndicator(
                minHeight: 9, value: j.state == 'RENDERING' && pct > 0 ? pct / 100 : null)),
      ),
      const SizedBox(height: 16),
      Text(_erro ?? s, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.4, color: Cores.suave)),
    ]);
  }

  Widget _video(Job j, AppProfile? app) {
    final p = _player;
    final tocavel = p != null && p.value.isInitialized;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text(tr(j.pronto ? 'videoPronto' : 'ficouAssim'), style: titulo(32))),
        if (j.duration != null)
          Text(tr('segundos', {'n': '${j.duration!.round()}'}), style: const TextStyle(fontSize: 15, color: Cores.suave)),
      ]),
      const SizedBox(height: 12),
      Expanded(
        child: Center(
          child: AspectRatio(
            aspectRatio: tocavel ? p.value.aspectRatio : 9 / 16,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: GestureDetector(
                onTap: tocavel ? () => p.value.isPlaying ? p.pause() : p.play() : null,
                child: Stack(fit: StackFit.expand, children: [
                  if (tocavel) VideoPlayer(p) else LayoutBuilder(builder: (_, c) => Cover(job: j, cor: app?.cores ?? '', width: c.maxWidth)),
                  if (tocavel)
                    ValueListenableBuilder(
                      valueListenable: p,
                      builder: (_, v, _) => AnimatedOpacity(
                        duration: const Duration(milliseconds: 180),
                        opacity: v.isPlaying ? 0 : 1,
                        child: const _BotaoTocar(),
                      ),
                    )
                  else if (_erro == null)
                    const Center(child: CircularProgressIndicator())
                  else
                    const _BotaoTocar(),
                ]),
              ),
            ),
          ),
        ),
      ),
      if (_erro != null)
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_erro!, style: const TextStyle(fontSize: 14.5, color: Cores.erro))),
      const SizedBox(height: 16),
      if (j.pronto) ...[
        BotaoGrande(tr('salvarGaleria'), icone: Icons.download_rounded, aoTocar: _salvarNaGaleria),
        const SizedBox(height: 10),
        SizedBox(
            width: double.infinity, child: BotaoSecundario(tr('compartilhar'), Icons.share_rounded, _compartilhar)),
      ] else ...[
        BotaoGrande(tr('gostei'),
            icone: Icons.check_rounded,
            progresso: _ocupado ? 1 : null,
            aoTocar: () => _agir(() => Api.approve(j.id))),
        const SizedBox(height: 10),
        Row(spacing: 10, children: [
          Expanded(child: BotaoSecundario(tr('mudarTextos'), Icons.edit_rounded, _mudarTextos)),
          Expanded(child: BotaoSecundario(tr('pedirMudanca'), Icons.chat_bubble_rounded, _pedirMudanca)),
        ]),
      ],
    ]);
  }

  Widget _falhou(Job j) => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.error_outline_rounded, size: 62, color: Cores.erro),
        const SizedBox(height: 18),
        Text(tr('naoDeuCerto'), style: titulo(28)),
        const SizedBox(height: 12),
        Text((_status['error'] as String?) ?? _erro ?? '',
            textAlign: TextAlign.center,
            maxLines: 8,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, height: 1.4, color: Cores.suave)),
        const SizedBox(height: 28),
        if (j.files)
          BotaoGrande(tr('tentarDeNovo'),
              icone: Icons.refresh_rounded,
              progresso: _ocupado ? 1 : null,
              aoTocar: () => _agir(() => Api.requestVersion(j.id)))
        else // sem os arquivos no servidor, tentar de novo falharia igual
          BotaoGrande(tr('novoVideo'),
              icone: Icons.add_rounded,
              aoTocar: () => Navigator.pushReplacement(context,
                  MaterialPageRoute<void>(builder: (_) => NewVideoScreen(app: Store.profile(j.projectId))))),
      ]);
}

class _BotaoTocar extends StatelessWidget {
  const _BotaoTocar();
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 66,
          height: 66,
          decoration: const BoxDecoration(
              color: Color(0xF2FFFFFF), shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 18)]),
          child: const Icon(Icons.play_arrow_rounded, size: 42, color: Cores.preto),
        ),
      );
}
