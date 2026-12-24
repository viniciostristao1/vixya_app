import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:video_player/video_player.dart';

import '../celular.dart';
import '../corte/fita.dart';
import '../corte/moldura.dart';
import '../corte/motor.dart';
import '../corte/projeto.dart';
import '../corte/quadros.dart';
import '../corte/tocador.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import '../widgets/quadro_de.dart';
import 'save_cut_sheet.dart';

/// Abre os vídeos escolhidos, avisando dos que este aparelho não lê.
Future<List<Fonte>> abrirFontes(BuildContext context, List<Midia> midias) async {
  final fontes = <Fonte>[];
  for (final m in midias) {
    try {
      fontes.add(await Motor.atual.abrir(m.uri, m.nome));
    } on MotorErro {
      if (context.mounted) avisar(context, tr('naoAbre'));
    }
  }
  return fontes;
}

/// Cortar um vídeo do celular: a fita corre debaixo da agulha, e os botões agem onde ela está.
class CutScreen extends StatefulWidget {
  final Projeto projeto;

  /// Só escolher os pedaços e devolver o projeto (a gravação antes de enviar, a cena de um vídeo).
  final bool soAparar;
  const CutScreen(this.projeto, {super.key, this.soAparar = false});
  @override
  State<CutScreen> createState() => _CutScreenState();
}

class _CutScreenState extends State<CutScreen> with SingleTickerProviderStateMixin {
  late Projeto _p = widget.projeto;
  late final Tocador _tocador = Tocador(this, _p)..addListener(_ouvir);
  final _quadros = Quadros();
  final _voltas = <(Projeto, double)>[]; // para desfazer
  (Projeto, double)? _antesDePuxar;
  final _fundos = <String, ui.Image?>{}; // um quadro de cada vídeo: o fundo e a espera
  Object? _visto;
  String? _aviso;
  Timer? _fimDoAviso, _passo;

  @override
  void initState() {
    super.initState();
    // deitado, os botões não cabem e o vídeo some
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    _carregarFundos();
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(const []); // as outras telas viram com o celular
    _fimDoAviso?.cancel();
    _passo?.cancel();
    _tocador.dispose();
    _quadros.dispose();
    for (final i in _fundos.values) {
      i?.dispose();
    }
    super.dispose();
  }

  /// O tocador avisa a cada quadro; a tela só se refaz quando muda algo que não é a agulha.
  void _ouvir() {
    final agora = (_tocador.player, _tocador.atual, _tocador.tocando, _tocador.naoToca);
    if (agora == _visto || !mounted) return;
    setState(() => _visto = agora);
  }

  Future<void> _carregarFundos() async {
    for (final t in _p.trechos) {
      if (_fundos.containsKey(t.fonte.uri)) continue;
      _fundos[t.fonte.uri] = null;
      final img = await Motor.atual.quadro(t.fonte, t.ini);
      if (!mounted) return img?.dispose();
      setState(() => _fundos[t.fonte.uri] = img);
    }
  }

  // ---------------------------------------------------------------- mudanças
  /// Diz algo na linha de dica: um aviso flutuante cobriria justo os botões.
  void _dizer(String texto) {
    HapticFeedback.heavyImpact();
    _fimDoAviso?.cancel();
    _fimDoAviso = Timer(const Duration(seconds: 4), () => setState(() => _aviso = null));
    setState(() => _aviso = texto);
  }

  void _por(Projeto p, double? agulha) {
    setState(() {
      _p = p;
      _aviso = null;
    });
    _tocador.projeto = p;
    if (agulha != null) _tocador.irPara(agulha);
    if (!widget.soAparar) Store.guardarCorte(p);
    _carregarFundos();
  }

  /// Troca o projeto, guardando o anterior. Sem [novo], explica por que não deu.
  void _mudar(Projeto? novo, {double? agulha, String seNao = 'leveAgulha'}) {
    if (novo == null) return _dizer(tr(seNao));
    HapticFeedback.mediumImpact();
    _voltas.add((_p, _tocador.t));
    _por(novo, agulha);
  }

  void _desfazer() {
    final (p, t) = _voltas.removeLast();
    _por(p, t);
  }

  void _puxar(Projeto p, {required bool soltou}) {
    _antesDePuxar ??= (_p, _tocador.t);
    if (soltou) {
      _voltas.add(_antesDePuxar!);
      _antesDePuxar = null;
      return _por(p, null);
    }
    setState(() => _p = p); // o tocador só fica sabendo no fim: até lá mostra a ponta
  }

  void _apagar() {
    final i = _tocador.atual;
    _mudar(_p.apagar(i), agulha: _p.inicioDe(i), seNao: 'dividaAntes');
  }

  void _dividir() {
    final novo = _p.dividir(_tocador.t);
    _mudar(novo, agulha: _tocador.t);
  }

  Future<void> _juntar() async {
    _tocador.pausar();
    final midias = await Celular.escolher(varios: true);
    if (!mounted) return;
    final fontes = await abrirFontes(context, midias);
    if (fontes.isEmpty || !mounted) return;
    final fim = _p.duracao;
    _mudar(fontes.fold<Projeto>(_p, (p, f) => p.juntar(f)), agulha: fim + .01);
  }

  Future<void> _foto() async {
    _tocador.pausar();
    final (i, s) = _p.onde(_tocador.t);
    final f = _p.trechos[i].fonte;
    try {
      final (_, jpg) = await Motor.atual.quadros(f, [s], f.tamanho).first;
      await Gal.putImageBytes(jpg, album: 'Vixya');
      _dizer(tr('fotoSalva'));
    } catch (_) {
      if (mounted) _dizer(tr('galeriaFalhou'));
    }
  }

  // ---------------------------------------------------------------- folhas de opções
  /// Folha baixa, sem escurecer: o vídeo muda atrás enquanto a pessoa escolhe.
  Future<void> _opcoes(String nome, Widget Function(void Function(Projeto) por) corpo) async {
    _tocador.pausar();
    final antes = _p, t = _tocador.t;
    await folha<void>(
      context,
      nome,
      (_) => StatefulBuilder(builder: (_, refazer) => corpo((p) {
            _por(p, null);
            refazer(() {});
          })),
      escurece: false,
    );
    if (_p != antes) _voltas.add((antes, t));
    if (mounted) setState(() {});
  }

  void _escolherFormato() => _opcoes(
        'formato',
        (por) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 14),
          EscolhaDeFormato(
            opcoes: {
              Formato.original: (tr('original'), _p.trechos.first.fonte.tamanho.aspectRatio.clamp(.5, 2)),
              Formato.emPe: (tr('emPe'), 9 / 16),
              Formato.quadrado: (tr('quadrado'), 1),
              Formato.deitado: (tr('deitado'), 16 / 9),
            },
            valor: _p.formato,
            aoMudar: (v) => por(_p.com(formato: v)),
          ),
          if (_p.formato != Formato.original)
            Grupo(
              'comoEncaixa',
              Escolha(
                  opcoes: {false: tr('cortarBordas'), true: tr('mostrarInteiro')},
                  valor: _p.inteiro,
                  aoMudar: (v) => por(_p.com(inteiro: v))),
            ),
          const SizedBox(height: 8),
        ]),
      );

  void _escolherVelocidade() => _opcoes(
        'velocidade',
        (por) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Escolha(
              opcoes: {.5: '0,5x', 1.0: '1x', 1.25: '1,25x', 1.5: '1,5x', 2.0: '2x'},
              valor: _p.velocidade,
              aoMudar: (v) => por(_p.com(velocidade: v))),
        ),
      );

  void _escreverTitulo() {
    final campo = TextEditingController(text: _p.titulo);
    _opcoes(
      'tituloVideo',
      (por) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 14),
        TextField(
          controller: campo,
          autofocus: true,
          minLines: 1,
          maxLines: 3,
          maxLength: 90,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (v) => por(_p.com(titulo: v.trim())),
          decoration: InputDecoration(fillColor: Cores.fundoEscuro, hintText: tr('tituloDica'), counterText: ''),
        ),
        const SizedBox(height: 12),
        Escolha(
            opcoes: {false: tr('emCima'), true: tr('embaixo')},
            valor: _p.tituloEmbaixo,
            aoMudar: (v) => por(_p.com(tituloEmbaixo: v))),
      ]),
    );
  }

  void _escolherOrdem() {
    if (_p.trechos.length < 2) return _dizer(tr('ordemPede'));
    _opcoes(
      'ordem',
      (por) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 6),
        Text(tr('ordemTexto'), style: const TextStyle(fontSize: 15, color: Cores.suave)),
        const SizedBox(height: 12),
        SizedBox(
          height: 128,
          child: ReorderableListView(
            scrollDirection: Axis.horizontal,
            proxyDecorator: (c, _, _) => Material(color: Colors.transparent, child: c),
            onReorderItem: (de, para) => por(_p.mover(de, para)),
            children: [
              for (final (i, t) in _p.trechos.indexed)
                Padding(
                  key: ObjectKey(t),
                  padding: const EdgeInsets.only(right: 10),
                  child: SizedBox(
                    width: 92,
                    child: Column(children: [
                      Expanded(
                        child: ClipRRect(borderRadius: BorderRadius.circular(14), child: QuadroDe(t.fonte, t.ini)),
                      ),
                      const SizedBox(height: 5),
                      Text('${i + 1}  ·  ${relogio(t.dur)}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ]),
    );
  }

  Future<void> _irParaMinuto() async {
    _tocador.pausar();
    final campo = TextEditingController();
    final texto = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('irPara')),
        content: TextField(
          controller: campo,
          autofocus: true,
          keyboardType: TextInputType.datetime,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          decoration: const InputDecoration(fillColor: Cores.fundoEscuro, hintText: '12:34'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c, campo.text), child: Text(tr('ir')))],
      ),
    );
    if (segundosDe(texto ?? '') case final s?) _tocador.irPara(s);
  }

  Future<void> _salvar() async {
    _tocador.pausar();
    if (widget.soAparar) return Navigator.pop(context, _p);
    final saiu = await showModalBottomSheet<bool>(
        context: context, isScrollControlled: true, enableDrag: false, builder: (_) => SaveCutSheet(_p));
    if (saiu == true && mounted) Navigator.pop(context);
  }

  // ---------------------------------------------------------------- tela
  Widget _palco() => LayoutBuilder(builder: (context, c) {
        final tela = applyBoxFit(BoxFit.contain, _p.saida(), c.biggest).destination;
        final f = _p.trechos[_tocador.atual.clamp(0, _p.trechos.length - 1)].fonte;
        final janela = _p.encaixe(f, tela);
        final sobra = Offset(janela.width - tela.width, janela.height - tela.height);
        final enquadra = !_p.inteiro && (sobra.dx > 1 || sobra.dy > 1);
        final player = _tocador.player;
        return Center(
          child: GestureDetector(
            onTap: () => _tocador.tocando ? _tocador.pausar() : _tocador.tocar(),
            // enquadrar: o vídeo anda com o dedo, no único lado em que passa da tela
            onPanStart: enquadra ? (_) => _voltas.add((_p, _tocador.t)) : null,
            onPanUpdate: enquadra
                ? (d) => setState(() => _p = _p.com(
                    foco: (_p.foco - 2 * (sobra.dx > sobra.dy ? d.delta.dx / sobra.dx : d.delta.dy / sobra.dy))
                        .clamp(-1.0, 1.0)))
                : null,
            onPanEnd: enquadra ? (_) => _por(_p, null) : null,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox.fromSize(
                size: tela,
                child: Stack(children: [
                  const Positioned.fill(child: ColoredBox(color: Colors.black)),
                  Positioned.fromRect(
                    rect: janela,
                    child: player != null && player.value.isInitialized
                        ? VideoPlayer(player)
                        : RawImage(image: _fundos[f.uri], fit: BoxFit.fill),
                  ),
                  Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: Moldura(_p, f, _fundos[f.uri])))),
                  if (_tocador.naoToca) Center(child: Text(tr('naoAbre'), textAlign: TextAlign.center)),
                ]),
              ),
            ),
          ),
        );
      });

  Widget _passinho(IconData i, double quanto) => GestureDetector(
        onTap: () => _tocador.irPara(_tocador.t + quanto),
        onLongPressStart: (_) => _passo =
            Timer.periodic(const Duration(milliseconds: 80), (_) => _tocador.irPara(_tocador.t + quanto)),
        onLongPressEnd: (_) => _passo?.cancel(),
        child: SizedBox(width: 48, height: 48, child: Icon(i, size: 30, color: Cores.creme)),
      );

  Widget _tempo() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          SizedBox(
            width: 64,
            child: IconButton(
              onPressed: () => _tocador.tocando ? _tocador.pausar() : _tocador.tocar(),
              icon: Icon(_tocador.tocando ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 36, color: Cores.destaque),
            ),
          ),
          const Spacer(),
          _passinho(Icons.chevron_left_rounded, -.1),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: _irParaMinuto,
            child: ListenableBuilder(
              listenable: _tocador,
              builder: (_, _) => Text(relogio(_tocador.t, decimo: true),
                  key: const Key('agulha'),
                  style: const TextStyle(
                      fontSize: 21, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
            ),
          ),
          _passinho(Icons.chevron_right_rounded, .1),
          const Spacer(),
          SizedBox(
            width: 64,
            child: Text(relogio(_p.duracaoFinal, decimo: _p.duracaoFinal < 60),
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Cores.suave)),
          ),
        ]),
      );

  Widget _dica() {
    final i = _tocador.atual.clamp(0, _p.trechos.length - 1);
    final texto = _aviso ??
        (_antesDePuxar != null
            ? tr('dicaPonta', {'t': relogio(_p.trechos[i].dur, decimo: true)})
            : _p.trechos.length > 1
                ? tr('dicaPedaco', {'i': '${i + 1}', 'n': '${_p.trechos.length}', 't': relogio(_p.trechos[i].dur, decimo: true)})
                : _p.formato != Formato.original && !_p.inteiro
                    ? tr('dicaEnquadrar')
                    : tr('dicaFita'));
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(texto,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, height: 1.25, color: _aviso == null ? Cores.suave : Cores.destaque)),
        ),
      ),
    );
  }

  /// Um botão que divide a fileira com os vizinhos. O que ainda não serve fica apagado, no mesmo lugar.
  Widget _tecla(VoidCallback f, Color cor, {required double respiro, required bool apagada, required List<Widget> filhos}) =>
      Expanded(
        child: Opacity(
          opacity: apagada ? .45 : 1,
          child: Material(
            color: cor,
            borderRadius: BorderRadius.circular(17),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: f,
              child: Padding(
                // em celular baixo, os botões cedem espaço para o vídeo
                padding: EdgeInsets.symmetric(
                    horizontal: 3, vertical: MediaQuery.sizeOf(context).height < 700 ? respiro - 4 : respiro),
                child: Column(children: filhos),
              ),
            ),
          ),
        ),
      );

  /// O corte: age onde a agulha está.
  Widget _acao(IconData i, String nome, VoidCallback f, {bool apagada = false}) =>
      _tecla(f, Cores.cartao, respiro: 11, apagada: apagada, filhos: [
        Icon(i, size: 25, color: Cores.destaque),
        const SizedBox(height: 5),
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(13) * 2.3,
          child: Center(
            child: Text(tr(nome),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, height: 1.15, fontWeight: FontWeight.w600)),
          ),
        ),
      ]);

  /// As outras ferramentas, menores. Nome que não cabe encolhe, em vez de perder o fim.
  Widget _ferramenta(IconData i, String nome, VoidCallback f, {bool ligada = false, bool apagada = false}) {
    final tinta = ligada ? Cores.preto : Cores.creme;
    return _tecla(f, ligada ? Cores.destaque : Cores.fundoEscuro, respiro: 9, apagada: apagada, filhos: [
      Icon(i, size: 21, color: tinta),
      const SizedBox(height: 4),
      SizedBox(
        height: MediaQuery.textScalerOf(context).scale(13) * 1.25,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(tr(nome), style: TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w600, color: tinta)),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(actions: [
          IconButton(
              tooltip: tr('desfazer'),
              onPressed: _voltas.isEmpty ? null : _desfazer,
              icon: const Icon(Icons.undo_rounded, size: 26)),
          Padding(
            padding: const EdgeInsets.only(left: 6, right: 16),
            child: FilledButton(
              onPressed: _salvar,
              style: FilledButton.styleFrom(
                  textStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 16, fontWeight: FontWeight.w700)),
              child: Text(tr(widget.soAparar ? 'pronto' : 'salvar')),
            ),
          ),
        ]),
        body: SafeArea(
          child: Column(children: [
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: _palco())),
            const SizedBox(height: 4),
            _tempo(),
            ColoredBox(
              color: Cores.fundoEscuro,
              child: Fita(projeto: _p, tocador: _tocador, quadros: _quadros, aoPuxar: _puxar),
            ),
            _dica(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(spacing: 7, children: [
                _acao(Icons.first_page_rounded, 'comecaAqui',
                    () => _mudar(_p.comecarEm(_tocador.t), agulha: 0)),
                _acao(Icons.content_cut_rounded, 'dividir', _dividir),
                _acao(Icons.delete_rounded, 'apagarPedaco', _apagar, apagada: _p.trechos.length < 2),
                _acao(Icons.last_page_rounded, 'terminaAqui',
                    () => _mudar(_p.terminarEm(_tocador.t), agulha: _tocador.t)),
              ]),
            ),
            if (widget.soAparar)
              const SizedBox(height: 14)
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(spacing: 7, children: [
                  Row(spacing: 7, children: [
                    _ferramenta(Icons.crop_rounded, 'formato', _escolherFormato, ligada: _p.formato != Formato.original),
                    _ferramenta(Icons.title_rounded, 'tituloVideo', _escreverTitulo, ligada: _p.titulo.isNotEmpty),
                    _ferramenta(Icons.speed_rounded, 'velocidade', _escolherVelocidade, ligada: _p.velocidade != 1),
                    _ferramenta(_p.som ? Icons.volume_up_rounded : Icons.volume_off_rounded, _p.som ? 'comSom' : 'semSom',
                        () => _mudar(_p.com(som: !_p.som)), ligada: !_p.som),
                  ]),
                  Row(spacing: 7, children: [
                    _ferramenta(Icons.add_rounded, 'juntarVideo', _juntar),
                    _ferramenta(Icons.swap_horiz_rounded, 'ordem', _escolherOrdem, apagada: _p.trechos.length < 2),
                    _ferramenta(Icons.photo_camera_rounded, 'tirarFoto', _foto),
                  ]),
                ]),
              ),
          ]),
        ),
      );
}
