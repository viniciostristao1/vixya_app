import 'package:flutter/material.dart';

import '../celular.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import 'apps_screen.dart';
import 'cut_tab.dart';
import 'new_video_screen.dart';
import 'settings_screen.dart';
import 'video_screen.dart';
import 'videos_screen.dart';

/// As abas. Ao voltar para o app, busca no servidor o que andou enquanto ele esteve fechado.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  static int _aba = 0; // sobrevive à troca de idioma, que refaz a tela

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Store.sync();
    Celular.recebidos.addListener(_receber);
    Celular.tocado.addListener(_abrirTocado);
    // o app pode ter sido aberto por um "Compartilhar" ou por um aviso
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _receber();
      _abrirTocado();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Celular.recebidos.removeListener(_receber);
    Celular.tocado.removeListener(_abrirTocado);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) Store.sync();
  }

  /// A pessoa tocou no aviso de um vídeo: vai direto a ele, de onde quer que o app esteja.
  void _abrirTocado() {
    final id = Celular.tocado.value;
    if (id == null || !mounted) return;
    Celular.tocado.value = null;
    // por cima do que estiver aberto: voltar devolve a pessoa ao que ela fazia
    if (Store.job(id) != null && VideoScreen.abertos.lastOrNull != id) abrir<void>(context, VideoScreen(id));
  }

  /// Chegou algo da galeria ou de outro app: pergunta o que fazer com ele.
  Future<void> _receber() async {
    final midias = Celular.recebidos.value;
    if (midias.isEmpty || !mounted) return;
    Celular.recebidos.value = const [];
    final fazer = await folha<void Function()>(
      context,
      midias.length == 1 ? 'fazerCom1' : 'fazerComN',
      (c) {
        Widget linha(Widget figura, String texto, void Function() f) => ListTile(
              contentPadding: const EdgeInsets.symmetric(vertical: 3),
              leading: SizedBox.square(dimension: 46, child: figura),
              title: Text(texto, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              onTap: () => Navigator.pop(c, f),
            );
        Widget icone(IconData i) => DecoratedBox(
            decoration: BoxDecoration(color: Cores.fundoEscuro, borderRadius: BorderRadius.circular(12)),
            child: Icon(i, color: Cores.destaque));
        final videos = [for (final m in midias) if (m.video) m];
        return Column(children: [
          const SizedBox(height: 10),
          if (videos.isNotEmpty)
            linha(icone(Icons.content_cut_rounded), tr('cortarTitulo'), () => cortar(context, videos)),
          for (final a in Store.profiles.value)
            linha(AppIcon(a, size: 46), tr('videoDoApp', {'n': a.name}),
                () => abrir<void>(context, NewVideoScreen(app: a, midias: midias))),
          linha(icone(Icons.movie_rounded), tr('semApp'),
              () => abrir<void>(context, NewVideoScreen(app: null, midias: midias))),
        ]);
      },
    );
    if (mounted) fazer?.call();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _aba, children: const [AppsScreen(), CutTab(), VideosScreen(), SettingsScreen()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _aba,
          onDestinationSelected: (i) => setState(() => _aba = i),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.apps_rounded), label: tr('abaApps')),
            NavigationDestination(icon: const Icon(Icons.content_cut_rounded), label: tr('abaCortar')),
            NavigationDestination(icon: const Icon(Icons.video_library_rounded), label: tr('abaVideos')),
            NavigationDestination(icon: const Icon(Icons.settings_rounded), label: tr('abaAjustes')),
          ],
        ),
      );
}
