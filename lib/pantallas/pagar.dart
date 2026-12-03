import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import 'barrio.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/captura.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/monto.dart';

/// Pagar la cuota del san familiar: transfieres a quien recibe este turno y subes la captura.
class PantallaPagar extends StatefulWidget {
  const PantallaPagar({super.key, this.san, this.entrega});

  /// Un san «por números»: se pagan una o dos cuentas, según el plan del mes.
  final San? san;

  /// Entregarle la rifa al que salió: se ve la cuenta del ganador.
  final ArgumentosEntrega? entrega;

  @override
  State<PantallaPagar> createState() => _EstadoPantallaPagar();
}

class _EstadoPantallaPagar extends State<PantallaPagar> {
  bool _errorCaptura = false;

  Miembro get _recibe => familiar.turnoProximo.miembro;

  void _copiar(CuentaCobro cuenta) {
    Clipboard.setData(ClipboardData(text: cuenta.numero));
    avisar(context, 'Número copiado');
  }

  void _agregarCaptura() {
    estado.adjuntarCaptura();
    setState(() => _errorCaptura = false);
  }

  void _enviar() {
    if (!estado.capturaAdjunta) {
      setState(() => _errorCaptura = true);
      return;
    }
    estado.enviarPagoFamiliar();
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed('/inicio');
    }
    avisar(context, 'Enviado. Le avisamos a ${_recibe.corto} para que confirme.');
  }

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
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/inicio'),
              ),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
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
              Grupo(
                titulo: 'Este turno recibe ${recibe.nombre}',
                hijos: <Widget>[
                  _dato('Banco', cuenta.banco),
                  _dato('Tipo', cuenta.tipo),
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
                  'Ves la cuenta de ${recibe.nombre.split(' ').first} porque te toca pagarle a ella este turno.',
                  style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
              Grupo(
                titulo: 'Cuota del ${fechaConDia(familiar.fechaCuota)}',
                hijos: <Widget>[
                  Fila(titulo: 'Monto', fin: MontoRD(familiar.cuota, tam: 20)),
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
                        label: const Text('Subir captura'),
                      ),
                      ),
                    )
                  else
                    Fila(
                      inicio: const MiniaturaCaptura(),
                      titulo: 'captura_5dic.jpg',
                      fin: TextButton(
                        onPressed: _agregarCaptura,
                        child: const Text('Cambiar'),
                      ),
                    ),
                ],
              ),
              if (_errorCaptura && !captura)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    'Agrega la captura de la transferencia',
                    style: t.textTheme.labelMedium!.copyWith(color: c.error),
                  ),
                ),
            ],
          );
        },
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          if (estado.pagoFamiliar != PagoFamiliar.pendiente) return const SizedBox.shrink();
          return BarraInferior(
            hijos: <Widget>[
              Expanded(
                child: FilledButton(
                  onPressed: _enviar,
                  child: Text(
                    'Enviar para que ${recibe.nombre.split(' ').first} confirme',
                    textAlign: TextAlign.center,
                  ),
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
  const _PagarNumeros({required this.san, this.entrega});

  final San san;
  final ArgumentosEntrega? entrega;

  @override
  State<_PagarNumeros> createState() => _EstadoPagarNumeros();
}

class _EstadoPagarNumeros extends State<_PagarNumeros> {
  bool _captura = false;
  bool _error = false;
  bool _enviado = false;

  void _enviar(List<Transferencia> pagos) {
    if (!_captura) {
      setState(() => _error = true);
      return;
    }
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
    final List<Transferencia> pagos =
        ent != null ? <Transferencia>[ent.pago] : estado.pagosDeLaSesion(san);
    final DateTime fecha = ent?.fecha ?? san.fechasCobro[san.proximaFecha];
    return Scaffold(
      appBar: AppBar(
        title: Text(ent != null ? 'Entregar la rifa' : 'Pagar tu cuota'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/inicio'),
              ),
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
                    '${san.nombre} · ${ent != null ? 'entrega' : 'cuota'} del ${fechaCorta(fecha)}. '
                    '${pagos.length == 1 ? 'Transfieres a una cuenta.' : 'Tu cuota se divide entre dos cuentas.'}',
                    style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
                for (final Transferencia x in pagos) _cuenta(context, x),
                Grupo(
                  titulo: 'Comprobante',
                  hijos: <Widget>[
                    if (!_captura)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => setState(() {
                              _captura = true;
                              _error = false;
                            }),
                            icon: IconoMS(IconoMiSan.comprobante, tam: 22, color: c.secondary),
                            label: const Text('Subir captura'),
                          ),
                        ),
                      )
                    else
                      Fila(
                        inicio: const MiniaturaCaptura(),
                        titulo: 'captura_27dic.jpg',
                        fin: TextButton(
                          onPressed: () => setState(() => _captura = true),
                          child: const Text('Cambiar'),
                        ),
                      ),
                  ],
                ),
                if (_error && !_captura)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      'Agrega la captura de la transferencia',
                      style: t.textTheme.labelMedium!.copyWith(color: c.error),
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: _enviado || pagos.isEmpty
          ? null
          : BarraInferior(
              hijos: <Widget>[
                Expanded(
                  child: FilledButton(
                    onPressed: () => _enviar(pagos),
                    child: const Text('Enviar para que confirmen', textAlign: TextAlign.center),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _cuenta(BuildContext context, Transferencia x) {
    final CuentaCobro cuenta = x.para.cuenta;
    Fila dato(String etiqueta, Widget valor) => Fila(titulo: etiqueta, fin: valor);
    final TextStyle estilo = Theme.of(context).textTheme.bodyLarge!;
    return Grupo(
      titulo: 'Transfiere ${rd(x.monto)} a ${x.para.nombre}',
      hijos: <Widget>[
        dato('Banco', Text(cuenta.banco, style: estilo)),
        dato('Tipo', Text(cuenta.tipo, style: estilo)),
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
        Fila(titulo: 'Monto', fin: MontoRD(x.monto, tam: 20)),
      ],
    );
  }
}
