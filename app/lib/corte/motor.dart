import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:pro_video_editor/pro_video_editor.dart';

import '../celular.dart';
import 'moldura.dart';
import 'projeto.dart';

/// Para onde vai o vídeo: os limites dos dois lados em pixels, os quadros por segundo e o peso.
enum Saida {
  galeria(1080, double.infinity, 60, null),
  leve(720, double.infinity, 30, 2200000), // para mandar no WhatsApp
  envio(1080, 1920, 30, 10000000), // o servidor monta em Full HD a 30: mais que isso só pesa
  _meio(1080, double.infinity, 60, 20000000),
  _menor(720, 1280, 30, 5000000);

  final double lado, maior;
  final int quadros;
  final int? taxa; // bits por segundo; null = o que o Android sugere para o tamanho
  const Saida(this.lado, this.maior, this.quadros, this.taxa);

  Size tela(Projeto p) => p.saida(lado, maior);
}

/// O vídeo não abre neste aparelho, ou o Android não conseguiu salvar.
class MotorErro implements Exception {
  final Object causa;
  const MotorErro(this.causa);
  @override
  String toString() => 'MotorErro: $causa';
}

/// A pessoa mandou parar.
class Parado implements Exception {
  const Parado();
}

/// Lê, corta e monta vídeo no próprio celular: nada passa pelo servidor. As telas só falam com
/// [Motor.atual]; nos testes entra um de mentira.
abstract class Motor {
  static Motor atual = MotorAndroid();

  Future<Fonte> abrir(String uri, String nome);

  /// Os quadros nos [instantes], na ordem em que o Android os lê: (posição na lista, JPEG).
  Stream<(int, Uint8List)> quadros(Fonte f, List<double> instantes, Size tamanho);

  /// Monta o arquivo. [aoAndar] recebe de 0 a 1. Lança [Parado] ou [MotorErro].
  Future<void> exportar(Projeto p, File destino, {Saida saida = Saida.galeria, void Function(double)? aoAndar});

  Future<void> parar();

  /// Um quadro só, já decodificado, com até [lado] pixels no lado maior.
  Future<ui.Image?> quadro(Fonte f, double instante, {double lado = 480}) async {
    try {
      final (_, dados) = await quadros(f, [instante], f.tamanho * (lado / f.tamanho.longestSide)).first;
      return (await (await ui.instantiateImageCodec(dados)).getNextFrame()).image;
    } catch (_) {
      return null; // sem figura: a tela mostra o fundo liso
    }
  }
}

class MotorAndroid extends Motor {
  final _pve = ProVideoEditor.instance;
  String? _tarefa;
  bool _parou = false;

  static Duration _d(double s) => Duration(microseconds: (s * 1e6).round());
  static EditorVideo _video(Fonte f) =>
      f.uri.startsWith('content:') ? EditorVideo.content(f.uri) : EditorVideo.file(f.uri);

  @override
  Future<Fonte> abrir(String uri, String nome) async {
    final f = Fonte(uri: uri, nome: nome, duracao: 0, tamanho: Size.zero);
    try {
      final m = await _pve.getMetadata(_video(f));
      if (m.duration <= Duration.zero || m.resolution.isEmpty) throw const FormatException('sem imagem');
      return Fonte(
          uri: uri,
          nome: nome,
          duracao: m.duration.inMicroseconds / 1e6,
          tamanho: m.resolution,
          som: await Celular.somDe(uri));
    } on Object catch (e) {
      throw MotorErro(e);
    }
  }

  @override
  Stream<(int, Uint8List)> quadros(Fonte f, List<double> instantes, Size tamanho) => _pve
      .getThumbnailStream(ThumbnailConfigs(
        video: _video(f),
        outputSize: tamanho,
        jpegQuality: 75,
        timestamps: [for (final s in instantes) _d(s)],
        maxParallelDecoders: 1, // o vídeo que está tocando usa a mesma peça do aparelho
      ))
      .expand((q) => [for (final i in q.indices) (i, q.bytes)]);

  @override
  Future<void> exportar(Projeto p, File destino, {Saida saida = Saida.galeria, void Function(double)? aoAndar}) async {
    _parou = false;
    await destino.parent.create(recursive: true);
    try {
      await _montar(p, destino, saida, aoAndar);
    } on MotorErro {
      if (saida.lado <= Saida._menor.lado) rethrow;
      await _montar(p, destino, Saida._menor, aoAndar); // há aparelho que não monta em Full HD
    }
  }

  Future<void> _montar(Projeto p, File destino, Saida saida, void Function(double)? aoAndar) async {
    if (p.enche) return _render(await _direto(p, saida), destino, aoAndar);
    // Com fundo em volta, ou vídeos de tamanhos diferentes, são dois passos: a composição não muda
    // a velocidade e deixa uns quadros pretos no fim. O segundo acerta os dois; se é só o fim que
    // falta tirar, o Android copia o vídeo sem refazer.
    final meio = File('${destino.path}.meio.mp4');
    try {
      await _render(await _composto(p, p.velocidade == 1 ? saida : Saida._meio), meio, (x) => aoAndar?.call(x * .8));
      final f = await abrir(meio.path, destino.path);
      await _render(await _direto(Projeto([Trecho(f, 0, p.duracao)], velocidade: p.velocidade, som: p.som), saida),
          destino, (x) => aoAndar?.call(.8 + x * .2));
    } finally {
      if (meio.existsSync()) meio.deleteSync();
    }
  }

  /// Pedaços do mesmo tamanho, um atrás do outro, recortados para encher a tela.
  Future<VideoRenderData> _direto(Projeto p, Saida saida) async {
    final f = p.trechos.first.fonte, v = p.velocidade;
    final tela = saida.tela(p), r = p.encaixe(f, tela);
    final k = r.width / f.tamanho.width; // quanto o vídeo cresce ou encolhe
    final corta = r.width > tela.width + 1 || r.height > tela.height + 1;
    final parte = corta ? Size(Projeto.par(tela.width / k), Projeto.par(tela.height / k)) : f.tamanho;
    // o WhatsApp só toca AAC, e o YouTube entrega Opus: posto como trilha, o som é refeito em AAC
    final refaz = p.som && p.trechos.any((t) => t.fonte.som.isNotEmpty && t.fonte.som != 'audio/mp4a-latm');
    return VideoRenderData(
      videoSegments: [
        for (final t in p.trechos)
          VideoSegment(
            video: _video(t.fonte),
            startTime: _d(t.ini),
            endTime: _d(t.fim),
            playbackSpeed: v == 1 ? null : v,
            volume: refaz ? 0 : null,
          ),
      ],
      audioTracks: [
        if (refaz)
          for (final (i, t) in p.trechos.indexed)
            if (t.fonte.som.isNotEmpty)
              VideoAudioTrack(
                path: t.fonte.uri,
                audioStartTime: _d(t.ini),
                audioEndTime: _d(t.fim),
                startTime: _d(p.inicioDe(i) / v),
                endTime: _d((p.inicioDe(i) + t.dur) / v),
                playbackSpeed: v,
              ),
      ],
      transform: !corta && k > .99 && k < 1.01
          ? null
          : ExportTransform(
              x: corta ? (-r.left / k).floor() : null,
              y: corta ? (-r.top / k).floor() : null,
              width: corta ? parte.width.round() : null,
              height: corta ? parte.height.round() : null,
              scaleX: tela.width / parte.width,
              scaleY: tela.height / parte.height,
            ),
      imageLayers: p.titulo.isEmpty
          ? null
          : [
              ImageLayer(
                  image: EditorLayerImage.memory(await Moldura(p, f, null).figura(tela)), offset: Offset.zero, size: parte)
            ],
      enableAudio: p.som,
      bitrate: saida.taxa,
      maxFrameRate: saida.quadros,
      toneMapHdrToSdr: true,
      shouldOptimizeForNetworkUse: true,
    );
  }

  /// Pedaços dentro de uma tela maior ou de outra forma, com a moldura por cima.
  Future<VideoRenderData> _composto(Projeto p, Saida saida) async {
    final tela = saida.tela(p);
    final molduras = <ImageLayer>[];
    // uma moldura por sequência de pedaços do mesmo vídeo: o buraco dela tem o tamanho dele
    for (var i = 0, t = 0.0; i < p.trechos.length;) {
      final f = p.trechos[i].fonte;
      final ini = t;
      final instante = p.trechos[i].ini;
      for (; i < p.trechos.length && p.trechos[i].fonte.uri == f.uri; i++) {
        t += p.trechos[i].dur;
      }
      if (!Moldura.precisa(p, f, tela)) continue;
      final fundo = await quadro(f, instante);
      molduras.add(ImageLayer(
        image: EditorLayerImage.memory(await Moldura(p, f, fundo).figura(tela)),
        offset: Offset.zero,
        size: tela,
        startTime: _d(ini),
        endTime: i == p.trechos.length ? null : _d(t),
      ));
      fundo?.dispose();
    }
    return VideoRenderData(
      composition: VideoComposition(canvasSize: tela, layers: [
        VideoLayer(clips: [
          for (final t in p.trechos)
            VideoSegment(
              video: _video(t.fonte),
              startTime: _d(t.ini),
              endTime: _d(t.fim),
              transform: SegmentTransform(
                offset: p.encaixe(t.fonte, tela).topLeft,
                size: p.encaixe(t.fonte, tela).size,
                fit: SegmentFit.fill,
              ),
            ),
        ]),
      ]),
      imageLayers: molduras,
      enableAudio: p.som,
      bitrate: saida.taxa,
      maxFrameRate: saida.quadros,
      toneMapHdrToSdr: true,
      shouldOptimizeForNetworkUse: true,
    );
  }

  Future<void> _render(VideoRenderData d, File destino, void Function(double)? aoAndar) async {
    if (_parou) throw const Parado();
    _tarefa = d.id;
    final ouvinte = d.progressStream.listen((p) => aoAndar?.call(p.progress));
    try {
      await _pve.renderVideoToFile(destino.path, d);
    } on RenderCanceledException {
      throw const Parado();
    } on PlatformException catch (e) {
      throw MotorErro(e);
    } on RenderEncoderException catch (e) {
      throw MotorErro(e);
    } finally {
      _tarefa = null;
      await ouvinte.cancel();
    }
  }

  @override
  Future<void> parar() async {
    _parou = true;
    if (_tarefa case final id?) await _pve.cancel(id);
  }
}
