import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen_base.dart';
import 'package:misan/main.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.35.4: arreglos de la entrada (enlace personal con el san andando, medios, «No voy», invitación guardada y
/// la hoja de términos antes de la invitación). Datos inventados.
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

  /// Un código personal inventado.
  const String codigo = 'aB3-dE5_gH7jK9mN';

  /// Una invitación personal (la de tomar el número de quien sale), como la manda `ver_invitacion`.
  Map<String, Object?> invitacionPersonal() => <String, Object?>{
        'nombre': 'San del colmado', 'modalidad': 'por_numeros', 'frecuencia': 'mensual', 'cuota': 1000,
        'cupo': 4, 'organizadora': 'Berta L.', 'lugares_libres': 0, 'medios': false, 'ganancia_pct': 0,
        'ganancia_por_numero': 0, 'orden': 'sorteo_app', 'dias': <int>[15], 'primera_fecha': '2030-01-15',
        'numeros_por_fecha': 2, 'tope_por_persona': 2, 'entran_solos': false, 'para_nombre': 'Elsa Mora',
        'numeros': 1, 'personal': true, 'por_salida': true, 'sale_nombre': 'Dora Sosa', //
      };

  /// El enlace general de un san (sin persona).
  Map<String, Object?> invitacionGeneral({String modalidad = 'igual', bool medios = false, num libres = 3}) =>
      <String, Object?>{
        'nombre': 'San del colmado',
        'modalidad': modalidad,
        'frecuencia': 'quincenal',
        'cuota': 1000,
        'cupo': 6,
        'organizadora': 'Berta Luna',
        'lugares_libres': libres,
        'medios': medios,
        'ganancia_pct': 0,
        'ganancia_por_numero': 0,
      };

  // ---------- A1: invitación personal con el san activo ----------

  testWidgets('A1: una invitación personal con el san activo se puede aceptar (no dice «ya empezó»)',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion(nombre: 'Elsa', apellido: 'Mora');
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{...invitacionPersonal(), 'estado': 'activo'},
    ];
    prepararReal(f);
    await abrir(tester, '/u/$codigo');
    expect(find.textContaining('ya empezó'), findsNothing);
    expect(find.textContaining('ya terminó'), findsNothing);
    expect(find.text('Aceptar'), findsOneWidget);
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'aceptar_invitacion'), 1);
    expect(datosDe(f, 'aceptar_invitacion'), <String, Object?>{'p_codigo': codigo});
    await cerrar(tester);
  });

  testWidgets('A1: una invitación personal de un san terminado sigue diciendo «ya terminó» y sin botones',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion(nombre: 'Elsa', apellido: 'Mora');
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{...invitacionPersonal(), 'estado': 'terminado'},
    ];
    prepararReal(f);
    await abrir(tester, '/u/$codigo');
    expect(find.text('El san San del colmado ya terminó.'), findsOneWidget);
    expect(find.text('Aceptar'), findsNothing);
    expect(find.text('No voy'), findsNothing);
    await cerrar(tester);
  });

  // ---------- A2: san de medios con tope de ½ ----------

  testWidgets('A2: con tope de ½ por persona, el selector empieza en ½ y se manda 0.5', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      <String, Object?>{
        ...invitacionGeneral(modalidad: 'por_numeros', medios: true, libres: 3),
        'tope_por_persona': 0.5,
      },
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cuántos números quieres llevar?'), findsOneWidget);
    expect(find.textContaining('Pagas RD\$500 cada quincena'), findsOneWidget);
    f.fallarCon(ErrorDeServidor('Fallo inventado'));
    await tester.pump(const Duration(milliseconds: 700)); // pasa el bloqueo de «Sí, entrar»
    await tester.tap(find.text('Sí, entrar'));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'unirse_con_clave'), <String, Object?>{'p_clave': 'ABCD-EFGH', 'p_numeros': 0.5});
    await cerrar(tester);
  });

  testWidgets('A2: sin tope, el selector sigue empezando en 1 número', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[
      invitacionGeneral(modalidad: 'por_numeros', medios: true, libres: 3),
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pagas RD\$1,000 cada quincena'), findsOneWidget);
    await cerrar(tester);
  });

  // ---------- A3: «No voy» pide confirmar ----------

  testWidgets('A3: «No voy» no llama a rechazar_invitacion hasta «Sí, no voy»; con «Volver», nunca',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion(nombre: 'Elsa', apellido: 'Mora');
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacionPersonal()];
    prepararReal(f);
    await abrir(tester, '/u/$codigo');
    await tester.tap(find.text('No voy'));
    await tester.pumpAndSettle();
    expect(find.text('¿Seguro que no vas?'), findsOneWidget);
    expect(find.text('Para entrar después tendrías que pedirle otro enlace a quien organiza.'), findsOneWidget);
    expect(veces(f, 'rechazar_invitacion'), 0);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('¿Seguro que no vas?'), findsNothing);
    expect(veces(f, 'rechazar_invitacion'), 0);
    await tester.tap(find.text('No voy'));
    await tester.pumpAndSettle();
    expect(veces(f, 'rechazar_invitacion'), 0);
    await tester.tap(find.text('Sí, no voy'));
    await tester.pumpAndSettle();
    expect(veces(f, 'rechazar_invitacion'), 1);
    expect(datosDe(f, 'rechazar_invitacion'), <String, Object?>{'p_codigo': codigo});
    await cerrar(tester);
  });

  // ---------- A4: «Entrar para responder» guarda la invitación ----------

  testWidgets('A4: sin sesión, «Entrar para responder» guarda la invitación en el navegador',
      (WidgetTester tester) async {
    usarAlmacenDeInvitacion(AlmacenEnMemoria());
    addTearDown(() {
      usarAlmacenDeInvitacion(const AlmacenNulo());
      invitacionPendiente = null;
    });
    final ServidorFalso f = ServidorFalso();
    // Sin lugares libres: al leerla no se guarda; solo al tocar «Entrar para responder».
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacionPersonal()];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/$codigo');
    expect(invitacionGuardada, isNull);
    await tester.tap(find.text('Entrar para responder'));
    await tester.pumpAndSettle();
    expect(invitacionGuardada, codigo);
    expect(invitacionPendiente, codigo);
    await cerrar(tester);
  });

  // ---------- A5: la hoja de términos va antes que la invitación pendiente ----------

  testWidgets('A5: con términos sin aceptar, la invitación pendiente se abre después de «Acepto y sigo»',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.tablas['personas']!.first['terminos_version'] = null;
    f.tablas['personas']!.first['terminos_aceptados_en'] = null;
    f.respuestasRpc['ver_invitacion'] = <Object?>[invitacionGeneral()];
    prepararReal(f);
    invitacionPendiente = 'ABCDEFGH';
    addTearDown(() => invitacionPendiente = null);
    await abrir(tester, '/inicio');
    expect(find.text('Antes de seguir'), findsOneWidget);
    expect(find.text('Berta Luna te invita a su san'), findsNothing);
    await tester.tap(find.text('Acepto y sigo'));
    await tester.pumpAndSettle();
    expect(veces(f, 'aceptar_terminos'), 1);
    expect(find.text('Antes de seguir'), findsNothing);
    expect(find.text('Berta Luna te invita a su san'), findsOneWidget);
    await cerrar(tester);
  });
}
