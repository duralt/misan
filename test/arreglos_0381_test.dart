import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart' show enlacesAbiertos;
import 'package:misan/main.dart';
import 'package:misan/pantallas/real/entrar_real.dart' show recortarCorreo;
import 'package:misan/real/whatsapp_real.dart';
import 'package:misan/tema.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.38.1: la pantalla del código («Revisa tu correo»), el celular validado por WhatsApp en Perfil y «Tu celular», y
/// «Conectado» en la fila de los avisos. Datos inventados.
void main() {
  // 40 caracteres, inventado.
  const String correoLargo = 'maria.altagracia.fernandez22@ejemplo.com';

  void ventana(WidgetTester tester, double ancho, double alto) {
    tester.view.physicalSize = Size(ancho, alto);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> cerrar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 61));
  }

  Future<void> alCodigo(WidgetTester tester, String correo) async {
    await tester.pumpWidget(const MisanApp(rutaInicial: '/'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), correo);
    await tester.pump();
    await tester.ensureVisible(find.text('Enviarme el código'));
    await tester.pump();
    await tester.tap(find.text('Enviarme el código'));
    await tester.pumpAndSettle();
  }

  int veces(ServidorFalso f, String funcion) =>
      f.datosRpc.where(((String, Map<String, Object?>) d) => d.$1 == funcion).length;

  group('pantalla del código', () {
    test('el correo largo se recorta por el medio: el principio y el dominio completo', () {
      bool hasta(String s, int n) => s.length <= n;
      expect(recortarCorreo('ana@ejemplo.com', (String s) => hasta(s, 30)), 'ana@ejemplo.com');
      expect(recortarCorreo(correoLargo, (String s) => hasta(s, 24)), 'maria.altag…@ejemplo.com');
      final String corto = recortarCorreo(correoLargo, (String s) => hasta(s, 20));
      expect(corto, startsWith('maria'));
      expect(corto, endsWith('…@ejemplo.com'));
      expect(corto.length, lessThanOrEqualTo(20));
      // Si ni el dominio cabe, se deja entero (quien lo pinta lo corta al final).
      expect(recortarCorreo(correoLargo, (String s) => hasta(s, 8)), correoLargo);
    });

    testWidgets('textos de la maqueta: título corto, texto normal, correo, «Cambiar», «Código», ayuda',
        (WidgetTester tester) async {
      final SemanticsHandle h = tester.ensureSemantics();
      prepararReal(ServidorFalso());
      ventana(tester, 390, 844);
      await alCodigo(tester, 'ana@ejemplo.com');
      expect(find.text('Revisa tu correo'), findsOneWidget);
      expect(tester.getSemantics(find.text('Revisa tu correo')),
          containsSemantics(isHeader: true, label: 'Revisa tu correo'));
      expect(find.text('Te enviamos un código de 6 cifras a'), findsOneWidget);
      expect(find.text('ana@ejemplo.com'), findsOneWidget);
      expect(find.text('Cambiar'), findsOneWidget);
      expect(find.text('Código'), findsOneWidget);
      expect(find.text('Entrar'), findsOneWidget);
      expect(find.text('¿No te llegó? Mira en Spam.'), findsOneWidget);
      expect(find.text('Pedir otro código en 60 s'), findsOneWidget);
      expect(find.textContaining('Escribe el código'), findsNothing);
      // El campo: teclado numérico y autocompletado del código de un solo uso.
      final TextField campo = tester.widget<TextField>(find.byKey(const ValueKey<String>('campo del código')));
      expect(campo.keyboardType, TextInputType.number);
      expect(campo.autofillHints, contains(AutofillHints.oneTimeCode));
      expect(campo.maxLength, 6);
      h.dispose();
      await cerrar(tester);
    });

    for (final Size tam in const <Size>[Size(320, 568), Size(390, 844)]) {
      testWidgets('con un correo de 40 caracteres, a ${tam.width.toInt()}×${tam.height.toInt()}: una sola línea y '
          'sin desbordes', (WidgetTester tester) async {
        prepararReal(ServidorFalso());
        ventana(tester, tam.width, tam.height);
        await alCodigo(tester, correoLargo);
        expect(tester.takeException(), isNull);
        final Finder correo = find.byKey(const ValueKey<String>('correo del código'));
        expect(correo, findsOneWidget);
        final Text t = tester.widget<Text>(correo);
        expect(t.maxLines, 1);
        expect(t.semanticsLabel, correoLargo);
        // Con la letra de las pruebas (cada letra mide lo que su tamaño) ni el dominio cabe y se corta al final;
        // con la letra real se recorta por el medio (véase la prueba de recortarCorreo). Siempre una línea.
        final RenderParagraph p =
            tester.renderObject<RenderParagraph>(find.descendant(of: correo, matching: find.byType(RichText)));
        expect(p.maxLines, 1);
        // Una línea de 16 px con altura 1.45.
        expect(tester.getSize(correo).height, lessThan(16 * 1.45 * 1.5));
        // El correo y «Cambiar» quedan dentro de la pantalla.
        expect(tester.getRect(find.text('Cambiar')).right, lessThanOrEqualTo(tam.width));
        expect(tester.getRect(correo).right, lessThanOrEqualTo(tester.getRect(find.text('Cambiar')).left));
        await tester.ensureVisible(find.text('Entrar'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await cerrar(tester);
      });
    }

    testWidgets('«Cambiar» vuelve al paso del correo con el correo ya escrito', (WidgetTester tester) async {
      prepararReal(ServidorFalso());
      ventana(tester, 390, 844);
      await alCodigo(tester, 'ana@ejemplo.com');
      await tester.tap(find.text('Cambiar'));
      await tester.pumpAndSettle();
      expect(find.text('Entra con tu correo'), findsOneWidget);
      expect(find.text('Revisa tu correo'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'ana@ejemplo.com');
      await cerrar(tester);
    });
  });

  group('Perfil: celular y WhatsApp', () {
    ServidorFalso servidor({required bool validado, bool? validadoWa, bool vinculado = false}) {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['mi_celular'] = <Object?>[
        <String, Object?>{'telefono': '+18095550142', 'validado': validado},
      ];
      f.respuestasRpc['wa_estado'] = <String, Object?>{
        'disponible': true,
        'vinculado': vinculado,
        'esperando_confirmacion': false,
        'termina_en': null,
        'desde': null,
        if (validadoWa != null) 'celular_validado': validadoWa,
        'numero': '18095550100',
      };
      return f;
    }

    Future<void> abrir(WidgetTester tester, String ruta) async {
      ventana(tester, 390, 3000);
      await tester.pumpWidget(MisanApp(rutaInicial: ruta));
      await tester.pumpAndSettle();
    }

    setUp(enlacesAbiertos.clear);

    testWidgets('sin validar y sin WhatsApp: «Sin validar todavía» y el texto de siempre en los avisos',
        (WidgetTester tester) async {
      prepararReal(servidor(validado: false));
      await abrir(tester, '/perfil');
      expect(find.text('Sin validar todavía'), findsOneWidget);
      expect(find.text('Validado por WhatsApp'), findsNothing);
      expect(find.byIcon(Icons.check_rounded), findsNothing);
      expect(find.text('Recibe en WhatsApp los avisos de tu san'), findsOneWidget);
      expect(find.text('Conectado · te avisamos por WhatsApp'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('validado y conectado: «Validado por WhatsApp» con la marca verde y «Conectado»',
        (WidgetTester tester) async {
      prepararReal(servidor(validado: false, validadoWa: true, vinculado: true));
      await abrir(tester, '/perfil');
      expect(find.text('Validado por WhatsApp'), findsOneWidget);
      expect(find.text('Sin validar todavía'), findsNothing);
      final Finder marca = find.byIcon(Icons.check_rounded);
      expect(marca, findsOneWidget);
      expect(tester.widget<Icon>(marca).color, tester.element(marca).col.exito);
      expect(tester.widget<Text>(find.text('Validado por WhatsApp')).style!.color, tester.widget<Icon>(marca).color);
      expect(find.text('Conectado · te avisamos por WhatsApp'), findsOneWidget);
      expect(find.text('Recibe en WhatsApp los avisos de tu san'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('sin «celular_validado» en la respuesta se usa lo de mi_celular', (WidgetTester tester) async {
      prepararReal(servidor(validado: true));
      await abrir(tester, '/perfil');
      expect(find.text('Validado por WhatsApp'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('al volver a la app se lee otra vez el celular y el WhatsApp', (WidgetTester tester) async {
      final ServidorFalso f = servidor(validado: false, validadoWa: false, vinculado: true);
      prepararReal(f);
      await abrir(tester, '/perfil');
      expect(find.text('Sin validar todavía'), findsOneWidget);
      final int antes = veces(f, 'wa_estado');
      (f.respuestasRpc['wa_estado']! as Map<String, Object?>)['celular_validado'] = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(veces(f, 'wa_estado'), greaterThan(antes));
      expect(find.text('Validado por WhatsApp'), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('«Tu celular»', () {
    ServidorFalso servidor({required bool validado, required bool vinculado, bool conNumero = true}) {
      final ServidorFalso f = servidorConSesion();
      f.respuestasRpc['mi_celular'] = <Object?>[
        <String, Object?>{'telefono': '+18095550142', 'validado': validado},
      ];
      f.respuestasRpc['wa_estado'] = <String, Object?>{
        'disponible': true,
        'vinculado': vinculado,
        'esperando_confirmacion': false,
        'celular_validado': validado,
        if (conNumero) 'numero': '18095550100',
      };
      return f;
    }

    Future<void> abrir(WidgetTester tester) async {
      ventana(tester, 390, 2000);
      await tester.pumpWidget(const MisanApp(rutaInicial: '/perfil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Celular'));
      await tester.pumpAndSettle();
      expect(find.text('Tu celular'), findsOneWidget);
    }

    setUp(enlacesAbiertos.clear);

    testWidgets('conectado y sin validar: el texto y «Validar por WhatsApp» abre el chat de MiSan',
        (WidgetTester tester) async {
      prepararReal(servidor(validado: false, vinculado: true));
      await abrir(tester);
      expect(find.text('Tu WhatsApp ya está conectado. Falta validar este número.'), findsOneWidget);
      await tester.tap(find.text('Validar por WhatsApp'));
      await tester.pump();
      expect(enlacesAbiertos, <String>[urlValidarCelularWa('18095550100')]);
      expect(enlacesAbiertos.single,
          'https://wa.me/18095550100?text=${Uri.encodeComponent('Quiero validar mi celular')}');
      await cerrar(tester);
    });

    testWidgets('sin WhatsApp: «Se valida cuando conectas los avisos por WhatsApp.»', (WidgetTester tester) async {
      prepararReal(servidor(validado: false, vinculado: false));
      await abrir(tester);
      expect(find.text('Se valida cuando conectas los avisos por WhatsApp.'), findsOneWidget);
      expect(find.text('Validar por WhatsApp'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('validado: «Validado por WhatsApp.»', (WidgetTester tester) async {
      prepararReal(servidor(validado: true, vinculado: true));
      await abrir(tester);
      expect(find.text('Validado por WhatsApp.'), findsOneWidget);
      expect(find.text('Validar por WhatsApp'), findsNothing);
      await cerrar(tester);
    });

    testWidgets('sin el número de MiSan: se explica cómo validar desde el chat', (WidgetTester tester) async {
      prepararReal(servidor(validado: false, vinculado: true, conNumero: false));
      await abrir(tester);
      expect(find.text('Tu WhatsApp ya está conectado. Falta validar este número: escribe VALIDAR en el chat de MiSan.'),
          findsOneWidget);
      expect(find.text('Validar por WhatsApp'), findsNothing);
      await cerrar(tester);
    });
  });
}
