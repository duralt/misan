import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/real/acciones_reales.dart';
import 'package:misan/real/exportar_real.dart';
import 'package:misan/real/pagos_reales.dart';

void main() {
  pruebasDeArmar();
  test('la plantilla que genera la app se lee con las mismas filas', () {
    final TablaLeida t = leerTabla(tablaDeXlsx(plantillaXlsx()));
    expect(t.conTitulos, isTrue);
    expect(t.filas.map((FilaImportada f) => f.nombre).toList(), <String>['Ana Pérez', 'Luis Gómez']);
    expect(t.filas.map((FilaImportada f) => f.numeros).toList(), <int?>[2, 1]);
    expect(t.filas[0].fecha, isNotNull);
    expect(t.filas[1].fecha, isNull);
    expect(nombreDePlantilla, 'MiSan - plantilla.xlsx');
    expect(t.filas.every((FilaImportada f) => problemaDeFila(f, 500, hayFechas: false) == null), isTrue);
  });

  test('una fila sin nombre es un problema', () {
    final TablaLeida t = leerTabla('Nombre\tNúmeros\n\t2\nLuis\t1');
    expect(t.filas.any((FilaImportada f) => problemaDeFila(f, 500, hayFechas: false) != null), isTrue);
  });

  test('celdaDeCuadre: los cinco estados', () {
    CuotaReal c(int debe, int enviado, int confirmado) => CuotaReal(
        sanId: 's', fechaId: 'f', n: 1, fecha: DateTime(2030, 1, 15), miembroId: 'm', nombre: 'Ana',
        debe: debe, enviado: enviado, confirmado: confirmado, alDia: false);
    expect(celdaDeCuadre(c(0, 0, 0)), '');
    expect(celdaDeCuadre(c(500, 0, 500)), 'Pagó');
    expect(celdaDeCuadre(c(500, 500, 0)), 'Por confirmar');
    expect(celdaDeCuadre(c(500, 200, 0)), 'Parcial');
    expect(celdaDeCuadre(c(500, 0, 0)), 'Falta');
  });
}

void pruebasDeArmar() {
  test('datosDeArmar: quien ya existe en el servidor va con su miembro_id, sin nombre ni teléfono', () {
    final Miembro ana = miembroImportado('Ana Pérez', null);
    final Miembro inv = miembroImportado('Invitación 1', null);
    final Armado a = Armado(
      fechas: <DateTime>[DateTime(2030, 1, 15), DateTime(2030, 2, 15)],
      personas: <PersonaArmada>[
        PersonaArmada('p1', ana),
        PersonaArmada('p2', inv, filaId: 'm-10'),
        PersonaArmada('p3', miembroImportado('Gil Soto', null), sinApp: true),
      ],
      puestos: const <Puesto>[Puesto('p1', 1, 0), Puesto('p2', 1, 1), Puesto('p3', 1)],
      cupo: 3,
      porFecha: 1,
      tope: 1,
      cuota: 500,
    );
    final gente = datosDeArmar(a, soloPedidos: false, filas: <String, String>{'p1': 'm-3'}).gente;
    expect(gente[0]['miembro_id'], 'm-3');
    expect(gente[0].containsKey('nombre'), isFalse);
    expect(gente[0].containsKey('telefono'), isFalse);
    expect(gente[1]['miembro_id'], 'm-10');
    expect(gente[2]['nombre'], 'Gil Soto');
    expect(gente[2]['sin_app'], true);
    expect(gente[2].containsKey('miembro_id'), isFalse);
  });
}
