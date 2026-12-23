import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'i18n.dart';

/// Erro com texto pronto para mostrar a quem usa.
class ApiError implements Exception {
  final String message;
  final int status; // 0 = não chegou ao servidor
  const ApiError(this.message, [this.status = 0]);
  @override
  String toString() => message;
}

/// Envio que conta quanto já saiu do aparelho.
class _Envio extends http.MultipartRequest {
  final void Function(double) aoAndar;
  _Envio(Uri url, this.aoAndar) : super('POST', url);

  @override
  http.ByteStream finalize() {
    final total = contentLength;
    var feito = 0;
    return http.ByteStream(super.finalize().map((pedaco) {
      feito += pedaco.length;
      aoAndar(total == 0 ? 0 : feito / total);
      return pedaco;
    }));
  }
}

/// Cliente do servidor do Vixya. Rede pura (`package:http`), igual à do navegador: resolver
/// endereço "na mão" já derrubou o app em rede de celular.
class Api {
  static Map<String, String> get _headers =>
      Config.token.isEmpty ? {} : {'X-Vixya-Token': Config.token};

  static Uri _u(String path) => Uri.parse('${Config.backendUrl}$path');

  /// Roda o pedido e troca falha de rede ou recusa do servidor por um [ApiError] legível.
  static Future<http.Response> _pedir(Future<http.Response> Function() f, {int segundos = 20}) async {
    final http.Response r;
    try {
      r = await f().timeout(Duration(seconds: segundos));
    } on Exception {
      throw ApiError(tr('semConexao'));
    }
    if (r.statusCode < 300) return r;
    var texto = '${tr('naoDeuCerto')} (${r.statusCode})';
    try {
      final d = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['detail'];
      if (d is String) texto = d;
    } catch (_) {/* resposta sem detalhe */}
    throw ApiError(texto, r.statusCode);
  }

  static dynamic _json(http.Response r) => jsonDecode(utf8.decode(r.bodyBytes));

  static Future<http.Response> _get(String path) => _pedir(() => http.get(_u(path), headers: _headers));

  static Future<http.Response> _post(String path, [Map<String, String> campos = const {}]) => _pedir(() async {
        final req = http.MultipartRequest('POST', _u(path))
          ..headers.addAll(_headers)
          ..fields.addAll(campos);
        return http.Response.fromStream(await req.send());
      }, segundos: 30);

  static Future<Map<String, dynamic>> health() async => _json(await _get('/health')) as Map<String, dynamic>;

  /// Manda a mídia e devolve o id do vídeo. [aoAndar] recebe de 0 a 1.
  static Future<String> createJob({
    required List<File> files,
    required Map<String, String> fields,
    required void Function(double) aoAndar,
  }) async {
    // confere a conexão antes: se o endereço mudou, descobre o novo sem perder um envio grande
    try {
      await health();
    } on ApiError {
      await Config.refreshFromRemote(force: true);
      await health();
    }
    final r = await _pedir(() async {
      final req = _Envio(_u('/jobs'), aoAndar)
        ..headers.addAll(_headers)
        ..fields.addAll(fields);
      for (final f in files) {
        req.files.add(await http.MultipartFile.fromPath('files', f.path));
      }
      return http.Response.fromStream(await req.send());
    }, segundos: 1200);
    return (_json(r) as Map<String, dynamic>)['job'] as String;
  }

  static Future<Map<String, dynamic>> status(String id) async => _json(await _get('/jobs/$id')) as Map<String, dynamic>;

  static Future<List<Map<String, dynamic>>> listJobs() async =>
      (_json(await _get('/jobs?limit=50')) as List).cast<Map<String, dynamic>>();

  /// Refaz a prévia. Com [plan], troca o roteiro (textos ajustados no app).
  static Future<void> requestVersion(String id, {Map<String, dynamic>? plan}) =>
      _post('/jobs/$id/version', plan == null ? const {} : {'plan': jsonEncode(plan)});

  /// Pede à IA do servidor para mudar a prévia, com as palavras da pessoa.
  static Future<void> change(String id, String texto) => _post('/jobs/$id/change', {'text': texto});

  /// Roteiro atual do vídeo, ou null se ainda não há.
  static Future<Map<String, dynamic>?> getPlan(String id) async =>
      (_json(await _get('/jobs/$id/plan')) as Map<String, dynamic>)['plan'] as Map<String, dynamic>?;

  static Future<void> approve(String id) => _post('/jobs/$id/approve');

  /// Apaga o vídeo e os arquivos dele do servidor.
  static Future<void> delete(String id) => _post('/jobs/$id/cancel');

  /// Cria ou atualiza o perfil de um app. Devolve o id dele.
  static Future<String> upsertProject(Map<String, String> campos) async =>
      (_json(await _post('/projects', campos)) as Map<String, dynamic>)['project_id'] as String;

  static Future<List<Map<String, dynamic>>> projects() async {
    final lista = (_json(await _get('/projects')) as List).cast<Map<String, dynamic>>();
    return [for (final p in lista) _json(await _get('/projects/${p['id']}')) as Map<String, dynamic>];
  }

  static final _baixando = <String, Future<File>>{};

  /// Baixa direto para o arquivo, sem segurar o vídeo na memória. Só aparece em [dest] inteiro, e
  /// dois pedidos do mesmo arquivo viram um só.
  static Future<File> download(String path, File dest) =>
      _baixando[dest.path] ??= _baixar(path, dest).whenComplete(() {
        _baixando.remove(dest.path); // com chaves: devolvido, o `whenComplete` esperaria por ele mesmo
      });

  static Future<File> _baixar(String path, File dest) async {
    final parcial = File('${dest.path}.parcial');
    await dest.parent.create(recursive: true);
    final cliente = http.Client();
    try {
      final r = await cliente.send(http.Request('GET', _u(path))..headers.addAll(_headers)).timeout(const Duration(seconds: 30));
      if (r.statusCode != 200) throw ApiError(r.statusCode == 410 ? tr('venceu') : tr('naoDeuCerto'), r.statusCode);
      await r.stream.timeout(const Duration(seconds: 60)).pipe(parcial.openWrite());
      return await parcial.rename(dest.path);
    } on ApiError {
      rethrow;
    } on Exception {
      throw ApiError(tr('semConexao'));
    } finally {
      cliente.close();
    }
  }
}
