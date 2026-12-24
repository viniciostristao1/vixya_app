import 'package:flutter/material.dart';

import '../celular.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';

String _so(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// Antes de gravar: qual app o Vixya abre, e como se termina. Devolve o pacote dele, ou null se a pessoa desistiu.
/// O app é achado pelo nome do cadastro; se não der, ela escolhe uma vez e fica guardado.
Future<String?> prepararGravacao(BuildContext context, AppProfile? app, Future<List<AppInstalado>> instalados) async {
  final apps = await instalados;
  if (!context.mounted) return null;
  AppInstalado? achar(bool Function(AppInstalado) f) => apps.where(f).firstOrNull;
  final nome = _so(app?.name ?? '');
  var qual = achar((a) => a.pacote == app?.pacote) ?? (nome.isEmpty ? null : achar((a) => _so(a.nome) == nome));
  qual ??= await _escolher(context, apps);
  if (qual == null || !context.mounted) return null;
  var escolhido = qual;
  final vai = await folha<bool>(
    context,
    'gravarTela',
    (c) => StatefulBuilder(
      builder: (c, refaz) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 14),
        Row(children: [
          _Icone(escolhido, 46),
          const SizedBox(width: 14),
          Expanded(
              child: Text(tr('vouAbrir', {'n': escolhido.nome}),
                  style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w600))),
          TextButton(
            onPressed: () async {
              final outro = await _escolher(c, apps);
              if (outro != null) refaz(() => escolhido = outro);
            },
            child: Text(tr('trocarApp')),
          ),
        ]),
        const SizedBox(height: 16),
        for (final (icone, texto) in [
          (Icons.verified_user_rounded, 'gravarDica1'),
          (Icons.touch_app_rounded, 'gravarDica2'),
          (Icons.keyboard_return_rounded, 'gravarDica3'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icone, size: 22, color: Cores.destaque),
              const SizedBox(width: 13),
              Expanded(child: Text(tr(texto), style: const TextStyle(fontSize: 16, height: 1.35))),
            ]),
          ),
        const SizedBox(height: 8),
        BotaoGrande(tr('comecarGravar'), icone: Icons.fiber_manual_record_rounded, aoTocar: () => Navigator.pop(c, true)),
      ]),
    ),
  );
  if (vai != true) return null;
  if (app != null && app.pacote != escolhido.pacote) await Store.lembrarPacote(app, escolhido.pacote);
  return escolhido.pacote;
}

Future<AppInstalado?> _escolher(BuildContext context, List<AppInstalado> apps) {
  var busca = '';
  return folha<AppInstalado>(
    context,
    'qualApp',
    (c) => StatefulBuilder(
      builder: (c, refaz) => Column(children: [
        const SizedBox(height: 12),
        TextField(
          onChanged: (v) => refaz(() => busca = _so(v)),
          decoration: InputDecoration(
              fillColor: Cores.fundoEscuro, hintText: tr('buscarApp'), prefixIcon: const Icon(Icons.search_rounded, color: Cores.suave)),
        ),
        const SizedBox(height: 6),
        for (final a in apps.where((a) => _so(a.nome).contains(busca)))
          ListTile(
            contentPadding: const EdgeInsets.symmetric(vertical: 1),
            leading: _Icone(a, 42),
            title: Text(a.nome, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
            onTap: () => Navigator.pop(c, a),
          ),
      ]),
    ),
  );
}

class _Icone extends StatelessWidget {
  final AppInstalado app;
  final double lado;
  const _Icone(this.app, this.lado);
  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: BorderRadius.circular(lado * .26),
      child: Image.memory(app.icone, width: lado, height: lado, fit: BoxFit.cover, gaplessPlayback: true));
}
