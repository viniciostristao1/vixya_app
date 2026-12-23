import 'package:flutter/material.dart';

import 'celular.dart';
import 'config.dart';
import 'i18n.dart';
import 'screens/shell.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Config.load();
  await langCtrl.load();
  await Store.load();
  await Celular.ligar();
  runApp(const VixyaApp());
  Config.refreshFromRemote(); // em segundo plano: não segura a abertura
}

class VixyaApp extends StatelessWidget {
  const VixyaApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: langCtrl.current,
        // a chave refaz as telas ao trocar de idioma: os textos são lidos na montagem
        builder: (context, lingua, _) => MaterialApp(
          title: 'Vixya',
          debugShowCheckedModeBanner: false,
          theme: temaVixya(),
          home: Shell(key: ValueKey(lingua)),
        ),
      );
}
