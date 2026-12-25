import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// El código que llega al correo (0.45.4): puede traer 6 u 8 cifras y la app no sabe cuál manda el servidor, así
/// que acepta las dos.
bool codigoDeCorreoCompleto(String codigo) => codigo.length == 6 || codigo.length == 8;

/// El código que viene dentro de [texto] (lo copiado trae espacios, guiones o palabras alrededor), o null si no
/// hay ninguno de 6 u 8 cifras.
String? codigoDeCorreoEn(String texto) {
  final RegExpMatch? seguido = RegExp(r'(?<!\d)(?:\d{8}|\d{6})(?!\d)').firstMatch(texto);
  if (seguido != null) return seguido.group(0);
  for (final RegExpMatch m in RegExp(r'\d+(?:[\s-]+\d+)*').allMatches(texto)) {
    final String cifras = m.group(0)!.replaceAll(RegExp(r'\D'), '');
    if (codigoDeCorreoCompleto(cifras)) return cifras;
  }
  return null;
}

/// Deja solo las cifras y recuerda si el último cambio entró de golpe (pegado o autocompletado).
class CapturaDeCodigo extends TextInputFormatter {
  bool _deGolpe = false;

  /// Se envía solo al llegar a 8, o si un código de 6 entró de golpe. Con 6 escritas a mano se espera al botón:
  /// puede que falten cifras.
  bool enviarYa(String codigo) => codigo.length == 8 || (_deGolpe && codigo.length == 6);

  @override
  TextEditingValue formatEditUpdate(TextEditingValue antes, TextEditingValue ahora) {
    String texto = ahora.text;
    if (!RegExp(r'^\d{0,8}$').hasMatch(texto)) {
      final String cifras = texto.replaceAll(RegExp(r'\D'), '');
      final bool conPalabras = RegExp(r'[^\d\s-]').hasMatch(texto);
      final String? dentro = conPalabras || cifras.length > 8 ? codigoDeCorreoEn(texto) : null;
      texto = dentro ?? (cifras.length <= 8 ? cifras : antes.text);
    }
    if (texto != antes.text) _deGolpe = _entraron(antes.text, texto) > 1;
    if (texto == ahora.text) return ahora;
    return TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: texto.length));
  }

  /// Cuántos caracteres nuevos hay entre [a] y [b], sin contar el principio y el final que no cambiaron.
  static int _entraron(String a, String b) {
    final int corto = a.length < b.length ? a.length : b.length;
    int i = 0;
    while (i < corto && a[i] == b[i]) {
      i++;
    }
    int f = 0;
    while (f < corto - i && a[a.length - 1 - f] == b[b.length - 1 - f]) {
      f++;
    }
    return b.length - i - f;
  }
}

/// Un solo campo con las cifras grandes y centradas, sin casillas: se ve completo con 6 y con 8.
class CampoCodigoCorreo extends StatelessWidget {
  const CampoCodigoCorreo({
    super.key,
    required this.controlador,
    required this.captura,
    required this.decoracion,
    required this.alCambiar,
    required this.alEnviar,
    this.foco,
    this.color,
  });

  final TextEditingController controlador;
  final CapturaDeCodigo captura;
  final InputDecoration decoracion;
  final VoidCallback alCambiar;

  /// Enter en el teclado.
  final VoidCallback alEnviar;
  final FocusNode? foco;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    // La letra grande crece hasta donde las 8 cifras siguen a la vista en un teléfono angosto.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: TextField(
        key: const ValueKey<String>('campo del código'),
        controller: controlador,
        focusNode: foco,
        autofocus: true,
        maxLength: 8,
        keyboardType: TextInputType.number,
        autofillHints: const <String>[AutofillHints.oneTimeCode],
        inputFormatters: <TextInputFormatter>[captura],
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge!.copyWith(
              fontSize: 28,
              height: 1.2,
              fontWeight: FontWeight.w600,
              letterSpacing: 4,
              color: color,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
        decoration: decoracion.copyWith(counterText: '', contentPadding: const EdgeInsets.fromLTRB(12, 16, 12, 16)),
        textInputAction: TextInputAction.done,
        onSubmitted: (String _) => alEnviar(),
        onChanged: (String _) => alCambiar(),
      ),
    );
  }
}
