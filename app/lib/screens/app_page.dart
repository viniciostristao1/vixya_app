import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import 'apps_screen.dart';
import 'edit_app_screen.dart';
import 'new_video_screen.dart';
import 'video_screen.dart';

/// A página de um app: os vídeos dele e o quanto o Vixya já sabe para escrever bem.
class AppPage extends StatelessWidget {
  final String projectId;
  const AppPage(this.projectId, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Store.profiles, Store.jobs]),
        builder: (context, _) {
          final app = Store.profile(projectId);
          if (app == null) return const Scaffold(); // acabou de ser apagado: a tela está fechando
          final videos = Store.jobsOf(projectId);
          return Scaffold(
            body: ListView(padding: EdgeInsets.zero, children: [
              _Cabecalho(app),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: BotaoGrande(tr('novoVideo'),
                    icone: Icons.add_rounded, aoTocar: () => abrir(context, NewVideoScreen(app: app))),
              ),
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, 26, 20, 12),
                  child: Text(tr('videosDoApp'), style: titulo(21))),
              if (videos.isEmpty)
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(tr('semVideosTexto'), style: const TextStyle(fontSize: 16, color: Cores.suave)))
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
                    for (final j in videos)
                      CartaoDeVideo(j, width: 116, aoTocar: () => abrir(context, VideoScreen(j.id))),
                  ]),
                ),
              Padding(padding: const EdgeInsets.fromLTRB(20, 26, 20, 28), child: _OQueSabe(app)),
            ]),
          );
        },
      );
}

class _Cabecalho extends StatelessWidget {
  final AppProfile app;
  const _Cabecalho(this.app);

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark, // relógio escuro sobre o fundo claro da marca
        child: Container(
          decoration: BoxDecoration(
              color: fundoDaMarca(app.cores), borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30))),
          padding: EdgeInsets.fromLTRB(8, MediaQuery.paddingOf(context).top + 4, 8, 22),
          child: Column(children: [
            Row(children: [
              IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back_rounded, color: Cores.preto)),
              const Spacer(),
              IconButton(
                  tooltip: tr('editarApp'),
                  onPressed: () => abrir(context, EditAppScreen(app: app)),
                  icon: const Icon(Icons.edit_rounded, color: Cores.preto)),
            ]),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                AppIcon(app, size: 68),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(app.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: titulo(30, cor: Cores.preto)),
                    if (app.descricao.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(app.descricao,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15.5, height: 1.25, color: Cores.preto)),
                    ],
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      );
}

class _OQueSabe extends StatelessWidget {
  final AppProfile app;
  const _OQueSabe(this.app);

  @override
  Widget build(BuildContext context) {
    final sabe = [for (final (nome, tem) in app.conhecimento) if (tem) nome];
    final falta = [for (final (nome, tem) in app.conhecimento) if (!tem) nome];
    Widget linha(IconData i, String t, Color c) => Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(i, size: 20, color: c),
            const SizedBox(width: 9),
            Expanded(child: Text(t, style: TextStyle(fontSize: 15, height: 1.3, color: c))),
          ]),
        );
    final conhecidas = sabe.join(', ');
    return Material(
      color: Cores.cartao,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => abrir(context, EditAppScreen(app: app)),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(tr('oQueSabe'), style: titulo(19))),
              Text(tr('xDe5', {'n': '${sabe.length}'}), style: const TextStyle(fontSize: 14.5, color: Cores.suave)),
            ]),
            const SizedBox(height: 12),
            ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: LinearProgressIndicator(value: sabe.length / 5, minHeight: 7)),
            const SizedBox(height: 4),
            if (falta.isEmpty)
              linha(Icons.check_rounded, tr('sabeTudo'), Cores.creme)
            else ...[
              if (sabe.isNotEmpty)
                linha(Icons.check_rounded, conhecidas[0].toUpperCase() + conhecidas.substring(1), Cores.creme),
              linha(Icons.add_rounded, tr('faltaDizer', {'o': falta.first}), Cores.destaque),
            ],
          ]),
        ),
      ),
    );
  }
}
