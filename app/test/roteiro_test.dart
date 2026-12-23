import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vixya_app/roteiro.dart';

Map<String, dynamic> plano() => {
      'duration': 9.0,
      'aspect': '9:16',
      'look': 'warm',
      'scenes': [
        {'source': 'print1.jpg', 'duration': 3.0, 'transition_out': 'whip', 'effects': [{'op': 'text', 'text': 'Oi', 'start': 0, 'end': 3, 'anim': 'pop'}]},
        {
          'source': 'gravacao.mp4', 'start': 4.0, 'end': 8.0, //
          'effects': [
            {'op': 'circle', 'target_text': '6,99', 'x': .5, 'y': .2, 'start': 1.0},
            {'op': 'arrow', 'x': .3, 'y': .4},
          ],
        },
        {'source': 'print2.jpg', 'duration': 2.0, 'effects': <Map<String, dynamic>>[]},
      ],
      'voice_segments': [
        {'text': 'Um', 'start': 0},
        {'text': 'Dois', 'start': 3.5, 'end': 5.0},
        {'text': 'Três', 'start': 7.0},
      ],
    };

void main() {
  List<(String, double)> falas(Roteiro r) =>
      [for (final f in r.toJson()['voice_segments'] as List) (f['text'] as String, f['start'] as double)];

  test('abrir e devolver sem mexer não muda o vídeo', () {
    final volta = Roteiro.de(plano()).toJson();
    expect(volta['look'], 'warm');
    expect(volta['duration'], 9);
    expect(volta['voice_segments'], [
      {'text': 'Um', 'start': 0},
      {'text': 'Dois', 'start': 3.5, 'end': 5.0},
      {'text': 'Três', 'start': 7.0},
    ]);
    expect((volta['scenes'] as List)[0], plano()['scenes'][0]);
    final video = (volta['scenes'] as List)[1] as Map;
    expect((video['start'], video['duration'], video.containsKey('end')), (4, 4, false));
    expect(video['effects'], plano()['scenes'][1]['effects']);
  });

  test('a fala vai junto com a cena', () {
    final r = Roteiro.de(plano())..mover(1, 0);
    expect(falas(r), [('Dois', .5), ('Um', 4.0), ('Três', 7.0)]);
    r.cenas.removeAt(0);
    expect(falas(r), [('Um', 0.0), ('Três', 3.0)]);
    expect(r.toJson()['duration'], 5);
  });

  test('encurtar a cena puxa o que vem depois', () {
    final r = Roteiro.de(plano());
    r.cenas[0].dur = 1;
    expect(falas(r), [('Um', 0.0), ('Dois', 1.5), ('Três', 5.0)]);
    expect(((r.toJson()['scenes'] as List)[0] as Map)['effects'][0]['end'], 1);
  });

  test('outro momento do vídeo: só fica o destaque que o servidor consegue mirar', () {
    final r = Roteiro.de(plano());
    r.cenas[1].comecarEm(11.3);
    final c = (r.toJson()['scenes'] as List)[1] as Map;
    expect(c['start'], 11.3);
    expect(c['effects'], [{'op': 'circle', 'target_text': '6,99', 'start': 1.0}]);
  });

  test('velocidade, narração corrida, texto apagado e cena nova', () {
    final p = plano()..['speed'] = 2.0;
    (p['voice_segments'] as List).clear();
    p['narration'] = 'Uma fala só';
    final r = Roteiro.de(p);
    expect((r.duracao, r.narracao), (4.5, 'Uma fala só'));
    r.cenas[0].textos.first['text'] = '  ';
    r.cenas.add(Cena.nova('print2.jpg')..falas.add(Fala('Baixe')));
    final j = r.toJson();
    expect(((j['scenes'] as List)[0] as Map)['effects'], isEmpty);
    expect((j['scenes'] as List).last, {'source': 'print2.jpg', 'duration': 2.5, 'effects': <Object>[]});
    expect(falas(r), [('Baixe', 4.5)]);
    expect(j['narration'], isNull); // as duas vozes falariam juntas
    expect(jsonEncode(j), isNotEmpty);
  });
}
