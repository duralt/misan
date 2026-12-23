import 'package:flutter/material.dart';

import '../archivos/archivos.dart';
import '../ayudas.dart';
import '../datos.dart';
import '../idioma.dart';
import '../paises.dart';
import '../tema.dart';
import '../widgets/ayuda.dart';
import '../widgets/boton_demo.dart';
import '../widgets/boton_volver.dart';
import '../widgets/captura.dart';
import '../widgets/campo_celular.dart';
import '../widgets/grupo.dart';

/// «Dividir mi número»: abre la hoja de tres pasos, o el estado si ya hay una división en espera.
Future<void> dividirMiNumero(BuildContext context, ContextoDivision c) async {
  final DivisionDeNumero? activa = estado.divisionActiva(c.clave);
  final NavigatorState nav = Navigator.of(context);
  if (activa != null) {
    nav.pushNamed('/division', arguments: activa.id);
    return;
  }
  if (!c.puedeDividir) return;
  final DivisionDeNumero? d = await showModalBottomSheet<DivisionDeNumero>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaDividir(contexto: c),
  );
  if (d != null) nav.pushNamed('/division', arguments: d.id);
}

/// El botón de la fila o la tarjeta propia. No sale si no se puede dividir.
class BotonDividir extends StatelessWidget {
  const BotonDividir({super.key, required this.contexto});

  final ContextoDivision? contexto;

  @override
  Widget build(BuildContext context) {
    final ContextoDivision? c = contexto;
    if (c == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final bool enEspera = estado.divisionActiva(c.clave) != null;
        if (!enEspera && !c.puedeDividir) return const SizedBox.shrink();
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              TextButton(
                onPressed: () => dividirMiNumero(context, c),
                child: Text(enEspera ? tr('División en espera') : c.etiqueta),
              ),
              const BotonAyuda(Ayudas.dividirNumero),
            ],
          ),
        );
      },
    );
  }
}

/// El texto de la entrada del menú ⋮.
String etiquetaDeDividir(ContextoDivision c) =>
    estado.divisionActiva(c.clave) != null ? tr('División en espera') : c.etiqueta;

/// Si el menú ⋮ ofrece la entrada: se puede dividir, o ya hay una en espera.
bool ofreceDividir(ContextoDivision? c) =>
    c != null && (c.puedeDividir || estado.divisionActiva(c.clave) != null);

class _HojaDividir extends StatefulWidget {
  const _HojaDividir({required this.contexto});

  final ContextoDivision contexto;

  @override
  State<_HojaDividir> createState() => _EstadoHojaDividir();
}

class _EstadoHojaDividir extends State<_HojaDividir> {
  final TextEditingController _nombre = TextEditingController();
  final ControladorCelular _celular = ControladorCelular();
  int _paso = 0;
  late int _pasa = _inicial;

  /// De ½ no se divide; de 1 número: ½ y ½; de más, lo que pasa va en números enteros (de 2
  /// en 2 mitades) y empieza por la mitad, redondeada hacia abajo.
  int get _inicial => _c.mitades <= 2 ? 1 : ((_c.mitades ~/ 2) ~/ 2 * 2).clamp(2, _c.mitades - 2).toInt();

  ContextoDivision get _c => widget.contexto;

  @override
  void dispose() {
    _nombre.dispose();
    _celular.dispose();
    super.dispose();
  }

  bool get _paso1Listo =>
      _nombre.text.trim().length >= 2 && _celular.e164 != null && _yaEsta == null;

  /// Quien ya está en este san con ese celular, si la hay: no se invita dos veces.
  Miembro? get _yaEsta {
    final San? san = sanDeDivision(_c.sanId);
    final String? mio = _celular.e164;
    if (san == null || mio == null) return null;
    for (final Participacion p in san.participaciones) {
      // Se compara el número internacional completo.
      final String? tel = leerCelular(p.miembro.telefono);
      if (tel != null && tel == mio) return p.miembro;
    }
    return null;
  }

  /// Con un solo número no hay nada que elegir: se divide por la mitad.
  bool get _saltaCuanto => _c.mitades <= 2;

  void _seguir() {
    setState(() {
      if (_paso == 0) {
        _paso = _saltaCuanto ? 2 : 1;
      } else {
        _paso = 2;
      }
    });
  }

  void _atras() {
    setState(() {
      if (_paso == 2) {
        _paso = _saltaCuanto ? 0 : 1;
      } else {
        _paso = 0;
      }
    });
  }

  DivisionDeNumero get _vista => DivisionDeNumero(
        id: '',
        contexto: _c,
        nombre: _nombre.text.trim(),
        celular: _celular.e164 ?? _celular.text.trim(),
        mitadesPasa: _pasa,
      );

  void _enviar() {
    final DivisionDeNumero d = estado.crearDivision(
      _c,
      nombre: _nombre.text.trim(),
      celular: _celular.e164 ?? _celular.text.trim(),
      mitadesPasa: _pasa,
    );
    if (!_c.empezo) abrirEnlace(enlaceDeWhatsApp(d));
    Navigator.of(context).pop(d);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String titulo = _paso == 0
        ? tr('¿Con quién lo divides?')
        : (_paso == 1 ? tr('¿Cuánto le pasas?') : tr('Así queda la división'));
    final List<Widget> cuerpo;
    final Widget boton;
    if (_paso == 0) {
      cuerpo = <Widget>[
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
        if (_yaEsta != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(tr('{corto} ya está en este san.', {'corto': _yaEsta!.corto}),
                  style: t.textTheme.bodyMedium!.copyWith(color: c.error)),
            ),
          ),
      ];
      boton = FilledButton(onPressed: _paso1Listo ? _seguir : null, child: Text(tr('Seguir')));
    } else if (_paso == 1) {
      final int max = _c.mitades - 2;
      cuerpo = <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            IconButton.outlined(
              tooltip: tr('Menos'),
              onPressed: _pasa > 2 ? () => setState(() => _pasa -= 2) : null,
              icon: const Icon(Icons.remove_rounded),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(cantidadTexto(_pasa, 2), style: t.textTheme.titleLarge),
            ),
            IconButton.outlined(
              tooltip: tr('Más'),
              onPressed: _pasa < max ? () => setState(() => _pasa += 2) : null,
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          tr('Te quedas con {cantidadTexto}.', {'cantidadTexto': cantidadTexto(_c.mitades - _pasa, 2)}),
          textAlign: TextAlign.center,
          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        ),
      ];
      boton = FilledButton(onPressed: _seguir, child: Text(tr('Seguir')));
    } else {
      final DivisionDeNumero v = _vista;
      cuerpo = <Widget>[
        Text(v.lineaTuya, style: t.textTheme.bodyLarge),
        const SizedBox(height: 8),
        Text(v.lineaDeLaOtra, style: t.textTheme.bodyLarge),
        const SizedBox(height: 8),
        Text(tr('Cobran en la misma fecha.'), style: t.textTheme.bodyLarge),
        const SizedBox(height: 12),
        Text(
          _c.empezo
              ? tr('El san ya empezó. Se lo pedimos a quien organiza, que revisa las cuentas antes de aceptar.')
              : tr('Quien organiza tiene que aceptar a {conPunto}', {'conPunto': conPunto(v.nombre)}),
          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
        ),
      ];
      boton = FilledButton(
        onPressed: _enviar,
        child: Text(_c.empezo ? tr('Pedir la división') : tr('Enviar invitación')),
      );
    }
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(header: true, child: Text(titulo, style: t.textTheme.titleLarge)),
            const SizedBox(height: 12),
            ...cuerpo,
            const SizedBox(height: 16),
            boton,
            if (_paso > 0)
              TextButton(onPressed: _atras, child: Text(tr('Atrás'))),
          ],
        ),
      ),
    );
  }
}

/// El enlace que abre WhatsApp con el mensaje de la invitación, para que lo mande la persona.
String enlaceDeWhatsApp(DivisionDeNumero d) {
  final String texto = tr('{lineaInvitacion} Entra aquí: {enlace}', {'lineaInvitacion': d.lineaInvitacion, 'enlace': d.contexto.enlace});
  return urlWhatsApp(d.celular, texto: texto);
}

/// Estado de la división para quien la pidió, o la solicitud para quien organiza.
class PantallaDivision extends StatelessWidget {
  const PantallaDivision({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final DivisionDeNumero? d = estado.divisionPorId(id);
        if (d == null) return const _SinDivision();
        if (d.contexto.de == yo) return _EstadoPropio(division: d);
        final San? san = sanDeDivision(d.contexto.sanId);
        if (san == null || !puedeOrganizar(san)) return const _SinDivision();
        return _ParaOrganizar(division: d);
      },
    );
  }
}

class _SinDivision extends StatelessWidget {
  const _SinDivision();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Dividir mi número')), leading: BotonVolver('/inicio')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(tr('Esto lo hace quien organiza este san.'),
            style: Theme.of(context).textTheme.titleMedium),
      ),
    );
  }
}

/// Las cuentas de la división. Quien divide se ve como «Tú»; quien organiza (que no es quien
/// divide) ve a las dos personas con su nombre.
List<Widget> _cuentas(BuildContext context, DivisionDeNumero d) {
  final ThemeData t = Theme.of(context);
  return <Widget>[
    Text(d.contexto.de == yo ? d.lineaTuya : d.lineaDeQuienDivide,
        style: t.textTheme.bodyLarge),
    const SizedBox(height: 8),
    Text(d.lineaDeLaOtra, style: t.textTheme.bodyLarge),
    const SizedBox(height: 8),
    Text(tr('Cobran en la misma fecha.'), style: t.textTheme.bodyLarge),
  ];
}

class _EstadoPropio extends StatelessWidget {
  const _EstadoPropio({required this.division});

  final DivisionDeNumero division;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final DivisionDeNumero d = division;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Dividir mi número')), leading: BotonVolver('/inicio')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          Semantics(header: true, child: Text(d.textoEstado, style: t.textTheme.titleMedium)),
          const SizedBox(height: 4),
          Text(d.contexto.sanNombre,
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          ..._cuentas(context, d),
          if (d.fase == EstadoDivision.esperaPago) ...<Widget>[
            const SizedBox(height: 12),
            Text(d.textoDelPago, style: t.textTheme.bodyLarge),
            if (d.pagoComprobante)
              Fila(inicio: const MiniaturaCaptura(), titulo: tr('Comprobante de {nombre}', {'nombre': d.nombre})),
            if (d.pagoEstado == EstadoPagoDivision.enviado)
              Wrap(
                children: <Widget>[
                  TextButton(
                    onPressed: () => estado.confirmarPagoDivision(d.id, llego: true),
                    child: Text(tr('Me llegó')),
                  ),
                  TextButton(
                    onPressed: () => estado.confirmarPagoDivision(d.id, llego: false),
                    child: Text(tr('No me llegó')),
                  ),
                ],
              ),
          ],
          if (d.abierta) ...<Widget>[
            const SizedBox(height: 12),
            if (d.fase == EstadoDivision.espera && !d.contexto.empezo)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => abrirEnlace(enlaceDeWhatsApp(d)),
                  child: Text(tr('Enviar invitación')),
                ),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => estado.cancelarDivision(d.id),
                child: Text(tr('Cancelar')),
              ),
            ),
            DemoDePantalla(
              id: 'division-acepta-otra',
              titulo: tr('Hacer que la otra persona acepte la división'),
              detalle: tr('Marca que {nombre} aceptó la invitación.', {'nombre': d.nombre}),
              alTocar: () => estado.respondeLaOtra(d.id, acepta: true),
            ),
            DemoDePantalla(
              id: 'division-acepta-organiza',
              titulo: tr('Hacer que quien organiza acepte la división'),
              detalle:
                  tr('Simula a quien organiza este san, que es otra persona. Con el san ya empezado, queda pendiente.'),
              alTocar: () => estado.simulaQuienOrganiza(d.id, acepta: true),
            ),
          ],
        ],
      ),
    );
  }
}

class _ParaOrganizar extends StatelessWidget {
  const _ParaOrganizar({required this.division});

  final DivisionDeNumero division;

  void _aceptar(BuildContext context) {
    final DivisionDeNumero d = division;
    final bool listo = estado.respondeQuienOrganiza(d.id, acepta: true);
    if (listo) {
      Navigator.of(context).pop();
      avisar(
          context,
          d.contexto.empezo
              ? conPunto(tr('Aceptaste. Falta que {nombre} le pague a {corto}', {'nombre': d.nombre, 'corto': d.contexto.de.corto}))
              : tr('Aceptaste la división.'));
    } else if (d.contexto.empezo && estado.yaCobroQuienDivide(d)) {
      avisar(context, tr('{corto} ya cobró: ese número ya no se puede dividir.', {'corto': d.contexto.de.corto}));
    }
  }

  void _noAceptar(BuildContext context) {
    estado.respondeQuienOrganiza(division.id, acepta: false);
    Navigator.of(context).pop();
    avisar(context, tr('No aceptaste la división.'));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final DivisionDeNumero d = division;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Aceptar una división')), leading: BotonVolver('/inicio')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          Semantics(header: true, child: Text(d.quienes, style: t.textTheme.titleMedium)),
          const SizedBox(height: 4),
          Text(d.contexto.sanNombre,
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          ..._cuentas(context, d),
          const SizedBox(height: 8),
          Text(tr('Celular de {nombre}: {celularBonito}', {'nombre': d.nombre, 'celularBonito': celularBonito(d.celular)}), style: t.textTheme.bodyLarge),
          if (d.contexto.empezo) ...<Widget>[
            const SizedBox(height: 8),
            Text(
                estado.yaCobroQuienDivide(d)
                    ? tr('{corto} ya cobró: ese número ya no se puede dividir.', {'corto': d.contexto.de.corto})
                    : (d.orgAcepto ? d : estado.conPagoCalculado(d)).textoDelPago,
                style: t.textTheme.bodyLarge),
            const SizedBox(height: 4),
            Text(tr('Cuando le llegue ese pago, la división se aplica desde la fecha siguiente.'),
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ],
          const SizedBox(height: 16),
          if (!(d.contexto.empezo && estado.yaCobroQuienDivide(d)))
            FilledButton(onPressed: () => _aceptar(context), child: Text(tr('Aceptar'))),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => _noAceptar(context), child: Text(tr('No aceptar'))),
        ],
      ),
    );
  }
}

/// Lo que ve quien recibe la invitación a llevar parte de un número: la línea de arriba, sus
/// cuentas y si acepta o no.
class PantallaDivisionInvitada extends StatelessWidget {
  const PantallaDivisionInvitada({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final DivisionDeNumero? d = id.isEmpty
            ? (estado.invitacionParaTi ?? estado.ultimaInvitacionParaTi)
            : estado.divisionPorId(id);
        if (d == null) return const _SinDivision();
        final int m = d.mitadesPasa;
        return Scaffold(
          appBar: AppBar(title: Text(d.contexto.sanNombre), leading: BotonVolver('/inicio')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: <Widget>[
              Semantics(
                  header: true, child: Text(d.lineaInvitacion, style: t.textTheme.titleMedium)),
              const SizedBox(height: 12),
              Text(tr('Tu parte: {cantidadTexto}', {'cantidadTexto': cantidadTexto(m, 2)}), style: t.textTheme.bodyLarge),
              const SizedBox(height: 8),
              Text(tr('Pagas {dinero} por fecha', {'dinero': d.contexto.dinero(d.cuotaDe(m))}), style: t.textTheme.bodyLarge),
              const SizedBox(height: 8),
              Text(tr('Te llegan {dinero}', {'dinero': d.contexto.dinero(d.netoDe(m))}), style: t.textTheme.bodyLarge),
              if (d.contexto.fecha != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(tr('Cobras el {fecha}', {'fecha': d.contexto.fecha}), style: t.textTheme.bodyLarge),
              ],
              const SizedBox(height: 16),
              if (d.abierta && !d.otraAcepto) ...<Widget>[
                FilledButton(
                  onPressed: () => estado.respondeLaOtra(d.id, acepta: true),
                  child: Text(tr('Aceptar')),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => estado.respondeLaOtra(d.id, acepta: false),
                  child: Text(tr('No aceptar')),
                ),
              ] else
                Text(
                  d.otraAcepto && !d.otraRechazo ? tr('Aceptaste.') : tr('No aceptaste.'),
                  style: t.textTheme.bodyLarge,
                ),
            ],
          ),
        );
      },
    );
  }
}
