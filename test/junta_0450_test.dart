import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:misan/datos.dart';
import 'package:misan/excel.dart';
import 'package:misan/idioma.dart';
import 'package:misan/real/idioma_cuenta.dart';
import 'package:misan/real/sanes_reales.dart';
import 'package:misan/servidor/servidor.dart';
import 'package:misan/servidor/servidor_supabase.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.45.0, la junta: textos con dos sentidos, errores que se traducen al mostrarse y lo que queda escrito al cambiar
/// de idioma. Datos inventados.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => fijarIdiomaParaPruebas(Idioma.es));
  tearDown(() => fijarIdiomaParaPruebas(Idioma.es));

  test('trx: el mismo texto con dos sentidos; sin contexto en el catálogo vale tr, y en español no cambia', () {
    expect(trx('día', 'mar'), 'mar');
    fijarIdiomaParaPruebas(Idioma.en, catalogo: <String, String>{'mar': 'Mar', 'día|mar': 'Tue', 'lun': 'Mon'});
    expect(tr('mar'), 'Mar');
    expect(trx('día', 'mar'), 'Tue');
    expect(trx('día', 'lun'), 'Mon');
    expect(trx('día', 'dom'), 'dom');
  });

  test('un error de la app guarda el español y se traduce al mostrarse', () {
    fijarIdiomaParaPruebas(Idioma.en, catalogo: <String, String>{textoSinConexion: 'No internet connection.'});
    final ErrorDeServidor e = traducirError(ClientException('Failed to fetch'));
    expect(e.original, textoSinConexion);
    expect(e.mensaje, 'No internet connection.');
    fijarIdiomaParaPruebas(Idioma.es);
    expect(e.mensaje, 'No hay conexión a internet. Revisa tu señal e inténtalo de nuevo.');
  });

  test('una fecha corta escrita en un idioma se lee después de cambiar a otro', () {
    final DateTime d = DateTime(2026, 12, 5);
    fijarIdiomaParaPruebas(Idioma.fr, catalogo: <String, String>{'dic': 'déc.'});
    final String escrita = fechaSinDia(d);
    expect(escrita, '5 déc.');
    expect(fechaDe(escrita), d);
    fijarIdiomaParaPruebas(Idioma.es);
    expect(fechaDe(escrita), d);
    expect(fechaDe('5 dic'), d);
  });

  test('al cambiar de idioma los sanes se vuelven a armar en el idioma nuevo, sin llamar al servidor', () async {
    final ServidorFalso f = servidorConSesion();
    prepararReal(f);
    ponerSanDeEjemplo(f);
    await sanesReales.cargar();
    final San antes = sanesDelServidor.single;
    expect(antes.fechaCuota, endsWith(' ene'));
    final int llamadas = f.llamadas.length;

    fijarIdiomaParaPruebas(Idioma.en, catalogo: <String, String>{'ene': 'Jan'});
    olvidarTextosDelIdiomaAnterior();
    final San ahora = sanesDelServidor.single;
    expect(ahora.fechaCuota, antes.fechaCuota.replaceFirst('ene', 'Jan'));
    expect(ahora.id, antes.id);
    expect(ahora.fechasCobro, antes.fechasCobro);
    expect(ahora.participaciones.length, antes.participaciones.length);
    expect(f.llamadas.length, llamadas);
  });

  test('sin sanes leídos, cambiar de idioma no arma nada', () {
    prepararReal(servidorConSesion());
    olvidarTextosDelIdiomaAnterior();
    expect(sanesDelServidor, isEmpty);
  });

  test('la plantilla de Excel bajada en inglés se puede volver a subir', () {
    fijarIdiomaParaPruebas(Idioma.en, catalogo: <String, String>{
      'Nombre': 'Name',
      'Números': 'Shares',
      'Teléfono': 'Phone',
      'Fecha de cobro (opcional)': 'Payout date (optional)',
      'dic': 'Dec',
    });
    final List<List<String>> filas = filasDeLaPlantilla();
    expect(filas.first, <String>['Name', 'Shares', 'Phone', 'Payout date (optional)']);
    expect(filas[1].last, '17 Dec 2026');
    final TablaLeida t = leerTabla(filas.map((List<String> f) => f.join('\t')).join('\n'));
    expect(t.filas.map((FilaImportada f) => f.nombre), <String>['Ana Pérez', 'Luis Gómez']);
    expect(t.filas.map((FilaImportada f) => f.numeros), <int>[2, 1]);
    expect(t.filas.first.fecha, DateTime(2026, 12, 17));
  });
}
