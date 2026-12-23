import 'store.dart';

/// O texto para publicar junto com o vídeo: o que veio com o roteiro ou, nos vídeos de antes, um montado com o que o
/// app já sabe do app do dono.
String textoDoPost(Map<String, dynamic>? plano, AppProfile? app, String objetivo) {
  final escrito = '${plano?['post'] ?? ''}'.trim();
  final tags = [for (final h in plano?['hashtags'] as List? ?? const []) '$h'];
  if (escrito.isNotEmpty) return _junta(escrito, tags);
  final frases = <String>{
    for (final f in [objetivo, app?.descricao ?? '', app?.diferenciais ?? '', app?.cta ?? ''])
      if (f.trim().isNotEmpty) _frase(f.trim())
  };
  // as palavras grandes do que ele faz costumam ser o assunto: "comparar mercados" → #mercados
  final assunto = RegExp(r'[\p{L}]{6,}', unicode: true).allMatches(app?.funcionalidades ?? '').map((m) => m[0]!.toLowerCase());
  return _junta(frases.join('\n'), [
    ...{...assunto}.take(5),
    if (app != null) app.name.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), ''),
  ]);
}

String _frase(String s) => '${s[0].toUpperCase()}${s.substring(1)}${RegExp(r'[.!?…]$').hasMatch(s) ? '' : '.'}';

String _junta(String texto, List<String> tags) =>
    [texto, tags.where((t) => t.isNotEmpty).map((t) => '#$t').join(' ')].where((s) => s.isNotEmpty).join('\n\n');
