import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../idioma.dart';
import '../../real/formas_de_cobro.dart';
import '../../real/pagos_reales.dart' show guardarMiCuentaReal, miCuentaReal;
import '../../real/sanes_reales.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/franja_fallo.dart' show claveNavegador;
import '../../widgets/grupo.dart';
import '../../widgets/iconos.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import '../cuenta.dart';

/// Mi cuenta de cobro tal como la tiene el servidor, lista para la pantalla de cuenta (vacía si no hay).
Future<CuentaCobro> _cuentaInicial() async {
  final Map<String, Object?>? f = await miCuentaReal();
  final String doc = '${f?['documento'] ?? ''}';
  final bool cedula = RegExp(r'^[0-9]{11}$').hasMatch(doc) || doc.isEmpty;
  return CuentaCobro(
    banco: '${f?['banco'] ?? ''}',
    tipo: f?['tipo'] == 'corriente' ? 'Corriente' : 'Ahorro', // idiomas: no
    numero: '${f?['numero'] ?? ''}',
    titular: '${f?['titular'] ?? (sanesReales.persona?.nombreCompleto ?? '')}',
    tipoDocumento: cedula ? TipoDocumento.cedula : TipoDocumento.pasaporte,
    documento: doc,
  );
}

/// «¿Cómo vas a cobrar?» (con el san en el texto de abajo): obligatoria la primera vez en un san que anda (no se puede saltar, solo volver
/// a Inicio); con [obligatoria] falso sirve para cambiarlo desde el menú del san.
class PantallaFormaCobroReal extends StatefulWidget {
  const PantallaFormaCobroReal({super.key, required this.sanId, this.obligatoria = false});

  final String sanId;
  final bool obligatoria;

  @override
  State<PantallaFormaCobroReal> createState() => _EstadoFormaCobro();
}

class _EstadoFormaCobro extends State<PantallaFormaCobroReal> {
  String? _error;
  bool _ocupado = false;

  void _listo() {
    final BuildContext? raiz = claveNavegador.currentContext;
    if (raiz != null) avisar(raiz, tr('Listo: los demás ya ven cómo pagarte.'));
  }

  Future<void> _elegir(String forma) async {
    await unaVez('forma-cobro-${widget.sanId}', () async {
      setState(() {
        _error = null;
        _ocupado = true;
      });
      try {
        await elegirFormaDeCobroReal(widget.sanId, forma);
        _listo();
      } on ErrorDeServidor catch (e) {
        if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
      } finally {
        if (mounted) setState(() => _ocupado = false);
      }
    });
  }

  Future<void> _transferencia(FormaDeCobroReal f) async {
    if (f.cuentaCompleta) return _elegir('transferencia');
    // Falta algo de la cuenta: se pide ahí mismo, con los campos de siempre, y luego se elige.
    await unaVez('forma-cobro-${widget.sanId}', () async {
      setState(() => _error = null);
      final CuentaCobro inicial;
      try {
        inicial = await _cuentaInicial();
      } on ErrorDeServidor catch (e) {
        if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push<void>(MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/cuenta'),
        builder: (BuildContext _) => PantallaCuenta(
          inicial: inicial,
          alGuardar: (CuentaCobro c) async {
            await guardarMiCuentaReal(<String, Object?>{
              'banco': c.banco,
              'tipo': c.tipo == 'Corriente' ? 'corriente' : 'ahorro',
              'numero': c.numero,
              'titular': c.titular,
              'documento': c.documento,
            });
            await elegirFormaDeCobroReal(widget.sanId, 'transferencia');
          },
        ),
      ));
      if (formasDeCobro.de(widget.sanId)?.forma == 'transferencia') _listo();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: formasDeCobro,
      builder: (BuildContext context, Widget? _) {
        final ThemeData t = Theme.of(context);
        final FormaDeCobroReal? f = formasDeCobro.de(widget.sanId);
        final List<Widget> cuerpo = <Widget>[];
        if (f == null) {
          cuerpo.add(Text(tr('No encontramos este san.'), style: t.textTheme.bodyLarge));
        } else {
          final DateTime? d = f.proximoCobro;
          cuerpo.add(Semantics(
              header: true, child: Text(tr('¿Cómo vas a cobrar?'), style: t.textTheme.headlineSmall)));
          cuerpo.add(const SizedBox(height: 8));
          // 0.38.1: el título lleva pocas palabras; el san y el turno van en texto normal.
          cuerpo.add(Text(
              d == null
                  ? tr('En {sanNombre}, los demás necesitan saber cómo pagarte.', {'sanNombre': f.sanNombre})
                  : tr('En {sanNombre}, tu turno es el {fechaLarga} de {year}. Los demás necesitan saber cómo pagarte.', {'sanNombre': f.sanNombre, 'fechaLarga': fechaLarga(d), 'year': d.year}),
              style: t.textTheme.bodyLarge));
          cuerpo.add(const SizedBox(height: 16));
          cuerpo.add(Grupo(margen: EdgeInsets.zero, hijos: <Widget>[
            Fila(
              inicio: const CuadritoIcono(IconoMiSan.cuenta),
              titulo: tr('Por transferencia o depósito'),
              flecha: true,
              subtitulo: tr('Te pagan a tu cuenta y te mandan el comprobante.'),
              marca: f.forma == 'transferencia' ? tr('Elegido') : null,
              alTocar: _ocupado ? null : () => _transferencia(f),
            ),
            Fila(
              inicio: const CuadritoIcono(IconoMiSan.cuota),
              titulo: tr('En efectivo'),
              flecha: true,
              subtitulo: tr('Te entregan el dinero en la mano.'),
              marca: f.forma == 'efectivo' ? tr('Elegido') : null,
              alTocar: _ocupado ? null : () => _elegir('efectivo'),
            ),
          ]));
          if (_error != null) cuerpo.add(ErrorConIcono(_error!));
          if (widget.obligatoria) {
            cuerpo.add(const SizedBox(height: 16));
            cuerpo.add(Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil('/inicio', (Route<dynamic> _) => false),
                child: Text(tr('Volver a Inicio')),
              ),
            ));
          }
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.obligatoria ? '' : tr('¿Cómo cobro en este san?')),
            automaticallyImplyLeading: false,
            leading: widget.obligatoria ? null : const BotonVolver('/inicio'),
          ),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: cuerpo),
        );
      },
    );
  }
}
