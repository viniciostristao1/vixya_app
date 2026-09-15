import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../api.dart';
import '../config.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import 'progress_screen.dart';

/// Aba EXECUÇÃO: escolhe o app (perfil), mídia, prompt (ou deixa vazio p/ a IA), estilo,
/// idioma, velocidade e proporção -> GERAR. Sem AppBar próprio (a casca já fornece).
class ExecutionScreen extends StatefulWidget {
  const ExecutionScreen({super.key});
  @override
  State<ExecutionScreen> createState() => _ExecutionScreenState();
}

class _ExecutionScreenState extends State<ExecutionScreen> {
  File? _video;
  final List<File> _shots = [];
  final _objective = TextEditingController();
  String _style = 'auto';
  String _lang = 'pt';
  String _model = 'deepseek-v4-flash';
  String _aspect = '9:16';
  double _speed = 1.0;
  String _voice = 'none'; // none | ai | mine
  String _music = 'auto'; // auto | none | upbeat | chill | epic | clean
  String _level = 'pro'; // pro (todos os recursos) | basico (acabamento limpo)
  File? _voiceFile;
  final _rec = AudioRecorder();
  bool _recording = false;
  int _recSecs = 0;
  Timer? _recTimer;
  bool _sending = false;

  static const _styles = ['auto', 'dinamico', 'minimalista', 'tutorial', 'marketing', 'hook_viral', 'oferta'];
  static const _styleLabels = {
    'auto': 'Auto Profissional', 'dinamico': 'Dinâmico', 'minimalista': 'Minimalista',
    'tutorial': 'Tutorial', 'marketing': 'Marketing', 'hook_viral': 'Hook Viral', 'oferta': 'Oferta',
  };
  static const _langs = {'pt': 'Português', 'es': 'Espanhol', 'en': 'Inglês'};
  static final Map<double, String> _speeds = {0.75: '0.75x', 1.0: '1x', 1.5: '1.5x'};

  @override
  void initState() {
    super.initState();
    _lang = langCtrl.current.value.code;
    langCtrl.current.addListener(_onLang);
    Store.models.addListener(_onStore);
    Store.jobs.addListener(_onStore);
    Store.selectedProjectId.addListener(_onStore);
    Store.promptsByApp.addListener(_onStore);
    Store.pendingObjective.addListener(_onPending);
    Store.syncFromServer();
  }

  void _onLang() { if (mounted) setState(() => _lang = langCtrl.current.value.code); }
  void _onStore() { if (mounted) setState(() {}); }
  void _onPending() {
    final t = Store.pendingObjective.value;
    if (t != null && mounted) {
      setState(() => _objective.text = t);
      Store.pendingObjective.value = null;
    }
  }

  @override
  void dispose() {
    langCtrl.current.removeListener(_onLang);
    Store.models.removeListener(_onStore);
    Store.jobs.removeListener(_onStore);
    Store.selectedProjectId.removeListener(_onStore);
    Store.promptsByApp.removeListener(_onStore);
    Store.pendingObjective.removeListener(_onPending);
    _objective.dispose();
    _recTimer?.cancel();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _startRec() async {
    try {
      if (!await _rec.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('micDenied'))));
        return;
      }
      final dir = await _mediaDir();
      final path = '${dir.path}/voz_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _rec.start(const RecordConfig(), path: path);
      setState(() { _recording = true; _recSecs = 0; });
      _recTimer = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() => _recSecs++); });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    }
  }

  Future<void> _stopRec() async {
    _recTimer?.cancel();
    try {
      final path = await _rec.stop();
      if (mounted) setState(() { _recording = false; if (path != null) _voiceFile = File(path); });
    } catch (_) {
      if (mounted) setState(() => _recording = false);
    }
  }

  // pasta PRIVADA do app (getApplicationSupportDirectory), com .nomedia -> a galeria NUNCA a
  // escaneia. As cópias dos prints ficam aqui, não no cache (que causava duplicata na galeria).
  Future<Directory> _mediaDir() async {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}/vixya_media');
    if (!await d.exists()) await d.create(recursive: true);
    final n = File('${d.path}/.nomedia');
    if (!await n.exists()) {
      try { await n.create(); } catch (_) {}
    }
    return d;
  }

  Future<File> _toInternal(File src) async {
    try {
      final dir = await _mediaDir();
      final name = src.path.split('/').last;
      final dst = File('${dir.path}/${DateTime.now().millisecondsSinceEpoch}_$name');
      if (await dst.exists()) await dst.delete();
      return await src.copy(dst.path);
    } catch (_) {
      return src;
    }
  }

  // image_picker: usa o seletor de fotos do sistema e copia p/ o cache INTERNO do app (nunca
  // escaneado pela galeria) -> não duplica os prints. Depois copiamos p/ a pasta privada estável.
  final _picker = ImagePicker();

  Future<void> _pickVideo() async {
    final x = await _picker.pickVideo(source: ImageSource.gallery);
    if (x != null) {
      final f = await _toInternal(File(x.path));
      if (mounted) setState(() => _video = f);
    }
  }

  Future<void> _pickShots() async {
    final xs = await _picker.pickMultiImage();
    if (xs.isNotEmpty) {
      final copied = <File>[];
      for (final x in xs) {
        copied.add(await _toInternal(File(x.path)));
      }
      if (mounted && copied.isNotEmpty) setState(() => _shots.addAll(copied));
    }
  }

  Future<void> _generate() async {
    if (_video == null) return;
    setState(() => _sending = true);
    try {
      final files = [_video!, ..._shots];
      if (_voice == 'mine' && _voiceFile != null) files.add(_voiceFile!);
      final obj = _objective.text.trim();
      final id = await Api.createJob(
        files: files,
        objective: obj,
        style: _style,
        model: _model,
        language: _lang,
        aspect: _aspect,
        speed: _speed,
        voice: _voice,
        music: _music,
        level: _level,
        projectId: Store.selectedProjectId.value,
      );
      await Store.addJob(id, obj);
      if (mounted) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => ProgressScreen(jobId: id)));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final models = Store.models.value;
    final profiles = Store.profiles.value;
    final selId = Store.selectedProjectId.value;
    final ready = _video != null && Config.isSet;
    final modelValue = (models.contains(_model) || _model == 'deepseek-v4-flash') ? _model : (models.isNotEmpty ? models.first : 'deepseek-v4-flash');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!Config.isSet)
          Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(padding: const EdgeInsets.all(12), child: Text(tr('backendNeeded'))),
          ),
        // App (perfil) — o que torna a geração boa SEM prompt
        DropdownButtonFormField<String>(
          initialValue: profiles.any((p) => p.projectId == selId) ? selId : '',
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('appLabel'), border: const OutlineInputBorder()),
          items: [
            DropdownMenuItem(value: '', child: Text(tr('noApp'), overflow: TextOverflow.ellipsis)),
            ...profiles.map((p) => DropdownMenuItem(value: p.projectId, child: Text(p.name, overflow: TextOverflow.ellipsis))),
          ],
          onChanged: (v) => Store.setSelected(v ?? ''),
        ),
        const SizedBox(height: 12),
        _tile(Icons.videocam, _video == null ? tr('addVideo') : _video!.path.split('/').last, _pickVideo),
        _tile(Icons.image, _shots.isEmpty ? tr('addPrints') : tr('printsCount', {'n': '${_shots.length}'}), _pickShots),
        const SizedBox(height: 16),
        Stack(children: [
          TextField(
            controller: _objective,
            textCapitalization: TextCapitalization.sentences,
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: tr('objective'),
              helperText: tr('promptHint'),
              helperMaxLines: 2,
              border: const OutlineInputBorder(),
              contentPadding: const EdgeInsets.fromLTRB(12, 12, 44, 12),
            ),
          ),
          Positioned(
            top: 2, right: 2,
            child: IconButton(
              tooltip: 'Limpar', icon: const Icon(Icons.cleaning_services, size: 20),
              onPressed: () => setState(() => _objective.clear()),
            ),
          ),
        ]),
        if (Store.promptsFor(selId).isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in Store.promptsFor(selId).take(6))
              ActionChip(
                label: Text(p.length > 34 ? '${p.substring(0, 34)}…' : p, style: const TextStyle(fontSize: 11)),
                onPressed: () => setState(() => _objective.text = p),
              ),
          ]),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _dd(tr('style'), _style, _styles.map((s) => MapEntry(s, _styleLabels[s] ?? s)), (v) => setState(() => _style = v))),
          const SizedBox(width: 12),
          Expanded(child: _dd(tr('langLabel'), _lang, _langs.entries.map((e) => MapEntry(e.key, e.value)), (v) => setState(() => _lang = v))),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _dd(tr('aspect'), _aspect, {
            '9:16': tr('aspect916'), '1:1': tr('aspect11'), '16:9': tr('aspect169'),
          }.entries.map((e) => MapEntry(e.key, e.value)), (v) => setState(() => _aspect = v))),
          const SizedBox(width: 12),
          Expanded(child: DropdownButtonFormField<double>(
            initialValue: _speed,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('speed'), border: const OutlineInputBorder()),
            items: _speeds.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
            onChanged: (v) => setState(() => _speed = v ?? 1.0),
          )),
        ]),
        if (_style == 'auto')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Auto Profissional: IA escolhe estilo e ativa karaoke, CTA pulsa e zoom sozinha.',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.primary)),
          ),
        const SizedBox(height: 12),
        // VOZ: sem voz / voz da IA (TTS grátis no servidor) / minha voz (gravar)
        _dd(tr('voice'), _voice, {
          'none': tr('voiceNone'), 'ai': tr('voiceAI'), 'mine': tr('voiceMine'),
        }.entries.map((e) => MapEntry(e.key, e.value)), (v) => setState(() => _voice = v)),
        if (_voice == 'ai')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(tr('voiceAIHint'), style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.primary)),
          ),
        if (_voice == 'mine')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Expanded(
                child: _recording
                    ? FilledButton.icon(
                        onPressed: _stopRec,
                        icon: const Icon(Icons.stop),
                        label: Text(tr('stopRec', {'n': '$_recSecs'})),
                        style: FilledButton.styleFrom(backgroundColor: Colors.red),
                      )
                    : OutlinedButton.icon(
                        onPressed: _startRec,
                        icon: const Icon(Icons.mic),
                        label: Text(_voiceFile == null ? tr('recordVoice') : tr('recordAgain')),
                      ),
              ),
              if (_voiceFile != null && !_recording) ...[
                const SizedBox(width: 8),
                const Icon(Icons.check_circle, color: Colors.green, size: 22),
              ],
            ]),
          ),
        const SizedBox(height: 12),
        // TRILHA: automática (a IA escolhe pelo estilo) ou uma faixa pronta; cortes na batida
        _dd(tr('music'), _music, {
          'auto': tr('musicAuto'), 'none': tr('musicNone'), 'upbeat': tr('musicUpbeat'),
          'chill': tr('musicChill'), 'epic': tr('musicEpic'), 'clean': tr('musicClean'),
        }.entries.map((e) => MapEntry(e.key, e.value)), (v) => setState(() => _music = v)),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(tr('musicHint'), style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.primary)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(tr('levelPro'), style: const TextStyle(fontSize: 14)),
          subtitle: Text(_level == 'pro' ? tr('levelProHint') : tr('levelBasicHint'),
              style: const TextStyle(fontSize: 11)),
          value: _level == 'pro',
          onChanged: (v) => setState(() => _level = v ? 'pro' : 'basico'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: modelValue,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('ia'), border: const OutlineInputBorder()),
          items: [
            if (!models.contains('deepseek-v4-flash'))
              const DropdownMenuItem(value: 'deepseek-v4-flash', child: Text('deepseek-v4-flash ★ padrão')),
            ...models.map((m) => DropdownMenuItem(value: m, child: Text(m, overflow: TextOverflow.ellipsis))),
          ],
          onChanged: (v) => setState(() => _model = v ?? 'deepseek-v4-flash'),
        ),
        const SizedBox(height: 24),
        GerarButton(
          onPressed: (ready && !_sending) ? _generate : null,
          sending: _sending,
          label: _sending ? tr('sending') : tr('generate'),
        ),
        const SizedBox(height: 12),
        Text('v0.1.28 • ${Config.backendUrl}', style: const TextStyle(fontSize: 10, color: Colors.grey), textAlign: TextAlign.center),
        const SizedBox(height: 16),
        ValueListenableBuilder<List<JobRecord>>(
          valueListenable: Store.jobs,
          builder: (context, list, _) {
            if (list.isEmpty) return Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('noRecent'), style: const TextStyle(fontSize: 11, color: Colors.grey), textAlign: TextAlign.center));
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('recentVideos'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 8),
              for (final j in list.take(5))
                Card(child: ListTile(
                  dense: true,
                  title: Text(j.objective.isEmpty ? j.id : j.objective, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  subtitle: Text(j.id, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                  trailing: FilledButton.tonal(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProgressScreen(jobId: j.id))), child: Text(tr('open'), style: const TextStyle(fontSize: 11))),
                )),
            ]);
          },
        ),
      ],
    );
  }

  Widget _dd(String label, String value, Iterable<MapEntry<String, String>> items, ValueChanged<String> onCh) =>
      DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        items: items.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))).toList(),
        onChanged: (v) => onCh(v ?? value),
      );

  Widget _tile(IconData icon, String label, VoidCallback onTap) => Card(
        child: ListTile(leading: Icon(icon), title: Text(label), trailing: const Icon(Icons.add), onTap: onTap),
      );
}
