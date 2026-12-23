import 'idioma.dart';

/// Todos los textos del «?» de cada función, en un solo sitio: una clave por función.
/// Se corrigen y se traducen aquí; ninguna pantalla escribe su propia ayuda.
class TextoAyuda {
  const TextoAyuda({required String titulo, required String texto, String? ejemplo})
      : _titulo = titulo,
        _texto = texto,
        _ejemplo = ejemplo;

  final String _titulo;
  final String _texto;
  final String? _ejemplo;

  /// Nombre de la función; también el nombre para el lector de pantalla («Qué es …»).
  String get titulo => tr(_titulo);

  /// Una o dos frases de qué hace.
  String get texto => tr(_texto);

  /// «Por ejemplo: …», con cifras.
  String? get ejemplo {
    final String? e = _ejemplo;
    return e == null ? null : tr(e);
  }
}

class Ayudas {
  const Ayudas._();

  // idiomas: claves

  static const TextoAyuda igualParaTodos = TextoAyuda(
    titulo: 'Igual para todos',
    texto: 'Todos pagan la misma cuota y cada quien cobra en su fecha.',
    ejemplo: 'Por ejemplo: 10 personas a RD\$2,000. Cada fecha, una persona recibe lo de las demás.',
  );

  static const TextoAyuda porNumeros = TextoAyuda(
    titulo: 'Por números',
    texto:
        'Cada quien lleva los números que quiera y paga por cada uno. En una misma fecha pueden cobrar varias personas.',
    ejemplo:
        'Por ejemplo: quien lleva 3 números de RD\$1,000 paga RD\$3,000 por fecha y cobra 3 veces lo de un número. En los sanes que lo permiten se puede llevar medio número.',
  );

  static const TextoAyuda seRifa = TextoAyuda(
    titulo: 'Se rifa en cada entrega',
    texto: 'No hay orden fijo: en cada entrega se rifa quién cobra entre los que faltan.',
  );

  static const TextoAyuda ganancia = TextoAyuda(
    titulo: 'Quien organiza cobra una comisión',
    texto:
        'Quien organiza se queda con un porcentaje de cada entrega por su trabajo. Todo el mundo lo ve antes de entrar.',
    ejemplo: 'Por ejemplo: con 5 %, de una entrega de RD\$20,000 son RD\$1,000.',
  );

  static const TextoAyuda acomodar = TextoAyuda(
    titulo: 'Acomodar a los que faltan',
    texto: 'MiSan reparte por sorteo a quienes no pidieron turno, sin mover a quien ya tiene el suyo.',
  );

  static const TextoAyuda queLaGenteElija = TextoAyuda(
    titulo: 'Que la gente elija',
    texto:
        'Mandas un enlace y cada quien escoge sus números y su fecha entre las que tú abras. Tú aceptas a cada persona.',
  );

  static const TextoAyuda paraQueCuadre = TextoAyuda(
    titulo: 'Para que cuadre',
    texto:
        'Cada persona cobra todos sus números en una sola fecha. Si a alguien no le caben juntos, puedes mover a otra persona, cambiarle los números o dejar esos puestos abiertos.',
  );

  static const TextoAyuda turnoPedido = TextoAyuda(
    titulo: 'Turno pedido',
    texto: 'Esta persona pidió esa fecha. Al acomodar, MiSan no la mueve.',
  );

  static const TextoAyuda conExcepcion = TextoAyuda(
    titulo: 'Con excepción',
    texto: 'Lleva más números que el máximo, porque tú lo permitiste.',
  );

  static const TextoAyuda dividirNumero = TextoAyuda(
    titulo: 'Dividir mi número',
    texto:
        'Compartes tu número con otra persona: cada quien paga su parte y cobra su parte, en la misma fecha. Quien organiza tiene que aceptarla.',
    ejemplo:
        'Por ejemplo: de 2 números, uno y uno. Si el san admite medio número, de 1 salen medio y medio.',
  );

  static const TextoAyuda teLlegan = TextoAyuda(
    titulo: 'Te llegan',
    texto:
        'Es lo que te pagan los demás ese día: tu propia cuota no te la pagas a ti. Si el san tiene comisión, la comisión de quien organiza sale de ahí.',
    ejemplo:
        'Por ejemplo: los demás te pagan RD\$18,000 y esos RD\$18,000 son los que te llegan.',
  );

  static const TextoAyuda noMeLlego = TextoAyuda(
    titulo: 'No me llegó',
    texto: 'Le avisa a esa persona que su pago no aparece. Puede volver a mandarlo.',
  );

  static const TextoAyuda pedirOtroComprobante = TextoAyuda(
    titulo: 'Pedir otro comprobante',
    texto:
        'El comprobante no se lee o no es el correcto. Se le pide otro; el pago queda en espera.',
  );

  static const TextoAyuda recordar = TextoAyuda(
    titulo: 'Recordar',
    texto: 'Le mandas tú un recordatorio por WhatsApp. Con Plus, MiSan lo manda solo.',
  );

  static const TextoAyuda cobraPorQuienOrganiza = TextoAyuda(
    titulo: 'Cobra a través de quien organiza',
    texto: 'Sus pagos le llegan a quien organiza, que se los pasa.',
  );

  static const TextoAyuda sanSinTerminar = TextoAyuda(
    titulo: 'San sin terminar',
    texto:
        'Lo que armaste se guarda solo. Si no lo tocas en 30 días, se borra; antes te avisamos.',
  );

  static const TextoAyuda comoFunciona = TextoAyuda(
    titulo: '¿Cómo funciona este san?',
    texto: 'Las reglas de este san: quién cobra, cuándo y cómo se comprueba.',
  );

  static const TextoAyuda cuadre = TextoAyuda(
    titulo: 'El cuadre',
    texto:
        'El cuadre dice, persona por persona, cuánto ha puesto, cuánto ha recibido y si debe o se le debe. Sirve para revisar que todo esté claro.',
  );

  static const TextoAyuda plusPorSan = TextoAyuda(
    titulo: 'Plus por san',
    texto: 'Plus se activa en cada san por separado: RD\$199 al mes por san.',
  );

  // idiomas: dentro

  /// Todas, para revisar que cada una se use y que ninguna quede sin título.
  static const List<TextoAyuda> todas = <TextoAyuda>[
    igualParaTodos,
    porNumeros,
    seRifa,
    ganancia,
    acomodar,
    queLaGenteElija,
    paraQueCuadre,
    turnoPedido,
    conExcepcion,
    dividirNumero,
    teLlegan,
    noMeLlego,
    pedirOtroComprobante,
    recordar,
    cobraPorQuienOrganiza,
    sanSinTerminar,
    plusPorSan,
    comoFunciona,
    cuadre,
  ];
}
