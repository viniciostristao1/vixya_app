import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vixya_app/api.dart';
import 'package:vixya_app/config.dart';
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

    expect((await esperar('WAITING_SCRIPT')).esperaRoteiro, isTrue);
    await Api.requestVersion(id, plan: {'duration': 2, 'scenes': [{'source': 'video1', 'duration': 2}]});
    final previa = await esperar('WAITING_APPROVAL');
    expect((previa.version, previa.duration), (2, 14.2));
    expect(Store.coverOf(previa)!.readAsStringSync(), 'capa');
    expect((await Api.getPlan(id))!['duration'], 2);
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
