import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/pantallas/importar.dart' show ejemploExcel;

/// Importar y exportar a Excel, plantillas y «¿Vas en el próximo?»: lo que no lleva pantalla.
void main() {
  group('leerTabla', () {
    test('con tabuladores y títulos', () {
      final TablaLeida t = leerTabla(
          'Nombre\tTeléfono\tNúmeros\tTotal\tFecha\nAna Pérez\t809-555-0141\t5\t5000\t27/01/2027');
      expect(t.conTitulos, isTrue);
      expect(t.filas.length, 1);
      final FilaImportada f = t.filas.first;
      expect(f.nombre, 'Ana Pérez');
      expect(f.telefono, '809-555-0141');
      expect(f.numeros, 5);
      expect(f.total, 5000);
      expect(f.fechaTexto, '27/01/2027');
    });

    test('con punto y coma y títulos distintos', () {
      final TablaLeida t =
          leerTabla('Nombre;Tel;Cant;Monto;Fecha\nAna;809-555-0141;5;RD\$ 5000;27/01/2027\nLuis;;4;;');
      expect(t.conTitulos, isTrue);
      expect(t.filas.length, 2);
      expect(t.filas[0].numeros, 5);
      expect(t.filas[0].total, 5000);
      expect(t.filas[1].telefono, '');
      expect(t.filas[1].numeros, 4);
      expect(t.filas[1].total, isNull);
    });

    test('con comas, columnas en otro orden y títulos por contenido', () {
      final TablaLeida t = leerTabla(
          'Números,Nombre completo,Whatsapp,Cobra,Paga\n5,Ana,809-555-0141,27/01/2027,5000');
      expect(t.conTitulos, isTrue);
      expect(t.filas.first.nombre, 'Ana');
      expect(t.filas.first.numeros, 5);
      expect(t.filas.first.telefono, '809-555-0141');
      expect(t.filas.first.fechaTexto, '27/01/2027');
      expect(t.filas.first.total, 5000);
    });

    test('sin títulos: Nombre, Teléfono, Números, Total, Fecha', () {
      final TablaLeida t = leerTabla(
          'Marcela Díaz\t809-555-0141\t5\t5000\t27/01/2027\nLuis Rodríguez\t829-555-0142\t4\t4000\t27/02/2027');
      expect(t.conTitulos, isFalse);
      expect(t.filas.length, 2);
      expect(t.filas.first.nombre, 'Marcela Díaz');
      expect(t.filas.last.numeros, 4);
    });

    test('BOM, saltos de Windows y comillas', () {
      final TablaLeida t =
          leerTabla('﻿Nombre,Teléfono,Números\r\n"Pérez, Ana",809-555-0141,5\r\n\r\n');
      expect(t.filas.length, 1);
      expect(t.filas.first.nombre, 'Pérez, Ana');
    });

    test('vacío', () {
      expect(leerTabla('').filas, isEmpty);
      expect(leerTabla('  \n \n').filas, isEmpty);
    });
  });

  test('normalizarTelefono', () {
    expect(normalizarTelefono('809-555-0141'), '809-555-0141');
    expect(normalizarTelefono('18095550141'), '809-555-0141');
    expect(normalizarTelefono('809-555-014'), isNull);
    expect(normalizarTelefono('(829) 555 0142'), '829-555-0142');
    expect(normalizarTelefono('849.555.0143'), '849-555-0143');
    expect(normalizarTelefono('787-555-0143'), isNull);
    expect(normalizarTelefono(''), isNull);
  });

  test('leerFecha', () {
    expect(leerFecha('27/01/2027'), DateTime(2027, 1, 27));
    expect(leerFecha('2027-01-27'), DateTime(2027, 1, 27));
    expect(leerFecha('27 ene 2027'), DateTime(2027, 1, 27));
    expect(leerFecha('5 Dic 2026'), DateTime(2026, 12, 5));
    expect(leerFecha('31/02/2027'), isNull);
    expect(leerFecha('27/13/2027'), isNull);
    expect(leerFecha('pronto'), isNull);
    expect(leerFecha(''), isNull);
  });

  group('el ejemplo', () {
    final List<FilaImportada> filas = leerTabla(ejemploExcel).filas;

    List<String?> problemas(List<FilaImportada> f, int valor) => <String?>[
          for (final FilaImportada x in f) problemaDeFila(x, valor, hayFechas: true),
        ];

    test('marca exactamente 2 problemas: el teléfono de Anderson y el total de Luis', () {
      expect(filas.length, 7);
      expect(valorDeFilas(filas), isNull);
      final List<String?> p = problemas(filas, 1000);
      expect(p.where((String? x) => x != null).length, 2);
      expect(p[4], 'Revisa este teléfono');
      expect(p[6], 'El total no cuadra: 4 números son RD\$4,000');
    });

    test('corregido son 30 números, 3 fechas de 10 y RD\$1,000 el número', () {
      final List<FilaImportada> bien = <FilaImportada>[...filas]
        ..[4] = filas[4].copiar(telefono: '809-555-0145')
        ..[6] = filas[6].copiar(sinTotal: true);
      expect(problemas(bien, 1000).every((String? x) => x == null), isTrue);
      expect(valorDeFilas(bien), 1000);
      expect(problemasDeFechas(bien), isEmpty);
      final San san = sanDeImportacion(bien, 1000);
      expect(san.totalNumeros, 30);
      expect(san.numerosPorFecha, 10);
      expect(san.errorDeNumeros, isNull);
      expect(san.nFechas, 3);
      expect(san.fechasCobro.length, 3);
      expect(san.cobros.length, 3);
      for (final List<Cobro> f in san.cobros) {
        expect(f.fold(0, (int a, Cobro c) => a + c.numeros), 10);
      }
      expect(san.fechasCobro.first, DateTime(2027, 1, 27));
    });

    test('una fecha que no suma lo mismo se avisa', () {
      const List<FilaImportada> f = <FilaImportada>[
        FilaImportada(nombre: 'A', numeros: 5, fechaTexto: '27/01/2027'),
        FilaImportada(nombre: 'B', numeros: 5, fechaTexto: '27/01/2027'),
        FilaImportada(nombre: 'C', numeros: 4, fechaTexto: '27/02/2027'),
        FilaImportada(nombre: 'D', numeros: 5, fechaTexto: '27/02/2027'),
        FilaImportada(nombre: 'E', numeros: 10, fechaTexto: '27/03/2027'),
      ];
      expect(problemasDeFechas(f), <String>['27 feb 2027 suma 9 números; las demás 10']);
    });

    test('problemas de fecha, de cantidad y sin fechas', () {
      const FilaImportada sinNumeros = FilaImportada(nombre: 'A', telefono: '809-555-0141');
      expect(problemaDeFila(sinNumeros, 1000, hayFechas: false), 'Falta la cantidad de números');
      const FilaImportada fechaMala =
          FilaImportada(nombre: 'A', numeros: 2, fechaTexto: 'pronto');
      expect(problemaDeFila(fechaMala, 1000, hayFechas: true), 'No entendí esta fecha');
      expect(problemaDeFila(fechaMala, 1000, hayFechas: false), 'No entendí esta fecha');
      const FilaImportada sinFecha = FilaImportada(nombre: 'A', numeros: 2);
      expect(problemaDeFila(sinFecha, 1000, hayFechas: false), isNull);
      expect(problemaDeFila(sinFecha, 1000, hayFechas: true), 'No entendí esta fecha');
    });

    test('sin fechas, el san sale en formación con la gente puesta', () {
      final List<FilaImportada> f = <FilaImportada>[
        for (int i = 0; i < 6; i++) FilaImportada(nombre: 'Persona $i', numeros: 5),
      ];
      final San san = sanDeImportacion(f, 1000);
      expect(san.fechasFijas, isNull);
      expect(san.totalNumeros, 30);
      expect(san.numerosPorFecha, 10);
      expect(san.participaciones.length, 6);
    });
  });

  group('exportar', () {
    test('el CSV de Contabilidad tiene BOM, el encabezado exacto y una fila por persona', () {
      final String csv = exportarCsv(contabilidad);
      expect(csv.startsWith('﻿'), isTrue);
      final List<String> lineas =
          csv.substring(1).split('\r\n').where((String l) => l.isNotEmpty).toList();
      expect(lineas.first, 'Nombre,Teléfono,Números,Paga por fecha,Cobra en total,Fecha de cobro');
      expect(lineas.length, 1 + contabilidad.participaciones.length);
      expect(csv.contains('RD\$'), isFalse);
      // Ana lleva 4 números: paga 4000 por fecha y cobra 40000.
      expect(lineas.any((String l) => l.startsWith('Ana Lucía Féliz,') && l.contains(',4,4000,40000,')),
          isTrue);
    });

    test('exportar y volver a importar da las mismas personas, números y fechas', () {
      final San san = contabilidad;
      final TablaLeida t = leerTabla(exportarCsv(san));
      expect(t.conTitulos, isTrue);
      expect(t.filas.length, san.participaciones.length);
      final List<DateTime> fechas = san.fechasCobro;
      for (int i = 0; i < san.participaciones.length; i++) {
        final Participacion p = san.participaciones[i];
        final FilaImportada f = t.filas[i];
        expect(f.nombre, p.miembro.nombre);
        expect(f.numeros, p.numeros);
        expect(f.telefonoOk, p.miembro.telefono, reason: p.miembro.nombre);
        expect(f.total, p.numeros * san.valorNumero);
        final List<DateTime> suyas = <DateTime>[
          for (int d = 0; d < san.cobros.length; d++)
            if (san.cobros[d].any((Cobro c) => c.miembro == p.miembro)) fechas[d],
        ];
        expect(suyas.length, 1);
        expect(f.fecha, suyas.first, reason: p.miembro.nombre);
      }
      expect(valorDeFilas(t.filas), san.valorNumero);
      expect(problemasDeFechas(t.filas), isEmpty);
      // Y con lo importado se arma el mismo reparto por fechas.
      final San otro = sanDeImportacion(t.filas, san.valorNumero);
      expect(otro.nFechas, san.nFechas);
      expect(otro.totalNumeros, san.totalNumeros);
    });
  });

  group('teléfonos de muestra', () {
    test('todos los miembros llevan uno válido y distinto', () {
      final List<Miembro> todos = <Miembro>[...Gente.todos, ...GenteConta.todos];
      expect(todos.length, 28);
      final Set<String> vistos = <String>{};
      for (final Miembro m in todos) {
        expect(normalizarTelefono(m.telefono), m.telefono, reason: m.nombre);
        expect(vistos.add(m.telefono), isTrue, reason: m.nombre);
      }
    });
  });

  group('plantillas', () {
    test('la plantilla de Contabilidad guarda reglas, gente y teléfonos', () {
      final PlantillaSan p = plantillaDe(contabilidad);
      expect(p.nombre, 'San de Contabilidad');
      expect(p.integrantes.length, 28);
      expect(p.totalNumeros, 100);
      expect(p.fechas, 10);
      expect(p.porFecha, 10);
      expect(p.tope, 6);
      expect(p.valor, 1000);
      expect(p.asigna, AsignaNumeros.organizadora);
      expect(p.integrantes.every((IntegrantePlantilla i) => i.telefono.isNotEmpty), isTrue);
      expect(p.resumen,
          'San de Contabilidad · 28 personas · 100 números · mensual, el día 27 · RD\$1,000 el número');
      expect(p.ultimaFecha, DateTime(2027, 8, 27));
    });

    test('el san de la plantilla empieza en la fecha que sigue a la última', () {
      final EstadoApp e = EstadoApp();
      final PlantillaSan p = e.guardarPlantilla(contabilidad);
      expect(e.plantillas.length, 1);
      final San s = e.sanDesdePlantilla(p);
      expect(s.primerPago, DateTime(2027, 9, 27));
      expect(s.totalNumeros, 100);
      expect(s.errorDeNumeros, isNull);
      expect(s.participaciones.length, 28);
      expect(s.numeros, 100);
      // Guardar otra vez con el mismo nombre la reemplaza.
      e.guardarPlantilla(contabilidad);
      expect(e.plantillas.length, 1);
    });

    test('el san del barrio también se puede guardar', () {
      final PlantillaSan p = plantillaDe(barrio);
      expect(p.integrantes.length, 8);
      expect(p.cuando, 'semanal, los sábados');
    });
  });

  group('¿Vas en el próximo?', () {
    test('las respuestas de demostración cuentan 20, 2, 3 y 2 (sin la organizadora)', () {
      final EstadoApp e = EstadoApp();
      e.simularRespuestas(contabilidad);
      final (int, int, int, int) c = contarRespuestas(<RespuestaRenovacion>[
        for (final Participacion p in contabilidad.participaciones)
          if (p.miembro != contabilidad.organizadora) e.respuestaDe(contabilidad, p.miembro),
      ]);
      expect(c, (20, 2, 3, 2));
      expect(e.respuestaDe(contabilidad, Gente.junior).numeros, 4);
      expect(e.respuestaDe(contabilidad, Gente.nena).numeros, 8);
      expect(e.respuestaDe(contabilidad, Gente.dario).tipo, TipoRespuesta.no);
      expect(e.respuestaDe(contabilidad, Gente.luis).tipo, TipoRespuesta.sinResponder);
    });

    test('la ventana de aviso: 15 días antes por defecto y hoy no está en ninguna', () {
      final EstadoApp e = EstadoApp();
      expect(e.diasAvisoRenovacion(contabilidad), 15);
      expect(e.fechaDeRenovacion(contabilidad), DateTime(2027, 8, 12));
      for (final San s in <San>[oficina, contabilidad, barrio]) {
        expect(e.enVentanaDeRenovacion(s), isFalse, reason: s.nombre);
      }
    });
  });
}
