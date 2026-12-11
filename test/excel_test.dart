import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/xlsx/leer_xlsx.dart';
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
    expect(normalizarTelefono('809-555-0141'), '+18095550141');
    expect(normalizarTelefono('18095550141'), '+18095550141');
    expect(normalizarTelefono('809-555-014'), isNull);
    expect(normalizarTelefono('(829) 555 0142'), '+18295550142');
    expect(normalizarTelefono('849.555.0143'), '+18495550143');
    // Sin país no se entiende (787 es de Puerto Rico): hay que elegir el país.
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
    expect(leerFecha('17 dic 2026'), DateTime(2026, 12, 17));
    expect(leerFecha('17-dic-26'), DateTime(2026, 12, 17));
    expect(leerFecha('17-dic-2026'), DateTime(2026, 12, 17));
    expect(leerFecha('17/12/26'), DateTime(2026, 12, 17));
    expect(leerFecha('1/2/27'), DateTime(2027, 2, 1));
  });

  group('el ejemplo', () {
    final List<FilaImportada> filas = leerTabla(ejemploExcel).filas;

    List<String?> problemas(List<FilaImportada> f, int valor) => <String?>[
          for (final FilaImportada x in f) problemaDeFila(x, valor, hayFechas: true),
        ];

    test('lee 26 personas sin la fila de Totales y «Montos» es lo que cobra cada quien', () {
      final TablaLeida tabla = leerTabla(ejemploExcel);
      expect(tabla.conTitulos, isTrue);
      expect(tabla.totalEsCobro, isTrue);
      expect(filas.length, 26);
      expect(filas.any((FilaImportada f) => f.nombre == 'Totales'), isFalse);
      expect(filas.first.nombre, 'Yadira Moreno');
      expect(filas.first.numeros, 5);
      expect(filas.first.total, 50000);
      expect(filas.every((FilaImportada f) => f.telefono.isEmpty), isTrue);
    });

    test('repara las 2 fechas al revés y el valor sale RD\$1,000 por fecha', () {
      final ({List<FilaImportada> filas, int corregidas}) r = repararFilas(filas);
      expect(r.corregidas, 2);
      final List<DateTime> fechas = <DateTime>{
        for (final FilaImportada f in r.filas) f.fecha!,
      }.toList();
      expect(fechas.length, 10);
      expect(fechas, containsAll(<DateTime>[DateTime(2027, 1, 12), DateTime(2027, 2, 12)]));
      expect(valorDeFilas(r.filas, totalEsCobro: true, fechas: 10), 1000);
      expect(problemasDeFechas(r.filas), isEmpty);
      expect(
        <String?>[
          for (final FilaImportada f in r.filas)
            problemaDeFila(f, 1000, hayFechas: true, multiploTotal: 10),
        ].every((String? x) => x == null),
        isTrue,
      );
      final San san = sanDeImportacion(r.filas, 1000);
      expect(san.totalNumeros, 100);
      expect(san.numerosPorFecha, 10);
      expect(san.nFechas, 10);
      expect(san.participaciones.length, 26);
      for (final List<Cobro> f in san.cobros) {
        expect(f.fold(0, (int a, Cobro c) => a + c.numeros), 10);
      }
    });

    test('con el ejemplo, /armar abre con 100 de 100 y 10 fechas completas', () {
      final ({List<FilaImportada> filas, int corregidas}) r = repararFilas(filas);
      final Armado a = armadoInicial(sanDeImportacion(r.filas, 1000));
      expect(a.cupo, 100);
      expect(a.cuadra, isTrue);
      expect(a.fechasCompletas, 10);
      expect(a.personasSinFecha, 0);
      expect(a.sinTelefono, 26);
      expect(a.razonPendiente, 'Faltan 26 teléfonos.');
    });

    test('un teléfono malo y un total que no cuadra dan exactamente 2 problemas', () {
      final TablaLeida tabla = leerTabla(
          'Nombre\tTeléfono\tNúmeros\tTotal\tFecha\n'
          'Ana\t809-555-0141\t5\t5000\t27/01/2027\n'
          'Beto\t12\t5\t5000\t27/01/2027\n'
          'Carla\t849-555-0143\t4\t4500\t27/02/2027\n'
          'Dani\t809-555-0144\t5\t5000\t27/02/2027');
      final List<String?> p = <String?>[
        for (final FilaImportada f in tabla.filas) problemaDeFila(f, 1000, hayFechas: true),
      ];
      expect(p.where((String? x) => x != null).length, 2);
      expect(p[1], 'Falta el país de este celular.');
      expect(p[2], 'El total no cuadra: 4 números son RD\$4,000');
    });

    test('un teléfono mal escrito es un problema; uno vacío no', () {
      const FilaImportada mal = FilaImportada(nombre: 'A', telefono: '12', numeros: 2);
      expect(problemaDeFila(mal, 1000, hayFechas: false), 'Falta el país de este celular.');
      const FilaImportada vacio = FilaImportada(nombre: 'A', numeros: 2);
      expect(problemaDeFila(vacio, 1000, hayFechas: false), isNull);
    });

    test('una fecha que no suma lo mismo se avisa', () {
      const List<FilaImportada> f = <FilaImportada>[
        FilaImportada(nombre: 'A', numeros: 5, fechaTexto: '27/01/2027'),
        FilaImportada(nombre: 'B', numeros: 5, fechaTexto: '27/01/2027'),
        FilaImportada(nombre: 'C', numeros: 4, fechaTexto: '27/02/2027'),
        FilaImportada(nombre: 'D', numeros: 5, fechaTexto: '27/02/2027'),
        FilaImportada(nombre: 'E', numeros: 10, fechaTexto: '27/03/2027'),
      ];
      // 0.34.0: el aviso nuevo pone ejemplos con lo que suma cada fecha (pedido del plan «San Abril»).
      expect(problemasDeFechas(f), <String>['Cada fecha tiene que sumar los mismos números: el 27 ene 2027 suma 10 y el 27 feb 2027 suma 9.']);
    });

    test('problemas de fecha, de cantidad y sin fechas (sin fecha entra y queda «Sin fecha»)', () {
      const FilaImportada sinNumeros = FilaImportada(nombre: 'A', telefono: '809-555-0141');
      expect(problemaDeFila(sinNumeros, 1000, hayFechas: false), 'Falta la cantidad de números');
      const FilaImportada fechaMala =
          FilaImportada(nombre: 'A', numeros: 2, fechaTexto: 'pronto');
      // Un texto que no es fecha se dice antes de crear (0.32.7): nada se ignora en silencio.
      const String dicho = 'No entendimos la fecha “pronto”. Corrígela o déjala vacía.';
      expect(problemaDeFila(fechaMala, 1000, hayFechas: true), dicho);
      expect(problemaDeFila(fechaMala, 1000, hayFechas: false), dicho);
      expect(fechaMala.pedido, isNull);
      const FilaImportada sinFecha = FilaImportada(nombre: 'A', numeros: 2);
      expect(problemaDeFila(sinFecha, 1000, hayFechas: false), isNull);
      expect(problemaDeFila(sinFecha, 1000, hayFechas: true), isNull);
    });

    test('«primero» y «último» en la columna de fecha se leen como pedido; otro texto, no', () {
      int? de(String s) => FilaImportada(nombre: 'A', numeros: 2, fechaTexto: s).pedido;
      expect(de('primero'), 0);
      expect(de('Primer'), 0);
      expect(de('1ro'), 0);
      expect(de('último'), -1);
      expect(de('ultimo'), -1);
      expect(de('final'), -1);
      expect(de('en la mitad'), isNull);
      expect(de('cuando pueda'), isNull);
      expect(de('17/12/2026'), isNull);
      expect(de(''), isNull);
    });

    test('la fila con «último» llega a la última fecha con «Turno pedido»', () {
      final TablaLeida tabla = leerTabla(
          'Nombre\tNúmeros\tFecha\nAna Prueba\t5\t17/12/2026\nBeto Prueba\t5\túltimo\nCarla Prueba\t5\t17/12/2026\nDani Prueba\t5\t24/12/2026');
      final List<FilaImportada> filas = repararFilas(tabla.filas).filas;
      expect(filas[1].fecha, isNull);
      expect(filas[1].pedido, -1);
      final San san = sanDeImportacion(filas, 1000);
      expect(avisosDePedidos(san), isEmpty);
      final Armado a = armadoInicial(san);
      final PersonaArmada beto = a.personas.firstWhere((PersonaArmada p) => p.nombre == 'Beto Prueba');
      final Puesto p = a.puestos.firstWhere((Puesto x) => x.personaId == beto.id);
      expect(p.fecha, a.fechas.length - 1);
      expect(p.pedido, isTrue);
      expect(a.puestos.every((Puesto x) => x.pedido), isTrue);
    });

    test('dos filas con el mismo nombre y turnos distintos no se confunden', () {
      final TablaLeida tabla = leerTabla(
          'Nombre\tNúmeros\tFecha\nAna Prueba\t5\t17/12/2026\nAna Prueba\t5\túltimo\nAna Prueba\t5\tprimero\nBeto Prueba\t5\t24/12/2026\nCarla Prueba\t5\t24/12/2026\nDani Prueba\t5');
      final List<FilaImportada> filas = repararFilas(tabla.filas).filas;
      final San san = sanDeImportacion(filas, 1000);
      expect(san.pedidos, <int, int>{1: -1, 2: 0});
      final Armado a = armadoInicial(san);
      final List<Puesto> anas = <Puesto>[
        for (final PersonaArmada p in a.personas)
          if (p.nombre == 'Ana Prueba') a.puestos.firstWhere((Puesto s) => s.personaId == p.id),
      ];
      expect(anas.map((Puesto p) => p.fecha).toList(), <int?>[0, a.fechas.length - 1, 0]);
    });

    test('si «último» no cabe en la última fecha, queda sin fecha y sale el aviso', () {
      final TablaLeida tabla = leerTabla(
          'Nombre\tNúmeros\tFecha\nAna Prueba\t5\t17/12/2026\nBeto Prueba\t5\túltimo\nCarla Prueba\t5\t24/12/2026\nDani Prueba\t5\t24/12/2026');
      final List<FilaImportada> filas = repararFilas(tabla.filas).filas;
      final San san = sanDeImportacion(filas, 1000);
      final Armado a = armadoInicial(san);
      final PersonaArmada beto = a.personas.firstWhere((PersonaArmada p) => p.nombre == 'Beto Prueba');
      expect(a.puestos.firstWhere((Puesto x) => x.personaId == beto.id).fecha, isNull);
      expect(avisosDePedidos(san), <String>['A Beto Prueba no le cabe en la fecha que pidió.']);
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

  group('modelo descargable', () {
    test('lleva los títulos y tres filas con teléfonos 809-555-010x y las fechas exactas', () {
      final List<List<String>> f = filasDelModelo();
      expect(f.first, <String>['Nombre', 'Teléfono', 'Números', 'Fecha de cobro']);
      expect(f.length, 4);
      expect(f.skip(1).map((List<String> x) => x[1]).toList(),
          <String>['809-555-0101', '809-555-0102', '809-555-0103']);
      for (final List<String> x in f.skip(1)) {
        expect(RegExp(r'^809-555-010\d$').hasMatch(x[1]), isTrue, reason: x[1]);
      }
      expect(f.skip(1).map((List<String> x) => x[3]).toList(),
          <String>['17 dic 2026', '17 dic 2026', '24 dic 2026']);
    });

    test('el .xlsx del modelo se vuelve a leer: 3 personas con teléfono y fecha', () {
      final String tabla = tablaDeXlsx(modeloXlsx());
      final TablaLeida t = leerTabla(tabla);
      expect(t.conTitulos, isTrue);
      expect(t.filas.length, 3);
      expect(t.filas.every((FilaImportada f) => f.telefonoOk != null), isTrue);
      expect(t.filas.map((FilaImportada f) => f.fecha).toList(),
          <DateTime?>[DateTime(2026, 12, 17), DateTime(2026, 12, 17), DateTime(2026, 12, 24)]);
      expect(t.filas.map((FilaImportada f) => f.numeros).toList(), <int?>[5, 3, 2]);
    });
  });

  group('exportar a .xlsx', () {
    test('trae el mismo contenido que el CSV', () {
      final List<List<String>> filas = leerXlsx(exportarXlsx(contabilidad));
      expect(filas, filasDeSan(contabilidad));
    });
  });

  group('repararFechas', () {
    test('las 6 fechas del ejemplo: 2 corregidas y la quinta es el 12 feb 2027', () {
      final FechasReparadas r = repararFechas(<String>[
        '17/12/2026', '24/12/2026', '1/12/2027', '28/1/2027', '2/12/2027', '28/2/2027',
      ]);
      expect(r.corregidas, 2);
      expect(r.porTexto['1/12/2027'], DateTime(2027, 1, 12));
      expect(r.porTexto['2/12/2027'], DateTime(2027, 2, 12));
      expect(r.fechas[4], DateTime(2027, 2, 12));
    });

    test('si ya vienen en orden no toca nada', () {
      final FechasReparadas r = repararFechas(<String>['17/12/2026', '24/12/2026', '12/01/2027']);
      expect(r.corregidas, 0);
      expect(r.fechas.last, DateTime(2027, 1, 12));
    });

    test('corrige las que Excel guardó con el día y el mes al revés', () {
      final FechasReparadas r =
          repararFechas(<String>['17/12/2026', '24/12/2026', '1/12/2027', '28/1/2027']);
      expect(r.corregidas, 1);
      expect(r.porTexto['1/12/2027'], DateTime(2027, 1, 12));
    });
  });
}
