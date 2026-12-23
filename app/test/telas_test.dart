import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vixya_app/i18n.dart';
import 'package:vixya_app/screens/adjust_screen.dart';
import 'package:vixya_app/screens/app_page.dart';
import 'package:vixya_app/screens/edit_app_screen.dart';
import 'package:vixya_app/screens/new_video_screen.dart';
import 'package:vixya_app/screens/shell.dart';
import 'package:vixya_app/screens/video_screen.dart';
import 'package:vixya_app/store.dart';
import 'package:vixya_app/theme.dart';

// Com TELAS=<pasta>, cada tela também sai como imagem crua (converter com PIL): é como se olha o
// app sem celular. CAPAS=<pasta> põe figuras de exemplo no lugar das capas do servidor.
final _telas = Platform.environment['TELAS'];
final _capas = Platform.environment['CAPAS'];

const _plano = {
  'duration': 14.0,
  'scenes': [
    {'source': 'img1', 'effects': [{'op': 'text', 'text': 'Pagando caro no mercado?', 'start': 0, 'end': 3}]},
    {'source': 'video1', 'effects': [{'op': 'caption', 'text': 'O menor preço perto de você'}]},
    {'source': 'img2', 'effects': [{'op': 'text', 'text': 'Baixe o Save List'}]},
  ],
  'narration': 'Compare os mercados antes de sair de casa. Baixe grátis.',
};

/// Servidor de mentira: responde o estado de cada vídeo e recusa o resto como faria sem arquivo.
http.Client _servidor() => MockClient((r) async {
      final caminho = r.url.path;
      final m = RegExp(r'^/jobs/(\w+)$').firstMatch(caminho);
      Object? corpo;
      if (caminho == '/health') corpo = {'disk_free_gb': 11};
      if (caminho == '/jobs') corpo = [for (final j in Store.jobs.value) _job(j)];
      if (m != null) {
        corpo = {
          ..._job(Store.job(m.group(1)!)!),
          'progress': 64,
          'queue_position': 1,
          'error': 'Os arquivos deste vídeo já venceram; envie de novo.',
        };
      }
      return corpo == null
          ? http.Response('{"detail":"não há"}', 404)
          : http.Response.bytes(utf8.encode(jsonEncode(corpo)), 200);
    });
Map<String, dynamic> _job(Job j) => {...j.toJson(), 'project_id': j.projectId, 'created_at': j.createdAt.toIso8601String()};

Future<void> _preparar({bool vazio = false}) async {
  final pasta = Directory.systemTemp.createTempSync('vixya_app_teste_').path;
  Map<String, dynamic> job(String id, String app, String estado, String frase, int dia, {double? dur}) => {
        'id': id, 'projectId': app, 'state': estado, 'objective': frase, 'version': 1, 'files': true, //
        'video_duration': dur, 'createdAt': DateTime.utc(2026, 12, dia).toIso8601String(),
      };
  SharedPreferences.setMockInitialValues(vazio
      ? {}
      : {
          'vixya_profiles': jsonEncode([
            {
              'projectId': 'p1', 'name': 'Save List', 'descricao': 'Lista de compras com o menor preço', //
              'funcionalidades': 'comparar mercados, dividir a lista com a família', 'publico': 'quem faz a compra',
              'cta': 'Baixe grátis', 'cores': '#F59E18',
            },
            {'projectId': 'p2', 'name': 'Taskix', 'descricao': 'Tarefas e projetos', 'cores': '#3B82F6'},
            {'projectId': 'p3', 'name': 'CarLog', 'descricao': 'Cuidados do carro', 'cores': '#15803D'},
          ]),
          'vixya_jobs': jsonEncode([
            job('a1', 'p1', 'WAITING_APPROVAL', 'O menor preço perto de você', 22, dur: 14.2),
            job('a2', 'p1', 'COMPLETED', 'Nada para trás no mercado', 20, dur: 15),
            job('b1', 'p2', 'WAITING_SCRIPT', 'Seu dia em ordem', 21),
            job('c1', 'p2', 'RENDERING', 'Nada esquecido na semana', 19),
            job('d1', 'p1', 'FAILED', 'Economize no mercado', 18),
            job('e1', 'p1', 'FAILED', 'Antigo', 10)..['files'] = false,
          ]),
        });
  if (_capas != null && !vazio) {
    Directory('$pasta/capas').createSync();
    for (final (id, q, f) in [('a1', 'v1', 'preco'), ('a2', 'final', 'lista'), ('b1', 'envio', 'tk'), ('c1', 'envio', 'tk'), ('d1', 'envio', 'preco')]) {
      File('$_capas/$f.jpg').copySync('$pasta/capas/$id-$q.jpg');
    }
  }
  await Store.load(pasta: pasta);
}

Future<void> _carregarFontes() async {
  final material = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  final fontes = {
    'Figtree': ['assets/fonts/Figtree-Regular.ttf', 'assets/fonts/Figtree-SemiBold.ttf', 'assets/fonts/Figtree-Bold.ttf'],
    'Fraunces': ['assets/fonts/Fraunces-SemiBold.ttf'],
    'MaterialIcons': [if (File(material).existsSync()) material],
  };
  for (final MapEntry(key: nome, value: arquivos) in fontes.entries) {
    final l = FontLoader(nome);
    for (final a in arquivos) {
      l.addFont(Future.value(ByteData.sublistView(File(a).readAsBytesSync())));
    }
    await l.load();
  }
}

void main() {
  setUpAll(_carregarFontes);
  setUp(() => langCtrl.current.value = AppLanguage.pt);

  /// Monta a tela no tamanho pedido (com a barra de status) e fotografa, se pedido.
  Future<void> mostrar(WidgetTester t, Widget tela,
      {Size tamanho = const Size(407, 904), double letra = 1, String? foto, Future<void> Function()? depois}) async {
    t.view
      ..physicalSize = tamanho * 2
      ..devicePixelRatio = 2
      ..padding = const FakeViewPadding(top: 72, bottom: 32);
    t.platformDispatcher.textScaleFactorTestValue = letra;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final chave = GlobalKey();
    // as telas de dentro abrem por cima do início, para a seta de voltar existir
    Widget app(Key k) => RepaintBoundary(
        key: k,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: temaVixya(),
          initialRoute: tela is Shell ? '/' : '/tela',
          routes: {'/': (_) => tela is Shell ? tela : const SizedBox(), if (tela is! Shell) '/tela': (_) => tela},
        ));
    final fotografar = foto != null && _telas != null;
    if (fotografar) {
      // no tempo falso do teste, figura nenhuma termina de carregar: descobrir quais são, carregar
      // no tempo real e montar a tela de novo, com elas já na memória
      await t.pumpWidget(app(GlobalKey()));
      final figuras = [
        for (final e in find.byType(Image, skipOffstage: false).evaluate()) (e.widget as Image).image
      ];
      await t.pumpWidget(const SizedBox());
      imageCache
        ..clear()
        ..clearLiveImages();
      await t.runAsync(() async {
        for (final f in figuras) {
          final fim = Completer<void>();
          void acabou() => fim.isCompleted ? null : fim.complete();
          f.resolve(ImageConfiguration.empty).addListener(ImageStreamListener((_, _) => acabou(), onError: (_, _) => acabou()));
          await fim.future.timeout(const Duration(seconds: 5), onTimeout: () {});
        }
      });
    }
    await t.pumpWidget(app(chave));
    await t.pump(const Duration(milliseconds: 50));
    await depois?.call();
    if (fotografar) {
      await t.pump(const Duration(milliseconds: 400));
      await t.runAsync(() async {
        final img = await (chave.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final d = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        File('$_telas/$foto.${img.width}x${img.height}.rgba').writeAsBytesSync(d!.buffer.asUint8List());
      });
    }
    await t.pump(const Duration(milliseconds: 100));
  }

  void teste(String nome, Future<void> Function(WidgetTester) f) =>
      testWidgets(nome, (t) => http.runWithClient(() => f(t), _servidor));

  final telas = <String, Widget Function()>{
    'apps': () => const Shell(),
    'app': () => const AppPage('p1'),
    'novo': () => NewVideoScreen(app: Store.profile('p1')),
    'novo_cheio': () => NewVideoScreen(app: Store.profile('p1'), midia: (
          File('gravacao.mp4'),
          [for (final f in ['preco', 'lista']) File('${_capas ?? 'nada'}/$f.jpg')]
        )),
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
      await _preparar();
      await mostrar(t, tela(), foto: nome);
      expect(t.takeException(), isNull);
    });
  }

  teste('nada estoura em celular pequeno, com letra grande, nas três línguas', (t) async {
    await _preparar();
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
    await _preparar();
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
    await _preparar();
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
    await _preparar(vazio: true);
    await mostrar(t, const Shell(), foto: 'vazio');
    expect(find.text('Comece pelo seu app'), findsOneWidget);
  });

  teste('botão apagado explica o que falta', (t) async {
    await _preparar();
    await mostrar(t, NewVideoScreen(app: Store.profile('p1')));
    await t.tap(find.text('Fazer meu vídeo'));
    await t.pump();
    expect(find.text('Escolha a gravação da tela ou pelo menos um print.'), findsOneWidget);
  });

  teste('sem os arquivos no servidor, oferece um vídeo novo', (t) async {
    await _preparar();
    await mostrar(t, const VideoScreen('e1'));
    expect(find.text('Tentar de novo'), findsNothing);
    expect(find.text('Novo vídeo'), findsOneWidget);
  });

  teste('o pedido copiado leva o app e o número do vídeo', (t) async {
    await _preparar();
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
