import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/main.dart';
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'real_ayuda.dart';
import 'servidor_falso.dart';

void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/']) async {
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  /// Un código personal inventado (16 caracteres, distingue mayúsculas).
  const String codigo = 'aB3-dE5_gH7jK9mN';

  Map<String, Object?> fila({bool personal = true, bool? entranSolos = false}) => <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': 'por_numeros',
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 6,
        'organizadora': 'Berta L.',
        'lugares_libres': 2,
        'medios': false,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
        'orden': 'sorteo_app',
        'dias': <int>[15, 30],
        'primera_fecha': '2030-01-15',
        'numeros_por_fecha': 2,
        'tope_por_persona': 2,
        'entran_solos': entranSolos,
        'para_nombre': personal ? 'Elsa Mora' : null,
        'numeros': personal ? 2 : null,
        'personal': personal,
      };

  test('el código personal va tal cual; la clave se normaliza', () {
    expect(claveOCodigo(codigo), codigo);
    expect(claveOCodigo('abcdefgh'), 'ABCD-EFGH');
    expect(enlacePersonal(codigo), 'https://duralt.github.io/misan/beta/#/u/$codigo');
  });

  testWidgets('invitación personal con «Invitación 3» y sin fecha: sin saludo por nombre y con la nota de la fecha',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{...fila(), 'para_nombre': 'Invitación 3', 'mi_fecha': null},
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/$codigo');
    expect(find.textContaining('Invitación 3'), findsNothing);
    expect(find.text('Berta L. te invita a su san'), findsOneWidget);
    expect(find.text('Tu fecha sale por sorteo cuando todos acepten'), findsOneWidget);
    expect(find.text('El día que cobras no mandas tu cuota: se descuenta.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('H1: quien lleva 2 números ve que cobra 2 veces, cuánto, y que ese día no manda su cuota',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{
        ...fila(),
        'frecuencia': 'mensual',
        'dias': <int>[17],
        'primera_fecha': '2026-12-17',
        'cuota': 1000,
        'cupo': 7,
        'numeros_por_fecha': 1,
        'tope_por_persona': null,
        'numeros': 2,
        'mi_fecha': '2027-01-17',
        'mis_fechas': <String>['2027-01-17', '2027-03-17'],
      },
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/$codigo');
    // 0.34.1 (J2): 7 fechas, cobra en 2: paga en 5 (RD$10,000) y su primera cuota es la primera donde sí paga.
    expect(find.text('Pagas RD\$2,000 cada mes, el día 17 (2 números × RD\$1,000), en 5 de las 7 fechas: RD\$10,000 en total.'),
        findsOneWidget);
    expect(find.text('Tu primera cuota: jueves 17 dic 2026.'), findsOneWidget);
    expect(find.text('Cobras 2 veces, RD\$7,000 cada vez: domingo 17 ene 2027 y miércoles 17 mar 2027.'), findsOneWidget);
    expect(find.text('Esos días no pagas: te llegan RD\$5,000 cada vez.'), findsOneWidget);
    expect(find.textContaining('en cada turno'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('invitación personal con mi_fecha: «Cobras el …»', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{...fila(), 'mi_fecha': '2030-01-15'},
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/$codigo');
    expect(find.text('Cobras RD\$6,000 el martes 15 ene 2030.'), findsOneWidget);
    // 0.34.1 (J2): 3 fechas, cobra en 1: paga en 2.
    expect(find.text('Pagas RD\$2,000 cada quincena, el 15 y el 30 (2 números × RD\$1,000), en 2 de las 3 fechas: RD\$4,000 en total.'),
        findsOneWidget);
    expect(find.text('Ese día no pagas: te llegan RD\$4,000.'), findsOneWidget);
    expect(find.text('Tu primera cuota: miércoles 30 ene 2030.'), findsOneWidget);
    expect(find.textContaining('Tu fecha la pone'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('invitación personal: se ve completa y «Aceptar» llama una vez a aceptar_invitacion con el código',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion(nombre: 'Elsa', apellido: 'Mora');
    f.respuestasRpc['ver_invitacion'] = <Object?>[fila()];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/$codigo');
    expect(datosDe(f, 'ver_invitacion'), <String, Object?>{'p_clave': codigo});
    expect(find.text('Elsa Mora, te invitaron a'), findsOneWidget);
    expect(find.textContaining('Pagas RD\$'), findsOneWidget);
    expect(find.textContaining('Cobras RD\$'), findsOneWidget);
    expect(find.text('Organiza Berta L.'), findsOneWidget);
    expect(find.textContaining('Ya no quedan lugares'), findsNothing);
    expect(find.textContaining('Van '), findsNothing);
    expect(find.text('Pagas RD\$2,000 cada quincena, el 15 y el 30 (2 números × RD\$1,000). Primera cuota: martes 15 ene 2030.'), findsOneWidget);
    expect(find.text('Unirme'), findsNothing);
    f.demora = const Duration(milliseconds: 30);
    await tester.tap(find.text('Aceptar'));
    await tester.pump();
    await tester.tap(find.text('Aceptar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(veces(f, 'aceptar_invitacion'), 1);
    expect(datosDe(f, 'aceptar_invitacion'), <String, Object?>{'p_codigo': codigo});
    await cerrar(tester);
  });

  testWidgets('«No voy» llama una vez a rechazar_invitacion; un código usado dice el mensaje del servidor',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[fila()];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/$codigo');
    f.fallarCon(ErrorDeServidor('Esa invitación no existe o ya se usó.'));
    await tester.tap(find.text('No voy'));
    await tester.pumpAndSettle();
    // 0.35.4: «No voy» pide confirmar antes de llamar al servidor.
    await tester.tap(find.text('Sí, no voy'));
    await tester.pumpAndSettle();
    expect(find.text('Esa invitación no existe o ya se usó.'), findsOneWidget);
    expect(veces(f, 'rechazar_invitacion'), 1);
    expect(datosDe(f, 'rechazar_invitacion'), <String, Object?>{'p_codigo': codigo});
    await cerrar(tester);
  });

  testWidgets('con la clave general de un san por invitación no aparece «Unirme»', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[fila(personal: false, entranSolos: false)];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    expect(find.text('Este san es por invitación'), findsOneWidget);
    expect(find.text('Unirme'), findsNothing);
    expect(find.text('Aceptar'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('quien organiza comparte el enlace con el código de cada persona y ve cómo va cada quien',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']![0] = filaSan(organizadoraId: 'p-1', estado: 'formando');
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      filaMiembro('m-1', 's-1', 'p-2', 'Berta Luna', 2),
      filaMiembro('m-3', 's-1', null, 'Carlos Ruiz', 0.5, estado: 'invitado'),
      filaMiembro('m-5', 's-1', null, 'Gil Soto', 1, estado: 'rechazo'),
    ];
    f.respuestasRpc['invitaciones_del_san'] = <Object?>[
      <String, Object?>{'miembro_id': 'm-3', 'nombre': 'Carlos Ruiz', 'numeros': 0.5, 'codigo': codigo},
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Invitar'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'invitaciones_del_san'), <String, Object?>{'p_san': 's-1'});
    expect(find.text('Aceptó'), findsOneWidget);
    expect(find.text('No aceptó'), findsOneWidget);
    expect(find.text('Invitación sin responder'), findsOneWidget);
    expect(find.text('Copiar su mensaje'), findsOneWidget);
    await tester.ensureVisible(find.text('Copiar su mensaje'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copiar su mensaje'));
    await tester.pumpAndSettle();
    expect(find.text('Copiamos el mensaje con el enlace.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Copiar su mensaje» tocado dos veces seguidas: el san sigue abierto (no se cierran dos rutas)',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    f.tablas['sanes']![0] = filaSan(organizadoraId: 'p-1', estado: 'formando');
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
      filaMiembro('m-1', 's-1', 'p-2', 'Berta Luna', 2),
      filaMiembro('m-3', 's-1', null, 'Carlos Ruiz', 0.5, estado: 'invitado'),
    ];
    f.respuestasRpc['invitaciones_del_san'] = <Object?>[
      <String, Object?>{'miembro_id': 'm-3', 'nombre': 'Carlos Ruiz', 'numeros': 0.5, 'codigo': codigo},
    ];
    prepararReal(f);
    telefonoReal(tester);
    // Con Inicio debajo: si se cerraran dos rutas, se vería.
    await abrir(tester, '/inicio');
    claveNavegador.currentState!.pushNamed('/san/s-1');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invitar'));
    await tester.pumpAndSettle();
    final Finder boton = find.ancestor(of: find.text('Copiar su mensaje'), matching: find.bySubtype<TextButton>());
    final VoidCallback alTocar = tester.widget<TextButton>(boton.first).onPressed!;
    alTocar();
    alTocar();
    await tester.pumpAndSettle();
    expect(rutaVisible.value, '/san/s-1');
    await cerrar(tester);
  });

  test('«Nuevo san» manda entran_solos', () {
    final SanNuevo n = SanNuevo(
      nombre: 'San abierto',
      cuota: 1000,
      participantes: 4,
      calendario: const Calendario(Frecuencia.mensual, <int>[15]),
      primerPago: DateTime(2030, 1, 15),
      organiza: Gente.yokasta,
      entranSolos: false,
    );
    expect(datosDeCrear(n)['entran_solos'], isFalse);
  });
}
