import '../datos.dart';
import '../idioma.dart';
import '../servidor/modo.dart' show misanApp;
import 'divisiones_reales.dart' show DivisionReal;

// Todo lo que sale de la app hacia WhatsApp o el portapapeles con un enlace de MiSan se escribe aquí.
// Regla: primero el motivo (quién, qué, qué hacer) y al final el enlace; nunca un enlace solo.
// Son funciones puras, cada una con su prueba; las pantallas no arman estos textos por su cuenta
// (lo vigila una prueba).

const String _baseDeLaApp = '$misanApp/#';

/// Un enlace a una pantalla de la app, por ejemplo `enlaceDeLaApp('pagos')`.
String enlaceDeLaApp(String ruta) => '$_baseDeLaApp/${ruta.replaceFirst(RegExp(r'^/'), '')}';

/// A1. Lo que manda quien organiza con el enlace general del san. [cuota] es lo que se paga cada vez (en «por
/// números», el valor de un número) y [cada] «cada quincena (12 y 27)». Por números: [cobra] es lo que cobra un número
/// (nulo si no se sabe), [topeUnidades] lo más que puede llevar una persona (nulo sin tope; con [escala] 2 va en
/// medios) y [eligen], si cada quien dice cuántos lleva. En «igual», [personas] (nulo si no se sabe).
String mensajeEnlaceGeneral({
  required String organiza,
  required String san,
  required int cuota,
  required String cada,
  required String enlace,
  bool porNumeros = false,
  int? cobra,
  int? topeUnidades,
  int escala = 1,
  bool eligen = false,
  int? personas,
  required Moneda moneda,
}) {
  final String detalle;
  if (porNumeros) {
    String llevar = '';
    if (eligen && topeUnidades != null) {
      if (escala == 2) {
        llevar = topeUnidades <= 1
            ? tr(', medio número por persona')
            : tr(', y puedes llevar desde medio número hasta {cantidadSola}', {'cantidadSola': cantidadSola(topeUnidades, escala)});
      } else {
        llevar = topeUnidades <= 1 ? tr(', un número por persona') : tr(', y puedes llevar hasta {topeUnidades} números', {'topeUnidades': topeUnidades});
      }
    }
    detalle = tr('Es de {dinero} por número, {cada}{llevar}. {v1}', {'dinero': moneda.escribe(cuota), 'cada': cada, 'llevar': llevar, 'v1': cobra == null ? '' : tr('Cada número cobra {dinero} una vez. ', {'dinero': moneda.escribe(cobra)})});
  } else {
    detalle = personas == null
        ? tr('Es de {dinero} {cada}. ', {'dinero': moneda.escribe(cuota), 'cada': cada})
        : tr('Es de {dinero} {cada} entre {personas} personas: cada quien cobra {dinero2} una vez. ', {'dinero': moneda.escribe(cuota), 'cada': cada, 'personas': personas, 'dinero2': moneda.escribe(cuota * personas)});
  }
  return tr('{organiza} te invita a su san “{san}” en MiSan. {detalle}Entra aquí para ver los detalles y aceptar: {enlace}', {'organiza': organiza, 'san': san, 'detalle': detalle, 'enlace': enlace});
}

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
  required Moneda moneda,

  /// 0.33.0: todas sus fechas, si cobra en más de una («Cobras el 17 dic y el 17 mar.»).
  List<DateTime> fechasCobro = const <DateTime>[],

  /// 0.33.1: lo que cobra en cada turno y «cada mes (el día 17)». Con los dos y una fecha, el mensaje dice cuánto
  /// paga y cuánto cobra (y cuántas veces, si son varias).
  int? cobroPorTurno,
  String? cadaTexto,
}) {
  final List<DateTime> fechasSuyas = fechasCobro.length > 1 ? fechasCobro : <DateTime>[if (fechaCobro != null) fechaCobro];
  if (cobroPorTurno != null && cadaTexto != null && fechasSuyas.isNotEmpty) {
    final int pagas = (cuota * unidades / escala).round();
    final bool sinNombre0 = nombre.trim().isEmpty || RegExp(r'^Invitación \d+$').hasMatch(nombre.trim());
    final String dias = <String>[for (final DateTime d in fechasSuyas) tr('el {fechaLarga}', {'fechaLarga': fechaLarga(d).toLowerCase()})]
        .reduce((String a, String b) => tr('{a} y {b}', {'a': a, 'b': b}));
    final String cobras = fechasSuyas.length > 1
        ? tr('Cobras {fechasSuyas} veces, {dinero} cada vez: {dias}.', {'fechasSuyas': fechasSuyas.length, 'dinero': moneda.escribe(cobroPorTurno), 'dias': dias})
        : tr('Cobras {dinero} {dias}.', {'dinero': moneda.escribe(cobroPorTurno), 'dias': dias});
    return tr('{v1}, {organiza} te invita a su san “{san}” en MiSan: '
        'llevas {cantidadTexto} y pagas {dinero} {cadaTexto}. {cobras} '
        'Entra aquí para ver los detalles y aceptar o no: {enlace}', {'v1': sinNombre0 ? tr('Hola') : tr('Hola {nombre}', {'nombre': nombre}), 'organiza': organiza, 'san': san, 'cantidadTexto': cantidadTexto(unidades, escala), 'dinero': moneda.escribe(pagas), 'cadaTexto': cadaTexto, 'cobras': cobras, 'enlace': enlace});
  }
  final String turno = fechasCobro.length > 1
      ? tr('Cobras {frasePuestos}. ', {'frasePuestos': frasePuestos(fechasCobro)})
      : fechaCobro != null
          ? tr('Cobras el {fechaLarga}. ', {'fechaLarga': fechaLarga(fechaCobro).toLowerCase()})
          : (porSorteo ? tr('El turno sale por sorteo. ') : '');
  final int total = (cuota * unidades / escala).round();
  // Sin nombre, o con «Invitación 2» (lo que pone el servidor), no se saluda por nombre.
  final bool sinNombre = nombre.trim().isEmpty || RegExp(r'^Invitación \d+$').hasMatch(nombre.trim());
  return tr('{v1}, {organiza} te invita a su san “{san}” en MiSan: '
      '{cantidadTexto}, {dinero} {frecuencia}. '
      '{turno}Entra aquí para ver los detalles y aceptar o no: {enlace}', {'v1': sinNombre ? tr('Hola') : tr('Hola {nombre}', {'nombre': nombre}), 'organiza': organiza, 'san': san, 'cantidadTexto': cantidadTexto(unidades, escala), 'dinero': moneda.escribe(total), 'frecuencia': frecuencia, 'turno': turno, 'enlace': enlace});
}

/// Lo que lleva quien recibe la división: «medio número», «1 número» o «2 de sus 5 números» (en un san por números).
String parteDeDivisionTexto(double numeros, double numerosQuedan) {
  if (numeros < 1) return tr('medio número');
  String entero(double x) => x == x.roundToDouble() ? '${x.round()}' : '$x';
  // Sin lo que le queda a quien divide, «1 de sus 1 números» sonaba a que se quedaba sin nada.
  if (numerosQuedan <= 0) return numeros == 1 ? tr('1 número') : tr('{entero} números', {'entero': entero(numeros)});
  return tr('{entero} de sus {entero2} números', {'entero': entero(numeros), 'entero2': entero(numeros + numerosQuedan)});
}

/// «medio número», «1 número», «2 números».
String numerosTexto(double x) {
  if (x < 1) return tr('medio número');
  final String n = x == x.roundToDouble() ? '${x.round()}' : '$x';
  return x == 1 ? tr('1 número') : tr('{n} números', {'n': n});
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
  required Moneda moneda,
}) =>
    tr('{de} quiere dividir su número del san “{san}” contigo en MiSan: tú llevarías {parte}'
    '{v1}'
    '{v2}. '
    'Entra aquí para aceptar o decir que no: {enlace}', {'de': de, 'san': san, 'parte': parte, 'v1': cuotaB == null ? '' : tr(', pagarías {dinero} cada fecha', {'dinero': moneda.escribe(cuotaB)}), 'v2': cuotaB == null || llegaB == null ? '' : tr(' y recibirías {dinero}{v1}', {'dinero': moneda.escribe(llegaB), 'v1': fechaCobro == null ? '' : tr(' el {fechaLarga}', {'fechaLarga': fechaLarga(fechaCobro).toLowerCase()})}), 'enlace': enlace});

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
  required Moneda moneda,
}) =>
    cuotas > 1
        ? tr('Hola {nombre}, te recuerdo tus {cuotas} cuotas del san “{san}”: {dinero}. '
            'Puedes pagarlas aquí: {enlace}', {'nombre': nombre, 'cuotas': cuotas, 'san': san, 'dinero': moneda.escribe(total ?? monto), 'enlace': enlace})
        : tr('Hola {nombre}, te recuerdo tu cuota de {dinero} del san “{san}” ({fecha}). '
            'Puedes pagarla aquí: {enlace}', {'nombre': nombre, 'dinero': moneda.escribe(monto), 'san': san, 'fecha': fecha, 'enlace': enlace});

/// A5. «Avisarle por WhatsApp» de la forma de cobro: el aviso de siempre y el enlace a sus sanes.
String mensajeFormaDeCobro({required String aviso, required String enlace}) => tr('{aviso} Entra aquí: {enlace}', {'aviso': aviso, 'enlace': enlace});

// ---------- Armados con los datos de un san ----------

/// La frecuencia que se dice en los mensajes: «cada semana», «el 15 y el 30»…
String _frecuenciaDe(San san) => san.aMedida
    ? textoFechasAMedida(san.fechasCobro.length)
    : (san.calendario == null ? tr(san.frecuencia) : frecuenciaTextoDeFechas(san.calendario!, san.fechasCobro));

/// Lo que va tras «pagas RD$5,000»: «cada mes (el día 17)» o, a la medida, «en cada una de las 10 fechas (la
/// primera, el 17 de diciembre)».
String _cadaDe(San san) => san.aMedida ? cadaFechaAMedida(san.fechasCobro) : cadaDeFrecuencia(_frecuenciaDe(san));

/// Quién organiza, como se nombra en los mensajes.
String _organizaDe(San san) => san.quienOrganiza?.corto ?? tr('Quien organiza');

/// A1 con los datos de [san].
String mensajeEnlaceDelSan(San san, String enlace) {
  // Las fechas salen del cupo, como en la invitación: con el san armándose, `nFechas` solo cuenta a quienes ya entraron.
  final int fechas = san.numeros > 0 && san.numerosPorFecha > 0 && san.numeros % san.numerosPorFecha == 0
      ? san.numeros ~/ san.numerosPorFecha
      : 0;
  final List<DateTime> aMedida = san.aMedida ? san.fechasFijas ?? const <DateTime>[] : const <DateTime>[];
  return mensajeEnlaceGeneral(
    organiza: _organizaDe(san),
    san: san.nombre,
    cuota: san.porNumeros ? san.valorNumero : san.cuota,
    cada: aMedida.isEmpty ? _cadaDe(san) : cadaFechaAMedida(aMedida),
    porNumeros: san.porNumeros,
    cobra: fechas == 0 ? null : san.valorNumero * fechas,
    // Sin tope puesto, el modelo trae el cupo entero.
    topeUnidades: san.topeNumeros >= san.numeros ? null : san.topeNumeros,
    escala: san.escala,
    // El servidor no guarda quién reparte: en un san leído de él (trae quién organiza), quien entra con el enlace
    // general siempre dice cuántos lleva.
    eligen: san.asignaNumeros == AsignaNumeros.cadaQuien || san.quienOrganiza != null,
    personas: san.porNumeros || san.numeros <= 0 ? null : san.numeros ~/ san.escala,
    enlace: enlace,
    moneda: san.moneda,
  );
}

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

/// «mensual (el día 17)» → «cada mes (el día 17)»; lo que no se reconoce queda igual.
String cadaDeFrecuencia(String f) {
  final String mensual = tr('mensual'), quincenal = tr('quincenal'), semanal = tr('semanal');
  if (f.startsWith(mensual)) return '${tr('cada mes')}${f.substring(mensual.length)}';
  if (f.startsWith(quincenal)) return '${tr('cada quincena')}${f.substring(quincenal.length)}';
  if (f.startsWith(semanal)) return '${tr('cada semana')}${f.substring(semanal.length)}';
  return f;
}

/// Lo que cobra [m] en cada una de sus fechas, si en todas es lo mismo; nulo si no cobra o si cambia.
int? cobroPorTurnoDe(San san, Miembro m) {
  final Set<int> montos = <int>{};
  for (final List<Cobro> f in san.cobros) {
    final int u = f.where((Cobro c) => c.miembro == m).fold(0, (int a, Cobro c) => a + c.numeros);
    if (u > 0) montos.add(san.cobroDeUnidades(u));
  }
  return montos.length == 1 ? montos.first : null;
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
      cobroPorTurno: m == null ? null : cobroPorTurnoDe(san, m),
      cadaTexto: _cadaDe(san),
      porSorteo: san.orden == OrdenSan.sorteo,
      enlace: enlace,
      moneda: san.moneda,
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
      moneda: d.moneda,
    );

/// Recordarle una cuota a quien no tiene la app (sin enlace: no puede entrar).
String mensajeDeRecordatorio(
        {required String nombre,
        required int monto,
        required String san,
        required String dia,
        required Moneda moneda}) =>
    tr('Hola, {nombre}. Te recuerdo tu cuota de {dinero} del san {san} (fecha {dia}).', {'nombre': nombre, 'dinero': moneda.escribe(monto), 'san': san, 'dia': dia});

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
  final Set<int> montos = <int>{
    for (final Puesto x in a.puestos)
      if (x.personaId == p.id && x.fecha != null) a.montoDe(x.numeros),
  };
  final int? cobroDeArmado = montos.length == 1 ? montos.first : null;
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
    cobroPorTurno: cobroDeArmado,
    cadaTexto: _cadaDe(san),
    porSorteo: san.orden == OrdenSan.sorteo,
    enlace: enlace,
    moneda: san.moneda,
  );
}

// 0.35.0: conectar el WhatsApp de la persona para los avisos automáticos.
/// Lo que la persona manda a MiSan para conectar su WhatsApp.
String mensajeDeConexionWa(String codigo) =>
    'Quiero recibir los avisos de MiSan. Mi código es $codigo'; // idiomas: no (lo lee el robot de WhatsApp)

/// El enlace de WhatsApp que abre el chat con MiSan y el mensaje listo.
String urlDeConexionWa(String numero, String codigo) =>
    'https://wa.me/$numero?text=${Uri.encodeComponent(mensajeDeConexionWa(codigo))}';
