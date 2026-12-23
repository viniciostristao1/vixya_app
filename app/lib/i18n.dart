import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguage {
  pt('pt', 'Português'),
  es('es', 'Español'),
  en('en', 'English');

  final String code;
  final String label;
  const AppLanguage(this.code, this.label);

  static AppLanguage fromCode(String c) => values.firstWhere((l) => l.code == c, orElse: () => pt);
}

class LangController {
  static const _k = 'vixya_lang';
  final ValueNotifier<AppLanguage> current = ValueNotifier(AppLanguage.pt);

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    current.value = AppLanguage.fromCode(p.getString(_k) ?? 'pt');
  }

  Future<void> set(AppLanguage l) async {
    current.value = l;
    final p = await SharedPreferences.getInstance();
    await p.setString(_k, l.code);
  }
}

final langCtrl = LangController();

/// Todos os textos da tela: (português, espanhol, inglês). O formato obriga a escrever os três.
const Map<String, (String, String, String)> kTextos = {
  // abas e início
  'abaApps': ('Apps', 'Apps', 'Apps'),
  'abaCortar': ('Cortar', 'Cortar', 'Cut'),
  'abaVideos': ('Vídeos', 'Videos', 'Videos'),
  'abaAjustes': ('Ajustes', 'Ajustes', 'Settings'),
  'qualHoje': ('Qual deles hoje?', '¿Cuál de ellos hoy?', 'Which one today?'),
  'comecePeloApp': ('Comece pelo seu app', 'Empieza por tu app', 'Start with your app'),
  'comecePeloAppTexto': (
    'Conte uma vez o que ele faz. Depois é só mandar a gravação da tela, e o vídeo já sai com o jeito dele.',
    'Cuenta una vez qué hace. Después solo envías la grabación de la pantalla y el video sale con su estilo.',
    'Tell us once what it does. Then just send the screen recording and the video comes out in its style.',
  ),
  'vejaPrevia': ('Sua prévia está pronta', 'Tu vista previa está lista', 'Your preview is ready'),
  'faltaRoteiro': ('Falta pedir o roteiro', 'Falta pedir el guion', 'Time to ask for the script'),
  'cadastrarApp': ('Cadastrar um app', 'Registrar una app', 'Add an app'),
  'cadastrarOutro': ('Cadastrar outro app', 'Registrar otra app', 'Add another app'),
  'semApp': ('Fazer um vídeo sem app', 'Hacer un video sin app', 'Make a video without an app'),
  'novoVideo': ('Novo vídeo', 'Nuevo video', 'New video'),
  'nenhumVideo': ('Nenhum vídeo ainda', 'Ningún video todavía', 'No videos yet'),
  'umVideo': ('1 vídeo', '1 video', '1 video'),
  'nVideos': ('{n} vídeos', '{n} videos', '{n} videos'),
  'umaPrevia': ('prévia pronta', 'vista previa lista', 'preview ready'),
  'faltaRoteiroCurto': ('falta o roteiro', 'falta el guion', 'needs a script'),
  // página do app
  'videosDoApp': ('Vídeos deste app', 'Videos de esta app', "This app's videos"),
  'semVideosTexto': (
    'O primeiro aparece aqui.',
    'El primero aparece aquí.',
    'The first one shows up here.',
  ),
  'oQueSabe': ('O que o Vixya sabe', 'Lo que Vixya sabe', 'What Vixya knows'),
  'xDe5': ('{n} de 5', '{n} de 5', '{n} of 5'),
  'sabeTudo': (
    'Sabe tudo o que precisa.',
    'Sabe todo lo que necesita.',
    'It knows everything it needs.',
  ),
  'faltaDizer': ('Falta dizer: {o}', 'Falta decir: {o}', 'Still missing: {o}'),
  'campoServe': ('para que serve', 'para qué sirve', 'what it is for'),
  'campoFaz': ('o que ele faz', 'qué hace', 'what it does'),
  'campoQuem': ('para quem é', 'para quién es', 'who it is for'),
  'campoDiferente': ('o que ele tem de diferente', 'qué tiene de diferente', 'what makes it different'),
  'campoFrase': ('a frase final', 'la frase final', 'the closing line'),
  // cadastro
  'novoApp': ('Novo app', 'Nueva app', 'New app'),
  'editarApp': ('Sobre o app', 'Sobre la app', 'About the app'),
  'pNome': ('Nome do app', 'Nombre de la app', 'App name'),
  'pServe': ('Para que ele serve?', '¿Para qué sirve?', 'What is it for?'),
  'pServeDica': (
    'Lista de compras com o menor preço',
    'Lista de compras con el menor precio',
    'Shopping list with the lowest price',
  ),
  'pFaz': ('O que ele faz? Separe por vírgula', '¿Qué hace? Separa con comas', 'What does it do? Use commas'),
  'pFazDica': (
    'comparar preços, dividir a lista, avisar promoção',
    'comparar precios, compartir la lista, avisar ofertas',
    'compare prices, share the list, alert on deals',
  ),
  'pQuem': ('Para quem é?', '¿Para quién es?', 'Who is it for?'),
  'pQuemDica': ('Quem faz a compra da casa', 'Quien hace la compra de casa', 'Whoever does the shopping'),
  'pDiferente': ('O que ele tem de diferente?', '¿Qué tiene de diferente?', 'What makes it different?'),
  'pDiferenteDica': (
    'Funciona sem internet e sem anúncio',
    'Funciona sin internet y sin anuncios',
    'Works offline, no ads',
  ),
  'pFrase': ('Frase final do vídeo', 'Frase final del video', 'Closing line of the video'),
  'pFraseDica': ('Baixe grátis', 'Descárgala gratis', 'Download it for free'),
  'pCor': ('Cor da marca', 'Color de la marca', 'Brand color'),
  'pCorTexto': (
    'Pinta o cartão e as setas do vídeo.',
    'Pinta la tarjeta y las flechas del video.',
    'Used on the card and on the video arrows.',
  ),
  'trocarIcone': ('Trocar ícone', 'Cambiar ícono', 'Change icon'),
  'salvar': ('Salvar', 'Guardar', 'Save'),
  'salvo': ('Salvo', 'Guardado', 'Saved'),
  'faltaNome': ('Escreva o nome e para que ele serve.', 'Escribe el nombre y para qué sirve.', 'Fill in the name and what it is for.'),
  'apagarApp': ('Apagar este app', 'Borrar esta app', 'Delete this app'),
  'apagarAppPergunta': (
    'Apagar {n} do Vixya? Os vídeos dele continuam na aba Vídeos.',
    '¿Borrar {n} de Vixya? Sus videos siguen en la pestaña Videos.',
    'Delete {n} from Vixya? Its videos stay in the Videos tab.',
  ),
  // novo vídeo
  'oQueMostrar': ('O que vamos mostrar?', '¿Qué vamos a mostrar?', 'What are we showing?'),
  'oQueMostrarDica': (
    'Escreva com suas palavras, ou deixe vazio e o Claude decide.',
    'Escribe con tus palabras, o déjalo vacío y Claude decide.',
    'Write it your way, or leave it empty and Claude decides.',
  ),
  'ideias': ('Ideias para este app', 'Ideas para esta app', 'Ideas for this app'),
  'midia': ('Gravação e prints', 'Grabación y capturas', 'Recording and screenshots'),
  'midiaDica': (
    'Grave a tela usando o app, de 10 a 40 segundos.',
    'Graba la pantalla usando la app, de 10 a 40 segundos.',
    'Record the screen while using the app, 10 to 40 seconds.',
  ),
  'aparar': ('Aparar a gravação', 'Recortar la grabación', 'Trim the recording'),
  'gravacao': ('Gravação', 'Grabación', 'Recording'),
  'prints': ('Prints', 'Capturas', 'Screenshots'),
  'mudar': ('Mudar', 'Cambiar', 'Change'),
  'fazerVideo': ('Fazer meu vídeo', 'Hacer mi video', 'Make my video'),
  'faltaMidia': (
    'Escolha a gravação da tela ou pelo menos um print.',
    'Elige la grabación de la pantalla o al menos una captura.',
    'Pick a screen recording or at least one screenshot.',
  ),
  'preparando': ('Preparando {n}%', 'Preparando {n}%', 'Getting ready {n}%'),
  'enviando': ('Enviando {n}%', 'Enviando {n}%', 'Sending {n}%'),
  'quaseLa': ('Quase lá...', 'Casi listo...', 'Almost there...'),
  'naoFeche': (
    'Espere terminar de enviar.',
    'Espera a que termine de enviarse.',
    'Wait until it finishes sending.',
  ),
  // jeito do vídeo
  'jeito': ('Jeito do vídeo', 'Estilo del video', 'Video style'),
  'pronto': ('Pronto', 'Listo', 'Done'),
  'voz': ('Voz', 'Voz', 'Voice'),
  'vozNenhuma': ('Sem voz', 'Sin voz', 'No voice'),
  'vozIA': ('Voz da IA', 'Voz de la IA', 'AI voice'),
  'vozMinha': ('Minha voz', 'Mi voz', 'My voice'),
  'gravarVoz': ('Gravar minha voz', 'Grabar mi voz', 'Record my voice'),
  'gravarDeNovo': ('Gravar de novo', 'Grabar de nuevo', 'Record again'),
  'pararGravacao': ('Parar ({n} s)', 'Detener ({n} s)', 'Stop ({n} s)'),
  'semMicrofone': (
    'Libere o microfone nas permissões do app.',
    'Permite el micrófono en los permisos de la app.',
    'Allow the microphone in the app permissions.',
  ),
  'musica': ('Música', 'Música', 'Music'),
  'musicaAuto': ('Automática', 'Automática', 'Automatic'),
  'musicaAnimada': ('Animada', 'Animada', 'Upbeat'),
  'musicaCalma': ('Calma', 'Tranquila', 'Calm'),
  'musicaEpica': ('Épica', 'Épica', 'Epic'),
  'musicaLeve': ('Leve', 'Ligera', 'Light'),
  'musicaNenhuma': ('Sem música', 'Sin música', 'No music'),
  'formato': ('Formato', 'Formato', 'Format'),
  'emPe': ('Em pé', 'Vertical', 'Vertical'),
  'quadrado': ('Quadrado', 'Cuadrado', 'Square'),
  'deitado': ('Deitado', 'Horizontal', 'Horizontal'),
  'efeitos': ('Efeitos e animações', 'Efectos y animaciones', 'Effects and animations'),
  'efeitosTexto': (
    'Desligado, o vídeo sai mais limpo.',
    'Apagado, el video sale más limpio.',
    'When off, the video looks cleaner.',
  ),
  'maisOpcoes': ('Mais opções', 'Más opciones', 'More options'),
  'estilo': ('Estilo', 'Estilo', 'Style'),
  'estiloAuto': ('Automático', 'Automático', 'Automatic'),
  'estiloDinamico': ('Dinâmico', 'Dinámico', 'Dynamic'),
  'estiloMinimalista': ('Minimalista', 'Minimalista', 'Minimalist'),
  'estiloTutorial': ('Passo a passo', 'Paso a paso', 'Step by step'),
  'estiloViral': ('Viral', 'Viral', 'Viral'),
  'estiloOferta': ('Promoção', 'Oferta', 'Sale'),
  'velocidade': ('Velocidade', 'Velocidad', 'Speed'),
  'lenta': ('Lenta', 'Lenta', 'Slow'),
  'normal': ('Normal', 'Normal', 'Normal'),
  'rapida': ('Rápida', 'Rápida', 'Fast'),
  'legendaEm': ('Textos do vídeo em', 'Textos del video en', 'Video text in'),
  'resumoSemVoz': ('sem voz', 'sin voz', 'no voice'),
  'resumoSemMusica': ('sem música', 'sin música', 'no music'),
  'resumoMusica': ('música {m}', 'música {m}', '{m} music'),
  // o vídeo
  'recebiTudo': ('Recebi tudo!', '¡Lo recibí todo!', 'Got everything!'),
  'recebiTudoTexto': (
    'Agora falta o roteiro, que o Claude escreve olhando as suas telas.',
    'Ahora falta el guion, que Claude escribe mirando tus pantallas.',
    'Now it needs a script, which Claude writes by looking at your screens.',
  ),
  'passoEnviado': ('Arquivos guardados', 'Archivos guardados', 'Files saved'),
  'passoEnviadoTexto': (
    'Ficam no servidor por 7 dias.',
    'Quedan en el servidor por 7 días.',
    'They stay on the server for 7 days.',
  ),
  'passoRoteiro': ('Peça o roteiro ao Claude', 'Pide el guion a Claude', 'Ask Claude for the script'),
  'passoRoteiroTexto': ('Cole esta frase no chat:', 'Pega esta frase en el chat:', 'Paste this line in the chat:'),
  'passoPrevia': ('A prévia aparece aqui', 'La vista previa aparece aquí', 'The preview shows up here'),
  'passoPreviaTexto': (
    'Um minuto depois do roteiro.',
    'Un minuto después del guion.',
    'A minute after the script.',
  ),
  'pedidoRoteiro': ('Faz o vídeo do Vixya: {n} ({id})', 'Haz el video de Vixya: {n} ({id})', 'Make the Vixya video: {n} ({id})'),
  'copiarPedido': ('Copiar o pedido', 'Copiar el pedido', 'Copy the request'),
  'copiado': (
    'Copiado. Agora cole na conversa com o Claude.',
    'Copiado. Ahora pégalo en el chat con Claude.',
    'Copied. Now paste it in your Claude chat.',
  ),
  'naFila': ('Na fila', 'En la cola', 'In line'),
  'naFilaPosicao': (
    'É o número {pos}. O servidor faz um por vez.',
    'Es el número {pos}. El servidor hace uno a la vez.',
    'Number {pos} in line. The server makes one at a time.',
  ),
  'esperandoServidor': (
    'O servidor está em horário reservado. Começa sozinho daqui a pouco.',
    'El servidor está en horario reservado. Empieza solo en un momento.',
    'The server is in a reserved time slot. It starts by itself soon.',
  ),
  'olhandoTelas': ('Olhando as telas', 'Mirando las pantallas', 'Looking at the screens'),
  'montando': ('Montando o vídeo', 'Montando el video', 'Putting the video together'),
  'podeFechar': (
    'Pode fechar o app. O vídeo fica pronto do mesmo jeito.',
    'Puedes cerrar la app. El video queda listo igual.',
    'You can close the app. The video gets done anyway.',
  ),
  'ficouAssim': ('Ficou assim', 'Quedó así', 'Here it is'),
  'segundos': ('{n} segundos', '{n} segundos', '{n} seconds'),
  'gostei': ('Gostei, finalizar', 'Me gusta, finalizar', 'Looks good, finish it'),
  'pedirMudanca': ('Pedir mudança', 'Pedir un cambio', 'Ask for a change'),
  'pedirMudancaDica': (
    'Ex.: o texto maior e a música mais calma',
    'Ej.: el texto más grande y la música más tranquila',
    'E.g. bigger text and calmer music',
  ),
  'pedirMudancaTexto': (
    'Escreva o que mudar. O Claude refaz, e a nova prévia aparece aqui.',
    'Escribe qué cambiar. Claude lo rehace y la nueva vista previa aparece aquí.',
    'Write what to change. Claude redoes it and the new preview shows up here.',
  ),
  'pedidoMudanca': ('Muda o vídeo do Vixya ({id}): {o}', 'Cambia el video de Vixya ({id}): {o}', 'Change the Vixya video ({id}): {o}'),
  'videoPronto': ('Vídeo pronto', 'Video listo', 'Video ready'),
  'salvarGaleria': ('Salvar na galeria', 'Guardar en la galería', 'Save to gallery'),
  'salvoGaleria': ('Salvo na galeria', 'Guardado en la galería', 'Saved to gallery'),
  'galeriaFalhou': ('Não consegui salvar na galeria', 'No pude guardar en la galería', "Couldn't save to gallery"),
  'compartilhar': ('Compartilhar', 'Compartir', 'Share'),
  'naoDeuCerto': ('Não deu certo', 'No funcionó', "That didn't work"),
  'tentarDeNovo': ('Tentar de novo', 'Intentar de nuevo', 'Try again'),
  'venceu': (
    'Os arquivos deste vídeo já saíram do servidor.',
    'Los archivos de este video ya salieron del servidor.',
    "This video's files are no longer on the server.",
  ),
  'apagarVideo': ('Apagar vídeo', 'Borrar video', 'Delete video'),
  'apagarVideoPergunta': (
    'Apagar este vídeo do app e do servidor? O que já está na galeria fica.',
    '¿Borrar este video de la app y del servidor? Lo que ya está en la galería se queda.',
    'Delete this video from the app and the server? Anything already in your gallery stays.',
  ),
  'apagar': ('Apagar', 'Borrar', 'Delete'),
  'cancelar': ('Cancelar', 'Cancelar', 'Cancel'),
  'videoAvulso': ('Vídeo avulso', 'Video suelto', 'Standalone video'),
  // estados curtos, nas listas
  'eRoteiro': ('Falta o roteiro', 'Falta el guion', 'Needs a script'),
  'eMontando': ('Fazendo', 'En proceso', 'In progress'),
  'ePrevia': ('Prévia pronta', 'Vista previa lista', 'Preview ready'),
  'ePronto': ('Pronto', 'Listo', 'Ready'),
  'eFalhou': ('Não deu certo', 'No funcionó', "Didn't work"),
  // aba vídeos
  'meusVideos': ('Meus vídeos', 'Mis videos', 'My videos'),
  'todos': ('Todos', 'Todos', 'All'),
  'videosVazio': (
    'Os vídeos que você fizer ficam guardados aqui.',
    'Los videos que hagas quedan guardados aquí.',
    'The videos you make are kept here.',
  ),
  // cortar qualquer vídeo
  'cortarTitulo': ('Cortar um vídeo', 'Cortar un video', 'Cut a video'),
  'cortarTexto': (
    'Qualquer um que esteja no celular: gravado, recebido ou baixado da internet. Nada é enviado, tudo acontece no aparelho.',
    'Cualquiera que esté en el celular: grabado, recibido o descargado de internet. No se envía nada, todo pasa en el teléfono.',
    'Anything on your phone: recorded, received or downloaded. Nothing is uploaded, it all happens on the device.',
  ),
  'escolherVideo': ('Escolher vídeo', 'Elegir video', 'Choose a video'),
  'procurarPastas': ('Procurar nas pastas', 'Buscar en las carpetas', 'Browse folders'),
  'continuarCorte': ('Continuar de onde parei', 'Seguir donde lo dejé', 'Pick up where I left off'),
  'daParaFazer': ('O que dá para fazer', 'Qué se puede hacer', 'What you can do'),
  'faz1': ('Tirar o começo, o fim ou um pedaço do meio', 'Quitar el comienzo, el final o un trozo del medio', 'Remove the start, the end or a piece in the middle'),
  'faz2': ('Juntar vários vídeos num só', 'Unir varios videos en uno', 'Join several videos into one'),
  'faz3': ('Deixar em pé para Shorts, Reels e Status', 'Ponerlo vertical para Shorts, Reels y Estados', 'Make it vertical for Shorts, Reels and Status'),
  'faz4': ('Dividir em partes de 30, 60 ou 90 segundos', 'Dividirlo en partes de 30, 60 o 90 segundos', 'Split it into 30, 60 or 90 second parts'),
  'atalhoCompartilhar': (
    'Atalho: na galeria, toque em Compartilhar e escolha o Vixya.',
    'Atajo: en la galería, toca Compartir y elige Vixya.',
    'Shortcut: in your gallery, tap Share and pick Vixya.',
  ),
  'fazerCom1': ('O que fazer com ele?', '¿Qué hago con él?', 'What should I do with it?'),
  'fazerComN': ('O que fazer com eles?', '¿Qué hago con ellos?', 'What should I do with them?'),
  'videoDoApp': ('Vídeo do {n}', 'Video de {n}', '{n} video'),
  'naoAbre': ('Este vídeo não abre neste celular.', 'Este video no se abre en este teléfono.', "This video won't open on this phone."),
  'comecaAqui': ('Começa aqui', 'Empieza aquí', 'Start here'),
  'terminaAqui': ('Termina aqui', 'Termina aquí', 'End here'),
  'dividir': ('Dividir', 'Dividir', 'Split'),
  'apagarPedaco': ('Apagar pedaço', 'Borrar trozo', 'Delete piece'),
  'desfazer': ('Desfazer', 'Deshacer', 'Undo'),
  'dicaFita': ('Arraste a fita até o ponto. Dois dedos aproximam.', 'Arrastra la cinta hasta el punto. Dos dedos acercan.', 'Drag the strip to the spot. Pinch to zoom.'),
  'dicaPedaco': ('Pedaço {i} de {n}, com {t}. Apagar tira só ele.', 'Trozo {i} de {n}, de {t}. Borrar quita solo ese.', 'Piece {i} of {n}, {t}. Delete removes only this one.'),
  'dicaPonta': ('Este pedaço fica com {t}', 'Este trozo queda en {t}', 'This piece is now {t}'),
  'dicaEnquadrar': ('Arraste o vídeo para escolher o que aparece.', 'Arrastra el video para elegir qué se ve.', 'Drag the video to choose what shows.'),
  'leveAgulha': ('Arraste a fita até o ponto e toque de novo.', 'Arrastra la cinta hasta el punto y toca de nuevo.', 'Drag the strip to the spot and tap again.'),
  'dividaAntes': (
    'Divida antes e depois do que quer tirar. Aí ele vira um pedaço.',
    'Divide antes y después de lo que quieres quitar. Así queda como un trozo.',
    'Split before and after the part to remove. Then it becomes a piece.',
  ),
  'irPara': ('Ir para o minuto', 'Ir al minuto', 'Go to time'),
  'ir': ('Ir', 'Ir', 'Go'),
  'comSom': ('Com som', 'Con sonido', 'Sound on'),
  'semSom': ('Sem som', 'Sin sonido', 'Muted'),
  'original': ('Original', 'Original', 'Original'),
  'comoEncaixa': ('Para caber', 'Para que quepa', 'To make it fit'),
  'cortarBordas': ('Cortar as bordas', 'Cortar los bordes', 'Crop the edges'),
  'mostrarInteiro': ('Mostrar inteiro', 'Mostrarlo completo', 'Show it all'),
  'tituloVideo': ('Título', 'Título', 'Title'),
  'tituloDica': ('O que aparece escrito no vídeo', 'Lo que aparece escrito en el video', 'Text shown on the video'),
  'emCima': ('Em cima', 'Arriba', 'Top'),
  'embaixo': ('Embaixo', 'Abajo', 'Bottom'),
  'juntarVideo': ('Juntar vídeo', 'Unir video', 'Add video'),
  'ordem': ('Ordem', 'Orden', 'Order'),
  'ordemTexto': ('Segure e arraste para mudar a ordem.', 'Mantén y arrastra para cambiar el orden.', 'Hold and drag to change the order.'),
  'tirarFoto': ('Tirar foto', 'Sacar foto', 'Save a photo'),
  'fotoSalva': ('Foto salva na galeria', 'Foto guardada en la galería', 'Photo saved to gallery'),
  'salvarCorte': ('Salvar o corte', 'Guardar el corte', 'Save the cut'),
  'quantosArquivos': ('Em quantos vídeos', 'En cuántos videos', 'How many videos'),
  'umSo': ('Um só', 'Uno solo', 'Just one'),
  'partesDe': ('Partes de {n} s', 'Partes de {n} s', '{n} s parts'),
  'daNVideos': ('Dá {n} vídeos, em ordem.', 'Son {n} videos, en orden.', 'Makes {n} videos, in order.'),
  'qualidade': ('Qualidade', 'Calidad', 'Quality'),
  'qualidadeBoa': ('Boa', 'Buena', 'Good'),
  'qualidadeLeve': ('Leve, para WhatsApp', 'Ligera, para WhatsApp', 'Light, for WhatsApp'),
  'salvando': ('Salvando {n}%', 'Guardando {n}%', 'Saving {n}%'),
  'deixeAberto': ('Deixe o app aberto até terminar.', 'Deja la app abierta hasta que termine.', 'Keep the app open until it finishes.'),
  'corteFalhou': (
    'Não consegui salvar. Veja se há espaço no celular e tente de novo.',
    'No pude guardar. Revisa si hay espacio en el teléfono e inténtalo de nuevo.',
    "Couldn't save. Check your phone's free space and try again.",
  ),
  'salvoAlbum': ('Está na galeria, no álbum Vixya.', 'Está en la galería, en el álbum Vixya.', "It's in your gallery, in the Vixya album."),
  // cenas do vídeo montado
  'editarCenas': ('Editar cenas', 'Editar escenas', 'Edit scenes'),
  'editarCenasTexto': (
    'Toque numa cena para mudar. Segure e arraste para trocar a ordem.',
    'Toca una escena para cambiarla. Mantén y arrastra para cambiar el orden.',
    'Tap a scene to change it. Hold and drag to reorder.',
  ),
  'cenaN': ('Cena {n}', 'Escena {n}', 'Scene {n}'),
  'cenaComeca': ('A cena começa onde está a agulha.', 'La escena empieza donde está la aguja.', 'The scene starts at the needle.'),
  'dura': ('Dura', 'Dura', 'Lasts'),
  'segundosCurto': ('{n} s', '{n} s', '{n} s'),
  'naTela': ('Escrito na tela', 'Escrito en pantalla', 'On-screen text'),
  'nadaEscrito': ('Nada escrito nesta cena', 'Nada escrito en esta escena', 'Nothing written in this scene'),
  'falado': ('Falado', 'Hablado', 'Spoken'),
  'nadaFalado': ('Nada falado nesta cena', 'Nada hablado en esta escena', 'Nothing spoken in this scene'),
  'narracao': ('Falado, do começo ao fim', 'Hablado, de principio a fin', 'Spoken, start to finish'),
  'destaques': ('Destaques na imagem', 'Destacados en la imagen', 'Highlights on the picture'),
  'arrow': ('Seta', 'Flecha', 'Arrow'),
  'circle': ('Círculo', 'Círculo', 'Circle'),
  'highlight': ('Realce', 'Realce', 'Highlight'),
  'zoom': ('Zoom', 'Zoom', 'Zoom'),
  'pan': ('Movimento', 'Movimiento', 'Pan'),
  'semMidia': (
    'Os arquivos deste vídeo não estão neste celular. Ainda dá para mudar a ordem, o tempo e os textos.',
    'Los archivos de este video no están en este teléfono. Aún puedes cambiar el orden, el tiempo y los textos.',
    "This video's files aren't on this phone. You can still change the order, timing and text.",
  ),
  'novaCena': ('Nova cena', 'Nueva escena', 'New scene'),
  'deQualArquivo': ('De qual arquivo?', '¿De qué archivo?', 'From which file?'),
  'apagarCena': ('Apagar cena', 'Borrar escena', 'Delete scene'),
  'refazerPrevia': ('Refazer a prévia', 'Rehacer la vista previa', 'Redo the preview'),
  'nadaMudou': ('Nada mudou ainda. Toque numa cena.', 'Nada cambió todavía. Toca una escena.', 'Nothing changed yet. Tap a scene.'),
  'passouDoTempo': (
    'O vídeo passa de 60 segundos. Encurte ou apague uma cena.',
    'El video pasa de 60 segundos. Acorta o borra una escena.',
    'The video is over 60 seconds. Shorten or delete a scene.',
  ),
  // ajustes
  'idioma': ('Idioma', 'Idioma', 'Language'),
  'comoFunciona': ('Como funciona', 'Cómo funciona', 'How it works'),
  'como1': ('Mande a gravação da tela e os prints.', 'Envía la grabación de la pantalla y las capturas.', 'Send the screen recording and screenshots.'),
  'como2': ('Peça o roteiro ao Claude, colando a frase que o app copia.', 'Pide el guion a Claude pegando la frase que copia la app.', 'Ask Claude for the script by pasting the line the app copies.'),
  'como3': ('Veja a prévia, peça mudanças e finalize.', 'Mira la vista previa, pide cambios y finaliza.', 'Watch the preview, ask for changes and finish.'),
  'servidor': ('Servidor', 'Servidor', 'Server'),
  'conectado': ('Funcionando', 'Funcionando', 'Working'),
  'verificando': ('Verificando...', 'Comprobando...', 'Checking...'),
  'semConexao': (
    'Sem conexão com o servidor. Confira a internet e tente de novo.',
    'Sin conexión con el servidor. Revisa internet e inténtalo de nuevo.',
    'No connection to the server. Check your internet and try again.',
  ),
  'avancado': ('Avançado', 'Avanzado', 'Advanced'),
  'endereco': ('Endereço do servidor', 'Dirección del servidor', 'Server address'),
  'codigoAcesso': ('Código de acesso', 'Código de acceso', 'Access code'),
  'voltarPadrao': ('Voltar ao padrão', 'Volver al valor original', 'Reset to default'),
  'versao': ('Versão {v}', 'Versión {v}', 'Version {v}'),
};

String tr(String key, [Map<String, String> params = const {}]) {
  final t = kTextos[key];
  assert(t != null, 'texto que não existe: $key');
  if (t == null) return key;
  var s = switch (langCtrl.current.value) {
    AppLanguage.pt => t.$1,
    AppLanguage.es => t.$2,
    AppLanguage.en => t.$3,
  };
  params.forEach((k, v) => s = s.replaceAll('{$k}', v));
  return s;
}
