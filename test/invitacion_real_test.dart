import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/invitacion_real.dart' show esYaEstasEnElSan;
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/servidor/servidor.dart';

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

  /// Lo que devuelve `ver_invitacion` (una fila de la tabla que devuelve la función).
  Map<String, Object?> filaInvitacion({String modalidad = 'igual', bool medios = false, num libres = 3}) =>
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

  test('la clave del enlace y el enlace de la versión conectada', () {
    expect(claveNormal('abcd efgh'), 'ABCD-EFGH');
    expect(claveNormal('ABCD-EFGH'), 'ABCD-EFGH');
    expect(enlaceDeInvitacion('ABCD-EFGH'), 'https://duralt.github.io/misan/beta/#/u/ABCDEFGH');
  });

  testWidgets('sin sesión se ve la invitación; al entrar se vuelve a ella y «Unirme» llama a unirse_con_clave',
      (WidgetTester tester) async {
    const String correo = 'ana@ejemplo.com';
    final ServidorFalso f = ServidorFalso();
    final String yoId = 'persona-${correo.hashCode.abs()}';
    f.tablas['personas']!.add(<String, Object?>{
      'id': yoId,
      'nombre': 'Ana',
      'apellido': 'Pérez',
      'foto_path': null,
      'encontrable': true,
    });
    f.respuestasRpc['ver_invitacion'] = <Object?>[filaInvitacion()];
    f.respuestasRpc['unirse_con_clave'] = 'm-5';
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion != 'unirse_con_clave') return;
      f.tablas['sanes']!.add(filaSan(
          id: 's-7', nombre: 'San del colmado', modalidad: 'igual', cupo: 6, numerosPorFecha: 1, tope: null,
          medios: false, estado: 'formando', clave: 'ABCD-EFGH'));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-1', 's-7', 'p-2', 'Berta Luna', 1, rol: 'organizadora'),
        filaMiembro('m-5', 's-7', yoId, 'Ana Pérez', 1),
      ];
    };
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    expect(find.text('Berta Luna te invita a su san'), findsOneWidget);
    expect(find.text('San del colmado'), findsOneWidget);
    expect(find.text('Aceptar invitación'), findsOneWidget);
    expect(find.text('Ahora no'), findsOneWidget);
    expect(datosDe(f, 'ver_invitacion'), <String, Object?>{'p_clave': 'ABCD-EFGH'});
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Tu correo'), findsOneWidget);
    expect(invitacionPendiente, 'ABCDEFGH');
    await tester.enterText(find.byType(TextField), correo);
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    // De vuelta en la invitación, ya con sesión.
    expect(invitacionPendiente, isNull);
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('Berta Luna te invitó al san San del colmado. ¿Estás de acuerdo?'), findsOneWidget);
    expect(find.text('Llevas 1 número: RD\$1,000 cada quincena.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700)); // pasa el bloqueo de «Sí, entrar»
    await tester.tap(find.text('Sí, entrar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'unirse_con_clave'), 1);
    expect(datosDe(f, 'unirse_con_clave'), <String, Object?>{'p_clave': 'ABCD-EFGH', 'p_numeros': 1});
    // Abre el san al que entró.
    expect(find.text('San del colmado'), findsWidgets);
    expect(find.text('Berta Luna'), findsNothing); // la pestaña Cobros: todavía sin fechas
    expect(find.text('Todavía no hay fechas'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('por números con medios: se escoge ½ y se manda 0.5; el error del servidor se ve',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[filaInvitacion(modalidad: 'por_numeros', medios: true, libres: 2)];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    expect(find.text('RD\$1,000 el número'), findsOneWidget);
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cuántos números quieres llevar?'), findsOneWidget);
    await tester.tap(find.byTooltip('Uno menos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pagas RD\$500 cada quincena'), findsOneWidget);
    f.fallarCon(ErrorDeServidor('Solo quedan 2 números'));
    await tester.pump(const Duration(milliseconds: 700)); // pasa el bloqueo de «Sí, entrar»
    await tester.tap(find.text('Sí, entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Solo quedan 2 números'), findsOneWidget);
    expect(datosDe(f, 'unirse_con_clave'), <String, Object?>{'p_clave': 'ABCD-EFGH', 'p_numeros': 0.5});
    await cerrar(tester);
  });

  testWidgets('«Sí, entrar» no entra con un segundo toque rápido; tras esperar, entra una sola vez',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[filaInvitacion()];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pump();
    await tester.tap(find.text('Sí, entrar'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Sí, entrar'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(veces(f, 'unirse_con_clave'), 0);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Sí, entrar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'unirse_con_clave'), 1);
    await cerrar(tester);
  });

  // Error reportado en el piloto (0.34.6): «Ya estás en este san» al aceptar después de escoger los números.
  testWidgets('quien ya está en el san abre otra vez el enlace general: ve «Ya estás» y «Ver el san», sin «Aceptar»',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[filaInvitacion(modalidad: 'por_numeros', libres: 2)];
    f.tablas['sanes']!.add(filaSan(
        id: 's-7', nombre: 'San del colmado', modalidad: 'por_numeros', cupo: 6, numerosPorFecha: 1, tope: null,
        medios: false, estado: 'formando', clave: 'ABCD-EFGH'));
    f.tablas['miembros'] = <Map<String, Object?>>[
      filaMiembro('m-1', 's-7', 'p-2', 'Berta Luna', 1, rol: 'organizadora'),
      filaMiembro('m-5', 's-7', 'p-1', 'Ana Pérez', 2),
    ];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    expect(find.text('Ya estás en San del colmado'), findsOneWidget);
    expect(find.text('Aceptar invitación'), findsNothing);
    expect(find.text('Ver el san'), findsOneWidget);
    await tester.tap(find.text('Ver el san'));
    await tester.pumpAndSettle();
    expect(veces(f, 'unirse_con_clave'), 0);
    expect(find.text('Invitación'), findsNothing);
    expect(find.text('San del colmado'), findsWidgets);
    expect(invitacionGuardada, isNull);
    await cerrar(tester);
  });

  testWidgets('si el servidor dice «Ya estás en este san» (un toque anterior sí llegó), se abre el san y no hay error',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[filaInvitacion(modalidad: 'por_numeros', libres: 2)];
    f.alLlamar = (String funcion, Map<String, Object?> datos) {
      if (funcion != 'unirse_con_clave') return;
      // El servidor ya lo tenía dentro (la primera vez sí entró) y responde con el error.
      f.tablas['sanes']!.add(filaSan(
          id: 's-7', nombre: 'San del colmado', modalidad: 'por_numeros', cupo: 6, numerosPorFecha: 1, tope: null,
          medios: false, estado: 'formando', clave: 'ABCD-EFGH'));
      f.tablas['miembros'] = <Map<String, Object?>>[
        filaMiembro('m-1', 's-7', 'p-2', 'Berta Luna', 1, rol: 'organizadora'),
        filaMiembro('m-5', 's-7', 'p-1', 'Ana Pérez', 2),
      ];
      throw ErrorDeServidor('Ya estás en este san');
    };
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    await tester.tap(find.text('Aceptar invitación'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Uno más'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700)); // pasa el bloqueo de «Sí, entrar»
    await tester.tap(find.text('Sí, entrar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'unirse_con_clave'), 1);
    expect(find.text('Ya estás en este san'), findsNothing);
    expect(find.text('Volver a Inicio'), findsNothing);
    expect(find.text('Invitación'), findsNothing);
    expect(find.text('Ya estabas en San del colmado.'), findsOneWidget);
    expect(find.text('San del colmado'), findsWidgets);
    await cerrar(tester);
  });

  test('«Ya estás en este san» se reconoce con o sin punto, y no otros errores', () {
    expect(esYaEstasEnElSan('Ya estás en este san'), isTrue);
    expect(esYaEstasEnElSan('Ya estás en este san.'), isTrue);
    expect(esYaEstasEnElSan('Solo quedan 2 números'), isFalse);
  });

  testWidgets('un san que ya empezó lo dice distinto a un código que no existe', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[<String, Object?>{...filaInvitacion(), 'estado': 'activo'}];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ABCDEFGH');
    expect(find.text('El san San del colmado ya empezó: ya no se puede entrar con este enlace.'), findsOneWidget);
    expect(find.text('Aceptar invitación'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('una clave que ya no está abierta lo dice', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['ver_invitacion'] = <Object?>[];
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/u/ZZZZ9999');
    expect(find.text('Ese enlace o código no existe. Revisa que esté completo.'), findsOneWidget);
    expect(find.text('Unirme'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('«Te invitaron»: aceptar llama una vez a responder_invitacion con mi fila', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    // Ana (p-1) todavía no acepta.
    f.tablas['miembros']![1] = filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, estado: 'invitado');
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester);
    expect(find.text('1 invitación sin responder'), findsOneWidget);
    await tester.tap(find.text('1 invitación sin responder'));
    await tester.pumpAndSettle();
    expect(find.text('San de ejemplo'), findsOneWidget);
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'responder_invitacion'), 1);
    expect(datosDe(f, 'responder_invitacion'), <String, Object?>{'p_miembro': 'm-2', 'p_acepta': true});
    await cerrar(tester);
  });

  testWidgets('quien organiza ve quién falta por aceptar, lo puede quitar y copia el enlace',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    ponerSanDeEjemplo(f);
    // Ahora organiza Ana (p-1) y el san se está armando; Carlos sigue invitado.
    f.tablas['sanes']![0] = filaSan(organizadoraId: 'p-1', estado: 'formando');
    f.tablas['miembros']![0] = filaMiembro('m-1', 's-1', 'p-2', 'Berta Luna', 2);
    f.tablas['miembros']![1] = filaMiembro('m-2', 's-1', 'p-1', 'Ana Pérez', 1, rol: 'organizadora');
    prepararReal(f);
    telefonoReal(tester);
    await abrir(tester, '/san/s-1');
    await tester.tap(find.text('Miembros'));
    await tester.pumpAndSettle();
    expect(find.textContaining('· Falta que acepte'), findsOneWidget);
    await tester.ensureVisible(find.text('Quitar la invitación'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar la invitación'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    expect(veces(f, 'retirar_invitacion'), 1);
    expect(datosDe(f, 'retirar_invitacion'), <String, Object?>{'p_san': 's-1', 'p_miembro': 'm-3'});
    await tester.tap(find.text('Invitar'));
    await tester.pumpAndSettle();
    // 0.20.5: el enlace del san va primero aunque esté apagado; compartirlo lo enciende.
    expect(find.text('Enlace del san'), findsOneWidget);
    expect(find.text('Dejar entrar con el enlace del san'), findsOneWidget);
    expect(find.text('Apagado: solo entra quien tú agregues.'), findsOneWidget);
    await cerrar(tester);
  });
}
