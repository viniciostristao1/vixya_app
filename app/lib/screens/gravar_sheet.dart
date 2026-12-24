import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../celular.dart';
import '../corte/projeto.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import 'apps_screen.dart';
import 'cut_screen.dart';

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
        const _Dica(Icons.verified_user_rounded, 'gravarDica1'),
        const _Dica(Icons.touch_app_rounded, 'gravarDica2'),
        const _Dica(Icons.keyboard_return_rounded, 'gravarDica3'),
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

/// Grava o que a pessoa quiser mostrar: outro app, um jogo, uma chamada. Fica na galeria e abre no cortador.
Future<void> gravarQualquerTela(BuildContext context) async {
  var som = true;
  final vai = await folha<bool>(
    context,
    'gravarTela',
    (c) => StatefulBuilder(
      builder: (c, refaz) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 14),
        Escolha(opcoes: {true: tr('comSom'), false: tr('semSom')}, valor: som, aoMudar: (v) => refaz(() => som = v)),
        const SizedBox(height: 18),
        const _Dica(Icons.verified_user_rounded, 'gravarDica1'),
        const _Dica(Icons.touch_app_rounded, 'gravarTudo2'),
        const _Dica(Icons.keyboard_return_rounded, 'gravarTudo3'),
        if (som) const _Chamadas(),
        const SizedBox(height: 14),
        BotaoGrande(tr('comecarGravar'), icone: Icons.fiber_manual_record_rounded, aoTocar: () => Navigator.pop(c, true)),
      ]),
    ),
  );
  if (vai != true || !context.mounted) return;
  if (som) {
    final microfone = AudioRecorder();
    final deixa = await microfone.hasPermission();
    await microfone.dispose();
    if (!context.mounted) return;
    if (!deixa) return avisar(context, tr('semMicrofone'));
  }
  try {
    final r = await Celular.gravarTela(som: som);
    if (r == null || !context.mounted) return;
    final fontes = await abrirFontes(context, [Midia(r.uri, tr('gravacaoDeTela'))]);
    if (fontes.isEmpty || !context.mounted) return;
    if (r.calado) await somDasChamadas(context, calado: true);
    if (!context.mounted) return;
    avisar(context, tr('gravacaoSalva'));
    await abrir<void>(context, CutScreen(Projeto.daTela(fontes.single, r.util)));
  } on PlatformException {
    if (context.mounted) avisar(context, tr('gravacaoFalhou'));
  }
}

/// Como deixar o Vixya ouvir uma chamada. Com [calado], a pessoa acabou de gravar uma sem as vozes.
Future<void> somDasChamadas(BuildContext context, {bool calado = false}) => folha<void>(
      context,
      'somChamadas',
      (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 8),
        Text(tr(calado ? 'chamadaCalada' : 'chamadaPorque'),
            style: const TextStyle(fontSize: 16, height: 1.4, color: Cores.suave)),
        const SizedBox(height: 16),
        const _Dica(Icons.accessibility_new_rounded, 'chamada1'),
        const _Dica(Icons.lock_open_rounded, 'chamada2'),
        const _Dica(Icons.volume_up_rounded, 'chamada3'),
        Text(tr('chamadaBanco'), style: const TextStyle(fontSize: 14.5, height: 1.4, color: Cores.suave)),
        const SizedBox(height: 16),
        BotaoGrande(tr('abrirAcessibilidade'), icone: Icons.settings_rounded, aoTocar: Celular.abrirAjustes),
        const SizedBox(height: 10),
        BotaoSecundario(tr('dadosDoVixya'), Icons.info_outline_rounded, () => Celular.abrirAjustes(doApp: true)),
      ]),
    );

/// Diz se o Vixya já pode ouvir uma chamada, e leva a como resolver. A pessoa liga isso fora do app: ao voltar, confere.
class _Chamadas extends StatefulWidget {
  const _Chamadas();
  @override
  State<_Chamadas> createState() => _ChamadasState();
}

class _ChamadasState extends State<_Chamadas> with WidgetsBindingObserver {
  bool _ligadas = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _conferir();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _conferir();
  }

  Future<void> _conferir() async {
    final sim = await Celular.chamadasLigadas();
    if (mounted) setState(() => _ligadas = sim);
  }

  @override
  Widget build(BuildContext context) => Material(
        color: Cores.fundoEscuro,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => somDasChamadas(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
            child: Row(children: [
              const Icon(Icons.call_rounded, size: 22, color: Cores.destaque),
              const SizedBox(width: 13),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('somChamadas'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  Text(tr(_ligadas ? 'chamadasProntas' : 'chamadasFalta'),
                      style: const TextStyle(fontSize: 14.5, height: 1.35, color: Cores.suave)),
                ]),
              ),
              Icon(_ligadas ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
                  size: 24, color: _ligadas ? const Color(0xFFA6DDB8) : Cores.suave),
            ]),
          ),
        ),
      );
}

class _Dica extends StatelessWidget {
  final IconData icone;
  final String texto;
  const _Dica(this.icone, this.texto);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, size: 22, color: Cores.destaque),
          const SizedBox(width: 13),
          Expanded(child: Text(tr(texto), style: const TextStyle(fontSize: 16, height: 1.35))),
        ]),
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
