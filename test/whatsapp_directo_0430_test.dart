import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/whatsapp_directo.dart';

/// 0.43.0: en la app instalada del iPhone, WhatsApp se abre directo (sin dejar el navegador en blanco encima).
void main() {
  group('enlaceDirectoDeWhatsApp', () {
    test('con número y texto, sin número y sin texto', () {
      expect(enlaceDirectoDeWhatsApp('https://wa.me/18095550123?text=Hola%20mundo'),
          'whatsapp://send?phone=18095550123&text=Hola%20mundo');
      expect(enlaceDirectoDeWhatsApp('https://wa.me/?text=Hola'), 'whatsapp://send?text=Hola');
      expect(enlaceDirectoDeWhatsApp('https://wa.me/18095550123'), 'whatsapp://send?phone=18095550123');
    });

    test('ñ, tildes, saltos de línea y «&» llegan tal como venían', () {
      final String texto = Uri.encodeComponent('Año de María:\n¿Vienes? Pan & café');
      expect(enlaceDirectoDeWhatsApp('https://wa.me/?text=$texto'), 'whatsapp://send?text=$texto');
      expect(enlaceDirectoDeWhatsApp('https://wa.me/18095550123?text=$texto'),
          'whatsapp://send?phone=18095550123&text=$texto');
    });

    test('cualquier otra dirección es nula', () {
      for (final String url in <String>[
        '',
        'http://wa.me/18095550123',
        'https://ejemplo.com/?text=Hola',
        'https://wa.me.ejemplo.com/18095550123',
        'https://ejemplo.com/https://wa.me/18095550123',
      ]) {
        expect(enlaceDirectoDeWhatsApp(url), isNull, reason: url);
      }
    });
  });

  group('abrirEnlaceCon', () {
    final List<String> pestanas = <String>[];
    final List<String> idas = <String>[];
    void Function()? respaldo;

    void abrir(String url, {required bool instalada}) {
      pestanas.clear();
      idas.clear();
      respaldo = null;
      abrirEnlaceCon(url,
          instaladaEnIphone: instalada,
          abrirPestana: pestanas.add,
          irA: idas.add,
          vigilarSalida: (void Function() f) => respaldo = f);
    }

    test('instalada y wa.me: va directo, sin pestaña', () {
      abrir('https://wa.me/18095550123?text=Hola', instalada: true);
      expect(idas, <String>['whatsapp://send?phone=18095550123&text=Hola']);
      expect(pestanas, isEmpty);
    });

    test('instalada y otra dirección: pestaña, como siempre', () {
      abrir('https://ejemplo.com/pagina', instalada: true);
      expect(pestanas, <String>['https://ejemplo.com/pagina']);
      expect(idas, isEmpty);
      expect(respaldo, isNull);
    });

    test('sin instalar y wa.me: pestaña con la dirección original', () {
      abrir('https://wa.me/?text=Hola', instalada: false);
      expect(pestanas, <String>['https://wa.me/?text=Hola']);
      expect(idas, isEmpty);
      expect(respaldo, isNull);
    });

    test('el respaldo navega a la dirección https solo si se llama (WhatsApp no salió)', () {
      abrir('https://wa.me/?text=Hola', instalada: true);
      // Si WhatsApp salió, nadie llama al respaldo: solo se fue al esquema.
      expect(idas, <String>['whatsapp://send?text=Hola']);
      respaldo!();
      expect(idas, <String>['whatsapp://send?text=Hola', 'https://wa.me/?text=Hola']);
      expect(pestanas, isEmpty);
    });
  });
}
