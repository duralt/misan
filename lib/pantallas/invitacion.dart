import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/grupo.dart';
import '../widgets/avatar.dart';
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
  late int _numeros = _apartados ? _san.apartados : 4;
  PagoVia _cobraVia = PagoVia.directo;

  SanNuevo get _san => widget.san;

  /// La organizadora ya le apartó sus números: no escoge, solo acepta o pide otra cantidad.
  bool get _apartados =>
      _san.porNumeros && _san.asignaNumeros == AsignaNumeros.organizadora && _san.apartados > 0;

  int get _maximo {
    final int m = _san.topeNumeros < _san.quedan ? _san.topeNumeros : _san.quedan;
    return m < 1 ? 1 : m;
  }

  int get _numerosOk => _apartados ? _san.apartados : _numeros.clamp(1, _maximo);

  String get _etiquetaNumeros => _numerosOk == 1 ? '1 número' : '$_numerosOk números';

  void _entrar() {
    final NavigatorState nav = Navigator.of(context);
    nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
    if (_san.porNumeros) {
      avisar(context, 'Ya estás en ${_san.nombre} con $_etiquetaNumeros.');
      return;
    }
    nav.pushNamed('/san/primas');
    avisar(context, 'Ya estás en ${_san.nombre}. ${_san.dentro + 1} de ${_san.participantes} dentro.');
  }

  void _si() {
    if (!estado.sesion) {
      estado.registro.entrandoA = _san;
      Navigator.of(context).pushNamed('/registro/telefono');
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
        title: Text('¿No quieres entrar a ${_san.nombre}?'),
        content: Text('Le avisamos a $quien que no entras.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('No entrar'),
          ),
        ],
      ),
    );
    if (seguro != true || !mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
    avisar(context, 'Le avisamos a $quien');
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
            '${san.organiza.corto} te apartó $_etiquetaNumeros',
            style: t.textTheme.titleMedium,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Text(
          'Pagas ${rd(n * san.cuota)} cada fecha · cobras ${rd(n * san.cobroPorNumero)} una vez',
          style: t.textTheme.bodyLarge,
        ),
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
            child: Text('¿Cuántos números vas a llevar?', style: t.textTheme.titleMedium),
          ),
        ),
        Grupo(
          hijos: <Widget>[
            Fila(
              titulo: 'Números',
              fin: PasoContador(
                valor: _numerosOk,
                minimo: 1,
                maximo: _maximo,
                alCambiar: (int v) => setState(() => _numeros = v),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Semantics(
            liveRegion: true,
            child: Text(san.lineaNumeros(_numerosOk), style: t.textTheme.bodyLarge),
          ),
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
        child: Semantics(
          header: true,
          child: Text('¿Cómo quieres cobrar?', style: t.textTheme.titleMedium),
        ),
      ),
      Grupo(
        sangria: 72,
        hijos: <Widget>[
          OpcionSeleccion(
            icono: IconoMiSan.cuenta,
            titulo: 'Directo a mi cuenta',
            detalle: 'Cada persona te transfiere su parte.',
            elegida: _cobraVia == PagoVia.directo,
            alTocar: () => setState(() => _cobraVia = PagoVia.directo),
          ),
          OpcionSeleccion(
            icono: IconoMiSan.persona,
            titulo: 'A través de ${san.organiza.corto}',
            detalle: 'Ella recibe el dinero y te lo pasa.',
            elegida: _cobraVia == PagoVia.organizadora,
            alTocar: () => setState(() => _cobraVia = PagoVia.organizadora),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: Text(
          'Lo normal es directo. Si eliges a la organizadora, ella recibe tu dinero y te lo pasa.',
          style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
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
                  '${org.corto} te invitó a formar parte de «${san.nombre}»',
                  style: t.textTheme.titleLarge,
                ),
              ),
            ],
          ),
        ),
        Grupo(
          hijos: <Widget>[
            if (san.porNumeros) ...<Widget>[
              Fila(titulo: 'Cada número vale ${rd(san.cuota)}'),
              Fila(titulo: san.frecuenciaLinea),
              Fila(titulo: '${san.participantes} fechas de cobro'),
              Fila(titulo: 'Hasta ${san.topeNumeros} números por persona'),
              Fila(
                titulo: 'Cupo de ${san.cupo} números · quedan ${san.quedan}',
              ),
              Fila(titulo: 'Cada número cobra ${rd(san.cobroPorNumero)}'),
            ] else ...<Widget>[
              Fila(titulo: 'Cuota ${rd(san.cuota)}'),
              Fila(titulo: san.frecuenciaLinea),
              Fila(titulo: '${san.participantes} participantes, ${san.dentro} ya dentro'),
              Fila(titulo: 'Cada turno recibe ${rd(san.entrega)}'),
            ],
            Fila(titulo: 'Primer pago ${san.primerPagoTexto}'),
            for (final String linea in san.lineasExtras) Fila(titulo: linea),
            Fila(
                titulo: san.orden == OrdenSan.rifaCadaEntrega
                    ? san.ordenTexto
                    : 'El orden ${san.ordenTexto.substring(0, 1).toLowerCase()}${san.ordenTexto.substring(1)}'),
            Fila(
              titulo: san.gracia == 0
                  ? 'Sin días de gracia'
                  : '${san.gracia} ${san.gracia == 1 ? 'día' : 'días'} de gracia',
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
              child: Text('¿Estás de acuerdo?', style: t.textTheme.titleMedium),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FilledButton(
              onPressed: _si,
              child: Text(san.porNumeros ? 'Sí, entro con $_etiquetaNumeros' : 'Sí, entro'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: TextButton(onPressed: _no, child: const Text('No, gracias')),
          ),
          if (_apartados)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: TextButton(
                onPressed: () =>
                    avisar(context, 'Le avisamos a ${org.corto} que quieres otra cantidad.'),
                child: const Text('Pedir otra cantidad'),
              ),
            ),
          if (estado.sesion)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: TextButton(
                onPressed: () {
                  estado.registro.entrandoA = san;
                  Navigator.of(context).pushNamed('/registro/telefono');
                },
                child: const Text('Todavía no tengo cuenta'),
              ),
            ),
        ] else
          Grupo(
            hijos: <Widget>[
              Fila(
                titulo: 'Aceptaste. ${org.corto} tiene que aprobarte.',
                subtitulo: '${san.nombre} · ${fechaCorta(hoyMaqueta)}',
              ),
            ],
          ),
        if (_pidio)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              'Te avisamos cuando ${org.corto} te apruebe.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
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
        title: const Text('Invitación'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/inicio'),
              ),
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
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/sanes'),
              ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              '${san.cuotaTexto} · ${san.participantes} participantes',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              'Faltan $faltan para sortear el orden. Cuando estén todos, MiSan te manda tu número y tu fecha.',
              style: t.textTheme.bodyLarge,
            ),
          ),
          Grupo(
            titulo: 'Dentro · ${dentro.length} de ${san.participantes}',
            hijos: <Widget>[
              for (int i = 0; i < dentro.length; i++)
                Fila(
                  inicio: AvatarPersona(dentro[i]),
                  titulo: dentro[i].nombre,
                  marca: dentro[i] == Gente.yokasta ? 'Tú' : null,
                  subtitulo: dentro[i] == san.organiza ? 'Organiza' : null,
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              'Primer pago ${san.primerPagoTexto}',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
