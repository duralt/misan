import 'package:flutter/material.dart';

class Paleta {
  Paleta._();
  static const Color fondo = Color(0xFFF2F3F5);
  static const Color superficie = Color(0xFFFFFFFF);
  static const Color texto = Color(0xFF111418);
  static const Color secundario = Color(0xFF5B6470);
  static const Color separador = Color(0x1A111418);
  static const Color esmeralda = Color(0xFF0B6E4F);
  static const Color exitoFondo = Color(0xFFE3F2EC);
  static const Color avisoTexto = Color(0xFF8A4B00);
  static const Color avisoFondo = Color(0xFFFDF0D5);
  static const Color peligroTexto = Color(0xFFB42318);
  static const Color peligroFondo = Color(0xFFFDE7E5);
  static const Color neutroTexto = Color(0xFF3C434D);
  static const Color neutroFondo = Color(0xFFEEF0F3);
  static const Color pista = Color(0xFFE9EBEF);
  static const Color vidrio = Color(0x9EFFFFFF);
  static const Color vidrioBorde = Color(0xB2FFFFFF);
}

class Estilos {
  Estilos._();
  static const List<FontFeature> _tab = <FontFeature>[FontFeature.tabularFigures()];

  static const TextStyle cifras = TextStyle(fontFeatures: _tab);
  static const TextStyle titulo = TextStyle(
      fontSize: 34,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.68,
      height: 1.12,
      color: Paleta.texto,
      fontFeatures: _tab);
  static const TextStyle seccion = TextStyle(
      fontSize: 22, fontWeight: FontWeight.w600, color: Paleta.texto, fontFeatures: _tab);
  static const TextStyle encabezado = TextStyle(
      fontSize: 17, fontWeight: FontWeight.w600, color: Paleta.texto, fontFeatures: _tab);
  static const TextStyle texto = TextStyle(
      fontSize: 16, fontWeight: FontWeight.w400, color: Paleta.texto, fontFeatures: _tab);
  static const TextStyle secundario = TextStyle(
      fontSize: 14, fontWeight: FontWeight.w400, color: Paleta.secundario, fontFeatures: _tab);
  static const TextStyle leyenda = TextStyle(
      fontSize: 12, fontWeight: FontWeight.w500, color: Paleta.secundario, fontFeatures: _tab);
  static const TextStyle boton = TextStyle(
      fontSize: 16, fontWeight: FontWeight.w600, color: Paleta.texto, fontFeatures: _tab);
}

ThemeData construirTema() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: Paleta.fondo,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Paleta.esmeralda,
      brightness: Brightness.light,
    ).copyWith(primary: Paleta.esmeralda, surface: Paleta.superficie),
  );
}

void volver(BuildContext context, String destino) {
  final NavigatorState nav = Navigator.of(context);
  if (nav.canPop()) {
    nav.pop();
  } else {
    nav.pushReplacementNamed(destino);
  }
}

void avisar(BuildContext context, String texto) {
  final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(texto, style: const TextStyle(fontSize: 14, color: Colors.white)),
    behavior: SnackBarBehavior.floating,
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 120),
    backgroundColor: Paleta.texto,
    duration: const Duration(seconds: 2),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  ));
}
