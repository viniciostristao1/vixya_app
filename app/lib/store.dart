import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'corte/projeto.dart';
import 'i18n.dart';

String _s(dynamic v) => (v ?? '').toString();

/// Perfil de um app do dono: contado uma vez, vale para todos os vídeos dele.
class AppProfile {
  String projectId; // id no servidor; vazio até salvar
  String name;
  String descricao;
  String funcionalidades;
  String publico;
  String diferenciais;
  String cta;
  String cores; // "#RRGGBB"
  String icone; // arquivo escolhido na galeria, dentro da pasta do app; vazio = automático
  String pacote; // o app instalado neste celular que o Vixya abre para gravar; vazio = procurar pelo nome

  AppProfile({
    this.projectId = '',
    this.name = '',
    this.descricao = '',
    this.funcionalidades = '',
    this.publico = '',
    this.diferenciais = '',
    this.cta = '',
    this.cores = '',
    this.icone = '',
    this.pacote = '',
  });

  /// O que o servidor recebe (e devolve em `profile`).
  Map<String, String> get campos => {
        'name': name,
        'descricao': descricao,
        'funcionalidades': funcionalidades,
        'publico': publico,
        'diferenciais': diferenciais,
        'cta': cta,
        'cores': cores,
      };

  Map<String, dynamic> toJson() => {...campos, 'projectId': projectId, 'icone': icone, 'pacote': pacote};

  factory AppProfile.fromJson(Map<String, dynamic> j) => AppProfile(
        projectId: _s(j['projectId']),
        name: _s(j['name']),
        descricao: _s(j['descricao']),
        funcionalidades: _s(j['funcionalidades']),
        publico: _s(j['publico']),
        diferenciais: _s(j['diferenciais']),
        cta: _s(j['cta']),
        cores: _s(j['cores']),
        icone: _s(j['icone']),
        pacote: _s(j['pacote']),
      );

  /// Nome (já traduzido) de cada coisa que o roteiro usa, e se está preenchida.
  List<(String, bool)> get conhecimento => [
        (tr('campoServe'), descricao.isNotEmpty),
        (tr('campoFaz'), funcionalidades.isNotEmpty),
        (tr('campoQuem'), publico.isNotEmpty),
        (tr('campoDiferente'), diferenciais.isNotEmpty),
        (tr('campoFrase'), cta.isNotEmpty),
      ];
}

/// Um vídeo pedido. O estado vem do servidor; capa e vídeo final ficam também no aparelho.
class Job {
  final String id;
  String projectId;
  String objective;
  final DateTime createdAt;
  String state;
  int version;
  double? duration;
  bool files; // o servidor ainda tem os arquivos
  String post = ''; // o texto para publicar, do jeito que a pessoa deixou

  Job({
    required this.id,
    required this.createdAt,
    this.projectId = '',
    this.objective = '',
    this.state = 'QUEUED',
    this.version = 1,
    this.duration,
    this.files = true,
  });

  factory Job.fromJson(Map<String, dynamic> j) => Job(
        id: _s(j['id']),
        createdAt: (DateTime.tryParse(_s(j['createdAt'] ?? j['created_at'])) ?? DateTime(2026)).toUtc(),
        projectId: _s(j['projectId']),
        objective: _s(j['objective']),
      )
        ..post = _s(j['post'])
        ..update(j);

  /// Traz o que mudou no servidor (ou no que estava salvo). Campo ausente fica como está.
  void update(Map<String, dynamic> j) {
    state = _s(j['state'] ?? state);
    version = (j['version'] as num?)?.toInt() ?? version;
    duration = (j['video_duration'] as num?)?.toDouble() ?? duration;
    files = j['files'] as bool? ?? files;
    if (_s(j['project_id']).isNotEmpty) projectId = _s(j['project_id']);
    if (_s(j['objective']).isNotEmpty) objective = _s(j['objective']);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'projectId': projectId,
        'objective': objective,
        'state': state,
        'version': version,
        'video_duration': duration,
        'files': files,
        'post': post,
      };

  bool get andando => const {'QUEUED', 'ANALYZING', 'PLANNING', 'RENDERING'}.contains(state);
  bool get esperaRoteiro => state == 'WAITING_SCRIPT';
  bool get temPrevia => state == 'WAITING_APPROVAL';
  bool get pronto => state == 'COMPLETED';

  /// O servidor contou por que parou aqui: a IA não escreveu o roteiro, ou não conseguiu fazer a mudança pedida.
  bool temMotivo(Map<String, dynamic> status) => (temPrevia || esperaRoteiro) && _s(status['error']).isNotEmpty;
}

/// O que a pessoa escolheu em "Jeito do vídeo". Fica guardado para o próximo.
class Jeito {
  String voice, music, aspect, style, lang;
  double speed;
  bool efeitos;
  Jeito({
    this.voice = 'ai',
    this.music = 'auto',
    this.aspect = '9:16',
    this.style = 'auto',
    this.lang = 'pt',
    this.speed = 1,
    this.efeitos = true,
  });

  factory Jeito.fromJson(Map<String, dynamic> j) => Jeito(
        voice: _s(j['voice'] ?? 'ai'),
        music: _s(j['music'] ?? 'auto'),
        aspect: _s(j['aspect'] ?? '9:16'),
        style: _s(j['style'] ?? 'auto'),
        lang: _s(j['lang'] ?? 'pt'),
        speed: (j['speed'] as num? ?? 1).toDouble(),
        efeitos: j['efeitos'] as bool? ?? true,
      );
  Map<String, dynamic> toJson() => {
        'voice': voice,
        'music': music,
        'aspect': aspect,
        'style': style,
        'lang': lang,
        'speed': speed,
        'efeitos': efeitos,
      };
  Jeito copy() => Jeito.fromJson(toJson());

  Map<String, String> get campos => {
        'voice': voice,
        'music': music,
        'aspect': aspect,
        'style': style,
        'language': lang,
        'speed': '$speed',
        'level': efeitos ? 'pro' : 'basico',
      };

  static const musicas = {
    'auto': 'musicaAuto',
    'upbeat': 'musicaAnimada',
    'chill': 'musicaCalma',
    'clean': 'musicaLeve',
    'epic': 'musicaEpica',
    'none': 'musicaNenhuma',
  };
  static const formatos = {'9:16': 'emPe', '1:1': 'quadrado', '16:9': 'deitado'};

  /// "Voz da IA, música automática, em pé"
  String get resumo {
    final v = switch (voice) { 'ai' => tr('vozIA'), 'mine' => tr('vozMinha'), _ => tr('resumoSemVoz') };
    final m = music == 'none' ? tr('resumoSemMusica') : tr('resumoMusica', {'m': tr(musicas[music]!).toLowerCase()});
    final s = '$v, $m, ${tr(formatos[aspect]!).toLowerCase()}';
    return s[0].toUpperCase() + s.substring(1);
  }
}

/// Tudo que fica no aparelho. As telas observam os `ValueNotifier`.
class Store {
  // chaves e formatos de versões antigas continuam valendo: é o que a pessoa já cadastrou
  static const _kProfiles = 'vixya_profiles';
  static const _kIdeas = 'vixya_prompts';
  static const _kJobs = 'vixya_jobs';
  static const _kJeito = 'vixya_jeito';
  static const _kCorte = 'vixya_corte';

  static final ValueNotifier<List<AppProfile>> profiles = ValueNotifier([]);
  static final ValueNotifier<List<Job>> jobs = ValueNotifier([]);
  static Map<String, List<String>> _ideas = {};
  static Jeito jeito = Jeito();
  static final ValueNotifier<Projeto?> corte = ValueNotifier(null); // o último, para continuar depois
  static String base = ''; // pasta privada do app: a galeria nunca olha aqui
  static String temp = ''; // o Android pode esvaziar quando faltar espaço

  static Future<void> load({String? pasta}) async {
    base = pasta ?? (await getApplicationSupportDirectory()).path;
    temp = pasta ?? (await getTemporaryDirectory()).path;
    final p = await SharedPreferences.getInstance();
    dynamic ler(String k) {
      try {
        return jsonDecode(p.getString(k) ?? 'null');
      } catch (_) {
        return null;
      }
    }

    profiles.value = [for (final e in ler(_kProfiles) as List? ?? []) AppProfile.fromJson(e as Map<String, dynamic>)];
    jobs.value = [for (final e in ler(_kJobs) as List? ?? []) Job.fromJson(e as Map<String, dynamic>)];
    final ideas = ler(_kIdeas);
    _ideas = ideas is Map ? ideas.map((k, v) => MapEntry(_s(k), [for (final e in v as List) _s(e)])) : {};
    final j = ler(_kJeito);
    jeito = j is Map<String, dynamic> ? Jeito.fromJson(j) : Jeito(lang: langCtrl.current.value.code);
    final c = ler(_kCorte);
    corte.value = c is Map<String, dynamic> ? Projeto.fromJson(c) : null;
    _limparEnvios();
  }

  static Future<void> guardarCorte(Projeto p) {
    corte.value = p;
    return _save(_kCorte, p);
  }

  static Future<void> _save(String k, Object v) async =>
      (await SharedPreferences.getInstance()).setString(k, jsonEncode(v));
  static Future<void> _saveJobs() => _save(_kJobs, jobs.value);
  static Future<void> _saveProfiles() => _save(_kProfiles, profiles.value);

  static AppProfile? profile(String projectId) {
    for (final p in profiles.value) {
      if (p.projectId == projectId && projectId.isNotEmpty) return p;
    }
    return null;
  }

  static Job? job(String id) {
    for (final j in jobs.value) {
      if (j.id == id) return j;
    }
    return null;
  }

  /// Só o que ainda dá para abrir: está no servidor, ou o vídeo final está guardado aqui.
  static List<Job> get abertos => [
        for (final j in jobs.value)
          if (j.state != 'CANCELLED' && (j.files || videoFile(j.id).existsSync())) j
      ];
  static List<Job> jobsOf(String projectId) => [
        for (final j in abertos)
          if (j.projectId == projectId) j
      ];

  // ---------------------------------------------------------------- arquivos
  static Directory get envios => Directory('$base/vixya_media');
  static File videoFile(String id) => File('$base/videos/$id.mp4');
  static File iconFile(String nome) => File('$base/icones/$nome');
  static File _capa(Job j, String qual) => File('$base/capas/${j.id}-$qual.jpg');
  static String _qualCapa(Job j) => j.pronto ? 'final' : 'v${j.version}';

  /// A figura do vídeo: a do servidor quando já existe; antes disso, o print que foi enviado.
  static File? coverOf(Job j) {
    for (final q in [_qualCapa(j), 'v${j.version}', 'envio']) {
      final f = _capa(j, q);
      if (f.existsSync()) return f;
    }
    return null;
  }

  static Future<void> _baixarCapa(Job j) async {
    final f = _capa(j, _qualCapa(j));
    if (!j.files || !(j.temPrevia || j.pronto) || f.existsSync()) return;
    try {
      await Api.download('/jobs/${j.id}/cover', f);
      jobs.value = [...jobs.value];
    } on ApiError {/* sem capa: a lista mostra o desenho padrão */}
  }

  /// O servidor apaga o vídeo pronto em 24 horas: o app guarda o dele sem esperar a pessoa abrir.
  static Future<void> _guardarPronto(Job j) async {
    final f = videoFile(j.id);
    if (j.pronto && j.files && !f.existsSync()) await Api.download('/jobs/${j.id}/video', f);
  }

  /// A cópia, neste aparelho, de um arquivo mandado: é o que deixa editar as cenas vendo a imagem.
  static File midiaDe(String id, String nome) => File('${envios.path}/$id/$nome');

  /// Apaga as cópias dos vídeos que já acabaram e as de envios que ficaram pela metade.
  static void _limparEnvios() {
    if (!envios.existsSync()) return;
    final limite = DateTime.now().subtract(const Duration(days: 2));
    for (final f in envios.listSync()) {
      final j = job(f.uri.pathSegments.lastWhere((s) => s.isNotEmpty));
      final emUso = j != null ? j.files && !j.pronto : f.statSync().modified.isAfter(limite);
      if (!emUso) f.deleteSync(recursive: true);
    }
  }

  // ---------------------------------------------------------------- vídeos
  /// [midia] é a pasta com o que foi mandado; o primeiro print vira a capa até o servidor ter a dele.
  static Future<void> addJob(String id, {required String projectId, required String objective, Directory? midia}) async {
    final j = Job(id: id, createdAt: DateTime.now().toUtc(), projectId: projectId, objective: objective.trim());
    if (midia != null && midia.existsSync()) {
      final minha = await midia.rename('${envios.path}/$id');
      for (final f in minha.listSync().whereType<File>()) {
        if (f.uri.pathSegments.last.startsWith('print1.')) await capaDeEnvio(id, await f.readAsBytes());
      }
    }
    jobs.value = [j, ...jobs.value];
    await _saveJobs();
    if (j.objective.isNotEmpty) {
      _ideas[projectId] = {j.objective, ...?_ideas[projectId]}.take(8).toList();
      await _save(_kIdeas, _ideas);
    }
  }

  static Future<void> capaDeEnvio(String id, Uint8List figura) async {
    final f = File('$base/capas/$id-envio.jpg');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(figura);
    jobs.value = [...jobs.value];
  }

  static Future<void> guardarPost(Job j, String texto) {
    j.post = texto;
    return _saveJobs();
  }

  /// Atualiza um vídeo com a resposta de `/jobs/{id}`.
  static Future<Job?> applyStatus(String id, Map<String, dynamic> s) async {
    final j = job(id);
    if (j == null) return null;
    final antes = jsonEncode(j);
    j.update(s);
    if (jsonEncode(j) != antes) {
      jobs.value = [...jobs.value];
      await _saveJobs();
      await _baixarCapa(j);
    }
    return j;
  }

  static Future<void>? _sincronizando;

  /// Traz do servidor os vídeos novos e o estado dos conhecidos. Sem rede, não muda nada.
  static Future<void> sync() => _sincronizando ??= _sync().whenComplete(() => _sincronizando = null);

  static Future<void> _sync() async {
    try {
      if (profiles.value.isEmpty) await _trazerPerfis();
      final conhecidos = {for (final j in jobs.value) j.id: j};
      final vistos = <String>{};
      for (final r in await Api.listJobs()) {
        final id = _s(r['id']);
        vistos.add(id);
        if (conhecidos[id] case final j?) {
          j.update(r);
        } else if (r['files'] == true && r['state'] != 'CANCELLED') {
          conhecidos[id] = Job.fromJson(r);
        }
      }
      for (final j in conhecidos.values) {
        if (!vistos.contains(j.id)) j.files = false; // antigo demais para a lista do servidor
      }
      jobs.value = conhecidos.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      await _saveJobs();
      for (final j in abertos) {
        await _baixarCapa(j);
        await _guardarPronto(j);
      }
    } on ApiError {/* sem rede agora: fica o que já se sabia */}
  }

  static Future<void> deleteJob(Job j) async {
    try {
      await Api.delete(j.id);
    } on ApiError catch (e) {
      if (e.status != 404) rethrow;
    }
    for (final f in [
      videoFile(j.id),
      for (final q in ['envio', 'final', 'v${j.version}']) _capa(j, q),
      Directory('${envios.path}/${j.id}'),
    ]) {
      if (f.existsSync()) f.deleteSync(recursive: true);
    }
    jobs.value = [for (final x in jobs.value) if (x.id != j.id) x];
    await _saveJobs();
  }

  // ---------------------------------------------------------------- apps
  /// Aparelho novo ou reinstalado: os apps voltam do servidor (o mais recente de cada nome).
  static Future<void> _trazerPerfis() async {
    final porNome = <String, AppProfile>{};
    for (final p in await Api.projects()) {
      final campos = p['profile'] as Map<String, dynamic>? ?? {};
      final app = AppProfile.fromJson({...campos, 'name': p['name'], 'projectId': p['id']});
      final chave = app.name.trim().toLowerCase();
      final atual = porNome[chave];
      if (atual == null || app.descricao.length > atual.descricao.length) porNome[chave] = app;
    }
    if (porNome.isEmpty) return;
    profiles.value = porNome.values.toList();
    await _saveProfiles();
  }

  /// Salva no servidor e no aparelho. Lança [ApiError] sem rede.
  static Future<void> saveProfile(AppProfile p) async {
    p.projectId = await Api.upsertProject({...p.campos, if (p.projectId.isNotEmpty) 'project_id': p.projectId}
      ..removeWhere((_, v) => v.isEmpty));
    final lista = [...profiles.value];
    final i = lista.indexWhere((e) => e.projectId == p.projectId);
    i >= 0 ? lista[i] = p : lista.add(p);
    profiles.value = lista;
    await _saveProfiles();
  }

  /// Qual app instalado é este: só interessa a este celular, então não vai ao servidor.
  static Future<void> lembrarPacote(AppProfile p, String pacote) {
    p.pacote = pacote;
    return _saveProfiles();
  }

  static Future<void> removeProfile(String projectId) async {
    profiles.value = [for (final p in profiles.value) if (p.projectId != projectId) p];
    _ideas.remove(projectId);
    await _saveProfiles();
    await _save(_kIdeas, _ideas);
  }

  static Future<void> saveJeito(Jeito j) {
    jeito = j;
    return _save(_kJeito, j);
  }

  /// O que já foi pedido para este app e o que ele sabe fazer, prontos para tocar e usar.
  static List<String> ideasFor(AppProfile? p) => {
        ...?_ideas[p?.projectId ?? ''],
        for (final f in (p?.funcionalidades ?? '').split(RegExp(r'[,;\n]')))
          if (f.trim().length > 3) f.trim()[0].toUpperCase() + f.trim().substring(1),
      }.take(4).toList();
}
