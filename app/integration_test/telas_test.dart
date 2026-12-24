import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vixya_app/celular.dart';
import 'package:vixya_app/config.dart';
import 'package:vixya_app/corte/fita.dart';
import 'package:vixya_app/main.dart';
import 'package:vixya_app/screens/edit_video_screen.dart';
import 'package:vixya_app/store.dart';
import 'package:vixya_app/theme.dart';

const _pc = 'http://10.0.2.2:8123';

/// O app inteiro num Android de verdade: recebe um vídeo, corta e salva na galeria. O computador
/// (`anfitriao.py`) compartilha o vídeo, fotografa a tela e olha a galeria.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('do compartilhar até a galeria', (t) async {
    SharedPreferences.setMockInitialValues({
      'vixya_profiles': '[{"projectId":"p1","name":"Save List","descricao":"Lista","cores":"#F59E18"}]',
    });
    Config.backendUrl = _pc;
    Config.token = 'teste'; // se um pedido escapar para o servidor de verdade, ele recusa
    await Store.load();
    await Celular.ligar();
    await t.pumpWidget(const VixyaApp());

    Future<void> esperar(Finder f, {int segundos = 30}) async {
      for (var i = 0; i < segundos * 5 && f.evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(f, findsWidgets);
      await t.pump(const Duration(milliseconds: 700));
    }

    Future<void> foto(String nome) => http.get(Uri.parse('$_pc/foto?$nome'));
    String agulha() => t.widget<Text>(find.byKey(const Key('agulha'))).data!;

    await t.pump(const Duration(seconds: 2));
    await foto('tela1_inicio');
    await http.get(Uri.parse('$_pc/compartilhar?baixado.mp4'));
    await esperar(find.text('O que fazer com ele?'));
    await foto('tela2_recebido');
    await t.tap(find.text('Cortar um vídeo'));
    await esperar(find.text('Dividir'));
    await t.pump(const Duration(seconds: 15)); // miniaturas: o emulador leva ~1 s em cada
    await foto('tela3_cortador');

    await t.timedDrag(find.byType(Fita), const Offset(-260, 0), const Duration(milliseconds: 900));
    await t.pump(const Duration(seconds: 8));
    final parou = agulha();
    expect(parou, isNot('0:00,0'));
    await foto('tela4_arrastou');

    await t.tap(find.byIcon(Icons.play_arrow_rounded));
    await t.pump(const Duration(seconds: 4));
    expect(agulha(), isNot(parou), reason: 'o vídeo não andou');
    await t.tap(find.byIcon(Icons.pause_rounded));
    await t.pump(const Duration(milliseconds: 500));

    await t.tap(find.text('Começa aqui'));
    await t.pump(const Duration(milliseconds: 800));
    await t.timedDragFrom(t.getCenter(find.byType(Fita)) + const Offset(90, 0), const Offset(-40, 0),
        const Duration(milliseconds: 900));
    await t.pump(const Duration(seconds: 2));
    await t.tap(find.text('Termina aqui'));
    await t.pump(const Duration(seconds: 1));
    final p = Store.corte.value!;
    expect(p.trechos.single.ini, greaterThan(5));
    expect(p.duracao, lessThan(12), reason: 'era para sobrar só um pedacinho');
    await t.tap(find.text('Formato'));
    await esperar(find.text('Em pé'));
    await t.tap(find.text('Em pé'));
    await t.pump(const Duration(seconds: 1));
    await foto('tela5_formato');
    await t.tapAt(const Offset(200, 120));
    await t.pump(const Duration(seconds: 1));

    await t.tap(find.text('Salvar'));
    await esperar(find.text('Salvar na galeria'));
    await t.tap(find.text('Salvar na galeria'));
    await t.pump(const Duration(seconds: 3));
    await foto('tela6_salvando');
    await esperar(find.text('Salvo na galeria'), segundos: 240);
    await foto('tela7_salvo');
    final galeria = (await http.get(Uri.parse('$_pc/galeria'))).body;
    expect(galeria, contains('Vixya'), reason: galeria);
  }, timeout: const Timeout(Duration(minutes: 9)));

  testWidgets('a cena de um vídeo montado', (t) async {
    final f = Store.midiaDe('v1', 'gravacao.mp4')..parent.createSync(recursive: true);
    f.writeAsBytesSync((await http.get(Uri.parse('$_pc/tela.mp4'))).bodyBytes);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: temaVixya(),
      home: const EditVideoScreen(jobId: 'v1', plano: {
        'duration': 5.0,
        'scenes': [
          {'source': 'gravacao.mp4', 'start': 1.0, 'duration': 2.0, 'effects': [{'op': 'text', 'text': 'Primeira'}]},
          {'source': 'gravacao.mp4', 'start': 6.0, 'duration': 3.0, 'effects': [{'op': 'text', 'text': 'Segunda'}]},
        ],
        'voice_segments': [{'text': 'Fala da segunda', 'start': 2.0}],
      }),
    ));
    await t.pump(const Duration(seconds: 6));
    await http.get(Uri.parse('$_pc/foto?cena1_lista'));
    await t.tap(find.text('Segunda'));
    await t.pump(const Duration(seconds: 12));
    await http.get(Uri.parse('$_pc/foto?cena2_aberta'));
    await t.timedDrag(find.byType(Fita), const Offset(120, 0), const Duration(milliseconds: 900));
    await t.pump(const Duration(seconds: 6));
    await http.get(Uri.parse('$_pc/foto?cena3_outro_momento'));
    expect(find.text('Fala da segunda'), findsOneWidget);
    expect(find.text('3,0 s'), findsOneWidget);
  }, timeout: const Timeout(Duration(minutes: 4)));
}
