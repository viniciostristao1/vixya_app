import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixya_app/corte/projeto.dart';
import 'package:vixya_app/i18n.dart';
import 'package:vixya_app/screens/cut_tab.dart';
import 'package:vixya_app/screens/new_video_screen.dart';
import 'package:vixya_app/store.dart';

import 'apoio.dart';

/// Gravar a tela pelo próprio Vixya: para o vídeo de um app ("Gravar agora") ou qualquer outra coisa (aba Cortar).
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
    // 23,4 s gravados: saem a abertura do outro app (1,6 e um pouco) e os 2 da volta
    await t.tap(find.text('Fazer meu vídeo'));
    await assentar(t);
    final t1 = motor.feitos.single.$1.trechos.single;
    expect(t1.ini, closeTo(2.4, .01));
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

  // ---------------------------------------------------------------- qualquer tela, com som
  const aba = Scaffold(body: CutTab());

  teste('grava qualquer tela com som, guarda na galeria e abre no cortador', (t) async {
    await preparar();
    await mostrar(t, aba, foto: 'gravar_tudo', depois: () => tocar(t, 'Gravar a tela'));
    expect(find.text('Para ouvir a chamada, falta um ajuste. Toque para ver.'), findsOneWidget);
    await tocar(t, 'Começar a gravar');
    expect((pedido()['som'], pedido()['destino'], pedido()['pacote']), (true, null, ''));
    expect(find.text('Salvo na galeria. Aqui dá para cortar.'), findsOneWidget);
    expect(find.text('Dividir'), findsOneWidget);
  });

  teste('sem som não pede o microfone; com som e sem permissão, explica e não grava', (t) async {
    await preparar();
    deixaOuvir = false;
    await mostrar(t, aba, depois: () => tocar(t, 'Gravar a tela'));
    await tocar(t, 'Começar a gravar');
    expect(find.text(tr('semMicrofone')), findsOneWidget);
    expect(pedidosAoAndroid.where((c) => c.method == 'gravarTela'), isEmpty);
    await tocar(t, 'Gravar a tela');
    await tocar(t, 'Sem som');
    expect(find.text('Som das chamadas'), findsNothing);
    await tocar(t, 'Começar a gravar');
    expect(pedido()['som'], false);
  });

  teste('ligar o som das chamadas', (t) async {
    await preparar();
    await mostrar(t, aba, foto: 'chamadas', depois: () async {
      await tocar(t, 'Gravar a tela');
      await tocar(t, 'Som das chamadas');
    });
    await tocar(t, 'Abrir Acessibilidade');
    await tocar(t, 'Dados do Vixya');
    expect([for (final c in pedidosAoAndroid.where((c) => c.method == 'ajustes')) c.arguments], ['acessibilidade', 'app']);
    await t.tapAt(const Offset(200, 40));
    await t.pumpAndSettle();
    ouveChamadas = true; // ligou lá fora e voltou
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('Pronto. Use o viva-voz.'), findsOneWidget);
  });

  teste('a chamada saiu sem as vozes: diz por quê, e a gravação continua valendo', (t) async {
    await preparar();
    telaGravada = {'uri': 'content://tela', 'util': 1.6, 'calado': true};
    await mostrar(t, aba, depois: () => tocar(t, 'Gravar a tela'));
    await tocar(t, 'Começar a gravar');
    expect(find.textContaining('O Android calou o microfone'), findsOneWidget);
    await t.tapAt(const Offset(200, 40));
    await t.pumpAndSettle();
    expect(find.text('Dividir'), findsOneWidget);
  });

  teste('as folhas de gravar cabem em celular pequeno, com letra grande, nas três línguas', (t) async {
    await preparar();
    for (final l in AppLanguage.values) {
      langCtrl.current.value = l;
      await t.pumpWidget(const SizedBox());
      await mostrar(t, aba, tamanho: const Size(340, 640), letra: 1.3);
      await t.ensureVisible(find.text(tr('gravarTela')));
      await tocar(t, tr('gravarTela'));
      expect(t.takeException(), isNull, reason: 'gravar em ${l.label}');
      await t.ensureVisible(find.text(tr('somChamadas')));
      await tocar(t, tr('somChamadas'));
      expect(t.takeException(), isNull, reason: 'chamadas em ${l.label}');
    }
  });

  test('gravação curta demais não é aparada', () {
    const curta = Fonte(uri: '/x.mp4', nome: 'x', duracao: 4, tamanho: Size(1080, 2400));
    expect(Projeto.daTela(curta, 1.5).duracao, 4);
    expect(Projeto.daTela(gravacao, 0).duracao, closeTo(20.6, .01));
  });
}
