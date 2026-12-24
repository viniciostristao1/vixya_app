import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'i18n.dart';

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

/// Um app instalado neste celular, para o Vixya abrir e gravar.
typedef AppInstalado = ({String nome, String pacote, Uint8List icone});

/// Uma gravação de tela: onde ficou, em que segundo o Vixya saiu da frente, e se o Android calou o microfone numa chamada.
typedef Gravacao = ({String uri, double util, bool calado});

/// O que só o Android sabe fazer. O outro lado está em `nativo/`.
abstract final class Celular {
  static const canal = MethodChannel('vixya/celular');

  /// O que outro app mandou por "Compartilhar", esperando a tela inicial perguntar o que fazer.
  static final ValueNotifier<List<Midia>> recebidos = ValueNotifier(const []);

  /// O vídeo do aviso em que a pessoa tocou, esperando a tela inicial abrir.
  static final ValueNotifier<String?> tocado = ValueNotifier(null);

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
      tocado.value = await canal.invokeMethod<String>('videoTocado') ?? tocado.value;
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

  // ---------------------------------------------------------------- gravar a tela
  /// Os apps com ícone na tela inicial, em ordem alfabética. Leva um ou dois segundos: pedir antes de precisar.
  static Future<List<AppInstalado>> apps() async {
    try {
      final l = await canal.invokeListMethod<Map<Object?, Object?>>('apps') ?? const [];
      return [
        for (final a in l) (nome: a['nome']! as String, pacote: a['pacote']! as String, icone: a['icone']! as Uint8List)
      ]..sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
    } on Exception {
      return const [];
    }
  }

  static Map<String, String> get _canais => {'canalAndando': tr('canalAndando'), 'canalPronto': tr('canalPronto')};

  /// Grava a tela até a pessoa voltar ao Vixya. Com [pacote], abre esse app antes; sem [destino], grava direto na
  /// galeria. Devolve null se ela não deu a permissão. Lança [PlatformException] se o Android não conseguiu gravar.
  static Future<Gravacao?> gravarTela({String pacote = '', File? destino, bool som = false}) async {
    final r = await canal.invokeMapMethod<String, Object?>('gravarTela', {
      ..._canais,
      'pacote': pacote,
      'destino': destino?.path,
      'som': som,
      'titulo': tr('gravandoTela'),
      'texto': tr('gravandoTelaTexto'),
    });
    return r == null ? null : (uri: r['uri']! as String, util: (r['util']! as num).toDouble(), calado: r['calado']! as bool);
  }

  /// A pessoa ligou o Vixya em Acessibilidade? Sem isso, o Android cala o microfone durante uma chamada.
  static Future<bool> chamadasLigadas() async => await canal.invokeMethod<bool>('chamadas') ?? false;

  /// Abre os ajustes do Android: a lista de Acessibilidade ou os dados do Vixya.
  static Future<void> abrirAjustes({bool doApp = false}) => canal.invokeMethod<void>('ajustes', doApp ? 'app' : 'acessibilidade');

  // ---------------------------------------------------------------- avisar quando ficar pronto
  /// Pergunta por este vídeo ao servidor, mesmo com o app fechado, e avisa quando ele ficar pronto. Repetir não faz mal.
  /// [espera] é o "estado/versão" que ainda não é resposta: o pedido acabou de ir para o Claude. Devolve se a pessoa
  /// deixa o Vixya avisar.
  static Future<bool> vigiar(String id, String nome, {String espera = ''}) async {
    try {
      return await canal.invokeMethod<bool>('vigiar', {
            ..._canais,
            'id': id,
            'url': Config.backendUrl,
            'token': Config.token,
            'espera': espera,
            'textos': {
              'nome': nome,
              'andando': tr('avisoAndando'),
              'esperando': tr('avisoEsperando'),
              'WAITING_APPROVAL': tr('avisoPrevia'),
              'MUDANCA': tr('avisoMudanca'),
              'COMPLETED': tr('avisoPronto'),
              'WAITING_SCRIPT': tr('avisoRoteiro'),
              'FAILED': tr('avisoFalhou'),
            },
          }) ??
          false;
    } on Exception {
      return false; // sem o aviso, o vídeo sai igual
    }
  }

  /// O vídeo que está na tela ('' = nenhum): dele não precisa de aviso.
  static Future<void> olhando(String id) async {
    try {
      await canal.invokeMethod<void>('olhando', id);
    } on Exception {/* fora do Android */}
  }

  /// Segura a tela acesa: se ela apaga no meio, o Android para o trabalho.
  static Future<void> telaAcesa(bool sim) => canal.invokeMethod<void>('telaAcesa', sim);
}
