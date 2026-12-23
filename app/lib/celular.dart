import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Um arquivo do celular, ainda no lugar dele: o endereço é um `content://`.
class Midia {
  final String uri, nome;
  final bool video;
  const Midia(this.uri, this.nome, {this.video = true});

  factory Midia._doAndroid(Map<Object?, Object?> m) {
    final nome = m['nome'] as String, tipo = m['tipo'] as String;
    final foto = RegExp(r'\.(png|jpe?g|webp|bmp|heic|heif|gif)$', caseSensitive: false).hasMatch(nome);
    return Midia(m['uri'] as String, nome, video: tipo.isEmpty ? !foto : !tipo.startsWith('image/'));
  }

  /// "png", "jpg"... para o arquivo copiado continuar reconhecível.
  String get extensao => RegExp(r'\.(\w{2,5})$').firstMatch(nome)?.group(1)?.toLowerCase() ?? (video ? 'mp4' : 'jpg');
}

/// O que só o Android sabe fazer. O outro lado está em `nativo/MainActivity.kt`.
abstract final class Celular {
  static const canal = MethodChannel('vixya/celular');

  /// O que outro app mandou por "Compartilhar", esperando a tela inicial perguntar o que fazer.
  static final ValueNotifier<List<Midia>> recebidos = ValueNotifier(const []);

  static Future<void> ligar() {
    canal.setMethodCallHandler((c) async => c.method == 'chegou' ? _buscar() : null);
    return _buscar();
  }

  static List<Midia> _lista(List<Object?>? l) =>
      [for (final m in l ?? const []) Midia._doAndroid(m! as Map<Object?, Object?>)];

  static Future<void> _buscar() async {
    try {
      final l = _lista(await canal.invokeListMethod('recebidos'));
      if (l.isNotEmpty) recebidos.value = l;
    } on MissingPluginException {/* fora do Android não há de quem receber */}
  }

  /// Abre a galeria (ou os [arquivos], onde aparece até o que a galeria não mostra).
  static Future<List<Midia>> escolher({bool video = true, bool varios = false, bool arquivos = false}) async => _lista(
      await canal.invokeListMethod('escolher', {'tipo': video ? 'video/*' : 'image/*', 'varios': varios, 'arquivos': arquivos}));

  static Future<File> copiar(Midia m, File destino) async {
    await canal.invokeMethod<void>('copiar', {'uri': m.uri, 'destino': destino.path});
    return destino;
  }

  /// O formato do som de um vídeo ("audio/opus"), ou vazio se ele é mudo.
  static Future<String> somDe(String uri) async => await canal.invokeMethod<String>('somDe', uri) ?? '';

  /// Segura a tela acesa: se ela apaga no meio, o Android para o trabalho.
  static Future<void> telaAcesa(bool sim) => canal.invokeMethod<void>('telaAcesa', sim);
}
