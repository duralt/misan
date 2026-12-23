import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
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
      avisar(context, tr('En la app real aquí se genera el PDF'));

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
    final Miembro quien = puedeOrganizar(san) ? (widget.miembro ?? yo) : yo;
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Estado de cuenta')),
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
                  tr('Pellizca o toca dos veces para acercar.'),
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
              child: Text(tr('Compartir PDF'), textAlign: TextAlign.center),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              onPressed: () => _generar(context),
              child: Text(tr('Descargar'), textAlign: TextAlign.center),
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
    final bool esYo = miembro == yo;
    switch (q.estado) {
      case EstadoCuota.confirmado:
        return q.conAtraso ? tr('Confirmada, con atraso') : tr('Confirmada');
      case EstadoCuota.propia:
        return esYo ? tr('Tu turno') : tr('Su turno');
      case EstadoCuota.porConfirmar:
        return tr('Por confirmar');
      case EstadoCuota.pendiente:
        return tr('Pendiente');
      case EstadoCuota.atrasado:
        return tr('Atrasada');
      case EstadoCuota.noLlego:
        return tr('No llegó');
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<CuotaHistorial> filas = estado.historialDe(san, miembro).reversed.toList();
    final CuentaCobro cuenta = miembro == yo ? estado.cuenta : miembro.cuenta;
    // Arranca con la primera cuota del san (la del primer turno).
    final String periodo = san.porNumeros
        ? tr('27 nov – 3 dic 2026')
        : tr('{fecha} – 3 dic 2026', {'fecha': san.turnos.first.fecha});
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
        ? tr('{cantidadTexto} · '
            'pagas {dinero} por fecha · cobras {dinero2}'
            ' · recibe {dinero3} (menos su cuota de esa fecha)', {'cantidadTexto': cantidadTexto(san.numerosDe(miembro), san.escala), 'dinero': san.dinero(cuotaM), 'dinero2': san.dinero(san.cobroDe(miembro)), 'dinero3': san.dinero(recibido)})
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
              Text(tr('MiSan · Estado de cuenta'), style: estiloTitulo(24, color: _k.tinta)),
            ],
          ),
          const SizedBox(height: 6),
          Text(tr('Generado el {fechaCorta} 2026', {'fechaCorta': fechaCorta(hoy)}), style: _e(13, color: _k.tintaSuave)),
          const SizedBox(height: 18),
          Divider(color: _k.tinta, height: 1, thickness: 1.5),
          const SizedBox(height: 16),
          _dato('San', san.nombre),
          _dato(tr('Participante'), miembro.nombre),
          _dato(tr('Documento'), cuenta.documentoEnmascarado),
          _dato(tr('Período'), periodo),
          if (lineaNumeros != null) _dato(tr('Números'), lineaNumeros),
          const SizedBox(height: 14),
          Container(
            color: _k.superficie,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: <Widget>[
                _celda(wFecha, tr('Fecha'), estilo: cab),
                _celda(wCuota, tr('Cuota'), estilo: cab),
                _celda(wMonto, tr('Monto'), estilo: cab),
                _celda(wEstado, tr('Estado'), estilo: cab),
                _celda(wConfirmo, tr('Confirmó'), estilo: cab),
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
                      filas[i].estado == EstadoCuota.propia ? '—' : san.dinero(cuotaM)),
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
                                    ? yo.corto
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
                      Expanded(child: Text(tr('Pagado'), style: _e(14, color: _k.tintaSuave))),
                      Text(san.dinero(pagado), style: _e(15, peso: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: <Widget>[
                      Expanded(child: Text(tr('Pendiente'), style: _e(14, color: _k.tintaSuave))),
                      Text(san.dinero(pendiente), style: _e(15, peso: FontWeight.w600)),
                    ],
                  ),
                  if (gananciaDeOrganiza > 0) ...<Widget>[
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        Expanded(
                            child: Text(tr('Comisión de quien organiza'),
                                style: _e(14, color: _k.tintaSuave))),
                        Text(san.dinero(gananciaDeOrganiza), style: _e(15, peso: FontWeight.w600)),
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
              Text(tr('Código de verificación MS-7Q2K-9F4A'),
                  style: _e(14, peso: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: _k.borde, height: 1),
          const SizedBox(height: 10),
          Text(
            tr('Cada pago confirmado lleva quién y cuándo lo confirmó. Esta libreta no se borra.'),
            style: _e(12, color: _k.tintaSuave),
          ),
          Text(tr('Página 1 de 1'), style: _e(12, color: _k.tintaSuave)),
        ],
      ),
    );
  }
}
