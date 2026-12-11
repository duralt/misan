import '../datos.dart';
import 'divisiones_reales.dart' show DivisionReal;

// Todo lo que sale de la app hacia WhatsApp o el portapapeles con un enlace de MiSan se escribe aquí.
// Regla: primero el motivo (quién, qué, qué hacer) y al final el enlace; nunca un enlace solo.
// Son funciones puras, cada una con su prueba; las pantallas no arman estos textos por su cuenta
// (lo vigila una prueba).

const String _baseDeLaApp = 'https://duralt.github.io/misan/beta/#';

/// Un enlace a una pantalla de la app, por ejemplo `enlaceDeLaApp('pagos')`.
String enlaceDeLaApp(String ruta) => '$_baseDeLaApp/${ruta.replaceFirst(RegExp(r'^/'), '')}';

/// A1. Lo que manda quien organiza con el enlace general del san.
String mensajeEnlaceGeneral({
  required String organiza,
  required String san,
  required int cuota,
  required String frecuencia,
  required String enlace,
}) =>
    '$organiza te invita a su san “$san” en MiSan: ${rd(cuota)} $frecuencia. '
    'Entra aquí para ver los detalles y aceptar: $enlace';

/// A2. La invitación personal a quien se agregó con la app. [unidades] y [escala] son los de `Armado`
/// (con escala 2, 1 unidad es medio número). [fechaCobro]: su fecha, si ya la tiene; [porSorteo]: el
/// orden se saca por sorteo.
String mensajeInvitacionPersonal({
  required String nombre,
  required String organiza,
  required String san,
  required int unidades,
  int escala = 1,
  required int cuota,
  required String frecuencia,
  DateTime? fechaCobro,
  bool porSorteo = false,
  required String enlace,

  /// 0.33.0: todas sus fechas, si cobra en más de una («Cobras el 17 dic y el 17 mar.»).
  List<DateTime> fechasCobro = const <DateTime>[],
}) {
  final String turno = fechasCobro.length > 1
      ? 'Cobras ${frasePuestos(fechasCobro)}. '
      : fechaCobro != null
          ? 'Cobras el ${fechaLarga(fechaCobro).toLowerCase()}. '
          : (porSorteo ? 'El turno sale por sorteo. ' : '');
  final int total = (cuota * unidades / escala).round();
  // Sin nombre, o con «Invitación 2» (lo que pone el servidor), no se saluda por nombre.
  final bool sinNombre = nombre.trim().isEmpty || RegExp(r'^Invitación \d+$').hasMatch(nombre.trim());
  return '${sinNombre ? 'Hola' : 'Hola $nombre'}, $organiza te invita a su san “$san” en MiSan: '
      '${cantidadTexto(unidades, escala)}, ${rd(total)} $frecuencia. '
      '${turno}Entra aquí para ver los detalles y aceptar o no: $enlace';
}

/// Lo que lleva quien recibe la división: «medio número», «1 número» o «2 de sus 5 números» (en un san por números).
String parteDeDivisionTexto(double numeros, double numerosQuedan) {
  if (numeros < 1) return 'medio número';
  String entero(double x) => x == x.roundToDouble() ? '${x.round()}' : '$x';
  // Sin lo que le queda a quien divide, «1 de sus 1 números» sonaba a que se quedaba sin nada.
  if (numerosQuedan <= 0) return numeros == 1 ? '1 número' : '${entero(numeros)} números';
  return '${entero(numeros)} de sus ${entero(numeros + numerosQuedan)} números';
}

/// «medio número», «1 número», «2 números».
String numerosTexto(double x) {
  if (x < 1) return 'medio número';
  final String n = x == x.roundToDouble() ? '${x.round()}' : '$x';
  return x == 1 ? '1 número' : '$n números';
}

/// A3. Lo que se le manda a quien le dividen un número. Sin [llegaB] no dice lo que recibiría; sin
/// [fechaCobro] no dice el día.
String mensajeDivision({
  required String de,
  required String san,
  required String parte,
  int? cuotaB,
  int? llegaB,
  DateTime? fechaCobro,
  required String enlace,
}) =>
    '$de quiere dividir su número del san “$san” contigo en MiSan: tú llevarías $parte'
    '${cuotaB == null ? '' : ', pagarías ${rd(cuotaB)} cada fecha'}'
    '${cuotaB == null || llegaB == null ? '' : ' y recibirías ${rd(llegaB)}${fechaCobro == null ? '' : ' el ${fechaLarga(fechaCobro).toLowerCase()}'}'}. '
    'Entra aquí para aceptar o decir que no: $enlace';

/// A4. El recordatorio de pago por WhatsApp a alguien con la app. Con [cuotas] de 2 en adelante junta
/// las cuotas pendientes del san y dice el [total]; si no, el [monto] y la [fecha] de la cuota.
String mensajeRecordatorioDePago({
  required String nombre,
  required String san,
  required int monto,
  required String fecha,
  int cuotas = 1,
  int? total,
  required String enlace,
}) =>
    cuotas > 1
        ? 'Hola $nombre, te recuerdo tus $cuotas cuotas del san “$san”: ${rd(total ?? monto)}. '
            'Puedes pagarlas aquí: $enlace'
        : 'Hola $nombre, te recuerdo tu cuota de ${rd(monto)} del san “$san” ($fecha). '
            'Puedes pagarla aquí: $enlace';

/// A5. «Avisarle por WhatsApp» de la forma de cobro: el aviso de siempre y el enlace a sus sanes.
String mensajeFormaDeCobro({required String aviso, required String enlace}) => '$aviso Entra aquí: $enlace';

// ---------- Armados con los datos de un san ----------

/// La frecuencia que se dice en los mensajes: «cada semana», «el 15 y el 30»…
String _frecuenciaDe(San san) =>
    san.calendario == null ? san.frecuencia : frecuenciaTextoDeFechas(san.calendario!, san.fechasCobro);

/// Quién organiza, como se nombra en los mensajes.
String _organizaDe(San san) => san.quienOrganiza?.corto ?? 'Quien organiza';

/// A1 con los datos de [san].
String mensajeEnlaceDelSan(San san, String enlace) => mensajeEnlaceGeneral(
      organiza: _organizaDe(san),
      san: san.nombre,
      cuota: san.cuota,
      frecuencia: _frecuenciaDe(san),
      enlace: enlace,
    );

/// La fecha en que cobra [m] en [san], si ya la tiene.
DateTime? fechaDeCobroDe(San san, Miembro m) {
  final List<List<Cobro>> cobros = san.cobros;
  final List<DateTime> fechas = san.fechasCobro;
  for (int i = 0; i < cobros.length && i < fechas.length; i++) {
    if (cobros[i].any((Cobro c) => c.miembro == m)) return fechas[i];
  }
  return null;
}

/// Todas las fechas en que cobra [m] en [san], en orden (0.33.0: quien lleva varios turnos cobra en varias).
List<DateTime> fechasDeCobroDe(San san, Miembro m) {
  final List<List<Cobro>> cobros = san.cobros;
  final List<DateTime> fechas = san.fechasCobro;
  return <DateTime>[
    for (int i = 0; i < cobros.length && i < fechas.length; i++)
      if (cobros[i].any((Cobro c) => c.miembro == m)) fechas[i],
  ];
}

/// A2 con los datos de [san] y de [m] (sus números y su fecha tal como quedaron guardados). Sin [m]
/// (no se encontró), habla de un número.
String mensajeInvitacionDeLaPersona(San san, Miembro? m, {required String nombre, required String enlace}) =>
    mensajeInvitacionPersonal(
      nombre: nombre,
      organiza: _organizaDe(san),
      san: san.nombre,
      unidades: m == null ? san.escala : (san.numerosDe(m) == 0 ? san.escala : san.numerosDe(m)),
      escala: san.escala,
      cuota: san.valorNumero,
      frecuencia: _frecuenciaDe(san),
      fechaCobro: m == null ? null : fechaDeCobroDe(san, m),
      fechasCobro: m == null ? const <DateTime>[] : fechasDeCobroDe(san, m),
      porSorteo: san.orden == OrdenSan.sorteo,
      enlace: enlace,
    );

/// A3 con los datos de la división [d].
String mensajeDivisionDe(DivisionReal d, String enlace) => mensajeDivision(
      de: d.deNombre,
      san: d.sanNombre,
      parte: parteDeDivisionTexto(d.numeros, d.numerosQuedan),
      cuotaB: d.cuotaB,
      llegaB: d.llegaB,
      fechaCobro: d.fechaCobro,
      enlace: enlace,
    );

/// Recordarle una cuota a quien no tiene la app (sin enlace: no puede entrar).
String mensajeDeRecordatorio({required String nombre, required int monto, required String san, required String dia}) =>
    'Hola, $nombre. Te recuerdo tu cuota de ${rd(monto)} del san $san (fecha $dia).';

/// A2 para alguien con enlace que se agregó en Armar: con los números y el turno tal como están en [a].
String mensajeInvitacionDeArmado(San san, Armado a, PersonaArmada p, {required String enlace}) {
  int? fecha;
  for (final Puesto x in a.puestos) {
    if (x.personaId == p.id && x.fecha != null) fecha = x.fecha;
  }
  final List<DateTime> todas = <DateTime>[
    for (final int f in a.fechasDe(p.id))
      if (f < a.fechas.length) a.fechas[f],
  ];
  final int unidades = a.numerosDe(p.id);
  return mensajeInvitacionPersonal(
    nombre: p.nombre,
    organiza: _organizaDe(san),
    san: san.nombre,
    unidades: unidades <= 0 ? a.escala : unidades,
    escala: a.escala,
    cuota: san.valorNumero,
    frecuencia: _frecuenciaDe(san),
    fechaCobro: fecha == null || fecha >= a.fechas.length ? null : a.fechas[fecha],
    fechasCobro: todas,
    porSorteo: san.orden == OrdenSan.sorteo,
    enlace: enlace,
  );
}
