import 'dart:async';

import 'package:flutter/material.dart';

class Paleta {
  Paleta._();
  static const Color papel = Color(0xFFF2F4F3);
  static const Color papelAlto = Color(0xFFFBFCFC);
  static const Color blanco = Color(0xFFFFFFFF);
  static const Color papelMedio = Color(0xFFEBEFEE);
  static const Color papelMedioAlto = Color(0xFFE3E8E7);
  static const Color papelMasAlto = Color(0xFFDCE2E1);
  static const Color tinta = Color(0xFF142127);
  static const Color tintaSuave = Color(0xFF535F63);
  static const Color raya = Color(0xFFD5DBDA);
  static const Color contorno = Color(0xFF788185);
  static const Color larimar = Color(0xFF17506B);
  static const Color larimarBanda = Color(0xFF245E7A);
  static const Color sobreLarimar = Color(0xFFCFE3EC);
  static const Color larimarClaro = Color(0xFFD7E6EE);
  static const Color larimarClaroTexto = Color(0xFF0E3447);
  static const Color coral = Color(0xFFB5502D);
  static const Color coralFondo = Color(0xFFF8DED2);
  static const Color coralTexto = Color(0xFF8A3A1E);
  static const Color atrasado = Color(0xFFA4243B);
  static const Color atrasadoFondo = Color(0xFFFADCE0);
  static const Color pendiente = Color(0xFF7A5300);
  static const Color pendienteFondo = Color(0xFFF2E6C9);
  static const Color porConfirmar = Color(0xFFC99A2E);

  // Marca de MiSan (el dibujo del ícono de la app). Son constantes aparte para
  // poder cambiar la paleta de la marca sin tocar el resto.
  static const Color marcaFondo = Color(0xFF17506B);
  static const Color marcaBorde = Color(0x80CFE3EC);
  static const Color marcaAsiento = Color(0xFFFFFFFF);
  static const Color marcaContorno = Color(0xFFCFE3EC);
  static const Color marcaAcento = Color(0xFFD97757);

  // «Larimar y barro»: el barro es la acción; el larimar, lo secundario.
  static const Color barro = Color(0xFFB5502D);
  static const Color naranja = Color(0xFFD97757); // solo decoración, nunca texto
  static const Color bandaInicio = Color(0xFF123F55);
  static const Color bandaFin = Color(0xFF1D6585);
}

const String familiaLetra = 'IBMPlexSans';

/// Lema de MiSan, en un solo lugar (splash y bienvenida). Provisional: puede cambiar.
const String lemaMiSan = 'Cuentas claras, san tranquilo.';

/// Fuente de títulos: Fraunces (500 y 600). Las cifras nunca la usan.
const String familiaTitulo = 'Fraunces';

/// Estilo de título en Fraunces; el color por defecto es la tinta.
TextStyle estiloTitulo(double tam, {FontWeight peso = FontWeight.w600, double? altura, Color? color}) {
  return TextStyle(
    fontFamily: familiaTitulo,
    fontSize: tam,
    fontWeight: peso,
    height: altura,
    color: color ?? Paleta.tinta,
  );
}

TextStyle _estilo(double tam, FontWeight peso, {double? espaciado, double? altura}) {
  return TextStyle(
    fontFamily: familiaLetra,
    fontSize: tam,
    fontWeight: peso,
    letterSpacing: espaciado,
    height: altura,
    color: Paleta.tinta,
  );
}

ThemeData construirTema() {
  const ColorScheme esquema = ColorScheme(
    brightness: Brightness.light,
    primary: Paleta.barro,
    onPrimary: Paleta.blanco,
    primaryContainer: Paleta.coralFondo,
    onPrimaryContainer: Paleta.coralTexto,
    secondary: Paleta.larimar,
    onSecondary: Paleta.blanco,
    secondaryContainer: Paleta.larimarClaro,
    onSecondaryContainer: Paleta.larimarClaroTexto,
    tertiary: Paleta.coral,
    tertiaryContainer: Paleta.coralFondo,
    onTertiaryContainer: Paleta.coralTexto,
    error: Paleta.atrasado,
    onError: Paleta.blanco,
    errorContainer: Paleta.atrasadoFondo,
    surface: Paleta.papel,
    onSurface: Paleta.tinta,
    onSurfaceVariant: Paleta.tintaSuave,
    outline: Paleta.contorno,
    outlineVariant: Paleta.raya,
    surfaceTint: Color(0x00000000),
    surfaceContainerLowest: Paleta.blanco,
    surfaceContainerLow: Paleta.papelAlto,
    surfaceContainer: Paleta.papelMedio,
    surfaceContainerHigh: Paleta.papelMedioAlto,
    surfaceContainerHighest: Paleta.papelMasAlto,
  );

  final TextTheme textos = TextTheme(
    headlineSmall: estiloTitulo(28, altura: 1.2),
    titleLarge: estiloTitulo(20, altura: 1.25),
    titleMedium: _estilo(16, FontWeight.w600, altura: 1.3),
    bodyLarge: _estilo(16, FontWeight.w400, altura: 1.35),
    bodyMedium: _estilo(14, FontWeight.w400, altura: 1.4),
    labelLarge: _estilo(15, FontWeight.w600),
    labelMedium: _estilo(12, FontWeight.w500),
    labelSmall: _estilo(12, FontWeight.w500),
  );

  final RoundedRectangleBorder forma12 =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const Size minimo = Size(64, 48);

  return ThemeData(
    useMaterial3: true,
    fontFamily: familiaLetra,
    colorScheme: esquema,
    scaffoldBackgroundColor: Paleta.papel,
    textTheme: textos,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: minimo, shape: forma12),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: minimo,
        shape: forma12,
        side: const BorderSide(color: Paleta.contorno),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: minimo, shape: forma12),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      side: const BorderSide(color: Paleta.raya),
      selectedColor: Paleta.larimarClaro,
      backgroundColor: const Color(0x00000000),
      labelStyle: _estilo(14, FontWeight.w500),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Paleta.papelAlto,
      surfaceTintColor: const Color(0x00000000),
      indicatorColor: Paleta.larimarClaro,
      elevation: 0,
      height: 72,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((Set<WidgetState> s) {
        final bool sel = s.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: familiaLetra,
          fontSize: 12,
          fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
          color: sel ? Paleta.tinta : Paleta.tintaSuave,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>((Set<WidgetState> s) {
        final bool sel = s.contains(WidgetState.selected);
        return IconThemeData(size: 24, color: sel ? Paleta.larimar : Paleta.tintaSuave);
      }),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Paleta.tinta,
      contentTextStyle: const TextStyle(
        fontFamily: familiaLetra,
        fontSize: 14,
        color: Paleta.blanco,
      ),
      actionTextColor: Paleta.sobreLarimar,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Paleta.papelAlto,
      modalBackgroundColor: Paleta.papelAlto,
      surfaceTintColor: Color(0x00000000),
      showDragHandle: true,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Paleta.raya, thickness: 1, space: 1),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) {
        if (s.contains(WidgetState.selected) && !s.contains(WidgetState.disabled)) {
          return Paleta.larimar;
        }
        return null;
      }),
      thumbColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) {
        if (s.contains(WidgetState.selected) && !s.contains(WidgetState.disabled)) {
          return Paleta.blanco;
        }
        return null;
      }),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) {
          return s.contains(WidgetState.selected) ? Paleta.larimarClaro : const Color(0x00000000);
        }),
        foregroundColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) {
          return s.contains(WidgetState.selected) ? Paleta.larimarClaroTexto : Paleta.tinta;
        }),
        side: const WidgetStatePropertyAll<BorderSide>(BorderSide(color: Paleta.contorno)),
        minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 48)),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: WidgetStateColor.resolveWith((Set<WidgetState> s) {
        return s.contains(WidgetState.scrolledUnder) ? Paleta.papelMedio : Paleta.papel;
      }),
      foregroundColor: Paleta.tinta,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: estiloTitulo(20),
    ),
  );
}

/// Campo de texto de MiSan: contorno de 12, papel alto, foco en barro.
InputDecoration campo(String etiqueta, {String? errorText}) {
  OutlineInputBorder borde(Color color, double grosor) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: grosor),
      );
  return InputDecoration(
    labelText: etiqueta,
    errorText: errorText,
    filled: true,
    fillColor: Paleta.papelAlto,
    border: borde(Paleta.contorno, 1),
    enabledBorder: borde(Paleta.contorno, 1),
    focusedBorder: borde(Paleta.barro, 2),
    errorBorder: borde(Paleta.atrasado, 1),
    focusedErrorBorder: borde(Paleta.atrasado, 2),
    labelStyle: _estilo(16, FontWeight.w400).copyWith(color: Paleta.tintaSuave),
    errorStyle: _estilo(12, FontWeight.w500).copyWith(color: Paleta.atrasado),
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

final GlobalKey<ScaffoldMessengerState> claveAvisos = GlobalKey<ScaffoldMessengerState>();

/// Cierra el aviso visible cada vez que cambia la ruta.
class ObservadorAvisos extends NavigatorObserver {
  void _ocultar() => claveAvisos.currentState?.hideCurrentSnackBar();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _ocultar();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _ocultar();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _ocultar();
}

/// Cierra el aviso visible (cambio de pestaña, de segmento...).
void ocultarAviso() => claveAvisos.currentState?.hideCurrentSnackBar();

ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _avisoActual;

void avisar(BuildContext context, String texto, {String? accion, VoidCallback? alTocar}) {
  final ScaffoldMessengerState m = claveAvisos.currentState ?? ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  final ScaffoldFeatureController<SnackBar, SnackBarClosedReason> ctl = m.showSnackBar(SnackBar(
    content: Text(texto),
    duration: Duration(seconds: accion != null ? 8 : 3),
    action: accion == null
        ? null
        : SnackBarAction(label: accion, onPressed: alTocar ?? () {}),
  ));
  _avisoActual = ctl;
  Timer(Duration(seconds: accion != null ? 8 : 3), () {
    if (identical(_avisoActual, ctl)) {
      _avisoActual = null;
      if (m.mounted) m.hideCurrentSnackBar();
    }
  });
}
