import 'package:flutter/material.dart';

import '../api.dart';
import '../config.dart';
import '../i18n.dart';
import '../theme.dart';
import '../versao.dart';
import '../widgets/pecas.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _endereco = TextEditingController(text: Config.backendUrl);
  final _codigo = TextEditingController(text: Config.token);
  bool? _conectado; // null = verificando
  bool _ia = false; // o servidor escreve o roteiro sozinho?
  bool _avancado = false;

  @override
  void initState() {
    super.initState();
    _verificar();
  }

  @override
  void dispose() {
    _endereco.dispose();
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _verificar() async {
    setState(() => _conectado = null);
    var ok = true;
    try {
      _ia = (await Api.health())['ia'] == true;
    } on ApiError {
      ok = false;
    }
    if (mounted) setState(() => _conectado = ok);
  }

  Future<void> _salvar() async {
    await Config.save(_endereco.text, _codigo.text);
    await _verificar();
  }

  Future<void> _voltarAoPadrao() async {
    await Config.clearSaved();
    await Config.refreshFromRemote(force: true);
    _endereco.text = Config.backendUrl;
    _codigo.text = Config.token;
    await _verificar();
  }

  Widget _bloco(String nome, List<Widget> filhos) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Cores.cartao, borderRadius: BorderRadius.circular(22)),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(tr(nome), style: titulo(19)), const SizedBox(height: 12), ...filhos]),
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 24), children: [
          Text(tr('abaAjustes'), style: titulo(35)),
          const SizedBox(height: 18),
          _bloco('comoFunciona', [
            for (final (i, t) in [
              (Icons.videocam_rounded, 'como1'),
              (Icons.edit_note_rounded, _ia ? 'como2IA' : 'como2'),
              (Icons.check_circle_rounded, 'como3'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(i, size: 22, color: Cores.destaque),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tr(t), style: const TextStyle(fontSize: 15.5, height: 1.4))),
                ]),
              ),
          ]),
          _bloco('idioma', [
            Escolha(
                opcoes: {for (final l in AppLanguage.values) l: l.label},
                valor: langCtrl.current.value,
                aoMudar: langCtrl.set),
          ]),
          _bloco('servidor', [
            Row(children: [
              Icon(
                  switch (_conectado) {
                    null => Icons.more_horiz_rounded,
                    true => Icons.check_circle_rounded,
                    false => Icons.cloud_off_rounded
                  },
                  size: 22,
                  color: switch (_conectado) {
                    null => Cores.suave,
                    true => const Color(0xFFA6DDB8),
                    false => Cores.erro
                  }),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(
                      tr(switch (_conectado) { null => 'verificando', true => 'conectado', false => 'semConexao' }),
                      style: const TextStyle(fontSize: 15.5, height: 1.4))),
              if (_conectado == false) TextButton(onPressed: _verificar, child: Text(tr('tentarDeNovo'))),
            ]),
            if (!_avancado)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => setState(() => _avancado = true),
                    child: Text(tr('avancado'), style: const TextStyle(color: Cores.suave))),
              )
            else ...[
              const SizedBox(height: 16),
              Text(tr('endereco'), style: const TextStyle(fontSize: 14.5, color: Cores.suave)),
              const SizedBox(height: 7),
              TextField(
                  controller: _endereco,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(fillColor: Cores.fundoEscuro)),
              const SizedBox(height: 14),
              Text(tr('codigoAcesso'), style: const TextStyle(fontSize: 14.5, color: Cores.suave)),
              const SizedBox(height: 7),
              TextField(
                  controller: _codigo,
                  obscureText: true,
                  decoration: const InputDecoration(fillColor: Cores.fundoEscuro)),
              const SizedBox(height: 8),
              Row(children: [
                TextButton(onPressed: _salvar, child: Text(tr('salvar'))),
                const Spacer(),
                TextButton(
                    onPressed: _voltarAoPadrao,
                    child: Text(tr('voltarPadrao'), style: const TextStyle(color: Cores.suave))),
              ]),
            ],
          ]),
          const SizedBox(height: 6),
          Center(
              child: Text(tr('versao', {'v': kVersao}), style: const TextStyle(fontSize: 14, color: Cores.suave))),
        ]),
      );
}
