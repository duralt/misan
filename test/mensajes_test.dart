import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:misan/real/mensajes.dart';

void main() {
  const String e = 'https://duralt.github.io/misan/beta/#/u/ABCDEFGH';

  test('A1: el enlace general lleva quién invita, el san, la cuota y el enlace al final', () {
    expect(
        mensajeEnlaceGeneral(organiza: 'Ana', san: 'San de prueba', cuota: 500, frecuencia: 'cada semana', enlace: e),
        'Ana te invita a su san “San de prueba” en MiSan: RD\$500 cada semana. '
        'Entra aquí para ver los detalles y aceptar: $e');
  });

  group('A2: invitación personal', () {
    test('con fecha', () {
      expect(
          mensajeInvitacionPersonal(
              nombre: 'Elsa', organiza: 'Ana', san: 'S', unidades: 2, cuota: 1000, frecuencia: 'cada semana',
              fechaCobro: DateTime(2030, 2, 15), enlace: e),
          'Hola Elsa, Ana te invita a su san “S” en MiSan: 2 números, RD\$2,000 cada semana. '
          'Cobras el viernes 15 de febrero. Entra aquí para ver los detalles y aceptar o no: $e');
    });

    test('medio número, y el turno por sorteo', () {
      final String t = mensajeInvitacionPersonal(
          nombre: 'Elsa', organiza: 'Ana', san: 'S', unidades: 1, escala: 2, cuota: 1000,
          frecuencia: 'cada semana', porSorteo: true, enlace: e);
      expect(t, contains('medio número, RD\$500 cada semana.'));
      expect(t, contains('El turno sale por sorteo. Entra aquí para ver los detalles y aceptar o no: $e'));
    });

    test('sin fecha y sin sorteo: quien organiza dirá la fecha', () {
      expect(
          mensajeInvitacionPersonal(
              nombre: 'Elsa', organiza: 'Ana', san: 'S', unidades: 1, cuota: 1000, frecuencia: 'cada semana', enlace: e),
          contains('1 número, RD\$1,000 cada semana. Entra aquí'));
    });
  });

  test('A2 con lo que cobra: 2 turnos y 1 turno (H12)', () {
    expect(
        mensajeInvitacionPersonal(
            nombre: 'Pedro Rosario', organiza: 'Rosa E.', san: 'San R3', unidades: 2, cuota: 1000,
            frecuencia: 'mensual (el día 17)', cobroPorTurno: 7000, cadaTexto: cadaDeFrecuencia('mensual (el día 17)'),
            fechaCobro: DateTime(2027, 1, 17), fechasCobro: <DateTime>[DateTime(2027, 1, 17), DateTime(2027, 3, 17)],
            enlace: e),
        'Hola Pedro Rosario, Rosa E. te invita a su san “San R3” en MiSan: llevas 2 números y pagas RD\$2,000 '
        'cada mes (el día 17). Cobras 2 veces, RD\$7,000 cada vez: el domingo 17 de enero y el miércoles 17 de marzo. '
        'Entra aquí para ver los detalles y aceptar o no: $e');
    expect(
        mensajeInvitacionPersonal(
            nombre: 'Luis Gomez', organiza: 'Rosa E.', san: 'San R3', unidades: 1, cuota: 1000,
            frecuencia: 'mensual (el día 17)', cobroPorTurno: 7000, cadaTexto: 'cada mes (el día 17)',
            fechaCobro: DateTime(2027, 5, 17), enlace: e),
        'Hola Luis Gomez, Rosa E. te invita a su san “San R3” en MiSan: llevas 1 número y pagas RD\$1,000 '
        'cada mes (el día 17). Cobras RD\$7,000 el lunes 17 de mayo. '
        'Entra aquí para ver los detalles y aceptar o no: $e');
  });

  group('A3: división', () {
    test('completa', () {
      expect(
          mensajeDivision(
              de: 'Ana', san: 'S', parte: 'medio número', cuotaB: 500, llegaB: 1000,
              fechaCobro: DateTime(2030, 2, 15), enlace: e),
          'Ana quiere dividir su número del san “S” contigo en MiSan: tú llevarías medio número, '
          'pagarías RD\$500 cada fecha y recibirías RD\$1,000 el viernes 15 de febrero. '
          'Entra aquí para aceptar o decir que no: $e');
    });

    test('sin fecha de cobro o sin lo que llega, se omite', () {
      expect(mensajeDivision(de: 'Ana', san: 'S', parte: 'medio número', cuotaB: 500, llegaB: 1000, enlace: e),
          contains('pagarías RD\$500 cada fecha y recibirías RD\$1,000. Entra'));
      expect(mensajeDivision(de: 'Ana', san: 'S', parte: 'medio número', cuotaB: 500, enlace: e),
          contains('pagarías RD\$500 cada fecha. Entra'));
    });

    test('la parte', () {
      expect(parteDeDivisionTexto(0.5, 0.5), 'medio número');
      expect(parteDeDivisionTexto(2, 3), '2 de sus 5 números');
    });
  });

  group('A4: recordatorio de pago', () {
    test('una cuota', () {
      expect(
          mensajeRecordatorioDePago(nombre: 'Elsa', san: 'S', monto: 500, fecha: '15 feb', enlace: e),
          'Hola Elsa, te recuerdo tu cuota de RD\$500 del san “S” (15 feb). Puedes pagarla aquí: $e');
    });

    test('varias cuotas del mismo san', () {
      expect(
          mensajeRecordatorioDePago(nombre: 'Elsa', san: 'S', monto: 500, fecha: '15 feb', cuotas: 3, total: 1500, enlace: e),
          'Hola Elsa, te recuerdo tus 3 cuotas del san “S”: RD\$1,500. Puedes pagarlas aquí: $e');
    });
  });

  test('A2 sin nombre: «Invitación 2» o vacío no se saluda por nombre, y sin turno no dice nada', () {
    const String resto = 'Ana te invita a su san “S” en MiSan: 1 número, RD\$500 cada semana. '
        'Entra aquí para ver los detalles y aceptar o no: $e';
    for (final String n in <String>['', 'Invitación 2']) {
      expect(
          mensajeInvitacionPersonal(
              nombre: n, organiza: 'Ana', san: 'S', unidades: 1, cuota: 500, frecuencia: 'cada semana', enlace: e),
          'Hola, $resto');
    }
    expect(
        mensajeInvitacionPersonal(
            nombre: 'Elsa', organiza: 'Ana', san: 'S', unidades: 1, cuota: 500, frecuencia: 'cada semana', enlace: e),
        'Hola Elsa, $resto');
  });

  test('A5: la forma de cobro lleva el enlace a los sanes', () {
    expect(mensajeFormaDeCobro(aviso: 'Hola Ana, ¿cómo vas a cobrar?', enlace: enlaceDeLaApp('sanes')),
        'Hola Ana, ¿cómo vas a cobrar? Entra aquí: https://duralt.github.io/misan/beta/#/sanes');
    expect(enlaceDeLaApp('/pagos'), 'https://duralt.github.io/misan/beta/#/pagos');
  });

  // Guardián: nada con un enlace de MiSan sale por WhatsApp ni al portapapeles si no viene de mensajes.dart.
  test('guardián: WhatsApp y portapapeles solo reciben mensajes de mensajes.dart', () {
    final List<String> fallas = <String>[];
    for (final String dir in <String>['lib/pantallas/real', 'lib/real']) {
      for (final FileSystemEntity f in Directory(dir).listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart') || f.path.endsWith('mensajes.dart')) continue;
        // El recibo y la cuenta/monto no llevan enlace de MiSan.
        if (f.path.endsWith('recibo_real.dart')) continue;
        final String src = f.readAsStringSync();
        // Funciones de texto armadas fuera de mensajes.dart.
        for (final RegExpMatch m in RegExp(r'String\s+mensaje\w*\s*\(').allMatches(src)) {
          fallas.add('${f.path}: define ${m.group(0)}');
        }
        for (final RegExpMatch m in RegExp(r'(Clipboard\.setData\(|urlWhatsApp\(|wa\.me)').allMatches(src)) {
          if (src.startsWith('import', m.start - 0) || src.substring(src.lastIndexOf('\n', m.start) + 1, m.start).trimLeft().startsWith('import')) {
            continue;
          }
          final int fin = src.indexOf(';', m.start);
          final String sentencia = src.substring(m.start, fin < 0 ? src.length : fin);
          final bool conEnlace = RegExp(r'enlace|clave|codigo|link', caseSensitive: false).hasMatch(sentencia);
          if (conEnlace && !sentencia.contains('mensaje') && !sentencia.contains('.mensaje')) {
            fallas.add('${f.path}: ${sentencia.split('\n').first}');
          }
        }
      }
    }
    expect(fallas, isEmpty);
  });

  // Guardián 0.30.0: toda llamada a armar_san pasa por acciones_reales.dart, que manda el codigo de quien ya lo tiene.
  test('guardián: armar_san solo se llama desde acciones_reales.dart y manda el codigo', () {
    final List<String> fuera = <String>[];
    for (final FileSystemEntity f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart') || f.path.endsWith('acciones_reales.dart')) continue;
      if (f.readAsStringSync().contains("'armar_san'")) fuera.add(f.path);
    }
    expect(fuera, isEmpty);
    final String src = File('lib/real/acciones_reales.dart').readAsStringSync();
    expect(src.contains("'codigo'"), isTrue);
    expect(src.contains("'miembro_id'"), isTrue);
    expect(src.contains('filas: filasDelServidor(sanId, a)'), isTrue);
    expect(src.contains('codigos: codigosConocidos[sanId]'), isTrue);
  });
}
