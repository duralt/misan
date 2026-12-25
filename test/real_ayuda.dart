import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/pantallas/real/datos_real.dart';
import 'package:misan/real/admin_real.dart';
import 'package:misan/real/avisos_reales.dart';
import 'package:misan/real/celular_propio.dart';
import 'package:misan/real/fallos.dart';
import 'package:misan/real/opiniones.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/real/whatsapp_real.dart' show waPropio;
import 'package:misan/servidor/modo.dart';
import 'package:misan/servidor/servidor.dart';

import 'servidor_falso.dart';

/// Pone el modo real con un servidor falso; al terminar la prueba todo vuelve a la maqueta.
void prepararReal(ServidorFalso falso) {
  modoRealForzado = true;
  servidor = falso;
  sesionReal.iniciar();
  borradorDatos.borrar();
  sanesReales.limpiar();
  avisosReales.limpiar();
  celularPropio.limpiar();
  waPropio.limpiar();
  adminReal.limpiar();
  fallos.limpiar();
  fallos.activo = false;
  opiniones.limpiar();
  addTearDown(() {
    sanesReales.limpiar();
    avisosReales.limpiar();
    celularPropio.limpiar();
    waPropio.limpiar();
    adminReal.limpiar();
    fallos.limpiar();
    fallos.activo = false;
    opiniones.limpiar();
    modoRealForzado = null;
    borradorDatos.borrar();
  });
}

void telefonoReal(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Servidor falso con una sesión ya abierta y una persona con [nombre] (vacío = persona nueva).
ServidorFalso servidorConSesion({String nombre = 'Ana', String apellido = 'Pérez'}) {
  final ServidorFalso f = ServidorFalso(
    sesionInicial: const SesionReal(personaId: 'p-1', correo: 'ana@ejemplo.com'),
  );
  f.tablas['personas']!.add(<String, Object?>{
    'id': 'p-1',
    'nombre': nombre,
    'apellido': apellido,
    'foto_path': null,
    'encontrable': true,
  });
  return f;
}

/// Una fila de `sanes` con la forma del esquema (columnas de `columnasSanes`).
Map<String, Object?> filaSan({
  String id = 's-1',
  String nombre = 'San de ejemplo',
  String modalidad = 'por_numeros',
  String frecuencia = 'mensual',
  List<int> dias = const <int>[15],
  int cuota = 1000,
  int cupo = 4,
  int numerosPorFecha = 2,
  int? tope = 2,
  String pagoVia = 'directo',
  String orden = 'sorteo_app',
  String primerPago = '2030-01-15',
  String estado = 'activo',
  String clave = 'ABCD-EFGH',
  String organizadoraId = 'p-2',
  bool medios = true,
  int gananciaPct = 0,
  String? migracion,
}) =>
    <String, Object?>{
      'id': id,
      'nombre': nombre,
      'modalidad': modalidad,
      'frecuencia': frecuencia,
      'dias': dias,
      'cuota': cuota,
      'cupo': cupo,
      'numeros_por_fecha': numerosPorFecha,
      'tope_por_persona': tope,
      'pago_via': pagoVia,
      'gracia_dias': 1,
      'orden': orden,
      'primer_pago': primerPago,
      'estado': estado,
      'clave': clave,
      'organizadora_id': organizadoraId,
      'medios': medios,
      'ganancia_pct': gananciaPct,
      'creado': '2026-12-01T10:00:00Z',
      if (migracion != null) 'migracion': migracion,
    };

Map<String, Object?> filaMiembro(String id, String sanId, String? personaId, String nombre, num numeros,
        {String rol = 'miembro', String estado = 'activo'}) =>
    <String, Object?>{
      'id': id,
      'san_id': sanId,
      'persona_id': personaId,
      'nombre': nombre,
      'numeros': numeros,
      'rol': rol,
      'estado': estado,
    };

Map<String, Object?> filaFecha(String id, String sanId, int n, String fecha, {bool entregada = false}) =>
    <String, Object?>{'id': id, 'san_id': sanId, 'n': n, 'fecha': fecha, 'entregada': entregada};

Map<String, Object?> filaCobro(String id, String fechaId, String miembroId, num numeros,
        {String via = 'directo', bool pedido = false}) =>
    <String, Object?>{
      'id': id,
      'fecha_id': fechaId,
      'miembro_id': miembroId,
      'numeros': numeros,
      'via': via,
      'pedido': pedido,
    };

/// El san de ejemplo de las pruebas: 4 números (con medios), 2 por fecha, RD$1,000 el número.
/// Organiza Berta Luna (2); Ana Pérez, la persona de la sesión (1); Carlos Ruiz (½, invitado,
/// sin cuenta) y Dora Sosa (½). Enero cobra Berta; febrero, Ana, Carlos y Dora.
void ponerSanDeEjemplo(ServidorFalso f, {String nombre = 'San de ejemplo'}) {
  f.tablas['sanes']!.add(filaSan(nombre: nombre));
  f.tablas['miembros'] = <Map<String, Object?>>[
    filaMiembro('m-1', 's-1', 'p-2', 'Berta Luna', 2, rol: 'organizadora'),
    filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1),
    filaMiembro('m-3', 's-1', null, 'Carlos Ruiz', 0.5, estado: 'invitado'),
    filaMiembro('m-4', 's-1', 'p-4', 'Dora Sosa', 0.5),
  ];
  f.tablas['fechas'] = <Map<String, Object?>>[
    filaFecha('f-2', 's-1', 2, '2030-02-15'),
    filaFecha('f-1', 's-1', 1, '2030-01-15'),
  ];
  f.tablas['cobros'] = <Map<String, Object?>>[
    filaCobro('c-1', 'f-1', 'm-1', 2),
    filaCobro('c-2', 'f-2', 'm-2', 1),
    filaCobro('c-3', 'f-2', 'm-3', 0.5, via: 'organizadora'),
    filaCobro('c-4', 'f-2', 'm-4', 0.5),
  ];
}

/// Teclea [codigo] cifra por cifra, como una persona. `enterText` con todo de una vez cuenta como pegarlo, y eso
/// envía solo.
Future<void> teclearCodigo(WidgetTester tester, String codigo) async {
  for (int i = 1; i <= codigo.length; i++) {
    await tester.enterText(find.byType(TextField), codigo.substring(0, i));
    await tester.pump();
  }
}
