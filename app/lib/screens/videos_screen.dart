import 'package:flutter/material.dart';

import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import 'apps_screen.dart';
import 'video_screen.dart';

/// Todos os vídeos, de todos os apps, com filtro por app.
class VideosScreen extends StatefulWidget {
  const VideosScreen({super.key});
  @override
  State<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends State<VideosScreen> {
  String? _app; // null = todos

  Widget _filtro(String? id, String nome, Widget figura) {
    final on = _app == id;
    return GestureDetector(
      onTap: () => setState(() => _app = id),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 72,
        child: Column(children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: on ? Cores.destaque : Colors.transparent, width: 2.5)),
            child: figura,
          ),
          const SizedBox(height: 5),
          Text(nome,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? Cores.creme : Cores.suave)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([Store.profiles, Store.jobs]),
          builder: (context, _) {
            final todos = Store.abertos;
            final apps = [for (final a in Store.profiles.value) if (todos.any((j) => j.projectId == a.projectId)) a];
            if (_app != null && apps.every((a) => a.projectId != _app)) _app = null;
            final videos = [for (final j in todos) if (_app == null || j.projectId == _app) j];
            return RefreshIndicator(
              onRefresh: Store.sync,
              color: Cores.preto,
              backgroundColor: Cores.destaque,
              child: LayoutBuilder(builder: (context, c) {
                final largura = (c.maxWidth - 40 - 14) / 2;
                return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 24), children: [
                  Text(tr('meusVideos'), style: titulo(35)),
                  const SizedBox(height: 18),
                  if (apps.isNotEmpty) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                        _filtro(
                          null,
                          tr('todos'),
                          Container(
                            width: 56,
                            height: 56,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: Cores.cartao, borderRadius: BorderRadius.circular(15)),
                            child: Text('${todos.length}', style: titulo(22)),
                          ),
                        ),
                        for (final a in apps) _filtro(a.projectId, a.name, AppIcon(a, size: 56)),
                      ]),
                    ),
                    const SizedBox(height: 22),
                  ],
                  if (videos.isEmpty)
                    Text(tr('videosVazio'), style: const TextStyle(fontSize: 17, height: 1.45, color: Cores.suave)),
                  Wrap(spacing: 14, runSpacing: 20, children: [
                    for (final j in videos)
                      CartaoDeVideo(j, width: largura, aoTocar: () => abrir(context, VideoScreen(j.id))),
                  ]),
                ]);
              }),
            );
          },
        ),
      );
}
