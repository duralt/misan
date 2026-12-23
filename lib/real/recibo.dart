import '../datos.dart' show fechaCorta, fechaSinDia, fechaLarga, Moneda, escribirDinero, monedaDe, sanPorId, enMinuscula;
import '../idioma.dart';
import 'pagos_reales.dart';
import 'sanes_reales.dart';

/// El recibo de un pago CONFIRMADO (cuota o comisión), con solo lo que la app ya lee del pago.
class Recibo {
  const Recibo({
    required this.pagoId,
    required this.numero,
    required this.san,
    required this.quienPago,
    required this.quienCobro,
    required this.monto,
    required this.moneda,
    required this.concepto,
    required this.confirmado,
    required this.anotadoPor,
    required this.telefonoDeQuienPago,
    required this.cobraQuienLoAbre,
  });

  final String pagoId;

  /// Los 8 primeros caracteres del id del pago, en mayúsculas.
  final String numero;
  final String san;
  final String quienPago;
  final String quienCobro;
  final int monto;
  /// Nula si el san no está entre los de la persona: el monto va sin símbolo.
  final Moneda? moneda;

  /// «Cuota del jueves 3 de diciembre de 2026» o «Comisión del cobro del …».
  final String concepto;

  /// Nulo en un pago viejo sin esa hora.
  final DateTime? confirmado;

  /// Si lo anotó quien organiza por alguien sin la app: su nombre.
  final String? anotadoPor;

  /// El celular de quien pagó, si quien abre lo puede leer.
  final String? telefonoDeQuienPago;

  /// Quien abre el recibo es quien cobró.
  final bool cobraQuienLoAbre;

  /// «3 dic 2026».
  static String dia(DateTime d) => '${fechaSinDia(d)} ${d.year}';

  /// «3:05 p. m.».
  static String hora(DateTime d) {
    final int h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h12:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? tr('a. m.') : tr('p. m.')}';
  }

  /// «Confirmado el 3 dic 2026 a las 3:05 p. m.» (sin fecha, solo «Confirmado»).
  String get lineaConfirmado => confirmado == null
      ? tr('Confirmado')
      : tr('Confirmado el {dia} a las {hora}', {'dia': dia(confirmado!), 'hora': hora(confirmado!)});

  /// La línea de la hoja: quién lo confirmó, o quién lo anotó.
  String get lineaDeQuien {
    if (anotadoPor != null && anotadoPor!.isNotEmpty) {
      return confirmado == null ? tr('Anotado por {anotadoPor}', {'anotadoPor': anotadoPor}) : tr('Anotado por {anotadoPor} el {dia}', {'anotadoPor': anotadoPor, 'dia': dia(confirmado!)});
    }
    return confirmado == null ? tr('Confirmado') : tr('{lineaConfirmado} por {quienCobro}', {'lineaConfirmado': lineaConfirmado, 'quienCobro': quienCobro});
  }

  String get linea => tr('{quienPago} le pagó {escribirDinero} a {quienCobro}', {'quienPago': quienPago, 'escribirDinero': escribirDinero(monto, moneda), 'quienCobro': quienCobro});

  /// El texto que se manda: una línea por dato.
  String get texto => tr('Recibo MiSan N.º {numero}\n'
      'San: {san}\n'
      '{linea}\n'
      '{concepto}\n'
      '{lineaConfirmado}', {'numero': numero, 'san': san, 'linea': linea, 'concepto': concepto, 'lineaConfirmado': lineaConfirmado});
}

/// El recibo del pago [pagoId], o nulo si no es un pago confirmado (cuota o comisión) o quien mira no es
/// parte del pago ni organiza ese san.
Recibo? reciboDe(String pagoId) {
  final LibroReal l = sanesReales.libro;
  PagoReal? p;
  for (final PagoReal x in l.pagos) {
    if (x.id == pagoId) p = x;
  }
  if (p == null || p.estado != 'confirmado') return null;
  // 0.40.0: lo de antes de MiSan no se pagó por la app: no hay recibo.
  if (p.antesDeMisan) return null;
  if (p.tipo != 'cuota' && p.tipo != 'ganancia') return null;
  final Set<String> mias = l.misFilas;
  final String? sanId = l.sanDeFecha(p.fechaId);
  final bool organizo = sanId != null && l.filaOrganiza(sanId) != null && mias.contains(l.filaOrganiza(sanId));
  if (!mias.contains(p.de) && !mias.contains(p.para) && !organizo) return null;
  final DateTime? d = l.diaDeFecha(p.fechaId);
  String largo(DateTime x) {
    final String s = fechaLarga(x);
    // En inglés los días y los meses van con mayúscula.
    return tr('{fecha} de {year}', {'fecha': idiomaEnUso.value == Idioma.en ? s : enMinuscula(s), 'year': x.year});
  }

  final String concepto = p.tipo == 'ganancia'
      ? (d == null ? tr('Comisión del cobro') : tr('Comisión del cobro del {largo}', {'largo': largo(d)}))
      : (d == null ? tr('Cuota') : tr('Cuota del {largo}', {'largo': largo(d)}));
  final String? anoto = l.nombreDeQuienAnoto(p);
  final String tel = sanesReales.telefonoDeFila(p.de);
  return Recibo(
    pagoId: p.id,
    numero: (p.id.length < 8 ? p.id : p.id.substring(0, 8)).toUpperCase(),
    san: sanId == null ? '' : (sanPorId(sanId)?.nombre ?? ''),
    quienPago: l.nombreDe(p.de),
    quienCobro: l.nombreDe(p.para),
    monto: p.monto,
    moneda: monedaDe(sanId),
    concepto: concepto,
    confirmado: p.revisado,
    anotadoPor: anoto == null || anoto.isEmpty ? null : anoto,
    telefonoDeQuienPago: tel.isEmpty ? null : tel,
    cobraQuienLoAbre: mias.contains(p.para),
  );
}
