import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/almacen/almacen.dart';
import 'package:misan/datos.dart' show estado;
import 'package:misan/idioma.dart';
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/datos_real.dart';
import 'package:misan/pantallas/real/entrar_real.dart';
import 'package:misan/pantallas/real/principal_real.dart';
import 'package:misan/real/sesion_real.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/widgets/selector_idioma.dart';

import 'catalogo_roto.dart';
import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.45.0: el selector de idioma. Datos inventados.
void main() {
  late AlmacenEnMemoria almacen;

  setUp(() {
    almacen = AlmacenEnMemoria();
    usarAlmacenDeIdioma(almacen);
    fijarIdiomaParaPruebas(Idioma.es);
  });

  tearDown(() {
    usarAlmacenDeIdioma(null);
    fijarIdiomaParaPruebas(Idioma.es);
  });

  Future<void> abrir(WidgetTester tester, {String ruta = '/', double alto = 844}) async {
    telefonoReal(tester);
    tester.view.physicalSize = Size(390, alto);
    await tester.pumpWidget(MisanApp(rutaInicial: ruta));
    await tester.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Future<void> elegir(WidgetTester tester, String nombre) async {
    await tester.tap(find.text(nombre).last);
    await tester.pumpAndSettle();
  }

  List<Map<String, Object?>> puestos(ServidorFalso f) => <Map<String, Object?>>[
        for (final (String funcion, Map<String, Object?> datos) in f.datosRpc)
          if (funcion == 'poner_idioma') datos,
      ];

  testWidgets('entrada: la pastilla abre los tres idiomas y English cambia la tarjeta', (WidgetTester tester) async {
    final ServidorFalso f = ServidorFalso();
    prepararReal(f);
    await abrir(tester);
    expect(find.byType(PastillaIdioma), findsOneWidget);
    expect(find.bySemanticsLabel('Idioma: Español'), findsOneWidget);
    expect(tester.getSize(find.byType(PastillaIdioma)).height, greaterThanOrEqualTo(44));
    await tester.tap(find.byType(PastillaIdioma));
    await tester.pumpAndSettle();
    expect(find.text('Idioma'), findsOneWidget);
    expect(find.text('Language · Langue'), findsOneWidget);
    expect(find.text('Español'), findsNWidgets(2));
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Français'), findsOneWidget);
    expect(find.text('Lo puedes cambiar cuando quieras en Perfil.'), findsOneWidget);
    await elegir(tester, 'English');
    expect(find.text('Sign in with your email'), findsOneWidget);
    expect(find.text('Send me the code'), findsOneWidget);
    expect(find.text('Entra con tu correo'), findsNothing);
    expect(find.descendant(of: find.byType(PastillaIdioma), matching: find.text('English')), findsOneWidget);
    expect(idiomaElegidoAqui, isTrue);
    expect(almacen.datos['misan.idioma'], 'en');
    // Sin sesión no se le dice nada a la cuenta.
    expect(f.llamadas, isEmpty);
    await cerrar(tester);
  });

  testWidgets('catálogo que no carga: el idioma no cambia y se avisa', (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    await abrir(tester);
    paqueteDeIdiomasParaPruebas = CatalogoRoto();
    await tester.tap(find.byType(PastillaIdioma));
    await tester.pumpAndSettle();
    await elegir(tester, 'English');
    expect(idiomaEnUso.value, Idioma.es);
    expect(idiomaElegidoAqui, isFalse);
    expect(almacen.datos['misan.idioma'], isNull);
    expect(find.text('Entra con tu correo'), findsOneWidget);
    expect(find.text('No se pudo cargar ese idioma. Inténtalo otra vez.'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('en el paso del código se cambia de idioma sin volver atrás', (WidgetTester tester) async {
    prepararReal(ServidorFalso());
    await abrir(tester);
    await tester.enterText(find.byType(TextField), 'ana@ejemplo.com');
    await tester.pump();
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PastillaIdioma));
    await tester.pumpAndSettle();
    await elegir(tester, 'Français');
    expect(find.byType(PantallaCodigoReal), findsOneWidget);
    expect(find.text('ana@ejemplo.com'), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('«Tus datos» de una cuenta nueva tiene la pastilla', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '');
    prepararReal(f);
    await abrir(tester);
    expect(find.byType(PantallaDatosReal), findsOneWidget);
    expect(find.byType(PastillaIdioma), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('maqueta: en Perfil, «Idioma» va antes de «Apariencia» y abre la hoja sin la nota',
      (WidgetTester tester) async {
    estado.reiniciarCanalesRecordatorio();
    addTearDown(estado.reiniciarCanalesRecordatorio);
    await abrir(tester, ruta: '/perfil', alto: 2400);
    expect(find.text('Idioma'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Idioma')).dy, lessThan(tester.getTopLeft(find.text('Apariencia')).dy));
    await tester.tap(find.text('Idioma'));
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Lo puedes cambiar cuando quieras en Perfil.'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('con sesión, cambiar en Perfil deja a la persona dentro y avisa a la cuenta',
      (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    await abrir(tester, ruta: '/perfil', alto: 2400);
    expect(tester.getTopLeft(find.text('Idioma')).dy, lessThan(tester.getTopLeft(find.text('Apariencia')).dy));
    await tester.tap(find.text('Idioma'));
    await tester.pumpAndSettle();
    await elegir(tester, 'English');
    expect(sesionReal.actual, isNotNull);
    expect(find.byType(PantallaPrincipalReal), findsOneWidget);
    expect(find.byType(PantallaEntrarReal), findsNothing);
    expect(puestos(f).last, <String, Object?>{'p_idioma': 'en'});
    await cerrar(tester);
  });

  testWidgets('sin elección aquí, la app toma el idioma de la cuenta y no lo marca', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion()..respuestasRpc['mi_idioma'] = 'fr';
    prepararReal(f);
    await abrir(tester);
    await tester.pumpAndSettle();
    expect(idiomaEnUso.value, Idioma.fr);
    expect(idiomaElegidoAqui, isFalse);
    expect(almacen.datos['misan.idioma'], 'fr');
    expect(puestos(f), isEmpty);
    expect(find.byType(PantallaPrincipalReal), findsOneWidget);
    await cerrar(tester);
  });

  testWidgets('con elección aquí, se le pone a la cuenta y no se le pregunta', (WidgetTester tester) async {
    almacen.datos['misan.idioma'] = 'en';
    almacen.datos['misan.idioma.aqui'] = '1';
    await tester.runAsync(iniciarIdioma);
    final ServidorFalso f = servidorConSesion()..respuestasRpc['mi_idioma'] = 'fr';
    prepararReal(f);
    await abrir(tester);
    expect(idiomaEnUso.value, Idioma.en);
    expect(puestos(f), <Map<String, Object?>>[
      <String, Object?>{'p_idioma': 'en'}
    ]);
    expect(f.llamadas, isNot(contains('rpc:mi_idioma')));
    await cerrar(tester);
  });

  testWidgets('si la función todavía no existe, no estorba', (WidgetTester tester) async {
    final ServidorFalso f = servidorConSesion()
      ..alLlamar = (String funcion, Map<String, Object?> datos) {
        if (funcion == 'mi_idioma') throw ErrorDeServidor('Algo salió mal. Inténtalo otra vez.', funcionNoExiste: true);
      };
    prepararReal(f);
    await abrir(tester);
    expect(f.llamadas, contains('rpc:mi_idioma'));
    expect(idiomaEnUso.value, Idioma.es);
    expect(find.byType(PantallaPrincipalReal), findsOneWidget);
    expect(find.text('Algo salió mal. Inténtalo otra vez.'), findsNothing);
    await cerrar(tester);
  });

  testWidgets('primer «Tus datos» con idioma elegido aquí: tras guardar se le pone a la cuenta', (WidgetTester tester) async {
    almacen.datos['misan.idioma'] = 'en';
    almacen.datos['misan.idioma.aqui'] = '1';
    await tester.runAsync(iniciarIdioma);
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '');
    prepararReal(f);
    await abrir(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Ana');
    await tester.enterText(find.byType(TextField).at(1), 'Pérez');
    await tester.pump();
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    // Lo de antes de guardar (al entrar) no cuenta.
    final int llamadasAntes = f.llamadas.length;
    final int puestosAntes = puestos(f).length;
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(f.tablas['personas']!.first['nombre'], 'Ana');
    final List<String> despues = f.llamadas.sublist(llamadasAntes);
    expect(despues.indexOf('rpc:poner_idioma'), greaterThan(despues.indexOf('cambiar:personas')), reason: '$despues');
    expect(despues.indexOf('cambiar:personas'), greaterThanOrEqualTo(0), reason: '$despues');
    expect(puestos(f).sublist(puestosAntes), <Map<String, Object?>>[<String, Object?>{'p_idioma': 'en'}]);
    await cerrar(tester);
  });

  testWidgets('cuenta nueva en un aparato en inglés: no salta a español y al guardar se le pone', (WidgetTester tester) async {
    usarIdiomasDelAparato(() => const <Locale>[Locale('en', 'US')]);
    addTearDown(() => usarIdiomasDelAparato(() => const <Locale>[Locale('es')]));
    await tester.runAsync(iniciarIdioma);
    final ServidorFalso f = servidorConSesion(nombre: '', apellido: '')..respuestasRpc['mi_idioma'] = 'es';
    prepararReal(f);
    await abrir(tester);
    expect(idiomaEnUso.value, Idioma.en);
    expect(find.widgetWithText(TextField, 'First name'), findsOneWidget);
    expect(puestos(f), isEmpty);
    await tester.enterText(find.byType(TextField).at(0), 'Ana');
    await tester.enterText(find.byType(TextField).at(1), 'Pérez');
    await tester.pump();
    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(puestos(f), <Map<String, Object?>>[
      <String, Object?>{'p_idioma': 'en'}
    ]);
    expect(idiomaEnUso.value, Idioma.en);
    expect(idiomaElegidoAqui, isFalse);
    await cerrar(tester);
  });

  testWidgets('cuenta completa en español en un aparato en inglés: manda la cuenta', (WidgetTester tester) async {
    usarIdiomasDelAparato(() => const <Locale>[Locale('en', 'US')]);
    addTearDown(() => usarIdiomasDelAparato(() => const <Locale>[Locale('es')]));
    await tester.runAsync(iniciarIdioma);
    expect(idiomaEnUso.value, Idioma.en);
    final ServidorFalso f = servidorConSesion()..respuestasRpc['mi_idioma'] = 'es';
    prepararReal(f);
    await abrir(tester);
    await tester.pumpAndSettle();
    expect(idiomaEnUso.value, Idioma.es);
    expect(idiomaElegidoAqui, isFalse);
    expect(puestos(f), isEmpty);
    await cerrar(tester);
  });

  for (final (String codigo, String etiqueta) in <(String, String)>[('es', 'Nombre'), ('en', 'First name'), ('fr', 'Prénom')]) {
    testWidgets('«Tus datos» en $codigo: el primer campo se llama «$etiqueta»', (WidgetTester tester) async {
      almacen.datos['misan.idioma'] = codigo;
      almacen.datos['misan.idioma.aqui'] = '1';
      await tester.runAsync(iniciarIdioma);
      prepararReal(servidorConSesion(nombre: '', apellido: ''));
      await abrir(tester);
      expect(find.widgetWithText(TextField, etiqueta), findsOneWidget);
      await cerrar(tester);
    });
  }
}
