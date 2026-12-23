import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calculadora.dart';
import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import '../widgets/registro.dart' show ErrorConIcono;
import '../widgets/seleccion.dart';
import '../widgets/selector_moneda.dart';

/// Calculadora del san: se prueban los números antes de crear uno. No llama al servidor ni guarda nada.
class PantallaCalculadora extends StatefulWidget {
  const PantallaCalculadora({super.key, this.primerCobroInicial});

  /// Solo para pruebas; sin él, el primer cobro empieza dentro de una semana.
  final DateTime? primerCobroInicial;

  @override
  State<PantallaCalculadora> createState() => _EstadoCalculadora();
}

class _EstadoCalculadora extends State<PantallaCalculadora> {
  final TextEditingController _numeros = TextEditingController(text: '10');
  final TextEditingController _cuota = TextEditingController(text: '1000');
  Frecuencia _frecuencia = Frecuencia.mensual;
  late DateTime _primero;
  int _comision = 0;
  Moneda _moneda = Moneda.dop;
  bool _todas = false;
  bool _yendo = false;

  @override
  void initState() {
    super.initState();
    final DateTime base = widget.primerCobroInicial ?? hoy.add(const Duration(days: 7));
    _primero = DateTime(base.year, base.month, base.day);
  }

  @override
  void dispose() {
    _numeros.dispose();
    _cuota.dispose();
    super.dispose();
  }

  int? get _n => int.tryParse(_numeros.text.trim());
  int? get _c => int.tryParse(_cuota.text.trim());

  Future<void> _elegirFecha() async {
    final DateTime? d = await showDatePicker(
      context: context,
      initialDate: _primero,
      firstDate: DateTime(hoy.year, hoy.month, hoy.day),
      lastDate: DateTime(hoy.year + 3, 12, 31),
    );
    if (d != null && mounted) setState(() => _primero = d);
  }

  Future<void> _crear(DatosCalculadora d) async {
    if (_yendo) return;
    _yendo = true;
    try {
      await Navigator.of(context).pushNamed('/nuevo', arguments: d);
    } finally {
      _yendo = false;
    }
  }

  Widget _dato(ThemeData t, String rotulo, String valor, [String? nota]) {
    // Los montos van como renglones (rótulo a la izquierda, cifra a la derecha en Plex tabular), no como cifra
    // grande con etiqueta; lo que no es dinero («10 fechas: del …») queda en dos líneas.
    final bool esDinero = Moneda.values.any((Moneda m) => valor.startsWith(m.simbolo));
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: esDinero
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: Text(rotulo, style: t.textTheme.bodyLarge)),
                    Text(
                      valor,
                      style: t.textTheme.bodyLarge!.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                if (nota != null)
                  Text(nota, style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(rotulo, style: t.textTheme.bodyLarge),
                Text(valor, style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
                if (nota != null) Text(nota, style: t.textTheme.bodyMedium),
              ],
            ),
    );
  }

  /// Un renglón de «Las cuentas al cobrar»: el rótulo a la izquierda y el monto a la derecha, en cifras tabulares.
  Widget _renglonCuenta(ThemeData t, String rotulo, int monto, {bool resta = false, bool fuerte = false}) {
    final TextStyle base = fuerte ? t.textTheme.titleMedium! : t.textTheme.bodyLarge!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(rotulo, style: base)),
          Text(
            resta ? '− ${_moneda.escribe(monto)}' : _moneda.escribe(monto),
            style: base.copyWith(
              fontWeight: fuerte ? FontWeight.w700 : FontWeight.w500,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  /// «Las cuentas al cobrar»: Tu turno, menos tu cuota, menos la comisión y lo que te llega (una sola cifra manda).
  List<Widget> _cuentasAlCobrar(ThemeData t, ResultadoCalculadora r) {
    return <Widget>[
      Semantics(header: true, child: Text(tr('Las cuentas al cobrar'), style: t.textTheme.titleMedium)),
      const SizedBox(height: 4),
      _renglonCuenta(t, tr('Tu turno'), r.turno),
      _renglonCuenta(t, tr('Menos tu cuota de esa fecha'), r.cuotaDeEsaFecha, resta: true),
      if (r.hayComision) _renglonCuenta(t, tr('Menos la comisión'), r.comisionPorFecha, resta: true),
      const Divider(height: 12),
      _renglonCuenta(t, tr('Te llegan'), r.teLlegan, fuerte: true),
      if (r.hayComision)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            tr('Quien organiza no cobra comisión en su propio turno: '
            '{dinero} × {v1} = {dinero2}.', {'dinero': _moneda.escribe(r.comisionPorFecha), 'v1': r.san.participantes - 1, 'dinero2': _moneda.escribe(r.comisionTotal)}),
            style: t.textTheme.bodyMedium!.copyWith(color: context.col.tintaSuave),
          ),
        ),
      const SizedBox(height: 14),
    ];
  }

  List<Widget> _resultados(ThemeData t, DatosCalculadora d) {
    final ResultadoCalculadora r = ResultadoCalculadora(d);
    final List<DateTime> fechas = r.fechas;
    final List<DateTime> vistas = _todas || fechas.length <= 6 ? fechas : fechas.take(6).toList();
    return <Widget>[
      _dato(t, tr('En cada fecha se recoge'), _moneda.escribe(r.seRecoge)),
      ..._cuentasAlCobrar(t, r),
      _dato(t, tr('Cada persona aporta en total'), _moneda.escribe(r.aporteTotal), tr('{numeros} cuotas de {dinero}', {'numeros': d.numeros, 'dinero': _moneda.escribe(d.cuota)})),
      _dato(t, tr('Dura'),
          tr('{fechas} fechas: del {fechaConAnio} al {fechaConAnio2}', {'fechas': fechas.length, 'fechaConAnio': fechaConAnio(fechas.first), 'fechaConAnio2': fechaConAnio(fechas.last)})),
      Semantics(header: true, child: Text(tr('Calendario de cobros'), style: t.textTheme.titleMedium)),
      const SizedBox(height: 8),
      for (int i = 0; i < vistas.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(tr('Turno {v1} · {fechaConAnio}', {'v1': i + 1, 'fechaConAnio': fechaConAnio(vistas[i])}), style: t.textTheme.bodyLarge),
        ),
      if (fechas.length > 6 && !_todas)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: () => setState(() => _todas = true), child: Text(tr('Ver todas'))),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final String? error = errorDeCalculadora(_n, _c, moneda: _moneda);
    final DatosCalculadora? datos = error != null
        ? null
        : DatosCalculadora(
            numeros: _n!, cuota: _c!, frecuencia: _frecuencia, primerCobro: _primero, comision: _comision, moneda: _moneda);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Calculadora de san')), leading: const BotonVolver('/inicio')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          Text(tr('Prueba los números antes de crear un san. Nada de esto se guarda.'), style: t.textTheme.bodyMedium),
          const SizedBox(height: 16),
          TextField(
            controller: _numeros,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
            decoration: campo(tr('¿Cuántos números?')),
            onChanged: (String _) => setState(() => _todas = false),
          ),
          const SizedBox(height: 12),
          SelectorMoneda(moneda: _moneda, alCambiar: (Moneda m) => setState(() => _moneda = m)),
          const SizedBox(height: 12),
          TextField(
            controller: _cuota,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
            decoration: campo(tr('Cuota por número en {simbolo}', {'simbolo': _moneda.simbolo})),
            onChanged: (String _) => setState(() {}),
          ),
          const SizedBox(height: 16),
          SegmentedButton<Frecuencia>(
            segments: <ButtonSegment<Frecuencia>>[
              ButtonSegment<Frecuencia>(value: Frecuencia.semanal, label: Text(tr('Semanal'))),
              ButtonSegment<Frecuencia>(value: Frecuencia.quincenal, label: Text(tr('Quincenal'))),
              ButtonSegment<Frecuencia>(value: Frecuencia.mensual, label: Text(tr('Mensual'))),
            ],
            selected: <Frecuencia>{_frecuencia},
            onSelectionChanged: (Set<Frecuencia> s) => setState(() => _frecuencia = s.first),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _elegirFecha,
            icon: const Icon(Icons.event_rounded),
            label: Text(tr('Primer cobro: {fechaConAnio}', {'fechaConAnio': fechaConAnio(_primero)})),
          ),
          Grupo(
            margen: const EdgeInsets.only(top: 12),
            hijos: <Widget>[
              Fila(
                titulo: tr('Comisión de cada entrega (%)'),
                fin: PasoContador(valor: _comision, minimo: 0, maximo: 10, alCambiar: (int v) => setState(() => _comision = v)),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (error != null)
            ErrorConIcono(error)
          else ...<Widget>[
            ..._resultados(t, datos!),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => _crear(datos), child: Text(tr('Crear un san con estos datos'))),
          ],
        ],
      ),
    );
  }
}
