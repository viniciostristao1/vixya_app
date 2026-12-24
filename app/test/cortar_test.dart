import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixya_app/celular.dart';
import 'package:vixya_app/corte/fita.dart';
import 'package:vixya_app/corte/motor.dart';
import 'package:vixya_app/corte/projeto.dart';
import 'package:vixya_app/i18n.dart';
import 'package:vixya_app/screens/cut_screen.dart';
import 'package:vixya_app/screens/new_video_screen.dart';
import 'package:vixya_app/screens/save_cut_sheet.dart';
import 'package:vixya_app/screens/shell.dart';
import 'package:vixya_app/screens/video_screen.dart';
import 'package:vixya_app/store.dart';

import 'apoio.dart';

void main() {
  apoiar();

  Projeto tres() => Projeto.de(serra).dividir(14)!.dividir(52)!;
  final inteira = Projeto.de(serra);

  /// O tempo debaixo da agulha, como está escrito na tela.
  String agulha(WidgetTester t) => t.widget<Text>(find.byKey(const Key('agulha'))).data!;

  Future<void> irPara(WidgetTester t, String minuto) async {
    await t.tap(find.byKey(const Key('agulha')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), minuto);
    await t.tap(find.text('Ir'));
    await t.pumpAndSettle();
  }

  Future<void> tocarEm(WidgetTester t, String texto) async {
    await t.ensureVisible(find.text(texto));
    await t.tap(find.text(texto));
    await t.pumpAndSettle();
  }

  final telas = <String, (Widget Function(), double)>{
    'editor': (() => CutScreen(inteira), -250),
    'editor_pedacos': (() => CutScreen(tres()), -290),
    'editor_em_pe': (() => CutScreen(inteira.com(formato: Formato.emPe, foco: -.35)), -220),
    'editor_inteiro': (
      () => CutScreen(inteira.com(formato: Formato.emPe, inteiro: true, titulo: 'O dia inteiro numa trilha')),
      -330
    ),
    'aparar': (() => CutScreen(Projeto.de(gravacao), soAparar: true), -200),
  };

  for (final MapEntry(key: nome, value: (tela, arrasto)) in telas.entries) {
    teste('tela $nome', (t) async {
      await preparar();
      await mostrar(t, tela(), foto: nome, depois: () async {
        await t.drag(find.byType(Fita), Offset(arrasto, 0));
        await assentar(t, vezes: 10);
      });
      expect(t.takeException(), isNull);
      expect(agulha(t), isNot('0:00,0'));
    });
  }

  teste('aba Cortar, com um corte para continuar', (t) async {
    await preparar();
    Store.corte.value = tres();
    await mostrar(t, const Shell(), foto: 'cortar', depois: () async => tocarEm(t, 'Cortar'));
    await tocarEm(t, 'Continuar de onde parei');
    await assentar(t);
    expect(find.text('Dividir'), findsOneWidget);
    expect(orientacao, ['DeviceOrientation.portraitUp']);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(orientacao, isEmpty);
    await tocarEm(t, 'Apps');
  });

  teste('nada estoura em celular pequeno, com letra grande, nas três línguas', (t) async {
    await preparar();
    for (final l in AppLanguage.values) {
      langCtrl.current.value = l;
      final todas = {
        for (final e in telas.entries) e.key: e.value.$1,
        'salvar': () => Scaffold(body: SaveCutSheet(inteira)),
      };
      for (final MapEntry(key: nome, value: tela) in todas.entries) {
        await t.pumpWidget(const SizedBox());
        await mostrar(t, tela(), tamanho: const Size(340, 640), letra: 1.3);
        expect(t.takeException(), isNull, reason: '$nome em ${l.label}');
      }
      for (final chave in ['formato', 'velocidade', 'ordem', 'tituloVideo']) {
        await t.pumpWidget(const SizedBox());
        await mostrar(t, CutScreen(tres().com(formato: Formato.emPe)), tamanho: const Size(340, 640), letra: 1.3);
        await tocarEm(t, tr(chave));
        expect(t.takeException(), isNull, reason: '$chave em ${l.label}');
      }
    }
  });

  teste('as sete ferramentas ficam à vista e no mesmo lugar, até em celular pequeno', (t) async {
    await preparar();
    const nomes = ['formato', 'tituloVideo', 'velocidade', 'comSom', 'juntarVideo', 'ordem', 'tirarFoto'];
    for (final l in AppLanguage.values) {
      langCtrl.current.value = l;
      for (final (tamanho, letra) in [(const Size(407, 904), 1.0), (const Size(340, 640), 1.3)]) {
        Future<List<Rect>> lugares(Projeto p) async {
          await t.pumpWidget(const SizedBox());
          await mostrar(t, CutScreen(p), tamanho: tamanho, letra: letra);
          return [
            for (final n in nomes)
              t.getRect(find.ancestor(of: find.text(tr(n)).hitTestable(), matching: find.byType(InkWell)).first)
          ];
        }

        final r = await lugares(inteira);
        expect(await lugares(tres()), r, reason: '${l.label}, $tamanho');
        expect({for (final x in r.take(4)) (x.top, x.bottom)}, hasLength(1), reason: 'fileira de cima, ${l.label}');
        expect({for (final x in r.skip(4)) (x.top, x.bottom)}, hasLength(1), reason: 'fileira de baixo, ${l.label}');
        expect(r.every((x) => x.height >= 48), isTrue, reason: 'pequeno demais para o dedo');
      }
    }
  });

  teste('"Ordem" apagada diz o que falta, e acende com dois pedaços', (t) async {
    await preparar();
    await mostrar(t, CutScreen(inteira));
    await tocarEm(t, 'Ordem');
    expect(find.text('Para mudar a ordem, divida o vídeo ou junte outro.'), findsOneWidget);
    expect(find.text('Segure e arraste para mudar a ordem.'), findsNothing);
    await irPara(t, '0:20');
    await tocarEm(t, 'Dividir');
    await tocarEm(t, 'Ordem');
    expect(find.text('Segure e arraste para mudar a ordem.'), findsOneWidget);
  });

  teste('arrastar, começar, terminar e desfazer', (t) async {
    await preparar();
    await mostrar(t, CutScreen(inteira));
    await t.drag(find.byType(Fita), const Offset(-240, 0));
    await t.pumpAndSettle();
    expect(agulha(t), isNot('0:00,0'));
    await irPara(t, '0:20');
    expect(agulha(t), '0:20,0');
    await tocarEm(t, 'Começa aqui');
    expect((agulha(t), Store.corte.value!.duracao), ('0:00,0', 76));
    await irPara(t, '40');
    await tocarEm(t, 'Termina aqui');
    expect([for (final x in Store.corte.value!.trechos) (x.ini, x.fim)], [(20.0, 60.0)]);
    await t.tap(find.byIcon(Icons.undo_rounded));
    await t.tap(find.byIcon(Icons.undo_rounded));
    await t.pumpAndSettle();
    expect((Store.corte.value!.duracao, agulha(t)), (96, '0:20,0'));
  });

  teste('tirar um pedaço do meio', (t) async {
    await preparar();
    await mostrar(t, CutScreen(inteira));
    await tocarEm(t, 'Apagar pedaço');
    expect(find.textContaining('Divida antes e depois'), findsOneWidget);
    await irPara(t, '0:20');
    await tocarEm(t, 'Dividir');
    await irPara(t, '0:50');
    await tocarEm(t, 'Dividir');
    await irPara(t, '0:30');
    expect(find.text('Pedaço 2 de 3, com 0:30,0. Apagar tira só ele.'), findsOneWidget);
    await tocarEm(t, 'Apagar pedaço');
    expect([for (final x in Store.corte.value!.trechos) (x.ini, x.fim)], [(0.0, 20.0), (50.0, 96.0)]);
    expect(agulha(t), '0:20,0');
  });

  teste('puxar a ponta do pedaço', (t) async {
    await preparar();
    await mostrar(t, CutScreen(inteira));
    await irPara(t, '1:36');
    final meio = t.getCenter(find.byType(Fita));
    final dedo = await t.startGesture(meio + const Offset(8, 20));
    for (var i = 0; i < 12; i++) {
      await dedo.moveBy(const Offset(-15, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(find.textContaining('Este pedaço fica com'), findsOneWidget);
    await dedo.up();
    await t.pumpAndSettle();
    final p = Store.corte.value!;
    expect(p.trechos.single.ini, 0);
    expect(p.duracao, inInclusiveRange(70, 88));
    await t.tap(find.byIcon(Icons.undo_rounded));
    await t.pumpAndSettle();
    expect(Store.corte.value!.duracao, 96);
  });

  teste('na ponta que já está no limite, quem anda é a fita', (t) async {
    await preparar();
    await mostrar(t, CutScreen(inteira));
    final dedo = await t.startGesture(t.getCenter(find.byType(Fita)) + const Offset(-10, 20));
    for (var i = 0; i < 12; i++) {
      await dedo.moveBy(const Offset(-15, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    await dedo.up();
    await t.pumpAndSettle();
    expect(agulha(t), isNot('0:00,0'));
    expect(Store.corte.value, isNull); // nada foi cortado
  });

  teste('arrastar a partir da agulha não desfaz o "Começa aqui"', (t) async {
    await preparar();
    await mostrar(t, CutScreen(inteira));
    await irPara(t, '0:30');
    await tocarEm(t, 'Começa aqui');
    await t.timedDrag(find.byType(Fita), const Offset(-60, 0), const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect((Store.corte.value!.trechos.single.ini, Store.corte.value!.duracao), (30, 66));
    expect(agulha(t), isNot('0:00,0'));
    // para o outro lado a fita não tem para onde ir: aí é a ponta
    await irPara(t, '0');
    await t.timedDrag(find.byType(Fita), const Offset(60, 0), const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(Store.corte.value!.trechos.single.ini, inInclusiveRange(33, 40));
    // e pega por fora, ela volta a mostrar o que foi tirado
    await t.timedDragFrom(t.getCenter(find.byType(Fita)) - const Offset(22, 0), const Offset(-60, 0),
        const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(Store.corte.value!.trechos.single.ini, inInclusiveRange(26, 32));
    await t.pump(const Duration(seconds: 1));
  });

  teste('tocar pula o que foi tirado e para no fim', (t) async {
    await preparar();
    await mostrar(t, const CutScreen(Projeto([Trecho(serra, 3, 5), Trecho(serra, 50, 52)])));
    await assentar(t);
    await t.tap(find.byIcon(Icons.play_arrow_rounded));
    final vistos = <String>{};
    for (var i = 0; i < 70; i++) {
      await t.pump(const Duration(milliseconds: 100));
      vistos.add(agulha(t));
    }
    expect(vistos, containsAll(['0:01,0', '0:03,0']));
    expect(agulha(t), '0:04,0');
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  teste('enquadrar com o dedo, e desfazer', (t) async {
    await preparar();
    await mostrar(t, CutScreen(inteira.com(formato: Formato.emPe)));
    await t.drag(find.byType(ClipRRect).first, const Offset(80, 0)); // o vídeo vai para a direita: aparece a esquerda
    await t.pumpAndSettle();
    expect(Store.corte.value!.foco, inExclusiveRange(-1, -.1));
    await t.tap(find.byIcon(Icons.undo_rounded));
    await t.pumpAndSettle();
    expect(Store.corte.value!.foco, 0);
    await t.pump(const Duration(seconds: 1));
  });

  teste('formato, velocidade, som e título', (t) async {
    await preparar();
    await mostrar(t, CutScreen(inteira), foto: 'formato', depois: () async {
      await tocarEm(t, 'Formato');
      await tocarEm(t, 'Em pé');
    });
    await tocarEm(t, 'Mostrar inteiro');
    await t.tapAt(const Offset(200, 90)); // fora da folha
    await t.pumpAndSettle();
    await tocarEm(t, 'Com som');
    await tocarEm(t, 'Velocidade');
    await tocarEm(t, '2x');
    await t.tapAt(const Offset(200, 90));
    await t.pumpAndSettle();
    await tocarEm(t, 'Título');
    await t.enterText(find.byType(TextField), 'Olha isso');
    await tocarEm(t, 'Embaixo');
    final p = Store.corte.value!;
    expect((p.formato, p.inteiro, p.som, p.velocidade, p.titulo, p.tituloEmbaixo),
        (Formato.emPe, true, false, 2.0, 'Olha isso', true));
  });

  teste('salvar em partes, na galeria', (t) async {
    await preparar();
    motor.segurar = Completer();
    await mostrar(t, CutScreen(inteira), foto: 'salvar', depois: () async {
      await tocarEm(t, 'Salvar');
      await tocarEm(t, 'Partes de 30 s');
    });
    expect(find.text('Dá 4 vídeos, em ordem.'), findsOneWidget);
    await t.tap(find.text('Salvar na galeria'));
    await assentar(t);
    expect(find.text('Salvando 11%'), findsOneWidget); // 42% da primeira de quatro
    motor.segurar!.complete();
    await assentar(t);
    expect(find.text('Salvo na galeria'), findsOneWidget);
    expect([for (final (p, _) in motor.feitos) p.duracao], [30, 30, 30, 6]);
    expect(naGaleria, List.filled(4, 'putVideo'));
    await tocarEm(t, 'Pronto');
    expect(find.byType(CutScreen), findsNothing);
  });

  teste('não deu para salvar: diz o que fazer e deixa tentar de novo', (t) async {
    await preparar();
    motor.falhar = true;
    await mostrar(t, CutScreen(inteira));
    await tocarEm(t, 'Salvar');
    await tocarEm(t, 'Leve, para WhatsApp');
    await t.tap(find.text('Salvar na galeria'));
    await assentar(t);
    expect(find.textContaining('Não consegui salvar'), findsOneWidget);
    motor.falhar = false;
    await t.tap(find.text('Salvar na galeria'));
    await assentar(t);
    expect(motor.feitos.single.$2, Saida.leve);
  });

  teste('vídeo que veio de outro app', (t) async {
    await preparar();
    await mostrar(t, const Shell(), foto: 'recebido', depois: () async {
      Celular.recebidos.value = [Midia(serra.uri, serra.nome)];
      await t.pumpAndSettle();
    });
    expect(find.text('O que fazer com ele?'), findsOneWidget);
    await tocarEm(t, 'Cortar um vídeo');
    await assentar(t);
    expect(find.byType(CutScreen), findsOneWidget);
    expect(find.text('1:36'), findsWidgets);
  });

  teste('a gravação é aparada e preparada no celular antes de subir', (t) async {
    await preparar();
    await mostrar(t, NewVideoScreen(app: Store.profile('p1'), midias: [Midia(gravacao.uri, gravacao.nome)]));
    await assentar(t);
    await tocarEm(t, 'Aparar a gravação');
    await assentar(t);
    await irPara(t, '0:10');
    await tocarEm(t, 'Termina aqui');
    await tocarEm(t, 'Pronto');
    expect(find.text('0:10'), findsOneWidget);
    await t.tap(find.text('Fazer meu vídeo'));
    await assentar(t, vezes: 20);
    expect(motor.feitos.single.$2, Saida.envio);
    expect(motor.feitos.single.$1.duracao, 10);
    expect(find.byType(VideoScreen), findsOneWidget);
    expect(Store.midiaDe('zz1', 'gravacao.mp4').existsSync(), isTrue);
  });
}
