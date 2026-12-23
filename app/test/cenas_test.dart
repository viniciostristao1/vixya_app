import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vixya_app/corte/fita.dart';
import 'package:vixya_app/i18n.dart';
import 'package:vixya_app/screens/edit_video_screen.dart';
import 'package:vixya_app/screens/scene_screen.dart';

import 'apoio.dart';

const _plano = {
  'duration': 12.5,
  'scenes': [
    {
      'source': 'print1.jpg', 'duration': 3.0, //
      'effects': [{'op': 'text', 'text': 'Pagando caro no mercado?', 'start': 0, 'end': 3}],
    },
    {
      'source': 'gravacao.mp4', 'start': 11.0, 'duration': 6.0, //
      'effects': [
        {'op': 'caption', 'text': 'O menor preço perto de você'},
        {'op': 'circle', 'target_text': '6,99'},
        {'op': 'arrow', 'x': .4, 'y': .5},
      ],
    },
    {'source': 'gravacao.mp4', 'start': 2.0, 'duration': 3.5, 'effects': [{'op': 'text', 'text': 'Baixe o Save List'}]},
  ],
  'voice_segments': [
    {'text': 'Você ainda paga caro no mercado?', 'start': 0},
    {'text': 'Compare os preços antes de sair de casa.', 'start': 3.4},
    {'text': 'Baixe grátis.', 'start': 9.5},
  ],
};

void main() {
  apoiar();

  Widget editor() => const EditVideoScreen(jobId: 'a1', plano: _plano);

  /// O plano que o servidor recebeu, tirado do formulário.
  Map<String, dynamic> recebido() {
    final corpo = mandado['/jobs/a1/version']!;
    return jsonDecode(corpo.substring(corpo.indexOf('{'), corpo.lastIndexOf('}') + 1)) as Map<String, dynamic>;
  }

  teste('telas das cenas', (t) async {
    await preparar();
    await mostrar(t, editor(), foto: 'cenas');
    expect(find.textContaining('Cena 2  ·  6,0 s'), findsOneWidget);
    await mostrar(t, Container(key: const ValueKey(2), child: editor()), foto: 'cena', depois: () async {
      await t.tap(find.textContaining('O menor preço'));
      await t.pumpAndSettle();
      await assentar(t, vezes: 10);
    });
    expect(find.byType(SceneScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  teste('nada estoura em celular pequeno, com letra grande, nas três línguas', (t) async {
    await preparar();
    for (final l in AppLanguage.values) {
      langCtrl.current.value = l;
      for (final cena in [null, 'Pagando caro no mercado?', 'O menor preço perto de você']) {
        await t.pumpWidget(const SizedBox());
        await mostrar(t, editor(), tamanho: const Size(340, 640), letra: 1.3);
        if (cena != null) {
          await t.scrollUntilVisible(find.text(cena), 80);
          await t.tap(find.text(cena));
          await t.pumpAndSettle();
        }
        expect(t.takeException(), isNull, reason: '$cena em ${l.label}');
      }
    }
  });

  teste('trocar a ordem leva a fala junto', (t) async {
    await preparar();
    await mostrar(t, editor());
    await t.tap(find.text('Refazer a prévia'));
    await t.pump();
    expect(find.text('Nada mudou ainda. Toque numa cena.'), findsOneWidget);
    final alca = find.byIcon(Icons.drag_handle_rounded);
    await t.timedDrag(alca.at(1), t.getCenter(alca.first) - t.getCenter(alca.at(1)) - const Offset(0, 30),
        const Duration(milliseconds: 600));
    await t.pumpAndSettle();
    await t.tap(find.text('Refazer a prévia'));
    await assentar(t);
    final p = recebido();
    expect([for (final c in p['scenes'] as List) (c['source'], c['start'])],
        [('gravacao.mp4', 11), ('print1.jpg', null), ('gravacao.mp4', 2)]);
    expect([for (final f in p['voice_segments'] as List) (f['text'] as String).split(' ').first], ['Compare', 'Você', 'Baixe']);
  });

  teste('mudar o momento, o tempo, o texto e a fala de uma cena', (t) async {
    await preparar();
    await mostrar(t, editor());
    await t.tap(find.textContaining('O menor preço'));
    await t.pumpAndSettle();
    await assentar(t);
    expect(find.text('Seta'), findsOneWidget);
    await t.drag(find.byType(Fita), const Offset(60, 0));
    await t.pumpAndSettle();
    await assentar(t);
    expect(find.text('Seta'), findsNothing); // só tinha posição: apontaria para o lugar errado
    expect(find.text('6,99'), findsOneWidget);
    await t.tap(find.byIcon(Icons.remove_rounded));
    await t.tap(find.byIcon(Icons.remove_rounded));
    await t.pumpAndSettle();
    expect(find.text('5,0 s'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Compare em segundos');
    await t.tap(find.text('Pronto'));
    await t.pumpAndSettle();
    expect(find.text('Compare em segundos'), findsOneWidget);
    await t.tap(find.text('Refazer a prévia'));
    await assentar(t);
    final c = (recebido()['scenes'] as List)[1] as Map;
    expect(c['start'], inInclusiveRange(4, 10.9));
    expect(c['duration'], 5);
    expect([for (final e in c['effects'] as List) (e['op'], e['text'] ?? e['target_text'])],
        [('caption', 'Compare em segundos'), ('circle', '6,99')]);
  });

  teste('apagar uma cena e criar outra', (t) async {
    await preparar();
    await mostrar(t, editor());
    await t.tap(find.text('Pagando caro no mercado?'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.delete_rounded));
    await t.pumpAndSettle();
    expect(find.text('Pagando caro no mercado?'), findsNothing);
    await t.scrollUntilVisible(find.text('Nova cena'), 80);
    await t.tap(find.text('Nova cena'));
    await t.pumpAndSettle();
    await t.tapAt(t.getCenter(find.byType(ClipRRect).last)); // o segundo arquivo: o print
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Baixe agora');
    await t.tap(find.text('Pronto'));
    await t.pumpAndSettle();
    await t.tap(find.text('Refazer a prévia'));
    await assentar(t);
    final p = recebido();
    expect([for (final c in p['scenes'] as List) c['source']], ['gravacao.mp4', 'gravacao.mp4', 'print1.jpg']);
    expect((p['voice_segments'] as List).last, {'text': 'Baixe agora', 'start': 9.5});
    expect(p['duration'], 12);
  });
}
