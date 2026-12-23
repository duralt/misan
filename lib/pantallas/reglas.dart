import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import 'comprobar.dart';

/// Hoja «Cómo funciona este san».
/// [general]: la página «Cómo funciona un san», con todas las modalidades.
Future<void> mostrarReglas(BuildContext context, San san, {bool general = false}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaReglas(san: san, general: general),
  );
}

String _gracia(San san) {
  if (san.gracia == 0) {
    return tr('Sin días de gracia: si alguien no paga el sábado, queda atrasado.');
  }
  final int g = san.gracia;
  if (san.frecuencia != 'quincenal') {
    return tr('Hay {g} días de gracia: si alguien no paga a los {g} días del sábado, queda atrasado.', {'g': g});
  }
  // Los límites salen de los días de gracia: el 15 + g, y el 30 + g (ya en el mes siguiente).
  return tr('Hay {g} días de gracia: si alguien no paga para el {v1}, queda atrasado. '
      'Para la cuota del 30, para el {g}.', {'g': g, 'v1': 15 + g});
}

class _HojaReglas extends StatelessWidget {
  const _HojaReglas({required this.san, this.general = false});

  final San san;
  final bool general;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final bool quincenal = san.frecuencia == 'quincenal';
    final List<String> reglas = <String>[
      quincenal
          ? tr('Cada quincena, el 15 y el 30, cada miembro aporta {dinero}.', {'dinero': san.dinero(san.cuota)})
          : tr('Cada sábado, cada miembro aporta {dinero}.', {'dinero': san.dinero(san.cuota)}),
      tr('En cada fecha, el turno que toca recibe {dinero}.', {'dinero': san.dinero(san.entrega)}),
      san.seRifa
          ? tr('El orden no se decide al empezar: en cada entrega se rifa entre los que faltan por cobrar.')
          : tr('El orden de los turnos se acordó al empezar. Dos miembros pueden cambiarlo si quien administra lo aprueba.'),
      tr('MiSan no mueve dinero: cada quien transfiere a la cuenta de quien recibe, y quien recibe confirma.'),
      if (san.gananciaPct == 0)
        tr('Sin comisión: nadie cobra comisión.')
      else ...<String>[
        tr('Comisión de quien organiza: {comisionPct} % de cada entrega.', {'comisionPct': san.gananciaPct}),
        DesgloseCobro.notaGanancia,
      ],
      _gracia(san),
    ];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(tr('¿Cómo funciona este san?'), style: t.textTheme.titleLarge),
            const SizedBox(height: 16),
            for (int i = 0; i < reglas.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 28,
                      child: Text('${i + 1}.', style: t.textTheme.titleMedium),
                    ),
                    Expanded(child: Text(reglas[i], style: t.textTheme.bodyLarge)),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Semantics(
              header: true,
              child: Text(tr('Sanes por números'), style: t.textTheme.titleMedium),
            ),
            const SizedBox(height: 8),
            Text(
              tr('En un san por números, cada quien lleva los números que quiera y cada número tiene un valor fijo. '
              'Con 4 números de RD\$1,000 durante 10 meses, pagas RD\$4,000 cada fecha. Si cobras los 4 el mismo día, '
              'tu turno es de RD\$40,000 y te llegan RD\$36,000: tu propia cuota de esa fecha no se paga a ti misma.'),
              style: t.textTheme.bodyLarge,
            ),
            const SizedBox(height: 8),
            Text(
              tr('En una misma fecha pueden cobrar varias personas hasta completar lo que se recogió: por ejemplo, '
              'RD\$100,000 entre tres personas, 40,000 + 40,000 + 20,000. MiSan arma solo quién le paga a quién.'),
              style: t.textTheme.bodyLarge,
            ),
            if (san.seRifa || general) ...<Widget>[
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(tr('Rifa en cada entrega'), style: t.textTheme.titleMedium),
              ),
              const SizedBox(height: 8),
              Text(
                tr('En un san que se rifa en cada entrega no hay orden fijo: hay una bolsa con un boleto por número '
                'y, en cada entrega, se rifa entre los que faltan por cobrar. Quien sale queda tachado hasta que todos hayan cobrado.'),
                style: t.textTheme.bodyLarge,
              ),
              const SizedBox(height: 8),
              Text(
                tr('Se rifa cuando se reúne el dinero (todos le pagan a quien organiza, que le entrega al que salió) '
                'o unos días antes de cada fecha (cada quien le paga directo al que salió).'),
                style: t.textTheme.bodyLarge,
              ),
              const SizedBox(height: 8),
              Text(
                tr('La rifa no se repite ni se deshace: queda en la libreta. Con la clave de la rifa, cualquiera puede comprobarla. '
                'Si se rifa con papelito, queda anotado quién lo anotó.'),
                style: t.textTheme.bodyLarge,
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(tr('Entendido')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hoja «Cómo se eligió el orden».
Future<void> mostrarOrden(BuildContext context, San san) {
  final String? clave = san.clave;
  if (san.orden == OrdenSan.sorteo && clave != null) {
    // Con sorteo en la app, la hoja es «Cómo se comprueba»: la clave y «Repetir el sorteo».
    return mostrarComoSeComprueba(
      context,
      clave: clave,
      cifras: cifrasDelSorteo(san.turnos.length, 0),
      repetir: () => repetirOrdenDeTurnos(san, clave),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaOrden(san: san),
  );
}

class _HojaOrden extends StatefulWidget {
  const _HojaOrden({required this.san});

  final San san;

  @override
  State<_HojaOrden> createState() => _EstadoHojaOrden();
}

class _EstadoHojaOrden extends State<_HojaOrden> {
  bool _copiada = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = widget.san;
    final String? clave = san.clave;
    final bool sorteo = san.orden == OrdenSan.sorteo && clave != null;
    final List<Widget> cuerpo = <Widget>[];
    if (sorteo) {
      cuerpo.addAll(<Widget>[
        Text(tr('{ordenPor} hizo el sorteo en la app el {ordenFecha}.', {'ordenPor': san.ordenPor, 'ordenFecha': san.ordenFecha}),
            style: t.textTheme.bodyLarge),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: Text(clave, style: t.textTheme.titleLarge!.copyWith(fontFamily: familiaLetra)),
            ),
            IconButton(
              icon: Icon(_copiada ? Icons.check_rounded : Icons.copy_rounded),
              tooltip: tr('Copiar clave'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: clave));
                setState(() => _copiada = true);
              },
            ),
          ],
        ),
        if (_copiada)
          Text(tr('Clave copiada'),
              style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
        const SizedBox(height: 12),
        Text(
          tr('Con esta clave, el sorteo siempre da el mismo orden. Cualquiera puede repetirlo para comprobar que nadie lo cambió.'),
          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        ),
      ]);
    } else {
      cuerpo.add(Text(
        tr('{ordenPor} sacó los papelitos en persona el {ordenFecha} y anotó el orden que salió.', {'ordenPor': san.ordenPor, 'ordenFecha': san.ordenFecha}),
        style: t.textTheme.bodyLarge,
      ));
    }
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(tr('¿Cómo se eligió el orden?'), style: t.textTheme.titleLarge),
            const SizedBox(height: 16),
            ...cuerpo,
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(tr('Entendido')),
            ),
          ],
        ),
      ),
    );
  }
}
