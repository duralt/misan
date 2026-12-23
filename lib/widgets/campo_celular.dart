import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../idioma.dart';
import '../paises.dart';
import '../tema.dart';
import 'cerrar_hoja.dart';

/// Lo que escribe quien pone un celular: el texto y el país. Una sola pieza para todas las
/// pantallas (registro, Perfil, invitar, Armar, dividir, importar).
///
/// - El país arranca con el último que se eligió (República Dominicana la primera vez).
/// - Si se escribe o se pega un número con «+» o «00», el país se reconoce solo.
/// - [e164] es el celular en formato internacional, o nulo si está vacío o no se entiende.
class ControladorCelular extends TextEditingController {
  ControladorCelular({String? celular, Pais? pais}) : _pais = pais ?? estado.paisCelular {
    if (celular != null && celular.trim().isNotEmpty) ponerCelular(celular);
  }

  Pais _pais;

  Pais get pais => _pais;

  /// Lo que se dice debajo cuando el país cambió solo («Parece un número de Canadá…»).
  String? aviso;

  /// La persona eligió el país a mano: para este número ya no se cambia solo.
  bool _aMano = false;

  /// Cambia el país por lo que dice el código de área del +1 (no se recuerda como el de siempre).
  void _cambiarSolo(Pais p) {
    _pais = p;
    aviso = tr('Parece un número de {nombre}. Cambiamos el país.', {'nombre': p.nombre});
    notifyListeners();
  }

  /// Mira las tres primeras cifras: dentro del +1, el código de área decide el país.
  void revisarArea() {
    if (vacio) {
      _aMano = false;
      aviso = null;
      return;
    }
    if (_aMano || _internacional(text) || _pais.codigo != '1') return;
    final Pais? p = paisDelMasUno(text);
    if (p != null && p != _pais) _cambiarSolo(p);
  }

  /// Cambia el país (y se recuerda para la próxima vez), conservando los dígitos escritos.
  set pais(Pais p) {
    if (p == _pais) return;
    _pais = p;
    _aMano = true;
    aviso = null;
    estado.paisCelular = p;
    if (_internacional(text)) {
      // Un «+…» a medio escribir contradice el país elegido a mano: el campo se limpia.
      value = TextEditingValue.empty;
    } else {
      final String d = _soloDigitos(text);
      final String corto = d.length > p.maximo ? d.substring(0, p.maximo) : d;
      value = TextEditingValue(
        text: nacionalBonito(p, corto),
        selection: TextSelection.collapsed(offset: nacionalBonito(p, corto).length),
      );
    }
    notifyListeners();
  }

  /// Pone un celular ya guardado (internacional o de los de antes): elige su país y lo escribe.
  void ponerCelular(String celular) {
    final String? e = leerCelular(celular);
    if (e == null) {
      text = celular;
      return;
    }
    _pais = paisDeE164(e)!;
    aviso = null;
    _aMano = false;
    text = nacionalBonito(_pais, e.substring(1 + _pais.codigo.length));
    notifyListeners();
  }

  bool get vacio => text.trim().isEmpty;

  /// El celular internacional («+18095550142»), o nulo.
  String? get e164 => vacio ? null : leerCelular(text, porDefecto: _pais);

  /// Escrito pero no se entiende.
  bool get malo => !vacio && e164 == null;

  /// Para mostrar el error mientras se escribe: ya hay tantos dígitos como los mínimos del país, o
  /// el prefijo de área (809, 829, 849…) no es de ese país.
  bool get error {
    if (vacio || e164 != null) return false;
    if (_internacional(text)) return paisDeE164(text) != null && _soloDigitos(text).length > 6;
    final String d = _soloDigitos(text);
    if (d.length >= _pais.minimo) return true;
    if (_pais.areas.isNotEmpty) {
      final int n = _pais.areas.first.length;
      if (d.length >= n && !_pais.areas.any(d.startsWith)) return true;
    }
    return false;
  }

  /// El texto del error, uno solo.
  String get textoDeError => errorDeCelular(_pais);
}

bool _internacional(String t) => t.trimLeft().startsWith('+') || t.trimLeft().startsWith('00');

String _soloDigitos(String t) => t.replaceAll(RegExp(r'[^0-9]'), '');

/// Da forma al texto mientras se escribe: los dígitos del país elegido, agrupados como allá. Si
/// empieza por «+» o «00» (un número pegado completo) lo deja pasar tal cual.
class FormatoCelular extends TextInputFormatter {
  FormatoCelular(this.c);

  final ControladorCelular c;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    final String bruto = nuevo.text;
    String t;
    if (_internacional(bruto)) {
      t = bruto.replaceAll(RegExp(r'[^0-9+ ()\-.]'), '');
      if (t.length > 24) t = t.substring(0, 24);
    } else {
      String d = _soloDigitos(bruto);
      // Pegado con el 1 de Norteamérica delante.
      if (c.pais.codigo == '1' && d.length == 11 && d.startsWith('1')) d = d.substring(1);
      if (d.length > c.pais.maximo) d = d.substring(0, c.pais.maximo);
      t = nacionalBonito(c.pais, d);
    }
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/// La bandera del país como emoji. En la web el motor baja la fuente de emojis cuando hace falta;
/// sin conexión (o sin esa fuente) puede salir la sigla en la pastilla. No se añaden fuentes. Si no se pueden pintar banderas ([comoEmoji] en falso), en vez
/// de un cuadro vacío sale el código ISO en una pastilla («DO»): nunca un «tofu».
class BanderaPais extends StatelessWidget {
  const BanderaPais(this.pais, {super.key, this.tam = 22, this.soloSigla = false});

  /// Sin emoji: la sigla del país en una pastilla («DO»). Para pantallas que no usan emoji (0.41.1).
  final bool soloSigla;

  final Pais pais;
  final double tam;

  /// Cambiar a falso si el dispositivo no tiene la fuente de emojis de color.
  static bool comoEmoji = true;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return ExcludeSemantics(
      child: comoEmoji && !soloSigla
          ? Text(
              pais.bandera,
              style: TextStyle(
                fontSize: tam,
                height: 1.1,
                fontFamilyFallback: const <String>[
                  'Noto Color Emoji',
                  'Apple Color Emoji',
                  'Segoe UI Emoji',
                ],
              ),
            )
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: t.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(pais.iso, style: t.textTheme.labelMedium),
            ),
    );
  }
}

/// La hoja «Elige el país»: buscador arriba; primero República Dominicana, Estados Unidos, Puerto
/// Rico y España, y después todos por orden alfabético.
Future<Pais?> elegirPais(BuildContext context, Pais actual) {
  return showModalBottomSheet<Pais>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaPaises(actual: actual),
  );
}

class _HojaPaises extends StatefulWidget {
  const _HojaPaises({required this.actual});

  final Pais actual;

  @override
  State<_HojaPaises> createState() => _EstadoHojaPaises();
}

class _EstadoHojaPaises extends State<_HojaPaises> {
  String _busca = '';

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final List<Pais> lista = paisesParaElegir(_busca);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Semantics(header: true, child: Text(tr('Elige el país'), style: t.textTheme.titleLarge)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              decoration: campo(tr('Busca un país o un código')),
              textInputAction: TextInputAction.search,
              onChanged: (String v) => setState(() => _busca = v),
            ),
          ),
          Flexible(
            child: lista.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(tr('No encontramos ese país.'), style: t.textTheme.bodyMedium),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: lista.length,
                    itemBuilder: (BuildContext _, int i) {
                      final Pais p = lista[i];
                      return Semantics(
                        button: true,
                        selected: p == widget.actual,
                        label: tr('{nombre}, más {codigo}', {'nombre': p.nombre, 'codigo': p.codigo}),
                        child: ExcludeSemantics(
                          child: InkWell(
                            onTap: () => cerrarUnaVez(context, p),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                child: Row(
                                  children: <Widget>[
                                    BanderaPais(p),
                                    const SizedBox(width: 12),
                                    Expanded(child: Text(p.nombre, style: t.textTheme.bodyLarge)),
                                    const SizedBox(width: 8),
                                    Text(p.mas,
                                        style: t.textTheme.bodyMedium!
                                            .copyWith(color: t.colorScheme.onSurfaceVariant)),
                                    if (p == widget.actual) ...<Widget>[
                                      const SizedBox(width: 8),
                                      Icon(Icons.check, size: 20, color: t.colorScheme.primary),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// El campo del celular: a la izquierda el botón con la bandera y el código («🇩🇴 +1») y al lado
/// el número, con el ejemplo del país como ayuda.
class CampoCelular extends StatelessWidget {
  const CampoCelular({
    super.key,
    required this.controlador,
    required this.decoracion,
    this.alCambiar,
    this.alEnviar,
    this.autofocus = false,
    this.foco,
    this.accion = TextInputAction.done,
    this.sinBandera = false,
  });

  /// Pone la sigla del país («DO») donde iría la bandera emoji.
  final bool sinBandera;

  final ControladorCelular controlador;

  /// La decoración del campo (etiqueta, error, ayuda). Si no trae `hintText`, lleva el ejemplo del país.
  final InputDecoration decoracion;

  /// Se llama cada vez que cambia el texto o el país.
  final ValueChanged<String>? alCambiar;
  final ValueChanged<String>? alEnviar;
  final bool autofocus;

  /// Para llevar el foco al campo (p. ej. cuando «Guardar» encuentra un error).
  final FocusNode? foco;
  final TextInputAction accion;

  Future<void> _elegir(BuildContext context) async {
    final Pais? p = await elegirPais(context, controlador.pais);
    if (p == null) return;
    controlador.pais = p;
    alCambiar?.call(controlador.text);
  }

  void _cambio(String v) {
    // Un número pegado completo («+34 612 34 56 78»): el país se reconoce solo.
    if (_internacional(v)) {
      final String? e = leerCelular(v);
      if (e != null) {
        controlador.ponerCelular(e);
      }
    } else {
      controlador.revisarArea();
    }
    alCambiar?.call(controlador.text);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return ListenableBuilder(
      listenable: controlador,
      builder: (BuildContext context, Widget? _) {
        final Pais pais = controlador.pais;
        final String? aviso = controlador.aviso;
        final Widget fila = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Semantics(
              button: true,
              label: tr('País: {nombre}, más {codigo}. Cambiar.', {'nombre': pais.nombre, 'codigo': pais.codigo}),
              onTap: () => _elegir(context),
              excludeSemantics: true,
              child: ExcludeSemantics(
                child: Material(
                  color: c.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: c.outline),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _elegir(context),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56, minWidth: 56),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            BanderaPais(pais, soloSigla: sinBandera),
                            const SizedBox(width: 6),
                            Text(pais.mas, style: t.textTheme.bodyLarge),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: controlador,
                focusNode: foco,
                autofocus: autofocus,
                keyboardType: TextInputType.phone,
                autofillHints: const <String>[AutofillHints.telephoneNumberNational],
                inputFormatters: <TextInputFormatter>[FormatoCelular(controlador)],
                decoration: decoracion.copyWith(
                  hintText: decoracion.hintText ?? tr('Ej.: {nacionalBonito}', {'nacionalBonito': nacionalBonito(pais, pais.ejemplo)}),
                  // El ejemplo va en tinta suave (se lee bien) y el «Ej.:» lo distingue de un valor escrito.
                  hintStyle: Theme.of(context)
                      .textTheme
                      .bodyLarge!
                      .copyWith(color: context.col.tintaSuave),
                  // La etiqueta queda arriba y el ejemplo del país se ve siempre como ayuda.
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                textInputAction: accion,
                onSubmitted: alEnviar,
                onChanged: _cambio,
              ),
            ),
          ],
        );
        if (aviso == null) return fila;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            fila,
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Semantics(
                liveRegion: true,
                child: Text(aviso, style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
              ),
            ),
          ],
        );
      },
    );
  }
}
