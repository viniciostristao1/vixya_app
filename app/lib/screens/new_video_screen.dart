import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../api.dart';
import '../celular.dart';
import '../corte/motor.dart';
import '../corte/projeto.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import '../widgets/quadro_de.dart';
import 'apps_screen.dart';
import 'cut_screen.dart';
import 'gravar_sheet.dart';
import 'jeito_sheet.dart';
import 'video_screen.dart';

/// Novo vídeo: a frase, a mídia e pronto. O resto vem escolhido e mora em "Mudar".
class NewVideoScreen extends StatefulWidget {
  final AppProfile? app;
  final List<Midia> midias; // o que veio por "Compartilhar"
  const NewVideoScreen({super.key, required this.app, this.midias = const []});
  @override
  State<NewVideoScreen> createState() => _NewVideoScreenState();
}

class _NewVideoScreenState extends State<NewVideoScreen> {
  final _frase = TextEditingController();
  Projeto? _gravacao; // lida no lugar em que está; só vira arquivo na hora de enviar
  final _prints = <File>[];
  int _escolhidos = 0; // só cresce: tirar um print não pode dar o nome dele a outro
  File? _voz;
  Jeito _jeito = Store.jeito.copy();
  (String, double)? _andamento; // o que está fazendo e quanto já fez
  final _instalados = Celular.apps(); // já pedidos: "Gravar agora" responde na hora

  // o que vai para o servidor fica aqui: a galeria não olha esta pasta, então nada se duplica
  late final _pasta = Directory('${Store.envios.path}/novo_${DateTime.now().millisecondsSinceEpoch}');

  @override
  void initState() {
    super.initState();
    _usar(widget.midias);
  }

  @override
  void dispose() {
    _frase.dispose();
    super.dispose();
  }

  Future<void> _usar(List<Midia> midias) async {
    for (final m in midias) {
      if (m.video) {
        final fontes = await abrirFontes(context, [m]);
        if (fontes.isNotEmpty) _gravacao = Projeto.de(fontes.first);
      } else {
        // o nome aparece no roteiro: "print2.jpg" diz mais que o nome da galeria
        _prints.add(await Celular.copiar(m, File('${_pasta.path}/print${++_escolhidos}.${m.extensao}')));
      }
      if (!mounted) return;
      setState(() {});
    }
  }

  /// Abre o app da pessoa e grava enquanto ela usa. Ao voltar para cá, a gravação já está pronta e aparada.
  Future<void> _gravarTela() async {
    final pacote = await prepararGravacao(context, widget.app, _instalados);
    if (pacote == null || !mounted) return;
    try {
      // na pasta temporária: só o que for aparado e reduzido vai junto com o vídeo
      final r = await Celular.gravarTela(
          pacote: pacote, destino: File('${Store.temp}/tela_${DateTime.now().millisecondsSinceEpoch}.mp4'));
      if (r == null) return; // não deu a permissão
      final p = Projeto.daTela(await Motor.atual.abrir(r.uri, tr('gravacao')), r.util);
      if (!mounted) return;
      setState(() => _gravacao = p);
      avisar(context, tr('gravouTela'));
    } on Object {
      if (mounted) avisar(context, tr('gravacaoFalhou'));
    }
  }

  Future<void> _aparar() async {
    final p = await abrir<Projeto>(context, CutScreen(_gravacao!, soAparar: true));
    if (p != null && mounted) setState(() => _gravacao = p);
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

  bool get _temMidia => _gravacao != null || _prints.isNotEmpty;

  void _andar(String oQue, double quanto) {
    if (!mounted) return;
    final (antes, n) = _andamento ?? ('', 0);
    if (oQue != antes || (quanto - n).abs() >= .01) setState(() => _andamento = (oQue, quanto));
  }

  /// Aplica os cortes e deixa a gravação no tamanho em que o servidor trabalha: sobe mais rápido,
  /// e a VPS, que é pequena, tem menos vídeo para abrir.
  Future<File> _prepararGravacao(Projeto p) async {
    final f = File('${_pasta.path}/gravacao.mp4');
    _andar('preparando', 0);
    try {
      return await Motor.atual.exportar(p, f, saida: Saida.envio, aoAndar: (x) => _andar('preparando', x)).then((_) => f);
    } on MotorErro {
      final f0 = p.trechos.first.fonte;
      if (p.trechos.length > 1 || p.duracao < f0.duracao - .1) rethrow;
      return Celular.copiar(Midia(f0.uri, f0.nome), f); // sem corte, vai o original
    }
  }

  /// Sem print, a capa até o servidor ter a dele é um quadro da gravação.
  Future<void> _capa(String id) async {
    if (_gravacao case final p? when _prints.isEmpty) {
      final t = p.trechos.first, tamanho = t.fonte.tamanho * (360 / t.fonte.tamanho.width);
      try {
        final (_, jpg) = await Motor.atual.quadros(t.fonte, [t.ini + t.dur / 2], tamanho).first;
        await Store.capaDeEnvio(id, jpg);
      } catch (_) {/* o vídeo já foi mandado: a lista mostra o desenho padrão */}
    }
  }

  Future<void> _enviar() async {
    if (!_temMidia) return avisar(context, tr('faltaMidia'));
    FocusScope.of(context).unfocus();
    try {
      await Celular.telaAcesa(true);
      final gravacao = _gravacao == null ? null : await _prepararGravacao(_gravacao!);
      _andar('enviando', 0);
      final id = await Api.createJob(
        files: [?gravacao, ..._prints, if (_jeito.voice == 'mine') ?_voz],
        fields: {
          ..._jeito.campos,
          'objective': _frase.text.trim(),
          if (widget.app != null) 'project_id': widget.app!.projectId,
        },
        aoAndar: (x) => _andar('enviando', x),
      );
      await Store.addJob(id, projectId: widget.app?.projectId ?? '', objective: _frase.text, midia: _pasta);
      await _capa(id);
      if (mounted) {
        unawaited(Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => VideoScreen(id))));
      }
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _andamento = null);
      avisar(context, e is ApiError ? e.message : tr('corteFalhou'));
    } finally {
      await Celular.telaAcesa(false);
    }
  }

  Widget _adicionar(IconData icone, String texto, Future<void> Function() acao, {Color cor = Cores.destaque}) => Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Cores.suave, width: 1.6)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: acao,
          child: SizedBox(
            width: 92,
            height: Miniatura.altura,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icone, color: cor, size: 28),
              const SizedBox(height: 7),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(texto,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13.5, height: 1.25, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ideias = Store.ideasFor(widget.app).where((i) => i != _frase.text.trim()).take(3).toList();
    return PopScope(
      canPop: _andamento == null,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) avisar(context, tr('naoFeche'));
      },
      child: Scaffold(
        appBar: AppBar(actions: [
          Padding(padding: const EdgeInsets.only(right: 18), child: AppIcon(widget.app, size: 38)),
        ]),
        body: IgnorePointer(
          ignoring: _andamento != null,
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
                if (_gravacao case final p?) ...[
                  Miniatura(
                    rotulo: relogio(p.duracao),
                    aoTirar: () => setState(() => _gravacao = null),
                    aoTocar: _aparar,
                    child: QuadroDe(p.trechos.first.fonte, p.trechos.first.ini),
                  ),
                ] else ...[
                  _adicionar(Icons.fiber_manual_record_rounded, tr('gravarAgora'), _gravarTela, cor: Cores.erro),
                  _adicionar(Icons.video_library_rounded, tr('videoGaleria'), () async => _usar(await Celular.escolher())),
                ],
                for (final f in _prints)
                  Miniatura(aoTirar: () => setState(() => _prints.remove(f)), child: imagemLocal(f)),
                _adicionar(Icons.add_photo_alternate_rounded, tr('prints'),
                    () async => _usar(await Celular.escolher(video: false, varios: true))),
              ]),
            ),
            if (_gravacao != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                    onPressed: _aparar,
                    icon: const Icon(Icons.content_cut_rounded, size: 19),
                    label: Text(tr('aparar'))),
              ),
            const SizedBox(height: 14),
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
            switch (_andamento) {
              null => tr('fazerVideo'),
              ('enviando', >= .99) => tr('quaseLa'),
              (final oQue, final n) => tr(oQue, {'n': '${(n * 100).round()}'}),
            },
            apagado: !_temMidia,
            progresso: _andamento?.$2,
            aoTocar: _enviar,
          ),
        ),
      ),
    );
  }
}
