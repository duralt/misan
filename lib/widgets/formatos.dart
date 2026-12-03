import 'package:flutter/services.dart';

import '../datos.dart';

/// Muestra la cédula como ###-#######-# mientras se escribe.
class FormatoCedula extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    String d = nuevo.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length > 11) d = d.substring(0, 11);
    final String t = cedulaConGuiones(d);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/// Muestra el celular como 809-555-0123 mientras se escribe.
class FormatoTelefono extends TextInputFormatter {
  static String conGuiones(String d) {
    if (d.length <= 3) return d;
    if (d.length <= 6) return '${d.substring(0, 3)}-${d.substring(3)}';
    return '${d.substring(0, 3)}-${d.substring(3, 6)}-${d.substring(6)}';
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    String d = nuevo.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length > 10) d = d.substring(0, 10);
    final String t = conGuiones(d);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/// Pasa todo a mayúsculas.
class FormatoMayusculas extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    return nuevo.copyWith(text: nuevo.text.toUpperCase());
  }
}

/// Código de invitación: 8 letras o números en mayúsculas, con guion después de los
/// primeros 4 (K7M2-QX9P). Si pegan un enlace completo, toma el código del final.
class FormatoCodigoInvitacion extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    final String bruto = nuevo.text;
    final bool esEnlace = bruto.contains('/') || bruto.contains(':') || bruto.contains('.');
    String limpio = bruto.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (limpio.length > 8) {
      limpio = esEnlace ? limpio.substring(limpio.length - 8) : limpio.substring(0, 8);
    }
    final String t =
        limpio.length > 4 ? '${limpio.substring(0, 4)}-${limpio.substring(4)}' : limpio;
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}
