import 'package:flutter/material.dart';

import '../celular.dart';
import '../corte/motor.dart';
import '../corte/projeto.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/pecas.dart';
import '../widgets/quadro_de.dart';
import 'apps_screen.dart';
import 'cut_screen.dart';

/// Leva vídeos do celular para o cortador, já juntos e em ordem.
Future<void> cortar(BuildContext context, List<Midia> midias) async {
  final fontes = await abrirFontes(context, midias);
  if (fontes.isEmpty || !context.mounted) return;
  await abrir<void>(context, CutScreen(fontes.skip(1).fold(Projeto.de(fontes.first), (p, f) => p.juntar(f))));
}

/// Aba "Cortar": qualquer vídeo do celular, sem servidor e sem app cadastrado.
class CutTab extends StatelessWidget {
  const CutTab({super.key});

  Future<void> _continuar(BuildContext context, Projeto p) async {
    try {
      // o endereço de um vídeo recebido por "Compartilhar" deixa de valer quando o app fecha
      for (final t in p.trechos) {
        await Motor.atual.abrir(t.fonte.uri, t.fonte.nome);
      }
    } on MotorErro {
      Store.corte.value = null;
      if (context.mounted) avisar(context, tr('naoAbre'));
      return;
    }
    if (context.mounted) await abrir<void>(context, CutScreen(p));
  }

  Widget _faz(IconData i, String texto) => Padding(
        padding: const EdgeInsets.only(top: 13),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 22, color: Cores.destaque),
          const SizedBox(width: 13),
          Expanded(child: Text(tr(texto), style: const TextStyle(fontSize: 16, height: 1.35))),
        ]),
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 24), children: [
          Text(tr('cortarTitulo'), style: titulo(35)),
          const SizedBox(height: 12),
          Text(tr('cortarTexto'), style: const TextStyle(fontSize: 16.5, height: 1.45, color: Cores.suave)),
          const SizedBox(height: 24),
          BotaoGrande(tr('escolherVideo'),
              icone: Icons.video_library_rounded, aoTocar: () async {
                final m = await Celular.escolher();
                if (context.mounted) await cortar(context, m);
              }),
          const SizedBox(height: 10),
          BotaoSecundario(tr('procurarPastas'), Icons.folder_rounded, () async {
            final m = await Celular.escolher(arquivos: true);
            if (context.mounted) await cortar(context, m);
          }),
          ValueListenableBuilder(
            valueListenable: Store.corte,
            builder: (context, p, _) => p == null
                ? const SizedBox()
                : Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: Material(
                      color: Cores.creme,
                      borderRadius: BorderRadius.circular(22),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _continuar(context, p),
                        child: SizedBox(
                          height: 92,
                          child: Row(children: [
                            SizedBox(width: 84, child: QuadroDe(p.trechos.first.fonte, p.trechos.first.ini)),
                            const SizedBox(width: 15),
                            Expanded(
                              child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(tr('continuarCorte'),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: titulo(18.5, cor: Cores.preto)),
                                    const SizedBox(height: 4),
                                    Text('${relogio(p.duracaoFinal)}  ·  ${p.trechos.first.fonte.nome}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 14, color: Cores.preto.withValues(alpha: .72))),
                                  ]),
                            ),
                            const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 14),
                                child: Icon(Icons.arrow_forward_rounded, color: Cores.preto)),
                          ]),
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 30),
          Text(tr('daParaFazer'), style: titulo(21)),
          _faz(Icons.content_cut_rounded, 'faz1'),
          _faz(Icons.add_to_photos_rounded, 'faz2'),
          _faz(Icons.crop_portrait_rounded, 'faz3'),
          _faz(Icons.view_carousel_rounded, 'faz4'),
          const SizedBox(height: 24),
          Text(tr('atalhoCompartilhar'), style: const TextStyle(fontSize: 14.5, height: 1.4, color: Cores.suave)),
        ]),
      );
}
