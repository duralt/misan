import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../tema.dart';

/// Copia la [clave] del sorteo y lo avisa.
void copiarClaveDeSorteo(BuildContext context, String clave) {
  Clipboard.setData(ClipboardData(text: clave));
  avisar(context, 'Clave copiada');
}

/// Hoja «Cómo se comprueba»: la clave, la frase, las cifras y «Repetir el sorteo». Quien solo mira
/// (una persona del san) puede ver la clave y repetir el sorteo, pero no cambia nada.
Future<void> mostrarComoSeComprueba(
  BuildContext context, {
  required String clave,
  required String cifras,
  required RepeticionSorteo Function() repetir,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaComprobar(clave: clave, cifras: cifras, repetir: repetir),
  );
}

class _HojaComprobar extends StatefulWidget {
  const _HojaComprobar({required this.clave, required this.cifras, required this.repetir});

  final String clave;
  final String cifras;
  final RepeticionSorteo Function() repetir;

  @override
  State<_HojaComprobar> createState() => _EstadoHojaComprobar();
}

class _EstadoHojaComprobar extends State<_HojaComprobar> {
  bool _copiada = false;
  RepeticionSorteo? _resultado;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final RepeticionSorteo? r = _resultado;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(header: true, child: Text('Cómo se comprueba', style: t.textTheme.titleLarge)),
            const SizedBox(height: 16),
            Text('Clave del sorteo',
                style: t.textTheme.labelLarge!.copyWith(color: c.onSurfaceVariant)),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(widget.clave,
                      style: t.textTheme.headlineSmall!.copyWith(fontFamily: familiaLetra)),
                ),
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: widget.clave));
                    setState(() => _copiada = true);
                  },
                  child: const Text('Copiar'),
                ),
              ],
            ),
            if (_copiada)
              Text('Clave copiada',
                  style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: 12),
            Text(
              'Con esta clave y la misma lista, el sorteo siempre sale igual. Nadie puede cambiarlo sin que se note.',
              style: t.textTheme.bodyLarge,
            ),
            const SizedBox(height: 12),
            Text(widget.cifras,
                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => setState(() => _resultado = widget.repetir()),
              child: const Text('Repetir el sorteo'),
            ),
            if (r != null) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(r.saleIgual ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                      color: r.saleIgual ? c.primary : c.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text(r.texto, style: t.textTheme.bodyLarge)),
                ],
              ),
              if (!r.saleIgual)
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 32),
                  child: Text(r.movidos.join(', '),
                      style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Entendido'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Las cifras de la hoja: «Se sortearon 12 personas · 15 pidieron su turno y no entraron al sorteo.»
String cifrasDelSorteo(int sorteadas, int pidieron) {
  final String a = 'Se sortearon $sorteadas ${sorteadas == 1 ? 'persona' : 'personas'}';
  if (pidieron == 0) return '$a.';
  return '$a · $pidieron ${pidieron == 1 ? 'pidió su turno y no entró' : 'pidieron su turno y no entraron'} al sorteo.';
}

/// «Repetir el sorteo» de un san por turnos: el orden que da la clave con los mismos nombres
/// contra el orden que hay hoy.
RepeticionSorteo repetirOrdenDeTurnos(San san, String clave) {
  final List<Turno> hoy = <Turno>[...san.turnos]..sort((Turno a, Turno b) => a.numero.compareTo(b.numero));
  final List<String> sale = ordenPorSorteo(<String>[for (final Turno t in hoy) t.miembro.nombre], clave);
  final List<String> movidos = <String>[];
  for (int i = 0; i < hoy.length; i++) {
    if (sale[i] != hoy[i].miembro.nombre) movidos.add(hoy[i].miembro.corto);
  }
  return RepeticionSorteo(hoy.length, hoy.length - movidos.length, movidos);
}

/// «Repetir el sorteo» de un san por números sin lista guardada: el reparto que da la clave con las
/// mismas personas contra lo que cobra cada una hoy.
RepeticionSorteo repetirReparto(San san, String clave) {
  final List<List<Cobro>> hoy = san.cobros;
  final List<List<Cobro>> sale = repartirCobros(
    gente: san.participaciones,
    fechas: san.nFechas,
    porFecha: san.numerosPorFecha,
    clave: clave,
  );
  Map<String, int> fechas(List<List<Cobro>> r) => <String, int>{
        for (int f = 0; f < r.length; f++)
          for (final Cobro c in r[f]) c.miembro.nombre: f,
      };
  final Map<String, int> a = fechas(hoy);
  final Map<String, int> b = fechas(sale);
  final List<String> movidos = <String>[
    for (final Participacion p in san.participaciones)
      if (a[p.miembro.nombre] != b[p.miembro.nombre]) p.miembro.corto,
  ];
  final int total = san.participaciones.length;
  return RepeticionSorteo(total, total - movidos.length, movidos);
}
