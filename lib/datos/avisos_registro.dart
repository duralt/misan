import '../datos.dart';
import '../idioma.dart';
import '../paises.dart';

enum TipoAviso { captura, confirmado, recordatorio, cambio, turno, invitacion, cancelado }

enum GrupoAviso { hoy, semana, antes }

/// Un aviso de la bandeja. [ruta] es lo relacionado que se abre al tocarlo.
class Aviso {
  const Aviso({
    required this.id,
    required this.tipo,
    required this.grupo,
    required this.texto,
    required this.hora,
    required this.cuando,
    required this.ruta,
    this.alguienRecibio = false,
  });

  /// «{X} recibió RD$…»: otra persona ya cobró (lleva el ícono de la cuenta).
  final bool alguienRecibio;

  final String id;
  final TipoAviso tipo;
  final GrupoAviso grupo;
  final String texto;

  /// Hora si es de hoy; si no, el día («ayer», «mar 1 dic»).
  final String hora;

  /// Fecha y hora reales: con ella se ordena cada grupo, de lo más reciente a lo más viejo.
  final DateTime cuando;
  final String ruta;
}

/// Una cuota de una persona en el historial de un san.
class CuotaHistorial {
  const CuotaHistorial({
    required this.fecha,
    required this.estado,
    this.conAtraso = false,
    this.confirmo,
    this.confirmadoEn,
    this.conCaptura = false,
    this.deRevision = false,
  });

  /// Se confirmó en «Confirmar pagos»: el historial dice «Pago confirmado».
  final bool deRevision;

  /// «30 sep».
  final String fecha;
  final EstadoCuota estado;

  /// Se confirmó tarde o está atrasada.
  final bool conAtraso;

  /// Quien confirmó («Ana Lucía F.» o «tú»); nulo si no se ha confirmado.
  final String? confirmo;

  /// «26 sep 9:40 a. m.».
  final String? confirmadoEn;
  final bool conCaptura;

  bool get confirmada =>
      estado == EstadoCuota.confirmado || estado == EstadoCuota.propia;
}

/// Lo que la persona va escribiendo en el registro (solo en memoria).
/// «+1 (809) •••-0123», «+34 ••• •• 56 78»: el número nacional tapado y el país a la vista.
String enmascararTelefono(String t) => celularEnmascarado(t);

/// Los pasos del registro. Cada camino (correo, Google, Apple) toma los que le tocan.
enum PasoDeRegistro { entrada, correo, celular, datos, cuenta, terminos, pin }

class DatosRegistro {
  String nombre = '';
  TipoDocumento tipoDocumento = TipoDocumento.cedula;

  /// Solo dígitos si es cédula; letras y números en mayúsculas si es pasaporte.
  String documento = '';
  String? paisPasaporte;
  String correo = '';

  /// «SMS» o «WhatsApp»: por dónde se confirma el celular (WhatsApp por defecto).
  String canalCodigo = 'WhatsApp';

  /// Cómo entró: «Google», «Apple», «Correo» o vacío si todavía no eligió.
  String via = '';

  /// El correo con el que entró (el de Google o Apple, o el que escribió).
  String correoEntrada = '';

  /// Con Google o Apple no hay paso de correo.
  bool get conCorreo => via != 'Google' && via != 'Apple';

  /// Los pasos de este camino, en orden: la única lista de la que sale «Paso n de m».
  List<PasoDeRegistro> get pasos => <PasoDeRegistro>[
        PasoDeRegistro.entrada,
        if (conCorreo) PasoDeRegistro.correo,
        PasoDeRegistro.celular,
        PasoDeRegistro.datos,
        PasoDeRegistro.cuenta,
        PasoDeRegistro.terminos,
        PasoDeRegistro.pin,
      ];

  int get totalPasos => pasos.length;

  /// El número (desde 1) de [paso] en este camino.
  int numeroDe(PasoDeRegistro paso) => pasos.indexOf(paso) + 1;

  /// El número que se confirma en el celular y todavía no se guardó: solo pasa a ser el de la
  /// persona cuando el código es correcto. Si sale sin confirmar, se borra.
  String? telefonoEnEspera;

  /// Lo que pidió en una invitación antes de tener cuenta: se envía al terminar el registro.
  PedidoPropio? pedidoPendiente;

  /// «y•••@gmail.com».
  String get correoEnmascarado {
    final int i = correoEntrada.indexOf('@');
    if (i < 1) return correoEntrada;
    return '${correoEntrada.substring(0, 1)}•••${correoEntrada.substring(i)}';
  }

  /// Empieza un registro nuevo (el san de la invitación se conserva).
  void reiniciar() {
    nombre = '';
    correo = '';
    via = '';
    correoEntrada = '';
    canalCodigo = 'WhatsApp';
    telefonoEnEspera = null;
  }

  /// Si viene de un enlace de invitación, el san al que va a entrar al terminar.
  SanNuevo? entrandoA;
}

// ---------- 0.9: plantillas y «¿Vas en el próximo?» ----------

/// El calendario de siempre de una frecuencia, para sanes que no lo traen.
Calendario calendarioDeFrecuencia(String frecuencia) {
  switch (frecuencia) {
    case 'quincenal':
      return const Calendario(Frecuencia.quincenal, <int>[15, 30]);
    case 'semanal':
      return const Calendario(Frecuencia.semanal, <int>[6]);
    default:
      return const Calendario(Frecuencia.mensual, <int>[27]);
  }
}

/// La última fecha del san (la de la última entrega).
DateTime ultimaFechaDe(San s) {
  final List<DateTime>? fijas = s.fechasFijas;
  if (fijas != null && fijas.isNotEmpty) return fijas.last;
  if (s.calendario != null && s.primerPago != null && s.nFechas > 0) {
    return fechasDePago(s.calendario!, s.primerPago!, s.nFechas).last;
  }
  if (s.turnos.isNotEmpty) return fechaDe(s.turnos.last.fecha);
  return hoy;
}

/// La siguiente fecha de la misma regla después de [ultima].
DateTime fechaSiguiente(Calendario c, DateTime ultima) =>
    fechasDePago(c, ultima.add(const Duration(days: 1)), 1).first;

/// Una persona de una plantilla: su teléfono, sus números y cómo cobra.
class IntegrantePlantilla {
  const IntegrantePlantilla(this.miembro, this.telefono, this.numeros, this.recibeVia);

  final Miembro miembro;
  final String telefono;
  final int numeros;
  final PagoVia? recibeVia;
}

/// Un san guardado para armar otro igual: reglas e integrantes.
class PlantillaSan {
  const PlantillaSan({
    required this.nombre,
    required this.modalidad,
    required this.valor,
    required this.calendario,
    required this.fechas,
    required this.porFecha,
    required this.tope,
    required this.asigna,
    required this.orden,
    required this.pagoVia,
    required this.integrantes,
    required this.ultimaFecha,
    required this.moneda,
    this.escala = 1,
    this.gananciaPct = 0,
  });

  /// Porcentaje de ganancia de quien organiza: se copia al preparar el próximo san.
  final int gananciaPct;

  /// 2 si el san del que sale admite medio número (porFecha, tope y números van en mitades).
  final int escala;

  final String nombre;
  final ModalidadSan modalidad;

  /// El próximo san hereda la moneda.
  final Moneda moneda;

  /// Un importe de este san, con su moneda.
  String dinero(int n) => moneda.escribe(n);

  /// Valor del número (por números) o cuota (igual).
  final int valor;
  final Calendario calendario;
  final int fechas;
  final int porFecha;
  final int tope;
  final AsignaNumeros asigna;
  final OrdenSan orden;
  final PagoVia pagoVia;
  final List<IntegrantePlantilla> integrantes;

  /// La última fecha del san de origen.
  final DateTime ultimaFecha;

  bool get porNumeros => modalidad == ModalidadSan.porNumeros;
  int get cupo => fechas * porFecha;
  int get totalNumeros => integrantes.fold(0, (int a, IntegrantePlantilla i) => a + i.numeros);

  /// «mensual, el día 27», «quincenal, los 15 y 30», «semanal, los sábados».
  String get cuando {
    switch (calendario.frecuencia) {
      case Frecuencia.quincenal:
        return tr('quincenal, los {descripcion}', {'descripcion': calendario.descripcion});
      case Frecuencia.semanal:
        return tr('semanal, {descripcion}', {'descripcion': calendario.descripcion});
      case Frecuencia.mensual:
        return tr('mensual, {descripcion}', {'descripcion': calendario.descripcion});
    }
  }

  /// «28 personas · 100 números · mensual, el día 27 · RD$1,000 el número».
  String get detalle => porNumeros
      ? tr('{contar} · {cantidadSola} números · {cuando} · {dinero} el número', {'contar': contar(integrantes.length, tr('persona'), tr('personas')), 'cantidadSola': cantidadSola(totalNumeros, escala), 'cuando': cuando, 'dinero': dinero(valor)})
      : tr('{contar} · {cuando} · {dinero} la cuota', {'contar': contar(integrantes.length, tr('persona'), tr('personas')), 'cuando': cuando, 'dinero': dinero(valor)});

  /// «San de Contabilidad · 28 personas · 100 números · mensual, el día 27 · RD$1,000 el número».
  String get resumen => '$nombre · $detalle';
}

/// La plantilla de [san]: sus reglas y su gente, con teléfonos.
PlantillaSan plantillaDe(San san) => PlantillaSan(
      nombre: san.nombre,
      modalidad: san.modalidad,
      valor: san.valorNumero,
      calendario: san.calendario ?? calendarioDeFrecuencia(san.frecuencia),
      fechas: san.porNumeros ? san.nFechas : san.numeros,
      porFecha: san.numerosPorFecha,
      tope: san.topeNumeros,
      escala: san.escala,
      asigna: san.asignaNumeros,
      orden: san.orden,
      pagoVia: san.pagoVia,
      gananciaPct: san.gananciaPct,
      integrantes: <IntegrantePlantilla>[
        for (final Participacion p in san.participaciones)
          IntegrantePlantilla(p.miembro, p.miembro.telefono, p.numeros, p.recibeVia),
      ],
      ultimaFecha: ultimaFechaDe(san),
      moneda: san.moneda,
    );

enum TipoRespuesta { sinResponder, si, otraCantidad, no }

/// Lo que contestó una persona a «¿Vas en el próximo?».
class RespuestaRenovacion {
  const RespuestaRenovacion._(this.tipo, this.numeros);
  const RespuestaRenovacion.otraCantidad(int n) : this._(TipoRespuesta.otraCantidad, n);

  static const RespuestaRenovacion sinResponder =
      RespuestaRenovacion._(TipoRespuesta.sinResponder, 0);
  static const RespuestaRenovacion si = RespuestaRenovacion._(TipoRespuesta.si, 0);
  static const RespuestaRenovacion no = RespuestaRenovacion._(TipoRespuesta.no, 0);

  final TipoRespuesta tipo;

  /// Solo en «otra cantidad»: los números que pidió.
  final int numeros;
}

/// Cuántos contestaron cada cosa: (sí, otra cantidad, no, sin responder).
(int, int, int, int) contarRespuestas(List<RespuestaRenovacion> r) {
  int a = 0, b = 0, c = 0, d = 0;
  for (final RespuestaRenovacion x in r) {
    switch (x.tipo) {
      case TipoRespuesta.si:
        a++;
        break;
      case TipoRespuesta.otraCantidad:
        b++;
        break;
      case TipoRespuesta.no:
        c++;
        break;
      case TipoRespuesta.sinResponder:
        d++;
        break;
    }
  }
  return (a, b, c, d);
}
