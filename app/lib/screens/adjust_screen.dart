import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../i18n.dart';

class AdjustScreen extends StatefulWidget {
  final String jobId;
  final Map<String, dynamic> plan;
  const AdjustScreen({super.key, required this.jobId, required this.plan});
  @override
  State<AdjustScreen> createState() => _AdjustScreenState();
}

class _TextEntry {
  final int scene;
  final int eff;
  final TextEditingController text;
  final TextEditingController start;
  final TextEditingController end;
  _TextEntry(this.scene, this.eff, String t, String s, String e)
      : text = TextEditingController(text: t),
        start = TextEditingController(text: s),
        end = TextEditingController(text: e);
}

class _VoiceEntry {
  final TextEditingController text;
  final TextEditingController start;
  final TextEditingController end;
  _VoiceEntry(String t, String s, String e)
      : text = TextEditingController(text: t),
        start = TextEditingController(text: s),
        end = TextEditingController(text: e);
}

class _AdjustScreenState extends State<AdjustScreen> with SingleTickerProviderStateMixin {
  late Map<String, dynamic> _plan;
  final List<_TextEntry> _texts = [];
  final List<_VoiceEntry> _voices = [];
  bool _busy = false;
  late TabController _tab;
  double _totalDur = 0;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _plan = jsonDecode(jsonEncode(widget.plan)) as Map<String, dynamic>;
    _totalDur = (_plan['duration'] as num?)?.toDouble() ?? 23.0;
    final scenes = (_plan['scenes'] as List?) ?? [];
    for (var s = 0; s < scenes.length; s++) {
      final effs = (scenes[s]['effects'] as List?) ?? [];
      for (var e = 0; e < effs.length; e++) {
        final op = (effs[e]['op'] ?? '').toString();
        if (op == 'text' || op == 'caption') {
          final start = effs[e]['start'];
          final end = effs[e]['end'];
          _texts.add(_TextEntry(s, e, (effs[e]['text'] ?? '').toString(),
              start == null ? '' : (start as num).toStringAsFixed(2),
              end == null ? '' : (end as num).toStringAsFixed(2)));
        }
      }
    }
    final segs = (_plan['voice_segments'] as List?) ?? [];
    for (final seg in segs) {
      if (seg is Map) {
        _voices.add(_VoiceEntry(
            (seg['text'] ?? '').toString(),
            ((seg['start'] as num?) ?? 0).toStringAsFixed(2),
            seg['end'] == null ? '' : (seg['end'] as num).toStringAsFixed(2)));
      }
    }
    if (_voices.isEmpty && (_plan['narration'] ?? '').toString().trim().isNotEmpty) {
      _voices.add(_VoiceEntry((_plan['narration'] ?? '').toString(), '0.00', ''));
    }
  }

  @override
  void dispose() {
    for (final e in _texts) { e.text.dispose(); e.start.dispose(); e.end.dispose(); }
    for (final e in _voices) { e.text.dispose(); e.start.dispose(); e.end.dispose(); }
    _tab.dispose();
    super.dispose();
  }

  /// Espaça as falas ao longo do vídeo proporcional ao tamanho de cada texto (deixa 10% de
  /// respiro no fim). Se quiser pausas específicas, ajuste os campos Início/Fim depois.
  void _distributeVoices() {
    final totalChars = _voices.fold<int>(0, (a, v) => a + v.text.text.trim().length);
    if (totalChars <= 0) return;
    setState(() {
      double acc = 0;
      for (final v in _voices) {
        final chars = v.text.text.trim().length;
        v.start.text = acc.toStringAsFixed(2);
        v.end.text = '';
        acc += (chars / totalChars) * (_totalDur * 0.9);
      }
    });
  }

  double? _parse(String s) {
    s = s.trim().replaceAll(',', '.');
    if (s.isEmpty) return null;
    return double.tryParse(s);
  }

  Future<void> _apply() async {
    setState(() => _busy = true);
    try {
      final scenes = _plan['scenes'] as List;
      for (final e in _texts) {
        final eff = (scenes[e.scene]['effects'] as List)[e.eff] as Map<String, dynamic>;
        eff['text'] = e.text.text.trim();
        final st = _parse(e.start.text);
        final en = _parse(e.end.text);
        if (st == null) { eff.remove('start'); } else { eff['start'] = st.clamp(0, _totalDur); }
        if (en == null) { eff.remove('end'); } else { eff['end'] = en.clamp(0, _totalDur); }
      }
      final vlist = <Map<String, dynamic>>[];
      for (final v in _voices) {
        final t = v.text.text.trim();
        if (t.isEmpty) continue;
        final st = (_parse(v.start.text) ?? 0).clamp(0, _totalDur).toDouble();
        final en = _parse(v.end.text);
        final m = <String, dynamic>{'text': t, 'start': st};
        if (en != null && en > st) m['end'] = en.clamp(0, _totalDur).toDouble();
        vlist.add(m);
      }
      vlist.sort((a, b) => (a['start'] as double).compareTo(b['start'] as double));
      _plan['voice_segments'] = vlist;
      if (vlist.isNotEmpty) _plan['narration'] = null;
      await Api.requestVersion(widget.jobId, planJson: jsonEncode(_plan));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('adjustTitle')),
        bottom: TabBar(controller: _tab, tabs: [Tab(text: 'Textos'), Tab(text: 'Voz IA')]),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(children: [
            const Icon(Icons.timer_outlined, size: 16),
            const SizedBox(width: 6),
            Text('Duração do vídeo: ${_totalDur.toStringAsFixed(1)}s',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ]),
        ),
        Expanded(child: TabBarView(
          controller: _tab,
          children: [_buildTexts(), _buildVoice()],
        )),
      ]),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton.icon(
          onPressed: _busy ? null : _apply,
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
          label: Text(tr('applyRedo')),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
      ),
    );
  }

  Widget _buildTexts() {
    if (_texts.isEmpty) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(tr('noCaptions'), textAlign: TextAlign.center)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _texts.length,
      itemBuilder: (context, i) {
        final e = _texts[i];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('sceneN', {'n': '${e.scene + 1}'}), style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              TextField(
                controller: e.text,
                textCapitalization: TextCapitalization.sentences,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(labelText: 'Texto', border: const OutlineInputBorder(), isDense: true),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextField(
                  controller: e.start,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  decoration: InputDecoration(labelText: 'Início (s)', hintText: '0.00', border: const OutlineInputBorder(), isDense: true),
                )),
                const SizedBox(width: 8),
                Expanded(child: TextField(
                  controller: e.end,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  decoration: InputDecoration(labelText: 'Fim (s)', hintText: _totalDur.toStringAsFixed(1), border: const OutlineInputBorder(), isDense: true),
                )),
              ]),
              const SizedBox(height: 4),
              Text('Duração total: ${_totalDur.toStringAsFixed(1)}s • deixe vazio para tempo automático', style: const TextStyle(fontSize: 10, color: Colors.grey)),
            ]),
          ),
        );
      },
    );
  }

  Widget _buildVoice() {
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Text('Escreva o que a IA vai falar e os segundos (com centésimos) de início e fim de cada fala. Ex: 0.00 → 2.40. O Fim é opcional: se a fala for maior, é cortada; se o fim for depois, sobra uma pausa. Use "Distribuir" para espaçar tudo no vídeo.', style: const TextStyle(fontSize: 11, color: Colors.grey))),
      Expanded(
        child: _voices.isEmpty
            ? Center(child: Text('Nenhuma fala. Toque + para adicionar.', style: const TextStyle(color: Colors.grey)))
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _voices.length,
                itemBuilder: (context, i) {
                  final v = _voices[i];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(children: [
                        Row(children: [
                          Expanded(child: Text('Fala ${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                          IconButton(icon: const Icon(Icons.delete, size: 20), onPressed: () => setState(() => _voices.removeAt(i))),
                        ]),
                        TextField(
                          controller: v.text,
                          textCapitalization: TextCapitalization.sentences,
                          minLines: 1,
                          maxLines: 3,
                          decoration: InputDecoration(labelText: 'Texto da fala', border: const OutlineInputBorder(), isDense: true),
                        ),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(child: TextField(
                            controller: v.start,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                            decoration: InputDecoration(labelText: 'Início (s)', hintText: '2.50', border: const OutlineInputBorder(), isDense: true),
                          )),
                          const SizedBox(width: 8),
                          Expanded(child: TextField(
                            controller: v.end,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                            decoration: InputDecoration(labelText: 'Fim (s, opcional)', hintText: _totalDur.toStringAsFixed(1), border: const OutlineInputBorder(), isDense: true),
                          )),
                        ]),
                      ]),
                    ),
                  );
                },
              ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _voices.isEmpty ? null : _distributeVoices,
              icon: const Icon(Icons.schedule, size: 18),
              label: const Text('Distribuir'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: () => setState(() => _voices.add(_VoiceEntry(
                  '', _voices.isEmpty ? '0.00' : _voices.last.start.text, ''))),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Adicionar fala'),
            ),
          ),
        ]),
      ),
    ]);
  }
}
