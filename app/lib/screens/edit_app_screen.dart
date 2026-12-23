import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';

/// Cadastro do app: o que o Claude lê antes de escrever o roteiro.
class EditAppScreen extends StatefulWidget {
  final AppProfile? app; // null = novo
  const EditAppScreen({super.key, this.app});
  @override
  State<EditAppScreen> createState() => _EditAppScreenState();
}

class _EditAppScreenState extends State<EditAppScreen> {
  late final AppProfile _app = AppProfile.fromJson(widget.app?.toJson() ?? {});
  late final _nome = TextEditingController(text: _app.name);
  late final _serve = TextEditingController(text: _app.descricao);
  late final _faz = TextEditingController(text: _app.funcionalidades);
  late final _quem = TextEditingController(text: _app.publico);
  late final _diferente = TextEditingController(text: _app.diferenciais);
  late final _frase = TextEditingController(text: _app.cta);
  bool _salvando = false;

  // a cor pinta o cartão no app e as setas, círculos e caixas do vídeo; a 1ª é a padrão
  static const _paleta = [
    '#FACC15', '#F97316', '#EF4444', '#8B5E3C', '#D8C29D', //
    '#4ADE80', '#15803D', '#3B82F6', '#8B5CF6', '#111827',
  ];

  @override
  void dispose() {
    for (final c in [_nome, _serve, _faz, _quem, _diferente, _frase]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _trocarIcone() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512);
    if (x == null) return;
    final nome = '${DateTime.now().millisecondsSinceEpoch}.png';
    final destino = Store.iconFile(nome);
    await destino.parent.create(recursive: true);
    await File(x.path).copy(destino.path);
    if (mounted) setState(() => _app.icone = nome);
  }

  Future<void> _salvar() async {
    if (_nome.text.trim().isEmpty || _serve.text.trim().isEmpty) return avisar(context, tr('faltaNome'));
    setState(() => _salvando = true);
    _app
      ..name = _nome.text.trim()
      ..descricao = _serve.text.trim()
      ..funcionalidades = _faz.text.trim()
      ..publico = _quem.text.trim()
      ..diferenciais = _diferente.text.trim()
      ..cta = _frase.text.trim();
    try {
      await Store.saveProfile(_app);
      if (!mounted) return;
      avisar(context, tr('salvo'));
      Navigator.pop(context);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      avisar(context, e.message);
    }
  }

  Future<void> _apagar() async {
    if (!await confirmar(context, tr('apagarAppPergunta', {'n': _app.name}), tr('apagar'))) return;
    await Store.removeProfile(_app.projectId);
    if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
  }

  Widget _campo(String rotulo, TextEditingController c, {String? dica, int linhas = 1}) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(rotulo), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: c,
            onChanged: (_) => setState(() {}),
            minLines: linhas,
            maxLines: linhas + 2,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 16.5),
            decoration: InputDecoration(hintText: dica == null ? null : tr(dica), hintMaxLines: 2),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final novo = widget.app == null;
    final falta = _nome.text.trim().isEmpty || _serve.text.trim().isEmpty;
    final cor = _app.cores.isEmpty ? _paleta.first : _app.cores.toUpperCase();
    return Scaffold(
      appBar: AppBar(title: Text(tr(novo ? 'novoApp' : 'editarApp'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 6, 20, 24), children: [
        Row(children: [
          AppIcon(AppProfile(name: _nome.text, icone: _app.icone), size: 68),
          const SizedBox(width: 8),
          TextButton.icon(
              onPressed: _trocarIcone, icon: const Icon(Icons.image_rounded, size: 20), label: Text(tr('trocarIcone'))),
        ]),
        _campo('pNome', _nome),
        _campo('pServe', _serve, dica: 'pServeDica', linhas: 2),
        _campo('pFaz', _faz, dica: 'pFazDica', linhas: 2),
        _campo('pQuem', _quem, dica: 'pQuemDica'),
        _campo('pDiferente', _diferente, dica: 'pDiferenteDica', linhas: 2),
        _campo('pFrase', _frase, dica: 'pFraseDica'),
        const SizedBox(height: 24),
        Text(tr('pCor'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
        Text(tr('pCorTexto'), style: const TextStyle(fontSize: 14.5, color: Cores.suave)),
        const SizedBox(height: 14),
        Wrap(spacing: 14, runSpacing: 14, children: [
          for (final c in {..._paleta, cor})
            GestureDetector(
              onTap: () => setState(() => _app.cores = c),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                    color: corDaMarca(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: c == cor ? Cores.creme : Cores.linha, width: c == cor ? 3.5 : 1.5)),
                child: c == cor
                    ? Icon(Icons.check_rounded, color: corDaMarca(c).computeLuminance() > .4 ? Cores.preto : Cores.creme)
                    : null,
              ),
            ),
        ]),
        if (!novo) ...[
          const SizedBox(height: 26),
          Center(
              child: TextButton(
                  onPressed: _apagar, child: Text(tr('apagarApp'), style: const TextStyle(color: Cores.erro)))),
        ],
      ]),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 14),
        child: BotaoGrande(tr('salvar'), apagado: falta, progresso: _salvando ? 1 : null, aoTocar: _salvar),
      ),
    );
  }
}
