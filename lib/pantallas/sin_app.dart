import '../widgets/abrir_una_vez.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../datos.dart';
import '../paises.dart' show urlWhatsApp;
import '../real/acciones_reales.dart';
import '../real/pagos_reales.dart';
import '../real/sanes_reales.dart';
import '../servidor/modo.dart';
import '../servidor/servidor.dart';
import '../tema.dart';
import 'real/gestion_san_real.dart' show corregirNombreDePersonaReal;
import 'real/pagos_real.dart' show cuotaPorFechaReal, cuotaRealDe, fechaIdReal;

// Personas «sin la app»: quien organiza las agrega, las lleva, anota por ellas y les avisa. Lo mismo
// en la maqueta (estado local y libro) y en la versión conectada (lo que dice el servidor).

/// «Cobra por {quien organiza}»: el dinero de una persona sin la app pasa por quien organiza.
String cobraPorTexto(San san) => 'Cobra por ${san.organizadora.corto}';

/// La etiqueta de una persona sin la app (con «la llevas tú» para quien organiza), o nula.
String? etiquetaSinApp(San san, Miembro m) {
  if (!esSinApp(san, m)) return null;
  return puedeOrganizar(san) ? 'Sin la app · la llevas tú' : 'Sin la app';
}

/// La primera fecha en que cobra [m] en [san], o nula.
DateTime? _fechaDeCobro(San san, Miembro m) {
  for (int i = 0; i < san.cobros.length && i < san.fechasCobro.length; i++) {
    if (san.cobros[i].any((Cobro c) => c.miembro == m)) return san.fechasCobro[i];
  }
  return null;
}

String _cada(San san) => switch (san.calendario?.frecuencia) {
      Frecuencia.semanal => tr('semana'),
      Frecuencia.quincenal => tr('quincena'),
      _ => tr('mes'),
    };

/// Lo que [m] pone por fecha: en la maqueta, la cuenta de la muestra; conectado, lo del servidor.
int? _cuotaDe(San san, Miembro m) => modoReal ? cuotaPorFechaReal(san, m) : san.cuotaDe(m);

/// El texto de «Avísale».
String textoAvisale(San san, Miembro m) {
  final DateTime? f = _fechaDeCobro(san, m);
  final int? cuota = _cuotaDe(san, m);
  final String cobro = f == null ? 'te toca cobrar cuando salga tu fecha' : 'te toca cobrar el ${fechaSinDia(f)}';
  return '${m.corto}, te anoté en ${san.nombre}: $cobro. '
      'Tu cuota es ${cuota == null ? '—' : san.dinero(cuota)} cada ${_cada(san)}.';
}

/// Quién anotó el pago de [m] en la fecha en curso (nombre), o nulo si nadie lo anotó.
String? anotadoPorEnCurso(San san, Miembro m) {
  if (!modoReal) return estado.anotadoPorEnCurso(san, m);
  final String? fila = sanesReales.filaDeMiembro(san.id, m);
  final String? fecha = fechaIdReal(san.id, san.proximaFecha);
  if (fila == null || fecha == null) return null;
  final LibroReal l = sanesReales.libro;
  for (final PagoReal p in l.pagos) {
    if (p.fechaId == fecha && p.de == fila && p.anotadoPor != null) return l.nombreDeQuienAnoto(p);
  }
  return null;
}

bool _ocupado = false;

Future<void> _probar(BuildContext context, Future<void> Function() accion, {String? listo}) async {
  if (_ocupado) return;
  _ocupado = true;
  try {
    await accion();
    if (context.mounted && listo != null) avisar(context, listo);
  } on ErrorDeServidor catch (e) {
    if (context.mounted && !e.sesionVencida) avisar(context, e.mensaje);
  } finally {
    _ocupado = false;
  }
}

/// «Anotar que pagó»: pregunta «¿{Nombre} ya te pagó RD$X?» y lo anota.
Future<void> anotarQuePago(BuildContext context, San san, Miembro m) async {
  final int? monto = modoReal ? cuotaRealDe(san, san.proximaFecha, m)?.debe : san.cuotaDe(m);
  final bool? si = await showDialog<bool>(
    context: context,
    builder: (BuildContext d) => AlertDialog(
      title: Text('¿${m.corto} ya te pagó ${monto == null ? 'su cuota' : san.dinero(monto)}?'),
      content: const Text('Queda anotado a tu nombre y lo ve todo el san.'),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Todavía no')),
        FilledButton(onPressed: () => Navigator.of(d).pop(true), child: const Text('Sí, ya me pagó')),
      ],
    ),
  );
  if (si != true || !context.mounted) return;
  if (!modoReal) {
    estado.anotarPagoPor(san, m);
    avisar(context, 'Anotamos el pago de ${m.corto}');
    return;
  }
  final String? fila = sanesReales.filaDeMiembro(san.id, m);
  final String? fecha = fechaIdReal(san.id, san.proximaFecha);
  if (fila == null || fecha == null) return;
  await _probar(context, () => anotarPagoPorReal(fecha, fila), listo: 'Anotamos el pago de ${m.corto}');
}

/// «Avísale»: con celular, abre WhatsApp con el texto listo; sin celular, copia el texto.
Future<void> avisale(BuildContext context, San san, Miembro m) async {
  final String texto = textoAvisale(san, m);
  if (m.telefono.isNotEmpty) {
    abrirEnlaceUnaVez(urlWhatsApp(m.telefono, texto: texto));
    return;
  }
  await Clipboard.setData(ClipboardData(text: texto));
  if (context.mounted) avisar(context, 'Copiamos el aviso: pégalo donde le escribas.');
}

/// «Pasarla a la app»: su enlace personal (el servidor da el código) para mandárselo.
Future<void> pasarlaALaApp(BuildContext context, San san, Miembro m) async {
  if (!modoReal) {
    estado.ponerSinApp(san.id, m, false);
    avisar(context, 'Le mandaste su enlace a ${m.corto}: cuando acepte, usa la app.');
    return;
  }
  final String? fila = sanesReales.filaDeMiembro(san.id, m);
  if (fila == null) return;
  String? enlace;
  await _probar(context, () async => enlace = await invitarALaAppReal(fila));
  final String? e = enlace;
  if (e == null || !context.mounted) return;
  final String texto = '${m.corto}, entra a ${san.nombre} en MiSan con tu enlace: $e';
  // Ya pasó el servidor: abrir WhatsApp o copiar aquí lo bloquea Safari. Se ofrece en un toque nuevo.
  avisar(context, 'Listo: el enlace de ${m.corto} está preparado.',
      accion: m.telefono.isNotEmpty ? 'Enviar por WhatsApp' : 'Copiar',
      alTocar: () {
        if (m.telefono.isNotEmpty) {
          abrirEnlaceUnaVez(urlWhatsApp(m.telefono, texto: texto));
        } else {
          Clipboard.setData(ClipboardData(text: texto));
          // La acción del aviso lo oculta justo al terminar: el nuevo aviso sale un instante después.
          Future<void>.delayed(Duration.zero, () {
            if (context.mounted) avisar(context, 'Copiamos su enlace: pégalo donde le escribas.');
          });
        }
      });
}

/// «Ahora tiene la app» ([sinApp] falso) o «La llevo yo» ([sinApp] verdadero), con el san sin empezar.
Future<void> cambiarSinApp(BuildContext context, San san, Miembro m, bool sinApp) async {
  if (!modoReal) {
    estado.ponerSinApp(san.id, m, sinApp);
    return;
  }
  final String? fila = sanesReales.filaDeMiembro(san.id, m);
  if (fila == null) return;
  await _probar(context, () => llevarSinAppReal(fila, sinApp));
}

/// «Corregir el nombre» (0.35.2): solo para quien organiza y para una persona que aún no tiene cuenta.
Widget botonCorregirNombre(BuildContext context, San san, Miembro m) => TextButton(
      onPressed: () {
        final String? fila = sanesReales.filaDeMiembro(san.id, m);
        if (fila != null) corregirNombreDePersonaReal(context, fila, m.nombre);
      },
      child: const Text('Corregir el nombre'),
    );

/// Si quien organiza puede anotar ya el pago de [m] en la fecha en curso (debe y nadie lo anotó todavía).
bool _puedeAnotar(San san, Miembro m) {
  final bool formando = modoReal && sanesReales.estadoDe[san.id] == 'formando';
  final bool yaAnotado = anotadoPorEnCurso(san, m) != null;
  final CuotaReal? real = modoReal ? cuotaRealDe(san, san.proximaFecha, m) : null;
  return !yaAnotado && !formando && (!modoReal || (real != null && real.debe > 0 && !real.alDia));
}

/// F20 (0.41.0): lo único a la vista en la fila de una persona sin la app (quien organiza): «Anotar que pagó», si
/// debe. Lo demás va en su menú ⋮ ([menuSinApp]). Nulo si no toca.
Widget? accionesSinApp(BuildContext context, San san, Miembro m) {
  if (!puedeOrganizar(san) || !esSinApp(san, m) || !_puedeAnotar(san, m)) return null;
  return Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton(onPressed: () => anotarQuePago(context, san, m), child: const Text('Anotar que pagó')),
  );
}

/// F20: el menú ⋮ de una persona sin la app (quien organiza): «Avísale», «Pasarla a la app», «Ahora tiene la app»
/// (con el san sin empezar) y «Corregir el nombre». Nulo si no toca.
Widget? menuSinApp(BuildContext context, San san, Miembro m) {
  if (!puedeOrganizar(san) || !esSinApp(san, m)) return null;
  final bool formando = modoReal && sanesReales.estadoDe[san.id] == 'formando';
  return PopupMenuButton<String>(
    tooltip: 'Más opciones de ${m.corto}',
    icon: const Icon(Icons.more_vert_rounded),
    onSelected: (String v) {
      if (v == 'avisale') {
        avisale(context, san, m);
      } else if (v == 'app') {
        pasarlaALaApp(context, san, m);
      } else if (v == 'tiene') {
        cambiarSinApp(context, san, m, false);
      } else if (v == 'nombre') {
        final String? fila = sanesReales.filaDeMiembro(san.id, m);
        if (fila != null) corregirNombreDePersonaReal(context, fila, m.nombre);
      }
    },
    itemBuilder: (BuildContext _) => <PopupMenuEntry<String>>[
      const PopupMenuItem<String>(value: 'avisale', child: Text('Avísale')),
      const PopupMenuItem<String>(value: 'app', child: Text('Pasarla a la app')),
      if (formando) const PopupMenuItem<String>(value: 'tiene', child: Text('Ahora tiene la app')),
      if (modoReal) const PopupMenuItem<String>(value: 'nombre', child: Text('Corregir el nombre')),
    ],
  );
}
