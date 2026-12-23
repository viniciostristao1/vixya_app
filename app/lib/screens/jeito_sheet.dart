import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';

/// Abre "Jeito do vídeo". Devolve as escolhas e a gravação de voz, ou null se nada mudou.
Future<(Jeito, File?)?> mostrarJeito(BuildContext context, Jeito jeito, File? voz) => showModalBottomSheet(
    context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => _JeitoSheet(jeito.copy(), voz));

class _JeitoSheet extends StatefulWidget {
  final Jeito jeito;
  final File? voz;
  const _JeitoSheet(this.jeito, this.voz);
  @override
  State<_JeitoSheet> createState() => _JeitoSheetState();
}

class _JeitoSheetState extends State<_JeitoSheet> {
  late final Jeito j = widget.jeito;
  late File? _voz = widget.voz;
  AudioRecorder? _gravador;
  Timer? _relogio;
  int _segundos = 0;
  bool _mais = false;

  @override
  void dispose() {
    _relogio?.cancel();
    _gravador?.dispose();
    super.dispose();
  }

  Future<void> _gravar() async {
    final g = _gravador ??= AudioRecorder();
    if (!await g.hasPermission()) {
      if (mounted) avisar(context, tr('semMicrofone'));
      return;
    }
    await Store.envios.create(recursive: true);
    await g.start(const RecordConfig(), path: '${Store.envios.path}/voz_${DateTime.now().millisecondsSinceEpoch}.m4a');
    setState(() {
      _segundos = 0;
      _relogio = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _segundos++));
    });
  }

  Future<void> _parar() async {
    _relogio?.cancel();
    final caminho = await _gravador?.stop();
    if (!mounted) return;
    setState(() {
      _relogio = null;
      if (caminho != null) _voz = File(caminho);
    });
  }

  Future<void> _pronto() async {
    if (_relogio != null) await _parar();
    if (j.voice == 'mine' && _voz == null) j.voice = 'none';
    if (mounted) Navigator.pop(context, (j, _voz));
  }

  Widget _grupo(String nome, Widget child) => Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(nome), style: const TextStyle(fontSize: 14.5, color: Cores.suave)),
          const SizedBox(height: 9),
          child,
        ]),
      );

  Widget _formato(String valor, String nome, double w, double h) {
    final on = j.aspect == valor;
    return Expanded(
      child: Material(
        color: on ? Cores.destaque : Cores.fundoEscuro,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => j.aspect = valor),
          child: SizedBox(
            height: 84,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              SizedBox(
                height: 34,
                child: Center(
                  child: Container(
                    width: w,
                    height: h,
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: on ? Cores.preto : Cores.creme, width: 2.2)),
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Text(tr(nome),
                  style:
                      TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: on ? Cores.preto : Cores.creme)),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('jeito'), style: titulo(26)),
                _grupo(
                  'voz',
                  Escolha(
                      opcoes: {'ai': tr('vozIA'), 'mine': tr('vozMinha'), 'none': tr('vozNenhuma')},
                      valor: j.voice,
                      aoMudar: (v) => setState(() => j.voice = v)),
                ),
                if (j.voice == 'mine')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(children: [
                      TextButton.icon(
                        onPressed: _relogio == null ? _gravar : _parar,
                        icon: Icon(_relogio == null ? Icons.mic_rounded : Icons.stop_circle_rounded),
                        label: Text(_relogio != null
                            ? tr('pararGravacao', {'n': '$_segundos'})
                            : tr(_voz == null ? 'gravarVoz' : 'gravarDeNovo')),
                      ),
                      if (_voz != null && _relogio == null)
                        const Icon(Icons.check_circle_rounded, color: Color(0xFFA6DDB8), size: 22),
                    ]),
                  ),
                _grupo(
                  'musica',
                  Escolha(
                      opcoes: Jeito.musicas.map((k, v) => MapEntry(k, tr(v))),
                      valor: j.music,
                      aoMudar: (v) => setState(() => j.music = v)),
                ),
                _grupo(
                  'formato',
                  Row(spacing: 10, children: [
                    _formato('9:16', 'emPe', 19, 33),
                    _formato('1:1', 'quadrado', 27, 27),
                    _formato('16:9', 'deitado', 37, 21),
                  ]),
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('efeitos'), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
                  subtitle: Text(tr('efeitosTexto'), style: const TextStyle(fontSize: 14, color: Cores.suave)),
                  value: j.efeitos,
                  onChanged: (v) => setState(() => j.efeitos = v),
                ),
                if (!_mais)
                  TextButton.icon(
                      onPressed: () => setState(() => _mais = true),
                      icon: const Icon(Icons.expand_more_rounded),
                      label: Text(tr('maisOpcoes')))
                else ...[
                  _grupo(
                    'estilo',
                    Escolha(
                        opcoes: {
                          'auto': tr('estiloAuto'),
                          'dinamico': tr('estiloDinamico'),
                          'minimalista': tr('estiloMinimalista'),
                          'tutorial': tr('estiloTutorial'),
                          'hook_viral': tr('estiloViral'),
                          'oferta': tr('estiloOferta'),
                        },
                        valor: j.style,
                        aoMudar: (v) => setState(() => j.style = v)),
                  ),
                  _grupo(
                    'velocidade',
                    Escolha(
                        opcoes: {.75: tr('lenta'), 1.0: tr('normal'), 1.5: tr('rapida')},
                        valor: j.speed,
                        aoMudar: (v) => setState(() => j.speed = v)),
                  ),
                  _grupo(
                    'legendaEm',
                    Escolha(
                        opcoes: {for (final l in AppLanguage.values) l.code: l.label},
                        valor: j.lang,
                        aoMudar: (v) => setState(() => j.lang = v)),
                  ),
                ],
              ]),
            ),
          ),
          Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: BotaoGrande(tr('pronto'), aoTocar: _pronto)),
        ]),
      );
}
