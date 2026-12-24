import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:vixya_app/celular.dart';
import 'package:vixya_app/corte/motor.dart';
import 'package:vixya_app/corte/projeto.dart';
import 'package:vixya_app/i18n.dart';
import 'package:vixya_app/screens/shell.dart';
import 'package:vixya_app/store.dart';
import 'package:vixya_app/theme.dart';

// Com TELAS=<pasta>, cada tela também sai como imagem crua (converter com PIL): é como se olha o
// app sem celular. CAPAS=<pasta> põe figuras de exemplo no lugar das capas do servidor.
final _telas = Platform.environment['TELAS'];
final capas = Platform.environment['CAPAS'];

/// O que o app mandou ao servidor, por endereço.
final mandado = <String, String>{};

/// O que o servidor sabe: se escreve o roteiro sozinho, por que um vídeo parou e o plano de cada um.
bool ia = false;
final motivos = <String, String>{};
final planos = <String, Map<String, dynamic>>{};

/// Servidor de mentira: responde o estado de cada vídeo e recusa o resto como faria sem arquivo.
http.Client servidor() => MockClient((r) async {
      final caminho = r.url.path;
      final m = RegExp(r'^/jobs/(\w+)$').firstMatch(caminho);
      Object? corpo;
      if (caminho == '/health') corpo = {'disk_free_gb': 11, 'ia': ia};
      if (caminho == '/jobs') corpo = r.method == 'POST' ? {'job': 'zz1'} : [for (final j in Store.jobs.value) _job(j)];
      if (r.method == 'POST') mandado[caminho] = utf8.decode(r.bodyBytes, allowMalformed: true);
      if (caminho.endsWith('/version') || caminho.endsWith('/change')) corpo = {'state': 'QUEUED'};
      if (caminho.endsWith('/plan')) corpo = {'plan': planos[caminho.split('/')[2]]};
      if (m != null) {
        corpo = {
          ..._job(Store.job(m.group(1)!)!),
          'progress': 64,
          'queue_position': 1,
          'ia': ia,
          'error': motivos[m.group(1)],
        };
      }
      return corpo == null
          ? http.Response('{"detail":"não há"}', 404)
          : http.Response.bytes(utf8.encode(jsonEncode(corpo)), 200);
    });
Map<String, dynamic> _job(Job j) => {...j.toJson(), 'project_id': j.projectId, 'created_at': j.createdAt.toIso8601String()};

Future<void> preparar({bool vazio = false}) async {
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
  if (capas != null && !vazio) {
    Directory('$pasta/capas').createSync();
    for (final (id, q, f) in [('a1', 'v1', 'preco'), ('a2', 'final', 'lista'), ('b1', 'envio', 'tk'), ('c1', 'envio', 'tk'), ('d1', 'envio', 'preco')]) {
      File('$capas/$f.jpg').copySync('$pasta/capas/$id-$q.jpg');
    }
  }
  await Store.load(pasta: pasta);
  // a cópia do que foi mandado para o vídeo a1
  for (final (nome, figura) in [('print1.jpg', 'preco'), ('gravacao.mp4', 'lista')]) {
    final f = Store.midiaDe('a1', nome)..parent.createSync(recursive: true);
    capas == null ? f.writeAsBytesSync(_quadro(gravacao, 0)) : File('$capas/$figura.jpg').copySync(f.path);
  }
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

// ---------------------------------------------------------------- vídeo de mentira
const serra = Fonte(uri: 'content://serra', nome: 'Trilha na serra.mp4', duracao: 96, tamanho: Size(1280, 720));
const gravacao = Fonte(uri: 'content://tela', nome: 'Gravação de tela.mp4', duracao: 23.4, tamanho: Size(1220, 2712));

/// Qual dos dois é este endereço; um arquivo mandado ao servidor também é a gravação.
Fonte _fonte(String uri) => switch (uri) {
      _ when uri.contains('serra') => serra,
      'content://tela' => gravacao,
      _ when uri.endsWith('gravacao.mp4') =>
        Fonte(uri: uri.replaceFirst('file://', ''), nome: 'gravacao.mp4', duracao: 23.4, tamanho: gravacao.tamanho),
      _ => throw const MotorErro('não abre'),
    };

/// O quadro de [f] no instante [s]: as figuras de CAPAS, ou um ponto se não houver.
Uint8List _quadro(Fonte f, double s) {
  if (capas == null) {
    return base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
  }
  final nome = f.uri == serra.uri ? 'serra_${'${(s / f.duracao * 11).round()}'.padLeft(2, '0')}' : s < 9 ? 'lista' : 'preco';
  return File('$capas/$nome.jpg').readAsBytesSync();
}

class MotorFalso extends Motor {
  final feitos = <(Projeto, Saida)>[];
  bool falhar = false;
  Completer<void>? segurar; // deixa a exportação parada no meio

  @override
  Future<Fonte> abrir(String uri, String nome) async => _fonte(uri);

  @override
  Stream<(int, Uint8List)> quadros(Fonte f, List<double> instantes, Size tamanho) =>
      Stream.fromIterable([for (final (i, s) in instantes.indexed) (i, _quadro(f, s))]);

  @override
  Future<void> exportar(Projeto p, File destino, {Saida saida = Saida.galeria, void Function(double)? aoAndar}) async {
    aoAndar?.call(.42);
    await segurar?.future;
    if (falhar) throw const MotorErro('sem espaço');
    destino
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    feitos.add((p, saida));
  }

  @override
  Future<void> parar() async {}
}

/// Toca de mentira: a posição anda 0,1 s a cada vez que perguntam, e a imagem é o quadro dela.
class VideoFalso extends VideoPlayerPlatform {
  final _fontes = <int, Fonte>{};
  final _onde = <int, ValueNotifier<Duration>>{};
  final _tocando = <int>{};

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions o) async {
    final id = _fontes.length + 1;
    _fontes[id] = _fonte(o.dataSource.uri!);
    _onde[id] = ValueNotifier(Duration.zero);
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int id) => Stream.value(VideoEvent(
      eventType: VideoEventType.initialized,
      duration: Duration(milliseconds: (_fontes[id]!.duracao * 1000).round()),
      size: _fontes[id]!.tamanho));
  @override
  Future<void> play(int id) async => _tocando.add(id);
  @override
  Future<void> pause(int id) async => _tocando.remove(id);
  @override
  Future<void> seekTo(int id, Duration p) async => _onde[id]!.value = p;
  @override
  Future<Duration> getPosition(int id) async {
    if (_tocando.contains(id)) _onde[id]!.value += const Duration(milliseconds: 100);
    return _onde[id]!.value;
  }

  @override
  Future<void> setVolume(int id, double v) async {}
  @override
  Future<void> setPlaybackSpeed(int id, double v) async {}
  @override
  Future<void> setLooping(int id, bool v) async {}
  @override
  Future<void> setMixWithOthers(bool v) async {}
  @override
  Future<void> dispose(int id) async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions o) => ValueListenableBuilder(
      valueListenable: _onde[o.playerId]!,
      builder: (_, p, _) => Image.memory(_quadro(_fontes[o.playerId]!, min(p.inMilliseconds / 1000, _fontes[o.playerId]!.duracao)),
          fit: BoxFit.fill, gaplessPlayback: true));
}

/// O que o Android responderia. [escolhas] é o que a pessoa "tocou" na galeria.
final naGaleria = <String>[]; // o que foi salvo
List<Map<String, String>> escolhas = [];
List<Map<String, Object>> instalados = [];
Object? telaGravada; // a resposta de "gravar a tela": onde ficou, null (não deixou) ou o erro
bool ouveChamadas = false; // ligado em Acessibilidade
final pedidosAoAndroid = <MethodCall>[];
String? copiado; // o que está na área de transferência
List<Object?> orientacao = const []; // em que posições a tela pode ficar; vazio: todas
bool deixaOuvir = true; // a permissão do microfone

Map<String, Object> instalado(String nome, String pacote) => {'nome': nome, 'pacote': pacote, 'icone': _quadro(gravacao, 0)};
Map<String, String> midia(Fonte f) => {'uri': f.uri, 'nome': f.nome, 'tipo': 'video/mp4'};
const print1 = {'uri': 'content://print', 'nome': 'Screenshot.jpg', 'tipo': 'image/jpeg'};

late MotorFalso motor;

/// Chamar no começo do `main` de cada teste de tela.
void apoiar() {
  setUpAll(_carregarFontes);
  setUp(() {
    langCtrl.current.value = AppLanguage.pt;
    Motor.atual = motor = MotorFalso();
    VideoPlayerPlatform.instance = VideoFalso();
    naGaleria.clear();
    escolhas = [];
    ia = false;
    motivos
      ..clear()
      ..['d1'] = 'Os arquivos deste vídeo já venceram; envie de novo.';
    planos.clear();
    mandado.clear();
    pedidosAoAndroid.clear();
    instalados = [instalado('Agenda', 'org.agenda'), instalado('Save List', 'com.vinyapps.lista'), instalado('Zap', 'org.zap')];
    telaGravada = {'uri': '/tmp/tela_1_gravacao.mp4', 'util': 1.6, 'calado': false};
    ouveChamadas = false;
    copiado = null;
    orientacao = const [];
    deixaOuvir = true;
    Celular.recebidos.value = const [];
    Celular.tocado.value = null;
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copiado = (c.arguments as Map)['text'] as String;
      if (c.method == 'SystemChrome.setPreferredOrientations') orientacao = c.arguments as List<Object?>;
      return null;
    });
    m.setMockMethodCallHandler(Celular.canal, (c) async {
      pedidosAoAndroid.add(c);
      if (c.method == 'escolher') return escolhas;
      if (c.method == 'recebidos') return <Object?>[];
      if (c.method == 'apps') return instalados;
      if (c.method == 'vigiar') return true;
      if (c.method == 'chamadas') return ouveChamadas;
      if (c.method == 'gravarTela') return telaGravada is PlatformException ? throw telaGravada! : telaGravada;
      if (c.method == 'copiar') {
        final f = File((c.arguments as Map)['destino'] as String)..parent.createSync(recursive: true);
        f.writeAsBytesSync(_quadro(gravacao, 0));
      }
      return null;
    });
    m.setMockMethodCallHandler(
        const MethodChannel('com.llfbandit.record/messages'), (c) async => c.method == 'hasPermission' ? deixaOuvir : null);
    m.setMockMethodCallHandler(const MethodChannel('gal'), (c) async {
      if (c.method.startsWith('put')) naGaleria.add(c.method);
      return c.method.contains('Access') ? true : null;
    });
  });
}

/// Figuras de vídeo só ficam prontas no tempo real; a tela anda no tempo falso. Alterna os dois.
Future<void> assentar(WidgetTester t, {int vezes = 6}) async {
  for (var i = 0; i < vezes; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await t.pump(const Duration(milliseconds: 60));
  }
}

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
  if (fotografar) await assentar(t);
  await depois?.call();
  if (fotografar) {
    await assentar(t);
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
    testWidgets(nome, (t) => http.runWithClient(() => f(t), servidor));
