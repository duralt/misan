import 'package:flutter/material.dart';

import '../datos.dart';
import 'solo_organiza.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/boton_volver.dart';
import '../widgets/iconos.dart';

/// Argumentos de la ruta /estado.
class ArgumentosEstado {
  const ArgumentosEstado({required this.sanId, this.miembro});

  final String sanId;

  /// Si es nulo, el estado de cuenta es el tuyo.
  final Miembro? miembro;
}

/// Vista previa del estado de cuenta en PDF: una hoja A4 de 595×842 puntos.
class PantallaEstadoCuenta extends StatefulWidget {
  const PantallaEstadoCuenta({super.key, this.sanId = 'oficina', this.miembro, this.san});

  /// Un san que no está en la lista de sanes (para pruebas); si no, el de [sanId].
  final San? san;
  final String sanId;
  final Miembro? miembro;

  @override
  State<PantallaEstadoCuenta> createState() => _EstadoPantallaEstadoCuenta();
}

class _EstadoPantallaEstadoCuenta extends State<PantallaEstadoCuenta> {
  final TransformationController _zoom = TransformationController();
  Offset _toque = Offset.zero;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  void _generar(BuildContext context) =>
      avisar(context, 'En la app real aquí se genera el PDF');

  /// Doble toque: acerca al doble donde se tocó; otro doble toque vuelve al tamaño de la hoja.
  void _dobleToque() {
    if (_zoom.value.getMaxScaleOnAxis() > 1.01) {
      _zoom.value = Matrix4.identity();
    } else {
      _zoom.value = Matrix4.translationValues(-_toque.dx, -_toque.dy, 0)..scale(2.0, 2.0, 1.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final San? existe = widget.san ?? sanPorId(widget.sanId);
    if (existe == null) return const PantallaSanNoExiste();
    final San san = existe;
    // Quien solo participa ve su propio estado de cuenta, no el de otras personas.
    final Miembro quien = puedeOrganizar(san) ? (widget.miembro ?? Gente.yokasta) : Gente.yokasta;
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Estado de cuenta'),
        leading: BotonVolver('/perfil'),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  'Pellizca o toca dos veces para acercar.',
                  style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onDoubleTapDown: (TapDownDetails d) => _toque = d.localPosition,
                  onDoubleTap: _dobleToque,
                  child: InteractiveViewer(
                    transformationController: _zoom,
                    minScale: 1,
                    maxScale: 5,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: FittedBox(child: _HojaA4(san: san, miembro: quien)),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: BarraInferior(
        hijos: <Widget>[
          Expanded(
            child: FilledButton(
              onPressed: () => _generar(context),
              child: const Text('Compartir PDF', textAlign: TextAlign.center),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              onPressed: () => _generar(context),
              child: const Text('Descargar', textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
  }
}

/// La hoja: 595×842 puntos, papel blanco con raya fina. Las letras van en puntos de la hoja.
class _HojaA4 extends StatelessWidget {
  const _HojaA4({required this.san, required this.miembro});

  final San san;
  final Miembro miembro;

  static const double _ancho = 595;
  static const double _alto = 842;

  /// La hoja es un papel: usa siempre los colores de la marca en claro, también en modo oscuro.
  ColoresMiSan get _k => paletaMarca.claro!;

  TextStyle _e(double tam, {FontWeight peso = FontWeight.w400, Color? color}) {
    return TextStyle(
      fontFamily: familiaLetra,
      fontSize: tam,
      fontWeight: peso,
      color: color ?? _k.tinta,
      height: 1.3,
    );
  }

  Widget _dato(String etiqueta, String valor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(width: 110, child: Text(etiqueta, style: _e(13, color: _k.tintaSuave))),
          Expanded(child: Text(valor, style: _e(14, peso: FontWeight.w500))),
        ],
      ),
    );
  }

  Widget _celda(double ancho, String texto, {TextStyle? estilo, TextAlign alinear = TextAlign.left}) {
    return SizedBox(
      width: ancho,
      child: Text(texto, textAlign: alinear, style: estilo ?? _e(13)),
    );
  }

  String _estadoTexto(CuotaHistorial q) {
    final bool yo = miembro == Gente.yokasta;
    switch (q.estado) {
      case EstadoCuota.confirmado:
        return q.conAtraso ? 'Confirmada, con atraso' : 'Confirmada';
      case EstadoCuota.propia:
        return yo ? 'Tu turno' : 'Su turno';
      case EstadoCuota.porConfirmar:
        return 'Por confirmar';
      case EstadoCuota.pendiente:
        return 'Pendiente';
      case EstadoCuota.atrasado:
        return 'Atrasada';
      case EstadoCuota.noLlego:
        return 'No llegó';
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<CuotaHistorial> filas = estado.historialDe(san, miembro).reversed.toList();
    final CuentaCobro cuenta = miembro == Gente.yokasta ? estado.cuenta : miembro.cuenta;
    // Arranca con la primera cuota del san (la del primer turno).
    final String periodo = san.porNumeros
        ? '27 nov – 3 dic 2026'
        : '${san.turnos.first.fecha} – 3 dic 2026';
    final int cuotaM = san.porNumeros ? san.cuotaDe(miembro) : san.cuota;
    // Lo que de verdad recibe al cobrar: cada turno menos su cuota de esa fecha.
    int recibido = 0;
    if (san.porNumeros) {
      for (int f = 0; f < san.cobros.length; f++) {
        recibido += desgloseDeCobro(san, miembro, f)?.neto ?? 0;
      }
    }
    // Lo que de ese cobro se le descuenta para quien organiza (0 sin ganancia o si cobra ella).
    int gananciaDeOrganiza = 0;
    if (san.gananciaPct > 0 && miembro != san.organizadora) {
      if (san.porNumeros) {
        for (int f = 0; f < san.cobros.length; f++) {
          gananciaDeOrganiza += desgloseDeCobro(san, miembro, f)?.ganancia ?? 0;
        }
      } else if (san.turnos.any((Turno t) => t.miembro == miembro)) {
        gananciaDeOrganiza = san.gananciaDe(san.entrega);
      }
    }
    final String? lineaNumeros = san.porNumeros
        ? '${cantidadTexto(san.numerosDe(miembro), san.escala)} · '
            'pagas ${rd(cuotaM)} por fecha · cobras ${rd(san.cobroDe(miembro))}'
            ' · recibe ${rd(recibido)} (menos su cuota de esa fecha)'
        : null;
    int pagado = 0;
    int pendiente = 0;
    for (final CuotaHistorial q in filas) {
      if (q.estado == EstadoCuota.confirmado) pagado += cuotaM;
      if (q.estado != EstadoCuota.confirmado && q.estado != EstadoCuota.propia) {
        pendiente += cuotaM;
      }
    }
    const double wFecha = 90;
    const double wCuota = 44;
    const double wMonto = 84;
    const double wEstado = 124;
    const double wConfirmo = 128;
    final TextStyle cab = _e(12, peso: FontWeight.w600, color: _k.tintaSuave);

    return Container(
      width: _ancho,
      height: _alto,
      padding: const EdgeInsets.fromLTRB(40, 44, 40, 36),
      decoration: BoxDecoration(
        color: papelA4,
        border: Border.all(color: _k.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconoMS(IconoMiSan.libreta, tam: 30, color: _k.secundario),
              const SizedBox(width: 10),
              Text('MiSan · Estado de cuenta', style: estiloTitulo(24, color: _k.tinta)),
            ],
          ),
          const SizedBox(height: 6),
          Text('Generado el ${fechaCorta(hoyMaqueta)} 2026', style: _e(13, color: _k.tintaSuave)),
          const SizedBox(height: 18),
          Divider(color: _k.tinta, height: 1, thickness: 1.5),
          const SizedBox(height: 16),
          _dato('San', san.nombre),
          _dato('Participante', miembro.nombre),
          _dato('Documento', cuenta.documentoEnmascarado),
          _dato('Período', periodo),
          if (lineaNumeros != null) _dato('Números', lineaNumeros),
          const SizedBox(height: 14),
          Container(
            color: _k.superficie,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: <Widget>[
                _celda(wFecha, 'Fecha', estilo: cab),
                _celda(wCuota, 'Cuota', estilo: cab),
                _celda(wMonto, 'Monto', estilo: cab),
                _celda(wEstado, 'Estado', estilo: cab),
                _celda(wConfirmo, 'Confirmó', estilo: cab),
              ],
            ),
          ),
          for (int i = 0; i < filas.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: _k.borde)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _celda(wFecha, fechaConDia(filas[i].fecha)),
                  _celda(wCuota, '${i + 1}'),
                  _celda(wMonto,
                      filas[i].estado == EstadoCuota.propia ? '—' : rd(cuotaM)),
                  _celda(wEstado, _estadoTexto(filas[i])),
                  SizedBox(
                    width: wConfirmo,
                    child: filas[i].confirmo == null
                        ? Text('—', style: _e(13, color: _k.tintaSuave))
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                filas[i].confirmo == 'tú'
                                    ? Gente.yokasta.corto
                                    : filas[i].confirmo!,
                                style: _e(13),
                              ),
                              Text(
                                filas[i].confirmadoEn ?? '',
                                style: _e(12, color: _k.tintaSuave),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 260,
              child: Column(
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(child: Text('Pagado', style: _e(14, color: _k.tintaSuave))),
                      Text(rd(pagado), style: _e(15, peso: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: <Widget>[
                      Expanded(child: Text('Pendiente', style: _e(14, color: _k.tintaSuave))),
                      Text(rd(pendiente), style: _e(15, peso: FontWeight.w600)),
                    ],
                  ),
                  if (gananciaDeOrganiza > 0) ...<Widget>[
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        Expanded(
                            child: Text('Ganancia de quien organiza',
                                style: _e(14, color: _k.tintaSuave))),
                        Text(rd(gananciaDeOrganiza), style: _e(15, peso: FontWeight.w600)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const Spacer(),
          Row(
            children: <Widget>[
              IconoMS(IconoMiSan.verificado, tam: 22, color: _k.secundario),
              const SizedBox(width: 8),
              Text('Código de verificación MS-7Q2K-9F4A',
                  style: _e(14, peso: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: _k.borde, height: 1),
          const SizedBox(height: 10),
          Text(
            'Cada pago confirmado lleva quién y cuándo lo confirmó. Esta libreta no se borra.',
            style: _e(12, color: _k.tintaSuave),
          ),
          Text('Página 1 de 1', style: _e(12, color: _k.tintaSuave)),
        ],
      ),
    );
  }
}
