import 'datos.dart';
import 'idioma.dart';

/// Lo que se escribe en la calculadora del san (no se guarda ni se manda a ningún lado).
class DatosCalculadora {
  const DatosCalculadora({
    required this.numeros,
    required this.cuota,
    required this.frecuencia,
    required this.primerCobro,
    required this.comision,
    this.moneda = Moneda.dop,
  });

  /// Cuántos números (y cuántas fechas) tiene el san.
  final int numeros;

  /// Por número en cada fecha, en [moneda].
  final int cuota;
  final Frecuencia frecuencia;
  final DateTime primerCobro;

  /// De 0 a 10 por ciento de cada entrega.
  final int comision;

  /// La de los dos enlaces de fuera (la portada) es pesos.
  final Moneda moneda;
}

const int numerosMinimos = 2;
const int numerosMaximos = 100;

/// Por qué no se puede calcular (nulo si se puede).
String? errorDeCalculadora(int? numeros, int? cuota, {required Moneda moneda}) {
  if (numeros == null || numeros < numerosMinimos || numeros > numerosMaximos) {
    return tr('Pon entre {numerosMinimos} y {numerosMaximos} números.', {'numerosMinimos': numerosMinimos, 'numerosMaximos': numerosMaximos});
  }
  if (cuota == null || cuota <= 0) return tr('Pon la cuota por número, en {palabra}.', {'palabra': moneda.palabra});
  return null;
}

/// El calendario que sale de la fecha del primer cobro: semanal el mismo día de la semana, mensual el
/// mismo día del mes y quincenal ese día y el de 15 días después (o antes).
Calendario calendarioDeCalculadora(Frecuencia f, DateTime primero) {
  switch (f) {
    case Frecuencia.semanal:
      return Calendario(f, <int>[primero.weekday]);
    case Frecuencia.mensual:
      return Calendario(f, <int>[primero.day]);
    case Frecuencia.quincenal:
      final int d = primero.day > 30 ? 30 : primero.day;
      return Calendario(f, d <= 15 ? <int>[d, d + 15] : <int>[d - 15, d]);
  }
}

/// Todo lo que enseña la calculadora, sacado de las MISMAS cuentas que usa un san de verdad
/// ([SanNuevo] y [fechasDePago]): aquí no hay fórmulas propias.
class ResultadoCalculadora {
  ResultadoCalculadora(DatosCalculadora d)
      : san = SanNuevo(
          nombre: tr('Calculadora'),
          cuota: d.cuota,
          participantes: d.numeros,
          calendario: calendarioDeCalculadora(d.frecuencia, d.primerCobro),
          primerPago: d.primerCobro,
          organiza: yo,
          gananciaPct: d.comision,
          moneda: d.moneda,
        );

  final SanNuevo san;

  /// «En cada fecha se recoge».
  int get seRecoge => san.entregaDeFecha;

  /// «Quien cobra recibe»: lo que se recoge menos su propia cuota.
  int get cobraRecibe => san.cobroDeU(1) - san.cuotaDeU(1);

  /// «Tu turno»: lo que se recoge en la fecha en que cobra un número.
  int get turno => san.cobroDeU(1);

  /// «Menos tu cuota de esa fecha».
  int get cuotaDeEsaFecha => san.cuotaDeU(1);

  /// «Te llegan»: el turno menos tu cuota y, si hay, menos la comisión.
  int get teLlegan => hayComision ? seQueda : cobraRecibe;

  bool get hayComision => san.gananciaPct > 0;

  /// La comisión de una fecha y la de todo el san (quien organiza no se la cobra a sí mismo).
  int get comisionPorFecha => san.gananciaDe(san.entregaDeFecha);
  int get comisionTotal => comisionPorFecha * (san.participantes - 1);

  /// «Quien cobra se queda con».
  int get seQueda => san.netoDeU(1);

  /// «Cada persona aporta en total».
  int get aporteTotal => san.cobroPorNumero;

  List<DateTime> get fechas => fechasDePago(san.calendario, san.primerPago, san.participantes);
}

/// «vie 18 dic 2026».
String fechaConAnio(DateTime d) => '${fechaCorta(d)} ${d.year}';
