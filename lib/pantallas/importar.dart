import '../archivos/descarga.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../archivos/archivos.dart';
import '../datos.dart';
import '../excel.dart';
import '../idioma.dart';
import '../paises.dart';
import '../servidor/modo.dart';
import '../sin_terminar.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/boton_demo.dart';
import '../widgets/boton_volver.dart';
import '../widgets/campo_celular.dart';
import '../widgets/grupo.dart';
import '../widgets/muestra_de_lista.dart';
import '../widgets/plus.dart';
import '../widgets/registro.dart';
import '../widgets/selector_secciones.dart';

const String _tipoXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Lee el archivo elegido (.xlsx o texto) como tabla, o dice por qué no se pudo.
({TablaLeida? tabla, String? error}) leerArchivoElegido(ArchivoElegido a) {
  final String noPude =
      tr('No pude leer ese archivo. Prueba a guardarlo como .xlsx o a copiar y pegar las columnas.');
  try {
    final bool zip = a.bytes.length > 1 && a.bytes[0] == 0x50 && a.bytes[1] == 0x4B;
    if (a.esXlsAntiguo && !zip) {
      return (tabla: null, error: tr('Ese es un Excel antiguo (.xls). Ábrelo y guárdalo como .xlsx.'));
    }
    final TablaLeida tabla = leerTabla(a.esXlsx ? tablaDeXlsx(a.bytes) : a.contenido);
    if (!tabla.filas.any((FilaImportada f) => f.nombre.trim().isNotEmpty)) {
      return (tabla: null, error: tr('Ese archivo no tiene filas con nombres.'));
    }
    return (tabla: tabla, error: null);
  } on FormatException catch (e) {
    return (
      tabla: null,
      error: e.message.contains('demasiado grande')
          ? tr('Ese archivo es demasiado grande. Deja solo la hoja con la gente del san.')
          : noPude,
    );
  } catch (_) {
    return (tabla: null, error: noPude);
  }
}

/// El ejemplo de «Demo: usar un ejemplo», separado por tabuladores y con el formato de un Excel
/// real: «Participantes», «Numeros», «Montos» (lo que cobra) y «Fechas de entrega». Son 26 personas
/// inventadas, 100 números y 10 fechas de 10 números; dos fechas (1/12/2027 y 2/12/2027) están al
/// revés, como las guarda Excel, y la última fila trae los totales.
// idiomas: fuera
const String ejemploExcel =
    'Participantes\tNumeros\tMontos\tFechas de entrega\n'
    'Yadira Moreno\t5\tRD\$50,000\t17/12/2026\n'
    'Cristian Lora\t3\tRD\$30,000\t17/12/2026\n'
    'Belkis Ortega\t2\tRD\$20,000\t17/12/2026\n'
    'Omar Peralta\t5\tRD\$50,000\t24/12/2026\n'
    'Sonia Valdez\t5\tRD\$50,000\t24/12/2026\n'
    'Nelson Reyes\t4\tRD\$40,000\t1/12/2027\n'
    'Dilcia Marte\t3\tRD\$30,000\t1/12/2027\n'
    'Héctor Luna\t3\tRD\$30,000\t1/12/2027\n'
    'Ivelisse Cano\t5\tRD\$50,000\t28/1/2027\n'
    'Teófilo Ramos\t3\tRD\$30,000\t28/1/2027\n'
    'Rosanna Díaz\t2\tRD\$20,000\t28/1/2027\n'
    'Gerson Vidal\t5\tRD\$50,000\t2/12/2027\n'
    'Alexandra Pina\t5\tRD\$50,000\t2/12/2027\n'
    'Daliza Mata\t2\tRD\$20,000\t28/2/2027\n'
    'Leonel Cruz\t4\tRD\$40,000\t28/2/2027\n'
    'Magaly Soto\t4\tRD\$40,000\t28/2/2027\n'
    'Ángel Tavares\t5\tRD\$50,000\t12/3/2027\n'
    'Griselda Nova\t5\tRD\$50,000\t12/3/2027\n'
    'Pablo Mena\t3\tRD\$30,000\t28/3/2027\n'
    'Dayana Frías\t4\tRD\$40,000\t28/3/2027\n'
    'Jean Carlos Paulino\t3\tRD\$30,000\t28/3/2027\n'
    'Wendy Ureña\t5\tRD\$50,000\t12/4/2027\n'
    'Rubén Castillo\t5\tRD\$50,000\t12/4/2027\n'
    'Mirna Batista\t4\tRD\$40,000\t28/4/2027\n'
    'Eliezer Rojas\t3\tRD\$30,000\t28/4/2027\n'
    'Cándida Pérez\t3\tRD\$30,000\t28/4/2027\n'
    'Totales\t100\tRD\$1,000,000\t';
// idiomas: dentro

/// El argumento de la ruta `/importar` cuando la lista viene de «Pasar un san que ya empezó» (0.40.0).
const String argumentoMigrar = 'migrar';

/// «Traer desde Excel»: pegar las columnas o subir un CSV, revisar y crear el san.
class PantallaImportar extends StatefulWidget {
  const PantallaImportar({super.key, this.migrar = false});

  /// 0.40.0: la lista es de un san que ya empezó; lo que siga es «Pasar un san que ya empezó» (acepta fechas pasadas).
  final bool migrar;

  @override
  State<PantallaImportar> createState() => _EstadoPantallaImportar();
}

class _EstadoPantallaImportar extends State<PantallaImportar> {
  final TextEditingController _texto = TextEditingController();
  final TextEditingController _valorCtl = TextEditingController(text: '1000');
  int _vista = 0;
  bool _pegando = false;
  List<FilaImportada> _filas = <FilaImportada>[];
  String? _archivo;

  /// Por qué no se pudo leer el archivo elegido.
  String? _errorArchivo;

  /// Cuántas fechas se corrigieron por venir con el día y el mes al revés.
  int _corregidas = 0;

  /// Cuántas personas vienen sin teléfono: entran, pero hacen falta para terminar.
  int get _sinTelefono =>
      _filas.where((FilaImportada f) => f.nombre.trim().isNotEmpty && f.telefono.trim().isEmpty).length;

  /// La columna de montos es lo que cobra cada quien, no lo que paga.
  bool _totalEsCobro = false;

  @override
  void initState() {
    super.initState();
    // Por enlace directo sin Plus, primero la hoja de Plus: «Ahora no» vuelve atrás.
    if (!modoReal && !estado.plusEn('nuevo')) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (!mounted) return;
        requierePlus(context, () {},
            sanId: 'nuevo', alRechazar: () => volver(context, '/nuevo'));
      });
    }
  }

  @override
  void dispose() {
    _texto.dispose();
    _valorCtl.dispose();
    super.dispose();
  }

  void _cargar(TablaLeida tabla) {
    final ({List<FilaImportada> filas, int corregidas}) r = repararFilas(tabla.filas);
    _filas = r.filas;
    _corregidas = r.corregidas;
    _totalEsCobro = tabla.totalEsCobro;
  }

  void _leerPegado() => setState(() => _cargar(leerTabla(_texto.text)));

  Future<void> _elegir() async {
    final ArchivoElegido? a = await elegirArchivo();
    if (a == null || !mounted) return;
    final ({TablaLeida? tabla, String? error}) leido = leerArchivoElegido(a);
    setState(() {
      _archivo = a.nombre;
      _errorArchivo = leido.error;
      if (leido.tabla != null) {
        _cargar(leido.tabla!);
      } else {
        _filas = <FilaImportada>[];
        _corregidas = 0;
      }
    });
  }

  void _descargarModelo() {
    if (modoReal) {
      descargarConAviso(context, nombreDePlantilla, plantillaXlsx(), tipo: _tipoXlsx);
      return;
    }
    descargarConAviso(context, 'Modelo MiSan.xlsx', modeloXlsx(), tipo: _tipoXlsx); // idiomas: no
  }

  /// Conectado: cada persona entra con su enlace (por defecto) o la lleva quien organiza.
  bool _conEnlace = true;

  /// «¿Tú estás en la lista?»: sin tocar, se busca por tu nombre. [_estoy] falso = «No estoy en la lista».
  bool? _estoy;
  int? _yoFila;

  /// Si no estás en la lista: tus números aparte, en unidades (1 = medio número cuando el san lo permite).
  int _mis = 0;

  /// Un paso de «Tus números»: medio número si hay medios, un número si no.
  int get _pasoMis => _filas.any((FilaImportada f) => f.medio) ? 1 : 1;

  int get _misUnidades => _mis > 0 ? _mis : (_filas.any((FilaImportada f) => f.medio) ? 2 : 1);

  int get _totalUnidades {
    final bool medios = _filas.any((FilaImportada f) => f.medio);
    return _filas.fold(0, (int a, FilaImportada f) => a + (medios ? (f.unidades ?? 0) : (f.numeros ?? 0)));
  }

  int? get _yoIndice {
    if (_estoy == false) return null;
    if (_estoy == true) return _yoFila != null && _yoFila! < _filas.length ? _yoFila : (_filas.isEmpty ? null : 0);
    String plano(String x) => x.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final String mio = plano(yo.nombre);
    final int i = _filas.indexWhere((FilaImportada f) => plano(f.nombre) == mio && mio.isNotEmpty);
    return i < 0 ? null : i;
  }

  /// En modo real, sin respuesta y sin una fila que se llame como tu cuenta: se pregunta, no se adivina.
  bool get _yoPendiente {
    if (!modoReal || _estoy != null || _filas.isEmpty) return false;
    String plano(String x) => x.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final String mio = plano(yo.nombre);
    return mio.isEmpty || !_filas.any((FilaImportada f) => plano(f.nombre) == mio);
  }

  bool get _hayFechas => _filas.any((FilaImportada f) => f.fecha != null);

  /// 0.34.0: las fechas del Excel si no siguen un calendario parejo (el san se crea con ellas, a la medida).
  List<DateTime>? get _aMedida => fechasAMedida(_filas);

  /// Cuántas fechas distintas trae la tabla.
  int get _fechas => <DateTime>{
        for (final FilaImportada f in _filas)
          if (f.fecha != null) f.fecha!
      }.length;

  int? get _inferido => valorDeFilas(_filas, totalEsCobro: _totalEsCobro, fechas: _fechas);

  int get _valor {
    final int v = _inferido ?? (int.tryParse(_valorCtl.text.trim()) ?? 0);
    return v <= 0 ? 1000 : v;
  }

  /// Cuántas veces está el valor en el total de una fila; nulo si no se puede revisar.
  int? get _multiploTotal => _totalEsCobro ? (_fechas > 0 ? _fechas : null) : 1;

  /// Si alguna fila lleva medio número: todo el san se cuenta en mitades.
  bool get _hayMedios => _filas.any((FilaImportada f) => f.medio);

  int get _escala => _hayMedios ? 2 : 1;

  /// Con medio número, lo que paga cada número tiene que ser par (si no, el medio no es exacto).
  String? get _errorMedios => _hayMedios && _valor.isOdd
      ? tr('Con medio número, lo que paga cada número tiene que ser par.')
      : null;

  List<String?> get _problemas {
    final Set<int> dos = _hayFechas ? filasEnDosFechas(_filas) : <int>{};
    return <String?>[
      for (int i = 0; i < _filas.length; i++)
        problemaDeFila(_filas[i], _valor, hayFechas: _hayFechas, multiploTotal: _multiploTotal) ??
            (dos.contains(i) ? textoUnaFila : null),
    ];
  }

  Future<void> _corregir(int i) async {
    final FilaImportada? nueva = await showModalBottomSheet<FilaImportada>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => HojaCorregirFila(fila: _filas[i]),
    );
    if (nueva == null || !mounted) return;
    setState(() => _filas = <FilaImportada>[..._filas]..[i] = nueva);
  }

  void _seguir() {
    if (modoReal) {
      // Sigue «Nuevo san» con lo que falta (cuota, cuándo se paga…); al crearlo se abre Armar con esta gente.
      Navigator.of(context).pushReplacementNamed('/nuevo',
          arguments: DatosExcel(
              filas: _filas,
              valor: _valor,
              conEnlace: _conEnlace,
              yoFila: _yoIndice,
              misUnidades: _yoIndice == null ? _misUnidades : null,
              migrar: widget.migrar));
      return;
    }
    final San san = sanSinTerminarDeImportacion(_filas, _valor);
    Navigator.of(context).pushReplacementNamed('/armar', arguments: san);
  }

  Widget _modelo(ThemeData t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          OutlinedButton(
              onPressed: _descargarModelo, child: Text(modoReal ? tr('Descargar la plantilla') : tr('Descargar modelo'))),
          const SizedBox(height: 8),
          Text(
            tr('Un archivo listo para llenar en Excel y subirlo aquí.'),
            style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _pegar(ThemeData t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            tr('Copia las columnas en Excel o Google Sheets (con los títulos) y pégalas aquí.'),
            style: t.textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _texto,
            minLines: 4,
            maxLines: 8,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              hintText: tr('Nombre · Teléfono · Números · Total · Fecha'),
              alignLabelWithHint: true,
            ),
            onChanged: (String _) => _leerPegado(),
          ),
          const SizedBox(height: 12),
          DemoDePantalla(
            id: 'ejemplo-excel',
            titulo: tr('Usar un ejemplo'),
            detalle: tr('Pega una lista de ejemplo en el cuadro.'),
            alTocar: () {
              _texto.text = ejemploExcel;
              _leerPegado();
            },
          ),
        ],
      ),
    );
  }

  /// El paso de subir en la versión conectada: «Elegir mi archivo» primero y lleno.
  Widget _subirReal(ThemeData t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          FilledButton(onPressed: _elegir, child: Text(tr('Elegir mi archivo'))),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _descargarModelo,
              child: Text(tr('¿Todavía no la tienes? Descargar la plantilla')),
            ),
          ),
          if (_archivo != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(_archivo!, style: t.textTheme.bodyMedium),
          ],
          if (_errorArchivo != null) ...<Widget>[
            const SizedBox(height: 12),
            ErrorConIcono(_errorArchivo!),
          ],
        ],
      ),
    );
  }

  Widget _subir(ThemeData t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(tr('Sube tu Excel (.xlsx) o un CSV.'), style: t.textTheme.bodyLarge),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _elegir, child: Text(tr('Elegir archivo'))),
          if (_archivo != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(_archivo!, style: t.textTheme.bodyMedium),
          ],
          if (_errorArchivo != null) ...<Widget>[
            const SizedBox(height: 12),
            ErrorConIcono(_errorArchivo!),
          ],
        ],
      ),
    );
  }

  List<Widget> _vistaPrevia(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final ColoresMiSan col = context.col;
    final int valor = _valor;
    final List<String?> problemas = _problemas;
    final int esc = _escala;
    final int total =
        _filas.fold(0, (int a, FilaImportada f) => a + (esc == 2 ? (f.unidades ?? 0) : (f.numeros ?? 0)));
    final int porFecha =
        total % esc == 0 ? esc * tamanoDeFecha(total ~/ esc) : tamanoDeFecha(total);
    final int k = _hayFechas ? _fechas : (total <= 0 ? 0 : total ~/ porFecha);
    final String totalTexto = cantidadSola(total, esc);
    final String personas = '${_filas.length} ${_filas.length == 1 ? tr('persona') : tr('personas')}';
    final String resumen = _inferido != null && _hayFechas
        ? tr('{personas} · {totalTexto} números · {k} {v1}. '
            'Cada número paga {pesos} por fecha y cobra {pesos2}.', {'personas': personas, 'totalTexto': totalTexto, 'k': k, 'v1': k == 1 ? tr('fecha') : tr('fechas'), 'pesos': pesos(valor), 'pesos2': pesos(valor * k)})
        : tr('{personas} · {totalTexto} números · {k} {v1} · {pesos} el número', {'personas': personas, 'totalTexto': totalTexto, 'k': k, 'v1': k == 1 ? tr('fecha') : tr('fechas'), 'pesos': pesos(valor)});
    final int conFecha = _filas.where((FilaImportada f) => f.fechaTexto.trim().isNotEmpty).length;
    return <Widget>[
      if (modoReal)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Semantics(header: true, child: Text(tr('Revisa lo que leímos'), style: t.textTheme.titleLarge)),
        ),
      if (_inferido == null) ...<Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Semantics(
            header: true,
            child: Text(tr('¿Cuánto vale cada número?'), style: t.textTheme.titleMedium),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            controller: _valorCtl,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
            decoration: campo(tr('Valor del número ({simbolo})', {'simbolo': Moneda.dop.simbolo})),
            onChanged: (String _) => setState(() {}),
          ),
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Semantics(
          liveRegion: true,
          child: Text(
              modoReal
                  ? tr('{personas} · {totalTexto} números · {conFecha} con fecha puesta · {v1} sin fecha', {'personas': personas, 'totalTexto': totalTexto, 'conFecha': conFecha, 'v1': _filas.length - conFecha})
                  : resumen,
              style: t.textTheme.titleMedium),
        ),
      ),
      if (modoReal) ...<Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Semantics(header: true, child: Text(tr('¿Cómo van a entrar?'), style: t.textTheme.titleMedium)),
        ),
        RadioListTile<bool>(
          value: true,
          groupValue: _conEnlace,
          onChanged: (bool? v) => setState(() => _conEnlace = true),
          title: Text(tr('Cada quien con su enlace')),
          subtitle: Text(tr('El nombre del Excel queda para reconocerlas; su teléfono sirve para abrir su WhatsApp.')),
        ),
        RadioListTile<bool>(
          value: false,
          groupValue: _conEnlace,
          onChanged: (bool? v) => setState(() => _conEnlace = false),
          title: Text(tr('Las llevo yo')),
          subtitle: Text(tr('No usan la app: tú anotas por ellas. Puedes cambiarlo después, persona por persona.')),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Semantics(header: true, child: Text(tr('¿Tú estás en la lista?'), style: t.textTheme.titleMedium)),
        ),
        RadioListTile<bool>(
          value: true,
          groupValue: _yoPendiente ? null : _yoIndice != null,
          onChanged: (bool? v) => setState(() {
            _estoy = true;
            _yoFila ??= 0;
          }),
          title: Text(tr('Sí, soy esta fila')),
          subtitle: Text(tr('Tus números salen de esa fila y quedas como quien organiza.')),
        ),
        if (_yoIndice != null && !_yoPendiente)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: DropdownButtonFormField<int>(
              value: _yoIndice,
              isExpanded: true,
              decoration: campo(tr('Tu fila')),
              items: <DropdownMenuItem<int>>[
                for (int i = 0; i < _filas.length; i++)
                  DropdownMenuItem<int>(value: i, child: Text(_filas[i].nombre, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (int? v) => setState(() {
                _estoy = true;
                _yoFila = v;
              }),
            ),
          ),
        RadioListTile<bool>(
          value: false,
          groupValue: _yoPendiente ? null : _yoIndice != null,
          onChanged: (bool? v) => setState(() => _estoy = false),
          title: Text(tr('No estoy en la lista')),
          subtitle: Text(tr('Tú también llevas números en este san: se suman a los del Excel.')),
        ),
        if (_yoIndice == null && !_yoPendiente) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(tr('Tus números'))),
                IconButton(
                  tooltip: tr('Quitar'),
                  onPressed: _misUnidades > 1 ? () => setState(() => _mis = _misUnidades - _pasoMis) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(cantidadSola(_misUnidades, esc)),
                IconButton(
                  tooltip: tr('Agregar'),
                  onPressed: () => setState(() => _mis = _misUnidades + _pasoMis),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Text(
              tr('El san queda con {cantidadTexto}: los {cantidadSola} del Excel y los tuyos.', {'cantidadTexto': cantidadTexto(_totalUnidades + _misUnidades, esc), 'cantidadSola': cantidadSola(_totalUnidades, esc)}),
              style: t.textTheme.bodyMedium,
            ),
          ),
        ],
      ],
      for (final FilaImportada f in _filas)
        if ((esc == 2 ? (f.unidades ?? 0) : (f.numeros ?? 0)) > 10 * esc)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(
                tr('A {nombre} le puse excepción: lleva más del máximo.', {'nombre': f.nombre}),
                style: t.textTheme.bodyMedium,
              ),
            ),
          ),
      if (_hayMedios)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Semantics(
            liveRegion: true,
            child: Text(tr('Este san lleva medio número.'), style: t.textTheme.bodyMedium),
          ),
        ),
      if (_errorMedios != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: ErrorConIcono(_errorMedios!),
        ),
      if (modoReal && _aMedida != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(textoAvisoAMedida(_aMedida!), style: t.textTheme.bodyLarge),
                TextButton(
                  onPressed: () => verFechasAMedida(context, _aMedida!),
                  child: Text(tr('Ver todas')),
                ),
              ],
            ),
          ),
        ),
      if (_corregidas > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.info_outline_rounded, size: 18, color: c.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _corregidas == 1
                        ? tr('Corregí 1 fecha que Excel guardó con el día y el mes al revés. Revísala.')
                        : tr('Corregí {corregidas} fechas que Excel guardó con el día y el mes al revés. Revísalas.', {'corregidas': _corregidas}),
                    style: t.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      if (_sinTelefono > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.info_outline_rounded, size: 18, color: c.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _sinTelefono == 1
                        ? tr('A 1 persona le falta el teléfono. Puedes seguir y ponerlo después: hace falta para terminar.')
                        : tr('A {sinTelefono} personas les falta el teléfono. Puedes seguir y ponerlos después: hacen falta para terminar.', {'sinTelefono': _sinTelefono}),
                    style: t.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      Grupo(
        sangria: 52,
        hijos: <Widget>[
          for (int i = 0; i < _filas.length; i++)
            Fila(
              inicio: Icon(
                problemas[i] != null ? Icons.error_outline_rounded : Icons.person_outline_rounded,
                color: problemas[i] != null ? col.error : c.onSurfaceVariant,
              ),
              titulo: _filas[i].nombre.isEmpty ? '—' : _filas[i].nombre,
              subtitulo: modoReal
                  ? textoFilaRevision(
                      unidades: _filas[i].unidades,
                      paga: _filas[i].unidades == null ? null : _filas[i].unidades! * valor ~/ 2,
                      fecha: _filas[i].fechaTexto.isEmpty
                          ? null
                          : (_filas[i].fecha == null ? _filas[i].fechaTexto : fechaConAnio(_filas[i].fecha!)),
                      telefono: _filas[i].telefono.isEmpty ? null : celularBonito(_filas[i].telefono),
                      cobranPorFecha: porFechaDeFilas(_filas),
                    )
                  : <String>[
                      if (_filas[i].telefono.isNotEmpty) celularBonito(_filas[i].telefono),
                      if (_filas[i].unidades != null)
                        tr('{cantidadTexto} · '
                            'cobra {pesos}', {'cantidadTexto': cantidadTexto(_filas[i].unidades!, 2), 'pesos': pesos(_filas[i].unidades! * valor * (k < 1 ? 1 : k) ~/ 2)}),
                      if (_filas[i].fechaTexto.isNotEmpty)
                        _filas[i].fecha == null ? _filas[i].fechaTexto : fechaConAnio(_filas[i].fecha!),
                    ].join(' · '),
              pie: problemas[i] == null
                  ? null
                  : Text(
                      problemas[i]!,
                      style: t.textTheme.labelMedium!
                          .copyWith(color: col.error, fontWeight: FontWeight.w600),
                    ),
              alTocar: () => _corregir(i),
            ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final List<String?> problemas = _problemas;
    final int malas = problemas.where((String? p) => p != null).length;
    final List<String> deFechas = _hayFechas ? problemasDeFechas(_filas) : <String>[];
    final bool puede =
        _filas.isNotEmpty && malas == 0 && deFechas.isEmpty && _errorMedios == null && !_yoPendiente;
    return Scaffold(
      appBar: AppBar(
        // F71: al pasar un san que ya empezó, la pantalla lo dice.
        title: Text(widget.migrar ? tr('Pasar tu san a MiSan') : tr('Traer desde Excel')),
        leading: BotonVolver('/nuevo'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          if (widget.migrar && modoReal && _filas.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(tr('Sube la lista de tu san que ya empezó.'),
                        style: estiloTitulo(26, altura: 1.15, color: t.colorScheme.onSurface)),
                  ),
                  const SizedBox(height: 8),
                  Text(tr('Después te pregunto lo que falte.'),
                      style: t.textTheme.bodyLarge!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ],
              ),
            )
          else if (widget.migrar)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(tr('Sube la lista de tu san que ya empezó. Después te pregunto lo que falte.'),
                  style: t.textTheme.bodyLarge!.copyWith(color: t.colorScheme.onSurfaceVariant)),
            ),
          if (modoReal) ...<Widget>[
            // G24: lo principal es elegir el archivo; la plantilla y el pegado van como texto.
            if (_filas.isEmpty && !_pegando)
              const Padding(padding: EdgeInsets.fromLTRB(16, 20, 16, 0), child: MuestraDeLista()),
            _subirReal(t),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: TextButton(
                  onPressed: () => setState(() => _pegando = !_pegando),
                  child: Text(_pegando ? tr('Ocultar el pegado') : tr('Pegar desde Excel')),
                ),
              ),
            ),
            if (_pegando) _pegar(t),
            if (widget.migrar && _filas.isEmpty) ...<Widget>[
              const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: Divider(height: 1)),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(tr('No le mandamos ningún mensaje a nadie por lo de antes.'),
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ),
            ],
          ] else ...<Widget>[
            SelectorSecciones(
              etiquetas: <String>[tr('Pegar'), tr('Subir archivo')],
              actual: _vista,
              alElegir: (int v) => setState(() => _vista = v),
            ),
            _modelo(t),
            if (_vista == 0) _pegar(t) else _subir(t),
          ],
          if (_filas.isNotEmpty) ..._vistaPrevia(t),
          for (final String d in deFechas)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: ErrorConIcono(d),
            ),
        ],
      ),
      bottomNavigationBar: _filas.isEmpty
          ? null
          : BarraInferior(
              hijos: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (malas > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            tr('Corrige {malas} {v1} para seguir.', {'malas': malas, 'v1': malas == 1 ? tr('fila') : tr('filas')}),
                            textAlign: TextAlign.center,
                            style: t.textTheme.labelMedium!
                                .copyWith(color: context.col.tintaSuave),
                          ),
                        ),
                      if (_yoPendiente && malas == 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            tr('Dinos si estás en la lista para seguir.'),
                            textAlign: TextAlign.center,
                            style: t.textTheme.labelMedium!.copyWith(color: context.col.tintaSuave),
                          ),
                        ),
                      FilledButton(
                        onPressed: puede ? _seguir : null,
                        child: Text(tr('Seguir')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// La hoja para corregir el nombre, el teléfono y los números de una fila.
class HojaCorregirFila extends StatefulWidget {
  const HojaCorregirFila({required this.fila});

  final FilaImportada fila;

  @override
  State<HojaCorregirFila> createState() => EstadoHojaCorregirFila();
}

class EstadoHojaCorregirFila extends State<HojaCorregirFila> {
  late final TextEditingController _nombre = TextEditingController(text: widget.fila.nombre);
  late final ControladorCelular _telefono = ControladorCelular(celular: widget.fila.telefono);
  late final TextEditingController _numeros =
      TextEditingController(text: widget.fila.cantidadEditable);
  late final TextEditingController _fecha = TextEditingController(text: widget.fila.fechaTexto);

  @override
  void dispose() {
    _nombre.dispose();
    _telefono.dispose();
    _numeros.dispose();
    _fecha.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(tr('Corregir esta fila'), style: t.textTheme.titleLarge),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nombre,
              textCapitalization: TextCapitalization.words,
              decoration: campo(tr('Nombre')),
            ),
            const SizedBox(height: 12),
            CampoCelular(
              controlador: _telefono,
              decoracion: campo(tr('Teléfono'),
                  errorText: _telefono.malo && _telefono.error ? _telefono.textoDeError : null),
              alCambiar: (String _) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _numeros,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: campo(tr('Números')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _fecha,
              decoration: campo(tr('Fecha de cobro (opcional)')),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(widget.fila.copiar(
                    nombre: _nombre.text.trim(),
                    telefono: _telefono.e164 ?? _telefono.text.trim(),
                    cantidad: leerCantidad(_numeros.text),
                    fechaTexto: _fecha.text.trim(),
                    sinTotal: true,
                  )),
              child: Text(tr('Guardar cambios')),
            ),
          ],
        ),
      ),
    );
  }
}

/// «2 números · paga RD$2,000 cada fecha · cobra el 17 ene 2027 y otra fecha que pone MiSan» y, en una segunda línea,
/// el teléfono. Quien lleva más de un número cobra en varias fechas: una es la del Excel y la otra la pone MiSan.
///
/// 0.34.0: con [cobranPorFecha] (en mitades, lo que cobra cada fecha según el Excel), quien no pasa de ahí cobra
/// en UNA fecha: «cobra el 24 dic 2026». La frase de dos fechas queda para quien de verdad pasa de lo que cobra
/// una fecha, o cuando todavía no se sabe.
String textoFilaRevision({int? unidades, int? paga, String? fecha, String? telefono, int? cobranPorFecha}) {
  final bool varios = unidades != null &&
      (cobranPorFecha != null ? unidades > cobranPorFecha : unidades >= 4); // unidades van en medios
  final String cobra = fecha == null
      ? tr('Se asigna sola')
      : (varios ? tr('cobra el {fecha} y otra fecha que pone MiSan', {'fecha': fecha}) : (cobranPorFecha != null ? tr('cobra el {fecha}', {'fecha': fecha}) : fecha));
  final String primera = <String>[
    if (unidades != null) cantidadTexto(unidades, 2),
    if (paga != null) tr('paga {pesos} cada fecha', {'pesos': pesos(paga)}),
    cobra,
  ].join(' · ');
  return telefono == null ? primera : '$primera\n$telefono';
}

/// «Tu lista trae 10 fechas que no siguen un calendario parejo. El san se crea con esas mismas fechas: 17 dic 2026,
/// 24 dic 2026, 12 ene 2027… (ver todas).»
String textoAvisoAMedida(List<DateTime> fechas) {
  final List<String> tres = <String>[for (final DateTime d in fechas.take(3)) fechaConAnio(d)];
  return tr('Tu lista trae {fechas} fechas que no siguen un calendario parejo. El san se crea con esas mismas '
      'fechas: {tres}{v1} (ver todas).', {'fechas': fechas.length, 'tres': tres.join(', '), 'v1': fechas.length > 3 ? '…' : '.'});
}

/// La hoja con la lista numerada de las fechas a la medida (solo lectura).
/// La lista de las fechas a la medida. 0.34.1 (quien recibe una invitación): con [suyas] la fila de la fecha en que
/// cobra va en negrita y con el color de «Tu cobro» («2. jueves 24 dic 2026 · tú cobras RD$50,000», con [monto]);
/// con [puso] (nombre corto de quien organiza) en vez de «usa el lápiz en Armar» dice «Las fechas las puso …».
Future<void> verFechasAMedida(BuildContext context, List<DateTime> fechas,
        {List<DateTime> suyas = const <DateTime>[], String? monto, String? puso}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) {
        final ThemeData t = Theme.of(hoja);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(tr('Las {fechas} fechas del san', {'fechas': fechas.length}), style: t.textTheme.titleLarge),
              ),
              const SizedBox(height: 8),
              for (int i = 0; i < fechas.length; i++)
                Builder(builder: (BuildContext _) {
                  final bool mia = suyas.any((DateTime x) => x.year == fechas[i].year && x.month == fechas[i].month && x.day == fechas[i].day);
                  final String base = '${i + 1}. ${fechaCorta(fechas[i])} ${fechas[i].year}';
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      mia ? tr('{base} · tú cobras{v1}', {'base': base, 'v1': monto == null ? '' : ' $monto'}) : base,
                      style: mia
                          ? t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w700, color: hoja.col.secundario)
                          : t.textTheme.bodyLarge,
                    ),
                  );
                }),
              const SizedBox(height: 8),
              Text(puso == null ? tr('Para mover una fecha, usa el lápiz en Armar.') : tr('Las fechas las puso {conPunto}', {'conPunto': conPunto(puso)}),
                  style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
            ],
          ),
        );
      },
    );
