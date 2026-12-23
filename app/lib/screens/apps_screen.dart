import 'package:flutter/material.dart';

import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import 'app_page.dart';
import 'edit_app_screen.dart';
import 'new_video_screen.dart';
import 'video_screen.dart';

Future<T?> abrir<T>(BuildContext context, Widget tela) =>
    Navigator.push<T>(context, MaterialPageRoute(builder: (_) => tela));

/// Início: um cartão por app do dono, com a capa do último vídeo e o "Novo vídeo" à mão.
class AppsScreen extends StatelessWidget {
  const AppsScreen({super.key});

  /// O vídeo que está parado esperando a pessoa: a prévia primeiro, depois o que falta o roteiro.
  static Job? get _proximo =>
      Store.abertos.where((j) => j.temPrevia).firstOrNull ?? Store.abertos.where((j) => j.esperaRoteiro).firstOrNull;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([Store.profiles, Store.jobs]),
          builder: (context, _) {
            final apps = Store.profiles.value;
            return RefreshIndicator(
              onRefresh: Store.sync,
              color: Cores.preto,
              backgroundColor: Cores.destaque,
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 14, 20, 24), children: [
                Row(children: [const Logo(), const SizedBox(width: 12), Text('Vixya', style: titulo(22))]),
                const SizedBox(height: 18),
                Text(tr(apps.isEmpty ? 'comecePeloApp' : 'qualHoje'), style: titulo(35)),
                const SizedBox(height: 16),
                if (apps.isEmpty) ...[
                  Text(tr('comecePeloAppTexto'), style: const TextStyle(fontSize: 17, height: 1.45, color: Cores.suave)),
                  const SizedBox(height: 26),
                  BotaoGrande(tr('cadastrarApp'),
                      icone: Icons.add_rounded, aoTocar: () => abrir(context, const EditAppScreen())),
                ],
                if (_proximo case final j?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: CartaoClaro(
                      figura: FittedBox(
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          child: Cover(job: j, cor: Store.profile(j.projectId)?.cores ?? '', width: 84)),
                      nome: tr(j.temPrevia ? 'vejaPrevia' : 'faltaRoteiro'),
                      texto: j.objective.isNotEmpty ? j.objective : Store.profile(j.projectId)?.name ?? tr('videoAvulso'),
                      aoTocar: () => abrir(context, VideoScreen(j.id)),
                    ),
                  ),
                for (final a in apps) ...[_CartaoDoApp(a), const SizedBox(height: 14)],
                if (apps.isNotEmpty)
                  Contorno(tr('cadastrarOutro'), Icons.add_rounded, () => abrir(context, const EditAppScreen())),
                const SizedBox(height: 6),
                Center(
                  child: TextButton(
                    onPressed: () => abrir(context, const NewVideoScreen(app: null)),
                    child: Text(tr('semApp'), style: const TextStyle(color: Cores.suave)),
                  ),
                ),
              ]),
            );
          },
        ),
      );
}

class _CartaoDoApp extends StatelessWidget {
  final AppProfile app;
  const _CartaoDoApp(this.app);

  static String _resumo(List<Job> js) {
    if (js.isEmpty) return tr('nenhumVideo');
    final n = js.length == 1 ? tr('umVideo') : tr('nVideos', {'n': '${js.length}'});
    if (js.any((j) => j.temPrevia)) return '$n, ${tr('umaPrevia')}';
    if (js.any((j) => j.esperaRoteiro)) return '$n, ${tr('faltaRoteiroCurto')}';
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final videos = Store.jobsOf(app.projectId);
    return Material(
      color: fundoDaMarca(app.cores),
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => abrir(context, AppPage(app.projectId)),
        child: SizedBox(
          height: 180,
          child: Stack(children: [
            Positioned(
              right: 22,
              top: 40,
              child: Transform.rotate(
                angle: .1,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                      boxShadow: [BoxShadow(color: Color(0x38000000), blurRadius: 22, offset: Offset(0, 9))]),
                  child: Cover(job: videos.firstOrNull, cor: app.cores, width: 88),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 126, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  AppIcon(app, size: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(app.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: titulo(23, cor: Cores.preto)),
                      const SizedBox(height: 2),
                      Text(_resumo(videos),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, height: 1.2, color: Cores.preto.withValues(alpha: .76))),
                    ]),
                  ),
                ]),
                const Spacer(),
                Material(
                  color: Cores.preto,
                  borderRadius: BorderRadius.circular(99),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => abrir(context, NewVideoScreen(app: app)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(13, 13, 20, 13),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.add_rounded, size: 21, color: Cores.creme),
                          const SizedBox(width: 6),
                          Text(tr('novoVideo'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
