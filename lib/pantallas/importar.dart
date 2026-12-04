import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../archivos/archivos.dart';
import '../datos.dart';
import '../excel.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/boton_demo.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import '../widgets/plus.dart';
import '../widgets/registro.dart';
import '../widgets/selector_secciones.dart';
import 'numeros.dart';

/// El ejemplo de «Demo: usar un ejemplo», separado por tabuladores. Tiene dos problemas: el
/// teléfono de Anderson y el total de Luis.
const String ejemploExcel = 'Nombre\tTeléfono\tNúmeros\tTotal\tFecha\n'
    'Marisol Cabrera\t809-555-0141\t5\t5000\t27/01/2027\n'
    'Johan Tejeda\t829-555-0142\t5\t5000\t27/01/2027\n'
    'Domingo Báez\t849-555-0143\t4\t4000\t27/02/2027\n'
    'Katherine Ventura\t809-555-0144\t3\t3000\t27/02/2027\n'
    'Anderson Vólquez\t809-555-014\t3\t3000\t27/02/2027\n'
    'Esmeralda Cruz\t829-555-0146\t6\t6000\t27/03/2027\n'
    'Luis Rodríguez\t809-555-0147\t4\t5000\t27/03/2027';

/// «Traer desde Excel»: pegar las columnas o subir un CSV, revisar y crear el san.
class PantallaImportar extends StatefulWidget {
  const PantallaImportar({super.key});

  @override
  State<PantallaImportar> createState() => _EstadoPantallaImportar();
}

class _EstadoPantallaImportar extends State<PantallaImportar> {
  final TextEditingController _texto = TextEditingController();
  final TextEditingController _valorCtl = TextEditingController(text: '1000');
  int _vista = 0;
  List<FilaImportada> _filas = <FilaImportada>[];
  String? _archivo;

  @override
  void initState() {
    super.initState();
    // Por enlace directo sin Plus, primero la hoja de Plus: «Ahora no» vuelve atrás.
    if (!estado.plusEn('nuevo')) {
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

  void _leerPegado() => setState(() => _filas = leerTabla(_texto.text).filas);

  Future<void> _elegir() async {
    final ArchivoElegido? a = await elegirArchivoCsv();
    if (a == null || !mounted) return;
    final List<FilaImportada> filas = leerTabla(a.contenido).filas;
    setState(() {
      _filas = filas;
      _archivo = '${a.nombre} · ${filas.length} ${filas.length == 1 ? 'fila' : 'filas'}';
    });
  }

  bool get _hayFechas => _filas.any((FilaImportada f) => f.fechaTexto.trim().isNotEmpty);

  int? get _inferido => valorDeFilas(_filas);

  int get _valor {
    final int v = _inferido ?? (int.tryParse(_valorCtl.text.trim()) ?? 0);
    return v <= 0 ? 1000 : v;
  }

  List<String?> get _problemas => <String?>[
        for (final FilaImportada f in _filas)
          problemaDeFila(f, _valor, hayFechas: _hayFechas),
      ];

  Future<void> _corregir(int i) async {
    final FilaImportada? nueva = await showModalBottomSheet<FilaImportada>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaCorregir(fila: _filas[i]),
    );
    if (nueva == null || !mounted) return;
    setState(() => _filas = <FilaImportada>[..._filas]..[i] = nueva);
  }

  void _crear() {
    final San san = sanDeImportacion(_filas, _valor);
    final NavigatorState nav = Navigator.of(context);
    if (san.fechasFijas != null) {
      nav.pushReplacement(
        MaterialPageRoute<void>(
          settings: RouteSettings(name: '/san/${san.id}'),
          builder: (BuildContext _) => PantallaSanNumeros(san: san),
        ),
      );
    } else {
      nav.pushReplacementNamed('/asignar', arguments: san);
    }
  }

  Widget _pegar(ThemeData t) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Copia las columnas en Excel o Google Sheets (con los títulos) y pégalas aquí.',
            style: t.textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _texto,
            minLines: 4,
            maxLines: 8,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(
              hintText: 'Nombre · Teléfono · Números · Total · Fecha',
              alignLabelWithHint: true,
            ),
            onChanged: (String _) => _leerPegado(),
          ),
          const SizedBox(height: 12),
          BotonDemo(
            texto: 'Demo: usar un ejemplo',
            alTocar: () {
              _texto.text = ejemploExcel;
              _leerPegado();
            },
          ),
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
          Text('Guarda tu Excel como CSV y súbelo.', style: t.textTheme.bodyLarge),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _elegir, child: const Text('Elegir archivo')),
          if (_archivo != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(_archivo!, style: t.textTheme.bodyMedium),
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
    final int total = _filas.fold(0, (int a, FilaImportada f) => a + (f.numeros ?? 0));
    final int k = _hayFechas
        ? <DateTime>{
            for (final FilaImportada f in _filas)
              if (f.fecha != null) f.fecha!
          }.length
        : (total <= 0 ? 0 : total ~/ tamanoDeFecha(total));
    return <Widget>[
      if (_inferido == null) ...<Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Semantics(
            header: true,
            child: Text('¿Cuánto vale cada número?', style: t.textTheme.titleMedium),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            controller: _valorCtl,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
            decoration: campo('Valor del número (RD\$)'),
            onChanged: (String _) => setState(() {}),
          ),
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Semantics(
          liveRegion: true,
          child: Text(
            '${_filas.length} ${_filas.length == 1 ? 'persona' : 'personas'} · $total números · '
            '$k ${k == 1 ? 'fecha' : 'fechas'} · ${rd(valor)} el número',
            style: t.textTheme.titleMedium,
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
              subtitulo: <String>[
                if (_filas[i].telefono.isNotEmpty) _filas[i].telefonoOk ?? _filas[i].telefono,
                if (_filas[i].numeros != null)
                  '${_filas[i].numeros} ${_filas[i].numeros == 1 ? 'número' : 'números'} · '
                      '${rd(_filas[i].numeros! * valor)}',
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
    final bool puede = _filas.isNotEmpty && malas == 0 && deFechas.isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Traer desde Excel'),
        leading: BotonVolver('/nuevo'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          SelectorSecciones(
            etiquetas: const <String>['Pegar', 'Subir CSV'],
            actual: _vista,
            alElegir: (int v) => setState(() => _vista = v),
          ),
          if (_vista == 0) _pegar(t) else _subir(t),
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
                            'Corrige $malas ${malas == 1 ? 'fila' : 'filas'} para seguir.',
                            textAlign: TextAlign.center,
                            style: t.textTheme.labelMedium!
                                .copyWith(color: context.col.tintaSuave),
                          ),
                        ),
                      FilledButton(
                        onPressed: puede ? _crear : null,
                        child: const Text('Crear el san'),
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
class _HojaCorregir extends StatefulWidget {
  const _HojaCorregir({required this.fila});

  final FilaImportada fila;

  @override
  State<_HojaCorregir> createState() => _EstadoHojaCorregir();
}

class _EstadoHojaCorregir extends State<_HojaCorregir> {
  late final TextEditingController _nombre = TextEditingController(text: widget.fila.nombre);
  late final TextEditingController _telefono =
      TextEditingController(text: widget.fila.telefono);
  late final TextEditingController _numeros =
      TextEditingController(text: widget.fila.numeros?.toString() ?? '');

  @override
  void dispose() {
    _nombre.dispose();
    _telefono.dispose();
    _numeros.dispose();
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
              child: Text('Corregir esta fila', style: t.textTheme.titleLarge),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nombre,
              textCapitalization: TextCapitalization.words,
              decoration: campo('Nombre'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _telefono,
              keyboardType: TextInputType.phone,
              decoration: campo('Teléfono'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _numeros,
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
              decoration: campo('Números'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(widget.fila.copiar(
                    nombre: _nombre.text.trim(),
                    telefono: _telefono.text.trim(),
                    numeros: int.tryParse(_numeros.text.trim()),
                    sinTotal: true,
                  )),
              child: const Text('Guardar cambios'),
            ),
          ],
        ),
      ),
    );
  }
}
