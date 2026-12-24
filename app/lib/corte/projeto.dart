import 'dart:math';
import 'dart:ui';

/// Um vídeo do celular, lido no lugar em que está: nada é copiado.
class Fonte {
  final String uri; // content://... da galeria, ou o caminho de um arquivo
  final String nome;
  final double duracao; // segundos
  final Size tamanho; // como se vê, já girado
  final String som; // o formato do som; vazio = vídeo mudo
  const Fonte({
    required this.uri,
    required this.nome,
    required this.duracao,
    required this.tamanho,
    this.som = 'audio/mp4a-latm',
  });

  factory Fonte.fromJson(Map<String, dynamic> j) => Fonte(
        uri: j['uri'] as String,
        nome: j['nome'] as String,
        duracao: (j['duracao'] as num).toDouble(),
        tamanho: Size((j['w'] as num).toDouble(), (j['h'] as num).toDouble()),
        som: j['som'] as String,
      );
  Map<String, dynamic> toJson() =>
      {'uri': uri, 'nome': nome, 'duracao': duracao, 'w': tamanho.width, 'h': tamanho.height, 'som': som};
}

/// Um pedaço contínuo de um vídeo, em segundos dele.
class Trecho {
  final Fonte fonte;
  final double ini, fim;
  const Trecho(this.fonte, this.ini, this.fim);
  double get dur => fim - ini;
}

enum Formato {
  original(0),
  emPe(9 / 16),
  quadrado(1),
  deitado(16 / 9);

  final double proporcao; // largura / altura; 0 = a do próprio vídeo
  const Formato(this.proporcao);
}

/// Um corte: os pedaços em ordem e o jeito como saem. Nunca muda por dentro; cada ação devolve
/// outro projeto (ou null, se não dá), e por isso desfazer é só voltar ao anterior.
///
/// `t` é sempre o tempo na fita: a soma dos pedaços, antes da velocidade.
class Projeto {
  final List<Trecho> trechos;
  final Formato formato;
  final bool inteiro; // mostra o vídeo todo, com fundo em volta; senão corta as bordas
  final double foco; // -1 a 1: para que lado olha o recorte
  final double velocidade;
  final bool som;
  final String titulo;
  final bool tituloEmbaixo;

  const Projeto(
    this.trechos, {
    this.formato = Formato.original,
    this.inteiro = false,
    this.foco = 0,
    this.velocidade = 1,
    this.som = true,
    this.titulo = '',
    this.tituloEmbaixo = false,
  });

  Projeto.de(Fonte f) : this([Trecho(f, 0, f.duracao)]);

  /// A tela que o próprio Vixya gravou: sai sem a abertura do outro app ([util] = quando ele apareceu) e sem o gesto de
  /// voltar. Nada se perde: em "Aparar" dá para puxar as pontas de volta.
  factory Projeto.daTela(Fonte f, double util) {
    final ini = util + .8, fim = f.duracao - 2;
    return fim - ini < 1.5 ? Projeto.de(f) : Projeto([Trecho(f, ini, fim)]);
  }

  static const minimo = .3; // segundos; pedaço menor que isso nem se vê

  Projeto com({
    List<Trecho>? trechos,
    Formato? formato,
    bool? inteiro,
    double? foco,
    double? velocidade,
    bool? som,
    String? titulo,
    bool? tituloEmbaixo,
  }) =>
      Projeto(
        trechos ?? this.trechos,
        formato: formato ?? this.formato,
        inteiro: inteiro ?? this.inteiro,
        foco: foco ?? this.foco,
        velocidade: velocidade ?? this.velocidade,
        som: som ?? this.som,
        titulo: titulo ?? this.titulo,
        tituloEmbaixo: tituloEmbaixo ?? this.tituloEmbaixo,
      );

  // ---------------------------------------------------------------- tempo
  double get duracao => trechos.fold(0, (a, t) => a + t.dur);

  /// O que o vídeo pronto vai durar.
  double get duracaoFinal => duracao / velocidade;

  double inicioDe(int i) => trechos.take(i).fold(0, (a, t) => a + t.dur);

  /// O pedaço debaixo de [t] e o instante correspondente dentro do vídeo dele.
  (int, double) onde(double t) {
    var ini = 0.0;
    for (final (i, x) in trechos.indexed) {
      if (t < ini + x.dur || i == trechos.length - 1) return (i, (x.ini + t - ini).clamp(x.ini, x.fim));
      ini += x.dur;
    }
    throw StateError('projeto sem trechos');
  }

  // ---------------------------------------------------------------- cortes
  Projeto _entre(double a, double b) {
    final novos = <Trecho>[];
    var ini = 0.0;
    for (final x in trechos) {
      final de = max(a, ini), ate = min(b, ini + x.dur);
      if (ate - de > .001) novos.add(Trecho(x.fonte, x.ini + de - ini, x.ini + ate - ini));
      ini += x.dur;
    }
    return com(trechos: novos);
  }

  Projeto? comecarEm(double t) => t < .01 || duracao - t < minimo ? null : _entre(t, duracao);
  Projeto? terminarEm(double t) => duracao - t < .01 || t < minimo ? null : _entre(0, t);

  Projeto? dividir(double t) {
    final (i, s) = onde(t);
    final x = trechos[i];
    if (s - x.ini < minimo || x.fim - s < minimo) return null;
    return com(trechos: [
      ...trechos.take(i),
      Trecho(x.fonte, x.ini, s),
      Trecho(x.fonte, s, x.fim),
      ...trechos.skip(i + 1),
    ]);
  }

  Projeto? apagar(int i) =>
      trechos.length < 2 ? null : com(trechos: [...trechos.take(i), ...trechos.skip(i + 1)]);

  /// Puxa uma ponta do pedaço [i], até onde o vídeo dele deixar.
  Projeto esticar(int i, {double? ini, double? fim}) {
    final x = trechos[i];
    final a = (ini ?? x.ini).clamp(0.0, x.fim - min(minimo, x.dur));
    final b = (fim ?? x.fim).clamp(a + min(minimo, x.dur), max(x.fonte.duracao, x.fim));
    return com(trechos: [...trechos.take(i), Trecho(x.fonte, a, b.toDouble()), ...trechos.skip(i + 1)]);
  }

  Projeto mover(int de, int para) {
    final l = [...trechos];
    l.insert(para, l.removeAt(de));
    return com(trechos: l);
  }

  Projeto juntar(Fonte f) => com(trechos: [...trechos, Trecho(f, 0, f.duracao)]);

  /// Um projeto por arquivo, cada um com até [segundos] de vídeo pronto.
  List<Projeto> emPartes(double segundos) {
    final passo = segundos * velocidade;
    return [for (var a = 0.0; duracao - a >= minimo; a += passo) _entre(a, min(a + passo, duracao))];
  }

  // ---------------------------------------------------------------- imagem
  static double par(double v) => max(2, (v / 2).round() * 2);

  /// Tamanho do arquivo: [lado] e [maior] limitam o lado menor e o maior. Não inventa resolução
  /// que o vídeo não tem.
  Size saida([double lado = 1080, double maior = double.infinity]) {
    final f = trechos.first.fonte.tamanho;
    if (formato == Formato.original) {
      final k = min(1.0, min(lado / f.shortestSide, maior / f.longestSide));
      return Size(par(f.width * k), par(f.height * k));
    }
    final l = f.shortestSide < 1000 ? min(lado, 720.0) : lado;
    final r = formato.proporcao;
    return r >= 1 ? Size(par(l * r), l) : Size(l, par(l / r));
  }

  /// Onde o vídeo [f] cai numa tela [t]. Passa dela quando é para cortar as bordas.
  Rect encaixe(Fonte f, Size t) {
    final kx = t.width / f.tamanho.width, ky = t.height / f.tamanho.height;
    final cabe = inteiro || formato == Formato.original;
    final k = cabe ? min(kx, ky) : max(kx, ky);
    final w = f.tamanho.width * k, h = f.tamanho.height * k, a = cabe ? 0.0 : foco;
    return Rect.fromLTWH((t.width - w) * (1 + a) / 2, (t.height - h) * (1 + a) / 2, w, h);
  }

  /// Os pedaços têm todos o mesmo tamanho e enchem a tela: o Android monta num passo só.
  bool get enche {
    final f = trechos.first.fonte, s = saida(), r = encaixe(f, s);
    return r.width > s.width - 2 && r.height > s.height - 2 && trechos.every((t) => t.fonte.tamanho == f.tamanho);
  }

  // ---------------------------------------------------------------- guardar
  Map<String, dynamic> toJson() {
    final fontes = {for (final t in trechos) t.fonte.uri: t.fonte};
    return {
      'fontes': [for (final f in fontes.values) f.toJson()],
      'trechos': [for (final t in trechos) [t.fonte.uri, t.ini, t.fim]],
      'formato': formato.name,
      'inteiro': inteiro,
      'foco': foco,
      'velocidade': velocidade,
      'som': som,
      'titulo': titulo,
      'tituloEmbaixo': tituloEmbaixo,
    };
  }

  factory Projeto.fromJson(Map<String, dynamic> j) {
    final fontes = {
      for (final f in j['fontes'] as List) (f as Map<String, dynamic>)['uri'] as String: Fonte.fromJson(f),
    };
    return Projeto(
      [
        for (final t in (j['trechos'] as List).cast<List<dynamic>>())
          Trecho(fontes[t[0]]!, (t[1] as num).toDouble(), (t[2] as num).toDouble()),
      ],
      formato: Formato.values.byName(j['formato'] as String),
      inteiro: j['inteiro'] as bool,
      foco: (j['foco'] as num).toDouble(),
      velocidade: (j['velocidade'] as num).toDouble(),
      som: j['som'] as bool,
      titulo: j['titulo'] as String,
      tituloEmbaixo: j['tituloEmbaixo'] as bool,
    );
  }
}

/// 75.4 -> "1:15"; com [decimo], "1:15,4". Passou de uma hora, "1:02:05".
String relogio(double s, {bool decimo = false}) {
  final d = (s * 10).round();
  String dois(int n) => '$n'.padLeft(2, '0');
  final h = d ~/ 36000, m = d ~/ 600 % 60, seg = d ~/ 10 % 60;
  return '${h > 0 ? '$h:${dois(m)}' : m}:${dois(seg)}${decimo ? ',${d % 10}' : ''}';
}

/// O contrário: "1:15", "1:15,4", "75" ou "1:02:05" -> segundos. Não entendeu: null.
double? segundosDe(String texto) {
  final partes = texto.trim().replaceAll(',', '.').split(':');
  var s = 0.0;
  for (final p in partes) {
    final n = double.tryParse(p);
    if (n == null || n < 0) return null;
    s = s * 60 + n;
  }
  return s;
}
