import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:vixya_app/celular.dart';
import 'package:vixya_app/config.dart';
import 'package:vixya_app/main.dart';
import 'package:vixya_app/screens/cut_screen.dart';
import 'package:vixya_app/screens/cut_tab.dart';
import 'package:vixya_app/store.dart';
import 'package:vixya_app/theme.dart';

const _pc = 'http://10.0.2.2:8123';

/// De "Gravar agora" ao aviso de prévia pronta, com outro app e a cortina de avisos do Android. O
/// computador (`anfitriao.py`) é a pessoa quando ela está fora do Vixya, e também o servidor.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  Future<String> pc(String o, String oQue) async => (await http.get(Uri.parse('$_pc/$o?${Uri.encodeComponent(oQue)}'))).body;
  Future<void> foto(String nome) => pc('foto', nome);
  // com o Vixya fora da tela não há quadros, e `pump` esperaria por um para sempre
  Future<void> fora(int segundos) => Future<void>.delayed(Duration(seconds: segundos));
  Future<void> esperar(WidgetTester t, Finder f, {int segundos = 40}) async {
    for (var i = 0; i < segundos * 5 && f.evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    if (f.evaluate().isEmpty) await foto('falhou');
    expect(f, findsWidgets);
    await t.pump(const Duration(milliseconds: 900));
  }

  testWidgets('grava outro app, envia aparado e avisa quando fica pronto', (t) async {
    SharedPreferences.setMockInitialValues({
      'vixya_profiles': '[{"projectId":"p1","name":"Settings","descricao":"Ajustes do celular","cores":"#F59E18"}]',
    });
    Config.backendUrl = _pc;
    Config.token = 'teste'; // se um pedido escapar para o servidor de verdade, ele recusa
    await pc('adb', 'shell appops set com.vinyapps.vixya_app PROJECT_MEDIA allow'); // a pergunta fica para o release
    await pc('adb', 'shell pm grant com.vinyapps.vixya_app android.permission.POST_NOTIFICATIONS');
    await Store.load();
    await Celular.ligar();
    await t.pumpWidget(const VixyaApp());

    await esperar(t, find.text('Novo vídeo'));
    await t.tap(find.text('Novo vídeo').first);
    await esperar(t, find.text('Gravar agora'));
    await foto('gravar1_novo');
    await t.tap(find.text('Gravar agora'));
    await esperar(t, find.text('Vou abrir o Settings'));
    await foto('gravar2_antes');
    await t.tap(find.text('Começar a gravar'));
    await fora(5); // curta: o emulador leva uns 8 segundos para preparar cada segundo de vídeo
    await foto('gravar3_no_outro_app');
    expect(await pc('adb', 'shell dumpsys window | grep mCurrentFocus'), contains('settings'));
    await pc('adb', 'shell input swipe 500 1700 500 600 600');
    await fora(1);
    await pc('adb', 'shell cmd statusbar expand-notifications');
    await fora(2);
    await foto('gravar4_aviso');
    await pc('adb', 'shell input tap 500 865'); // o cronômetro não deixa ler a tela para tocar pelo texto
    await fora(5);
    await esperar(t, find.text('Aparar a gravação'));
    await foto('gravar5_voltou');
    final crua = Directory(Store.temp).listSync().whereType<File>().singleWhere((f) => f.path.contains('/tela_'));
    await http.put(Uri.parse('$_pc/gravada.mp4'), body: crua.readAsBytesSync());

    await t.tap(find.text('Fazer meu vídeo'));
    await fora(10);
    await foto('gravar6_preparando');
    await esperar(t, find.textContaining('Montando o vídeo'), segundos: 300);
    expect(find.text('Pode fechar o app. Eu aviso quando ficar pronto.'), findsOneWidget);
    await foto('aviso1_montando');
    await pc('adb', 'shell input keyevent BACK');
    await esperar(t, find.text('Novo vídeo'));
    await pc('adb', 'shell input keyevent HOME');
    await fora(8);
    await pc('adb', 'shell cmd statusbar expand-notifications');
    await fora(3);
    await foto('aviso2_andando');
    await pc('pronto', ''); // o computador espera o aviso e toca nele
    await fora(20);
    await esperar(t, find.text('Ficou assim'), segundos: 90);
    await t.pump(const Duration(seconds: 5));
    await foto('aviso4_aberto');
    final servicos = await pc('adb', 'shell dumpsys activity services com.vinyapps.vixya_app');
    expect(servicos, isNot(contains('.Vigia')), reason: 'continuou perguntando depois de pronto');
    expect(servicos, isNot(contains('.Gravador')), reason: 'continuou gravando');
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('qualquer tela com som, e uma ligação no meio', (t) async {
    await pc('adb', 'shell appops set com.vinyapps.vixya_app PROJECT_MEDIA allow');
    await pc('adb', 'shell pm grant com.vinyapps.vixya_app android.permission.RECORD_AUDIO');
    await Store.load();
    // o som que o aparelho toca: um vídeo com um apito, que continua com o Vixya fora da tela
    final apito = File('${Store.temp}/apito.mp4')..writeAsBytesSync((await http.get(Uri.parse('$_pc/baixado.mp4'))).bodyBytes);
    final tocando = VideoPlayerController.file(apito, videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true));
    await tocando.initialize();
    await tocando.setLooping(true);

    Future<void> gravar(String nome) async {
      await t.pumpWidget(const SizedBox()); // fecha o cortador da vez anterior
      await t.pumpWidget(MaterialApp(theme: temaVixya(), home: const Scaffold(body: CutTab())));
      await esperar(t, find.text('Gravar a tela'));
      await t.tap(find.text('Gravar a tela'));
      await esperar(t, find.text('Começar a gravar'));
      await foto('${nome}1_folha');
      await t.tap(find.text('Começar a gravar'));
      await fora(5);
      await tocando.play();
      await fora(5);
      // o emulador lento às vezes perde a chamada: liga e atende até ela começar
      for (var i = 0; i < 8; i++) {
        if ((await pc('adb', """shell "dumpsys audio | grep 'Actual mode'" """)).contains('IN_CALL')) break;
        if (i.isEven) await pc('adb', 'emu gsm call 5551234');
        await fora(4);
        await pc('adb', 'shell input keyevent KEYCODE_CALL');
        await fora(3);
      }
      await fora(5);
      await foto('${nome}2_ligacao');
      final audio = await pc('adb', """shell "dumpsys audio | grep -i -E 'actual mode|silenced' | tail -8" """);
      // ignore: avoid_print
      print('$nome:\n${audio.trim()}');
      await pc('adb', 'emu gsm cancel 5551234');
      await fora(3);
      await pc('adb', 'shell am start -n com.vinyapps.vixya_app/.MainActivity');
      await fora(4);
    }

    /// Manda ao computador a gravação que está no cortador, para medir a imagem e o som.
    Future<void> entregar(String nome) async {
      await esperar(t, find.text('Dividir'));
      final f = t.widget<CutScreen>(find.byType(CutScreen)).projeto.trechos.first.fonte;
      expect(f.uri, startsWith('content://'));
      final copia = await Celular.copiar(Midia(f.uri, f.nome), File('${Store.temp}/$nome.mp4'));
      await http.put(Uri.parse('$_pc/$nome.mp4'), body: copia.readAsBytesSync());
    }

    await gravar('som');
    await esperar(t, find.textContaining('O Android calou o microfone')); // sem Acessibilidade, a chamada cala
    await foto('som3_calado');
    await t.tapAt(const Offset(200, 60));
    await entregar('som_gravado');
    await foto('som4_cortador');

    await pc('adb', 'shell settings put secure enabled_accessibility_services com.vinyapps.vixya_app/com.vinyapps.vixya_app.Chamadas');
    await pc('adb', 'shell settings put secure accessibility_enabled 1');
    await fora(3);
    expect(await Celular.chamadasLigadas(), isTrue);
    await gravar('ouvindo');
    await entregar('ouvindo_gravado');
    await foto('ouvindo3_voltou');
    expect(find.textContaining('O Android calou o microfone'), findsNothing, reason: 'com Acessibilidade, ouve durante a chamada');
    await tocando.dispose();
    await pc('adb', 'shell settings put secure accessibility_enabled 0');
    await pc('adb', 'shell settings delete secure enabled_accessibility_services');
    await fora(3); // ligada, ela deixa o Flutter descrevendo a tela, e o teste reclama ao acabar
  }, timeout: const Timeout(Duration(minutes: 8)));
}
