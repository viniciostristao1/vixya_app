import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:vixya_app/celular.dart';
import 'package:vixya_app/corte/motor.dart';
import 'package:vixya_app/corte/projeto.dart';

const _pc = 'http://10.0.2.2:8123';

/// Corta vídeos num Android de verdade. O computador (`anfitriao.py`) dá os originais e guarda os
/// resultados, que `conferir.py` mede e fotografa. O tempo está escrito na imagem de cada um.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final motor = Motor.atual;
  late Directory pasta;
  late Fonte baixado, tela, webm;

  setUpAll(() async {
    pasta = (await getTemporaryDirectory()).createTempSync('teste_');
    Future<Fonte> trazer(String nome) async {
      final r = await http.get(Uri.parse('$_pc/$nome'));
      final f = File('${pasta.path}/$nome')..writeAsBytesSync(r.bodyBytes);
      return motor.abrir(f.path, nome);
    }

    baixado = await trazer('baixado.mp4');
    tela = await trazer('tela.mp4');
    webm = await trazer('baixado.webm');
  });

  /// Monta, confere duração e tamanho, e devolve ao computador para alguém olhar.
  Future<void> montar(String nome, Projeto p, Size tamanho, {Saida saida = Saida.galeria}) async {
    final f = File('${pasta.path}/saida_$nome.mp4');
    final andou = <double>[];
    final relogio = Stopwatch()..start();
    await motor.exportar(p, f, saida: saida, aoAndar: andou.add);
    // ignore: avoid_print
    print('$nome: ${p.duracaoFinal.toStringAsFixed(1)} s de vídeo em ${relogio.elapsedMilliseconds} ms, ${andou.length} avisos');
    final pronto = await motor.abrir(f.path, nome);
    await http.put(Uri.parse('$_pc/$nome.mp4'), body: await f.readAsBytes());
    expect(pronto.duracao, closeTo(p.duracaoFinal, .15));
    expect(pronto.tamanho, tamanho);
    expect(pronto.som, p.som ? 'audio/mp4a-latm' : '');
    expect(andou, isNotEmpty);
    f.deleteSync();
  }

  testWidgets('abre o que o celular tem', (_) async {
    for (final (f, dur, tamanho, som) in [
      (baixado, 60, const Size(1280, 720), 'audio/mp4a-latm'),
      (tela, 10, const Size(1080, 2400), 'audio/mp4a-latm'),
      (webm, 10, const Size(640, 360), 'audio/opus'),
    ]) {
      expect(f.duracao, closeTo(dur, .1));
      expect((f.tamanho, f.som), (tamanho, som));
    }
    await expectLater(motor.abrir('${pasta.path}/nada.mp4', 'nada'), throwsA(isA<MotorErro>()));
  });

  testWidgets('miniaturas da fita', (_) async {
    final vieram = <int>{};
    await for (final (i, jpg) in motor.quadros(baixado, [for (var i = 0; i < 8; i++) i * 7.0], const Size(107, 60))) {
      vieram.add(i);
      expect(jpg.length, greaterThan(300));
    }
    expect(vieram.length, 8);
    expect((await motor.quadro(tela, 5))!.height, 480);
  });

  testWidgets('corta no ponto, longe do quadro-chave', (_) async {
    await montar('1_corte', Projeto([Trecho(baixado, 12.4, 16.9)]), const Size(1280, 720));
  });

  testWidgets('junta três pedaços e acelera', (_) async {
    await montar(
        '2_pedacos',
        Projeto([Trecho(baixado, 2, 4), Trecho(baixado, 21, 24), Trecho(baixado, 50, 52)], velocidade: 1.5),
        const Size(1280, 720));
  });

  testWidgets('em pé, cortando as bordas para a esquerda', (_) async {
    await montar('3_em_pe', Projeto([Trecho(baixado, 5, 8)], formato: Formato.emPe, foco: -1, titulo: 'Olha só isto'),
        const Size(720, 1280));
  });

  testWidgets('em pé, inteiro com fundo, dois vídeos, a 2x', (_) async {
    await montar(
        '4_inteiro',
        Projeto([Trecho(baixado, 30, 33), Trecho(tela, 1, 4)],
            formato: Formato.emPe, inteiro: true, titulo: 'Dois vídeos num só, com título comprido', velocidade: 2),
        const Size(720, 1280));
  });

  testWidgets('leve e sem som', (_) async {
    await montar('5_leve', Projeto([Trecho(tela, 2, 7)], som: false), const Size(720, 1600), saida: Saida.leve);
  });

  testWidgets('webm vira mp4', (_) async {
    await montar('6_webm', Projeto([Trecho(webm, 3.3, 6.3), Trecho(webm, 8, 9)], velocidade: 1.25), const Size(640, 360));
  });

  testWidgets('gravação de tela preparada para o servidor', (_) async {
    await montar('7_envio', Projeto([Trecho(tela, 0, 3), Trecho(tela, 6, 9)]), const Size(864, 1920), saida: Saida.envio);
  });

  testWidgets('aparelho que não monta neste tamanho: sai menor, em vez de falhar', (_) async {
    // o codificador do emulador não passa de 2048 pixels, e esta gravação tem 2400
    await montar('9_menor', Projeto([Trecho(tela, 0, 2), Trecho(tela, 6, 8)]), const Size(576, 1280));
  });

  testWidgets('parar no meio', (_) async {
    final f = File('${pasta.path}/parado.mp4');
    final fim = expectLater(motor.exportar(Projeto([Trecho(tela, 0, 10)], formato: Formato.quadrado), f), throwsA(isA<Parado>()));
    await Future<void>.delayed(const Duration(seconds: 1));
    await motor.parar();
    await fim;
  });

  testWidgets('vídeo compartilhado por outro app, lido no lugar', (_) async {
    await Celular.ligar();
    final chegou = Completer<Midia>();
    Celular.recebidos.addListener(() => chegou.complete(Celular.recebidos.value.single));
    final r = await http.get(Uri.parse('$_pc/compartilhar?baixado.mp4'));
    final m = await chegou.future.timeout(const Duration(seconds: 20), onTimeout: () => fail('não chegou: ${r.body}'));
    expect((m.nome, m.video), ('baixado.mp4', true));
    expect(m.uri, startsWith('content://'));
    await montar('8_compartilhado', Projeto([Trecho(await motor.abrir(m.uri, m.nome), 40.2, 42.2)]), const Size(1280, 720));
    final copia = await Celular.copiar(m, File('${pasta.path}/copia.${m.extensao}'));
    expect(copia.lengthSync(), File('${pasta.path}/baixado.mp4').lengthSync());
  });
}
