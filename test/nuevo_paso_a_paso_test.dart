import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show archivosDescargados;
import 'package:misan/calculadora.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/main.dart';
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/widgets/franja_fallo.dart' show claveNavegador;

import 'nuevo_ayuda.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.32.0: «Nuevo san» paso a paso. Es otra presentación: mismas reglas y mismos parámetros hacia
/// `crear_san`; aquí se prueban las ramas, «Atrás», las correcciones desde el resumen, las entradas con
/// datos y la equivalencia con la pantalla de antes.
void main() {
  Future<void> abrir(WidgetTester tester, [String ruta = '/nuevo']) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  }

  Future<void> hastaElNombre(WidgetTester tester, [String nombre = 'San de prueba']) async {
    await tocarTexto(tester, 'Crear un san');
    await escribirCampo(tester, 'Nombre del san', nombre);
    await seguirPregunta(tester);
  }

  group('ramas y contador', () {
    testWidgets('igual para todos no ve las preguntas de los números; por números sí', (WidgetTester tester) async {
      await abrir(tester);
      await llegarAlResumen(tester, pararEnComision: true);
      // Igual: se decidió el orden, no se preguntó por números por fecha, máximo ni reparto.
      expect(find.text('¿Cobras comisión por organizar?'), findsOneWidget);
      await tocarTexto(tester, 'No');
      expect(find.text('Quién cobra primero'), findsOneWidget);
      expect(find.text('Cobran por fecha'), findsNothing);
      expect(find.text('Máximo por persona'), findsNothing);
      expect(find.text('Reparte los números'), findsNothing);
      await cerrar(tester);

      await abrir(tester);
      await hastaElNombre(tester);
      await tocarTexto(tester, 'No, cada quien lleva los números que quiera');
      await escribirCampo(tester, 'Cada número paga (RD\$)', '1000');
      await seguirPregunta(tester);
      await tocarTexto(tester, 'Quincenal');
      await seguirPregunta(tester);
      await seguirPregunta(tester);
      expect(find.text('¿Cuántos números tiene el san?'), findsOneWidget);
      await seguirPregunta(tester);
      expect(find.text('En cada fecha, ¿cuántos números cobran?'), findsOneWidget);
      await tocarTexto(tester, 'Uno solo');
      expect(find.text('¿Cuántos números puede llevar una persona?'), findsOneWidget);
      await tester.tap(find.textContaining('Hasta ').first);
      await tester.pumpAndSettle();
      expect(find.text('¿Quién reparte los números?'), findsOneWidget);
      await tocarTexto(tester, 'Yo los asigno');
      // Por números el orden lo sortea la app: no se pregunta.
      expect(find.text('¿Cómo se decide quién cobra primero?'), findsNothing);
      expect(find.text('¿A quién se le paga la cuota?'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el «de N» cambia con la rama', (WidgetTester tester) async {
      await abrir(tester);
      await hastaElNombre(tester);
      // Aún no se sabe: se cuenta lo de «igual para todos» (con sorteo y pago directo).
      expect(find.text('¿Todos llevan lo mismo?'), findsOneWidget);
      expect(find.text('Pregunta 2'), findsOneWidget);
      expect(find.textContaining(' de 9'), findsNothing);
      await tocarTexto(tester, 'No, cada quien lleva los números que quiera');
      expect(find.text('Pregunta 3 de 11'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await tocarTexto(tester, 'Sí, todos pagan y cobran igual');
      expect(find.text('Pregunta 3 de 9'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('con rifa al reunir el dinero ya no se pregunta a quién se le paga', (WidgetTester tester) async {
      await abrir(tester);
      await llegarAlResumen(tester, orden: 'Se rifa en cada entrega', pararEnRifa: true);
      expect(find.text('Pregunta 8 de 9'), findsOneWidget);
      await tocarTexto(tester, 'Cuando se reúna el dinero');
      expect(find.text('¿Cobras comisión por organizar?'), findsOneWidget);
      expect(find.text('Pregunta 9 de 9'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('«Atrás» y corregir desde el resumen', () {
    testWidgets('«Atrás» conserva lo respondido', (WidgetTester tester) async {
      await abrir(tester);
      await hastaElNombre(tester, 'Robots del barrio');
      await tocarTexto(tester, 'Sí, todos pagan y cobran igual');
      await escribirCampo(tester, 'Cuota en RD\$', '2500');
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('¿Todos llevan lo mismo?'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Nombre del san')).controller!.text,
          'Robots del barrio');
      await seguirPregunta(tester);
      await tocarTexto(tester, 'Sí, todos pagan y cobran igual');
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Cuota en RD\$')).controller!.text, '2500');
      await cerrar(tester);
    });

    testWidgets('tocar una fila del resumen abre esa pregunta y, al responder, vuelve al resumen', (WidgetTester tester) async {
      await abrir(tester);
      await llegarAlResumen(tester, nombre: 'San viejo');
      await tocarTexto(tester, 'Nombre');
      expect(find.text('Cambiar el nombre'), findsOneWidget);
      expect(find.textContaining('Pregunta '), findsNothing);
      expect(find.text('Guardar y volver'), findsOneWidget);
      await escribirCampo(tester, 'Nombre del san', 'San nuevo');
      await tocarTexto(tester, 'Guardar y volver');
      expect(find.text('Así queda tu san'), findsOneWidget);
      expect(find.text('San nuevo'), findsOneWidget);
      // Una pregunta de opciones también regresa de una vez.
      await tocarTexto(tester, 'Quién cobra primero');
      expect(find.text('Cambiar quién cobra primero'), findsOneWidget);
      await tocarTexto(tester, 'Yo pongo las fechas');
      expect(find.text('Así queda tu san'), findsOneWidget);
      expect(find.text('Lo pones tú'), findsOneWidget);
      // «Atrás» desde una corrección vuelve al resumen, sin perder nada.
      await tocarTexto(tester, 'Cuota por persona');
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('Así queda tu san'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('validaciones', () {
    testWidgets('el nombre, la cuota y las personas dicen qué falta', (WidgetTester tester) async {
      await abrir(tester);
      await tocarTexto(tester, 'Crear un san');
      expect(find.text('Falta el nombre del san.'), findsOneWidget);
      await escribirCampo(tester, 'Nombre del san', 'San de prueba');
      await seguirPregunta(tester);
      await tocarTexto(tester, 'Sí, todos pagan y cobran igual');
      expect(find.text('Falta la cuota.'), findsOneWidget);
      await escribirCampo(tester, 'Cuota en RD\$', '1000');
      await seguirPregunta(tester);
      await tocarTexto(tester, 'Mensual');
      await seguirPregunta(tester);
      await seguirPregunta(tester);
      await escribirCampo(tester, 'Personas', '1');
      expect(find.textContaining('a 100 personas.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNull);
      await escribirCampo(tester, 'Personas', '101');
      expect(find.textContaining('a 100 personas.'), findsOneWidget);
      await escribirCampo(tester, 'Personas', '12');
      expect(find.textContaining('a 100 personas.'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Seguir')).onPressed, isNotNull);
      await cerrar(tester);
    });

    testWidgets('por números: los números tienen su rango y las fechas salen de opciones calculadas', (WidgetTester tester) async {
      await abrir(tester);
      await hastaElNombre(tester);
      await tocarTexto(tester, 'No, cada quien lleva los números que quiera');
      await escribirCampo(tester, 'Cada número paga (RD\$)', '1000');
      await seguirPregunta(tester);
      await tocarTexto(tester, 'Quincenal');
      await seguirPregunta(tester);
      await seguirPregunta(tester);
      await escribirCampo(tester, 'Números', '101');
      expect(find.text('De 2 a 100 números.'), findsOneWidget);
      await escribirCampo(tester, 'Números', '12');
      await seguirPregunta(tester);
      // Sin nada marcado al llegar, ni «Seguir».
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Seguir'), findsNothing);
      await tocarTexto(tester, 'Varios en la misma fecha');
      // Solo las opciones que reparten parejo y dejan 2 fechas o más: 12 = 2 × 6, 3 × 4, 4 × 3, 6 × 2.
      expect(find.text('2 por fecha · 6 fechas'), findsOneWidget);
      expect(find.text('3 por fecha · 4 fechas'), findsOneWidget);
      expect(find.text('4 por fecha · 3 fechas'), findsOneWidget);
      expect(find.text('6 por fecha · 2 fechas'), findsOneWidget);
      expect(find.text('5 por fecha · 2 fechas'), findsNothing);
      expect(find.text('12 por fecha · 1 fechas'), findsNothing);
      await tocarTexto(tester, '4 por fecha · 3 fechas');
      expect(find.text('¿Cuántos números puede llevar una persona?'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('medio número', () {
    testWidgets('con una cuota impar, elegir medio número lo dice en el resumen y apaga «Crear san»', (WidgetTester tester) async {
      await abrir(tester);
      await llegarAlResumen(tester, porNumeros: true, cuota: '1001', porFecha: '10', cadaQuienElige: true);
      expect(find.text('Con medio número, lo que paga cada número tiene que ser par.'), findsNothing);
      await tocarTexto(tester, 'Más opciones');
      await tocarTexto(tester, 'Medio número');
      expect(find.text('Con medio número, lo que paga cada número tiene que ser par.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Crear san')).onPressed, isNull);
      await tocarTexto(tester, 'Un número');
      expect(find.text('Con medio número, lo que paga cada número tiene que ser par.'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Crear san')).onPressed, isNotNull);
      await cerrar(tester);
    });
  });

  group('entradas con datos', () {
    testWidgets('desde la calculadora solo pregunta el nombre y sigue al resumen', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      await abrir(tester, '/inicio');
      claveNavegador.currentState!.pushNamed('/nuevo',
          arguments: DatosCalculadora(
              numeros: 8, cuota: 1500, frecuencia: Frecuencia.mensual, primerCobro: DateTime(2030, 3, 15), comision: 0));
      await tester.pumpAndSettle();
      expect(find.text('¿Cómo se llama tu san?'), findsOneWidget);
      await escribirCampo(tester, 'Nombre del san', 'San calculado');
      await seguirPregunta(tester);
      expect(find.text('Así queda tu san'), findsOneWidget);
      expect(find.text('San calculado'), findsOneWidget);
      expect(find.textContaining('Cada turno cobra ${rd(12000)}'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('desde Excel pregunta solo lo que Excel no trae y sigue al resumen', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      await abrir(tester, '/inicio');
      claveNavegador.currentState!.pushNamed('/nuevo',
          arguments: DatosExcel(
            filas: const <FilaImportada>[
              FilaImportada(nombre: 'Zoe Nueva', numeros: 1),
              FilaImportada(nombre: 'Pía Rara', numeros: 1),
              FilaImportada(nombre: 'Ana Mora', numeros: 1),
            ],
            valor: 1000,
            conEnlace: true,
          ));
      await tester.pumpAndSettle();
      // Sin fechas en la lista: pregunta el nombre, cada cuánto se paga y el primer pago.
      expect(find.text('¿Cómo se llama tu san?'), findsOneWidget);
      await escribirCampo(tester, 'Nombre del san', 'San de Excel');
      await seguirPregunta(tester);
      expect(find.text('¿Cada cuánto se paga?'), findsOneWidget);
      await tocarTexto(tester, 'Mensual');
      await seguirPregunta(tester);
      expect(find.text('¿Cuándo es el primer pago?'), findsOneWidget);
      await seguirPregunta(tester);
      // Excel no dice cuántos cobran por fecha: se pregunta siempre (si no, podía salir un san de una sola fecha).
      expect(find.text('En cada fecha, ¿cuántos números cobran?'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      await tocarTexto(tester, 'Uno solo');
      expect(find.text('¿A quién se le paga la cuota?'), findsOneWidget);
      await tocarTexto(tester, 'Directo a quien cobra');
      await tocarTexto(tester, 'No');
      expect(find.text('Así queda tu san'), findsOneWidget);
      expect(find.text('San de Excel'), findsOneWidget);
      expect(find.text('Fechas'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('«Traerlo de Excel»: pregunta si ya hay lista; descargar el modelo no se va de la pantalla', (WidgetTester tester) async {
      prepararReal(servidorConSesion());
      await abrir(tester);
      await tocarTexto(tester, 'Traerlo de Excel');
      expect(find.text('¿Ya tienes tu lista en Excel?'), findsOneWidget);
      expect(find.text('Sí, la subo ahora'), findsOneWidget);
      expect(find.text('Todavía no: descargar la plantilla'), findsOneWidget);
      expect(find.text('Pegar desde Excel'), findsOneWidget);
      archivosDescargados.clear();
      await tocarTexto(tester, 'Todavía no: descargar la plantilla');
      expect(archivosDescargados.map((d) => d.nombre), contains('MiSan - plantilla.xlsx'));
      expect(find.text('¿Ya tienes tu lista en Excel?'), findsOneWidget);
      expect(
          find.text('Llénalo con Nombre, Números, Teléfono y Fecha de cobro. Cuando lo tengas, toca “Sí, la subo ahora”.'),
          findsOneWidget);
      await cerrar(tester);
    });
  });

  group('crear', () {
    testWidgets('dos toques seguidos a «Crear san» crean un solo san', (WidgetTester tester) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['crear_san'] = 's-9';
      f.alLlamar = (String funcion, Map<String, Object?> datos) {
        if (funcion != 'crear_san') return;
        f.tablas['sanes']!.add(filaSan(
            id: 's-9', nombre: 'San de prueba', modalidad: 'igual', cupo: 10, numerosPorFecha: 1, tope: null,
            medios: false, estado: 'formando', organizadoraId: 'p-1'));
        f.tablas['miembros'] = <Map<String, Object?>>[
          filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
        ];
      };
      prepararReal(f);
      await abrir(tester);
      await llegarAlResumen(tester);
      f.demora = const Duration(milliseconds: 20);
      final VoidCallback alTocar =
          tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Crear san')).onPressed!;
      alTocar();
      alTocar();
      await tester.pumpAndSettle();
      expect(f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == 'crear_san').length, 1);
      expect(find.text('¿Cómo vas a llenar tu san?'), findsOneWidget);
      await cerrar(tester);
    });
  });

  // ---------- Equivalencia con la pantalla de antes ----------
  //
  // Para las mismas respuestas, `crear_san` recibe lo mismo que recibía con las tres pantallas largas:
  // cada caso arma a mano el `SanNuevo` con las reglas de antes (lo no dicho va con lo de siempre) y
  // compara los parámetros que de verdad salen hacia el servidor. Solo el primer pago, que depende del
  // día de hoy, se toma de lo enviado (y se comprueba que sea uno de los días del calendario).
  group('equivalencia con crear_san', () {
    Future<Map<String, Object?>> capturar(WidgetTester tester, Future<void> Function() recorrido) async {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['crear_san'] = 's-9';
      f.alLlamar = (String funcion, Map<String, Object?> datos) {
        if (funcion != 'crear_san') return;
        f.tablas['sanes']!.add(filaSan(
            id: 's-9', nombre: 'San de prueba', modalidad: 'igual', cupo: 10, numerosPorFecha: 1, tope: null,
            medios: false, estado: 'formando', organizadoraId: 'p-1'));
        f.tablas['miembros'] = <Map<String, Object?>>[
          filaMiembro('m-9', 's-9', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'),
        ];
      };
      prepararReal(f);
      await abrir(tester);
      await recorrido();
      await tocarTexto(tester, 'Crear san');
      final List<(String, Map<String, Object?>)> llamadas =
          f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == 'crear_san').toList();
      expect(llamadas.length, 1);
      await cerrar(tester);
      return llamadas.single.$2['p']! as Map<String, Object?>;
    }

    DateTime primerPagoDe(Map<String, Object?> p, List<int> dias) {
      final DateTime d = DateTime.parse(p['primer_pago']! as String);
      expect(dias, contains(d.day), reason: 'el primer pago cae en uno de los días del calendario');
      return DateTime(d.year, d.month, d.day);
    }

    testWidgets('igual para todos, quincenal, sorteo de la app, directo, sin comisión', (WidgetTester tester) async {
      final Map<String, Object?> p = await capturar(tester, () => llegarAlResumen(tester, cuota: '2000', personas: '12'));
      final SanNuevo antes = SanNuevo(
        nombre: 'San de prueba',
        cuota: 2000,
        participantes: 12,
        calendario: const Calendario(Frecuencia.quincenal, <int>[15, 30]),
        primerPago: primerPagoDe(p, <int>[15, 30]),
        organiza: yo,
      );
      expect(p, datosDeCrear(antes));
      expect(p['orden'], 'sorteo_app');
      expect(p['pago_via'], 'directo');
      expect(p['ganancia_pct'], 0);
    });

    testWidgets('igual para todos, mensual, yo pongo las fechas, a mí, con comisión del 5 %', (WidgetTester tester) async {
      final Map<String, Object?> p = await capturar(
          tester,
          () => llegarAlResumen(tester,
              nombre: 'San de prueba',
              cuota: '750',
              frecuencia: 'Mensual',
              personas: '6',
              orden: 'Yo pongo las fechas',
              pagaAMi: true,
              conComision: true));
      final SanNuevo antes = SanNuevo(
        nombre: 'San de prueba',
        cuota: 750,
        participantes: 6,
        calendario: const Calendario(Frecuencia.mensual, <int>[30]),
        primerPago: primerPagoDe(p, <int>[30]),
        organiza: yo,
        orden: OrdenSan.papelitos,
        pagoVia: PagoVia.organizadora,
        gananciaPct: 5,
      );
      expect(p, datosDeCrear(antes));
      expect(p['orden'], 'a_mano');
      expect(p['pago_via'], 'organizadora');
    });

    testWidgets('por números, 20 números de 4 en 4, máximo de 3, cada quien elige al entrar', (WidgetTester tester) async {
      final Map<String, Object?> p = await capturar(
          tester,
          () => llegarAlResumen(tester,
              porNumeros: true,
              cuota: '1500',
              frecuencia: 'Mensual',
              numeros: '20',
              porFecha: '4',
              maximoMenos: 1,
              cadaQuienElige: true));
      final SanNuevo antes = SanNuevo(
        nombre: 'San de prueba',
        cuota: 1500,
        participantes: 5,
        calendario: const Calendario(Frecuencia.mensual, <int>[30]),
        primerPago: primerPagoDe(p, <int>[30]),
        organiza: yo,
        modalidad: ModalidadSan.porNumeros,
        numerosPorFecha: 4,
        topeNumeros: 3,
        asignaNumeros: AsignaNumeros.cadaQuien,
      );
      expect(p, datosDeCrear(antes));
      expect(p['modalidad'], 'por_numeros');
      expect(p['cupo'], 20);
      expect(p['numeros_por_fecha'], 4);
      expect(p['tope_por_persona'], 3);
    });

    testWidgets('se rifa en cada entrega, semanal, al reunir el dinero (le pagan a quien organiza)', (WidgetTester tester) async {
      final Map<String, Object?> p = await capturar(
          tester,
          () => llegarAlResumen(tester,
              cuota: '500', frecuencia: 'Semanal', personas: '8', orden: 'Se rifa en cada entrega'));
      final SanNuevo antes = SanNuevo(
        nombre: 'San de prueba',
        cuota: 500,
        participantes: 8,
        calendario: const Calendario(Frecuencia.semanal, <int>[5]),
        primerPago: DateTime.parse(p['primer_pago']! as String),
        organiza: yo,
        orden: OrdenSan.rifaCadaEntrega,
        cuandoRifa: CuandoRifa.alReunir,
        pagoVia: PagoVia.organizadora,
      );
      expect(p, datosDeCrear(antes));
      expect(p['orden'], 'rifa_cada_entrega');
      expect(p['pago_via'], 'organizadora');
    });
  });
}
