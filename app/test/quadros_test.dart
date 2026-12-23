import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vixya_app/corte/motor.dart';
import 'package:vixya_app/corte/projeto.dart';
import 'package:vixya_app/corte/quadros.dart';

const _video = Fonte(uri: 'v', nome: 'v', duracao: 100, tamanho: Size(16, 9));
final _figura = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

/// Entrega os quadros quando o teste mandar, como um celular lento.
class _Lento extends Motor {
  final pedidos = <(List<int>, StreamController<(int, Uint8List)>)>[];
  int cancelados = 0;

  @override
  Stream<(int, Uint8List)> quadros(Fonte f, List<double> instantes, Size tamanho) {
    final c = StreamController<(int, Uint8List)>(onCancel: () => cancelados++);
    pedidos.add(([for (final s in instantes) (s * 1000).round()], c));
    return c.stream;
  }

  @override
  Future<Fonte> abrir(String uri, String nome) => throw UnimplementedError();
  @override
  Future<void> exportar(Projeto p, File destino, {Saida saida = Saida.galeria, void Function(double)? aoAndar}) =>
      throw UnimplementedError();
  @override
  Future<void> parar() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('arrastar não recomeça o pedido que ainda serve', () async {
    final motor = Motor.atual = _Lento();
    final q = Quadros();
    Future<void> chega(int pedido, int ms) async {
      final (lista, c) = motor.pedidos[pedido];
      c.add((lista.indexOf(ms), _figura));
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }

    void ver(List<int> ms) => q.pedir([for (final m in ms) (_video, m)]);

    // a primeira vez traz junto uma visão geral, e ninguém a interrompe
    ver([0, 8000]);
    expect(motor.pedidos.single.$1, [0, 5000, 8000, 15000, 25000, 35000, 45000, 55000, 65000, 75000, 85000, 95000]);
    ver([40000, 48000]);
    expect(motor.pedidos.length, 1);
    await chega(0, 5000);
    expect(q.pegar(_video, 48000), isNotNull); // a mais parecida, enquanto a certa não vem
    await motor.pedidos[0].$2.close();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final antes = motor.cancelados;
    ver([40000, 48000]);
    ver([48000, 56000]); // andou um pouco: 48000 ainda serve
    expect((motor.pedidos.length, motor.cancelados - antes), (2, 0));
    await chega(1, 48000);
    ver([48000, 56000]); // agora só vem o que já saiu da tela: troca
    expect(motor.pedidos.length, 3);
    expect(motor.pedidos.last.$1, [56000]);
    expect(motor.pedidos[1].$2.hasListener, isFalse);

    // o que o Android não consegue mostrar não é pedido para sempre
    motor.pedidos[2].$2.addError('não deu');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    ver([48000, 56000]);
    expect(motor.pedidos.length, 3);
    q.dispose();
  });
}
