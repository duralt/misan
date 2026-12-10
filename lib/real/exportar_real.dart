import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../archivos/archivos.dart' show descargarBytes;
import '../datos.dart';
import '../excel.dart' show fechaDMA;
import '../tema.dart';
import '../xlsx/escribir_xlsx.dart';
import '../pantallas/real/pagos_real.dart' show fechaIdReal;
import 'pagos_reales.dart';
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
  if (c.debe <= 0) return 'No paga';
  if (c.confirmado >= c.debe) return 'Confirmado';
  if (c.confirmado + c.enviado >= c.debe) return 'Enviado, por confirmar';
  if (c.confirmado + c.enviado > 0) return 'Parcial';
  return 'Falta';
}

/// Las filas del archivo: encabezado, fechas con quién cobra, pagos por fecha y personas.
List<List<String>> filasDeSanReal(San san) {
  final bool organiza = puedeOrganizar(san);
  final List<DateTime> fechas = san.fechasCobro;
  final List<List<Cobro>> cobros = san.cobros;
  final int n = fechas.length < cobros.length ? fechas.length : cobros.length;
  final List<List<String>> r = <List<String>>[
    <String>['MiSan', san.nombre],
    <String>['Cuota por número', celdaNumerica(san.valorNumero)],
    <String>['Fechas', '$n'],
    <String>[],
    <String>['Fechas de cobro'],
    <String>['Fecha', 'Cobra', 'Números', 'Cobra en total'],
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
      cobros[i].map((Cobro c) => c.miembro.nombre).join(' y '),
      _cantidad(unidades, san.escala),
      celdaNumerica(cobra),
    ]);
  }
  r.add(<String>['Total', '', _cantidad(totalUnidades, san.escala), celdaNumerica(totalCobra)]);
  r
    ..add(<String>[])
    ..add(<String>['Pagos por fecha'])
    ..add(<String>['Fecha', 'Persona', 'Debe', 'Confirmado', 'Enviado', 'Estado']);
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
  r.add(<String>['Total', '', celdaNumerica(debe), celdaNumerica(confirmado), celdaNumerica(enviado), '']);
  r
    ..add(<String>[])
    ..add(<String>['Personas'])
    ..add(<String>['Nombre', 'Números', if (organiza) 'Teléfono']);
  for (final Participacion p in san.participaciones) {
    r.add(<String>[
      p.miembro.nombre,
      _cantidad(p.numeros, san.escala),
      if (organiza) p.miembro.telefono,
    ]);
  }
  return r;
}

/// «MiSan - <nombre> - aaaa-mm-dd.xlsx»: solo letras, números, espacios y `. _ -`.
String nombreDeArchivoReal(San san, DateTime dia) {
  final String limpio = san.nombre
      .replaceAll(RegExp(r'[^\p{L}\p{N} ._-]', unicode: true), '')
      .replaceAll(RegExp(r' +'), ' ')
      .trim();
  final String f = '${dia.year.toString().padLeft(4, '0')}-${dia.month.toString().padLeft(2, '0')}-${dia.day.toString().padLeft(2, '0')}';
  return 'MiSan - ${limpio.isEmpty ? 'san' : limpio} - $f.xlsx';
}

Uint8List exportarSanRealXlsx(San san) => escribirXlsx(filasDeSanReal(san), hoja: 'San');

final Map<String, DateTime> _ultima = <String, DateTime>{};

/// Descarga el san y avisa. Un segundo toque seguido no baja otro archivo.
void exportarSanReal(BuildContext context, San san) {
  final DateTime ahora = DateTime.now();
  final DateTime? antes = _ultima[san.id];
  if (antes != null && ahora.difference(antes) < const Duration(seconds: 2)) return;
  _ultima[san.id] = ahora;
  final String nombre = nombreDeArchivoReal(san, hoy);
  descargarBytes(nombre, exportarSanRealXlsx(san), 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
  avisar(context, 'Descargamos $nombre');
}

/// Para las pruebas: olvida las exportaciones recientes.
void olvidarExportacionesReal() => _ultima.clear();
