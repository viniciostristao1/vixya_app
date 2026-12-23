import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vixya_app/celular.dart';
import 'package:vixya_app/i18n.dart';
import 'package:vixya_app/screens/adjust_screen.dart';
import 'package:vixya_app/screens/app_page.dart';
import 'package:vixya_app/screens/edit_app_screen.dart';
import 'package:vixya_app/screens/new_video_screen.dart';
import 'package:vixya_app/screens/shell.dart';
import 'package:vixya_app/screens/video_screen.dart';
import 'package:vixya_app/store.dart';

import 'apoio.dart';

const _plano = {
  'duration': 14.0,
  'scenes': [
    {'source': 'img1', 'effects': [{'op': 'text', 'text': 'Pagando caro no mercado?', 'start': 0, 'end': 3}]},
    {'source': 'video1', 'effects': [{'op': 'caption', 'text': 'O menor preço perto de você'}]},
    {'source': 'img2', 'effects': [{'op': 'text', 'text': 'Baixe o Save List'}]},
  ],
  'narration': 'Compare os mercados antes de sair de casa. Baixe grátis.',
};

void main() {
  apoiar();

  final telas = <String, Widget Function()>{
    'apps': () => const Shell(),
    'app': () => const AppPage('p1'),
    'novo': () => NewVideoScreen(app: Store.profile('p1')),
    'novo_cheio': () => NewVideoScreen(
        app: Store.profile('p1'),
        midias: [Midia(gravacao.uri, gravacao.nome), for (final i in [1, 2]) Midia('content://p$i', '$i.jpg', video: false)]),
    'cadastro': () => EditAppScreen(app: Store.profile('p1')),
    'previa': () => const VideoScreen('a1'),
    'final': () => const VideoScreen('a2'),
    'roteiro': () => const VideoScreen('b1'),
    'montando': () => const VideoScreen('c1'),
    'falhou': () => const VideoScreen('d1'),
    'textos': () => const AdjustScreen(jobId: 'a1', plan: _plano),
  };

  for (final MapEntry(key: nome, value: tela) in telas.entries) {
    teste('tela $nome', (t) async {
      await preparar();
      await mostrar(t, tela(), foto: nome);
      expect(t.takeException(), isNull);
    });
  }

  teste('nada estoura em celular pequeno, com letra grande, nas três línguas', (t) async {
    await preparar();
    for (final l in AppLanguage.values) {
      langCtrl.current.value = l;
      for (final MapEntry(key: nome, value: tela) in telas.entries) {
        await t.pumpWidget(const SizedBox()); // começa cada tela do zero
        await mostrar(t, tela(),
            tamanho: const Size(340, 640), letra: 1.3);
        expect(t.takeException(), isNull, reason: '$nome em ${l.label}');
      }
    }
  });

  teste('abas Vídeos e Ajustes', (t) async {
    await preparar();
    await mostrar(t, const Shell(), foto: 'videos', depois: () async {
      await t.tap(find.text('Vídeos'));
      await t.pumpAndSettle();
    });
    expect(find.text('Meus vídeos'), findsOneWidget);
    await mostrar(t, const Shell(key: ValueKey(2)), foto: 'ajustes', depois: () async {
      await t.tap(find.text('Ajustes').last);
      await t.pumpAndSettle();
    });
    expect(find.text('Funcionando'), findsOneWidget);
    await t.tap(find.text('Apps'));
  });

  teste('jeito do vídeo', (t) async {
    await preparar();
    await mostrar(t, NewVideoScreen(app: Store.profile('p1')), foto: 'jeito', depois: () async {
      await t.ensureVisible(find.text('Mudar'));
      await t.tap(find.text('Mudar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Animada'));
      await t.pumpAndSettle();
    });
    await t.tap(find.text('Pronto'));
    await t.pumpAndSettle();
    expect(find.text('Voz da IA, música animada, em pé'), findsOneWidget);
    expect(Store.jeito.music, 'upbeat');
  });

  teste('primeira vez, sem nenhum app', (t) async {
    await preparar(vazio: true);
    await mostrar(t, const Shell(), foto: 'vazio');
    expect(find.text('Comece pelo seu app'), findsOneWidget);
  });

  teste('botão apagado explica o que falta', (t) async {
    await preparar();
    await mostrar(t, NewVideoScreen(app: Store.profile('p1')));
    await t.tap(find.text('Fazer meu vídeo'));
    await t.pump();
    expect(find.text('Escolha a gravação da tela ou pelo menos um print.'), findsOneWidget);
  });

  teste('sem os arquivos no servidor, oferece um vídeo novo', (t) async {
    await preparar();
    await mostrar(t, const VideoScreen('e1'));
    expect(find.text('Tentar de novo'), findsNothing);
    expect(find.text('Novo vídeo'), findsOneWidget);
  });

  teste('o pedido copiado leva o app e o número do vídeo', (t) async {
    await preparar();
    String? copiado;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copiado = (c.arguments as Map)['text'] as String;
      return null;
    });
    await mostrar(t, const VideoScreen('b1'));
    await t.tap(find.text('Copiar o pedido'));
    await t.pump();
    expect(copiado, 'Faz o vídeo do Vixya: Taskix (b1)');
  });

  test('todo texto usado existe, e nenhum sobra', () {
    final codigo = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (!f.path.endsWith('i18n.dart')) f.readAsStringSync()
    ].join('\n');
    final usados = {for (final m in RegExp(r"'([a-z][A-Za-z0-9]+)'").allMatches(codigo)) m.group(1)!};
    final diretos = {for (final m in RegExp(r"\btr\('([^']+)'").allMatches(codigo)) m.group(1)!};
    expect(diretos.difference(kTextos.keys.toSet()), isEmpty, reason: 'textos que não existem');
    expect(kTextos.keys.toSet().difference(usados), isEmpty, reason: 'textos que ninguém usa');
  });

  test('o que estava salvo na versão antiga continua valendo', () async {
    SharedPreferences.setMockInitialValues({
      'vixya_profiles': '[{"projectId":"p9","name":"Save List","descricao":"Lista","cores":"#22C55E"}]',
      'vixya_prompts': '{"p9":["Nunca mais esqueça um item"]}',
      'vixya_jobs': '[{"id":"x1","createdAt":"2026-09-15T18:01:00.000","objective":"Antigo"}]',
    });
    await Store.load(pasta: Directory.systemTemp.createTempSync('vixya_app_teste_').path);
    expect(Store.profile('p9')!.name, 'Save List');
    expect(Store.ideasFor(Store.profile('p9')), ['Nunca mais esqueça um item']);
    expect(Store.job('x1')!.objective, 'Antigo');
  });
}
