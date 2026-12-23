import 'package:flutter/material.dart';

import '../i18n.dart';
import '../store.dart';
import 'apps_screen.dart';
import 'settings_screen.dart';
import 'videos_screen.dart';

/// As três abas. Ao voltar para o app, busca no servidor o que andou enquanto ele esteve fechado.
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
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) Store.sync();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _aba, children: const [AppsScreen(), VideosScreen(), SettingsScreen()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _aba,
          onDestinationSelected: (i) => setState(() => _aba = i),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.apps_rounded), label: tr('abaApps')),
            NavigationDestination(icon: const Icon(Icons.video_library_rounded), label: tr('abaVideos')),
            NavigationDestination(icon: const Icon(Icons.settings_rounded), label: tr('abaAjustes')),
          ],
        ),
      );
}
