import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../idioma.dart';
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
    avisar(context, tr('Número copiado'));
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
    avisar(context, tr('Enviado. Le avisamos a {corto} para que confirme.', {'corto': _recibe.corto}));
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
        title: Text(tr('Pagar tu cuota')),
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
                      tr('{quien} cubrió tu cuota del {fechaCuota}. Págale a {quien}.', {'quien': quien, 'fechaCuota': familiar.fechaCuota}),
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: cubierta.enviada
                          ? null
                          : () => estado.marcarDevolucionEnviada(cubierta.id),
                      child: Text(cubierta.enviada ? tr('Falta que {quien} confirme', {'quien': quien}) : tr('Ya le pagué a {quien}', {'quien': quien})),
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
                      ? tr('Tu cuota ya está enviada. Falta que {corto} confirme.', {'corto': recibe.corto})
                      : tr('Tu cuota de esta semana ya está confirmada.'),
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
                titulo: tr('Este turno recibe {nombre}', {'nombre': recibe.nombre}),
                hijos: <Widget>[
                  _dato(tr('Banco'), cuenta.banco),
                  _dato(tr('Tipo'), tr(cuenta.tipo)),
                  _dato(
                    tr('Número'),
                    cuenta.numeroFormateado,
                    extra: IconButton(
                      icon: const Icon(Icons.copy_rounded),
                      tooltip: tr('Copiar número'),
                      onPressed: () => _copiar(cuenta),
                    ),
                  ),
                  _dato(tr('Titular'), cuenta.titular),
                  _dato(tr('Documento'), cuenta.documentoEnmascarado),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  tr('Ves la cuenta de {nombre} porque te toca pagarle a esa persona este turno.', {'nombre': recibe.nombre.split(' ').first}),
                  style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
              Grupo(
                titulo: tr('Cuota del {fechaConDia}', {'fechaConDia': fechaConDia(familiar.fechaCuota)}),
                hijos: <Widget>[
                  _filaMonto(familiar.cuota),
                ],
              ),
              Grupo(
                titulo: tr('Comprobante'),
                hijos: <Widget>[
                  if (!captura)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                        onPressed: _agregarCaptura,
                        icon: IconoMS(IconoMiSan.comprobante, tam: 22, color: c.secondary),
                        label: Text(tr('Subir comprobante')),
                      ),
                      ),
                    )
                  else
                    Fila(
                      inicio: const MiniaturaCaptura(),
                      titulo: 'comprobante_5dic.jpg',
                      fin: TextButton(
                        onPressed: _agregarCaptura,
                        child: Text(tr('Cambiar')),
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
                  texto: tr('Enviar para que {nombre} confirme', {'nombre': recibe.nombre.split(' ').first}),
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
    final String quienes = pagos.map((Transferencia x) => x.para.corto).join(tr(' y '));
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed('/inicio');
    }
    avisar(context, tr('Enviado. Le avisamos a {quienes} para que confirme.', {'quienes': quienes}));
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
        title: Text(vieja != null ? vieja.titulo : (ent != null ? tr('Entregar la rifa') : tr('Pagar tu cuota'))),
        leading: BotonVolver('/inicio'),
      ),
      body: _enviado || pagos.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  _enviado
                      ? tr('Tu cuota ya está enviada.')
                      : tr('En esta fecha no te toca pagar.'),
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
                    '${san.nombre} · ${vieja != null ? vieja.titulo : tr('{v1} del {fechaCorta}', {'v1': ent != null ? tr('entrega') : tr('cuota'), 'fechaCorta': fechaCorta(fecha)})}. '
                    '${pagos.length == 1 ? tr('Transfieres a una cuenta.') : tr('Tu cuota se divide entre dos cuentas.')}',
                    style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
                _PasosDePago(
                  monto: pagos.fold(0, (int a, Transferencia x) => a + x.monto),
                  moneda: san.moneda,
                  aQuien: pagos.map((Transferencia x) => x.para.corto).join(tr(' y ')),
                  quienes: pagos.length,
                ),
                for (final Transferencia x in pagos) _cuenta(context, x, san),
                Grupo(
                  titulo: tr('Comprobante'),
                  hijos: <Widget>[
                    if (!_captura)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => setState(() => _captura = true),
                            icon: IconoMS(IconoMiSan.comprobante, tam: 22, color: c.secondary),
                            label: Text(tr('Subir comprobante')),
                          ),
                        ),
                      )
                    else
                      Fila(
                        inicio: const MiniaturaCaptura(),
                        titulo: 'comprobante_27dic.jpg',
                        fin: TextButton(
                          onPressed: () => setState(() => _captura = true),
                          child: Text(tr('Cambiar')),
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
                    texto: tr('Enviar para que confirmen'),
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
      titulo: tr('Transfiere {dinero} a {nombre}', {'dinero': san.dinero(x.monto), 'nombre': x.para.nombre}),
      hijos: <Widget>[
        dato(tr('Banco'), Text(cuenta.banco, style: estilo)),
        dato(tr('Tipo'), Text(tr(cuenta.tipo), style: estilo)),
        dato(
          tr('Número'),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(cuenta.numeroFormateado, style: estilo),
              IconButton(
                icon: const Icon(Icons.copy_rounded),
                tooltip: tr('Copiar número'),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: cuenta.numero));
                  avisar(context, tr('Número copiado'));
                },
              ),
            ],
          ),
        ),
        dato(tr('Titular'), Text(cuenta.titular, style: estilo)),
        filaMontoCopiable(context, x.monto, moneda: san.moneda),
      ],
    );
  }
}

/// Fila «Monto» con un botón para copiar la cifra (sin símbolo de moneda ni comas).
Fila filaMontoCopiable(BuildContext context, int monto, {required Moneda moneda}) {
  return Fila(
    titulo: tr('Monto'),
    fin: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        MontoRD(monto, moneda: moneda, tam: 20),
        IconButton(
          icon: const Icon(Icons.copy_rounded),
          tooltip: tr('Copiar monto'),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: '$monto'));
            avisar(context, tr('Monto copiado'));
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
      tr('Transfiere {dinero} desde tu banco a esta cuenta.', {'dinero': moneda.escribe(monto)}),
      tr('Sube el comprobante de la transferencia.'),
      quienes == 1 ? tr('{aQuien} confirma que le llegó.', {'aQuien': aQuien}) : tr('{aQuien} confirman que les llegó.', {'aQuien': aQuien}),
    ];
    return Grupo(
      titulo: tr('¿Cómo se paga?'),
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
              tr('Sube el comprobante para enviar.'),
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
