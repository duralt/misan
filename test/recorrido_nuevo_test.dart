import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'nuevo_ayuda.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/main.dart';
import 'package:misan/pantallas/armar.dart';
import 'package:misan/real/acciones_reales.dart' show invitacionesEnviadas;
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/servidor.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.20.3: una persona nueva crea un san de cuota igual y puede seguir en cada paso: agregar gente
/// (el cupo crece con `cambiar_cupo`), invitar, sortear y empezar. Modo real con el servidor falso.
void main() {
  Future<void> abrir(WidgetTester tester, String ruta) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  /// Toca el botón con [texto]; si no está (calle sin salida) la prueba falla con ese paso.
  Future<void> seguir(WidgetTester tester, String texto, {String paso = ''}) async {
    // «Listo» pasa a decir «Listo: enviar las invitaciones» si hay personas con su enlace.
    final Finder f = texto == 'Listo' && find.text('Listo').evaluate().isEmpty
        ? find.text('Listo: enviar las invitaciones')
        : find.text(texto);
    expect(f, findsWidgets, reason: 'No hay «$texto» para seguir${paso.isEmpty ? '' : ' ($paso)'}');
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  Map<String, Object?> datosDe(ServidorFalso f, String funcion) =>
      f.datosRpc.lastWhere(((String, Map<String, Object?>) d) => d.$1 == funcion).$2;

  /// Un servidor falso que hace lo justo: crea el san igual (cupo 1, solo quien organiza), cambia el
  /// cupo, arma la gente y las fechas, sortea y empieza.
  int enlacesCreados = 0;

  ServidorFalso servidorQueArma() {
    enlacesCreados = 0;
    final ServidorFalso f = servidorConSesion();
    f.respuestasRpc['crear_san'] = 's-9';
    f.respuestasRpc['sortear_reparto'] = <String, Object?>{'ok': true, 'clave': 'K7M2-Q9XA'};
    f.alLlamar = (String funcion, Map<String, Object?> d) {
      switch (funcion) {
        case 'crear_san':
          f.tablas['sanes']!.add(filaSan(
            id: 's-9', nombre: 'San de prueba', modalidad: 'igual', cupo: 1, numerosPorFecha: 1, tope: null,
            medios: false, estado: 'formando', organizadoraId: 'p-1'));
          f.tablas['miembros'] = <Map<String, Object?>>[
            filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
          ];
          break;
        case 'cambiar_cupo':
          f.tablas['sanes']![0] = <String, Object?>{...f.tablas['sanes']![0], 'cupo': d['p_cupo']};
          break;
        case 'agregar_enlace':
          final int n = ++enlacesCreados;
          final String id = 'm-${20 + n}';
          final String nombre = (d['p_para'] as String?) ?? 'Invitación $n';
          f.tablas['miembros']!.add(filaMiembro(id, 's-9', null, nombre, d['p_numeros']! as num, estado: 'invitado'));
          f.respuestasRpc['agregar_enlace'] = <Object?>[
            <String, Object?>{'miembro_id': id, 'codigo': 'cod$n-aB3dE5gH7jK9mN'},
          ];
          break;
        case 'armar_san':
          // El cupo viaja en la misma llamada (`p_cupo`).
          if (d.containsKey('p_cupo')) {
            f.tablas['sanes']![0] = <String, Object?>{...f.tablas['sanes']![0], 'cupo': d['p_cupo']};
          }
          final List<Object?> fechas = d['p_fechas']! as List<Object?>;
          f.tablas['fechas'] = <Map<String, Object?>>[
            for (final Object? x in fechas)
              filaFecha('f-${(x! as Map)['n']}', 's-9', (x as Map)['n']! as int, x['fecha']! as String),
          ];
          int k = 10;
          final List<Map<String, Object?>> antes = f.tablas['miembros']!;
          f.tablas['miembros'] = <Map<String, Object?>>[antes.first];
          for (final Object? x in d['p_gente']! as List<Object?>) {
            final Map<Object?, Object?> g = x! as Map<Object?, Object?>;
            if (g['yo'] == true) continue;
            if (g['miembro_id'] != null) {
              f.tablas['miembros']!.add(antes.firstWhere((Map<String, Object?> m) => m['id'] == g['miembro_id']));
              continue;
            }
            final bool sinApp = g['sin_app'] == true;
            f.tablas['miembros']!.add(<String, Object?>{
              ...filaMiembro('m-${k++}', 's-9', null, '${g['nombre']}', 1, estado: sinApp ? 'activo' : 'invitado'),
              'sin_app': sinApp,
            });
          }
          break;
        case 'sortear_reparto':
          f.tablas['sorteos'] = <Map<String, Object?>>[
            <String, Object?>{'san_id': 's-9', 'fecha_id': null, 'semilla': 'K7M2-Q9XA', 'hecho': '2030-01-01T10:00:00Z'},
          ];
          final List<Map<String, Object?>> gente = f.tablas['miembros']!;
          f.tablas['cobros'] = <Map<String, Object?>>[
            for (int i = 0; i < gente.length && i < f.tablas['fechas']!.length; i++)
              filaCobro('c-$i', 'f-${i + 1}', '${gente[i]['id']}', 1,
                  via: gente[i]['sin_app'] == true ? 'organizadora' : 'directo'),
          ];
          break;
        case 'activar_san':
          f.tablas['sanes']![0] = <String, Object?>{...f.tablas['sanes']![0], 'estado': 'activo'};
          break;
      }
    };
    return f;
  }

  Future<void> crearSanIgual(WidgetTester tester) async {
    await abrir(tester, '/nuevo');
    await llegarAlResumen(tester, cuota: '500');
    await seguir(tester, 'Crear san', paso: 'crear');
    expect(find.text('¿Cómo vas a llenar tu san?'), findsOneWidget);
    await seguir(tester, 'Las llevo yo', paso: 'elegir cómo llenarlo');
  }

  Future<void> agregar(WidgetTester tester, String nombre, {String? celular, bool sinApp = false}) async {
    await seguir(tester, 'Agregar persona', paso: 'agregar $nombre');
    if (sinApp) {
      await tester.tap(find.text('La llevo yo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nombre'), nombre);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
    } else {
      // «Con su enlace»: se agrega ya en el servidor; el nombre es solo «para quién es».
      await tester.enterText(find.widgetWithText(TextField, '¿A quién se lo mandas? (opcional)'), nombre);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar'));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('recorrido completo: crear san igual → agregar gente → invitar → sortear → empezar',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorQueArma();
    f.respuestasRpc['invitaciones_del_san'] = <Object?>[
      <String, Object?>{'miembro_id': 'm-21', 'codigo': 'aB3-dE5_gH7jK9mN'},
    ];
    prepararReal(f);
    await crearSanIgual(tester);
    // Un san de cuota igual también va a poner la gente y las fechas.
    expect(find.byType(PantallaArmar), findsOneWidget, reason: 'Después de crear no se abrió «Personas y fechas»');
    await agregar(tester, 'Elsa Mora', celular: '8095550101');
    await agregar(tester, 'Gil Soto', sinApp: true);
    await seguir(tester, 'Listo', paso: 'guardar la gente');
    // Al terminar de armar se abre «Invitaciones» para quien tiene la app.
    expect(find.widgetWithText(AppBar, 'Invitaciones'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    // El cupo va dentro de `armar_san`: ya no hay una llamada aparte.
    // Elsa tiene enlace: se agrega ya en el servidor y antes sube el cupo (una vez).
    expect(veces(f, 'cambiar_cupo'), 1);
    expect(datosDe(f, 'armar_san')['p_cupo'], 3);
    expect(veces(f, 'armar_san'), 1);
    // Antes de sortear, las fechas no tienen quién cobra: «Sin turno todavía», sin «Total RD$0».
    expect(find.text('Sin turno todavía'), findsWidgets);
    expect(find.text('Total'), findsNothing);
    // Invitar enseña el enlace de quien tiene la app; quien va sin la app no «aceptó».
    await seguir(tester, 'Invitar', paso: 'invitar');
    expect(find.text('Elsa Mora'), findsWidgets);
    expect(find.text('Sin la app · la llevas tú'), findsOneWidget);
    expect(find.text('Aceptó'), findsNothing);
    await seguir(tester, 'Copiar su código', paso: 'código de Elsa');
    // Mientras Elsa no acepte no se sortea, y se dice por qué.
    // 0.37.0 (teléfono): lo dice el bloque «Para empezar…» de arriba; abajo no se repite, y «Empezar el san» lo
    // lleva en su tooltip.
    expect(find.text('Para empezar faltan 1'), findsOneWidget);
    expect(find.text('Aceptaron 2 de 3'), findsOneWidget);
    expect(find.text('Falta que acepten 1 de 3. Ver quiénes ›'), findsNothing);
    expect(find.byTooltip('Falta que acepten 1 de 3. Ver quiénes ›'), findsOneWidget);
    // Elsa acepta (en el servidor) y la app vuelve a leer.
    f.tablas['miembros'] = <Map<String, Object?>>[
      for (final Map<String, Object?> m in f.tablas['miembros']!)
        m['id'] == 'm-21' ? <String, Object?>{...m, 'estado': 'activo', 'persona_id': 'p-5'} : m,
    ];
    await sanesReales.cargar();
    await tester.pumpAndSettle();
    await seguir(tester, 'Sortear', paso: 'sortear');
    expect(veces(f, 'sortear_reparto'), 1);
    // El resultado se ve: cada fecha con quién cobra, y cómo se comprueba.
    expect(find.text('Así quedó'), findsOneWidget);
    expect(find.text('Elsa M.'), findsWidgets);
    expect(find.text('¿Cómo se comprueba?'), findsOneWidget);
    await seguir(tester, 'Entendido', paso: 'cerrar el resultado');
    await seguir(tester, 'Miembros', paso: 'ver miembros');
    expect(find.text('Se sorteó en la app.'), findsOneWidget);
    expect(find.text('Los números los asignó quien organiza.'), findsNothing);
    await seguir(tester, 'Empezar el san', paso: 'empezar');
    await seguir(tester, 'Empezar', paso: 'confirmar empezar');
    expect(veces(f, 'activar_san'), 1);
    expect(datosDe(f, 'activar_san'), <String, Object?>{'p_san': 's-9'});
    await cerrar(tester);
  });

  testWidgets('san igual con cupo 1: «Agregar personas» → tres personas → armar_san con p_cupo 4',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorQueArma();
    prepararReal(f);
    f.alLlamar!('crear_san', const <String, Object?>{});
    f.datosRpc.clear();
    await abrir(tester, '/san/s-9');
    expect(find.text('Agrega al menos otra persona.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Empezar el san')).onPressed, isNull);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Sortear')).onPressed, isNull);
    expect(find.bySemanticsLabel(RegExp(r'· 1 turno')), findsOneWidget);
    await seguir(tester, 'Agregar personas', paso: 'barra');
    expect(find.byType(PantallaArmar), findsOneWidget);
    await agregar(tester, 'Elsa Mora', sinApp: true);
    await agregar(tester, 'Gil Soto', sinApp: true);
    await agregar(tester, 'Ivo Paz', sinApp: true);
    await seguir(tester, 'Listo');
    expect(veces(f, 'cambiar_cupo'), 0);
    expect(veces(f, 'armar_san'), 1);
    expect(datosDe(f, 'armar_san')['p_cupo'], 4);
    expect(find.bySemanticsLabel(RegExp(r'· 4 turnos')), findsOneWidget);
    expect(find.text('4 turnos'), findsOneWidget);
    expect(find.text('Personas y fechas'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('si el guardado se niega, su mensaje queda fijo en pantalla y no se llamó a cambiar_cupo',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorQueArma();
    prepararReal(f);
    f.alLlamar!('crear_san', const <String, Object?>{});
    await abrir(tester, '/san/s-9');
    await seguir(tester, 'Agregar personas');
    await agregar(tester, 'Elsa Mora', sinApp: true);
    f.fallarCon(ErrorDeServidor('El san ya empezó'));
    await seguir(tester, 'Listo');
    expect(find.text('El san ya empezó'), findsOneWidget);
    expect(veces(f, 'cambiar_cupo'), 0);
    // Sigue en «Personas y fechas» con lo que se armó.
    expect(find.byType(PantallaArmar), findsOneWidget);
    expect(find.text('Elsa Mora'), findsWidgets);
    await cerrar(tester);
  });

  testWidgets('servidor viejo (sin p_cupo): cambiar_cupo y armar_san, y si el armado falla se devuelve el cupo',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorQueArma();
    prepararReal(f);
    f.alLlamar!('crear_san', const <String, Object?>{});
    final void Function(String, Map<String, Object?>) normal = f.alLlamar!;
    f.alLlamar = (String funcion, Map<String, Object?> d) {
      if (funcion == 'armar_san' && d.containsKey('p_cupo')) {
        throw ErrorDeServidor('Algo salió mal.', funcionNoExiste: true);
      }
      if (funcion == 'armar_san') throw ErrorDeServidor('Hay un teléfono repetido');
      normal(funcion, d);
    };
    await abrir(tester, '/san/s-9');
    await seguir(tester, 'Agregar personas');
    await agregar(tester, 'Elsa Mora', sinApp: true);
    await seguir(tester, 'Listo');
    // Primero subió el cupo a 2 y, como el armado falló, volvió a 1.
    final List<Object?> cupos = <Object?>[
      for (final (String, Map<String, Object?>) d in f.datosRpc)
        if (d.$1 == 'cambiar_cupo') d.$2['p_cupo'],
    ];
    expect(cupos, <Object?>[2, 1]);
    expect(find.text('Hay un teléfono repetido'), findsOneWidget);
    expect(find.byType(PantallaArmar), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Invitar» sin nadie: el vacío con «Agregar personas» y el código del san se enciende ahí mismo',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorQueArma();
    prepararReal(f);
    f.alLlamar!('crear_san', const <String, Object?>{});
    await abrir(tester, '/san/s-9');
    await seguir(tester, 'Invitar');
    expect(find.text('Todavía no has agregado a nadie'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Agregar personas'), findsWidgets);
    expect(find.text('Enlace del san'), findsOneWidget);
    expect(find.textContaining('ABCD'), findsWidgets);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(datosDe(f, 'cambiar_entran_solos'), <String, Object?>{'p_san': 's-9', 'p_si': true});
    // La hoja sigue abierta. Solo cabe quien organiza: el san está completo.
    expect(find.textContaining('El san está completo (1 de 1)'), findsOneWidget);
    await cerrar(tester);
  });

  /// Como [servidorQueArma], y quien organiza puede leer el celular de quienes agregó con celular
  /// (menos de [sinContacto]: de ese no se guarda el celular).
  ServidorFalso servidorConContactos({String? sinContacto}) {
    final ServidorFalso f = servidorQueArma();
    final void Function(String, Map<String, Object?>)? antes = f.alLlamar;
    f.alLlamar = (String funcion, Map<String, Object?> d) {
      antes?.call(funcion, d);
      if (funcion != 'armar_san') return;
      final List<Object?> gente = d['p_gente']! as List<Object?>;
      f.tablas['miembros_contacto'] = <Map<String, Object?>>[];
      int k = 10;
      for (final Object? x in gente) {
        final Map<Object?, Object?> g = x! as Map<Object?, Object?>;
        if (g['yo'] == true) continue;
        final String fila = 'm-${k++}';
        if (g['telefono'] != null && '${g['telefono']}'.isNotEmpty && g['nombre'] != sinContacto) {
          f.tablas['miembros_contacto']!.add(<String, Object?>{'miembro_id': fila, 'telefono': '+18095550101'});
        }
      }
    };
    return f;
  }

  const String enlaceElsa = 'https://duralt.github.io/misan/beta/#/u/aB3-dE5_gH7jK9mN';

  group('0.22.13: invitar por WhatsApp al terminar de armar', () {
    setUp(() {
      enlacesAbiertos.clear();
      invitacionesEnviadas.clear();
    });

    Future<ServidorFalso> armarConTres(WidgetTester tester) async {
      final ServidorFalso f = servidorConContactos(sinContacto: 'Hugo Paz');
      f.respuestasRpc['invitaciones_del_san'] = <Object?>[
        <String, Object?>{'miembro_id': 'm-21', 'nombre': 'Elsa Mora', 'numeros': 1, 'codigo': 'aB3-dE5_gH7jK9mN'},
        <String, Object?>{'miembro_id': 'm-22', 'nombre': 'Hugo Paz', 'numeros': 1, 'codigo': 'zZ9-yY8_xX7wV6uT'},
      ];
      prepararReal(f);
      await crearSanIgual(tester);
      await agregar(tester, 'Elsa Mora', celular: '8095550101');
      await agregar(tester, 'Hugo Paz', celular: '8095550102');
      await agregar(tester, 'Gil Soto', sinApp: true);
      await seguir(tester, 'Listo', paso: 'guardar la gente');
      return f;
    }

    testWidgets('«Enviar a todos, uno por uno»: orden, saltar y el cierre', (WidgetTester tester) async {
      await armarConTres(tester);
      expect(find.text('Enviar a todos, uno por uno (2)'), findsOneWidget);
      await tester.tap(find.text('Enviar a todos, uno por uno (2)'));
      await tester.pumpAndSettle();
      expect(find.text('1 de 2'), findsOneWidget);
      expect(find.text('Elsa Mora'), findsOneWidget);
      await tester.tap(find.text('Enviar a Elsa Mora por WhatsApp'));
      await tester.pumpAndSettle();
      // Abrió en ese toque, queda «Enviada» y pasa sola a la siguiente.
      expect(enlacesAbiertos.length, 1);
      expect(Uri.parse(enlacesAbiertos.single).queryParameters['text'], startsWith('Hola Elsa Mora, '));
      expect(find.text('2 de 2'), findsOneWidget);
      expect(find.text('Hugo Paz'), findsOneWidget);
      await tester.tap(find.text('Saltar'));
      await tester.pumpAndSettle();
      expect(find.text('Listo: enviaste 1 invitación.'), findsOneWidget);
      expect(enlacesAbiertos.length, 1);
      await tester.tap(find.text('Ver la lista'));
      await tester.pumpAndSettle();
      // H10: no se afirma «enviada» ni «sin enviar» (el servidor no lo sabe): las dos faltan por aceptar.
      expect(find.text('Sin aceptar'), findsNWidgets(2));
      expect(find.text('Enviada · falta que acepte'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('«Listo» abre «Invitaciones»: con celular va a su chat con su mensaje; sin él, wa.me/?text=; «La llevo yo» no sale',
        (WidgetTester tester) async {
      await armarConTres(tester);
      expect(find.widgetWithText(AppBar, 'Invitaciones'), findsOneWidget);
      expect(find.text('Elsa Mora'), findsOneWidget);
      expect(find.text('Hugo Paz'), findsOneWidget);
      expect(find.text('Gil Soto'), findsNothing);
      expect(find.text('Enviar invitación'), findsNWidgets(2));
      expect(find.text('Sin aceptar'), findsNWidgets(2));
      expect(find.text('Sin enviar'), findsNothing);
      await tester.tap(find.text('Enviar invitación').first);
      await tester.pumpAndSettle();
      expect(enlacesAbiertos.length, 1);
      expect(enlacesAbiertos.single, startsWith('https://wa.me/?text='));
      final String textoElsa = Uri.parse(enlacesAbiertos.single).queryParameters['text']!;
      expect(textoElsa, startsWith('Hola Elsa Mora, '));
      expect(textoElsa, contains('te invita a su san “San de prueba” en MiSan'));
      expect(textoElsa, endsWith('Entra aquí para ver los detalles y aceptar o no: $enlaceElsa'));
      expect(find.text('Sin aceptar'), findsNWidgets(2));
      await tester.tap(find.text('Copiar su mensaje').first);
      await tester.pumpAndSettle();
      expect(enlacesAbiertos.length, 1);
      expect(find.text('Copiamos el mensaje con el enlace.'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Invitaciones'), findsNothing);
      expect(find.byType(PantallaArmar), findsNothing);
      await cerrar(tester);
    });

    testWidgets('en Miembros la misma persona sigue con su botón hasta que acepta', (WidgetTester tester) async {
      final ServidorFalso f = await armarConTres(tester);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await seguir(tester, 'Invitar', paso: 'invitar');
      // Sin celular (entraron por su enlace), el botón de cada una copia su mensaje.
      expect(find.text('Copiar su mensaje'), findsNWidgets(2));
      await tester.tap(find.text('Copiar su mensaje').first);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 9));
      // Elsa acepta: ya no hay botón para ella.
      enlacesAbiertos.clear();
      f.tablas['miembros'] = <Map<String, Object?>>[
        for (final Map<String, Object?> m in f.tablas['miembros']!)
          m['id'] == 'm-21' ? <String, Object?>{...m, 'estado': 'activo', 'persona_id': 'p-5'} : m,
      ];
      f.respuestasRpc['invitaciones_del_san'] = <Object?>[
        <String, Object?>{'miembro_id': 'm-22', 'nombre': 'Hugo Paz', 'numeros': 1, 'codigo': 'zZ9-yY8_xX7wV6uT'},
      ];
      await tester.pumpWidget(const MisanApp(rutaInicial: '/san/s-9'));
      await tester.pumpAndSettle();
      await sanesReales.cargar();
      await tester.pumpAndSettle();
      await seguir(tester, 'Invitar', paso: 'invitar otra vez');
      expect(find.text('Aceptó'), findsOneWidget);
      expect(find.text('Copiar su mensaje'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('si solo hay personas que llevas tú, no se abre ninguna lista', (WidgetTester tester) async {
      final ServidorFalso f = servidorConContactos();
      f.respuestasRpc['invitaciones_del_san'] = <Object?>[];
      prepararReal(f);
      await crearSanIgual(tester);
      await agregar(tester, 'Gil Soto', sinApp: true);
      await seguir(tester, 'Listo', paso: 'guardar la gente');
      expect(find.widgetWithText(AppBar, 'Invitaciones'), findsNothing);
      await cerrar(tester);
    });
  });

  group('0.31.0: «Con su enlace»', () {
    /// Agrega a Elsa con su enlace; la hoja sigue abierta con «Enviarle…», «Copiar…» y «Cerrar». [despues]
    /// es lo que se toca en la hoja antes de cerrarla (nada = solo cerrar).
    Future<ServidorFalso> conElsa(WidgetTester tester, {String? despues}) async {
      enlacesAbiertos.clear();
      invitacionesEnviadas.clear();
      final ServidorFalso f = servidorQueArma();
      prepararReal(f);
      await crearSanIgual(tester);
      await seguir(tester, 'Agregar persona', paso: 'abrir la hoja');
      expect(find.widgetWithText(TextField, 'Teléfono'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, '¿A quién se lo mandas? (opcional)'), 'Elsa');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Listo: agregamos a Elsa.'), findsOneWidget);
      expect(enlacesAbiertos, isEmpty, reason: 'agregar no abre nada: va en un toque nuevo');
      if (despues != null) {
        await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text(despues)));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      return f;
    }

    testWidgets('«Enviarle la invitación por WhatsApp» (tras agregar): una sola llamada a agregar_enlace, abre wa.me y sin marca de teléfono',
        (WidgetTester tester) async {
      final ServidorFalso f = await conElsa(tester, despues: 'Enviarle la invitación por WhatsApp');
      expect(veces(f, 'agregar_enlace'), 1);
      expect(datosDe(f, 'agregar_enlace')['p_para'], 'Elsa');
      expect(enlacesAbiertos.length, 1);
      expect(enlacesAbiertos.single, startsWith('https://wa.me/?text='));
      final String texto = Uri.parse(enlacesAbiertos.single).queryParameters['text']!;
      expect(texto, startsWith('Hola Elsa, '));
      expect(texto, contains('cod1-aB3dE5gH7jK9mN'));
      expect(find.text('Sin aceptar'), findsOneWidget);
      expect(find.text('Enviarle la invitación'), findsOneWidget);
      expect(find.text('Copiar el mensaje'), findsOneWidget);
      expect(find.text('Falta el teléfono'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('«Copiar el mensaje» (tras agregar) no abre WhatsApp', (WidgetTester tester) async {
      final ServidorFalso f = await conElsa(tester, despues: 'Copiar el mensaje');
      expect(veces(f, 'agregar_enlace'), 1);
      expect(enlacesAbiertos, isEmpty);
      expect(find.text('Sin aceptar'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('dos personas seguidas: cada botón abre y copia el mensaje de SU persona, nunca el de la anterior',
        (WidgetTester tester) async {
      enlacesAbiertos.clear();
      final ServidorFalso f = servidorQueArma();
      final void Function(String, Map<String, Object?>) base = f.alLlamar!;
      f.alLlamar = (String funcion, Map<String, Object?> d) {
        base(funcion, d);
        // Cupo para tres: dos personas con enlace caben sin tocar nada más.
        if (funcion == 'crear_san') f.tablas['sanes']![0] = <String, Object?>{...f.tablas['sanes']![0], 'cupo': 3};
      };
      prepararReal(f);
      String? copiado;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall c) async {
        if (c.method == 'Clipboard.setData') copiado = (c.arguments as Map<Object?, Object?>)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await crearSanIgual(tester);
      await seguir(tester, 'Agregar persona', paso: 'abrir la hoja');
      Future<void> agregarUna(String nombre) async {
        await tester.enterText(find.widgetWithText(TextField, '¿A quién se lo mandas? (opcional)'), nombre);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
        await tester.pumpAndSettle();
        expect(find.text('Listo: agregamos a $nombre.'), findsOneWidget);
      }

      Finder enHoja(String t) => find.descendant(of: find.byType(BottomSheet), matching: find.text(t));
      await agregarUna('Elsa');
      await tester.tap(enHoja('Enviarle la invitación por WhatsApp'));
      await tester.pumpAndSettle();
      expect(enlacesAbiertos.length, 1);
      expect(Uri.parse(enlacesAbiertos.last).queryParameters['text'], allOf(startsWith('Hola Elsa, '), contains('cod1-')));
      await tester.tap(enHoja('Agregar otra persona'));
      await tester.pumpAndSettle();
      await agregarUna('Mercedes');
      await tester.tap(enHoja('Copiar el mensaje'));
      await tester.pumpAndSettle();
      expect(copiado, allOf(startsWith('Hola Mercedes, '), contains('cod2-')));
      expect(copiado, isNot(contains('cod1-')));
      expect(find.text('Copiamos el mensaje de Mercedes. Pégalo en WhatsApp.'), findsOneWidget);
      await tester.tap(enHoja('Enviarle la invitación por WhatsApp'));
      await tester.pumpAndSettle();
      expect(enlacesAbiertos.length, 2);
      expect(Uri.parse(enlacesAbiertos.last).queryParameters['text'], allOf(startsWith('Hola Mercedes, '), contains('cod2-')));
      await tester.tap(find.text('Cerrar'));
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('si agregar_enlace falla, la persona no se agrega y se ve el error del servidor',
        (WidgetTester tester) async {
      enlacesAbiertos.clear();
      final ServidorFalso f = servidorQueArma();
      prepararReal(f);
      final void Function(String, Map<String, Object?>) normal = f.alLlamar!;
      f.alLlamar = (String funcion, Map<String, Object?> d) {
        if (funcion == 'agregar_enlace') throw ErrorDeServidor('Solo quedan 0 números');
        normal(funcion, d);
      };
      await crearSanIgual(tester);
      await seguir(tester, 'Agregar persona');
      await tester.tap(find.widgetWithText(FilledButton, 'Agregar'));
      await tester.pumpAndSettle();
      expect(find.text('Solo quedan 0 números'), findsOneWidget);
      expect(find.text('Sin aceptar'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('quitar a quien tiene enlace pide confirmar y llama a retirar_invitacion', (WidgetTester tester) async {
      final ServidorFalso f = await conElsa(tester);
      await tester.tap(find.text('Elsa').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Quitar del san'));
      await tester.tap(find.text('Quitar del san'));
      await tester.pumpAndSettle();
      expect(find.text('¿Quitar a Elsa?'), findsOneWidget);
      expect(find.text('Su enlace dejará de servir.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Quitar'));
      await tester.pumpAndSettle();
      expect(veces(f, 'retirar_invitacion'), 1);
      expect(datosDe(f, 'retirar_invitacion')['p_miembro'], 'm-21');
      expect(find.text('Sin aceptar'), findsNothing);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('al volver a la pestaña se reconcilia: quien aceptó, con su nombre real; quien ya no está, con «Quitar»',
        (WidgetTester tester) async {
      final ServidorFalso f = await conElsa(tester);
      f.tablas['miembros'] = <Map<String, Object?>>[
        for (final Map<String, Object?> m in f.tablas['miembros']!)
          m['id'] == 'm-21' ? <String, Object?>{...m, 'estado': 'activo', 'persona_id': 'p-5', 'nombre': 'Elsa Real'} : m,
      ];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Aceptó'), findsOneWidget);
      expect(find.text('Elsa Real'), findsWidgets);
      f.tablas['miembros'] = <Map<String, Object?>>[f.tablas['miembros']!.first];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Ya no está'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Quitar'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('«Listo» manda el miembro_id de quien tiene enlace, sin nombre ni teléfono', (WidgetTester tester) async {
      final ServidorFalso f = await conElsa(tester);
      await agregar(tester, 'Gil Soto', sinApp: true);
      await seguir(tester, 'Listo', paso: 'guardar');
      final List<Object?> gente = datosDe(f, 'armar_san')['p_gente']! as List<Object?>;
      final Map<Object?, Object?> elsa = gente.cast<Map<Object?, Object?>>().firstWhere((Map<Object?, Object?> g) => g['miembro_id'] != null);
      expect(elsa['miembro_id'], 'm-21');
      expect(elsa.containsKey('nombre'), isFalse);
      expect(elsa.containsKey('telefono'), isFalse);
      await cerrar(tester);
    });

    testWidgets('quien entró solo al san mientras armabas se suma como «Aceptó»; si se pasa el cupo, lo dice con cifras',
        (WidgetTester tester) async {
      final ServidorFalso f = await conElsa(tester);
      f.tablas['miembros']!.add(filaMiembro('m-30', 's-9', 'p-7', 'Ana Entró', 1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Ana Entró'), findsWidgets);
      expect(find.text('Aceptó'), findsOneWidget);
      expect(find.textContaining('sobra'), findsOneWidget);
      expect(find.textContaining('El san tiene 2 números y ahora hay 3 repartidos'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });

    testWidgets('si «Listo» responde «Falta incluir a …», Armar reconcilia solo y lo explica', (WidgetTester tester) async {
      final ServidorFalso f = await conElsa(tester);
      final void Function(String, Map<String, Object?>) normal = f.alLlamar!;
      bool primera = true;
      f.alLlamar = (String funcion, Map<String, Object?> d) {
        if (funcion == 'armar_san' && primera) {
          primera = false;
          f.tablas['miembros']!.add(filaMiembro('m-30', 's-9', 'p-7', 'Ana Entró', 1));
          throw ErrorDeServidor('Falta incluir a Ana Entró: ya entró al san');
        }
        normal(funcion, d);
      };
      await seguir(tester, 'Listo', paso: 'guardar');
      expect(
          find.text('Ana Entró entró al san mientras armabas. Ya está en la lista: colócale su turno y toca “Listo” otra vez.'),
          findsOneWidget);
      expect(find.text('Ana Entró'), findsWidgets);
      expect(find.text('Aceptó'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await cerrar(tester);
    });
  });
}
