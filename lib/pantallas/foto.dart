import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../archivos/archivos.dart';
import '../datos.dart';
import '../excel.dart';
import '../idioma.dart';
import '../paises.dart';
import '../sin_terminar.dart';
import '../tema.dart';
import '../widgets/nota_demo.dart';
import '../widgets/barra.dart';
import '../widgets/boton_demo.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import '../widgets/plus.dart';
import 'importar.dart' show HojaCorregirFila;

/// La lista de ejemplo de «Desde una foto»: seis personas inventadas, 20 números en dos fechas de 10.
/// Tres traen fecha; una pide el último turno; dos no piden; un teléfono viene con un dígito dudoso.
/// Solo para pruebas: las filas que lee la demostración en vez de la lista de ejemplo.
@visibleForTesting
List<FilaImportada>? filasDeFotoDePrueba;

// idiomas: fuera
const List<FilaImportada> filasDeFotoEjemplo = <FilaImportada>[
  FilaImportada(nombre: 'Daniela Rosario', telefono: '+18095550111', numeros: 4, fechaTexto: '17/12/2026'),
  FilaImportada(nombre: 'Rafael Núñez', telefono: '+18295550112', numeros: 3, fechaTexto: '17/12/2026'),
  FilaImportada(nombre: 'Mercedes Lara', telefono: '+18495550113', numeros: 3, fechaTexto: '17/12/2026'),
  FilaImportada(nombre: 'Pablo Guerrero', telefono: '+18095550114', numeros: 4, fechaTexto: 'a lo último'),
  FilaImportada(nombre: 'Karina Batista', telefono: '+18295550115', numeros: 3, fechaTexto: 'cuando pueda'),
  FilaImportada(nombre: 'Esteban Cruz', telefono: '849-555-01l6', numeros: 3),
];
// idiomas: dentro

/// «Leer una lista en foto»: solo demostración. La lectura de fotos de verdad se hará en el
/// servidor; aquí se enseña cómo se verá, con una lista de ejemplo.
class PantallaFoto extends StatefulWidget {
  const PantallaFoto({super.key});

  @override
  State<PantallaFoto> createState() => _EstadoPantallaFoto();
}

class _EstadoPantallaFoto extends State<PantallaFoto> {
  List<FilaImportada>? _filas;
  bool _deVerdad = false;

  @override
  void initState() {
    super.initState();
    if (!estado.plusEn('nuevo')) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (!mounted) return;
        requierePlus(context, () {}, sanId: 'nuevo', alRechazar: () => volver(context, '/nuevo'));
      });
    }
  }

  Future<void> _elegir() async {
    final String? nombre = await elegirImagen();
    if (nombre == null || !mounted) return;
    setState(() {
      _deVerdad = true;
      _filas = filasDeFotoEjemplo;
    });
  }

  void _demo() => setState(() {
        _deVerdad = false;
        _filas = filasDeFotoDePrueba ?? filasDeFotoEjemplo;
      });

  Future<void> _corregir(int i) async {
    final FilaImportada? nueva = await showModalBottomSheet<FilaImportada>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => HojaCorregirFila(fila: _filas![i]),
    );
    if (nueva == null || !mounted) return;
    setState(() => _filas = <FilaImportada>[..._filas!]..[i] = nueva);
  }

  void _seguir() {
    final San san = sanSinTerminarDeImportacion(_filas!, 1000, nombre: tr('San de la foto'));
    Navigator.of(context).pushReplacementNamed('/armar', arguments: san);
  }

  /// Lo que hay que corregir en un renglón: el teléfono, o una cantidad que no es de medio ni entera.
  String? _marca(FilaImportada f, [bool enDosFechas = false]) {
    if (enDosFechas) return textoUnaFila;
    final String? celularMalo = problemaDeCelular(f.telefono);
    if (celularMalo != null) return celularMalo;
    final int? n = f.unidades;
    if (f.fraccion || (n != null && !cantidadValida(n, 2))) return textoMediosOEnteros;
    return null;
  }

  String _lo(FilaImportada f) {
    final DateTime? d = f.fecha;
    final String cuando = d != null ? fechaConAnio(d) : f.fechaTexto;
    return <String>[
      f.unidades == null ? '' : cantidadTexto(f.unidades!, 2),
      cuando,
      if (f.telefono.isNotEmpty) celularBonito(f.telefono),
    ].join(' · ');
  }

  Widget _hoja(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final TextStyle letra = TextStyle(
      fontFamily: familiaTitulo,
      fontStyle: FontStyle.italic,
      fontSize: 18,
      height: 1.6,
      color: c.onSurface,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Semantics(
        label: tr('Lista de ejemplo, como se vería en papel'),
        child: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.surfaceContainerLowest,
              border: Border.all(color: c.outlineVariant),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                children: <Widget>[
                  for (final FilaImportada f in filasDeFotoEjemplo)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: c.outlineVariant)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: <Widget>[
                            Expanded(child: Text(f.nombre, style: letra)),
                            Text(f.unidades == null ? '' : cantidadSola(f.unidades!, 2), style: letra),
                            const SizedBox(width: 12),
                            Text(
                              f.fecha != null ? '${f.fecha!.day}/${f.fecha!.month}' : f.fechaTexto,
                              style: letra.copyWith(fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan col = context.col;
    final List<FilaImportada>? filas = _filas;
    final Set<int> dosFechas = filas == null ? <int>{} : filasEnDosFechas(filas);
    // «Seguir» espera a que se corrija lo que no se puede armar: una cantidad que no es de medio
    // ni entera (1½) o dos fechas. El teléfono dudoso no frena: en Armar sale «Falta el teléfono».
    final bool hayMarcas = filas != null &&
        <int>[for (int i = 0; i < filas.length; i++) i].any((int i) =>
            dosFechas.contains(i) ||
            filas[i].fraccion ||
            (filas[i].unidades != null && !cantidadValida(filas[i].unidades!, 2)));
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Leer una lista en foto')),
        leading: BotonVolver('/nuevo'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              tr('Tómale una foto a tu lista en papel: nombre, números, fecha y teléfono. '
              'MiSan la lee y tú la revisas antes de crear el san.'),
              style: t.textTheme.bodyLarge,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: FilledButton(onPressed: _elegir, child: Text(tr('Tomar o elegir foto'))),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: DemoDePantalla(
              id: 'lista-foto',
              titulo: tr('Usar una lista de ejemplo'),
              detalle: tr('Hace como si la foto tuviera una lista de ejemplo.'),
              alTocar: _demo,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              tr('Cuando esto esté listo, la foto se mandará a un servicio que lee imágenes y no se guardará.'),
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
          if (filas != null) ...<Widget>[
            if (_deVerdad)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text(
                  tr('En esta maqueta todavía no se leen fotos de verdad. Así se va a ver, con una lista de ejemplo:'),
                  style: t.textTheme.bodyMedium,
                ),
              ),
            _hoja(t),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: NotaDemostracion(tr('esta lista es un ejemplo.')),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Semantics(
                header: true,
                child: Text(tr('Esto fue lo que leí. Revísalo.'), style: t.textTheme.titleMedium),
              ),
            ),
            Grupo(
              sangria: 52,
              hijos: <Widget>[
                for (int i = 0; i < filas.length; i++)
                  Fila(
                    inicio: Icon(
                      _marca(filas[i], dosFechas.contains(i)) != null
                          ? Icons.error_outline_rounded
                          : Icons.person_outline_rounded,
                      color: _marca(filas[i], dosFechas.contains(i)) != null ? col.error : t.colorScheme.onSurfaceVariant,
                    ),
                    titulo: filas[i].nombre,
                    subtitulo: _lo(filas[i]),
                    pie: _marca(filas[i], dosFechas.contains(i)) != null
                        ? Text(
                            _marca(filas[i], dosFechas.contains(i))!,
                            style: t.textTheme.labelMedium!
                                .copyWith(color: col.error, fontWeight: FontWeight.w600),
                          )
                        : null,
                    alTocar: () => _corregir(i),
                  ),
              ],
            ),
          ],
        ],
      ),
      bottomNavigationBar: filas == null
          ? null
          : BarraInferior(
              hijos: <Widget>[
                Expanded(
                    child: FilledButton(
                        onPressed: hayMarcas ? null : _seguir, child: Text(tr('Seguir')))),
              ],
            ),
    );
  }
}
