import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../i18n.dart';
import '../theme.dart';
import '../widgets/pecas.dart';

/// Um texto do roteiro (na tela ou falado) com o tempo dele. Tempo vazio = automático.
class _Trecho {
  final Map<String, dynamic>? efeito; // de onde veio no plano; null = fala
  final int cena;
  final TextEditingController texto, comeca, termina;
  bool tempoAberto = false;

  _Trecho(String t, dynamic ini, dynamic fim, {this.efeito, this.cena = 0})
      : texto = TextEditingController(text: t),
        comeca = TextEditingController(text: _num(ini)),
        termina = TextEditingController(text: _num(fim));

  static String _num(dynamic v) => v is num ? v.toStringAsFixed(2) : '';
  static double? _ler(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));
  double? get inicio => _ler(comeca);
  double? get fim => _ler(termina);

  void dispose() {
    texto.dispose();
    comeca.dispose();
    termina.dispose();
  }
}

/// Mudar os textos da tela e as falas, sem refazer o roteiro. Devolve true se mandou refazer.
class AdjustScreen extends StatefulWidget {
  final String jobId;
  final Map<String, dynamic> plan;
  const AdjustScreen({super.key, required this.jobId, required this.plan});
  @override
  State<AdjustScreen> createState() => _AdjustScreenState();
}

class _AdjustScreenState extends State<AdjustScreen> {
  late final Map<String, dynamic> _plano = jsonDecode(jsonEncode(widget.plan)) as Map<String, dynamic>;
  late final double _duracao = (_plano['duration'] as num?)?.toDouble() ?? 23;
  final List<_Trecho> _naTela = [];
  final List<_Trecho> _falas = [];
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    for (final (i, c) in ((_plano['scenes'] as List?) ?? []).indexed) {
      for (final e in ((c as Map)['effects'] as List?) ?? []) {
        if (e is Map<String, dynamic> && (e['op'] == 'text' || e['op'] == 'caption')) {
          _naTela.add(_Trecho('${e['text'] ?? ''}', e['start'], e['end'], efeito: e, cena: i));
        }
      }
    }
    for (final s in (_plano['voice_segments'] as List?) ?? []) {
      if (s is Map) _falas.add(_Trecho('${s['text'] ?? ''}', s['start'] ?? 0, s['end']));
    }
    final narracao = '${_plano['narration'] ?? ''}'.trim();
    if (_falas.isEmpty && narracao.isNotEmpty) _falas.add(_Trecho(narracao, 0, null));
  }

  @override
  void dispose() {
    for (final t in [..._naTela, ..._falas]) {
      t.dispose();
    }
    super.dispose();
  }

  /// Divide o vídeo entre as falas pelo tamanho de cada texto, com 10% de respiro no fim.
  void _espalhar() {
    final total = _falas.fold(0, (a, f) => a + f.texto.text.trim().length);
    if (total == 0) return;
    var t = 0.0;
    setState(() {
      for (final f in _falas) {
        f.comeca.text = t.toStringAsFixed(2);
        f.termina.clear();
        t += f.texto.text.trim().length / total * _duracao * .9;
      }
    });
  }

  Future<void> _refazer() async {
    setState(() => _enviando = true);
    void tempo(Map<String, dynamic> m, String k, double? v) =>
        v == null ? m.remove(k) : m[k] = v.clamp(0, _duracao).toDouble();
    for (final t in _naTela) {
      t.efeito!['text'] = t.texto.text.trim();
      tempo(t.efeito!, 'start', t.inicio);
      tempo(t.efeito!, 'end', t.fim);
    }
    final falas = <Map<String, dynamic>>[];
    for (final f in _falas) {
      if (f.texto.text.trim().isEmpty) continue;
      final m = <String, dynamic>{'text': f.texto.text.trim()};
      tempo(m, 'start', f.inicio ?? 0);
      if ((f.fim ?? 0) > (m['start'] as double)) tempo(m, 'end', f.fim);
      falas.add(m);
    }
    falas.sort((a, b) => (a['start'] as double).compareTo(b['start'] as double));
    _plano['voice_segments'] = falas;
    if (falas.isNotEmpty) _plano['narration'] = null;
    try {
      await Api.requestVersion(widget.jobId, plan: _plano);
      if (mounted) Navigator.pop(context, true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _enviando = false);
      avisar(context, e.message);
    }
  }

  Widget _tempo(String rotulo, TextEditingController c) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(rotulo), style: const TextStyle(fontSize: 13.5, color: Cores.suave)),
          const SizedBox(height: 5),
          TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: InputDecoration(fillColor: Cores.fundoEscuro, isDense: true, hintText: tr('tempoAuto')),
          ),
        ]),
      );

  Widget _cartao(_Trecho t, String nome, {VoidCallback? aoTirar}) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(16, 8, 10, 14),
        decoration: BoxDecoration(color: Cores.cartao, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(nome, style: const TextStyle(fontSize: 14.5, color: Cores.suave))),
            TextButton.icon(
              onPressed: () => setState(() => t.tempoAberto = !t.tempoAberto),
              icon: Icon(t.tempoAberto ? Icons.expand_less_rounded : Icons.schedule_rounded, size: 19),
              label: Text(tr('tempo')),
            ),
            if (aoTirar != null)
              IconButton(
                  tooltip: tr('apagar'),
                  onPressed: aoTirar,
                  icon: const Icon(Icons.delete_rounded, size: 21, color: Cores.suave)),
          ]),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: TextField(
              controller: t.texto,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 17, height: 1.35),
              decoration: const InputDecoration(fillColor: Cores.fundoEscuro),
            ),
          ),
          if (t.tempoAberto)
            Padding(
              padding: const EdgeInsets.only(top: 12, right: 6),
              child: Row(spacing: 10, children: [_tempo('comeca', t.comeca), _tempo('termina', t.termina)]),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    const margem = EdgeInsets.fromLTRB(20, 16, 20, 20);
    Widget vazio(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(tr(t), style: const TextStyle(fontSize: 16, color: Cores.suave)));
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('ajustarTextos')),
          bottom: TabBar(
            dividerColor: Cores.linha,
            labelStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 16, fontWeight: FontWeight.w700),
            unselectedLabelColor: Cores.suave,
            tabs: [Tab(text: tr('abaNaTela')), Tab(text: tr('abaFalado'))],
          ),
        ),
        body: TabBarView(children: [
          ListView(padding: margem, children: [
            if (_naTela.isEmpty) vazio('semTextos'),
            for (final t in _naTela) _cartao(t, tr('cenaN', {'n': '${t.cena + 1}'})),
          ]),
          ListView(padding: margem, children: [
            if (_falas.isEmpty) vazio('semFalas'),
            for (final (i, f) in _falas.indexed)
              _cartao(f, tr('falaN', {'n': '${i + 1}'}), aoTirar: () => setState(() => _falas.removeAt(i).dispose())),
            Row(children: [
              TextButton.icon(
                  onPressed: () =>
                      setState(() => _falas.add(_Trecho('', _falas.isEmpty ? 0 : _falas.last.inicio, null))),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(tr('adicionarFala'))),
              const Spacer(),
              if (_falas.length > 1) TextButton(onPressed: _espalhar, child: Text(tr('espalharFalas'))),
            ]),
          ]),
        ]),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: BotaoGrande(tr('refazer'), progresso: _enviando ? 1 : null, aoTocar: _refazer),
        ),
      ),
    );
  }
}
