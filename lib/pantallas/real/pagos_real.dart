import 'dart:typed_data';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../datos.dart';
import '../../idioma.dart';
import '../../real/pagos_reales.dart';
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/barra.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/grupo.dart';
import '../../widgets/iconos.dart';
import '../../widgets/iniciales.dart';
import '../../widgets/piezas_telefono.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import '../../widgets/ronda.dart' show indiceDeLaProxima;
import '../cuenta.dart';
import '../detalle_cobro.dart' show ArgsDetalleCobro, mostrarDetalleCobro;
import 'salida_real.dart' show CuentaParaDevolver, filasDeSalidasReal;
import 'comprobante_real.dart';
import 'recibo_real.dart';
import '../../real/recibo.dart' show reciboDe;
import '../../widgets/franja_fallo.dart' show claveNavegador;
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/abrir_una_vez.dart';
import '../../paises.dart' show urlWhatsApp;
import '../../real/mensajes.dart';

/// Qué cuota se paga: el san y la fecha (por su id en el servidor).
class ArgumentosPagarReal {
  const ArgumentosPagarReal(this.sanId, this.fechaId);

  final String sanId;
  final String fechaId;
}

/// «Confirmado por Ana R. · 6 dic» (sin fecha si la lectura no la trae).
String textoConfirmadoPor(String nombre, DateTime? cuando) =>
    tr('Confirmado por {nombre}{v1}', {'nombre': nombre, 'v1': cuando == null ? '' : ' · ${fechaSinDia(cuando)}'});

/// «Ana R. dice que no le llegó: revisa y vuelve a enviarlo».
String textoNoLlego(String nombre) => tr('{nombre} dice que no le llegó: revisa y vuelve a enviarlo', {'nombre': nombre});

/// F47 (0.41.0): una sola regla para las fechas de Pagos: sin año, salvo que la fecha quede a más de diez meses de hoy
/// (entonces «viernes 7 ene 2028»).
bool _lejos(DateTime d) => DateTime(d.year, d.month, d.day).difference(hoy).inDays.abs() > 300;

String _fecha(DateTime d) => _lejos(d) ? '${fechaCorta(d)} ${d.year}' : fechaCorta(d);

/// «24 dic» (o «7 ene 2028» si queda lejos): la fecha corta de la tabla de Pagos, con la regla de año de [_fecha].
String fechaSinDiaDePago(DateTime d) => _lejos(d) ? '${fechaSinDia(d)} ${d.year}' : fechaSinDia(d);

/// El título de una fila de Pagos: «Jueves 24 dic» (con la regla de año de [_fecha]).
String fechaDePago(DateTime d) {
  final String t = _fecha(d);
  return '${t[0].toUpperCase()}${t.substring(1)}';
}

/// «jueves 17 dic»: el día de la semana entero y la fecha corta (ficha «Te toca», Pagos y «Pagar mi cuota»).
String diaYFecha(DateTime d) => '${nombreDiaSemana(d.weekday)} ${fechaSinDia(d)}';

/// F72 (0.41.0): el botón de pagar una cuota dice de qué fecha es: «Pagar la del 24 dic».
String textoPagarLaDe(DateTime d) => tr('Pagar la del {fechaSinDia}', {'fechaSinDia': fechaSinDia(d)});

/// F17 (0.41.0): la última fecha (n, desde 1) que ya se había entregado fuera de MiSan cuando se pasó el san
/// (`migrado_hasta`); 0 si el san no se pasó a MiSan. El servidor marca entregadas justo las fechas 1…migrado_hasta.
int migradoHastaReal(String sanId) {
  final San? s = sanPorId(sanId);
  if (s == null || s.migracion != 'hecha') return 0;
  // El dato del servidor manda; la racha de entregadas es solo el respaldo si no llegó.
  final int? dicho = s.migradoHasta;
  if (dicho != null) return dicho < 0 ? 0 : dicho;
  final List<bool> e = s.entregadas ?? const <bool>[];
  int n = 0;
  while (n < e.length && e[n]) {
    n++;
  }
  return n;
}

/// F17: la cuota [c] es de una fecha anterior o igual a `migrado_hasta`: la deuda viene de antes de MiSan.
bool esDeudaDeAntes(CuotaReal c) {
  final int hasta = migradoHastaReal(c.sanId);
  return hasta > 0 && c.n >= 1 && c.n <= hasta;
}

/// F17: «De antes de MiSan · la anotó Ana M. al pasar el san» (sin contar días); «la anotaste» si organizo yo.
String textoDeudaDeAntes(String sanId) {
  final San? s = sanPorId(sanId);
  if (s != null && puedeOrganizar(s)) return tr('De antes de MiSan · la anotaste al pasar el san');
  final String quien = s?.quienOrganiza?.corto ?? '';
  return tr('De antes de MiSan · la anotó {v1} al pasar el san', {'v1': quien.isEmpty ? tr('quien organiza') : quien});
}

/// Cuánto lleva de atraso una cuota mía o, si es de antes de MiSan, de dónde viene (F17: sin contador de días).
String textoAtrasoDe(CuotaReal c, DateTime h) => esDeudaDeAntes(c) ? textoDeudaDeAntes(c.sanId) : textoAtraso(c.fecha, h);

bool _anda(String sanId) => sanesReales.estadoDe[sanId] == 'activo';

/// Mis cuotas «para ahora» (las de los sanes que andan). Teléfono y computadora.
List<CuotaReal> cuotasParaAhoraReal() => sanesReales.libro.misCuotasParaAhora(_anda, hoy).ahora;

/// «Más adelante», en orden de fecha: las cuotas que todavía no toca pagar y, entre ellas, las fechas en que cobro
/// ([cobro] verdadero: ahí no pago). Teléfono y computadora.
List<({CuotaReal cuota, bool cobro})> masAdelanteReal() {
  final DateTime h = hoy;
  final LibroReal l = sanesReales.libro;
  return <({CuotaReal cuota, bool cobro})>[
    for (final CuotaReal c in l.misCuotasParaAhora(_anda, h).masAdelante) (cuota: c, cobro: false),
    for (final CuotaReal c in l.misCobrosPorVenir(_anda, h)) (cuota: c, cobro: true),
  ]..sort((({CuotaReal cuota, bool cobro}) a, ({CuotaReal cuota, bool cobro}) b) => a.cuota.fecha.compareTo(b.cuota.fecha));
}

/// Cómo va una cuota mía: ya enviada y solo falta que la confirmen, o atrasada (su fecha pasó y falta mandar).
({bool atrasada, bool soloFaltaConfirmar}) estadoDeMiCuota(CuotaReal c, DateTime h) {
  final bool soloFaltaConfirmar = c.porMandar == 0 && c.enviado > 0;
  return (atrasada: !soloFaltaConfirmar && c.fecha.isBefore(h), soloFaltaConfirmar: soloFaltaConfirmar);
}

/// Quién cobra en la fecha [fechaId] de [sanId] («Ramón T.», «Ana R. y Luis P.»); vacío si no se sabe.
String quienCobraReal(String sanId, String fechaId) {
  final San? san = sanPorId(sanId);
  final int i = _indiceDeFecha(sanId, fechaId);
  if (san == null || i < 0 || i >= san.cobros.length) return '';
  return san.cobros[i].map((Cobro x) => x.miembro.corto).join(tr(' y '));
}

/// La captura que mandé con mi cuota [c] mientras espera confirmación (o nula).
String? comprobanteEnviadoReal(CuotaReal c) {
  for (final PagoReal p in sanesReales.libro.pagos) {
    if (p.fechaId == c.fechaId && p.de == c.miembroId && p.tipo == 'cuota' && p.estado == 'enviado' &&
        (p.comprobante ?? '').isNotEmpty) {
      return p.comprobante;
    }
  }
  return null;
}

/// Lo que resume «Te toca»: las cuotas por pagar (lo ya enviado no cuenta) con su total, cuáles están atrasadas
/// («1 atrasada: San de la oficina», o nulo) y los pagos que me toca confirmar. Filas del teléfono y fichas de la
/// computadora.
({List<CuotaReal> pagar, Map<Moneda?, int> total, String? atrasadas, List<PagoReal> confirmar}) resumenDePagosReal() {
  final DateTime h = hoy;
  final List<CuotaReal> pagar = <CuotaReal>[for (final CuotaReal c in cuotasParaAhoraReal()) if (c.porMandar > 0) c];
  // F2: la cifra (lo que se debe en total) y, en rojo con icono, cuáles están atrasadas. F50: el san solo se nombra
  // si las cuotas son de más de un san (si no, ya está en la línea de arriba). F17: lo de antes de MiSan va aparte.
  final List<CuotaReal> atrasadas = <CuotaReal>[for (final CuotaReal c in pagar) if (c.fecha.isBefore(h)) c];
  final int deAntes = atrasadas.where(esDeudaDeAntes).length;
  final int nuevas = atrasadas.length - deAntes;
  final List<String> sanesAtrasados = <String>[];
  for (final CuotaReal c in atrasadas) {
    final String n = sanPorId(c.sanId)?.nombre ?? '';
    if (n.isNotEmpty && !sanesAtrasados.contains(n)) sanesAtrasados.add(n);
  }
  final bool variosSanes = <String>{for (final CuotaReal c in pagar) c.sanId}.length > 1;
  final String cuantas = <String>[
    if (nuevas > 0) nuevas == 1 ? tr('1 atrasada') : tr('{nuevas} atrasadas', {'nuevas': nuevas}),
    if (deAntes > 0) deAntes == 1 ? tr('1 de antes de MiSan') : tr('{deAntes} de antes de MiSan', {'deAntes': deAntes}),
  ].join(tr(' y '));
  // Cada moneda por su lado: nunca se suman entre sí.
  final Map<Moneda?, int> total = <Moneda?, int>{};
  for (final CuotaReal c in pagar) {
    final Moneda? m = monedaDe(c.sanId);
    total[m] = (total[m] ?? 0) + c.porMandar;
  }
  return (
    pagar: pagar,
    total: total,
    atrasadas: atrasadas.isEmpty
        ? null
        : '$cuantas${variosSanes && sanesAtrasados.isNotEmpty ? ': ${_listaY(sanesAtrasados)}' : ''}',
    confirmar: sanesReales.libro.porConfirmar(),
  );
}

/// «Te toca» y Pagos: lo que me toca pagar, lo que me toca confirmar y las ganancias por pasar.
/// Todo con las cifras del servidor. Con [sinCuotas] (Pagos en computadora) no van las cuotas ni «por confirmar»:
/// allí salen en la tabla y en el botón de arriba.
List<Widget> filasDePagosReal(BuildContext context, {bool resumen = false, bool sinCuotas = false}) {
  final LibroReal l = sanesReales.libro;
  final DateTime h = hoy;
  // Solo lo «para ahora» cuenta como por pagar; lo demás sale en «Más adelante» (en Pagos).
  final List<CuotaReal> paraAhora = cuotasParaAhoraReal();
  // Lo ya enviado (esperando confirmación) sigue en Pagos, pero no cuenta como «por pagar».
  final List<CuotaReal> pagar = <CuotaReal>[for (final CuotaReal c in paraAhora) if (c.porMandar > 0) c];
  final List<PagoReal> confirmar = l.porConfirmar();
  final List<Widget> filas = <Widget>[...filasDeSalidasReal(context)];
  // «La cubro yo»: quien organiza cubrió mi cuota; ahora le pago a esa persona.
  for (final CubiertaReal u in l.misCubiertasAbiertas()) {
    final PagoReal? ya = l.devolucionDe(u);
    if (ya != null && ya.estado == 'confirmado') continue;
    final String quien = l.nombreDe(u.cubre);
    final DateTime? dia = l.diaDeFecha(u.fechaId);
    filas.add(Fila(
      inicio: const CuadritoIcono(IconoMiSan.cuota),
      titulo: tr('{quien} cubrió tu cuota del {v1}. {conPunto}', {'quien': quien, 'v1': dia == null ? '' : fechaSinDia(dia), 'conPunto': conPunto(tr('Págale a {quien}', {'quien': quien}))}),
      subtitulo: ya == null ? '${sanPorId(u.sanId)?.nombre ?? ''} · ${dineroDe(u.sanId, u.monto)}' : textoEstadoPago(ya.estado),
      pie: resumen || (ya != null && ya.estado == 'enviado') ? null : _BotonDevolver(cubierta: u),
      flecha: resumen,
      alTocar: resumen ? () => Navigator.of(context).pushNamed('/pagos') : null,
    ));
  }
  if (resumen) {
    final ({List<CuotaReal> pagar, Map<Moneda?, int> total, String? atrasadas, List<PagoReal> confirmar}) r = resumenDePagosReal();
    if (pagar.isNotEmpty && !sinCuotas) {
      filas.add(Fila(
        inicio: const CuadritoIcono(IconoMiSan.cuota),
        titulo: '${pagar.length == 1 ? tr('1 cuota por pagar') : tr('{pagar} cuotas por pagar', {'pagar': pagar.length})} · ${sumaDeMonedas(r.total)}',
        pie: r.atrasadas == null ? null : ErrorConIcono(r.atrasadas!),
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/pagos'),
      ));
    }
    if (confirmar.isNotEmpty && !sinCuotas) {
      filas.add(Fila(
        inicio: const CuadritoIcono(IconoMiSan.comprobante),
        titulo: textoPagosPorConfirmar(confirmar.length),
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/validar'),
      ));
    }
    return filas;
  }
  for (final CuotaReal c in paraAhora) {
    if (!sinCuotas) filas.add(_filaCuota(context, c, h));
  }
  if (confirmar.isNotEmpty && !sinCuotas) {
    filas.add(Fila(
      inicio: const CuadritoIcono(IconoMiSan.comprobante),
      titulo: textoPagosPorConfirmar(confirmar.length),
      subtitulo: tr('Revisa si te llegó el dinero.'),
      flecha: true,
      alTocar: () => Navigator.of(context).pushNamed('/validar'),
    ));
  }
  // La ganancia de quien organiza: la pasa quien cobra directo, en su fecha (ya llegada).
  final Set<String> mias = l.misFilas;
  for (final CuotaReal c in l.cuotas) {
    if (!mias.contains(c.miembroId) || c.ganancia <= 0 || c.fecha.isAfter(h) || !_anda(c.sanId)) continue;
    final String? org = l.filaOrganiza(c.sanId);
    if (org == null) continue;
    final PagoReal? ya = l.miPago(c.fechaId, c.miembroId, org, tipo: 'ganancia');
    if (ya != null && ya.estado == 'confirmado') continue;
    final String quien = l.nombreDe(org);
    final San? san = sanPorId(c.sanId);
    final int indice = _indiceDeFecha(c.sanId, c.fechaId);
    filas.add(Fila(
      inicio: const CuadritoIcono(IconoMiSan.cuenta),
      titulo: tr('Le debes {dineroDe} de comisión a {quien}', {'dineroDe': dineroDe(c.sanId, c.ganancia), 'quien': quien}),
      subtitulo: ya == null
          ? tr('{v1} · tu cobro del {fecha}', {'v1': san?.nombre ?? '', 'fecha': _fecha(c.fecha)})
          : (ya.estado == 'enviado' ? tr('Enviada · falta que {quien} confirme', {'quien': quien}) : textoEstadoPago(ya.estado)),
      // Tocar la fila abre la hoja de ese cobro (ahí está la comisión explicada).
      alTocar: san == null || indice < 0
          ? null
          : () => mostrarDetalleCobro(
                context,
                ArgsDetalleCobro(san: san, indice: indice, fecha: c.fecha, cobrador: yo, ganancia: c.ganancia, neto: c.neto),
              ),
      pie: ya != null && ya.estado == 'enviado' ? null : BotonEnviarComision(fechaId: c.fechaId, monto: c.ganancia),
    ));
  }
  return filas;
}

/// «A», «A y B», «A, B y C».
String _listaY(List<String> n) =>
    n.length <= 1 ? n.join() : tr('{n} y {n2}', {'n': n.sublist(0, n.length - 1).join(', '), 'n2': n.last});

/// «falta que confirme Berta» (o «falta que confirmen» si no se sabe quién cobra).
String _faltaQueConfirme(CuotaReal c) {
  final LibroReal l = sanesReales.libro;
  for (final PagoReal p in l.pagos) {
    if (p.fechaId == c.fechaId && p.de == c.miembroId && p.tipo == 'cuota' && p.estado == 'enviado') {
      final String n = l.nombreDe(p.para);
      if (n.isNotEmpty) return tr('falta que confirme {n}', {'n': n});
    }
  }
  return tr('falta que confirmen');
}

/// F23 (0.41.0): la única forma de fila de Pagos en el teléfono, como la maqueta `pagos-claro.png`: la fecha arriba
/// («Jueves 24 dic»), debajo el san y cómo va, y el monto a la derecha. [titulo] reemplaza la fecha (una fila que
/// agrupa varias).
Widget filaDePago(
  BuildContext context, {
  Key? key,
  DateTime? fecha,
  String? titulo,
  required String san,
  String estado = '',
  required String monto,
  VoidCallback? alTocar,
  Widget? pie,
}) {
  final ColoresMiSan k = context.col;
  return Fila(
    key: key,
    titulo: titulo ?? (fecha == null ? '' : fechaDePago(fecha)),
    subtitulo: <String>[if (san.isNotEmpty) san, if (estado.isNotEmpty) estado].join(' · '),
    fin: Text(
      monto,
      softWrap: false,
      style: TextStyle(
        fontFamily: familiaLetra,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: k.tinta,
        fontFeatures: cifrasTabulares,
      ),
    ),
    flecha: alTocar != null,
    alTocar: alTocar,
    pie: pie,
    alinearArriba: pie != null,
  );
}

/// Una cuota mía en su fila (F23): la fecha, el san y cómo va, y el monto. Toda la fila abre «Pagar mi cuota».
Widget _filaCuota(BuildContext context, CuotaReal c, DateTime h) {
  final ({bool atrasada, bool soloFaltaConfirmar}) e = estadoDeMiCuota(c, h);
  final String estado = e.soloFaltaConfirmar
      ? tr('Enviado · {faltaQueConfirme}', {'faltaQueConfirme': _faltaQueConfirme(c)})
      : <String>[
          if (e.atrasada) esDeudaDeAntes(c) ? tr('De antes de MiSan') : tr('Atrasada'),
          if (c.enviado > 0) tr('enviado {dineroDe}', {'dineroDe': dineroDe(c.sanId, c.enviado)}),
          if (c.confirmado > 0) tr('confirmado {dineroDe}', {'dineroDe': dineroDe(c.sanId, c.confirmado)}),
        ].join(' · ');
  return filaDePago(
    context,
    key: ValueKey<String>('cuota-${c.fechaId}-${c.miembroId}'),
    fecha: c.fecha,
    san: sanPorId(c.sanId)?.nombre ?? '',
    estado: estado,
    monto: dineroDe(c.sanId, e.atrasada ? c.montoAPagar : c.debe),
    alTocar: () => Navigator.of(context).pushNamed('/pagar', arguments: ArgumentosPagarReal(c.sanId, c.fechaId)),
  );
}

// ---------- 0.37.0: Pagos en el teléfono (maqueta `pagos-claro.png`) ----------

/// Pagos en el teléfono: arriba los dos números (lo que debo ahora y cuántos pagos me toca confirmar); «Para ahora»
/// con cada cuota en su tarjeta y su «Pagar» (y, debajo, las salidas, cubiertas y comisiones de siempre); «Te
/// enviaron» con quién, cuánto y de qué cuota, y «Revisar» (abre la revisión de hoy: nunca confirma con un toque);
/// «Más adelante» y «Ya pagados».
List<Widget> hijosDePagosTelefono(BuildContext context, {required String textoVacio}) {
  final DateTime h = hoy;
  final List<CuotaReal> paraAhora = cuotasParaAhoraReal();
  final ({List<CuotaReal> pagar, Map<Moneda?, int> total, String? atrasadas, List<PagoReal> confirmar}) r = resumenDePagosReal();
  final List<Widget> otras = filasDePagosReal(context, sinCuotas: true);
  final List<Widget> masAdelante = filasMasAdelanteReal(context);
  final String? lineaMas = lineaMasAdelanteReal();
  // F72: con más de una cuota por mandar, cada «Pagar» dice de qué fecha es.
  final bool varias = paraAhora.where((CuotaReal c) => c.porMandar > 0).length > 1;
  return <Widget>[
    if (r.pagar.isNotEmpty || r.confirmar.isNotEmpty) _resumenPagosTelefono(context, r.pagar.length, r.total, r.confirmar.length),
    EtiquetaSeccion(tr('Para ahora')),
    for (final CuotaReal c in paraAhora) tarjetaCuotaParaAhora(context, c, h, conFechaEnElBoton: varias),
    if (otras.isNotEmpty) Tarjeta(hijos: otras),
    if (paraAhora.isEmpty && otras.isEmpty)
      Tarjeta(hijos: <Widget>[
        Fila(inicio: const CuadritoIcono(IconoMiSan.cuota), titulo: tr('Nada por ahora'), subtitulo: textoVacio),
      ]),
    if (r.confirmar.isNotEmpty) ...<Widget>[
      EtiquetaSeccion(tr('Te enviaron')),
      Tarjeta(hijos: <Widget>[for (final PagoReal p in r.confirmar) FilaTeEnviaron(pago: p)]),
    ],
    if (masAdelante.isNotEmpty) ...<Widget>[
      EtiquetaSeccion(tr('Más adelante')),
      if (lineaMas != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
          child: Text(lineaMas, style: TextStyle(fontFamily: familiaLetra, fontSize: 13, height: 1.35, color: context.col.tintaSuave)),
        ),
      Tarjeta(hijos: masAdelante),
    ],
    const SeccionYaPagados(),
  ];
}

/// Los dos números de arriba de Pagos: «Por pagar ahora» (el total y cuántas cuotas) y «Por confirmar» (cuántos
/// pagos me mandaron). F49: el que da cero no ocupa lugar.
Widget _resumenPagosTelefono(BuildContext context, int cuotas, Map<Moneda?, int> total, int confirmar) {
  final ColoresMiSan k = context.col;
  Widget caja(String etiqueta, String cifra, String linea, int flex) => Expanded(
        flex: flex,
        child: Material(
          color: k.tarjeta,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radioTarjeta),
            side: BorderSide(color: k.borde),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Semantics(
              container: true,
              label: '$etiqueta: $cifra, $linea',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    etiqueta.toUpperCase(),
                    style: TextStyle(
                      fontFamily: familiaLetra,
                      fontSize: 11.5,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                      color: k.tintaSuave,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(cifra, style: estiloTitulo(24, altura: 1.2, color: k.tinta).copyWith(fontFeatures: cifrasTabulares)),
                  Text(linea, style: TextStyle(fontFamily: familiaLetra, fontSize: 12.5, height: 1.3, color: k.tintaSuave)),
                ],
              ),
            ),
          ),
        ),
      );
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (cuotas > 0) caja(tr('Por pagar ahora'), sumaDeMonedas(total), cuotas == 1 ? tr('1 cuota') : tr('{cuotas} cuotas', {'cuotas': cuotas}), 23),
          if (cuotas > 0 && confirmar > 0) const SizedBox(width: 8),
          if (confirmar > 0)
            caja(tr('Por confirmar'), '$confirmar', confirmar == 1 ? tr('pago que te enviaron') : tr('pagos que te enviaron'), 20),
        ],
      ),
    ),
  );
}

/// Una cuota «para ahora» en su tarjeta (borde ámbar si falta mandarla): «Cuota del jueves 17 dic», el san y el
/// monto, lo enviado o confirmado, «Atrasada» en rojo con su icono (F17: «De antes de MiSan» si viene de la libreta),
/// y «Pagar» (F72: «Pagar la del 17 dic» si hay más de una). Toda la tarjeta abre «Pagar mi cuota». El lector la
/// dice como antes («San · Cuota del jue 17 dic: RD\$1,000»).
Widget tarjetaCuotaParaAhora(BuildContext context, CuotaReal c, DateTime h, {bool conFechaEnElBoton = false}) {
  final ColoresMiSan k = context.col;
  final String san = sanPorId(c.sanId)?.nombre ?? '';
  final ({bool atrasada, bool soloFaltaConfirmar}) e = estadoDeMiCuota(c, h);
  final String atraso = esDeudaDeAntes(c) ? tr('De antes de MiSan') : tr('Atrasada');
  final List<String> estado = e.soloFaltaConfirmar
      ? <String>[tr('Enviado · {faltaQueConfirme}', {'faltaQueConfirme': _faltaQueConfirme(c)})]
      : <String>[
          if (c.enviado > 0) tr('enviado {dineroDe}', {'dineroDe': dineroDe(c.sanId, c.enviado)}),
          if (c.confirmado > 0) tr('confirmado {dineroDe}', {'dineroDe': dineroDe(c.sanId, c.confirmado)}),
        ];
  final String lector = <String>[
    san,
    <String>[tr('Cuota del {fecha}{v1}', {'fecha': _fecha(c.fecha), 'v1': e.atrasada ? '' : ': ${dineroDe(c.sanId, c.debe)}'}), ...estado].join(' · '),
    if (e.atrasada) '$atraso · ${dineroDe(c.sanId, c.montoAPagar)}',
  ].join('. ');
  final bool porMandar = c.porMandar > 0;
  void abrir() => Navigator.of(context).pushNamed('/pagar', arguments: ArgumentosPagarReal(c.sanId, c.fechaId));
  final TextStyle suave = TextStyle(fontFamily: familiaLetra, fontSize: 13, height: 1.35, color: k.tintaSuave);
  return Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Material(
      color: k.tarjeta,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radioTarjeta),
        side: porMandar ? BorderSide(color: k.avance, width: 1.5) : BorderSide(color: k.borde),
      ),
      child: Semantics(
        button: true,
        label: lector,
        onTap: abrir,
        excludeSemantics: true,
        child: InkWell(
          onTap: abrir,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        tr('Cuota del {fecha}', {'fecha': _fecha(c.fecha)}),
                        style: TextStyle(
                          fontFamily: familiaLetra,
                          fontSize: 15,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: k.tinta,
                          fontFeatures: cifrasTabulares,
                        ),
                      ),
                      Text.rich(
                        TextSpan(
                          text: san,
                          children: <InlineSpan>[
                            if (!e.atrasada) ...<InlineSpan>[
                              TextSpan(text: san.isEmpty ? '' : ' · '),
                              TextSpan(
                                text: dineroDe(c.sanId, c.debe),
                                style: TextStyle(fontWeight: FontWeight.w600, color: k.tinta, fontFeatures: cifrasTabulares),
                              ),
                            ],
                          ],
                        ),
                        style: suave,
                      ),
                      if (estado.isNotEmpty) Text(estado.join(' · '), style: suave),
                      if (e.atrasada)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Icon(Icons.schedule_rounded, size: 16, color: k.error),
                              const SizedBox(width: 4),
                              Text(
                                atraso,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium!
                                    .copyWith(color: k.error, fontWeight: FontWeight.w600),
                              ),
                              Text(
                                ' · ${dineroDe(c.sanId, c.montoAPagar)}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium!
                                    .copyWith(color: k.tinta, fontWeight: FontWeight.w600, fontFeatures: cifrasTabulares),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (porMandar)
                  // Con la fecha el botón es más largo: puede partirse en dos renglones antes que desbordar.
                  Flexible(
                    child: FilledButton(
                      style: estiloRelleno(context, alto: 44),
                      onPressed: abrir,
                      child: Text(conFechaEnElBoton ? textoPagarLaDe(c.fecha) : tr('Pagar'), textAlign: TextAlign.center),
                    ),
                  )
                else
                  Icon(Icons.chevron_right_rounded, color: k.tintaSuave),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Un pago que me mandaron y falta confirmar: quién, cuánto y de qué cuota, y «Revisar», que abre la revisión de hoy
/// (con el comprobante, «Me llegó» y «No me llegó»). Confirmar dinero sin ver el comprobante es un riesgo: aquí no se
/// confirma nada.
class FilaTeEnviaron extends StatelessWidget {
  const FilaTeEnviaron({super.key, required this.pago});

  final PagoReal pago;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final LibroReal l = sanesReales.libro;
    final String quien = l.nombreDe(pago.de);
    final DateTime? dia = l.diaDeFecha(pago.fechaId);
    final String san = sanPorId(l.sanDeFecha(pago.fechaId) ?? '')?.nombre ?? '';
    final String que = pago.tipo == 'cuota' ? tr('Cuota') : (pago.tipo == 'ganancia' ? tr('Comisión') : tr('Pago'));
    final String linea = <String>[
      if (dia != null) tr('{que} del {fechaSinDia}', {'que': que, 'fechaSinDia': fechaSinDia(dia)}) else que,
      if (san.isNotEmpty) san,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text.rich(
                  TextSpan(
                    text: quien.isEmpty ? '' : '$quien · ',
                    children: <InlineSpan>[
                      TextSpan(
                        text: dineroDe(l.sanDeFecha(pago.fechaId), pago.monto),
                        style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: cifrasTabulares),
                      ),
                    ],
                  ),
                  style: TextStyle(fontFamily: familiaLetra, fontSize: 15, height: 1.3, fontWeight: FontWeight.w500, color: k.tinta),
                ),
                Text(linea, style: TextStyle(fontFamily: familiaLetra, fontSize: 13, height: 1.35, color: k.tintaSuave)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            style: estiloContorno(context, alto: 44),
            onPressed: () => Navigator.of(context).pushNamed('/validar'),
            child: Text(tr('Revisar'), semanticsLabel: quien.isEmpty ? tr('Revisar') : tr('Revisar el pago de {quien}', {'quien': quien})),
          ),
        ],
      ),
    );
  }
}

/// Las cuotas de «Más adelante» (Pagos): las que todavía no toca pagar, y entre ellas, en su orden, las fechas
/// en que cobro (sin botón de pagar: ahí no pago).
List<Widget> filasMasAdelanteReal(BuildContext context) {
  final DateTime h = hoy;
  return <Widget>[
    for (final ({CuotaReal cuota, bool cobro}) x in masAdelanteReal())
      x.cobro ? _filaCobro(context, x.cuota) : _filaCuota(context, x.cuota, h),
  ];
}

/// Una fecha en que cobro, en la misma forma de fila (F23): «Jueves 7 ene · San R3 · en tu fecha de cobro no pagas» y
/// a la derecha «Cobras RD\$5,000».
Widget _filaCobro(BuildContext context, CuotaReal c) => filaDePago(
      context,
      key: ValueKey<String>('cobro-${c.fechaId}'),
      fecha: c.fecha,
      san: sanPorId(c.sanId)?.nombre ?? '',
      estado: tr('en tu fecha de cobro no pagas'),
      monto: montoQueTeLlega(c.neto, moneda: monedaDe(c.sanId)) == null
          ? tr('Cobras')
          : tr('Cobras {montoQueTeLlega}', {'montoQueTeLlega': montoQueTeLlega(c.neto, moneda: monedaDe(c.sanId))}),
    );

String textoFilaCobro(String san, DateTime fecha, int neto, {required Moneda? moneda}) {
  final String? llega = montoQueTeLlega(neto, moneda: moneda);
  return tr('{san} · {fechaCorta} {year}: no pagas, cobras.{v1}', {'san': san, 'fechaCorta': fechaCorta(fecha).toLowerCase(), 'year': fecha.year, 'v1': llega == null ? '' : tr(' Te llegan {llega}.', {'llega': llega})});
}

/// En una fecha en que cobro: lo que me llega («RD\$5,000»), o nulo si el servidor no da cifra (no se dice «Te llegan»).
String? montoQueTeLlega(int neto, {required Moneda? moneda}) => neto > 0 ? escribirDinero(neto, moneda) : null;

/// «pago por confirmar» / «pagos por confirmar» (sin la cifra: las fichas la ponen grande).
String queDePagosPorConfirmar(int n) => n == 1 ? tr('pago por confirmar') : tr('pagos por confirmar');

/// «1 pago por confirmar», «3 pagos por confirmar».
String textoPagosPorConfirmar(int n) => '$n ${queDePagosPorConfirmar(n)}';

/// Encima de «Más adelante»: «5 cuotas de RD$2,000 · en tus 2 fechas de cobro no pagas.» (una por san donde cobro).
/// Nulo si no cobro en ninguna fecha futura.
String? lineaMasAdelanteReal() {
  final DateTime h = hoy;
  final LibroReal l = sanesReales.libro;
  final List<CuotaReal> cuotas = l.misCuotasParaAhora(_anda, h).masAdelante;
  final List<CuotaReal> cobros = l.misCobrosPorVenir(_anda, h);
  if (cobros.isEmpty) return null;
  final List<String> sanes = <String>{for (final CuotaReal c in cobros) c.sanId}.toList();
  final List<String> lineas = <String>[];
  for (final String id in sanes) {
    final List<CuotaReal> deSan = <CuotaReal>[for (final CuotaReal c in cuotas) if (c.sanId == id) c];
    final int veces = cobros.where((CuotaReal c) => c.sanId == id).length;
    final bool igual = deSan.isNotEmpty && deSan.every((CuotaReal c) => c.debe == deSan.first.debe);
    final String n = deSan.length == 1 ? tr('1 cuota') : tr('{deSan} cuotas', {'deSan': deSan.length});
    final String cuanto = igual ? tr(' de {dineroDe}', {'dineroDe': dineroDe(id, deSan.first.debe)}) : '';
    final String fechas = veces == 1 ? tr('en tu fecha de cobro no pagas') : tr('en tus {veces} fechas de cobro no pagas', {'veces': veces});
    final String nombre = sanes.length > 1 ? '${sanPorId(id)?.nombre ?? ''}: ' : '';
    lineas.add(deSan.isEmpty ? '$nombre$fechas.' : '$nombre$n$cuanto · $fechas.');
  }
  return lineas.join(' ');
}

/// «Ya se la envié»: le avisa a quien organiza que ya se le pasó la comisión (`enviar_ganancia`). Lo usan
/// «Te toca» en Pagos y la hoja «Detalle de tu cobro»; al terminar llama a [alTerminar].
class BotonEnviarComision extends StatefulWidget {
  const BotonEnviarComision({super.key, required this.fechaId, this.alTerminar, this.monto});

  final String fechaId;
  final VoidCallback? alTerminar;

  /// Lo que se manda: si se sabe, el botón lo dice («Ya le mandé los RD\$750»).
  final int? monto;

  @override
  State<BotonEnviarComision> createState() => _EstadoBotonEnviarComision();
}

class _EstadoBotonEnviarComision extends State<BotonEnviarComision> {
  bool _ocupado = false;

  Future<void> _enviar() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await enviarGananciaReal(widget.fechaId, null);
      if (mounted) avisar(context, tr('Le avisamos a quien organiza'));
      widget.alTerminar?.call();
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonal(
          onPressed: _ocupado ? null : _enviar,
          child: Text(widget.monto == null ? tr('Ya se la envié') : montoPegado(tr('Ya le mandé los {dineroDe}', {'dineroDe': dineroDe(sanesReales.libro.sanDeFecha(widget.fechaId), widget.monto!)}))),
        ),
      );
}

/// Pagar una cuota en la versión conectada: cuánto debes (del servidor), a quién, su cuenta,
/// el comprobante y «Ya pagué» (`enviar_pago`). Una cuota atrasada se paga en SU fecha.
class PantallaPagarReal extends StatefulWidget {
  const PantallaPagarReal({super.key, required this.args, this.enPanel = false});

  final ArgumentosPagarReal args;

  /// En computadora (Pagos) lo mismo va en el panel de la derecha: sin barra de arriba ni de abajo, y la acción
  /// única al final del panel.
  final bool enPanel;

  @override
  State<PantallaPagarReal> createState() => _EstadoPagarReal();
}

/// Cómo cobra quien recibe mi pago, según `cuenta_para_pagar` (`forma_de_cobro`).
class _InfoCobro {
  const _InfoCobro({required this.sabe, this.forma, this.cuenta});

  /// El servidor dijo algo de la forma (con o sin valor); falso si es un servidor sin esa columna.
  final bool sabe;
  final String? forma;
  final Map<String, Object?>? cuenta;
}

class _EstadoPagarReal extends State<PantallaPagarReal> {
  final Map<String, _InfoCobro> _info = <String, _InfoCobro>{};
  final Map<String, Uint8List> _comprobantes = <String, Uint8List>{};

  /// Lo que se mandó junto con «Ya pagué» (para poder verlo después, mientras espera la confirmación).
  final Map<String, Uint8List> _enviados = <String, Uint8List>{};
  final Map<String, Map<String, Object?>> _cuentas = <String, Map<String, Object?>>{};
  String? _ocupadoCon;
  String? _error;

  /// Lo que me toca pagar en la fecha según el servidor (`mis_pagos_de_fecha`): una tarjeta por fila,
  /// con SU monto. No hay otro camino: si no llega, error y «Reintentar».
  List<MiPagoDeFecha>? _filas;
  String? _errorFilas;
  bool _leyendo = false;

  /// Un importe de este san.
  String _dinero(int n) => dineroDe(widget.args.sanId, n);

  @override
  void initState() {
    super.initState();
    cargarSiFalta(this);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _leerFilas());
  }

  Future<void> _leerFilas() async {
    if (_leyendo || !mounted) return;
    setState(() {
      _leyendo = true;
      _errorFilas = null;
    });
    try {
      final List<MiPagoDeFecha> f = await misPagosDeFechaReal(widget.args.fechaId);
      if (mounted) setState(() => _filas = f);
      // Cómo cobra cada persona a la que hay que pagarle (para enseñar lo que toca y pedir el comprobante).
      for (final MiPagoDeFecha x in f) {
        if (x.cubiertaPor == null && !x.propio && (x.estado == 'pendiente' || x.estado == 'no_llego' || x.estado == 'rechazado')) {
          await _leerInfo(x.para);
        }
      }
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) {
        setState(() {
          _filas = null;
          _errorFilas = e.mensaje;
        });
      }
    } finally {
      if (mounted) setState(() => _leyendo = false);
    }
  }

  Future<void> _leerInfo(String para) async {
    try {
      final Map<String, Object?> c = await cuentaParaPagar(widget.args.fechaId, para);
      final bool tiene = c.containsKey('forma_de_cobro');
      final bool conCuenta = c['numero'] != null || c['banco'] != null;
      if (mounted) {
        setState(() {
          _info[para] = _InfoCobro(sabe: tiene, forma: c['forma_de_cobro'] as String?, cuenta: conCuenta ? c : null);
          if (conCuenta && tiene) _cuentas[para] = c;
        });
      }
    } on ErrorDeServidor catch (e) {
      if (e.sesionVencida || !mounted) return;
      // «Todavía no puso su cuenta de cobro»: nadie ha dicho cómo va a cobrar.
      if (e.original.startsWith('Todavía no puso su cuenta')) {
        setState(() => _info[para] = const _InfoCobro(sabe: true));
      }
    }
  }

  Future<void> _verCuenta(String para) async {
    try {
      final Map<String, Object?> c = await cuentaParaPagar(widget.args.fechaId, para);
      if (mounted) setState(() => _cuentas[para] = c);
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    }
  }

  /// «Ya pagué»: `enviar_pago` con esa persona y el monto que dio el servidor, nada más.
  Future<void> _pagar(MiPagoDeFecha x) async {
    if (_ocupadoCon != null) return;
    final _InfoCobro? info = _info[x.para];
    final bool transferencia = info != null && info.sabe && info.forma == 'transferencia';
    final bool efectivo = info != null && info.sabe && info.forma == 'efectivo';
    // Por transferencia el comprobante es obligatorio.
    if (transferencia && !_comprobantes.containsKey(x.para)) return;
    // Sin comprobante se pregunta antes: quien recibe tendrá que confirmar sin verlo (en efectivo no hay nada que ver).
    if (!efectivo && !_comprobantes.containsKey(x.para)) {
      final bool? asi = await showDialog<bool>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          title: Text(tr('¿Enviar sin comprobante?')),
          content: Text(tr('{nombre} tendrá que confirmar sin verlo.', {'nombre': x.nombre})),
          actions: <Widget>[
            TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Adjuntar comprobante'))),
            FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('Enviar así'))),
          ],
        ),
      );
      if (asi != true || !mounted) return;
    }
    setState(() {
      _ocupadoCon = x.para;
      _error = null;
    });
    try {
      final Uint8List? foto = _comprobantes[x.para];
      await enviarPagoReal(widget.args.fechaId, x.para, x.monto, foto);
      if (!mounted) return;
      _comprobantes.remove(x.para);
      if (foto != null) _enviados[x.para] = foto;
      avisar(context, tr('Listo: le avisamos a {nombre}. Falta que confirme.', {'nombre': x.nombre}));
      await _leerFilas();
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupadoCon = null);
    }
  }

  /// «Anotar entregada»: la persona que cobra la llevo yo; es `enviar_pago` como siempre, sin comprobante.
  Future<void> _anotar(MiPagoDeFecha x) async {
    if (_ocupadoCon != null) return;
    setState(() {
      _ocupadoCon = x.para;
      _error = null;
    });
    try {
      await enviarPagoReal(widget.args.fechaId, x.para, x.monto, null);
      if (!mounted) return;
      avisar(context, tr('Anotado.'));
      await _leerFilas();
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupadoCon = null);
    }
  }

  /// «Copiar» (icono y texto) y, al copiar, un aviso. El número de cuenta y el monto se pasan al app del banco sin
  /// teclearlos a mano.
  Future<void> _copiar(String texto, String aviso) async {
    await Clipboard.setData(ClipboardData(text: texto));
    if (mounted) avisar(context, aviso);
  }

  Widget _botonCopiar(String texto, String aviso, {required String etiqueta}) => Tooltip(
        message: etiqueta,
        child: TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: widget.enPanel ? context.col.secundario : context.col.enlace),
          onPressed: () => _copiar(texto, aviso),
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: Text(tr('Copiar')),
        ),
      );

  Widget _cuenta(ThemeData t, Map<String, Object?> c, {int? monto}) {
    final String numero = '${c['numero'] ?? ''}';
    final TextStyle cifras = t.textTheme.bodyMedium!.copyWith(
        fontWeight: FontWeight.w600, fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]);
    final Widget datos = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('${c['banco'] ?? ''} · ${c['tipo'] ?? ''}', style: t.textTheme.bodyMedium),
          Row(
            children: <Widget>[
              Expanded(child: Text(tr('Cuenta {numero}', {'numero': numero}), style: cifras)),
              if (numero.isNotEmpty) _botonCopiar(numero, tr('Cuenta copiada'), etiqueta: tr('Copiar el número de cuenta')),
            ],
          ),
          Text(tr('A nombre de {v1}', {'v1': c['titular'] ?? ''}), style: t.textTheme.bodyMedium),
          if ((c['documento'] ?? '') != '') Text(tr('Documento {c}', {'c': c['documento']}), style: t.textTheme.bodyMedium),
          if (monto != null)
            Row(
              children: <Widget>[
                Expanded(child: Text(tr('Monto {dinero}', {'dinero': _dinero(monto)}), style: cifras)),
                _botonCopiar('$monto', tr('Monto copiado'), etiqueta: tr('Copiar el monto')),
              ],
            ),
        ],
      );
    // En computadora los datos de la cuenta van en una caja suave con borde (como la maqueta).
    if (widget.enPanel) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(
          color: context.col.superficie,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.col.borde),
        ),
        child: datos,
      );
    }
    return Padding(padding: const EdgeInsets.only(top: 4), child: datos);
  }

  /// Error al leer a quién pagar (o lista vacía cuando se debe): mensaje y «Reintentar», sin tarjetas.
  Widget _reintentar(String mensaje) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ErrorConIcono(mensaje),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _leyendo ? null : _leerFilas,
              child: _leyendo
                  ? SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Cargando')))
                  : Text(tr('Reintentar')),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return ListenableBuilder(
      listenable: sanesReales,
      builder: (BuildContext context, Widget? _) {
        final LibroReal l = sanesReales.libro;
        final San? san = sanPorId(widget.args.sanId);
        final String? yo = l.miFila(widget.args.sanId);
        final CuotaReal? c = yo == null ? null : l.cuota(widget.args.fechaId, yo);
        final List<MiPagoDeFecha>? filas = _filas;
        final List<Widget> hijos = <Widget>[];
        // Con un solo pago por mandar, su acción va en la barra fija de abajo; con varios, cada tarjeta trae la suya.
        final List<MiPagoDeFecha> porMandar = filas == null ? <MiPagoDeFecha>[] : filas.where(_porMandar).toList();
        final MiPagoDeFecha? unico = porMandar.length == 1 ? porMandar.first : null;
        final Widget? espera = esperaDeCarga();
        if (espera != null) {
          hijos.add(espera);
        } else if (san == null || c == null || yo == null) {
          hijos.add(Text(tr('No encontramos esa cuota.'), style: t.textTheme.bodyLarge));
        } else {
          hijos.addAll(<Widget>[
            if (widget.enPanel) ...<Widget>[
              Text('${san.nombre} · ${_fecha(c.fecha)}',
                  style: t.textTheme.bodyLarge!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              if (!c.alDia && c.fecha.isBefore(hoy) && textoAtrasoDe(c, hoy).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.schedule_rounded, size: 16, color: context.col.error),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(textoAtrasoDe(c, hoy),
                            style: t.textTheme.bodyMedium!
                                .copyWith(color: context.col.error, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Text(_textoEstadoCuota(c), style: t.textTheme.headlineSmall),
              if (_lineaParcial(c) != null) Text(_lineaParcial(c)!, style: t.textTheme.bodyMedium),
            ] else
              _cabezaTelefono(t, san, c),
            if (_error != null) ErrorConIcono(_error!),
            if (_errorFilas != null)
              _reintentar(_errorFilas!)
            else if (filas == null)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))),
              )
            else if (filas.isEmpty)
              c.alDia
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(tr('No tienes nada que pagar en esta fecha.'), style: t.textTheme.bodyLarge),
                    )
                  // Sin filas y con cuota pendiente: el servidor todavía no sabe liquidarla. No es un error de
              // red, así que no hay nada que reintentar.
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(tr('Esta cuota todavía no se puede pagar desde aquí. Estamos en eso.'),
                      style: t.textTheme.bodyLarge),
                )
            else
              for (final MiPagoDeFecha x in filas) _bloqueDelServidor(t, x, enBarra: x == unico),
          ]);
        }
        if (widget.enPanel) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  tr('PAGAR MI CUOTA'),
                  style: t.textTheme.labelMedium!
                      .copyWith(fontWeight: FontWeight.w700, letterSpacing: 1, color: context.col.sobreSecundarioClaro),
                ),
              ),
              const SizedBox(height: 6),
              ...hijos,
              if (unico != null) ...<Widget>[const SizedBox(height: 16), _accionDePago(t, unico)],
            ],
          );
        }
        return Scaffold(
          appBar: AppBar(title: Text(tr('Pagar mi cuota')), leading: BotonVolver('/pagos')),
          bottomNavigationBar: unico == null
              ? null
              : BarraInferior(hijos: <Widget>[Expanded(child: _accionDePago(t, unico))]),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: hijos),
          backgroundColor: context.col.superficie,
        );
      },
    );
  }

  /// «Te toca pagar RD\$1,000», «Cuota pagada · RD\$1,000» o «Enviado RD\$1,000 · falta que confirmen».
  String _textoEstadoCuota(CuotaReal c) => c.alDia
      ? tr('Cuota pagada · {dinero}', {'dinero': _dinero(c.debe)})
      : (c.porMandar == 0 && c.enviado > 0
          ? tr('Enviado {dinero} · falta que confirmen', {'dinero': _dinero(c.enviado)})
          : tr('Te toca pagar {dinero}', {'dinero': _dinero(c.montoAPagar)}));

  /// «Confirmado RD\$500 · Enviado RD\$500» cuando la cuota va a medias (o nulo).
  String? _lineaParcial(CuotaReal c) =>
      (c.enviado > 0 || c.confirmado > 0) && !c.alDia && !(c.porMandar == 0 && c.enviado > 0)
          ? <String>[
              if (c.confirmado > 0) tr('Confirmado {dinero}', {'dinero': _dinero(c.confirmado)}),
              if (c.enviado > 0) tr('Enviado {dinero}', {'dinero': _dinero(c.enviado)}),
            ].join(' · ')
          : null;

  /// Arriba de «Pagar mi cuota» en el teléfono (maqueta `pagar-claro.png`): «CUOTA DEL JUEVES 17 DIC», el monto
  /// grande al centro, el san y la fecha, lo atrasado, cómo va la cuota y «Copiar el monto».
  Widget _cabezaTelefono(ThemeData t, San san, CuotaReal c) {
    final ColoresMiSan k = context.col;
    final int monto = c.alDia ? c.debe : (c.porMandar == 0 && c.enviado > 0 ? c.enviado : c.montoAPagar);
    final bool porPagar = !c.alDia && c.porMandar > 0;
    final String atraso = !c.alDia && c.fecha.isBefore(hoy) ? textoAtrasoDe(c, hoy) : '';
    final TextStyle suave = TextStyle(fontFamily: familiaLetra, fontSize: 13.5, height: 1.35, color: k.tintaSuave);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Semantics(
            container: true,
            label: tr('Cuota del {diaYFecha}', {'diaYFecha': diaYFecha(c.fecha)}),
            excludeSemantics: true,
            child: Text(
              tr('Cuota del {diaYFecha}', {'diaYFecha': diaYFecha(c.fecha)}).toUpperCase(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: familiaLetra,
                fontSize: 11.5,
                height: 1.3,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0,
                color: k.tintaSuave,
              ),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _dinero(monto),
              style: estiloTitulo(44, altura: 1.1, color: k.tinta).copyWith(fontFeatures: cifrasTabulares),
            ),
          ),
          const SizedBox(height: 2),
          Text('${san.nombre} · ${_fecha(c.fecha)}', textAlign: TextAlign.center, style: suave),
          if (atraso.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.schedule_rounded, size: 16, color: k.error),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(atraso,
                        style: t.textTheme.bodyMedium!.copyWith(color: k.error, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _textoEstadoCuota(c),
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: familiaLetra, fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, color: k.tinta),
            ),
          ),
          if (_lineaParcial(c) != null) Text(_lineaParcial(c)!, textAlign: TextAlign.center, style: suave),
          if (porPagar)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: k.tinta,
                  backgroundColor: k.elevado,
                  minimumSize: const Size(48, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(fontFamily: familiaLetra, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                onPressed: () => _copiar('${c.montoAPagar}', tr('Monto copiado')),
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(tr('Copiar el monto')),
              ),
            ),
        ],
      ),
    );
  }

  /// La captura guardada del pago que ya envié a [para] en esta fecha (o null si no la tiene).
  String? _rutaDelEnviado(String para) {
    final LibroReal l = sanesReales.libro;
    final String? yo = l.miFila(widget.args.sanId);
    if (yo == null) return null;
    final PagoReal? p = l.miPago(widget.args.fechaId, yo, para);
    final String? r = p?.comprobante;
    return r == null || r.isEmpty ? null : r;
  }

  /// 0.40.0: mi pago a [para] en esta fecha es de antes de migrar el san a MiSan.
  bool _antesDeMisan(String para) {
    final LibroReal l = sanesReales.libro;
    final String? yo = l.miFila(widget.args.sanId);
    return yo != null && l.miPago(widget.args.fechaId, yo, para)?.antesDeMisan == true;
  }

  /// El id de mi pago a [para] en esta fecha (para «Ver recibo»), o nulo.
  String? _idDeMiPago(String para) {
    final LibroReal l = sanesReales.libro;
    final String? yo = l.miFila(widget.args.sanId);
    return yo == null ? null : l.miPago(widget.args.fechaId, yo, para)?.id;
  }

  /// Un pago que falta mandar (o volver a mandar) y que no lleva yo ni cubrió otra persona.
  bool _porMandar(MiPagoDeFecha x) =>
      x.cubiertaPor == null &&
      !x.propio &&
      (x.estado == 'pendiente' || x.estado == 'no_llego' || x.estado == 'rechazado');

  /// La acción de un pago: «Ya pagué» (a todo el ancho). Por transferencia, apagada y con «Sube el comprobante para
  /// enviar.» encima mientras falte el comprobante obligatorio. En efectivo dice qué se entrega y a quién.
  Widget _accionDePago(ThemeData t, MiPagoDeFecha x) {
    final _InfoCobro? info = _info[x.para];
    final bool transferencia = info != null && info.sabe && info.forma == 'transferencia';
    final bool efectivo = info != null && info.sabe && info.forma == 'efectivo';
    final bool otraVez = x.estado == 'no_llego' || x.estado == 'rechazado';
    final bool falta = transferencia && !_comprobantes.containsKey(x.para);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (falta)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(tr('Sube el comprobante para enviar.'),
                textAlign: TextAlign.center,
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ),
        FilledButton(
          style: widget.enPanel ? null : estiloRelleno(context, alto: 50, radio: 15),
          onPressed: _ocupadoCon != null || falta ? null : () => _pagar(x),
          child: _ocupadoCon == x.para
              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Enviando')))
              : Text(otraVez
                  ? tr('Enviar otra vez')
                  : (efectivo ? tr('Ya le entregué {dinero} a {nombre}', {'dinero': _dinero(x.monto), 'nombre': x.nombre}) : tr('Ya pagué'))),
        ),
      ],
    );
  }

  /// Una tarjeta por cada pago que da el servidor, con SU monto (no se edita) y su estado.
  Widget _bloqueDelServidor(ThemeData t, MiPagoDeFecha x, {bool enBarra = false}) {
    final String? cubre = x.cubiertaPor;
    final bool esperando = x.estado == 'enviado';
    final bool listo = x.estado == 'confirmado';
    final bool otraVez = x.estado == 'no_llego' || x.estado == 'rechazado';
    final bool propio = x.propio && !listo;
    final String linea = cubre != null
        ? tr('{cubre} cubrió esta cuota: págale a {cubre}.', {'cubre': cubre})
        : propio
            ? tr('Esta cuota es para {nombre}, que llevas tú. No hay que enviar nada: anótala cuando se la entregues.', {'nombre': x.nombre})
        : listo
            ? '${_dinero(x.monto)} · ${_antesDeMisan(x.para) ? textoPagadoAntes : textoConfirmadoPor(x.nombre, x.revisado)}'
            : esperando
                ? tr('{dinero} · Enviado · falta que {nombre} confirme', {'dinero': _dinero(x.monto), 'nombre': x.nombre})
                : otraVez
                    ? '${_dinero(x.monto)} · ${x.estado == 'no_llego' ? textoNoLlego(x.nombre) : textoEstadoPago(x.estado)}'
                    : tr('Le mandas {dinero}', {'dinero': _dinero(x.monto)});
    final Map<String, Object?>? cuenta = _cuentas[x.para];
    final _InfoCobro? info = _info[x.para];
    final bool transferencia = info != null && info.sabe && info.forma == 'transferencia';
    final bool efectivo = info != null && info.sabe && info.forma == 'efectivo';
    final bool sinDecir = info != null && info.sabe && info.forma == null;
    final String telefonoDe = sanesReales.telefonoDeFila(x.para);
    final Widget? pie = cubre != null
            ? null
            : listo
            ? BotonVerRecibo(pagoId: _idDeMiPago(x.para))
            : propio
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton(
                      onPressed: _ocupadoCon != null ? null : () => _anotar(x),
                      child: _ocupadoCon == x.para
                          ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Enviando')))
                          : Text(tr('Anotar entregada')),
                    ),
                  )
            : esperando
                ? (_enviados.containsKey(x.para) || _rutaDelEnviado(x.para) != null
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          // Los bytes si se acaba de mandar; si se volvió a entrar, la captura guardada.
                          onPressed: () => verComprobanteReal(context,
                              nombre: tr('a {nombre}', {'nombre': x.nombre}),
                              bytes: _enviados[x.para],
                              ruta: _enviados.containsKey(x.para) ? null : _rutaDelEnviado(x.para)),
                          child: Text(tr('Ver comprobante')),
                        ),
                      )
                    : null)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (transferencia) ...<Widget>[
                        Text(tr('Cobra por transferencia'), style: t.textTheme.titleSmall),
                        if (cuenta != null) _cuenta(t, cuenta, monto: x.monto),
                      ] else if (efectivo)
                        Text(tr('Cobra en efectivo: entrégale el dinero y avísale aquí para que confirme.'),
                            style: t.textTheme.bodyMedium)
                      else if (sinDecir) ...<Widget>[
                        Text(tr('{nombre} todavía no ha dicho cómo va a cobrar.', {'nombre': x.nombre}), style: t.textTheme.bodyMedium),
                        if (telefonoDe.isNotEmpty)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () => abrirEnlaceUnaVez(urlWhatsApp(telefonoDe,
                                  texto: mensajeFormaDeCobro(
                                      aviso: tr('Hola {nombre}, ¿cómo vas a cobrar en {v1}? '
                                          'Dímelo en MiSan para saber cómo pagarte.', {'nombre': x.nombre, 'v1': sanPorId(widget.args.sanId)?.nombre ?? tr('el san')}),
                                      enlace: enlaceDeLaApp('sanes')))),
                              child: Text(tr('Avisarle por WhatsApp')),
                            ),
                          ),
                        if (cuenta != null) _cuenta(t, cuenta, monto: x.monto),
                      ] else if (cuenta != null)
                        _cuenta(t, cuenta, monto: x.monto)
                      else
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(onPressed: () => _verCuenta(x.para), child: Text(tr('Ver su cuenta'))),
                        ),
                      if (!efectivo) ...<Widget>[
                        const SizedBox(height: 8),
                        AdjuntoComprobante(
                          nombre: x.nombre,
                          bytes: _comprobantes[x.para],
                          habilitado: _ocupadoCon == null,
                          alCambiar: (Uint8List? b) => setState(() {
                            if (b == null) {
                              _comprobantes.remove(x.para);
                            } else {
                              _comprobantes[x.para] = b;
                            }
                          }),
                        ),
                      ],
                      if (!enBarra) ...<Widget>[
                        const SizedBox(height: 8),
                        _accionDePago(t, x),
                      ],
                    ],
                  );
    // En computadora (panel de Pagos): «Para …» con sus iniciales arriba y lo demás a todo el ancho del panel.
    if (widget.enPanel) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: context.col.borde))),
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  children: <Widget>[
                    Iniciales(inicialesDe(x.nombre), tam: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(tr('Para {nombre}', {'nombre': x.nombre}), style: t.textTheme.titleMedium),
                          Text(linea, style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (pie != null) Padding(padding: const EdgeInsets.only(top: 12), child: pie),
          ],
        ),
      );
    }
    // En el teléfono (maqueta `pagar-claro.png`): «1 · Envíaselo a …» con la persona y cómo cobra en una tarjeta; el
    // comprobante va aparte, en «2 · Adjunta el comprobante».
    final bool pasos = _porMandar(x) && !efectivo;
    final Widget tarjeta = Tarjeta(
      margen: EdgeInsets.zero,
      hijos: <Widget>[
        Fila(
          alinearArriba: true,
          inicio: Iniciales(inicialesDe(x.nombre), tam: 40),
          titulo: tr('Para {nombre}', {'nombre': x.nombre}),
          subtitulo: linea,
          pie: pasos ? _datosDeCobro(t, x) : pie,
        ),
      ],
    );
    if (!pasos) return Padding(padding: const EdgeInsets.only(top: 16), child: tarjeta);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        EtiquetaSeccion(tr('1 · Envíaselo a {nombre}', {'nombre': x.nombre}), margen: const EdgeInsets.fromLTRB(4, 20, 0, 8)),
        tarjeta,
        EtiquetaSeccion(tr('2 · Adjunta el comprobante'), margen: const EdgeInsets.fromLTRB(4, 18, 0, 8)),
        AdjuntoComprobante(
          nombre: x.nombre,
          bytes: _comprobantes[x.para],
          habilitado: _ocupadoCon == null,
          alCambiar: (Uint8List? b) => setState(() {
            if (b == null) {
              _comprobantes.remove(x.para);
            } else {
              _comprobantes[x.para] = b;
            }
          }),
        ),
        if (!enBarra) ...<Widget>[
          const SizedBox(height: 12),
          _accionDePago(t, x),
        ],
      ],
    );
  }

  /// Cómo cobra la persona a la que le pago (teléfono, dentro de su tarjeta): por transferencia con su cuenta,
  /// sin decir todavía (con «Avisarle por WhatsApp») o «Ver su cuenta». El comprobante y el botón van aparte.
  Widget _datosDeCobro(ThemeData t, MiPagoDeFecha x) {
    final Map<String, Object?>? cuenta = _cuentas[x.para];
    final _InfoCobro? info = _info[x.para];
    final bool transferencia = info != null && info.sabe && info.forma == 'transferencia';
    final bool sinDecir = info != null && info.sabe && info.forma == null;
    final String telefonoDe = sanesReales.telefonoDeFila(x.para);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (transferencia) ...<Widget>[
          Text(tr('Cobra por transferencia'), style: t.textTheme.titleSmall),
          if (cuenta != null) _cuenta(t, cuenta, monto: x.monto),
        ] else if (sinDecir) ...<Widget>[
          Text(tr('{nombre} todavía no ha dicho cómo va a cobrar.', {'nombre': x.nombre}), style: t.textTheme.bodyMedium),
          if (telefonoDe.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: estiloEnlace(context),
                onPressed: () => abrirEnlaceUnaVez(urlWhatsApp(telefonoDe,
                    texto: mensajeFormaDeCobro(
                        aviso: tr('Hola {nombre}, ¿cómo vas a cobrar en {v1}? '
                            'Dímelo en MiSan para saber cómo pagarte.', {'nombre': x.nombre, 'v1': sanPorId(widget.args.sanId)?.nombre ?? tr('el san')}),
                        enlace: enlaceDeLaApp('sanes')))),
                child: Text(tr('Avisarle por WhatsApp')),
              ),
            ),
          if (cuenta != null) _cuenta(t, cuenta, monto: x.monto),
        ] else if (cuenta != null)
          _cuenta(t, cuenta, monto: x.monto)
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: estiloEnlace(context),
              onPressed: () => _verCuenta(x.para),
              child: Text(tr('Ver su cuenta')),
            ),
          ),
      ],
    );
  }
}

/// La tarjeta de un pago por confirmar: «Ver comprobante» (o «Sin comprobante»), la franja de comprobante repetido
/// y «Me llegó» / «No llegó» con sus confirmaciones. La usan «Confirmar pagos» y la hoja «Detalle de tu cobro».
/// Solo se ocupa SU pago; al terminar llama a [alTerminar].
class RevisarPagoTarjeta extends StatefulWidget {
  const RevisarPagoTarjeta({
    super.key,
    required this.pago,
    required this.nombre,
    this.repetidoDonde,
    this.comprobante,
    this.alTerminar,
    this.conSinComprobante = false,
  });

  final PagoReal pago;
  final String nombre;

  /// Dónde se usó antes el mismo comprobante (nulo si no se repite).
  final String? repetidoDonde;

  /// La captura guardada; si no se da, la del pago.
  final String? comprobante;
  final VoidCallback? alTerminar;
  final bool conSinComprobante;

  @override
  State<RevisarPagoTarjeta> createState() => _EstadoRevisarPagoTarjeta();
}

class _EstadoRevisarPagoTarjeta extends State<RevisarPagoTarjeta> {
  bool _ocupado = false;

  /// Un importe del san de este pago.
  String _dinero(int n) => dineroDe(sanesReales.libro.sanDeFecha(widget.pago.fechaId), n);

  Future<void> _revisar(bool llego) async {
    final PagoReal p = widget.pago;
    final String nombre = widget.nombre;
    if (_ocupado) return;
    if (llego && widget.repetidoDonde != null) {
      final bool? si = await showDialog<bool>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          title: Text(tr('Este comprobante ya se usó en otro pago. ¿Ya viste los {dinero} de {nombre} en tu banco?', {'dinero': _dinero(p.monto), 'nombre': nombre})),
          actions: <Widget>[
            TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Volver'))),
            FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('Sí, me llegó'))),
          ],
        ),
      );
      if (si != true || !mounted || _ocupado) return;
    }
    if (!llego) {
      final bool? si = await showDialog<bool>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          title: Text(tr('¿No te llegó el pago de {nombre}?', {'nombre': nombre})),
          content: Text(tr('Le avisamos para que lo revise.')),
          actions: <Widget>[
            TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Cancelar'))),
            FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('No llegó'))),
          ],
        ),
      );
      if (si != true || !mounted || _ocupado) return;
    }
    setState(() => _ocupado = true);
    try {
      await revisarPagoReal(p, llego);
      if (mounted) {
        if (llego && reciboDe(p.id) != null) {
          // Quien cobra puede mandar el recibo en el acto.
          avisar(context, tr('Confirmado'), accion: tr('Enviar recibo'), alTocar: () {
            final BuildContext? raiz = claveNavegador.currentContext;
            if (raiz != null) mostrarRecibo(raiz, p.id);
          });
        } else {
          avisar(context, llego ? tr('Confirmado') : conPunto(tr('Listo: le avisamos a {nombre}', {'nombre': nombre})));
        }
      }
      widget.alTerminar?.call();
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// El visor del comprobante con lo que hace falta para decidir ahí mismo: de quién es, la cuota y lo esperado,
  /// y «No me llegó» / «Me llegó» (con el aviso de repetido, los dos con borde).
  void _verComprobante(String ruta) {
    final DateTime? dia = sanesReales.libro.diaDeFecha(widget.pago.fechaId);
    verComprobanteReal(
      context,
      nombre: widget.nombre,
      ruta: ruta,
      detalle: dia == null
          ? tr('{nombre} · {dinero} esperados', {'nombre': widget.nombre, 'dinero': _dinero(widget.pago.monto)})
          : tr('{nombre} · cuota del {fechaCorta} · {dinero} esperados', {'nombre': widget.nombre, 'fechaCorta': fechaCorta(dia), 'dinero': _dinero(widget.pago.monto)}),
      alLlegar: () => _revisar(true),
      alNoLlegar: () => _revisar(false),
      pesoIgual: widget.repetidoDonde != null,
    );
  }

  /// Franja de aviso (ámbar del tema, no el rojo de error) arriba de los botones.
  Widget _franjaRepetido(BuildContext context, String donde) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan col = context.col;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Color.alphaBlend(col.acento.withAlpha(64), col.tarjeta),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.warning_amber_rounded, size: 20, color: col.tinta),
          const SizedBox(width: 8),
          Expanded(child: Text(textoComprobanteRepetido(donde), style: t.textTheme.bodyMedium!.copyWith(color: col.tinta))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? ruta = widget.comprobante ?? widget.pago.comprobante;
    if (widget.repetidoDonde != null) {
      // Con el aviso de repetido el diseño no empuja a confirmar: «Ver comprobante» es lo principal y
      // «Me llegó» y «No llegó» pesan igual (borde, mismo tamaño).
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _franjaRepetido(context, widget.repetidoDonde!),
          if (ruta != null && ruta.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FilledButton(
                onPressed: () => _verComprobante(ruta),
                child: Text(tr('Ver comprobante')),
              ),
            )
          else if (widget.conSinComprobante)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(tr('Sin comprobante'), style: Theme.of(context).textTheme.bodyMedium),
            ),
          if (_ocupado)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Enviando'))),
              ),
            )
          else
            Row(
              children: <Widget>[
                Expanded(child: OutlinedButton(onPressed: () => _revisar(true), child: Text(tr('Me llegó')))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(onPressed: () => _revisar(false), child: Text(tr('No me llegó')))),
              ],
            ),
        ],
      );
    }
    // «Ver comprobante» a lo ancho y, debajo, «No me llegó» (borde) y «Me llegó» (lleno), del mismo tamaño.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (ruta != null && ruta.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: TextButton(
                style: TextButton.styleFrom(foregroundColor: context.col.secundario),
                onPressed: () => _verComprobante(ruta),
                child: Text(tr('Ver comprobante'))),
          )
        else if (widget.conSinComprobante)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(tr('Sin comprobante'), style: Theme.of(context).textTheme.bodyMedium),
          ),
        if (_ocupado)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Enviando')))),
          )
        else
          Row(
            children: <Widget>[
              Expanded(child: OutlinedButton(onPressed: () => _revisar(false), child: Text(tr('No me llegó')))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton(onPressed: () => _revisar(true), child: Text(tr('Me llegó')))),
            ],
          ),
      ],
    );
  }
}

/// «Confirmar pagos» en la versión conectada: quien recibe ve lo que le enviaron, abre el
/// comprobante y dice «Me llegó» o «No llegó» (`revisar_pago`).
class PantallaConfirmarReal extends StatefulWidget {
  const PantallaConfirmarReal({super.key});

  @override
  State<PantallaConfirmarReal> createState() => _EstadoConfirmarReal();
}

class _EstadoConfirmarReal extends State<PantallaConfirmarReal> {
  /// Pagos cuyo comprobante ya se usó en otro (id → dónde). Vacío si el servidor no lo sabe decir.
  Map<String, String> _repetidos = const <String, String>{};

  @override
  void initState() {
    super.initState();
    cargarSiFalta(this);
    _leerRepetidos();
  }

  Future<void> _leerRepetidos() async {
    try {
      final Map<String, String> r = await pagosRepetidosReal();
      if (mounted) setState(() => _repetidos = r);
    } on ErrorDeServidor {
      // Sin la sesión no hay nada que enseñar; las pantallas llevan a Entrar.
    }
  }


  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sanesReales,
      builder: (BuildContext context, Widget? _) {
        final LibroReal l = sanesReales.libro;
        final List<PagoReal> lista = l.porConfirmar();
        final Widget? espera = esperaDeCarga();
        return Scaffold(
          appBar: AppBar(title: Text(tr('Confirmar pagos')), leading: BotonVolver('/pagos')),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              if (espera != null)
                espera
              else if (lista.isEmpty)
                Grupo(hijos: <Widget>[
                  Fila(titulo: tr('No tienes pagos por confirmar'), subtitulo: tr('Cuando alguien te pague, sale aquí.')),
                ])
              else
                for (final PagoReal p in lista)
                  Grupo(hijos: <Widget>[
                    Fila(
                      titulo: p.tipo == 'ganancia'
                          ? tr('Comisión de tu san {v1}: {nombreDe} te envió {dineroDe}', {'v1': sanPorId(l.sanDeFecha(p.fechaId) ?? '')?.nombre ?? '', 'nombreDe': l.nombreDe(p.de), 'dineroDe': dineroDe(l.sanDeFecha(p.fechaId), p.monto)})
                          : '${l.nombreDe(p.de)} · ${dineroDe(l.sanDeFecha(p.fechaId), p.monto)}',
                      tituloFuerte: true,
                      subtitulo: <String>[
                        sanPorId(l.sanDeFecha(p.fechaId) ?? '')?.nombre ?? '',
                        if (l.diaDeFecha(p.fechaId) != null) tr('cuota del {fecha}', {'fecha': _fecha(l.diaDeFecha(p.fechaId)!)}),
                        if (p.tipo == 'devolucion') tr('devolución'),
                      ].where((String x) => x.isNotEmpty).join(' · '),
                      pie: RevisarPagoTarjeta(
                        key: ValueKey<String>(p.id),
                        pago: p,
                        nombre: l.nombreDe(p.de),
                        repetidoDonde: _repetidos[p.id],
                        alTerminar: _leerRepetidos,
                      ),
                    ),
                  ]),
            ],
          ),
        );
      },
    );
  }
}

/// Mi cuenta de cobro en la versión conectada: la MISMA pantalla de la maqueta, con lo que
/// trae el servidor y guardando allá.
class PantallaCuentaReal extends StatefulWidget {
  const PantallaCuentaReal({super.key});

  @override
  State<PantallaCuentaReal> createState() => _EstadoCuentaReal();
}

class _EstadoCuentaReal extends State<PantallaCuentaReal> {
  bool _cargando = true;
  String? _error;
  CuentaCobro? _cuenta;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final Map<String, Object?>? f = await miCuentaReal();
      if (!mounted) return;
      final String doc = '${f?['documento'] ?? ''}';
      final bool cedula = RegExp(r'^[0-9]{11}$').hasMatch(doc) || doc.isEmpty;
      setState(() {
        _cuenta = CuentaCobro(
          banco: '${f?['banco'] ?? ''}',
          tipo: f?['tipo'] == 'corriente' ? 'Corriente' : 'Ahorro', // idiomas: no
          numero: '${f?['numero'] ?? ''}',
          titular: '${f?['titular'] ?? (sanesReales.persona?.nombreCompleto ?? '')}',
          tipoDocumento: cedula ? TipoDocumento.cedula : TipoDocumento.pasaporte,
          documento: doc,
        );
        _cargando = false;
      });
    } on ErrorDeServidor catch (e) {
      if (mounted) {
        setState(() {
          _error = e.sesionVencida ? null : e.mensaje;
          _cargando = false;
        });
      }
    }
  }

  static Future<void> _guardar(CuentaCobro c) => guardarMiCuentaReal(<String, Object?>{
        'banco': c.banco,
        'tipo': c.tipo == 'Corriente' ? 'corriente' : 'ahorro',
        'numero': c.numero,
        'titular': c.titular,
        'documento': c.documento,
      });

  @override
  Widget build(BuildContext context) {
    final CuentaCobro? c = _cuenta;
    if (c != null) return PantallaCuenta(inicial: c, alGuardar: _guardar);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Cuenta de cobro')), leading: BotonVolver('/perfil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: <Widget>[
          if (_cargando) Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))),
          if (_error != null) ...<Widget>[
            ErrorConIcono(_error!),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(onPressed: _leer, child: Text(tr('Reintentar'))),
            ),
          ],
        ],
      ),
    );
  }
}

/// «Ahora» del san en la versión conectada (F46: antes «Este mes»): cómo va cada quien en la próxima fecha (y lo
/// atrasado de antes), con las cifras de `estado_cuotas`. Quien solo participa ve lo suyo.
class CuotasDeFechaReal extends StatelessWidget {
  const CuotasDeFechaReal({
    super.key,
    required this.san,
    this.conFecha = true,
    this.conAtrasadas = true,
    this.incrustada = false,
  });

  final San san;

  /// En computadora «Cuotas del …» y «Atrasadas» van en columnas distintas, dentro de la página (sin desplazarse
  /// solas); en teléfono, las dos en la misma lista.
  final bool conFecha;
  final bool conAtrasadas;
  final bool incrustada;

  ListView _lista(List<Widget> hijos, {EdgeInsets? padding}) => ListView(
        shrinkWrap: incrustada,
        physics: incrustada ? const NeverScrollableScrollPhysics() : null,
        padding: padding,
        children: hijos,
      );

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    // La persona de la sesión en el modelo (dentro, «yo» es mi fila del servidor).
    final Miembro sanYo = yo;
    return ListenableBuilder(
      listenable: sanesReales,
      builder: (BuildContext context, Widget? _) {
        final Widget? espera = esperaDeCarga();
        if (espera != null) return conFecha ? _lista(<Widget>[espera]) : const SizedBox.shrink();
        final LibroReal l = sanesReales.libro;
        final List<Map<String, Object?>> fechas = <Map<String, Object?>>[
          for (final Map<String, Object?> f in l.fechas)
            if ('${f['san_id']}' == san.id) f,
        ]..sort((Map<String, Object?> a, Map<String, Object?> b) =>
            ((a['n'] as num?) ?? 0).compareTo((b['n'] as num?) ?? 0));
        if (fechas.isEmpty) {
          if (!conFecha) return const SizedBox.shrink();
          return _lista(<Widget>[
            Grupo(hijos: <Widget>[
              Fila(titulo: tr('Todavía no hay fechas'), subtitulo: tr('Las cuotas salen cuando el san tenga fechas.')),
            ]),
          ]);
        }
        // La fecha que sigue es la de la ronda (F3): en un san pasado a MiSan, una fecha ya entregada no es «ahora».
        final int siguiente = indiceDeLaProxima(san);
        final int i = (siguiente >= 0 ? siguiente : san.proximaFecha).clamp(0, fechas.length - 1).toInt();
        final String fechaId = '${fechas[i]['id']}';
        final bool organiza = puedeOrganizar(san);
        final String? yo = l.miFila(san.id);
        bool ver(CuotaReal c) => organiza || c.miembroId == yo;
        final List<CuotaReal> deLaFecha = <CuotaReal>[
          for (final CuotaReal c in l.cuotas)
            if (c.fechaId == fechaId && c.debe > 0 && ver(c)) c,
        ];
        final List<CuotaReal> atrasadas = <CuotaReal>[
          for (final CuotaReal c in l.cuotas)
            if (c.sanId == san.id && c.n < i + 1 && !c.alDia && c.debe > 0 && ver(c)) c,
        ];
        // F17: la cuota atrasada dice de qué fecha es y cuánto lleva; si es de antes de MiSan, de dónde viene (sin
        // contar días).
        String lineaAtraso(CuotaReal c) => esDeudaDeAntes(c)
            ? tr('Cuota del {fechaCorta} · {enMinuscula}', {'fechaCorta': fechaCorta(c.fecha), 'enMinuscula': enMinuscula(textoDeudaDeAntes(san.id))})
            : tr('Cuota del {fechaCorta} · {textoAtraso}', {'fechaCorta': fechaCorta(c.fecha), 'textoAtraso': textoAtraso(c.fecha, hoy).toLowerCase()});
        // F50/F52: el estado va bajo el nombre y el monto a la derecha; quien ya envió no «debe».
        String estadoDe(CuotaReal c) => c.alDia
            ? tr('Al día')
            : (c.enviado > 0 && c.confirmado == 0 ? tr('Envió {dinero} · falta confirmar', {'dinero': san.dinero(c.enviado)}) : (c.enviado > 0 ? tr('Por confirmar') : tr('Falta')));
        // Lo que va después del estado (confirmado, enviado, cubierto, quién lo anotó).
        List<String> detalleDe(CuotaReal c) => <String>[
              if (c.confirmado > 0 && !c.alDia) tr('confirmado {dinero}', {'dinero': san.dinero(c.confirmado)}),
              if (c.enviado > 0 && c.confirmado > 0) tr('enviado {dinero}', {'dinero': san.dinero(c.enviado)}),
              if (c.cubierto > 0) tr('cubierto {dinero}', {'dinero': san.dinero(c.cubierto)}),
              for (final PagoReal p in l.pagos)
                if (p.fechaId == c.fechaId && p.de == c.miembroId && p.anotadoPor != null)
                  p.antesDeMisan
                      ? textoPagadoAntes
                      : l.esSinAppFila(p.de)
                          ? tr('Anotado por {nombreDeQuienAnoto}', {'nombreDeQuienAnoto': l.nombreDeQuienAnoto(p)})
                          : tr('Confirmado por {nombreDeQuienAnoto} (por {nombreDe})', {'nombreDeQuienAnoto': l.nombreDeQuienAnoto(p), 'nombreDe': l.nombreDe(p.para)}),
            ];
        // En computadora: una fila compacta sobre el fondo (iniciales, nombre, estado con su punto, monto a la derecha
        // y la acción en la misma fila si es «Pagar mi cuota»; si es un enlace largo, en su línea bajo el estado).
        Widget compacta(CuotaReal c, {bool atrasada = false}) {
          final ColoresMiSan k = context.col;
          final Widget? boton = _botonDe(c, organiza, yo, san, context);
          final Color punto = c.alDia ? k.contorno : (c.enviado > 0 ? k.pendiente : k.secundario);
          return Semantics(
            container: true,
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: k.borde))),
              child: LayoutBuilder(builder: (BuildContext context, BoxConstraints cs) {
                // «Pagar mi cuota» va en la misma fila si cabe con el nombre; en una columna angosta, bajo el estado.
                final bool enLinea = boton != null && c.miembroId == yo && cs.maxWidth >= 380;
                return Row(
                children: <Widget>[
                  Iniciales(inicialesDe(c.nombre), tam: 34),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(c.miembroId == yo ? tr('Tú') : c.nombre,
                            style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Container(
                                  width: 7, height: 7, decoration: BoxDecoration(color: punto, shape: BoxShape.circle)),
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                <String>[estadoDe(c), ...detalleDe(c)].join(' · '),
                                style: t.textTheme.bodyMedium!.copyWith(fontSize: 13, color: punto == k.contorno ? k.tintaSuave : punto, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                        if (atrasada)
                          Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(Icons.schedule_rounded, size: 15, color: k.error),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                lineaAtraso(c),
                                style: t.textTheme.bodyMedium!
                                    .copyWith(fontSize: 13, color: k.error, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ]),
                        if (boton != null && !enLinea) boton,
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    san.dinero(c.debe),
                    softWrap: false,
                    style: t.textTheme.bodyMedium!.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]),
                  ),
                  if (enLinea) ...<Widget>[const SizedBox(width: 10), boton],
                ],
              );
              }),
            ),
          );
        }

        // Título de cada bloque en computadora: sin caja, en tinta suave.
        Widget tituloCompacto(String texto) => Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 2),
              child: Semantics(
                header: true,
                child: Text(texto,
                    style: t.textTheme.titleSmall!.copyWith(color: context.col.tintaSuave)),
              ),
            );
        // F45: en el teléfono, las mismas iniciales que en la computadora.
        Widget fila(CuotaReal c, {bool atrasada = false}) => incrustada ? compacta(c, atrasada: atrasada) : Fila(
              inicio: Iniciales(inicialesDe(c.nombre), tam: 34),
              alinearArriba: atrasada || _botonDe(c, organiza, yo, san, context) != null,
              titulo: c.miembroId == yo ? tr('Tú') : c.nombre,
              subtitulo: <String>[
                estadoDe(c),
                if (c.confirmado > 0 && !c.alDia) tr('confirmado {dinero}', {'dinero': san.dinero(c.confirmado)}),
                if (c.enviado > 0 && c.confirmado > 0) tr('enviado {dinero}', {'dinero': san.dinero(c.enviado)}),
                if (c.cubierto > 0) tr('cubierto {dinero}', {'dinero': san.dinero(c.cubierto)}),
                for (final PagoReal p in l.pagos)
                  if (p.fechaId == c.fechaId && p.de == c.miembroId && p.anotadoPor != null)
                    p.antesDeMisan
                        ? textoPagadoAntes
                        : l.esSinAppFila(p.de)
                            ? tr('Anotado por {nombreDeQuienAnoto}', {'nombreDeQuienAnoto': l.nombreDeQuienAnoto(p)})
                            : tr('Confirmado por {nombreDeQuienAnoto} (por {nombreDe})', {'nombreDeQuienAnoto': l.nombreDeQuienAnoto(p), 'nombreDe': l.nombreDe(p.para)}),
              ].join(' · '),
              fin: Text(
                san.dinero(c.debe),
                style: t.textTheme.bodyMedium!.copyWith(
                    fontWeight: FontWeight.w600, fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]),
              ),
              pie: atrasada ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.schedule_rounded, size: 16, color: context.col.error),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      lineaAtraso(c),
                      style: t.textTheme.bodyMedium!.copyWith(color: context.col.error, fontWeight: FontWeight.w600),
                    ),
                  ),
                ]),
                if (_botonDe(c, organiza, yo, san, context) != null) _botonDe(c, organiza, yo, san, context)!,
              ]) : _botonDe(c, organiza, yo, san, context),
            );
        if (!conFecha && (!conAtrasadas || atrasadas.isEmpty)) return const SizedBox.shrink();
        // F44: la fecha de título y, en su propia línea, quién cobra («Cobra Esteban R.»): el nombre no se parte.
        final String tituloFecha = tr('Cuotas del {fecha}', {'fecha': _fecha(l.diaDeFecha(fechaId) ?? hoy)});
        final List<String> cobran = <String>[
          if (i < san.cobros.length)
            for (final Cobro x in san.cobros[i]) x.miembro == sanYo ? tr('tú') : x.miembro.corto,
        ];
        final String? quienCobra = cobran.isEmpty
            ? null
            : (cobran.length == 1 && san.cobros[i].first.miembro == sanYo ? tr('Cobras tú') : '${cobran.length == 1 ? tr('Cobra') : tr('Cobran')} ${cobran.join(tr(' y '))}');
        Widget lineaCobra({required bool compacta}) => Padding(
              padding: compacta ? EdgeInsets.zero : const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Text(
                quienCobra ?? '',
                style: t.textTheme.bodyMedium!.copyWith(color: context.col.tintaSuave),
              ),
            );
        if (incrustada) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (conFecha) ...<Widget>[
                if (organiza) _filaReparto(context),
                tituloCompacto(tituloFecha),
                if (quienCobra != null) lineaCobra(compacta: true),
                if (deLaFecha.isEmpty) Fila(titulo: tr('Nadie debe en esta fecha')),
                for (final CuotaReal c in deLaFecha) fila(c),
              ],
              if (conAtrasadas && atrasadas.isNotEmpty) ...<Widget>[
                tituloCompacto(tr('Atrasadas')),
                for (final CuotaReal c in atrasadas) fila(c, atrasada: true),
              ],
            ],
          );
        }
        return _lista(padding: const EdgeInsets.only(bottom: 24), <Widget>[
            if (conFecha) ...<Widget>[
              if (organiza) Grupo(hijos: <Widget>[_filaReparto(context)]),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                child: Semantics(header: true, child: Text(tituloFecha, style: t.textTheme.titleMedium)),
              ),
              if (quienCobra != null) Padding(padding: const EdgeInsets.only(top: 2), child: lineaCobra(compacta: false)),
              Grupo(
                margen: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                sangria: 62,
                hijos: <Widget>[
                  if (deLaFecha.isEmpty) Fila(titulo: tr('Nadie debe en esta fecha')),
                  for (final CuotaReal c in deLaFecha) fila(c),
                ],
              ),
            ],
            if (conAtrasadas && atrasadas.isNotEmpty)
              Grupo(
                titulo: tr('Atrasadas'),
                sangria: 62,
                hijos: <Widget>[for (final CuotaReal c in atrasadas) fila(c, atrasada: true)],
              ),
          ]);
      },
    );
  }

  /// La entrada a «¿Quién le paga a quién?» (solo para quien organiza).
  Widget _filaReparto(BuildContext context) => Fila(
        titulo: tr('¿Quién le paga a quién?'),
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/reparto', arguments: san.id),
      );

  /// El botón de una fila de cuota: «Cubrir la cuota de …» (quien organiza) o «Pagar mi cuota» (la mía).
  Widget? _botonDe(CuotaReal c, bool organiza, String? yo, San san, BuildContext context) {
    if (organiza &&
        c.miembroId != yo &&
        !c.alDia &&
        c.enviado == 0 &&
        c.confirmado == 0 &&
        !c.fecha.isAfter(hoy) &&
        sanesReales.estadoDe[san.id] == 'activo') {
      return _BotonCubrir(cuota: c);
    }
    if (c.miembroId == yo && !c.alDia && sanesReales.estadoDe[san.id] == 'activo') {
      // F72: cada «Pagar» dice de qué fecha es (en «Ahora» puede haber dos: la de la fecha y una atrasada).
      return Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonal(
          onPressed: () =>
              Navigator.of(context).pushNamed('/pagar', arguments: ArgumentosPagarReal(san.id, c.fechaId)),
          child: Text(textoPagarLaDe(c.fecha)),
        ),
      );
    }
    return null;
  }
}

/// Si se abre una pantalla de pagos directo (enlace o recarga), lee los sanes una vez.
void cargarSiFalta(State<StatefulWidget> estado) {
  if (sanesReales.cargado || sanesReales.cargando) return;
  WidgetsBinding.instance.addPostFrameCallback((Duration _) {
    if (estado.mounted && !sanesReales.cargado && !sanesReales.cargando) sanesReales.cargar();
  });
}

/// «Ya le pagué» a quien cubrió mi cuota (`devolver_cubierta`), con comprobante si lo hay.
class _BotonDevolver extends StatefulWidget {
  const _BotonDevolver({required this.cubierta});

  final CubiertaReal cubierta;

  @override
  State<_BotonDevolver> createState() => _EstadoBotonDevolver();
}

class _EstadoBotonDevolver extends State<_BotonDevolver> {
  bool _ocupado = false;
  Uint8List? _comprobante;

  Future<void> _devolver() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await devolverCubiertaReal(widget.cubierta.id, _comprobante);
      if (mounted) avisar(context, tr('Le avisamos a {nombreDe}', {'nombreDe': sanesReales.libro.nombreDe(widget.cubierta.cubre)}));
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          CuentaParaDevolver(
              nombre: sanesReales.libro.nombreDe(widget.cubierta.cubre), cubierta: widget.cubierta.id),
          _botones(),
        ],
      );

  Widget _botones() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AdjuntoComprobante(
            nombre: sanesReales.libro.nombreDe(widget.cubierta.cubre),
            bytes: _comprobante,
            habilitado: !_ocupado,
            alCambiar: (Uint8List? b) => setState(() => _comprobante = b),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: _ocupado ? null : _devolver,
            child: Text(tr('Ya le pagué')),
          ),
        ],
      );
}

/// «La cubro yo» (solo quien organiza): pregunta y llama `cubrir_cuota` una vez.
class _BotonCubrir extends StatefulWidget {
  const _BotonCubrir({required this.cuota});

  final CuotaReal cuota;

  @override
  State<_BotonCubrir> createState() => _EstadoBotonCubrir();
}

class _EstadoBotonCubrir extends State<_BotonCubrir> {
  bool _ocupado = false;

  Future<void> _cubrir() async {
    if (_ocupado) return;
    final CuotaReal c = widget.cuota;
    _ocupado = true;
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        title: Text(tr('¿Cubres la cuota de {nombre}?', {'nombre': c.nombre})),
        content: Text(tr('Le pagas tú {dineroDe} a quien cobra y {nombre} te lo devuelve a ti.', {'dineroDe': dineroDe(c.sanId, c.montoAPagar), 'nombre': c.nombre})),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Cancelar'))),
          FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('Sí, la cubro yo'))),
        ],
      ),
    );
    if (si != true || !mounted) {
      _ocupado = false;
      return;
    }
    setState(() {});
    try {
      await cubrirCuotaReal(c.fechaId, c.miembroId);
      if (mounted) avisar(context, tr('Cubriste la cuota de {nombre} del {fechaSinDia}.', {'nombre': c.nombre, 'fechaSinDia': fechaSinDia(c.fecha)}));
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    } finally {
      _ocupado = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        // El botón dice el resultado y con quién (antes «La cubro yo» no decía si era cobrarle o pagar por la persona).
        child: TextButton(onPressed: _ocupado ? null : _cubrir, child: Text(tr('Cubrir la cuota de {nombre}', {'nombre': widget.cuota.nombre}))),
      );
}

/// Mientras los sanes no se han leído: el indicador de carga (o el error con «Reintentar»), nunca un
/// «no hay nada» falso. Nulo si ya se leyeron.
Widget? esperaDeCarga() {
  if (sanesReales.cargado) return null;
  final String? e = sanesReales.error;
  if (e != null && !sanesReales.cargando) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ErrorConIcono(e),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => sanesReales.cargar(), child: Text(tr('Reintentar'))),
        ],
      ),
    );
  }
  return Padding(
    padding: const EdgeInsets.all(32),
    child: Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))),
  );
}

/// La posición (desde 0) de la fecha [fechaId] entre las de [sanId], o -1 si no está.
int _indiceDeFecha(String sanId, String fechaId) {
  for (int i = 0; i < 400; i++) {
    final String? f = fechaIdReal(sanId, i);
    if (f == null) return -1;
    if (f == fechaId) return i;
  }
  return -1;
}

/// El id de la fecha número [indice] (desde 0) de [sanId], en el orden del servidor.
String? fechaIdReal(String sanId, int indice) {
  final List<Map<String, Object?>> fechas = <Map<String, Object?>>[
    for (final Map<String, Object?> f in sanesReales.libro.fechas)
      if ('${f['san_id']}' == sanId) f,
  ]..sort((Map<String, Object?> a, Map<String, Object?> b) =>
      ((a['n'] as num?) ?? 0).compareTo((b['n'] as num?) ?? 0));
  return indice >= 0 && indice < fechas.length ? '${fechas[indice]['id']}' : null;
}

/// La fila de `estado_cuotas` de [m] en la fecha [indice] de [san], o nula si el servidor no la da.
CuotaReal? cuotaRealDe(San san, int indice, Miembro m) {
  final String? fila = sanesReales.filaDe[san.id]?[m.id];
  final String? fecha = fechaIdReal(san.id, indice);
  if (fila == null || fecha == null) return null;
  return sanesReales.libro.cuota(fecha, fila);
}

/// Lo que [m] pone por fecha según el servidor (`cuota_propia`), o nulo si no lo da.
int? cuotaPorFechaReal(San san, Miembro m) {
  final String? fila = sanesReales.filaDe[san.id]?[m.id];
  if (fila == null) return null;
  for (final CuotaReal c in sanesReales.libro.cuotas) {
    if (c.miembroId == fila && c.sanId == san.id) return c.cuotaPropia;
  }
  return null;
}

/// Una cifra del servidor, o «—» si no la da.
/// Un importe que puede no haber llegado del servidor («—»).
String dineroOGuion(int? v, {required Moneda moneda}) => v == null ? '—' : moneda.escribe(v);

/// Mi turno en Cobros: lee `lo_que_te_llega` (recibido y por confirmar) y deja pintar a quien lo usa.
class LineaLoQueTeLlega extends StatefulWidget {
  const LineaLoQueTeLlega({super.key, required this.san, required this.indice, required this.miembro, required this.construir});

  final San san;
  final int indice;
  final Miembro miembro;

  /// Pinta lo que dice el servidor (nulo mientras no llega o si no lo da).
  final Widget Function(({int neto, int ganancia, int? recibido, int? porConfirmar})? llega) construir;

  @override
  State<LineaLoQueTeLlega> createState() => _EstadoLineaLoQueTeLlega();
}

class _EstadoLineaLoQueTeLlega extends State<LineaLoQueTeLlega> {
  ({int neto, int ganancia, int? recibido, int? porConfirmar})? _llega;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) => _leer());
  }

  Future<void> _leer() async {
    final String? fecha = fechaIdReal(widget.san.id, widget.indice);
    final String? fila = sanesReales.filaDe[widget.san.id]?[widget.miembro.id];
    if (fecha == null || fila == null) return;
    try {
      final ({int neto, int ganancia, int? recibido, int? porConfirmar})? r = await loQueTeLlegaReal(fecha, fila);
      if (mounted) setState(() => _llega = r);
    } on ErrorDeServidor {
      // Es un dato de más: si no llega, la línea no se enseña.
    }
  }

  @override
  Widget build(BuildContext context) => widget.construir(_llega);
}

/// «Tu comisión» de quien organiza con las cifras del servidor: la suma de `ganancia` de las filas de
/// `estado_cuotas` del san, lo que ya me entregaron (pagos tipo comisión CONFIRMADOS) y lo pendiente de las
/// fechas que ya llegaron. Nula si no toca enseñarla.
///
/// F7 (0.41.0): nunca dice «RD\$0» si el san tiene comisión. Si todo pasa por quien organiza («A mí, y yo entrego»),
/// el servidor no anota comisión por cobro: se descuenta al entregar, y así se dice («Tu comisión: 5 % de cada entrega
/// (RD\$300). La descuentas al entregar.»).
String? lineaTuComisionReal(San san) {
  if (san.gananciaPct == 0 || san.seRifa || !puedeOrganizar(san)) return null;
  final Miembro org = san.organizadora;
  final List<Participacion> otros = <Participacion>[
    for (final Participacion p in san.participaciones)
      if (p.miembro != org) p,
  ];
  final bool algunoPorTi = otros.any((Participacion p) => san.recibeViaDe(p.miembro) == PagoVia.organizadora);
  final bool todosPorTi = otros.isNotEmpty && otros.every((Participacion p) => san.recibeViaDe(p.miembro) == PagoVia.organizadora);
  final int porEntrega = san.gananciaDe(san.entrega);
  final String alEntregar = textoComisionAlEntregar(pct: san.gananciaPct, porEntrega: porEntrega, moneda: san.moneda);
  if (todosPorTi) return alEntregar;
  final List<CuotaReal> filas = <CuotaReal>[
    for (final CuotaReal c in sanesReales.libro.cuotas)
      if (c.sanId == san.id) c,
  ];
  int total = 0;
  int llegadas = 0;
  bool pasoAlguna = false;
  final DateTime h = hoy;
  final Set<String> fechasDelSan = <String>{};
  final Set<int> montosPorCobro = <int>{};
  final Set<DateTime> vencidas = <DateTime>{};
  for (final CuotaReal c in filas) {
    total += c.ganancia;
    fechasDelSan.add(c.fechaId);
    if (c.ganancia > 0) montosPorCobro.add(c.ganancia);
    if (!c.fecha.isAfter(h)) {
      pasoAlguna = true;
      llegadas += c.ganancia;
      if (c.ganancia > 0) vencidas.add(c.fecha);
    }
  }
  // Sin filas (o sin comisión anotada en ellas) no se inventa un cero: se dice el porcentaje.
  if (total <= 0) return algunoPorTi ? alEntregar : tr('Tu comisión: {comisionPct} % de cada entrega.', {'comisionPct': san.gananciaPct});
  final List<DateTime> fechasOrden = vencidas.toList()..sort();
  int entregado = 0;
  for (final PagoReal p in sanesReales.libro.pagos) {
    if (p.tipo == 'ganancia' && p.estado == 'confirmado' && fechasDelSan.contains(p.fechaId)) entregado += p.monto;
  }
  final String directo = textoTuComision(
    total: total,
    entregado: entregado,
    vencido: llegadas,
    porCobro: montosPorCobro.length == 1 ? montosPorCobro.first : null,
    fechasVencidas: <String>[for (final DateTime d in fechasOrden) fechaSinDia(d)],
    pasoAlguna: pasoAlguna,
    moneda: san.moneda,
  );
  return algunoPorTi ? tr('{directo} En las entregas que pasan por ti, la descuentas al entregar.', {'directo': directo}) : directo;
}

/// Mis pagos de cuota ya confirmados, del más reciente al más viejo.
List<PagoReal> misPagosConfirmadosReal() {
  final LibroReal l = sanesReales.libro;
  final Set<String> mias = l.misFilas;
  final List<PagoReal> r = <PagoReal>[
    for (final PagoReal p in l.pagos)
      if (p.tipo == 'cuota' && p.estado == 'confirmado' && mias.contains(p.de) && l.sanDeFecha(p.fechaId) != null) p,
  ];
  DateTime cuando(PagoReal p) => p.revisado ?? p.enviado ?? DateTime(2000);
  r.sort((PagoReal a, PagoReal b) => cuando(b).compareTo(cuando(a)));
  return r;
}

/// Los pagos de antes de MiSan de un san (ya estaban pagados cuando el san se pasó a MiSan), del más viejo al más nuevo.
List<PagoReal> pagosDeAntesDe(List<PagoReal> pagos, String sanId) {
  final LibroReal l = sanesReales.libro;
  final List<PagoReal> r = <PagoReal>[
    for (final PagoReal p in pagos)
      if (p.antesDeMisan && l.sanDeFecha(p.fechaId) == sanId) p,
  ];
  DateTime dia(PagoReal p) => l.diaDeFecha(p.fechaId) ?? DateTime(2000);
  r.sort((PagoReal a, PagoReal b) => dia(a).compareTo(dia(b)));
  return r;
}

/// F48: la línea de un grupo de pagos de antes de MiSan: «del 12 nov al 10 dic».
String textoRangoDeAntes(List<PagoReal> pagos) {
  final LibroReal l = sanesReales.libro;
  final List<DateTime> dias = <DateTime>[
    for (final PagoReal p in pagos)
      if (l.diaDeFecha(p.fechaId) != null) l.diaDeFecha(p.fechaId)!,
  ]..sort();
  if (dias.isEmpty) return '';
  if (dias.length == 1) return tr('del {fechaSinDia}', {'fechaSinDia': fechaSinDia(dias.first)});
  return tr('del {fechaSinDia} al {fechaSinDia2}', {'fechaSinDia': fechaSinDia(dias.first), 'fechaSinDia2': fechaSinDia(dias.last)});
}

/// «Ya pagados» en Pagos: lo que ya pagué y me confirmaron, con «Ver recibo». Los últimos 20 y «Ver más». F23: cada
/// pago en la fila de siempre (fecha, san y cómo va, el monto a la derecha). F48: lo pagado antes de MiSan va en una
/// sola fila por san que se abre para ver cada cuota.
class SeccionYaPagados extends StatefulWidget {
  const SeccionYaPagados({super.key});

  @override
  State<SeccionYaPagados> createState() => _EstadoYaPagados();
}

class _EstadoYaPagados extends State<SeccionYaPagados> {
  int _limite = 20;

  /// Los sanes cuyo grupo «de antes de MiSan» está abierto.
  final Set<String> _abiertos = <String>{};

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: sanesReales, builder: (BuildContext context, Widget? _) => _contenido());

  Widget _filaPago(PagoReal p) {
    final LibroReal l = sanesReales.libro;
    final DateTime? dia = l.diaDeFecha(p.fechaId);
    final DateTime? cuando = p.revisado ?? p.enviado;
    return filaDePago(
      context,
      key: ValueKey<String>('pagado-${p.id}'),
      fecha: dia,
      san: sanPorId(l.sanDeFecha(p.fechaId) ?? '')?.nombre ?? '',
      estado: p.antesDeMisan ? textoPagadoAntes : (cuando == null ? tr('Confirmado') : tr('Confirmado el {fechaSinDia}', {'fechaSinDia': fechaSinDia(cuando)})),
      monto: dineroDe(l.sanDeFecha(p.fechaId), p.monto),
      pie: p.antesDeMisan ? null : BotonVerRecibo(pagoId: p.id),
    );
  }

  Widget _contenido() {
    final LibroReal l = sanesReales.libro;
    final List<PagoReal> todos = misPagosConfirmadosReal();
    if (todos.isEmpty) return const SizedBox.shrink();
    final List<PagoReal> ver = todos.length > _limite ? todos.sublist(0, _limite) : todos;
    // Los sanes con más de un pago de antes de MiSan: esos van juntos en una fila (donde saldría el primero).
    final Map<String, List<PagoReal>> deAntes = <String, List<PagoReal>>{};
    for (final PagoReal p in todos) {
      final String? sanId = l.sanDeFecha(p.fechaId);
      if (p.antesDeMisan && sanId != null) deAntes.putIfAbsent(sanId, () => pagosDeAntesDe(todos, sanId));
    }
    deAntes.removeWhere((String _, List<PagoReal> v) => v.length < 2);
    final Set<String> puestos = <String>{};
    final List<Widget> filas = <Widget>[];
    for (final PagoReal p in ver) {
      final String? sanId = l.sanDeFecha(p.fechaId);
      final List<PagoReal>? grupo = sanId == null ? null : deAntes[sanId];
      if (sanId == null || grupo == null || !p.antesDeMisan) {
        filas.add(_filaPago(p));
        continue;
      }
      if (!puestos.add(sanId)) continue;
      final bool abierto = _abiertos.contains(sanId);
      filas.add(filaDePago(
        context,
        key: ValueKey<String>('antes-$sanId'),
        titulo: tr('{grupo} cuotas de antes de MiSan', {'grupo': grupo.length}),
        san: sanPorId(sanId)?.nombre ?? '',
        estado: textoRangoDeAntes(grupo),
        monto: dineroDe(sanId, grupo.fold(0, (int a, PagoReal x) => a + x.monto)),
        pie: Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () => setState(() => abierto ? _abiertos.remove(sanId) : _abiertos.add(sanId)),
            child: Text(abierto ? tr('Ocultar las {grupo}', {'grupo': grupo.length}) : tr('Ver las {grupo}', {'grupo': grupo.length})),
          ),
        ),
      ));
      if (abierto) {
        for (final PagoReal x in grupo) {
          filas.add(_filaPago(x));
        }
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
      EtiquetaSeccion(tr('Ya pagados')),
      Tarjeta(hijos: <Widget>[
        ...filas,
        if (todos.length > _limite) Fila(titulo: tr('Ver más'), alTocar: () => setState(() => _limite += 20)),
      ]),
    ]);
  }
}
