import 'package:flutter/material.dart';

class Paleta {
  Paleta._();
  static const Color papel = Color(0xFFF4F2EC);
  static const Color papelAlto = Color(0xFFFBFAF7);
  static const Color blanco = Color(0xFFFFFFFF);
  static const Color papelMedio = Color(0xFFF0EDE5);
  static const Color papelMedioAlto = Color(0xFFEAE6DC);
  static const Color papelMasAlto = Color(0xFFE3DFD4);
  static const Color tinta = Color(0xFF17201C);
  static const Color tintaSuave = Color(0xFF56615C);
  static const Color raya = Color(0xFFD9D4C8);
  static const Color contorno = Color(0xFF8C8678);
  static const Color verde = Color(0xFF0E4A38);
  static const Color verdeBanda = Color(0xFF1D5C49);
  static const Color sobreVerde = Color(0xFFC9E3D6);
  static const Color verdeClaro = Color(0xFFDCE8E2);
  static const Color verdeClaroTexto = Color(0xFF0B3528);
  static const Color dorado = Color(0xFF8A5E17);
  static const Color doradoFondo = Color(0xFFF3E6CC);
  static const Color doradoTexto = Color(0xFF5E3F0C);
  static const Color atrasado = Color(0xFF9E2A1E);
  static const Color atrasadoFondo = Color(0xFFF6DFDA);
  static const Color pendiente = Color(0xFF7A5300);
  static const Color pendienteFondo = Color(0xFFF2E6C9);
}

const String familiaLetra = 'IBMPlexSans';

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
    primary: Paleta.verde,
    onPrimary: Paleta.blanco,
    primaryContainer: Paleta.verdeClaro,
    onPrimaryContainer: Paleta.verdeClaroTexto,
    secondary: Paleta.tintaSuave,
    onSecondary: Paleta.blanco,
    tertiary: Paleta.dorado,
    tertiaryContainer: Paleta.doradoFondo,
    onTertiaryContainer: Paleta.doradoTexto,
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
    headlineSmall: _estilo(28, FontWeight.w600, espaciado: -0.3, altura: 1.2),
    titleLarge: _estilo(20, FontWeight.w600, altura: 1.25),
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
      selectedColor: Paleta.verdeClaro,
      backgroundColor: const Color(0x00000000),
      labelStyle: _estilo(14, FontWeight.w500),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Paleta.papelAlto,
      surfaceTintColor: const Color(0x00000000),
      indicatorColor: Paleta.verdeClaro,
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
        return IconThemeData(size: 24, color: sel ? Paleta.verde : Paleta.tintaSuave);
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
      actionTextColor: Paleta.sobreVerde,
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
          return Paleta.verde;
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
          return s.contains(WidgetState.selected) ? Paleta.verdeClaro : const Color(0x00000000);
        }),
        foregroundColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) {
          return s.contains(WidgetState.selected) ? Paleta.verdeClaroTexto : Paleta.tinta;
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
      titleTextStyle: _estilo(20, FontWeight.w600),
    ),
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

void avisar(BuildContext context, String texto, {String? accion, VoidCallback? alTocar}) {
  final ScaffoldMessengerState m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(texto),
    duration: Duration(seconds: accion != null ? 5 : 3),
    action: accion == null
        ? null
        : SnackBarAction(label: accion, onPressed: alTocar ?? () {}),
  ));
}
