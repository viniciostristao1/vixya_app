import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixya_app/celular.dart';
import 'package:vixya_app/post.dart';
import 'package:vixya_app/screens/shell.dart';
import 'package:vixya_app/screens/video_screen.dart';
import 'package:vixya_app/store.dart';

import 'apoio.dart';

/// O vídeo depois de enviado: roteiro e mudança pela IA, o texto do post e o aviso de pronto.
void main() {
  apoiar();

  Map<Object?, Object?>? vigiado() =>
      pedidosAoAndroid.where((c) => c.method == 'vigiar').lastOrNull?.arguments as Map<Object?, Object?>?;
  Future<void> tocar(WidgetTester t, String texto) async {
    await t.tap(find.text(texto).last);
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 400));
  }

  // ---------------------------------------------------------------- a IA do servidor
  teste('com a IA, a mudança vai direto ao servidor', (t) async {
    await preparar();
    ia = true;
    await mostrar(t, const VideoScreen('a1'), foto: 'mudar_ia', depois: () => tocar(t, 'Pedir mudança'));
    await t.enterText(find.byType(TextField), 'Mais curto, sem música');
    await tocar(t, 'Refazer a prévia');
    expect(mandado['/jobs/a1/change'], contains('Mais curto, sem música'));
    expect(copiado, isNull);
  });

  teste('sem a IA, o pedido de mudança continua indo pelo Claude, e o aviso espera por ele', (t) async {
    await preparar();
    await mostrar(t, const VideoScreen('a1'), depois: () => tocar(t, 'Pedir mudança'));
    await t.enterText(find.byType(TextField), 'Mais curto');
    await tocar(t, 'Copiar o pedido');
    expect(copiado, 'Muda o vídeo do Vixya (a1): Mais curto');
    expect(mandado, isEmpty);
    expect(vigiado()!['espera'], 'WAITING_APPROVAL/1');
  });

  teste('a mudança que não deu certo diz por quê, e a prévia continua', (t) async {
    await preparar();
    ia = true;
    motivos['a1'] = 'a cota grátis de hoje acabou';
    await mostrar(t, const VideoScreen('a1'));
    expect(find.text('Não consegui mudar: a cota grátis de hoje acabou. A prévia é a de antes.'), findsOneWidget);
  });

  teste('o roteiro automático que não saiu diz por quê e deixa tentar de novo', (t) async {
    await preparar();
    ia = true;
    motivos['b1'] = 'a cota grátis de hoje acabou';
    await mostrar(t, const VideoScreen('b1'), foto: 'sem_roteiro');
    expect(find.text('O roteiro automático não saiu: a cota grátis de hoje acabou.'), findsOneWidget);
    await tocar(t, 'Tentar de novo');
    expect(mandado, contains('/jobs/b1/version'));
    expect(find.text('Copiar o pedido'), findsOneWidget, reason: 'o Claude continua sendo uma saída');
  });

  teste('sem IA e sem motivo, só o caminho do Claude', (t) async {
    await preparar();
    await mostrar(t, const VideoScreen('b1'));
    expect(find.textContaining('roteiro automático'), findsNothing);
    expect(find.text('Tentar de novo'), findsNothing);
    await tocar(t, 'Copiar o pedido');
    expect((vigiado()!['id'], vigiado()!['espera']), ('b1', 'WAITING_SCRIPT/1'));
  });

  // ---------------------------------------------------------------- o texto do post
  const plano = {'post': 'Compare os mercados antes de sair de casa.', 'hashtags': ['economia', 'compras']};
  const doPlano = 'Compare os mercados antes de sair de casa.\n\n#economia #compras';

  teste('o texto do post vem do roteiro, e o que a pessoa muda fica guardado', (t) async {
    await preparar();
    planos['a2'] = plano;
    await mostrar(t, const VideoScreen('a2'), foto: 'post', depois: () => tocar(t, 'Texto do post'));
    expect(find.text(doPlano), findsOneWidget);
    await tocar(t, 'Copiar o texto');
    expect(copiado, doPlano);
    expect(Store.job('a2')!.post, isEmpty, reason: 'não mexeu: um roteiro novo ainda pode trazer outro texto');
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(seconds: 1)); // o recado sai da frente dos botões
    }
    await tocar(t, 'Texto do post');
    await t.enterText(find.byType(TextField), 'Do meu jeito');
    await t.tapAt(const Offset(200, 60)); // fecha a folha sem copiar
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    await tocar(t, 'Texto do post');
    expect(find.text('Do meu jeito'), findsOneWidget);
  });

  test('vídeo antigo, sem texto no roteiro: monta com o que sabe do app', () {
    final app = AppProfile(
        name: 'Save List', descricao: 'Lista de compras com o menor preço', funcionalidades: 'comparar mercados, dividir', cta: 'baixe grátis');
    expect(textoDoPost(null, app, 'O menor preço perto de você'),
        'O menor preço perto de você.\nLista de compras com o menor preço.\nBaixe grátis.\n\n#comparar #mercados #dividir #SaveList');
    expect(textoDoPost(const {}, null, ''), '');
    expect(textoDoPost(const {'post': ' Oi! ', 'hashtags': <Object>[]}, app, 'x'), 'Oi!');
  });

  // ---------------------------------------------------------------- o aviso de pronto
  teste('enquanto monta, o aviso fica ligado', (t) async {
    await preparar();
    await mostrar(t, const VideoScreen('c1'));
    expect((vigiado()!['id'], vigiado()!['espera']), ('c1', ''));
    expect((vigiado()!['textos']! as Map)['nome'], 'Taskix');
    expect(find.text('Pode fechar o app. Eu aviso quando ficar pronto.'), findsOneWidget);
  });

  teste('vídeo parado não liga aviso nenhum', (t) async {
    await preparar();
    await mostrar(t, const VideoScreen('a1'));
    expect(vigiado(), isNull);
    expect(pedidosAoAndroid.lastWhere((c) => c.method == 'olhando').arguments, 'a1');
  });

  teste('tocar no aviso abre o vídeo, uma vez só', (t) async {
    await preparar();
    await mostrar(t, const Shell());
    Celular.tocado.value = 'a1';
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Ficou assim'), findsOneWidget);
    Celular.tocado.value = 'a1';
    await t.pump(const Duration(milliseconds: 600));
    expect(VideoScreen.abertos, ['a1']);
    Celular.tocado.value = 'nao_existe';
    await t.pump(const Duration(milliseconds: 600));
    expect(VideoScreen.abertos, ['a1']);
  });
}
