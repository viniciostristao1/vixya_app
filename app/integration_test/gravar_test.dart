import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vixya_app/celular.dart';
import 'package:vixya_app/config.dart';
import 'package:vixya_app/main.dart';
import 'package:vixya_app/store.dart';

const _pc = 'http://10.0.2.2:8123';

/// De "Gravar agora" ao aviso de prévia pronta, com outro app e a cortina de avisos do Android. O
/// computador (`anfitriao.py`) é a pessoa quando ela está fora do Vixya, e também o servidor.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('grava outro app, envia aparado e avisa quando fica pronto', (t) async {
    Future<String> pc(String o, String oQue) async =>
        (await http.get(Uri.parse('$_pc/$o?${Uri.encodeComponent(oQue)}'))).body;
    Future<void> foto(String nome) => pc('foto', nome);
    // com o Vixya fora da tela não há quadros, e `pump` esperaria por um para sempre
    Future<void> fora(int segundos) => Future<void>.delayed(Duration(seconds: segundos));
    Future<void> esperar(Finder f, {int segundos = 40}) async {
      for (var i = 0; i < segundos * 5 && f.evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(f, findsWidgets);
      await t.pump(const Duration(milliseconds: 900));
    }

    SharedPreferences.setMockInitialValues({
      'vixya_profiles': '[{"projectId":"p1","name":"Settings","descricao":"Ajustes do celular","cores":"#F59E18"}]',
    });
    Config.backendUrl = _pc;
    await pc('adb', 'shell appops set com.vinyapps.vixya_app PROJECT_MEDIA allow'); // a pergunta fica para o release
    await pc('adb', 'shell pm grant com.vinyapps.vixya_app android.permission.POST_NOTIFICATIONS');
    await Store.load();
    await Celular.ligar();
    await t.pumpWidget(const VixyaApp());

    await esperar(find.text('Novo vídeo'));
    await t.tap(find.text('Novo vídeo').first);
    await esperar(find.text('Gravar agora'));
    await foto('gravar1_novo');
    await t.tap(find.text('Gravar agora'));
    await esperar(find.text('Vou abrir o Settings'));
    await foto('gravar2_antes');
    await t.tap(find.text('Começar a gravar'));
    await fora(9);
    await foto('gravar3_no_outro_app');
    expect(await pc('adb', 'shell dumpsys window | grep mCurrentFocus'), contains('settings'));
    await pc('adb', 'shell input swipe 500 1700 500 600 600');
    await fora(4);
    await pc('adb', 'shell cmd statusbar expand-notifications');
    await fora(3);
    await foto('gravar4_aviso');
    await pc('adb', 'shell input tap 500 865'); // o cronômetro não deixa ler a tela para tocar pelo texto
    await fora(5);
    await esperar(find.text('Aparar a gravação'));
    await foto('gravar5_voltou');
    final crua = Directory(Store.temp).listSync().whereType<File>().singleWhere((f) => f.path.contains('/tela_'));
    await http.put(Uri.parse('$_pc/gravada.mp4'), body: crua.readAsBytesSync());

    await t.tap(find.text('Fazer meu vídeo'));
    await esperar(find.textContaining('Montando o vídeo'), segundos: 200);
    expect(find.text('Pode fechar o app. Eu aviso quando ficar pronto.'), findsOneWidget);
    await foto('aviso1_montando');
    await pc('adb', 'shell input keyevent BACK');
    await esperar(find.text('Novo vídeo'));
    await pc('adb', 'shell input keyevent HOME');
    await fora(8);
    await pc('adb', 'shell cmd statusbar expand-notifications');
    await fora(3);
    await foto('aviso2_andando');
    await pc('estado', 'WAITING_APPROVAL');
    await fora(10);
    await foto('aviso3_pronta');
    final tocou = await pc('tocar', 'Sua prévia está pronta');
    if (!tocou.startsWith('ok')) await pc('adb', 'shell input tap 500 840');
    await fora(5);
    await esperar(find.text('Ficou assim'));
    await t.pump(const Duration(seconds: 5));
    await foto('aviso4_aberto');
    final servicos = await pc('adb', 'shell dumpsys activity services com.vinyapps.vixya_app');
    expect(servicos, isNot(contains('.Vigia')), reason: 'continuou perguntando depois de pronto');
    expect(servicos, isNot(contains('.Gravador')), reason: 'continuou gravando');
  }, timeout: const Timeout(Duration(minutes: 10)));
}
