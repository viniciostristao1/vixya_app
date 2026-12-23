import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../store.dart';
import '../theme.dart';

/// Um recado embaixo, pelo tempo de ler: ele fica por cima dos botões.
void avisar(BuildContext context, String texto) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(texto), duration: Duration(milliseconds: 1200 + 55 * texto.length)));

Future<bool> confirmar(BuildContext context, String pergunta, String acao) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(pergunta),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(tr('cancelar'), style: const TextStyle(color: Cores.suave))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(acao)),
        ],
      ),
    ) ??
    false;

class Logo extends StatelessWidget {
  final double size;
  const Logo({super.key, this.size = 36});
  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: BorderRadius.circular(size * .28),
      child: Image.asset('assets/icon/icon.png', width: size, height: size));
}

/// Ícone de um app do dono: o que ele escolheu, o conhecido pelo nome, ou a inicial.
class AppIcon extends StatelessWidget {
  final AppProfile? app;
  final double size;
  const AppIcon(this.app, {super.key, this.size = 48});

  static const _conhecidos = {
    'savelist': 'save_list',
    'taskix': 'taskix',
    'carlog': 'carlog',
    'calistimer': 'calis_timer',
    'calis': 'calis_timer',
  };

  @override
  Widget build(BuildContext context) {
    final nome = app?.name.trim() ?? '';
    final conhecido = _conhecidos[nome.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '')];
    final escolhido = (app?.icone ?? '').isEmpty ? null : Store.iconFile(app!.icone);
    final Widget figura;
    if (escolhido != null && escolhido.existsSync()) {
      figura = Image.file(escolhido, fit: BoxFit.cover, cacheWidth: (size * 3).round());
    } else if (conhecido != null) {
      figura = Image.asset('assets/apps/$conhecido.webp', fit: BoxFit.cover);
    } else {
      figura = ColoredBox(
        color: Cores.preto,
        child: Center(
          child: nome.isEmpty
              ? Icon(Icons.movie_rounded, size: size * .5, color: Cores.creme)
              : Text(nome[0].toUpperCase(), style: titulo(size * .54)),
        ),
      );
    }
    return ClipRRect(
        borderRadius: BorderRadius.circular(size * .26), child: SizedBox.square(dimension: size, child: figura));
  }
}

/// Figura do vídeo, sempre em pé. Sem capa, uma tela de celular desenhada na cor da marca.
class Cover extends StatelessWidget {
  final Job? job;
  final String cor;
  final double width;
  const Cover({super.key, this.job, required this.cor, required this.width});

  @override
  Widget build(BuildContext context) {
    final f = job == null ? null : Store.coverOf(job!);
    return ClipRRect(
      borderRadius: BorderRadius.circular(min(width * .13, 22)),
      child: SizedBox(
        width: width,
        height: width * 16 / 9,
        child: f == null
            ? CustomPaint(painter: _TelaVazia(corDaMarca(cor)))
            : Image.file(f, fit: BoxFit.cover, cacheWidth: (width * 3).round(), gaplessPlayback: true),
      ),
    );
  }
}

class _TelaVazia extends CustomPainter {
  final Color cor;
  _TelaVazia(this.cor);

  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 100;
    Paint p(Color c) => Paint()..color = c;
    final escura = HSLColor.fromColor(cor).withLightness(.34).toColor();
    canvas.drawRect(Offset.zero & s, p(const Color(0xFFFFFDF8)));
    canvas.drawRect(Rect.fromLTWH(0, 0, s.width, 27 * u), p(escura));
    RRect barra(double x, double y, double w, double h) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x * u, y * u, w * u, h * u), Radius.circular(h * u / 2));
    canvas.drawRRect(barra(9, 14, 46, 6), p(Colors.white.withValues(alpha: .92)));
    final linha = p(Color.lerp(cor, Colors.white, .62)!);
    for (var i = 0; i < 6; i++) {
      canvas.drawRRect(barra(9, 38 + i * 17, 9, 9), linha);
      canvas.drawRRect(barra(25, 40 + i * 17, const <double>[50, 38, 58, 44, 52, 34][i], 5.5), linha);
    }
    canvas.drawRect(Rect.fromLTWH(0, s.height - 24 * u, s.width, 24 * u), p(escura));
  }

  @override
  bool shouldRepaint(_TelaVazia old) => old.cor != cor;
}

/// Botão principal. Nunca some: [apagado] mostra que ainda falta algo, e o toque explica o quê.
class BotaoGrande extends StatelessWidget {
  final String texto;
  final IconData? icone;
  final VoidCallback? aoTocar;
  final bool apagado;
  final double? progresso; // 0 a 1: enchendo; enquanto isso, não aceita toque
  const BotaoGrande(this.texto, {super.key, this.icone, this.aoTocar, this.apagado = false, this.progresso});

  @override
  Widget build(BuildContext context) {
    final parado = progresso != null;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: apagado ? .5 : 1,
      child: Material(
        color: parado ? Cores.linha : Cores.destaque,
        borderRadius: BorderRadius.circular(99),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: parado ? null : aoTocar,
          child: SizedBox(
            height: 58,
            child: Stack(alignment: Alignment.center, children: [
              if (parado)
                Positioned.fill(
                  child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: progresso!.clamp(.0, 1),
                      child: const ColoredBox(color: Cores.destaque)),
                ),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (icone != null) ...[Icon(icone, color: Cores.preto, size: 24), const SizedBox(width: 8)],
                Flexible(
                  child: Text(texto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w700,
                          color: parado && progresso! < .5 ? Cores.creme : Cores.preto)),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class BotaoSecundario extends StatelessWidget {
  final String texto;
  final IconData icone;
  final VoidCallback? aoTocar;
  const BotaoSecundario(this.texto, this.icone, this.aoTocar, {super.key});

  @override
  Widget build(BuildContext context) => Material(
        color: Cores.cartao,
        borderRadius: BorderRadius.circular(99),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
              Icon(icone, size: 20, color: Cores.destaque),
              const SizedBox(width: 8),
              Flexible(
                child: Text(texto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ),
      );
}

/// Cartão claro para a próxima coisa a fazer: um por tela, senão nenhum se destaca.
class CartaoClaro extends StatelessWidget {
  final Widget figura;
  final String nome, texto;
  final VoidCallback aoTocar;
  const CartaoClaro({super.key, required this.figura, required this.nome, required this.texto, required this.aoTocar});

  @override
  Widget build(BuildContext context) => Material(
        color: Cores.creme,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: Stack(children: [
            Positioned(left: 0, top: 0, bottom: 0, width: 84, child: figura),
            Container(
              constraints: const BoxConstraints(minHeight: 92),
              padding: const EdgeInsets.fromLTRB(99, 16, 14, 16),
              child: Row(children: [
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(nome, maxLines: 2, overflow: TextOverflow.ellipsis, style: titulo(18.5, cor: Cores.preto)),
                    const SizedBox(height: 4),
                    Text(texto,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: Cores.preto.withValues(alpha: .72))),
                  ]),
                ),
                const SizedBox(width: 12),
                const Icon(Icons.arrow_forward_rounded, color: Cores.preto),
              ]),
            ),
          ]),
        ),
      );
}

/// Botão só de contorno: acrescentar mais um a uma lista.
class Contorno extends StatelessWidget {
  final String texto;
  final IconData icone;
  final VoidCallback aoTocar;
  const Contorno(this.texto, this.icone, this.aoTocar, {super.key});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26), side: const BorderSide(color: Cores.linha, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 19),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icone, color: Cores.destaque),
              const SizedBox(width: 8),
              Text(texto, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

/// Escolha de um entre vários, em pílulas. A marcada fica na cor de destaque.
class Escolha<T> extends StatelessWidget {
  final Map<T, String> opcoes;
  final T valor;
  final ValueChanged<T> aoMudar;
  const Escolha({super.key, required this.opcoes, required this.valor, required this.aoMudar});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in opcoes.entries)
          Material(
            color: e.key == valor ? Cores.destaque : Cores.fundoEscuro,
            borderRadius: BorderRadius.circular(99),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => aoMudar(e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
                child: Text(e.value,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: e.key == valor ? Cores.preto : Cores.creme)),
              ),
            ),
          ),
      ]);
}

/// Escolha da proporção, com o desenho de cada uma.
class EscolhaDeFormato<T> extends StatelessWidget {
  final Map<T, (String, double)> opcoes; // nome e largura / altura
  final T valor;
  final ValueChanged<T> aoMudar;
  const EscolhaDeFormato({super.key, required this.opcoes, required this.valor, required this.aoMudar});

  @override
  Widget build(BuildContext context) => Row(spacing: 8, children: [
        for (final MapEntry(key: v, value: (nome, r)) in opcoes.entries)
          Expanded(
            child: Material(
              color: v == valor ? Cores.destaque : Cores.fundoEscuro,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => aoMudar(v),
                child: SizedBox(
                  height: 84,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    SizedBox(
                      height: 34,
                      child: Center(
                        child: Container(
                          width: min(37, 33 * r),
                          height: min(37, 33 * r) / r,
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: v == valor ? Cores.preto : Cores.creme, width: 2.2)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(nome,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600, color: v == valor ? Cores.preto : Cores.creme)),
                  ]),
                ),
              ),
            ),
          ),
      ]);
}

/// Um grupo de opções numa folha: o nome (chave do texto) e o que se escolhe.
class Grupo extends StatelessWidget {
  final String nome;
  final Widget child;
  const Grupo(this.nome, this.child, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(nome), style: const TextStyle(fontSize: 14.5, color: Cores.suave)),
          const SizedBox(height: 9),
          child,
        ]),
      );
}

/// Folha que sobe de baixo, com título. Não cobre o teclado.
Future<T?> folha<T>(BuildContext context, String nome, Widget Function(BuildContext) corpo, {bool escurece = true}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      barrierColor: escurece ? null : Colors.transparent,
      builder: (c) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 16),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(nome), style: titulo(25)),
              corpo(c),
            ]),
          ),
        ),
      ),
    );

/// Estado do vídeo em duas palavras, com a cor que ele tem nas listas.
(String, Color) estadoCurto(Job j) => switch (j.state) {
      'WAITING_SCRIPT' => (tr('eRoteiro'), const Color(0xFFF8C978)),
      'WAITING_APPROVAL' => (tr('ePrevia'), Cores.destaque),
      'COMPLETED' => (tr('ePronto'), const Color(0xFFA6DDB8)),
      'FAILED' => (tr('eFalhou'), Cores.erro),
      _ => (tr('eMontando'), const Color(0xFFB9CDF6)),
    };

/// Capa com o estado embaixo, para grades e fileiras.
class CartaoDeVideo extends StatelessWidget {
  final Job job;
  final double width;
  final VoidCallback aoTocar;
  const CartaoDeVideo(this.job, {super.key, required this.width, required this.aoTocar});

  @override
  Widget build(BuildContext context) {
    final app = Store.profile(job.projectId);
    final (texto, cor) = estadoCurto(job);
    return GestureDetector(
      onTap: aoTocar,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: width,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Cover(job: job, cor: app?.cores ?? '', width: width),
          const SizedBox(height: 8),
          Text(job.objective.isNotEmpty ? job.objective : app?.name ?? tr('videoAvulso'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: cor)),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Miniatura de arquivo local, com um "x" para tirar.
class Miniatura extends StatelessWidget {
  final Widget child;
  final String? rotulo;
  final VoidCallback aoTirar;
  final VoidCallback? aoTocar;
  const Miniatura({super.key, required this.child, this.rotulo, required this.aoTirar, this.aoTocar});

  static const altura = 118.0, largura = 67.0;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: largura,
        height: altura,
        child: Stack(children: [
          Positioned.fill(
              child: GestureDetector(
                  onTap: aoTocar, child: ClipRRect(borderRadius: BorderRadius.circular(12), child: child))),
          if (rotulo != null)
            Positioned(
              left: 5,
              bottom: 5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: .7), borderRadius: BorderRadius.circular(7)),
                child: Text(rotulo!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
              ),
            ),
          Positioned(
            right: 0,
            top: 0,
            child: GestureDetector(
              onTap: aoTirar,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: .7), shape: BoxShape.circle),
                  child: const Icon(Icons.close_rounded, size: 15, color: Colors.white),
                ),
              ),
            ),
          ),
        ]),
      );
}

/// Imagem local reduzida: print de celular em tamanho cheio pesa na memória do aparelho.
Widget imagemLocal(File f) => Image.file(f, fit: BoxFit.cover, cacheWidth: 220);
