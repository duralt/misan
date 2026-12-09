import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calculadora.dart';
import '../datos.dart';
import '../tema.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import '../widgets/registro.dart' show ErrorConIcono;
import '../widgets/seleccion.dart';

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
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(rotulo, style: t.textTheme.labelLarge!.copyWith(color: t.colorScheme.onSurfaceVariant)),
          Text(valor, style: t.textTheme.titleLarge),
          if (nota != null) Text(nota, style: t.textTheme.bodyMedium),
        ],
      ),
    );
  }

  List<Widget> _resultados(ThemeData t, DatosCalculadora d) {
    final ResultadoCalculadora r = ResultadoCalculadora(d);
    final List<DateTime> fechas = r.fechas;
    final List<DateTime> vistas = _todas || fechas.length <= 6 ? fechas : fechas.take(6).toList();
    return <Widget>[
      _dato(t, 'En cada fecha se recoge', rd(r.seRecoge)),
      _dato(t, 'Quien cobra recibe', rd(r.cobraRecibe), 'Su propia cuota no se la paga a sí mismo.'),
      if (r.hayComision) ...<Widget>[
        _dato(t, 'Comisión de quien organiza',
            '${rd(r.comisionPorFecha)} por fecha · ${rd(r.comisionTotal)} en todo el san'),
        _dato(t, 'Quien cobra se queda con', rd(r.seQueda)),
      ],
      _dato(t, 'Cada persona aporta en total', rd(r.aporteTotal), '${d.numeros} cuotas de ${rd(d.cuota)}'),
      _dato(t, 'Dura',
          '${fechas.length} fechas: del ${fechaConAnio(fechas.first)} al ${fechaConAnio(fechas.last)}'),
      Semantics(header: true, child: Text('Calendario de cobros', style: t.textTheme.titleMedium)),
      const SizedBox(height: 8),
      for (int i = 0; i < vistas.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text('Turno ${i + 1} · ${fechaConAnio(vistas[i])}', style: t.textTheme.bodyLarge),
        ),
      if (fechas.length > 6 && !_todas)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: () => setState(() => _todas = true), child: const Text('Ver todas')),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final String? error = errorDeCalculadora(_n, _c);
    final DatosCalculadora? datos = error != null
        ? null
        : DatosCalculadora(
            numeros: _n!, cuota: _c!, frecuencia: _frecuencia, primerCobro: _primero, comision: _comision);
    return Scaffold(
      appBar: AppBar(title: const Text('Calculadora de san'), leading: const BotonVolver('/inicio')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          Text('Prueba los números antes de crear un san. Nada de esto se guarda.', style: t.textTheme.bodyMedium),
          const SizedBox(height: 16),
          TextField(
            controller: _numeros,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
            decoration: campo('Cuántos números'),
            onChanged: (String _) => setState(() => _todas = false),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _cuota,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
            decoration: campo('Cuota por número en RD\$'),
            onChanged: (String _) => setState(() {}),
          ),
          const SizedBox(height: 16),
          SegmentedButton<Frecuencia>(
            segments: const <ButtonSegment<Frecuencia>>[
              ButtonSegment<Frecuencia>(value: Frecuencia.semanal, label: Text('Semanal')),
              ButtonSegment<Frecuencia>(value: Frecuencia.quincenal, label: Text('Quincenal')),
              ButtonSegment<Frecuencia>(value: Frecuencia.mensual, label: Text('Mensual')),
            ],
            selected: <Frecuencia>{_frecuencia},
            onSelectionChanged: (Set<Frecuencia> s) => setState(() => _frecuencia = s.first),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _elegirFecha,
            icon: const Icon(Icons.event_rounded),
            label: Text('Primer cobro: ${fechaConAnio(_primero)}'),
          ),
          Grupo(
            margen: const EdgeInsets.only(top: 12),
            hijos: <Widget>[
              Fila(
                titulo: 'Comisión de cada entrega (%)',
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
            FilledButton(onPressed: () => _crear(datos), child: const Text('Crear un san con estos datos')),
          ],
        ],
      ),
    );
  }
}
