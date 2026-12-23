import 'dart:io';

import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../celular.dart';
import '../corte/motor.dart';
import '../corte/projeto.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';

/// Salvar o corte na galeria: um arquivo ou em partes. Fecha com true quando a pessoa terminou.
class SaveCutSheet extends StatefulWidget {
  final Projeto projeto;
  const SaveCutSheet(this.projeto, {super.key});
  @override
  State<SaveCutSheet> createState() => _SaveCutSheetState();
}

class _SaveCutSheetState extends State<SaveCutSheet> {
  int _parte = 0; // segundos de cada arquivo; 0 = um só
  Saida _saida = Saida.galeria;
  double? _andou; // salvando
  String? _erro;
  List<File> _prontos = [];

  @override
  void dispose() {
    for (final f in _prontos) {
      if (f.existsSync()) f.deleteSync(); // já estão na galeria
    }
    super.dispose();
  }

  List<Projeto> get _partes => _parte == 0 ? [widget.projeto] : widget.projeto.emPartes(_parte.toDouble());

  Future<void> _salvar() async {
    final partes = _partes, feitos = <File>[];
    setState(() {
      _andou = 0;
      _erro = null;
    });
    await Celular.telaAcesa(true);
    try {
      if (!await Gal.hasAccess(toAlbum: true)) await Gal.requestAccess(toAlbum: true);
      final hora = DateTime.now().millisecondsSinceEpoch;
      for (final (i, p) in partes.indexed) {
        final f = File('${Store.temp}/Vixya_$hora${partes.length > 1 ? '_${i + 1}' : ''}.mp4');
        feitos.add(f);
        await Motor.atual.exportar(p, f, saida: _saida, aoAndar: (x) {
          if (mounted) setState(() => _andou = (i + x) / partes.length);
        });
        await Gal.putVideo(f.path, album: 'Vixya');
      }
      _prontos = feitos;
    } on Object catch (e) {
      for (final f in feitos) {
        if (f.existsSync()) f.deleteSync();
      }
      if (e is! Parado) _erro = tr('corteFalhou');
    } finally {
      await Celular.telaAcesa(false);
      if (mounted) setState(() => _andou = null);
    }
  }

  Widget _escolhas() {
    final p = widget.projeto;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (p.duracaoFinal > 31)
        Grupo(
          'quantosArquivos',
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Escolha(
              opcoes: {
                0: tr('umSo'),
                for (final n in [30, 60, 90])
                  if (p.duracaoFinal > n + 1) n: tr('partesDe', {'n': '$n'}),
              },
              valor: _parte,
              aoMudar: (v) => setState(() => _parte = v),
            ),
            if (_parte > 0)
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Text(tr('daNVideos', {'n': '${_partes.length}'}),
                    style: const TextStyle(fontSize: 14.5, color: Cores.suave)),
              ),
          ]),
        ),
      Grupo(
        'qualidade',
        Escolha(
            opcoes: {Saida.galeria: tr('qualidadeBoa'), Saida.leve: tr('qualidadeLeve')},
            valor: _saida,
            aoMudar: (v) => setState(() => _saida = v)),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final salvando = _andou != null, pronto = _prontos.isNotEmpty;
    return PopScope(
      canPop: !salvando,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 16),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (pronto)
                  const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(Icons.check_circle_rounded, size: 30, color: Color(0xFFA6DDB8)),
                  ),
                Expanded(child: Text(tr(pronto ? 'salvoGaleria' : 'salvarCorte'), style: titulo(25))),
                Text(relogio(widget.projeto.duracaoFinal, decimo: widget.projeto.duracaoFinal < 60), style: const TextStyle(fontSize: 16, color: Cores.suave)),
              ]),
              if (pronto || salvando)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(tr(pronto ? 'salvoAlbum' : 'deixeAberto'),
                      style: const TextStyle(fontSize: 16, height: 1.4, color: Cores.suave)),
                )
              else
                _escolhas(),
              if (_erro case final e?)
                Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(e, style: const TextStyle(fontSize: 15, height: 1.35, color: Cores.erro))),
              const SizedBox(height: 22),
              if (pronto) ...[
                BotaoGrande(tr('compartilhar'),
                    icone: Icons.share_rounded,
                    aoTocar: () => Share.shareXFiles([for (final f in _prontos) XFile(f.path, mimeType: 'video/mp4')])),
                const SizedBox(height: 10),
                SizedBox(
                    width: double.infinity,
                    child: BotaoSecundario(tr('pronto'), Icons.check_rounded, () => Navigator.pop(context, true))),
              ] else ...[
                BotaoGrande(salvando ? tr('salvando', {'n': '${(_andou! * 100).round()}'}) : tr('salvarGaleria'),
                    icone: Icons.download_rounded, progresso: _andou, aoTocar: _salvar),
                if (salvando)
                  Center(
                    child: TextButton(
                        onPressed: Motor.atual.parar,
                        child: Text(tr('cancelar'), style: const TextStyle(color: Cores.suave))),
                  ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
