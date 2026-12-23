import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../idioma.dart';
import '../../real/acciones_reales.dart';
import '../../tema.dart';
import '../../widgets/muestra_de_lista.dart' show RondaConFrase;
import '../../widgets/registro.dart';

/// «Unirme con un código» (modo real, 0.41.1, maqueta `docs/maquetas/0411-ayuda/Unirme 2 Con casillas.png`): las
/// 8 letras y números de la clave del san van en 8 casillas (dos grupos de 4), como el código de 6 cifras de
/// «Entrar». El campo de verdad es un `TextField` con el texto y el cursor transparentes; encima se pintan las
/// casillas. Solo guarda lo que se ve (A-Z y 0-9 en mayúsculas, máximo 8). Si se pega un enlace o un código largo
/// (de golpe, 8 o más caracteres, o con «/»), se resuelve con [codigoDeTexto] y se abre esa invitación enseguida.
class PantallaUnirmeReal extends StatefulWidget {
  const PantallaUnirmeReal({super.key});

  @override
  State<PantallaUnirmeReal> createState() => _EstadoUnirmeReal();
}

/// Lo que guarda el campo: letras y números sin guiones ni espacios, en mayúsculas, hasta 8. Un pegado grande (de
/// golpe 8 o más caracteres, o con «/») pasa tal cual para que [_EstadoUnirmeReal] lo resuelva entero.
class _SoloCodigo extends TextInputFormatter {
  const _SoloCodigo();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    final String t = nuevo.text;
    // Pegado: un enlace («/u/», «://») o 8 o más caracteres de una vez. Una «/» suelta tecleada por error se limpia.
    if (t.contains('/u/') || t.contains('://') || t.length - viejo.text.length >= 8) return nuevo;
    final String limpio = t.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final String corto = limpio.length > 8 ? limpio.substring(0, 8) : limpio;
    return TextEditingValue(text: corto, selection: TextSelection.collapsed(offset: corto.length));
  }
}

class _EstadoUnirmeReal extends State<PantallaUnirmeReal> {
  final TextEditingController _texto = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  /// Lo pegado (crudo): abre la invitación o dice que no hay código.
  void _resolverPegado(String crudo) {
    final String? codigo = codigoDeTexto(crudo);
    _texto.clear();
    if (codigo == null) {
      setState(() => _error = tr('No encontré un código en lo que pegaste.'));
      return;
    }
    setState(() => _error = null);
    Navigator.of(context).pushNamed('/u/$codigo');
  }

  void _alCambiar(String v) {
    // El formateador deja limpio todo lo que se teclea; lo que llega sin limpiar es un pegado.
    if (!RegExp(r'^[A-Z0-9]{0,8}$').hasMatch(v)) {
      _resolverPegado(v);
      return;
    }
    if (_error != null) setState(() => _error = null);
    setState(() {});
  }

  Future<void> _pegar() async {
    final ClipboardData? d = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final String texto = d?.text ?? '';
    if (texto.trim().isEmpty) {
      setState(() => _error = tr('No hay nada copiado.'));
      return;
    }
    _resolverPegado(texto);
  }

  void _buscar() {
    final String codigo = _texto.text;
    if (codigo.length < 8) {
      setState(() => _error = tr('Escribe las 8 letras y números del código.'));
      return;
    }
    // La pantalla de la invitación dice si el código no existe.
    Navigator.of(context).pushNamed('/u/$codigo');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool hayError = _error != null;
    OutlineInputBorder borde(Color color, double grosor) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: grosor),
        );
    return PasoRegistro(
      paso: 1,
      progreso: false,
      titulo: tr('Unirme con un código'),
      grande: true,
      detalle: tr('Escribe el código de 8 letras y números que te mandaron, o pega el enlace.'),
      boton: tr('Buscar invitación'),
      alBoton: _buscar,
      hijos: <Widget>[
        Semantics(
          label: tr('Código'),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              TextField(
                key: const ValueKey<String>('campo del código de invitación'),
                controller: _texto,
                autofocus: true,
                keyboardType: TextInputType.text,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                enableSuggestions: false,
                inputFormatters: const <TextInputFormatter>[_SoloCodigo()],
                textAlign: TextAlign.center,
                // Las letras y los puntos los pinta [_CasillasDelCodigo]; el campo solo recibe lo que se teclea o se pega.
                style: t.textTheme.bodyLarge!.copyWith(fontSize: 26, height: 1.2, color: const Color(0x00000000)),
                cursorColor: const Color(0x00000000),
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                  enabledBorder: hayError ? borde(context.col.error, 1) : null,
                  focusedBorder: hayError ? borde(context.col.error, 2) : null,
                ),
                textInputAction: TextInputAction.done,
                onSubmitted: (String _) => _buscar(),
                onChanged: _alCambiar,
              ),
              Positioned.fill(
                child: ExcludeSemantics(
                  child: IgnorePointer(child: _CasillasDelCodigo(letras: _texto.text)),
                ),
              ),
            ],
          ),
        ),
        if (hayError) ErrorConIcono(_error!),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 0)),
            onPressed: _pegar,
            child: Text(tr('Pegar el código o el enlace')),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 28),
          child: RondaConFrase(
            fuerte: tr('Primero ves, después aceptas.'),
            suave: tr('Te muestro el san y quién te invita.'),
            llenos: 3,
          ),
        ),
      ],
    );
  }
}

/// Las 8 casillas del código: la letra escrita en tinta y un punto suave por cada una que falta, en dos grupos de 4
/// con un guion suave en medio. El punto de la siguiente es un poco más grande y del color primario.
class _CasillasDelCodigo extends StatelessWidget {
  const _CasillasDelCodigo({required this.letras});

  final String letras;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final TextStyle estilo = t.textTheme.bodyLarge!.copyWith(
      fontSize: 26,
      height: 1.2,
      fontWeight: FontWeight.w600,
      color: c.onSurface,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    Widget casilla(int i) => SizedBox(
          width: 30,
          child: Center(
            child: i < letras.length
                ? Text(letras[i], style: estilo)
                : Container(
                    key: ValueKey<String>('punto $i'),
                    width: i == letras.length ? 10 : 8,
                    height: i == letras.length ? 10 : 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == letras.length ? c.primary : c.outline.withValues(alpha: 0.7),
                    ),
                  ),
          ),
        );
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int i = 0; i < 4; i++) casilla(i),
          SizedBox(
            width: 20,
            child: Center(child: Text('–', style: estilo.copyWith(fontWeight: FontWeight.w400, color: c.outline))),
          ),
          for (int i = 4; i < 8; i++) casilla(i),
        ],
      ),
    );
  }
}
