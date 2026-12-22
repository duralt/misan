import 'package:flutter_test/flutter_test.dart';
import 'package:misan/real/correo_sugerido.dart';

void main() {
  test('sugiere el dominio correcto cuando está mal escrito', () {
    expect(sugerirCorreo('ana@gmial.com'), 'ana@gmail.com');
    expect(sugerirCorreo('ana@gmail.con'), 'ana@gmail.com');
    expect(sugerirCorreo('ana@gmai.com'), 'ana@gmail.com');
    expect(sugerirCorreo('Ana.Perez@hotmial.com'), 'Ana.Perez@hotmail.com');
    expect(sugerirCorreo('ana@outlok.com'), 'ana@outlook.com');
    expect(sugerirCorreo('ana@yaho.com'), 'ana@yahoo.com');
    expect(sugerirCorreo('ana@iclod.com'), 'ana@icloud.com');
  });

  test('no sugiere nada cuando el correo está bien, es de otro dominio o está a medias', () {
    expect(sugerirCorreo('ana@gmail.com'), isNull);
    expect(sugerirCorreo('ana@GMAIL.com'), isNull);
    expect(sugerirCorreo('ana@mail.com'), isNull);
    expect(sugerirCorreo('ana@hotmail.es'), isNull);
    expect(sugerirCorreo('ana@misan.test'), isNull);
    expect(sugerirCorreo('ana@empresa.com.do'), isNull);
    expect(sugerirCorreo('ana@gma'), isNull);
    expect(sugerirCorreo('ana'), isNull);
    expect(sugerirCorreo(''), isNull);
  });
}
