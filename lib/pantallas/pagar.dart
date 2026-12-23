import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../salidas.dart' show Cubierta;
import '../widgets/boton_volver.dart';
import 'barrio.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/captura.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/monto.dart';

/// Pagar la cuota del san familiar: transfieres a quien recibe este turno y subes la captura.
/// Pagar una cuota atrasada en SU entrega: a quien cobró esa fecha, con el monto de esa cuota.
class ArgumentosAtrasada {
  const ArgumentosAtrasada(this.cuota);
  final CuotaAtrasadaYo cuota;
}

class PantallaPagar extends StatefulWidget {
  const PantallaPagar({super.key, this.san, this.entrega, this.atrasada});

  /// Una cuota de una fecha pasada.
  final CuotaAtrasadaYo? atrasada;

  /// Un san «por números»: se pagan una o dos cuentas, según el plan del mes.
  final San? san;

  /// Entregarle la rifa al que salió: se ve la cuenta del ganador.
  final ArgumentosEntrega? entrega;

  @override
  State<PantallaPagar> createState() => _EstadoPantallaPagar();
}

class _EstadoPantallaPagar extends State<PantallaPagar> {
  Miembro get _recibe => familiar.turnoProximo.miembro;

  void _copiar(CuentaCobro cuenta) {
    Clipboard.setData(ClipboardData(text: cuenta.numero));
    avisar(context, 'Número copiado');
  }

  void _agregarCaptura() {
    estado.adjuntarCaptura();
    setState(() {});
  }

  void _enviar() {
    if (!estado.capturaAdjunta) return;
    estado.enviarPagoFamiliar();
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed('/inicio');
    }
    avisar(context, 'Enviado. Le avisamos a ${_recibe.corto} para que confirme.');
  }

  Fila _filaMonto(int monto) => filaMontoCopiable(context, monto, moneda: familiar.moneda);

  Fila _dato(String etiqueta, String valor, {Widget? extra}) {
    return Fila(
      titulo: etiqueta,
      fin: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(valor, style: Theme.of(context).textTheme.bodyLarge),
          if (extra != null) extra,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final CuotaAtrasadaYo? vieja = widget.atrasada;
    if (vieja != null) return _PagarNumeros(san: vieja.san, atrasada: vieja);
    final San? otro = widget.san;
    if (otro != null && (otro.porNumeros || widget.entrega != null)) {
      return _PagarNumeros(san: otro, entrega: widget.entrega);
    }
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final Miembro recibe = _recibe;
    final CuentaCobro cuenta = recibe.cuenta;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pagar tu cuota'),
        leading: BotonVolver('/inicio'),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          // Si quien organiza cubrió tu cuota, ya no se le paga a quien cobra: se le paga a quien
          // la cubrió.
          final Cubierta? cubierta = estado.cubiertaDeLaSesion(sanPorId(familiar.id) ?? familiar);
          if (cubierta != null) {
            final String quien = cubierta.cubrio.corto;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      '$quien cubrió tu cuota del ${familiar.fechaCuota}. Págale a $quien.',
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: cubierta.enviada
                          ? null
                          : () => estado.marcarDevolucionEnviada(cubierta.id),
                      child: Text(cubierta.enviada ? 'Falta que $quien confirme' : 'Ya le pagué a $quien'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (estado.pagoFamiliar != PagoFamiliar.pendiente) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  estado.pagoFamiliar == PagoFamiliar.enviado
                      ? 'Tu cuota ya está enviada. Falta que ${recibe.corto} confirme.'
                      : 'Tu cuota de esta semana ya está confirmada.',
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodyLarge,
                ),
              ),
            );
          }
          final bool captura = estado.capturaAdjunta;
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              _PasosDePago(
                monto: familiar.cuota,
                moneda: familiar.moneda,
                aQuien: recibe.corto,
                quienes: 1,
              ),
              Grupo(
                titulo: 'Este turno recibe ${recibe.nombre}',
                hijos: <Widget>[
                  _dato('Banco', cuenta.banco),
                  _dato('Tipo', tr(cuenta.tipo)),
                  _dato(
                    'Número',
                    cuenta.numeroFormateado,
                    extra: IconButton(
                      icon: const Icon(Icons.copy_rounded),
                      tooltip: 'Copiar número',
                      onPressed: () => _copiar(cuenta),
                    ),
                  ),
                  _dato('Titular', cuenta.titular),
                  _dato('Documento', cuenta.documentoEnmascarado),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Ves la cuenta de ${recibe.nombre.split(' ').first} porque te toca pagarle a esa persona este turno.',
                  style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
              Grupo(
                titulo: 'Cuota del ${fechaConDia(familiar.fechaCuota)}',
                hijos: <Widget>[
                  _filaMonto(familiar.cuota),
                ],
              ),
              Grupo(
                titulo: 'Comprobante',
                hijos: <Widget>[
                  if (!captura)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                        onPressed: _agregarCaptura,
                        icon: IconoMS(IconoMiSan.comprobante, tam: 22, color: c.secondary),
                        label: const Text('Subir comprobante'),
                      ),
                      ),
                    )
                  else
                    Fila(
                      inicio: const MiniaturaCaptura(),
                      titulo: 'comprobante_5dic.jpg',
                      fin: TextButton(
                        onPressed: _agregarCaptura,
                        child: const Text('Cambiar'),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          if (estado.pagoFamiliar != PagoFamiliar.pendiente) return const SizedBox.shrink();
          final bool captura = estado.capturaAdjunta;
          return BarraInferior(
            hijos: <Widget>[
              Expanded(
                child: _BotonEnviar(
                  texto: 'Enviar para que ${recibe.nombre.split(' ').first} confirme',
                  habilitado: captura,
                  alEnviar: _enviar,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Pagar la cuota de un san por números: una o dos cuentas, cada una con su monto.
class _PagarNumeros extends StatefulWidget {
  const _PagarNumeros({required this.san, this.entrega, this.atrasada});

  final CuotaAtrasadaYo? atrasada;
  final San san;
  final ArgumentosEntrega? entrega;

  @override
  State<_PagarNumeros> createState() => _EstadoPagarNumeros();
}

class _EstadoPagarNumeros extends State<_PagarNumeros> {
  bool _captura = false;
  bool _enviado = false;

  void _enviar(List<Transferencia> pagos) {
    if (!_captura) return;
    final CuotaAtrasadaYo? vieja = widget.atrasada;
    if (vieja != null && !estado.pagarCuotaAtrasada(widget.san, vieja.entrega)) return;
    setState(() => _enviado = true);
    final String quienes = pagos.map((Transferencia x) => x.para.corto).join(' y ');
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed('/inicio');
    }
    avisar(context, 'Enviado. Le avisamos a $quienes para que confirme.');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = widget.san;
    final ArgumentosEntrega? ent = widget.entrega;
    final CuotaAtrasadaYo? vieja = widget.atrasada;
    final List<Transferencia> pagos = vieja != null
        ? <Transferencia>[Transferencia(yo, vieja.para, vieja.monto)]
        : (ent != null ? <Transferencia>[ent.pago] : estado.pagosDeLaSesion(san));
    final DateTime fecha = vieja?.fecha ?? ent?.fecha ?? san.fechasCobro[san.proximaFecha];
    return Scaffold(
      appBar: AppBar(
        title: Text(vieja != null ? vieja.titulo : (ent != null ? 'Entregar la rifa' : 'Pagar tu cuota')),
        leading: BotonVolver('/inicio'),
      ),
      body: _enviado || pagos.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  _enviado
                      ? 'Tu cuota ya está enviada.'
                      : 'En esta fecha no te toca pagar.',
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodyLarge,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    '${san.nombre} · ${vieja != null ? vieja.titulo : '${ent != null ? 'entrega' : 'cuota'} del ${fechaCorta(fecha)}'}. '
                    '${pagos.length == 1 ? 'Transfieres a una cuenta.' : 'Tu cuota se divide entre dos cuentas.'}',
                    style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
                _PasosDePago(
                  monto: pagos.fold(0, (int a, Transferencia x) => a + x.monto),
                  moneda: san.moneda,
                  aQuien: pagos.map((Transferencia x) => x.para.corto).join(' y '),
                  quienes: pagos.length,
                ),
                for (final Transferencia x in pagos) _cuenta(context, x, san),
                Grupo(
                  titulo: 'Comprobante',
                  hijos: <Widget>[
                    if (!_captura)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => setState(() => _captura = true),
                            icon: IconoMS(IconoMiSan.comprobante, tam: 22, color: c.secondary),
                            label: const Text('Subir comprobante'),
                          ),
                        ),
                      )
                    else
                      Fila(
                        inicio: const MiniaturaCaptura(),
                        titulo: 'comprobante_27dic.jpg',
                        fin: TextButton(
                          onPressed: () => setState(() => _captura = true),
                          child: const Text('Cambiar'),
                        ),
                      ),
                  ],
                ),
              ],
            ),
      bottomNavigationBar: _enviado || pagos.isEmpty
          ? null
          : BarraInferior(
              hijos: <Widget>[
                Expanded(
                  child: _BotonEnviar(
                    texto: 'Enviar para que confirmen',
                    habilitado: _captura,
                    alEnviar: () => _enviar(pagos),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _cuenta(BuildContext context, Transferencia x, San san) {
    final CuentaCobro cuenta = x.para.cuenta;
    Fila dato(String etiqueta, Widget valor) => Fila(titulo: etiqueta, fin: valor);
    final TextStyle estilo = Theme.of(context).textTheme.bodyLarge!;
    return Grupo(
      titulo: 'Transfiere ${san.dinero(x.monto)} a ${x.para.nombre}',
      hijos: <Widget>[
        dato('Banco', Text(cuenta.banco, style: estilo)),
        dato('Tipo', Text(tr(cuenta.tipo), style: estilo)),
        dato(
          'Número',
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(cuenta.numeroFormateado, style: estilo),
              IconButton(
                icon: const Icon(Icons.copy_rounded),
                tooltip: 'Copiar número',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: cuenta.numero));
                  avisar(context, 'Número copiado');
                },
              ),
            ],
          ),
        ),
        dato('Titular', Text(cuenta.titular, style: estilo)),
        filaMontoCopiable(context, x.monto, moneda: san.moneda),
      ],
    );
  }
}

/// Fila «Monto» con un botón para copiar la cifra (sin símbolo de moneda ni comas).
Fila filaMontoCopiable(BuildContext context, int monto, {required Moneda moneda}) {
  return Fila(
    titulo: 'Monto',
    fin: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        MontoRD(monto, moneda: moneda, tam: 20),
        IconButton(
          icon: const Icon(Icons.copy_rounded),
          tooltip: 'Copiar monto',
          onPressed: () {
            Clipboard.setData(ClipboardData(text: '$monto'));
            avisar(context, 'Monto copiado');
          },
        ),
      ],
    ),
  );
}

/// «Cómo se paga»: tres pasos, para que se sepa que la transferencia se hace primero en el banco.
class _PasosDePago extends StatelessWidget {
  const _PasosDePago({required this.monto, required this.moneda, required this.aQuien, required this.quienes});

  final int monto;
  final Moneda moneda;
  final String aQuien;

  /// Cuántas personas reciben (con dos, «confirman que les llegó»).
  final int quienes;

  @override
  Widget build(BuildContext context) {
    final List<String> pasos = <String>[
      'Transfiere ${moneda.escribe(monto)} desde tu banco a esta cuenta.',
      'Sube el comprobante de la transferencia.',
      quienes == 1 ? '$aQuien confirma que le llegó.' : '$aQuien confirman que les llegó.',
    ];
    return Grupo(
      titulo: '¿Cómo se paga?',
      hijos: <Widget>[
        for (int i = 0; i < pasos.length; i++)
          Fila(inicio: _Numerito('${i + 1}'), titulo: pasos[i]),
      ],
    );
  }
}

class _Numerito extends StatelessWidget {
  const _Numerito(this.numero);

  final String numero;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return ExcludeSemantics(
      child: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: k.contorno),
        ),
        child: Text(
          numero,
          style: TextStyle(
            fontFamily: familiaLetra,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: k.tinta,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// «Enviar»: apagado hasta que haya captura, con la razón encima del botón.
class _BotonEnviar extends StatelessWidget {
  const _BotonEnviar({required this.texto, required this.habilitado, required this.alEnviar});

  final String texto;
  final bool habilitado;
  final VoidCallback alEnviar;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!habilitado)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Sube el comprobante para enviar.',
              textAlign: TextAlign.center,
              style: t.textTheme.labelMedium!.copyWith(color: context.col.tintaSuave),
            ),
          ),
        FilledButton(
          onPressed: habilitado ? alEnviar : null,
          child: Text(texto, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
