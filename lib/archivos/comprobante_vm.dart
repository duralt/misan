import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'archivo_elegido.dart' show maximoComprobante;

/// El lado mayor con el que empieza el comprobante, como en la web.
const int ladoMaximoComprobante = 1600;

/// La foto del comprobante como JPEG de [maximo] bytes o menos, igual que en la web (`archivos_web.dart`): primero con
/// el lado mayor de 1600 px y calidad 0.85; si pesa más, otra vez con ¾ del lado y 0.1 menos de calidad (sin bajar de
/// 0.5), hasta 6 veces. Sale derecha según su orientación y sin los datos de la foto (lugar, fecha, teléfono), como la
/// que arma el navegador. Nulo si no es una imagen o si no cabe.
/// Corre fuera del hilo de la pantalla (`compute`): solo recibe y devuelve bytes.
Uint8List? comprimirComprobante(Uint8List foto, {int maximo = maximoComprobante}) {
  try {
    final img.Image? leida = img.decodeImage(foto);
    if (leida == null || leida.width <= 0 || leida.height <= 0) return null;
    final img.Image derecha = img.bakeOrientation(leida)..exif = img.ExifData();
    final int ancho = derecha.width;
    final int alto = derecha.height;
    final int mayor = math.max(ancho, alto);
    int lado = ladoMaximoComprobante;
    double calidad = 0.85;
    for (int intento = 0; intento < 6; intento++) {
      final double escala = mayor > lado ? lado / mayor : 1;
      final img.Image chica = escala < 1
          ? img.copyResize(
              derecha,
              width: math.max(1, (ancho * escala).round()),
              height: math.max(1, (alto * escala).round()),
              interpolation: img.Interpolation.average,
            )
          : derecha;
      chica.exif = img.ExifData();
      final Uint8List jpg = img.encodeJpg(chica, quality: (calidad * 100).round());
      if (jpg.length <= maximo) return jpg;
      lado = (lado * 0.75).round();
      calidad = calidad > 0.5 ? calidad - 0.1 : calidad;
    }
    return null;
  } catch (_) {
    return null;
  }
}
