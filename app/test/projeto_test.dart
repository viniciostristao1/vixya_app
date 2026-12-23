import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vixya_app/corte/projeto.dart';

void main() {
  const a = Fonte(uri: 'a', nome: 'a.mp4', duracao: 10, tamanho: Size(1920, 1080));
  const b = Fonte(uri: 'b', nome: 'b.mp4', duracao: 4, tamanho: Size(1080, 2400));
  List<(String, double, double)> ver(Projeto? p) => [
        for (final t in p!.trechos)
          (t.fonte.uri, double.parse(t.ini.toStringAsFixed(3)), double.parse(t.fim.toStringAsFixed(3))),
      ];

  test('começar, terminar e tirar um pedaço do meio', () {
    final p = Projeto.de(a);
    expect(ver(p.comecarEm(2)), [('a', 2, 10)]);
    expect(ver(p.terminarEm(7)), [('a', 0, 7)]);
    final tres = p.dividir(3)!.dividir(6)!;
    expect(ver(tres), [('a', 0, 3), ('a', 3, 6), ('a', 6, 10)]);
    final dois = tres.apagar(1)!;
    expect(ver(dois), [('a', 0, 3), ('a', 6, 10)]);
    expect(dois.duracao, 7);
    // o corte seguinte conta o tempo da fita, não o do vídeo
    expect(ver(dois.comecarEm(4)), [('a', 7, 10)]);
    expect(dois.onde(3), (1, 6.0));
    expect(dois.onde(2.5), (0, 2.5));
    expect(dois.onde(99), (1, 10.0));
  });

  test('o que não dá devolve null, em vez de estragar', () {
    final p = Projeto.de(a);
    expect(p.apagar(0), isNull);
    expect([p.comecarEm(0), p.terminarEm(10), p.dividir(.1), p.dividir(9.9), p.comecarEm(9.9)], everyElement(isNull));
  });

  test('puxar as pontas respeita o vídeo e o pedaço mínimo', () {
    final p = Projeto.de(a).dividir(5)!;
    expect(ver(p.esticar(1, ini: 3)), [('a', 0, 5), ('a', 3, 10)]);
    expect(ver(p.esticar(1, ini: -4, fim: 30)).last, ('a', 0, 10));
    expect(ver(p.esticar(0, fim: 0)).first, ('a', 0, Projeto.minimo));
    expect(ver(p.esticar(0, ini: 9)).first, ('a', 5 - Projeto.minimo, 5));
  });

  test('juntar, mudar a ordem e dividir em partes', () {
    final p = Projeto.de(a).juntar(b);
    expect(ver(p.mover(1, 0)), [('b', 0, 4), ('a', 0, 10)]);
    expect([for (final x in p.emPartes(6)) ver(x)], [
      [('a', 0, 6)],
      [('a', 6, 10), ('b', 0, 2)],
      [('b', 2, 4)],
    ]);
    // o limite é do vídeo pronto: a 2x cabe o dobro da fita
    expect(p.com(velocidade: 2).emPartes(6).map((x) => x.duracaoFinal), [6, 1]);
    expect(Projeto.de(a).emPartes(5).length, 2);
  });

  test('tamanho e enquadramento', () {
    final p = Projeto.de(a);
    expect(p.saida(), const Size(1920, 1080));
    expect(p.saida(720), const Size(1280, 720));
    expect(p.com(formato: Formato.emPe).saida(), const Size(1080, 1920));
    const pequeno = Fonte(uri: 'c', nome: 'c', duracao: 9, tamanho: Size(640, 360));
    expect(Projeto.de(pequeno).saida(), const Size(640, 360));
    expect(Projeto.de(pequeno).com(formato: Formato.quadrado).saida(), const Size(720, 720));
    expect(Projeto.de(b).saida(), const Size(1080, 2400));
    expect(Projeto.de(b).saida(1080, 1920), const Size(864, 1920)); // para o servidor

    const tela = Size(1080, 1920);
    final cortado = p.com(formato: Formato.emPe);
    expect(cortado.encaixe(a, tela).height, 1920);
    expect(cortado.com(foco: -1).encaixe(a, tela).left, 0);
    expect(cortado.com(foco: 1).encaixe(a, tela).right, closeTo(1080, .01));
    expect(cortado.com(inteiro: true, foco: 1).encaixe(a, tela), const Rect.fromLTWH(0, 656.25, 1080, 607.5));
    expect([p.enche, cortado.enche, cortado.com(inteiro: true).enche, p.juntar(b).enche], [true, true, false, false]);
  });

  test('guardar e voltar', () {
    final p = Projeto.de(a).juntar(b).dividir(2)!.com(formato: Formato.quadrado, velocidade: 1.5, titulo: 'Olá', som: false);
    final volta = Projeto.fromJson(jsonDecode(jsonEncode(p)) as Map<String, dynamic>);
    expect(ver(volta), ver(p));
    expect(jsonEncode(volta), jsonEncode(p));
    expect(volta.trechos[2].fonte.tamanho, b.tamanho);
  });

  test('relógio', () {
    expect([relogio(75.44), relogio(75.44, decimo: true), relogio(3725), relogio(59.98)], ['1:15', '1:15,4', '1:02:05', '1:00']);
  });
}
