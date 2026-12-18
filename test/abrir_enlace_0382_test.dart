import 'package:flutter_test/flutter_test.dart';
import 'package:misan/archivos/archivos_vm.dart';
import 'package:misan/en_el_telefono.dart';
import 'package:misan/widgets/abrir_una_vez.dart';

/// 0.38.2: en la APK de Android «Abrir WhatsApp» y todo botón con enlace no hacía nada; ahora `abrirEnlace` lo abre
/// fuera de la app. Aquí el abridor es falso: nunca se toca la plataforma.
void main() {
  late List<Uri> abiertos;
  final bool Function() abrirOriginal = enElTelefono;
  final Future<bool> Function(Uri) abridorOriginal = abridorDeEnlaces;

  setUp(() {
    abiertos = <Uri>[];
    enlacesAbiertos.clear();
    abridorDeEnlaces = (Uri u) async {
      abiertos.add(u);
      return true;
    };
  });

  tearDown(() {
    enElTelefono = abrirOriginal;
    abridorDeEnlaces = abridorOriginal;
  });

  group('en el teléfono', () {
    setUp(() => enElTelefono = () => true);

    test('WhatsApp conserva el texto codificado', () {
      abrirEnlace('https://wa.me/18095550100?text=Hola%20mundo');
      expect(abiertos.single, Uri.parse('https://wa.me/18095550100?text=Hola%20mundo'));
      expect(abiertos.single.queryParameters['text'], 'Hola mundo');
      expect(abiertos.single.toString(), 'https://wa.me/18095550100?text=Hola%20mundo');
      expect(enlacesAbiertos, <String>['https://wa.me/18095550100?text=Hola%20mundo']);
    });

    test('mailto: y tel:', () {
      abrirEnlace('mailto:persona@example.com?subject=Hola%20MiSan');
      abrirEnlace('tel:+18095550100');
      expect(abiertos.map((Uri u) => u.scheme).toList(), <String>['mailto', 'tel']);
      expect(abiertos[0].path, 'persona@example.com');
      expect(abiertos[1].toString(), 'tel:+18095550100');
    });

    test('un texto que no es enlace no lanza ni abre nada', () {
      expect(() => abrirEnlace('esto no es un enlace'), returnsNormally);
      expect(() => abrirEnlace(''), returnsNormally);
      expect(() => abrirEnlace('http://[::1'), returnsNormally);
      expect(abiertos, isEmpty);
    });

    test('si el abridor falla, no lanza', () async {
      abridorDeEnlaces = (Uri u) async => throw StateError('sin app');
      expect(() => abrirEnlace('https://wa.me/18095550100'), returnsNormally);
      abridorDeEnlaces = (Uri u) => throw StateError('sin app');
      expect(() => abrirEnlace('https://wa.me/18095550100'), returnsNormally);
      await Future<void>.delayed(Duration.zero);
    });

    test('abrirEnlaceUnaVez: un toque abre una vez; otro toque legítimo después sí abre', () async {
      abrirEnlaceUnaVez('https://wa.me/18095550100');
      abrirEnlaceUnaVez('https://wa.me/18095550100');
      await Future<void>.delayed(Duration.zero);
      expect(abiertos.length, 1);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      abrirEnlaceUnaVez('https://wa.me/18095550100');
      await Future<void>.delayed(Duration.zero);
      expect(abiertos.length, 2);
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
  });

  test('en modo prueba normal no se llama a la plataforma, pero el enlace se anota', () {
    expect(enElTelefono(), isFalse);
    abrirEnlace('https://wa.me/18095550100?text=Hola%20mundo');
    expect(abiertos, isEmpty);
    expect(enlacesAbiertos.single, 'https://wa.me/18095550100?text=Hola%20mundo');
  });
}
