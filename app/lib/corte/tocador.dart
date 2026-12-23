import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:video_player/video_player.dart';

import 'projeto.dart';

/// Mostra o corte antes de ele existir: toca os vídeos originais, pulando de pedaço em pedaço.
/// [t] é o tempo na fita, e é onde está a agulha.
class Tocador extends ChangeNotifier {
  Tocador(TickerProvider v, this._projeto) {
    _relogio = v.createTicker(_andar);
    _buscar();
  }

  late final Ticker _relogio;
  Projeto _projeto;
  final _players = <String, VideoPlayerController>{}; // só o de agora e o anterior: cada um ocupa o aparelho
  VideoPlayerController? player;
  double t = 0;
  bool tocando = false;
  bool naoToca = false; // o aparelho não abre este vídeo

  int _i = 0; // pedaço que está no player
  double _s = 0; // onde o vídeo dele está
  Duration _relato = Duration.zero, _antes = Duration.zero;
  bool _buscando = false, _pendente = false, _fechado = false;

  int get atual => _projeto.onde(t).$1;

  set projeto(Projeto p) {
    _projeto = p;
    t = min(t, p.duracao);
    for (final c in _players.values) {
      _ajustar(c);
    }
    _buscar();
  }

  void irPara(double novo) {
    t = novo.clamp(0, _projeto.duracao);
    _buscar();
  }

  /// Mostra o instante [s] do pedaço [i] sem mexer na agulha: é a ponta que está sendo puxada.
  void espiar(int i, double s) => _buscar(espiada: (i, s));

  (int, double)? _espiada;

  void tocar() {
    if (t > _projeto.duracao - .05) t = 0;
    tocando = true;
    _antes = Duration.zero;
    if (!_relogio.isActive) _relogio.start();
    _buscar();
  }

  void pausar() {
    tocando = false;
    _relogio.stop();
    player?.pause();
    notifyListeners();
  }

  Future<void> _ajustar(VideoPlayerController c) async {
    await c.setVolume(_projeto.som ? 1 : 0);
    await c.setPlaybackSpeed(_projeto.velocidade);
  }

  Future<VideoPlayerController?> _abrir(Fonte f) async {
    if (_players.remove(f.uri) case final c?) return _players[f.uri] = c; // passa a ser o mais recente
    final c = f.uri.startsWith('content:')
        ? VideoPlayerController.contentUri(Uri.parse(f.uri))
        : VideoPlayerController.file(File(f.uri));
    try {
      await c.initialize();
      await _ajustar(c);
    } catch (_) {
      await c.dispose();
      return null;
    }
    if (_fechado) {
      await c.dispose();
      return null;
    }
    return _players[f.uri] = c;
  }

  /// Leva o vídeo até a agulha. Um pedido por vez, e sempre termina no último: pedir sem parar
  /// enquanto o dedo anda deixaria a imagem congelada.
  Future<void> _buscar({(int, double)? espiada}) async {
    _espiada = espiada;
    _pendente = true;
    notifyListeners();
    if (_buscando) return;
    _buscando = true;
    while (_pendente && !_fechado) {
      _pendente = false;
      final (i, s) = _espiada ?? _projeto.onde(t);
      final c = await _abrir(_projeto.trechos[i].fonte);
      if (_fechado) return;
      naoToca = c == null;
      if (c == null) break;
      if (player != c) await player?.pause();
      player = c;
      _i = i;
      _s = s;
      notifyListeners();
      while (_players.length > 2) {
        await _players.remove(_players.keys.first)!.dispose();
      }
      await c.seekTo(Duration(microseconds: (s * 1e6).round()));
      for (var n = 0; n < 12 && (n < 2 || c.value.isBuffering); n++) {
        await Future<void>.delayed(const Duration(milliseconds: 30)); // o quadro precisa de tempo para aparecer
      }
    }
    _buscando = false;
    if (_fechado) return;
    _relato = player?.value.position ?? Duration.zero;
    if (tocando) await player?.play();
  }

  void _andar(Duration agora) {
    final dt = (agora - _antes).inMicroseconds / 1e6;
    _antes = agora;
    final c = player;
    if (c == null || _buscando) return;
    if (c.value.isPlaying && !c.value.isBuffering) _s += dt * _projeto.velocidade;
    if (c.value.position != _relato) {
      // o vídeo só conta onde está de vez em quando: acerta aos poucos, para a fita não dar trancos
      _relato = c.value.position;
      final real = _relato.inMicroseconds / 1e6;
      _s += (real - _s) * ((real - _s).abs() > .25 ? 1 : .3);
    }
    final x = _projeto.trechos[_i];
    if (_s >= x.fim - .015 || c.value.isCompleted) return _proximo();
    t = _projeto.inicioDe(_i) + max(0, _s - x.ini);
    notifyListeners();
  }

  void _proximo() {
    final ts = _projeto.trechos;
    if (_i + 1 == ts.length) {
      t = _projeto.duracao;
      return pausar();
    }
    final antes = ts[_i], depois = ts[_i + 1];
    t = _projeto.inicioDe(_i + 1);
    if (depois.fonte.uri == antes.fonte.uri && (depois.ini - antes.fim).abs() < .02) {
      _i++; // só dividido, nada tirado: o vídeo segue direto
      notifyListeners();
    } else {
      _buscar();
    }
  }

  /// Resposta que chega depois de a tela fechar não tem a quem avisar.
  @override
  void notifyListeners() {
    if (!_fechado) super.notifyListeners();
  }

  @override
  void dispose() {
    _fechado = true;
    _relogio.dispose();
    for (final c in _players.values) {
      c.dispose();
    }
    super.dispose();
  }
}
