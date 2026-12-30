import '../archivos/descarga.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../datos.dart';
import '../excel.dart' show fechaDMA;
import '../idioma.dart';
import '../tema.dart';
import '../xlsx/escribir_xlsx.dart';
import '../pantallas/real/pagos_real.dart' show fechaIdReal, migradoHastaReal;
import 'pagos_reales.dart';
import 'reparto_real.dart';
import 'sanes_reales.dart';

/// «Exportar a Excel» del modo real. Usa solo lo que la app ya leyó del servidor (miembros, fechas, cobros y
/// el estado de cada cuota). Los celulares salen solo para quien organiza (a los demás el servidor no se los da).
///
/// PLUS: en la maqueta exportar pide MiSan Plus (`requierePlus`). En el piloto NO se pide (no hay cómo pagarlo);
/// para activarlo después, envolver la llamada de `exportarSanReal` en el menú con `requierePlus(...)`.

String _cantidad(int unidades, int escala) =>
    escala != 2 ? '$unidades' : (unidades.isOdd ? '${unidades ~/ 2}.5' : '${unidades ~/ 2}');

String _dia(DateTime d) => fechaDMA(d);

/// Cómo va una cuota, en palabras.
String estadoDeCuotaTexto(CuotaReal c) {
  if (c.debe <= 0) return tr('No paga');
  if (c.confirmado >= c.debe) return sanesReales.libro.pagadoAntesDeMisan(c.fechaId, c.miembroId) ? textoPagadoAntes : tr('Confirmado');
  if (c.confirmado + c.enviado >= c.debe) return tr('Enviado, por confirmar');
  if (c.confirmado + c.enviado > 0) return tr('Parcial');
  return tr('Falta');
}

/// Cómo va una cuota en la tabla de cuadre: «Pagó», «Por confirmar», «Parcial», «Falta» o vacío si ese día no paga.
String celdaDeCuadre(CuotaReal c) {
  if (c.debe <= 0) return '';
  if (c.confirmado >= c.debe) return sanesReales.libro.pagadoAntesDeMisan(c.fechaId, c.miembroId) ? textoPagadoAntes : tr('Pagó');
  if (c.confirmado + c.enviado >= c.debe) return tr('Por confirmar');
  if (c.confirmado + c.enviado > 0) return tr('Parcial');
  return tr('Falta');
}

/// La tabla «Cuadre»: una fila por persona, una columna por fecha, y al final lo pagado y lo que le falta.
/// La última fila suma lo pagado (confirmado) por fecha.
List<List<String>> cuadreDeSanReal(San san, int n) {
  final List<DateTime> fechas = san.fechasCobro;
  final List<String?> ids = <String?>[for (int i = 0; i < n; i++) fechaIdReal(san.id, i)];
  final List<String> orden = <String>[];
  final Map<String, String> nombres = <String, String>{};
  for (final String? id in ids) {
    if (id == null) continue;
    for (final CuotaReal c in sanesReales.libro.cuotas) {
      if (c.fechaId != id || nombres.containsKey(c.miembroId)) continue;
      nombres[c.miembroId] = c.nombre;
      orden.add(c.miembroId);
    }
  }
  final List<List<String>> r = <List<String>>[
    <String>[tr('Cuadre')],
    <String>[
      tr('Persona'),
      for (int i = 0; i < n; i++) _dia(fechas[i]),
      conMoneda(tr('Pagado'), san.moneda),
      conMoneda(tr('Le falta'), san.moneda),
    ],
  ];
  final List<int> porFecha = List<int>.filled(n, 0);
  int pagadoTotal = 0;
  int faltaTotal = 0;
  for (final String m in orden) {
    int pagado = 0;
    int falta = 0;
    final List<String> celdas = <String>[];
    for (int i = 0; i < n; i++) {
      CuotaReal? cuota;
      for (final CuotaReal c in sanesReales.libro.cuotas) {
        if (c.fechaId == ids[i] && c.miembroId == m) cuota = c;
      }
      if (cuota == null) {
        celdas.add('');
        continue;
      }
      celdas.add(celdaDeCuadre(cuota));
      if (cuota.debe <= 0) continue;
      pagado += cuota.confirmado;
      porFecha[i] += cuota.confirmado;
      final int f = cuota.debe - cuota.confirmado;
      if (f > 0) falta += f;
    }
    pagadoTotal += pagado;
    faltaTotal += falta;
    r.add(<String>[nombres[m]!, ...celdas, celdaNumerica(pagado), celdaNumerica(falta)]);
  }
  r.add(<String>[
    tr('Total pagado por fecha'),
    for (int i = 0; i < n; i++) celdaNumerica(porFecha[i]),
    celdaNumerica(pagadoTotal),
    celdaNumerica(faltaTotal),
  ]);
  return r;
}

/// Las filas del archivo: encabezado, fechas con quién cobra, pagos por fecha y personas.
List<List<String>> filasDeSanReal(San san) {
  final bool organiza = puedeOrganizar(san);
  final List<DateTime> fechas = san.fechasCobro;
  final List<List<Cobro>> cobros = san.cobros;
  final int n = fechas.length < cobros.length ? fechas.length : cobros.length;
  final List<List<String>> r = <List<String>>[
    <String>['MiSan', san.nombre],
    <String>[conMoneda(tr('Cuota por número'), san.moneda), celdaNumerica(san.valorNumero)],
    <String>[tr('Fechas'), '$n'],
    <String>[],
    ...cuadreDeSanReal(san, n),
    <String>[],
    <String>[tr('Fechas de cobro')],
    <String>[tr('Fecha'), tr('Cobra'), tr('Números'), conMoneda(tr('Cobra en total'), san.moneda)],
  ];
  int totalCobra = 0;
  int totalUnidades = 0;
  for (int i = 0; i < n; i++) {
    final int unidades = cobros[i].fold(0, (int a, Cobro c) => a + c.numeros);
    final int cobra = cobros[i].fold(0, (int a, Cobro c) => a + san.cobroDeUnidades(c.numeros));
    totalUnidades += unidades;
    totalCobra += cobra;
    r.add(<String>[
      _dia(fechas[i]),
      cobros[i].map((Cobro c) => c.miembro.nombre).join(tr(' y ')),
      _cantidad(unidades, san.escala),
      celdaNumerica(cobra),
    ]);
  }
  r.add(<String>[tr('Total'), '', _cantidad(totalUnidades, san.escala), celdaNumerica(totalCobra)]);
  r
    ..add(<String>[])
    ..add(<String>[tr('Pagos por fecha')])
    ..add(<String>[
      tr('Fecha'),
      tr('Persona'),
      conMoneda(tr('Debe'), san.moneda),
      conMoneda(tr('Confirmado'), san.moneda),
      conMoneda(tr('Enviado'), san.moneda),
      tr('Estado'),
    ]);
  int debe = 0;
  int confirmado = 0;
  int enviado = 0;
  for (int i = 0; i < n; i++) {
    final String? id = fechaIdReal(san.id, i);
    if (id == null) continue;
    for (final CuotaReal c in sanesReales.libro.cuotas) {
      if (c.fechaId != id) continue;
      debe += c.debe;
      confirmado += c.confirmado;
      enviado += c.enviado;
      r.add(<String>[_dia(fechas[i]), c.nombre, celdaNumerica(c.debe), celdaNumerica(c.confirmado), celdaNumerica(c.enviado), estadoDeCuotaTexto(c)]);
    }
  }
  r.add(<String>[tr('Total'), '', celdaNumerica(debe), celdaNumerica(confirmado), celdaNumerica(enviado), '']);
  r
    ..add(<String>[])
    ..add(<String>[tr('Personas')])
    ..add(<String>[tr('Nombre'), tr('Números'), if (organiza) tr('Teléfono')]);
  for (final Participacion p in san.participaciones) {
    r.add(<String>[
      p.miembro.nombre,
      _cantidad(p.numeros, san.escala),
      if (organiza) p.miembro.telefono,
    ]);
  }
  return r;
}

/// El cuadre empieza igual que el Excel completo: «MiSan - <nombre> - aaaa-mm-dd - cuadre.xlsx».
String nombreDeCuadreReal(San san, DateTime dia) =>
    nombreDeArchivoReal(san, dia).replaceFirst(RegExp(r'\.xlsx$'), ' - cuadre.xlsx');

/// «MiSan - <nombre> - aaaa-mm-dd.xlsx»: solo letras, números, espacios y `. _ -`.
String nombreDeArchivoReal(San san, DateTime dia) {
  final String limpio = san.nombre
      .replaceAll(RegExp(r'[^\p{L}\p{N} ._-]', unicode: true), '')
      .replaceAll(RegExp(r' +'), ' ')
      .trim();
  final String f = '${dia.year.toString().padLeft(4, '0')}-${dia.month.toString().padLeft(2, '0')}-${dia.day.toString().padLeft(2, '0')}';
  return 'MiSan - ${limpio.isEmpty ? 'san' : limpio} - $f.xlsx'; // idiomas: no
}

/// La hoja «Quién le paga a quién»: una fila por pago, de las fechas que lleva MiSan.
List<List<String>> filasDeRepartoReal(San san, List<FilaReparto> reparto) {
  final int antes = migradoHastaReal(san.id);
  return <List<String>>[
    <String>[tr('Fecha'), tr('Cobra'), tr('Le paga'), conMoneda(tr('Monto'), san.moneda)],
    for (final FilaReparto f in reparto)
      if (f.n > antes) <String>[_dia(f.fecha), f.cobraNombre, f.deNombre, celdaNumerica(f.monto)],
  ];
}

/// El .xlsx del san. Sin [reparto] (no se pudo traer, o no organiza) sale solo la hoja «San».
Uint8List exportarSanRealXlsx(San san, {List<FilaReparto>? reparto}) => escribirXlsxHojas(<String, List<List<String>>>{
      'San': filasDeSanReal(san), // idiomas: no
      if (reparto != null && reparto.isNotEmpty) tr('Quién le paga a quién'): filasDeRepartoReal(san, reparto),
    });

final Map<String, DateTime> _ultima = <String, DateTime>{};

/// Descarga el san y avisa. Un segundo toque seguido no baja otro archivo.
Future<void> exportarSanReal(BuildContext context, San san) async {
  final DateTime ahora = DateTime.now();
  final DateTime? antes = _ultima[san.id];
  if (antes != null && ahora.difference(antes) < const Duration(seconds: 2)) return;
  final String nombre = nombreDeArchivoReal(san, hoy);
  // El candado de 2 s se pone antes de descargar (el segundo toque llega mientras tanto) y se quita si la descarga no
  // salió o la persona cerró el diálogo «Guardar»: el siguiente toque vuelve a intentarlo.
  _ultima[san.id] = ahora;
  // El reparto es solo de quien organiza. Si no se puede traer, el archivo sale sin esa hoja.
  List<FilaReparto>? reparto;
  bool faltaLaHoja = false;
  if (puedeOrganizar(san)) {
    try {
      reparto = await repartoDelSanReal(san.id);
    } catch (_) {
      reparto = null;
    }
    faltaLaHoja = reparto == null;
    if (!context.mounted) {
      _ultima.remove(san.id);
      return;
    }
  }
  if (!await descargarConAviso(context, nombre, exportarSanRealXlsx(san, reparto: reparto))) {
    _ultima.remove(san.id);
  } else if (faltaLaHoja && context.mounted) {
    avisar(context, tr('El Excel salió sin la hoja de quién le paga a quién. Vuelve a intentarlo.'));
  }
}

/// Para las pruebas: olvida las exportaciones recientes.
void olvidarExportacionesReal() => _ultima.clear();
