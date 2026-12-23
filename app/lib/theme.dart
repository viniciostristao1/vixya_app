import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Cores do app: verde-mata, creme e um destaque só, o pêssego. É o layout "Meus apps no
/// centro", escolhido pelo dono em 2026-12-23. Cor nova entra aqui.
abstract final class Cores {
  static const fundo = Color(0xFF163A31);
  static const fundoEscuro = Color(0xFF12302A);
  static const cartao = Color(0xFF1E483D);
  static const linha = Color(0xFF356154);
  static const creme = Color(0xFFF6EFE0); // texto no escuro e papel para escrever
  static const suave = Color(0xFFB3C8BF);
  static const destaque = Color(0xFFFFB48A);
  static const preto = Color(0xFF1C1A15); // texto no claro e botão dentro de cartão
  static const erro = Color(0xFFFFA594);
}

/// "#RRGGBB" do perfil -> cor da marca; vazio ou inválido -> amarelo, o padrão das marcações.
Color corDaMarca(String hex) {
  final h = hex.replaceAll('#', '');
  final v = h.length == 6 ? int.tryParse('FF$h', radix: 16) : null;
  return Color(v ?? 0xFFFACC15);
}

/// A cor da marca clareada: fundo de cartão onde o texto escuro sempre se lê.
Color fundoDaMarca(String hex) {
  final c = HSLColor.fromColor(corDaMarca(hex));
  return c.withSaturation((c.saturation * .76).clamp(0.0, .8)).withLightness(.79).toColor();
}

TextStyle titulo(double tamanho, {Color cor = Cores.creme}) => TextStyle(
    fontFamily: 'Fraunces', fontWeight: FontWeight.w600, fontSize: tamanho, height: 1.08, color: cor);

ThemeData temaVixya() {
  const esquema = ColorScheme.dark(
    primary: Cores.destaque,
    onPrimary: Cores.preto,
    secondary: Cores.destaque,
    onSecondary: Cores.preto,
    surface: Cores.fundo,
    onSurface: Cores.creme,
    onSurfaceVariant: Cores.suave,
    outline: Cores.linha,
    error: Cores.erro,
    onError: Cores.preto,
  );
  OutlineInputBorder borda([Color? c]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: c == null ? BorderSide.none : BorderSide(color: c, width: 2));
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    fontFamily: 'Figtree',
    scaffoldBackgroundColor: Cores.fundo,
    // sem isto o Material 3 clareia a barra ao rolar, e o fundo escuro "pisca"
    appBarTheme: AppBarTheme(
      backgroundColor: Cores.fundo,
      foregroundColor: Cores.creme,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      titleTextStyle: titulo(23),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Cores.cartao,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      height: 68,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          size: 27, color: s.contains(WidgetState.selected) ? Cores.destaque : Cores.suave)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected) ? Cores.destaque : Cores.suave)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Cores.cartao,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      hintStyle: const TextStyle(color: Cores.suave),
      labelStyle: const TextStyle(color: Cores.suave),
      border: borda(),
      enabledBorder: borda(),
      focusedBorder: borda(Cores.destaque),
    ),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
            foregroundColor: Cores.destaque,
            textStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 15.5, fontWeight: FontWeight.w600))),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Cores.preto : Cores.suave),
      trackColor:
          WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Cores.destaque : Cores.fundoEscuro),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Cores.cartao,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: Cores.linha,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Cores.cartao,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: titulo(22),
      contentTextStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 16, height: 1.4, color: Cores.creme),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Cores.creme,
      contentTextStyle:
          TextStyle(fontFamily: 'Figtree', fontSize: 15.5, fontWeight: FontWeight.w600, color: Cores.preto),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: Cores.destaque, linearTrackColor: Cores.fundoEscuro, circularTrackColor: Colors.transparent),
  );
}
