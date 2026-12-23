import 'package:flutter/material.dart';

import '../archivos/archivos.dart';
import '../datos.dart';
import '../excel.dart' show miembroImportado;
import '../idioma.dart';
import '../libro.dart';
import '../paises.dart';
import '../salidas.dart';
import '../tema.dart';
import '../widgets/boton_volver.dart';
import '../widgets/campo_celular.dart';
import '../widgets/captura.dart';
import '../widgets/grupo.dart';
import 'solo_organiza.dart';

/// El enlace que lleva a quien toma el número al san.
String _enlaceDe(San san) => 'misan.do/u/${san.clave ?? san.id}';

/// La hoja «Pedir salir del san» de quien participa: el caso de esa persona, ya calculado.
void hojaPedirSalir(BuildContext context, San san) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaPedirSalir(san: san),
  );
}

class _HojaPedirSalir extends StatelessWidget {
  const _HojaPedirSalir({required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final CuentaDeSalida c = cuentaDeSalida(san, yo);
    final SalidaDeSan? abierta = estado.salidaAbiertaDe(san.id, yo);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(header: true, child: Text(tr('Pedir salir del san'), style: t.textTheme.titleLarge)),
            const SizedBox(height: 8),
            Text(tr('Quien organiza decide. Te decimos cómo quedan las cuentas.'),
                style: t.textTheme.bodyLarge),
            const SizedBox(height: 12),
            Text(abierta != null ? abierta.textoEstado(moneda: san.moneda) : c.textoDelCaso, style: t.textTheme.bodyLarge),
            const SizedBox(height: 16),
            if (abierta == null && c.puedeSalir)
              FilledButton(
                onPressed: () {
                  estado.pedirSalir(san, yo);
                  Navigator.of(context).pop();
                  avisar(context, tr('Pediste salir. Falta quien organiza.'));
                },
                child: Text(tr('Pedir salir')),
              )
            else
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(tr('Entendido')),
              ),
          ],
        ),
      ),
    );
  }
}

/// Lo que se ve arriba de un san sobre las salidas: a quien pidió salir, cómo va; a quien
/// organiza, los pedidos de salida de ese san.
class BandaSalida extends StatelessWidget {
  const BandaSalida({super.key, required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final ThemeData t = Theme.of(context);
        final bool admin = puedeOrganizar(san);
        final List<Widget> filas = <Widget>[];
        for (final SalidaDeSan s in estado.salidas) {
          if (s.sanId != san.id || !s.abierta) continue;
          if (admin) {
            filas.add(Fila(
              titulo: tr('Pedido de salida'),
              subtitulo: '${s.sanNombre} · ${s.quien.corto}',
              flecha: true,
              alTocar: () => Navigator.of(context).pushNamed('/salida', arguments: s.id),
            ));
          } else if (s.quien == yo) {
            filas.add(Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Semantics(liveRegion: true, child: Text(s.textoEstado(moneda: san.moneda), style: t.textTheme.bodyLarge)),
                  if (s.estado == EstadoSalida.pagoEnviado && s.comprobante)
                    Fila(inicio: const MiniaturaCaptura(), titulo: tr('Comprobante de {corto}', {'corto': s.tomador!.corto})),
                  Wrap(
                    children: <Widget>[
                      if (s.estado == EstadoSalida.pagoEnviado) ...<Widget>[
                        TextButton(
                          onPressed: () => estado.confirmarSalida(s.id),
                          child: Text(tr('Me llegó')),
                        ),
                        TextButton(
                          onPressed: () => estado.noLlegoSalida(s.id),
                          child: Text(tr('No me llegó')),
                        ),
                      ] else if (s.inicia == yo)
                        TextButton(
                          onPressed: () => estado.cancelarSalida(s.id),
                          child: Text(tr('Cancelar')),
                        ),
                    ],
                  ),
                ],
              ),
            ));
          }
        }
        if (filas.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: filas);
      },
    );
  }
}

/// «Sacar del san», en la ficha de un miembro: solo quien organiza.
class BotonSacarDelSan extends StatelessWidget {
  const BotonSacarDelSan({super.key, required this.san, required this.miembro});

  final San san;
  final Miembro miembro;

  void _sacar(BuildContext context) {
    final SalidaDeSan? abierta = estado.salidaAbiertaDe(san.id, miembro);
    if (abierta != null) {
      Navigator.of(context).pushNamed('/salida', arguments: abierta.id);
      return;
    }
    final CuentaDeSalida c = cuentaDeSalida(san, miembro);
    if (!c.puedeSalir) {
      showDialog<void>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          title: Text(tr('Sacar del san')),
          content: Text(c.yaCobro
              ? c.textoParaQuienOrganiza
              : tr('{corto} tiene cuotas atrasadas ({dinero}). '
                  'No se puede sacar hasta que las pague o las cubras.', {'corto': miembro.corto, 'dinero': san.dinero(c.deudaAtrasada)})),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(d).pop(), child: Text(tr('Entendido'))),
          ],
        ),
      );
      return;
    }
    final SalidaDeSan? s = estado.pedirSalir(san, miembro, inicia: yo);
    if (s != null) Navigator.of(context).pushNamed('/salida', arguments: s.id);
  }

  @override
  Widget build(BuildContext context) {
    if (!puedeOrganizar(san) || miembro == san.organizadora || san.numerosDe(miembro) <= 0) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton(
          onPressed: () => _sacar(context),
          child: Text(tr('Sacar del san')),
        ),
      ),
    );
  }
}

/// El pedido de salida, para quien organiza: las cuentas y los caminos.
class PantallaSalida extends StatelessWidget {
  const PantallaSalida({super.key, required this.id});

  final String id;

  /// «Lo tomo yo»: si quien organiza va a cobrar en dos fechas, antes se le avisa.
  Future<void> _tomarYo(BuildContext context, SalidaDeSan s, San san) async {
    final String? aviso = avisoDeDosFechas(san, yo, s.quien);
    if (aviso != null) {
      final bool? si = await showDialog<bool>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          content: Text(aviso),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(d).pop(false), child: Text(tr('Cancelar'))),
            FilledButton(onPressed: () => Navigator.of(d).pop(true), child: Text(tr('Sí, lo tomo yo'))),
          ],
        ),
      );
      if (si != true) return;
    }
    estado.aceptarSalida(s.id, tomador: yo);
  }

  void _otraPersona(BuildContext context, SalidaDeSan s, San san) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaOtraPersona(salida: s, san: san),
    );
  }

  @override
  Widget build(BuildContext context) {
    final SalidaDeSan? inicial = estado.salidaPorId(id);
    final San? sanInicial = inicial == null ? null : sanPorId(inicial.sanId);
    if (inicial == null || sanInicial == null) return const PantallaSanNoExiste();
    if (!puedeOrganizar(sanInicial)) return const PantallaSoloOrganiza();
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Pedido de salida')), leading: BotonVolver('/inicio')),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          final SalidaDeSan s = estado.salidaPorId(id)!;
          final San san = sanPorId(s.sanId) ?? sanInicial;
          final CuentaDeSalida c = cuentaDeSalida(san, s.quien);
          final List<Widget> cuerpo = <Widget>[];
          switch (s.estado) {
            case EstadoSalida.pedida:
              cuerpo.addAll(<Widget>[
                Text(c.textoParaQuienOrganiza, style: t.textTheme.bodyLarge),
                const SizedBox(height: 16),
                if (c.puedeSalir) ...<Widget>[
                  FilledButton(
                    onPressed: () => _otraPersona(context, s, san),
                    child: Text(tr('Lo toma otra persona')),
                  ),
                  const SizedBox(height: 8),
                  if (noPuedeTomarElNumero(san, yo, s.quien) case final String razon)
                    Text(razon, style: t.textTheme.bodyMedium)
                  else
                    OutlinedButton(
                      onPressed: () => _tomarYo(context, s, san),
                      child: Text(tr('Lo tomo yo')),
                    ),
                  const SizedBox(height: 8),
                ],
                TextButton(
                  onPressed: () {
                    if (s.inicia == s.quien) {
                      estado.rechazarSalida(s.id);
                    } else {
                      estado.cancelarSalida(s.id);
                    }
                  },
                  child: Text(s.inicia == s.quien ? tr('No aceptar') : tr('Cancelar')),
                ),
              ]);
            case EstadoSalida.aceptada:
              final bool pagoYo = s.tomador == yo;
              cuerpo.addAll(<Widget>[
                Text(
                  tr('{corto} toma el número de {corto2} y le paga {dinero} '
                  'por lo que ya puso ({v1}).', {'corto': s.tomador!.corto, 'corto2': s.quien.corto, 'dinero': san.dinero(s.monto), 'v1': s.cuotas == 1 ? tr('1 cuota') : tr('{cuotas} cuotas', {'cuotas': s.cuotas})}),
                  style: t.textTheme.bodyLarge,
                ),
                const SizedBox(height: 8),
                Text(tr('Hasta que {corto} confirme que le llegó, sigue en el san.', {'corto': s.quien.corto}),
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 16),
                if (pagoYo) ...<Widget>[
                  if (!s.comprobante)
                    OutlinedButton(
                      onPressed: () => estado.adjuntarComprobanteSalida(s.id),
                      child: Text(tr('Subir comprobante')),
                    )
                  else
                    Fila(inicio: const MiniaturaCaptura(), titulo: 'comprobante_${s.id}.jpg'),
                  const SizedBox(height: 8),
                  if (!s.comprobante)
                    Text(tr('Sube el comprobante para enviar.'), style: t.textTheme.labelMedium),
                  FilledButton(
                    onPressed: s.comprobante ? () => estado.salidaPagada(s.id) : null,
                    child: Text(tr('Ya pagué {dinero}', {'dinero': san.dinero(s.monto)})),
                  ),
                ] else
                  Text(tr('Esperando que {corto} pague.', {'corto': s.tomador!.corto}), style: t.textTheme.bodyLarge),
                if (!pagoYo && s.tomador!.telefono.isNotEmpty)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: () => abrirEnlace(urlWhatsApp(s.tomador!.telefono,
                          texto: invitacionDeSalida(san, s, _enlaceDe(san)))),
                      child: Text(tr('Enviar invitación')),
                    ),
                  ),
                if (s.inicia == yo)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: () => estado.cancelarSalida(s.id),
                      child: Text(tr('Cancelar')),
                    ),
                  ),
              ]);
            case EstadoSalida.pagoEnviado:
              cuerpo.addAll(<Widget>[
                Text(
                  tr('{corto} dice que pagó {dinero}. '
                  'Falta que {corto2} confirme que le llegó.', {'corto': s.tomador!.corto, 'dinero': san.dinero(s.monto), 'corto2': s.quien.corto}),
                  style: t.textTheme.bodyLarge,
                ),
              ]);
            case EstadoSalida.completada:
              cuerpo.addAll(<Widget>[
                Text(s.notaDeSalida, style: t.textTheme.bodyLarge),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pushNamed('/cuadre', arguments: san.id),
                  child: Text(tr('Ver el cuadre')),
                ),
              ]);
            case EstadoSalida.rechazada:
              cuerpo.add(Text(conPunto(tr('No aceptaste la salida de {corto}', {'corto': s.quien.corto})), style: t.textTheme.bodyLarge));
            case EstadoSalida.cancelada:
              cuerpo.add(Text(tr('Esta salida se canceló.'), style: t.textTheme.bodyLarge));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: <Widget>[
              Semantics(header: true, child: Text(tr('Pedido de salida'), style: t.textTheme.titleLarge)),
              const SizedBox(height: 4),
              Text('${s.sanNombre} · ${s.quien.corto}',
                  style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              ...cuerpo,
            ],
          );
        },
      ),
    );
  }
}

class _HojaOtraPersona extends StatefulWidget {
  const _HojaOtraPersona({required this.salida, required this.san});

  final SalidaDeSan salida;
  final San san;

  @override
  State<_HojaOtraPersona> createState() => _EstadoHojaOtraPersona();
}

class _EstadoHojaOtraPersona extends State<_HojaOtraPersona> {
  final TextEditingController _nombre = TextEditingController();
  final ControladorCelular _celular = ControladorCelular();

  @override
  void dispose() {
    _nombre.dispose();
    _celular.dispose();
    super.dispose();
  }

  bool get _listo => _nombre.text.trim().length >= 2 && _celular.e164 != null;

  void _enviar() {
    Miembro nuevo = miembroImportado(_nombre.text.trim(), _celular.e164);
    // Si ya está en el san, es esa misma persona (por su celular).
    for (final Participacion p in widget.san.participaciones) {
      if (p.miembro.telefono.isNotEmpty && p.miembro.telefono == nuevo.telefono) nuevo = p.miembro;
    }
    final String? razon = noPuedeTomarElNumero(widget.san, nuevo, widget.salida.quien);
    if (razon != null) {
      avisar(context, razon);
      return;
    }
    if (!estado.aceptarSalida(widget.salida.id, tomador: nuevo)) return;
    final SalidaDeSan s = estado.salidaPorId(widget.salida.id)!;
    abrirEnlace(urlWhatsApp(nuevo.telefono,
        texto: invitacionDeSalida(widget.san, s, _enlaceDe(widget.san))));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(header: true, child: Text(tr('¿Quién toma el número?'), style: t.textTheme.titleLarge)),
            const SizedBox(height: 12),
            TextField(
              controller: _nombre,
              textCapitalization: TextCapitalization.words,
              decoration: campo(tr('Nombre')),
              onChanged: (String _) => setState(() {}),
            ),
            const SizedBox(height: 12),
            CampoCelular(
              controlador: _celular,
              decoracion: campo(tr('Celular'), errorText: _celular.error ? _celular.textoDeError : null),
              alCambiar: (String _) => setState(() {}),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _listo ? _enviar : null,
              child: Text(tr('Mandar invitación')),
            ),
          ],
        ),
      ),
    );
  }
}
