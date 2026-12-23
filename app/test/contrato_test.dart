import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vixya_app/api.dart';
import 'package:vixya_app/config.dart';
import 'package:vixya_app/post.dart';
import 'package:vixya_app/roteiro.dart';
import 'package:vixya_app/store.dart';

/// O app contra o servidor de verdade. Quem sobe o servidor e roda isto é
/// `/root/vixya/tools/contrato_app.py`; sem ele, o teste é pulado.
void main() {
  final endereco = Platform.environment['VIXYA_CONTRATO'];

  test('do envio ao vídeo salvo, com o servidor real', () async {
    final pasta = Directory.systemTemp.createTempSync('vixya_app_teste_');
    SharedPreferences.setMockInitialValues({});
    Config.backendUrl = endereco!;
    Config.token = 'ensaio';
    await Store.load(pasta: pasta.path);

    final app = AppProfile(name: 'Save List', descricao: 'Lista de compras', diferenciais: 'Sem anúncio', cores: '#F59E18');
    await Store.saveProfile(app);
    expect(app.projectId, isNotEmpty);

    final arquivo = File('${pasta.path}/tela ção.mp4')..writeAsBytesSync(List.filled(3000000, 7));
    final andou = <double>[];
    final id = await Api.createJob(
        files: [arquivo],
        fields: {...Jeito().campos, 'objective': 'Preço à vista', 'project_id': app.projectId},
        aoAndar: andou.add);
    expect((andou.length > 3, andou.last), (true, 1.0));
    await Store.addJob(id, projectId: app.projectId, objective: 'Preço à vista');

    Future<Job> esperar(String estado) async {
      for (var i = 0; i < 60; i++) {
        final j = await Store.applyStatus(id, await Api.status(id));
        if (j!.state == estado) return j;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      throw StateError('não chegou a $estado: ${Store.job(id)!.state}');
    }

    // a IA do servidor não escreveu: o vídeo espera o roteiro, com o motivo
    expect((await Api.health())['ia'], isTrue);
    final parado = await esperar('WAITING_SCRIPT');
    final s = await Api.status(id);
    expect((parado.esperaRoteiro, s['ia'], parado.temMotivo(s)), (true, true, true));
    await Api.requestVersion(id, plan: {
      'duration': 5,
      'look': 'warm',
      'scenes': [
        {'source': 'gravacao.mp4', 'start': 1, 'end': 4, 'effects': [{'op': 'circle', 'target_text': '6,99', 'x': null}]},
        {'source': 'print1.jpg', 'duration': 2, 'transition_out': 'whip', 'effects': <Object>[]},
      ],
      'voice_segments': [{'text': 'Oi', 'start': 3.2, 'end': null}],
    });
    final previa = await esperar('WAITING_APPROVAL');
    expect((previa.version, previa.duration), (2, 14.2));
    expect(Store.coverOf(previa)!.readAsStringSync(), 'capa');
    // editar as cenas no app: o servidor confere o plano com as regras do render
    final r = Roteiro.de((await Api.getPlan(id))!)..mover(1, 0);
    r.cenas[1]
      ..comecarEm(2)
      ..efeitos.add({'op': 'caption', 'text': 'Mais barato'});
    r.cenas.add(Cena.nova('print1.jpg')..falas.add(Fala('Baixe')));
    await Api.requestVersion(id, plan: r.toJson());
    expect((await esperar('WAITING_APPROVAL')).version, 3);
    final p = (await Api.getPlan(id))!;
    expect((p['duration'], p['look'], (p['voice_segments'] as List).length), (7.5, 'warm', 2));
    // "Pedir mudança": ela refaz o roteiro; se não consegue, volta a prévia de antes, com o motivo
    await Api.change(id, 'Mais curto');
    expect((await esperar('WAITING_APPROVAL')).version, 4);
    expect(textoDoPost(await Api.getPlan(id), null, ''), 'Mais curto');
    await Api.change(id, 'impossível');
    final igual = await esperar('WAITING_APPROVAL');
    expect((igual.version, igual.temMotivo(await Api.status(id))), (4, true));
    await Api.approve(id);
    final pronto = await esperar('COMPLETED');
    final video = await Api.download('/jobs/$id/video', Store.videoFile(id));
    expect(video.lengthSync(), 500000);

    // outro aparelho: o que está no servidor aparece, com o app certo
    await Store.load(pasta: Directory.systemTemp.createTempSync('vixya_app_teste_').path);
    Store.jobs.value = [];
    Store.profiles.value = [];
    await Store.sync();
    expect(Store.profiles.value.single.diferenciais, 'Sem anúncio');
    expect((Store.jobs.value.single.projectId, Store.jobs.value.single.objective), (app.projectId, 'Preço à vista'));

    await Store.deleteJob(pronto);
    expect(Store.jobs.value, isEmpty);
    await Store.sync();
    expect(Store.jobs.value, isEmpty, reason: 'vídeo apagado voltou');

    Config.token = 'errado';
    await expectLater(Api.health(), throwsA(isA<ApiError>().having((e) => e.status, 'status', 401)));
  }, skip: endereco == null ? 'só com tools/contrato_app.py' : false, timeout: const Timeout(Duration(seconds: 60)));
}
