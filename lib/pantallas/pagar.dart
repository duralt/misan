import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/captura.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/monto.dart';

/// Pagar la cuota del san familiar: transfieres a quien recibe este turno y subes la captura.
class PantallaPagar extends StatefulWidget {
  const PantallaPagar({super.key});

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
