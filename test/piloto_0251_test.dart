import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show archivosDescargados;
import 'package:misan/datos.dart';
import 'package:misan/excel.dart' show DatosExcel, FilaImportada, fechaDMA, tablaDeXlsx;
import 'package:misan/real/acciones_reales.dart' show armadoDeExcel;
import 'package:misan/main.dart';
import 'package:misan/real/exportar_real.dart';
import 'package:misan/version/version.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.25.1: «Exportar a Excel» en modo real, con el servidor falso. Ana (p-1) participa; Berta organiza.
void main() {
  Map<String, Object?> cuota(String fecha, String fechaId, int n, String miembro, String nombre, int debe,
          {int enviado = 0, int confirmado = 0}) =>
      <String, Object?>{
        'san_id': 's-1',
        'fecha_id': fechaId,
        'n': n,
        'fecha': fecha,
        'miembro_id': miembro,
        'nombre': nombre,
        'debe': debe,
        'enviado': enviado,
        'confirmado': confirmado,
        'al_dia': confirmado >= debe,
        'bruto': 0,
        'cuota_propia': debe,
        'ganancia': 0,
        'neto': 0,
        'cubierto': 0,
        'debe_a_quien_cubrio': 0,
      };

  ServidorFalso conSan({bool yoOrganizo = false}) {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    if (yoOrganizo) {
      f.tablas['sanes']![0]['organizadora_id'] = 'p-1';
      f.tablas['miembros']![0]['rol'] = 'miembro';
      f.tablas['miembros']![1]['rol'] = 'organizadora';
    }
    f.tablas['miembros_contacto'] = <Map<String, Object?>>[
      <String, Object?>{'miembro_id': 'm-4', 'telefono': '+18095550104'},
    ];
    f.tablas['estado_cuotas'] = <Map<String, Object?>>[
      cuota('2030-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000, confirmado: 1000),
      cuota('2030-01-15', 'f-1', 1, 'm-4', 'Dora Sosa', 500, enviado: 500),
      cuota('2030-01-15', 'f-1', 1, 'm-3', 'Carlos Ruiz', 500),
    ];
    return f;
  }

  Future<void> abrir(WidgetTester tester, ServidorFalso f) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    archivosDescargados.clear();
    olvidarExportacionesReal();
    prepararReal(f);
    await tester.pumpWidget(const MisanApp(rutaInicial: '/inicio'));
    await tester.pumpAndSettle();
    claveNavegador.currentState!.pushNamed('/san/s-1');
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> exportar(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descargar Excel completo del san'));
    await tester.pumpAndSettle();
  }

  testWidgets('la versión es la 0.25.1', (tester) async {
    expect(versionCompilada, '0.32.4+115');
  });

  testWidgets('quien participa ve «Descargar Excel completo del san» y baja el archivo sin pedir Plus', (tester) async {
    await abrir(tester, conSan());
    await exportar(tester);
    expect(find.textContaining('Plus'), findsNothing);
    expect(archivosDescargados.length, 1);
    expect(RegExp(r'^MiSan - San de ejemplo - \d{4}-\d{2}-\d{2}\.xlsx$').hasMatch(archivosDescargados.single.nombre),
        isTrue, reason: archivosDescargados.single.nombre);
    expect(find.textContaining('Listo: descargamos MiSan - San de ejemplo - '), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('el archivo: nombre del san, una fila por fecha con quién cobra, estado de cada pago y totales',
      (tester) async {
    await abrir(tester, conSan());
    final San san = sanPorId('s-1')!;
    await exportar(tester);
    final String t = tablaDeXlsx(archivosDescargados.single.bytes);
    final List<String> lineas = t.split('\n');
    expect(lineas.first, startsWith('MiSan\tSan de ejemplo'));
    final DateTime f1 = san.fechasCobro[0];
    final DateTime f2 = san.fechasCobro[1];
    final List<String> cobra1 = lineas.where((String l) => l.startsWith('${fechaDMA(f1)}\tBerta Luna\t')).toList();
    expect(cobra1.length, 1, reason: t);
    expect(lineas.any((String l) => l.startsWith('${fechaDMA(f2)}\t') && l.contains('Ana Pérez') && l.contains('Dora Sosa')),
        isTrue,
        reason: t);
    // Total que cobra todo el san = lo que dice el modelo.
    int total = 0;
    for (final List<Cobro> c in san.cobros) {
      for (final Cobro x in c) {
        total += san.cobroDeUnidades(x.numeros);
      }
    }
    expect(lineas.any((String l) => l.startsWith('Total\t\t') && l.trimRight().endsWith('\t$total')), isTrue, reason: t);
    // Estado de cada pago.
    expect(lineas.any((String l) => l.contains('Ana Pérez\t1000\t1000\t0\tConfirmado')), isTrue, reason: t);
    expect(lineas.any((String l) => l.contains('Dora Sosa\t500\t0\t500\tEnviado, por confirmar')), isTrue, reason: t);
    expect(lineas.any((String l) => l.contains('Carlos Ruiz\t500\t0\t0\tFalta')), isTrue, reason: t);
    expect(lineas.any((String l) => l.startsWith('Total\t\t2000\t1000\t500')), isTrue, reason: t);
    // Cuadre: una fila por persona, una columna por fecha, y lo pagado y lo que falta.
    final int cu = lineas.indexWhere((String l) => l.startsWith('Cuadre'));
    expect(cu, 4, reason: t);
    expect(lineas[cu + 1], startsWith('Persona\t${fechaDMA(f1)}\t${fechaDMA(f2)}\tPagado\tLe falta'), reason: t);
    expect(lineas.any((String l) => l.startsWith('Ana Pérez\tPagó\t') && l.contains('\t1000\t0')), isTrue, reason: t);
    expect(lineas.any((String l) => l.startsWith('Dora Sosa\tPor confirmar\t') && l.contains('\t0\t500')), isTrue, reason: t);
    expect(lineas.any((String l) => l.startsWith('Carlos Ruiz\tFalta\t') && l.contains('\t0\t500')), isTrue, reason: t);
    expect(lineas.any((String l) => l.startsWith('Total pagado por fecha\t1000\t0\t1000\t1000')), isTrue, reason: t);
    await cerrar(tester);
  });

  testWidgets('Desde Excel: sin fecha no pide turno; con una fecha que no es del san, la deja sin turno y lo dice',
      (tester) async {
    await abrir(tester, conSan(yoOrganizo: true));
    final List<String> avisos = <String>[];
    FilaImportada fila(String nombre, String fecha) =>
        FilaImportada(nombre: nombre, numeros: 1, fechaTexto: fecha);
    final Armado? a = armadoDeExcel(
        's-1',
        DatosExcel(filas: <FilaImportada>[fila('Zoe Sin Fecha', ''), fila('Pía Rara', '3 mar 2099')], valor: 500, conEnlace: false),
        avisos);
    expect(a, isNotNull);
    final PersonaArmada zoe = a!.personas.firstWhere((PersonaArmada p) => p.miembro.nombre == 'Zoe Sin Fecha');
    final PersonaArmada pia = a.personas.firstWhere((PersonaArmada p) => p.miembro.nombre == 'Pía Rara');
    expect(zoe.sinApp, isTrue);
    expect(a.puestos.firstWhere((Puesto x) => x.personaId == zoe.id).fecha, isNull);
    expect(a.puestos.firstWhere((Puesto x) => x.personaId == pia.id).fecha, isNull);
    expect(avisos.length, 1);
    expect(avisos.single, contains('Pía Rara'));
    await cerrar(tester);
  });

  testWidgets('Desde Excel: «Sí, soy esta fila» no agrega a quien organiza como otra persona; «No estoy» sí agrega las demás',
      (tester) async {
    await abrir(tester, conSan(yoOrganizo: true));
    FilaImportada fila(String nombre) => FilaImportada(nombre: nombre, numeros: 1);
    final Armado? conmigo = armadoDeExcel('s-1',
        DatosExcel(filas: <FilaImportada>[fila('Zoe Nueva'), fila('Fila Mía')], valor: 500, conEnlace: true, yoFila: 1), <String>[]);
    expect(conmigo!.personas.any((PersonaArmada p) => p.miembro.nombre == 'Fila Mía'), isFalse);
    expect(conmigo.personas.any((PersonaArmada p) => p.miembro.nombre == 'Zoe Nueva'), isTrue);
    final Armado? sinMi = armadoDeExcel('s-1',
        DatosExcel(filas: <FilaImportada>[fila('Zoe Nueva'), fila('Fila Mía')], valor: 500, conEnlace: true), <String>[]);
    expect(sinMi!.personas.any((PersonaArmada p) => p.miembro.nombre == 'Fila Mía'), isTrue);
    await cerrar(tester);
  });

  testWidgets('Desde Excel: «Tus números» con medio número deja a quien organiza con medio número', (tester) async {
    await abrir(tester, conSan(yoOrganizo: true));
    final Armado? a = armadoDeExcel('s-1',
        DatosExcel(filas: const <FilaImportada>[], valor: 500, conEnlace: true, misUnidades: 1), <String>[]);
    expect(a!.numerosDe(a.organizaId!), 1);
    await cerrar(tester);
  });

  testWidgets('quien solo participa no recibe celulares ajenos; quien organiza sí', (tester) async {
    await abrir(tester, conSan());
    await exportar(tester);
    final String t = tablaDeXlsx(archivosDescargados.single.bytes);
    expect(t.contains('8095550104'), isFalse, reason: t);
    expect(t.contains('Teléfono'), isFalse, reason: t);
    await cerrar(tester);

    await abrir(tester, conSan(yoOrganizo: true));
    await exportar(tester);
    final String o = tablaDeXlsx(archivosDescargados.single.bytes);
    expect(o.contains('Teléfono'), isTrue, reason: o);
    expect(o.contains('+18095550104'), isTrue, reason: o);
    await cerrar(tester);
  });

  testWidgets('doble toque: un solo archivo', (tester) async {
    await abrir(tester, conSan());
    final BuildContext contexto = tester.element(find.byType(Scaffold).first);
    final San san = sanPorId('s-1')!;
    exportarSanReal(contexto, san);
    exportarSanReal(contexto, san);
    await tester.pump();
    expect(archivosDescargados.length, 1);
    await cerrar(tester);
  });

  test('nombre del archivo: solo letras, números, espacios y . _ -', () {
    final San s = San(
      id: 'x',
      nombre: 'San «de/la:*?» oficina 2',
      rol: Rol.participas,
      cuota: 1,
      frecuencia: 'mensual',
      numeros: 1,
      ganancia: 0,
      entrega: 1,
      fechaCuota: '',
      proximo: 0,
      tuNumero: 0,
      administradora: '',
      turnos: const <Turno>[],
      cuotas: const <CuotaMiembro>[],
      gracia: 1,
      orden: OrdenSan.sorteo,
      ordenFecha: '',
      ordenPor: '',
    );
    expect(nombreDeArchivoReal(s, DateTime(2026, 12, 9)), 'MiSan - San dela oficina 2 - 2026-12-09.xlsx');
  });
}
