import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixya_app/corte/projeto.dart';
import 'package:vixya_app/screens/new_video_screen.dart';
import 'package:vixya_app/store.dart';

import 'apoio.dart';

/// Gravar a tela pelo próprio Vixya: do toque em "Gravar agora" à gravação aparada na tela do novo vídeo.
void main() {
  apoiar();

  Map<Object?, Object?> pedido() => pedidosAoAndroid.lastWhere((c) => c.method == 'gravarTela').arguments as Map<Object?, Object?>;
  Future<void> tocar(WidgetTester t, String texto) async {
    await t.tap(find.text(texto).last);
    await t.pumpAndSettle();
  }

  teste('acha o app pelo nome, grava e já entrega aparado', (t) async {
    await preparar();
    await mostrar(t, NewVideoScreen(app: Store.profile('p1')), foto: 'gravar', depois: () => tocar(t, 'Gravar agora'));
    expect(find.text('Vou abrir o Save List'), findsOneWidget);
    await tocar(t, 'Começar a gravar');
    expect(pedido()['pacote'], 'com.vinyapps.lista');
    expect(find.text('Gravado. Já tirei o começo e o fim.'), findsOneWidget);
    expect(find.text('Gravar agora'), findsNothing);
    expect(find.text('Aparar a gravação'), findsOneWidget);
    // 23,4 s gravados: sai até meio segundo depois de o app abrir (1,6) e os 2 da volta
    await t.tap(find.text('Fazer meu vídeo'));
    await assentar(t);
    final t1 = motor.feitos.single.$1.trechos.single;
    expect(t1.ini, closeTo(2, .01));
    expect(t1.fim, closeTo(21.4, .01));
  });

  teste('sem achar pelo nome, a pessoa escolhe uma vez e fica guardado', (t) async {
    await preparar();
    await mostrar(t, NewVideoScreen(app: Store.profile('p2')), foto: 'qual_app', depois: () => tocar(t, 'Gravar agora'));
    expect(find.text('Qual app vamos gravar?'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'zá');
    await t.pumpAndSettle();
    expect(find.text('Zap'), findsNothing);
    await t.enterText(find.byType(TextField).last, 'ZA');
    await t.pumpAndSettle();
    expect(find.text('Agenda'), findsNothing);
    await tocar(t, 'Zap');
    await tocar(t, 'Começar a gravar');
    expect(pedido()['pacote'], 'org.zap');
    expect(Store.profile('p2')!.pacote, 'org.zap');
    await Store.load(pasta: Store.temp);
    expect(Store.profile('p2')!.pacote, 'org.zap', reason: 'continua valendo depois de fechar o app');
  });

  teste('trocar de app na hora de gravar', (t) async {
    await preparar();
    await mostrar(t, NewVideoScreen(app: Store.profile('p1')), depois: () => tocar(t, 'Gravar agora'));
    await tocar(t, 'Outro app');
    await tocar(t, 'Agenda');
    expect(find.text('Vou abrir o Agenda'), findsOneWidget);
    await tocar(t, 'Começar a gravar');
    expect(pedido()['pacote'], 'org.agenda');
  });

  teste('vídeo avulso também grava', (t) async {
    await preparar();
    await mostrar(t, const NewVideoScreen(app: null), depois: () => tocar(t, 'Gravar agora'));
    await tocar(t, 'Zap');
    await tocar(t, 'Começar a gravar');
    expect(find.text('Aparar a gravação'), findsOneWidget);
  });

  teste('não deixou gravar: nada muda; não conseguiu: explica', (t) async {
    await preparar();
    telaGravada = null;
    await mostrar(t, NewVideoScreen(app: Store.profile('p1')), depois: () => tocar(t, 'Gravar agora'));
    await tocar(t, 'Começar a gravar');
    expect(find.byType(SnackBar), findsNothing);
    telaGravada = PlatformException(code: 'gravar');
    await tocar(t, 'Gravar agora');
    await tocar(t, 'Começar a gravar');
    expect(find.textContaining('Não consegui gravar a tela'), findsOneWidget);
    expect(find.text('Gravar agora'), findsOneWidget);
  });

  test('gravação curta demais não é aparada', () {
    const curta = Fonte(uri: '/x.mp4', nome: 'x', duracao: 4, tamanho: Size(1080, 2400));
    expect(Projeto.daTela(curta, 1.5).duracao, 4);
    expect(Projeto.daTela(gravacao, 0).duracao, closeTo(21, .01));
  });
}
