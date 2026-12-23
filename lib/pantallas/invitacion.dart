import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import '../widgets/selector_moneda.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import '../widgets/avatar.dart';
import '../widgets/boton_demo.dart';
import 'dividir.dart';
import '../widgets/iconos.dart';
import '../widgets/seleccion.dart';

/// La tarjeta «Fulanito te invitó…» con «¿Estás de acuerdo?». Es la misma desde la
/// bandeja (/invitacion), desde el enlace (/u/<código>) y desde /unirme.
class TarjetaInvitacion extends StatefulWidget {
  const TarjetaInvitacion({super.key, required this.san});

  final SanNuevo san;

  @override
  State<TarjetaInvitacion> createState() => _EstadoTarjetaInvitacion();
}

class _EstadoTarjetaInvitacion extends State<TarjetaInvitacion> {
  bool _pidio = false;

  /// Solo «por números»: cuántos números lleva y cómo quiere cobrar.
  late int _numeros = _apartados ? _san.apartados : 4 * _san.escala;
  PagoVia _cobraVia = PagoVia.directo;

  SanNuevo get _san => widget.san;

  /// La organizadora ya le apartó sus números: no escoge, solo acepta o pide otra cantidad.
  bool get _apartados =>
      _san.porNumeros && _san.asignaNumeros == AsignaNumeros.organizadora && _san.apartados > 0;

  int get _maximo {
    final int m = _san.topeNumeros < _san.quedan ? _san.topeNumeros : _san.quedan;
    return m < 1 ? 1 : m;
  }

  int get _numerosOk => _apartados
      ? ajustarCantidad(_san.apartados, _san.escala)
      : ajustarCantidad(_numeros.clamp(1, _maximo).toInt(), _san.escala);

  String get _etiquetaNumeros => cantidadTexto(_numerosOk, _san.escala);

  void _entrar() {
    final NavigatorState nav = Navigator.of(context);
    nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
    if (_san.porNumeros) {
      avisar(context, tr('Ya estás en {nombre} con {etiquetaNumeros}.', {'nombre': _san.nombre, 'etiquetaNumeros': _etiquetaNumeros}));
      return;
    }
    nav.pushNamed('/san/primas');
    avisar(context, tr('Ya estás en {nombre}. {v1} de {participantes} dentro.', {'nombre': _san.nombre, 'v1': _san.dentro + 1, 'participantes': _san.participantes}));
  }

  void _si() {
    if (!estado.sesion) {
      estado.registro.entrandoA = _san;
      Navigator.of(context).pushNamed('/registro');
      return;
    }
    if (!_san.entranSolos) {
      setState(() => _pidio = true);
      return;
    }
    _entrar();
  }

  Future<void> _no() async {
    final String quien = _san.organiza.corto;
    final bool? seguro = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(tr('¿No quieres entrar a {nombre}?', {'nombre': _san.nombre})),
        content: Text(tr('Le avisamos a {quien} que no entras.', {'quien': quien})),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('Cancelar'))),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('No entrar')),
          ),
        ],
      ),
    );
    if (seguro != true || !mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
    avisar(context, tr('Le avisamos a {quien}', {'quien': quien}));
  }

  /// «Yokasta R. te apartó 5 números»: la organizadora ya decidió cuántos lleva quien recibe la invitación.
  List<Widget> _bloqueApartados(ThemeData t) {
    final SanNuevo san = _san;
    final int n = san.apartados;
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Semantics(
          header: true,
          child: Text(
            tr('{corto} te apartó {etiquetaNumeros}', {'corto': san.organiza.corto, 'etiquetaNumeros': _etiquetaNumeros}),
            style: t.textTheme.titleMedium,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Text(
          tr('Pagas {dinero} cada fecha · cobras {dinero2} una vez', {'dinero': san.dinero(san.cuotaDeU(n)), 'dinero2': san.dinero(san.cobroDeU(n))}),
          style: t.textTheme.bodyLarge,
        ),
      ),
      if (san.lineaGananciaDe(n) != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Text(san.lineaGananciaDe(n)!, style: t.textTheme.bodyMedium),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
        child: Text(san.lineaNeto(n), style: t.textTheme.bodyMedium),
      ),
    ];
  }

  /// «¿Cuántos números vas a llevar?» y «¿Cómo quieres cobrar?».
  List<Widget> _bloqueNumeros(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final SanNuevo san = _san;
    return <Widget>[
      if (_apartados)
        ..._bloqueApartados(t)
      else ...<Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Semantics(
            header: true,
            child: Text(tr('¿Cuántos números vas a llevar?'), style: t.textTheme.titleMedium),
          ),
        ),
        Grupo(
          hijos: <Widget>[
            Fila(
              titulo: tr('Números'),
              fin: PasoContador(
                valor: _numerosOk,
                minimo: 1,
                maximo: _maximo,
                escala: san.escala,
                alCambiar: (int v) => setState(() => _numeros = v),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(san.lineaNumeros(_numerosOk), style: t.textTheme.bodyLarge),
                const SizedBox(height: 2),
                if (san.lineaGananciaDe(_numerosOk) != null) ...<Widget>[
                  Text(san.lineaGananciaDe(_numerosOk)!, style: t.textTheme.bodyMedium),
                  const SizedBox(height: 2),
                ],
                Text(san.lineaNeto(_numerosOk), style: t.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Semantics(
          header: true,
          child: Text(tr('¿Cómo quieres cobrar?'), style: t.textTheme.titleMedium),
        ),
      ),
      Grupo(
        sangria: 72,
        hijos: <Widget>[
          OpcionSeleccion(
            icono: IconoMiSan.cuenta,
            titulo: tr('Directo a mi cuenta'),
            detalle: tr('Cada persona te transfiere su parte.'),
            elegida: _cobraVia == PagoVia.directo,
            alTocar: () => setState(() => _cobraVia = PagoVia.directo),
          ),
          OpcionSeleccion(
            icono: IconoMiSan.persona,
            titulo: tr('A través de {corto}', {'corto': san.organiza.corto}),
            detalle: tr('Recibe el dinero y te lo pasa.'),
            elegida: _cobraVia == PagoVia.organizadora,
            alTocar: () => setState(() => _cobraVia = PagoVia.organizadora),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: Text(
          tr('Lo normal es directo. Si eliges a quien organiza, esa persona recibe tu dinero y te lo pasa.'),
          style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_san.porNumeros && _san.eleccion != null) return TarjetaEleccion(san: _san);
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final SanNuevo san = _san;
    final Miembro org = san.organiza;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              AvatarPersona(org, tam: 56),
              const SizedBox(height: 12),
              Semantics(
                header: true,
                child: Text(
                  tr('{corto} te invitó a formar parte de «{nombre}»', {'corto': org.corto, 'nombre': san.nombre}),
                  style: t.textTheme.titleLarge,
                ),
              ),
            ],
          ),
        ),
        Grupo(
          hijos: <Widget>[
            if (san.porNumeros) ...<Widget>[
              Fila(titulo: tr('Cada número vale {dinero}', {'dinero': san.dinero(san.cuota)})),
              Fila(titulo: san.frecuenciaLinea),
              Fila(titulo: tr('{participantes} fechas de cobro', {'participantes': san.participantes})),
              Fila(titulo: tr('Hasta {cantidadSola} números por persona', {'cantidadSola': cantidadSola(san.topeNumeros, san.escala)})),
              Fila(
                titulo:
                    tr('Cupo de {cantidadSola} números · quedan {cantidadSola2}', {'cantidadSola': cantidadSola(san.cupo, san.escala), 'cantidadSola2': cantidadSola(san.quedan, san.escala)}),
              ),
              Fila(titulo: tr('Cada número cobra {dinero}', {'dinero': san.dinero(san.cobroPorNumero)})),
            ] else ...<Widget>[
              Fila(titulo: tr('Cuota {dinero}', {'dinero': san.dinero(san.cuota)})),
              Fila(titulo: san.frecuenciaLinea),
              Fila(titulo: tr('{participantes} participantes, {dentro} ya dentro', {'participantes': san.participantes, 'dentro': san.dentro})),
              Fila(titulo: tr('Cada turno recibe {dinero}', {'dinero': san.dinero(san.entrega)})),
              Fila(titulo: san.lineaNeto(1)),
            ],
            Fila(titulo: tr('Primer pago {primerPagoTexto}', {'primerPagoTexto': san.primerPagoTexto})),
            for (final String linea in san.lineasExtras) Fila(titulo: linea),
            Fila(
                titulo: san.orden == OrdenSan.rifaCadaEntrega
                    ? san.ordenTexto
                    : tr('El orden {ordenTexto}{ordenTexto2}', {'ordenTexto': san.ordenTexto.substring(0, 1).toLowerCase(), 'ordenTexto2': san.ordenTexto.substring(1)})),
            Fila(
              titulo: san.gracia == 0
                  ? tr('Sin días de gracia')
                  : tr('{gracia} {v1} de gracia', {'gracia': san.gracia, 'v1': san.gracia == 1 ? tr('día') : tr('días')}),
            ),
          ],
        ),
        if (san.porNumeros && !_pidio) ..._bloqueNumeros(t),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text(
            san.porNumeros ? san.compromisoCon(_numerosOk) : san.compromiso,
            style: t.textTheme.bodyLarge,
          ),
        ),
        if (!_pidio) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            child: Semantics(
              header: true,
              child: Text(tr('¿Estás de acuerdo?'), style: t.textTheme.titleMedium),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FilledButton(
              onPressed: _si,
              child: Text(san.porNumeros ? tr('Sí, entro con {etiquetaNumeros}', {'etiquetaNumeros': _etiquetaNumeros}) : tr('Sí, entro')),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: TextButton(onPressed: _no, child: Text(tr('No, gracias'))),
          ),
          if (_apartados)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: TextButton(
                onPressed: () =>
                    avisar(context, tr('Le avisamos a {corto} que quieres otra cantidad.', {'corto': org.corto})),
                child: Text(tr('Pedir otra cantidad')),
              ),
            ),
          if (estado.sesion)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: TextButton(
                onPressed: () {
                  estado.registro.entrandoA = san;
                  Navigator.of(context).pushNamed('/registro');
                },
                child: Text(tr('Todavía no tengo cuenta')),
              ),
            ),
        ] else
          Grupo(
            hijos: <Widget>[
              Fila(
                titulo: tr('Aceptaste. {corto} tiene que aprobarte.', {'corto': org.corto}),
                subtitulo: '${san.nombre} · ${fechaCorta(hoy)}',
              ),
            ],
          ),
        if (_pidio)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              tr('Te avisamos cuando {corto} te apruebe.', {'corto': org.corto}),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// La invitación a un san «por números» que quien organiza abrió para que cada quien elija:
/// cuántos números quiere y en qué fecha cobrar (o «que me lo rifen»). Después de pedir, queda
/// «Pediste tu puesto» hasta que quien organiza acepte.
class TarjetaEleccion extends StatefulWidget {
  const TarjetaEleccion({super.key, required this.san});

  final SanNuevo san;

  @override
  State<TarjetaEleccion> createState() => _EstadoTarjetaEleccion();
}

class _EstadoTarjetaEleccion extends State<TarjetaEleccion> {
  late int _numeros;
  int? _fecha;
  bool _editando = false;
  PagoVia _cobraVia = PagoVia.directo;

  SanNuevo get _san => widget.san;
  EleccionAbierta get _eleccion => _san.eleccion!;
  String get _codigo => _san.codigo;
  PedidoPropio? get _pedido => estado.pedidoPropio(_codigo);
  bool get _cerrada => estado.eleccionCerrada(_codigo);

  @override
  void initState() {
    super.initState();
    final PedidoPropio? p = estado.pedidoPropio(_codigo);
    _numeros = p?.unidades ?? (2 * _san.escala).clamp(1, _maximo);
    _fecha = p?.fecha;
  }

  /// Lo más que puede pedir: el máximo por persona o lo que queda, lo que sea menos.
  int get _maximo {
    final int m = _san.topeNumeros < _quedan ? _san.topeNumeros : _quedan;
    return m < 1 ? 1 : m;
  }

  /// Lo que queda, sin lo apartado por pedidos que quien organiza todavía no aceptó.
  int get _quedan => _san.quedan - _eleccion.apartadosPorPedidos;

  int get _n => ajustarCantidad(_numeros.clamp(1, _maximo).toInt(), _san.escala);

  /// Las fechas abiertas, en orden, con lo que cabe en cada una.
  List<MapEntry<int, int>> get _abiertas {
    final List<MapEntry<int, int>> l = _eleccion.caben.entries.toList();
    l.sort((MapEntry<int, int> a, MapEntry<int, int> b) => a.key.compareTo(b.key));
    return l;
  }

  String _fechaLarga(int i) {
    final DateTime f = _san.fechas[i];
    return '${fechaCorta(f)} ${f.year}';
  }

  String _lineaPedido(PedidoPropio p) {
    final String num = cantidadTexto(p.unidades, _san.escala);
    return p.fecha == null ? tr('{num} · que te lo rifen', {'num': num}) : '$num · ${_fechaLarga(p.fecha!)}';
  }

  void _cambiarNumeros(int v) {
    setState(() {
      _numeros = v;
      final int? f = _fecha;
      if (f != null && v > (_eleccion.caben[f] ?? 0)) _fecha = null;
    });
  }

  void _pedir() {
    if (!estado.sesion) {
      // Lo que eligió se guarda y se envía al terminar el registro.
      estado.registro.entrandoA = _san;
      estado.registro.pedidoPendiente = PedidoPropio(_n, _fecha);
      Navigator.of(context).pushNamed('/registro');
      return;
    }
    estado.ponerPedidoPropio(_codigo, PedidoPropio(_n, _fecha));
    setState(() => _editando = false);
  }

  void _retirar() {
    final PedidoPropio? antes = _pedido;
    if (antes == null) return;
    estado.quitarPedidoPropio(_codigo);
    setState(() => _editando = false);
    avisar(context, tr('Retiraste tu pedido'), accion: tr('Deshacer'), alTocar: () {
      estado.ponerPedidoPropio(_codigo, antes);
      if (mounted) setState(() {});
    });
  }

  void _irAlInicio() {
    Navigator.of(context).pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
  }

  List<Widget> _cabeza(ThemeData t) {
    final Miembro org = _san.organiza;
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            AvatarPersona(org, tam: 56),
            const SizedBox(height: 12),
            Semantics(
              header: true,
              child: Text(
                tr('{corto} te invitó a formar parte de «{nombre}»', {'corto': org.corto, 'nombre': _san.nombre}),
                style: t.textTheme.titleLarge,
              ),
            ),
            if (_san.moneda == Moneda.usd)
              const Padding(padding: EdgeInsets.only(top: 8), child: PastillaDolares()),
          ],
        ),
      ),
    ];
  }

  List<Widget> _datos() {
    final SanNuevo san = _san;
    final List<DateTime> f = san.fechas;
    return <Widget>[
      Grupo(
        hijos: <Widget>[
          Fila(
              titulo:
                  tr('{dinero} por número en cada fecha · cada número cobra {dinero2}', {'dinero': san.dinero(san.cuota), 'dinero2': san.dinero(san.cobroPorNumero)})),
          Fila(
              titulo:
                  tr('{f} fechas: del {fechaCorta} al {fechaCorta2}', {'f': f.length, 'fechaCorta': fechaCorta(f.first), 'fechaCorta2': fechaCorta(f.last)})),
          Fila(
              titulo:
                  tr('Quedan {cantidadSola} de {cantidadSola2} números', {'cantidadSola': cantidadSola(_quedan < 0 ? 0 : _quedan, san.escala), 'cantidadSola2': cantidadSola(san.cupo, san.escala)})),
          Fila(titulo: tr('Puedes pedir hasta el {fechaCorta}', {'fechaCorta': fechaCorta(_eleccion.hasta)})),
        ],
      ),
    ];
  }

  List<Widget> _formulario(ThemeData t) {
    final SanNuevo san = _san;
    final int n = _n;
    final List<MapEntry<int, int>> abiertas = _abiertas;
    return <Widget>[
      ..._datos(),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Semantics(
          header: true,
          child: Text(tr('¿Cuántos números quieres?'), style: t.textTheme.titleMedium),
        ),
      ),
      Grupo(
        hijos: <Widget>[
          Fila(
            titulo: tr('Números'),
            fin: PasoContador(
              valor: n,
              minimo: 1,
              maximo: _maximo,
              escala: san.escala,
              alCambiar: _cambiarNumeros,
            ),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: Semantics(
          liveRegion: true,
          child: Text(
            tr('Pagas {dinero} en cada fecha y cobras {dinero2}.', {'dinero': san.dinero(san.cuotaDeU(n)), 'dinero2': san.dinero(san.cobroDeU(n))}),
            style: t.textTheme.bodyLarge,
          ),
        ),
      ),
      if (san.lineaGananciaDe(n) != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Text(san.lineaGananciaDe(n)!, style: t.textTheme.bodyMedium),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
        child: Text(san.lineaNeto(n), style: t.textTheme.bodyMedium),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Semantics(
          header: true,
          child: Text(tr('¿Cuándo quieres cobrar?'), style: t.textTheme.titleMedium),
        ),
      ),
      Grupo(
        sangria: 72,
        hijos: <Widget>[
          OpcionSeleccion(
            icono: IconoMiSan.sorteo,
            titulo: tr('Me da igual: que me lo rifen'),
            detalle:
                tr('El {fechaCorta} MiSan sortea las fechas que queden entre quienes no eligieron.', {'fechaCorta': fechaCorta(_eleccion.hasta)}),
            elegida: _fecha == null,
            alTocar: () => setState(() => _fecha = null),
          ),
          for (final MapEntry<int, int> a in abiertas)
            OpcionSeleccion(
              icono: IconoMiSan.programado,
              titulo: tr('{fechaLarga} · caben {cantidadSola}', {'fechaLarga': _fechaLarga(a.key), 'cantidadSola': cantidadSola(a.value, san.escala)}),
              detalle: n > a.value ? tr('solo cabe {cantidadSola}', {'cantidadSola': cantidadSola(a.value, san.escala)}) : null,
              elegida: _fecha == a.key,
              habilitada: n <= a.value,
              alTocar: () => setState(() => _fecha = a.key),
            ),
        ],
      ),
      if (abiertas.isNotEmpty && abiertas.every((MapEntry<int, int> a) => a.value < n))
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            tr('Tus {cantidadTexto} no caben juntos en ninguna fecha abierta. Elige menos números o deja que te rifen.', {'cantidadTexto': cantidadTexto(n, san.escala)}),
            style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.error),
          ),
        ),
      if (abiertas.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Text(
            tr('En este san las fechas se reparten por sorteo.'),
            style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Semantics(
          header: true,
          child: Text(tr('¿Cómo quieres cobrar?'), style: t.textTheme.titleMedium),
        ),
      ),
      Grupo(
        sangria: 72,
        hijos: <Widget>[
          OpcionSeleccion(
            icono: IconoMiSan.cuenta,
            titulo: tr('Directo a mi cuenta'),
            detalle: tr('Cada persona te transfiere su parte.'),
            elegida: _cobraVia == PagoVia.directo,
            alTocar: () => setState(() => _cobraVia = PagoVia.directo),
          ),
          OpcionSeleccion(
            icono: IconoMiSan.persona,
            titulo: tr('A través de {corto}', {'corto': san.organiza.corto}),
            detalle: tr('Recibe el dinero y te lo pasa.'),
            elegida: _cobraVia == PagoVia.organizadora,
            alTocar: () => setState(() => _cobraVia = PagoVia.organizadora),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: FilledButton(onPressed: _pedir, child: Text(tr('Pedir mi puesto'))),
      ),
    ];
  }

  List<Widget> _pendiente(ThemeData t, PedidoPropio p) {
    final Miembro org = _san.organiza;
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Semantics(
          header: true,
          child: Text(tr('Pediste tu puesto'), style: t.textTheme.titleMedium),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Text(_lineaPedido(p), style: t.textTheme.bodyLarge),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Text(
          tr('Falta que {corto} te acepte. Tu puesto queda apartado mientras tanto.', {'corto': org.corto}),
          style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      ),
      if (!_cerrada)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            spacing: 8,
            children: <Widget>[
              TextButton(
                onPressed: () => setState(() => _editando = true),
                child: Text(tr('Cambiar')),
              ),
              TextButton(onPressed: _retirar, child: Text(tr('Retirar mi pedido'))),
            ],
          ),
        ),
    ];
  }

  List<Widget> _dentro(ThemeData t, PedidoPropio p) {
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Semantics(
          header: true,
          child: Text(tr('Ya estás dentro de {nombre}.', {'nombre': _san.nombre}), style: t.textTheme.titleMedium),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Text(_lineaPedido(p), style: t.textTheme.bodyLarge),
      ),
      if (ofreceDividir(contextoDeInvitacion(_san, p))) ...<Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(tr('¿Lo vas a llevar con alguien?'), style: t.textTheme.bodyMedium),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
          child: BotonDividir(contexto: contextoDeInvitacion(_san, p)),
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: FilledButton(onPressed: _irAlInicio, child: Text(tr('Ir al inicio'))),
      ),
    ];
  }

  List<Widget> _cierre(ThemeData t, PedidoPropio? p) {
    // Sale del puesto real que quedó, haya pedido fecha o no.
    final PuestoPropio? puesto = p != null && p.aceptado ? p.puesto : null;
    final bool porSorteo = puesto != null && puesto.porSorteo;
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Text(
          tr('La elección cerró el {fechaCorta}.', {'fechaCorta': fechaCorta(_eleccion.hasta)}),
          style: t.textTheme.bodyLarge,
        ),
      ),
      if (p != null && !p.aceptado)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Text(
            tr('Tu pedido no llegó a aceptarse. Habla con {corto}{v1}', {'corto': _san.organiza.corto, 'v1': _san.organiza.corto.endsWith('.') ? '' : '.'}),
            style: t.textTheme.bodyLarge,
          ),
        ),
      if (porSorteo)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Text(
            tr('Tu fecha salió por sorteo: {fechaLarga}.', {'fechaLarga': _fechaLarga(puesto!.fecha)}),
            style: t.textTheme.bodyLarge,
          ),
        ),
    ];
  }

  /// En la demostración, el puesto que queda al aceptar: la fecha que pidió, o por sorteo la
  /// primera que no estaba abierta.
  PuestoPropio _puestoAlAceptar(PedidoPropio p) {
    final int? f = p.fecha;
    if (f != null) return PuestoPropio(f, porSorteo: false);
    int i = 0;
    while (_eleccion.caben.containsKey(i) && i < _san.fechas.length - 1) {
      i++;
    }
    return PuestoPropio(i, porSorteo: true);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final PedidoPropio? p = _pedido;
    final bool cerrada = _cerrada;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ..._cabeza(t),
        if (cerrada) ..._cierre(t, p),
        if (p != null && p.aceptado)
          ..._dentro(t, p)
        else if (cerrada)
          ...<Widget>[]
        else if (p != null && !_editando)
          ..._pendiente(t, p)
        else
          ..._formulario(t),
        if (!cerrada && p != null && !p.aceptado)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                DemoDePantalla(
                  id: 'me-aceptaron',
                  titulo: tr('Me aceptaron'),
                  detalle: tr('Marca tu pedido como aceptado y te da un puesto.'),
                  alTocar: () {
                    estado.ponerPedidoPropio(
                        _codigo,
                        PedidoPropio(p.unidades, p.fecha,
                            aceptado: true, puesto: _puestoAlAceptar(p)));
                    setState(() => _editando = false);
                  },
                ),
              ],
            ),
          ),
        if (!cerrada)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: DemoDePantalla(
              id: 'fecha-limite-invitacion',
              titulo: tr('Llega la fecha límite'),
              detalle: tr('Cierra la elección y hace el sorteo de los puestos.'),
              alTocar: () {
                estado.cerrarEleccionPropia(_codigo);
                setState(() => _editando = false);
              },
            ),
          ),
      ],
    );
  }
}

/// Pantalla de la invitación: se abre desde la bandeja o desde el enlace.
class PantallaInvitacion extends StatelessWidget {
  const PantallaInvitacion({super.key, this.codigo});

  /// Código del enlace (/u/K7M2QX9P). Uno que empieza con «APRO» es de un san con aprobación.
  final String? codigo;

  @override
  Widget build(BuildContext context) {
    final String cod = (codigo ?? '').toUpperCase().replaceAll('-', '');
    final bool aprueba = cod.startsWith('APRO');
    final SanNuevo san = cod == 'R9T4ALMC'
        ? sanAlmacen
        : (cod == 'COOP' || cod == 'COOP2026'
            ? sanCooperativa
            : (aprueba ? sanPrimasConAprobacion : sanPrimas));
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Invitación')),
        leading: BotonVolver('/inicio'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          TarjetaInvitacion(san: san),
        ],
      ),
    );
  }
}

/// El san al que entraste, mientras faltan participantes.
class PantallaSanPrimas extends StatelessWidget {
  const PantallaSanPrimas({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final SanNuevo san = sanPrimas;
    final List<Miembro> dentro = <Miembro>[
      Gente.ana,
      Gente.ramon,
      Gente.massiel,
      Gente.pedro,
      Gente.wanda,
      Gente.yokasta,
    ];
    final int faltan = san.participantes - dentro.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(san.nombre),
        leading: BotonVolver('/sanes'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              tr('{cuotaTexto} · {participantes} participantes', {'cuotaTexto': san.cuotaTexto, 'participantes': san.participantes}),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              tr('Faltan {faltan} para sortear el orden. Cuando estén todos, MiSan te manda tu número y tu fecha.', {'faltan': faltan}),
              style: t.textTheme.bodyLarge,
            ),
          ),
          Grupo(
            titulo: tr('Dentro · {dentro} de {participantes}', {'dentro': dentro.length, 'participantes': san.participantes}),
            hijos: <Widget>[
              for (int i = 0; i < dentro.length; i++)
                Fila(
                  inicio: AvatarPersona(dentro[i]),
                  titulo: dentro[i].nombre,
                  marca: dentro[i] == yo ? tr('Tú') : null,
                  subtitulo: dentro[i] == san.organiza ? tr('Organiza') : null,
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              tr('Primer pago {primerPagoTexto}', {'primerPagoTexto': san.primerPagoTexto}),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
