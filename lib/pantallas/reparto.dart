import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../datos.dart';
import '../idioma.dart';
import '../real/detalle_cobro.dart' show EstadoDeAporte;
import '../real/reparto_real.dart';
import '../real/sanes_reales.dart';
import '../servidor/modo.dart';
import '../servidor/servidor.dart';
import '../tema.dart';
import '../widgets/abrir_una_vez.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';
import '../widgets/registro.dart' show ErrorConIcono;
import '../widgets/ronda.dart' show indiceDeLaProxima;
import 'invitar.dart' show HojaWhatsApp;
import '../paises.dart' show urlWhatsApp;
import 'real/pagos_real.dart' show migradoHastaReal;
import 'solo_organiza.dart';

/// Cuántas filas de cada cobrador se ven sin tocar «Ver las otras … personas».
const int filasALaVistaDeReparto = 5;

/// «medio número», «1 número», «1½ números»: lo que lleva quien cobra, que llega con medios (0.5, 1.5…).
String numerosDeQuienCobra(num numeros) => cantidadTexto((numeros * 2).round(), 2);

/// Lo que le toca cobrar a una persona en una fecha y quién se lo paga.
class BloqueReparto {
  const BloqueReparto(this.filas);

  /// Las filas de un mismo cobrador (nunca vacía).
  final List<FilaReparto> filas;

  String get cobraId => filas.first.cobraId;
  String get nombre => filas.first.cobraNombre;
  num get numeros => filas.first.cobraNumeros;
  int get neto => filas.first.cobraNeto;
  bool get porOrganizadora => filas.first.porOrganizadora;
  int get suma => filas.fold(0, (int a, FilaReparto f) => a + f.monto);
  int get pagaron => filas.where((FilaReparto f) => f.estado == EstadoDeAporte.confirmado).length;
}

/// Un bloque por cobrador, en el orden en que llegan las filas.
List<BloqueReparto> bloquesDeReparto(List<FilaReparto> filas) {
  final Map<String, List<FilaReparto>> m = <String, List<FilaReparto>>{};
  for (final FilaReparto f in filas) {
    m.putIfAbsent(f.cobraId, () => <FilaReparto>[]).add(f);
  }
  return <BloqueReparto>[for (final List<FilaReparto> l in m.values) BloqueReparto(l)];
}

/// Verdadero si a cada cobrador le llega justo lo que le falta Y entre todos suman lo de la fecha (así un cobrador
/// que se quedó sin ninguna fila no pasa por cuadrado).
bool repartoCuadra(List<BloqueReparto> bloques) =>
    bloques.every((BloqueReparto b) => b.suma == b.neto) &&
    (bloques.isEmpty ||
        bloques.fold(0, (int a, BloqueReparto b) => a + b.suma) == bloques.first.filas.first.netoDeLaFecha);

/// Lo que les tiene que llegar a todos los que cobran en la fecha [indice], contado desde las cuotas y los cobros
/// (no desde el plan de pagos).
int netoDeLaFechaDeMaqueta(San san, int indice) {
  final Map<Miembro, int> cobra = <Miembro, int>{};
  for (final Cobro c in san.cobros[indice]) {
    cobra[c.miembro] = (cobra[c.miembro] ?? 0) + san.cobroDeUnidades(c.numeros);
  }
  int total = 0;
  cobra.forEach((Miembro m, int v) {
    final int neto = v - san.cuotaDe(m);
    if (neto > 0) total += neto;
  });
  return total;
}

/// «Le pagan 11 personas · 4 ya pagaron».
String textoQuienesLePagan(int personas, int pagaron) {
  final String quienes = personas == 1 ? tr('Le paga 1 persona') : tr('Le pagan {n} personas', {'n': personas});
  final String como = pagaron == 0
      ? tr('ninguna ha pagado')
      : (pagaron == personas && personas > 1
          ? tr('todas pagaron')
          : (pagaron == 1 ? tr('1 ya pagó') : tr('{n} ya pagaron', {'n': pagaron})));
  return '$quienes · $como';
}

/// El texto de «Compartir», listo para WhatsApp: sin estados de pago ni cuentas de banco.
String textoRepartoParaCompartir({
  required String san,
  required DateTime fecha,
  required List<BloqueReparto> bloques,
  required Moneda moneda,
}) {
  final StringBuffer b = StringBuffer()
    ..writeln('$san · ${fechaLarga(fecha)}')
    ..write(tr('¿Quién le paga a quién?'));
  for (final BloqueReparto x in bloques) {
    b
      ..writeln()
      ..writeln()
      ..write(tr('Cobra {nombre}: {dinero}', {'nombre': x.nombre, 'dinero': moneda.escribe(x.neto)}));
    for (final FilaReparto f in x.filas) {
      b
        ..writeln()
        ..write('• ${f.deNombre}: ${moneda.escribe(f.monto)}');
    }
  }
  return b.toString();
}

/// El reparto de la fecha [indice] (desde 0) en la maqueta: el de `planDePagos`, con lo que dice el libro local.
List<FilaReparto> repartoDeMaqueta(San san, int indice) {
  final List<Transferencia> plan = repartoDeFecha(san, indice);
  if (plan.isEmpty) return const <FilaReparto>[];
  final int confirmadoHoy = indice == san.proximaFecha ? (estado.avanceDe(san)?.confirmado ?? 0) : 0;
  final Map<Miembro, int> queda = <Miembro, int>{};
  final int netoDeLaFecha = netoDeLaFechaDeMaqueta(san, indice);
  final List<FilaReparto> r = <FilaReparto>[];
  for (final Transferencia t in plan) {
    final int unidades = san.cobros[indice]
        .where((Cobro c) => c.miembro == t.para)
        .fold(0, (int a, Cobro c) => a + c.numeros);
    final int resto = queda[t.para] ?? confirmadoHoy;
    final bool ok = indice < san.proximaFecha || resto >= t.monto;
    if (ok) queda[t.para] = resto - t.monto;
    r.add(FilaReparto(
      fechaId: '$indice',
      n: indice + 1,
      fecha: san.fechasCobro[indice],
      cobraId: t.para.clave,
      cobraNombre: t.para.corto,
      cobraNumeros: unidades / san.escala,
      cobraNeto: san.cobroDeUnidades(unidades) - san.cuotaDe(t.para),
      netoDeLaFecha: netoDeLaFecha,
      deMiembroId: t.de.clave,
      deNombre: t.de.corto,
      monto: t.monto,
      via: t.para != san.organizadora && san.recibeViaDe(t.para) == PagoVia.organizadora
          ? 'organizadora' // idiomas: no
          : 'directo', // idiomas: no
      estado: ok ? EstadoDeAporte.confirmado : EstadoDeAporte.falta,
      ord: r.length,
    ));
  }
  return r;
}

/// Una fecha que se puede ver: su posición en el san (desde 0), su día y, conectado, su identificador.
typedef _Fecha = ({int indice, DateTime dia, String id});

/// «¿Quién le paga a quién?»: solo para quien organiza. Las fechas de antes de MiSan no se navegan.
class PantallaReparto extends StatefulWidget {
  const PantallaReparto({super.key, required this.sanId});

  final String sanId;

  @override
  State<PantallaReparto> createState() => _EstadoReparto();
}

class _EstadoReparto extends State<PantallaReparto> {
  /// La posición en el san de la fecha que se ve; nula hasta que se sabe cuál es la próxima.
  int? _indice;

  /// Lo leído del servidor por fecha; un valor nulo es que todavía no tiene la función.
  final Map<String, List<FilaReparto>?> _leido = <String, List<FilaReparto>?>{};
  final Map<String, String> _errores = <String, String>{};
  final Set<String> _leyendo = <String>{};

  /// Los cobradores con la lista entera a la vista.
  final Set<String> _abiertos = <String>{};

  /// La carga se dispara al entrar y al cambiar de fecha, nunca desde `build`.
  @override
  void initState() {
    super.initState();
    if (!modoReal) return;
    sanesReales.addListener(_entrar);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!mounted) return;
      if (sanesReales.cargado) {
        _entrar();
      } else if (!sanesReales.cargando) {
        sanesReales.cargar();
      }
    });
  }

  @override
  void dispose() {
    if (modoReal) sanesReales.removeListener(_entrar);
    super.dispose();
  }

  /// En cuanto se saben los sanes: elige la próxima fecha y lee su reparto. Solo la primera vez.
  void _entrar() {
    if (!mounted || _indice != null || !sanesReales.cargado) return;
    final San? san = sanPorId(widget.sanId);
    if (san == null || !puedeOrganizar(san)) return;
    final List<_Fecha> fechas = _fechas(san);
    if (fechas.isEmpty) return;
    _irA(san, fechas[_posicionInicial(san, fechas)]);
  }

  void _irA(San san, _Fecha fecha) {
    setState(() => _indice = fecha.indice);
    if (modoReal && !_leido.containsKey(fecha.id)) _leer(san.id, fecha.id);
  }

  List<_Fecha> _fechas(San san) {
    final int antes = migradoHastaReal(san.id);
    if (!modoReal) {
      final List<DateTime> d = san.fechasCobro;
      return <_Fecha>[
        for (int i = antes; i < d.length && i < san.cobros.length; i++) (indice: i, dia: d[i], id: '$i'),
      ];
    }
    final List<Map<String, Object?>> filas = <Map<String, Object?>>[
      for (final Map<String, Object?> f in sanesReales.libro.fechas)
        if ('${f['san_id']}' == san.id) f,
    ]..sort((Map<String, Object?> a, Map<String, Object?> b) =>
        ((a['n'] as num?) ?? 0).compareTo((b['n'] as num?) ?? 0));
    return <_Fecha>[
      for (int i = antes; i < filas.length; i++)
        (indice: i, dia: sanesReales.libro.diaDeFecha('${filas[i]['id']}') ?? hoy, id: '${filas[i]['id']}'),
    ];
  }

  /// La próxima fecha (la misma de «Ahora»); si ya pasaron todas, la última.
  int _posicionInicial(San san, List<_Fecha> fechas) {
    final int siguiente = modoReal ? indiceDeLaProxima(san) : san.proximaFecha;
    final int i = siguiente >= 0 ? siguiente : san.proximaFecha;
    final int p = fechas.indexWhere((_Fecha f) => f.indice >= i);
    return p < 0 ? fechas.length - 1 : p;
  }

  Future<void> _leer(String sanId, String fechaId) async {
    if (!mounted || _leyendo.contains(fechaId)) return;
    setState(() {
      _leyendo.add(fechaId);
      _errores.remove(fechaId);
    });
    try {
      final List<FilaReparto>? r = await repartoDelSanReal(sanId, fechaId: fechaId);
      if (mounted) setState(() => _leido[fechaId] = r);
    } catch (e) {
      // Cualquier fallo termina en el estado de error, con «Reintentar». La sesión vencida la lleva la app a Entrar.
      if (mounted && !(e is ErrorDeServidor && e.sesionVencida)) {
        setState(() => _errores[fechaId] =
            e is ErrorDeServidor ? e.mensaje : tr('Algo salió mal. Inténtalo otra vez.'));
      }
    } finally {
      if (mounted) setState(() => _leyendo.remove(fechaId));
    }
  }

  /// La misma hoja de «Invitar»: se ve el mensaje y se manda por WhatsApp o se copia.
  void _compartir(String texto) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => HojaWhatsApp(
        mensaje: texto,
        nota: null,
        alAbrir: modoReal ? () => abrirEnlaceUnaVez(urlWhatsApp('', texto: texto)) : null,
        alCopiar: () {
          Clipboard.setData(ClipboardData(text: texto));
          avisar(context, tr('Mensaje copiado'));
        },
      ),
    );
  }

  Widget _cargandoFila() => Padding(
        padding: const EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))),
      );

  Widget _errorFila(String mensaje, VoidCallback reintentar) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ErrorConIcono(mensaje),
            const SizedBox(height: 12),
            FilledButton(onPressed: reintentar, child: Text(tr('Reintentar'))),
          ],
        ),
      );

  Widget _marco(String volverA, List<Widget> hijos) => Scaffold(
        appBar: AppBar(
          title: Text(tr('¿Quién le paga a quién?'), maxLines: 2),
          leading: BotonVolver(volverA),
        ),
        body: ListView(padding: const EdgeInsets.only(bottom: 24), children: hijos),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: modoReal ? sanesReales : estado,
      builder: (BuildContext context, Widget? _) {
        if (modoReal && !sanesReales.cargado) {
          final String? e = sanesReales.error;
          return _marco('/sanes', <Widget>[
            if (e != null && !sanesReales.cargando) _errorFila(e, () => sanesReales.cargar()) else _cargandoFila(),
          ]);
        }
        final San? san = sanPorId(widget.sanId);
        if (san == null) return const PantallaSanNoExiste();
        if (!puedeOrganizar(san)) return const PantallaSoloOrganiza();
        return _contenido(context, san);
      },
    );
  }

  Widget _contenido(BuildContext context, San san) {
    final ThemeData t = Theme.of(context);
    final String volver = rutaDeSan(san);
    final List<_Fecha> fechas = _fechas(san);
    if (fechas.isEmpty) {
      return _marco(volver, <Widget>[
        Grupo(hijos: <Widget>[Fila(titulo: tr('Todavía no hay fechas'))]),
      ]);
    }
    final int? visto = _indice;
    int p = visto == null ? -1 : fechas.indexWhere((_Fecha f) => f.indice == visto);
    if (p < 0) p = _posicionInicial(san, fechas);
    final _Fecha fecha = fechas[p];

    final List<FilaReparto>? filas;
    Widget? espera;
    if (!modoReal) {
      filas = repartoDeMaqueta(san, fecha.indice);
    } else {
      filas = _leido[fecha.id];
      final String? error = _errores[fecha.id];
      if (error != null) {
        espera = _errorFila(error, () => _leer(san.id, fecha.id));
      } else if (!_leido.containsKey(fecha.id)) {
        espera = _cargandoFila();
      } else if (filas == null) {
        espera = Padding(
          padding: const EdgeInsets.all(16),
          child: Text(tr('El reparto llega en un momento.'), style: t.textTheme.bodyLarge),
        );
      }
    }
    final List<BloqueReparto> bloques = bloquesDeReparto(filas ?? const <FilaReparto>[]);
    final int total = modoReal ? fechas.last.indice + 1 : san.fechasCobro.length;
    final Map<String, int> partes = <String, int>{};
    for (final FilaReparto f in filas ?? const <FilaReparto>[]) {
      partes[f.deMiembroId] = (partes[f.deMiembroId] ?? 0) + 1;
    }
    final String cobran = bloques.isEmpty
        ? ''
        : ' · ${bloques.length == 1 ? tr('cobra 1 persona') : tr('cobran {n} personas', {'n': bloques.length})}';
    final int pagos = filas?.length ?? 0;
    final int dinero = bloques.fold(0, (int a, BloqueReparto b) => a + b.suma);

    return _marco(volver, <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
        child: Row(
          children: <Widget>[
            IconButton(
              tooltip: tr('Fecha anterior'),
              icon: const Icon(Icons.chevron_left),
              onPressed: p > 0 ? () => _irA(san, fechas[p - 1]) : null,
            ),
            Expanded(
              child: Column(
                children: <Widget>[
                  Semantics(
                    liveRegion: true,
                    child: Text(fechaLarga(fecha.dia), textAlign: TextAlign.center, style: t.textTheme.titleMedium),
                  ),
                  Text(
                    '${tr('Fecha {n} de {total}', {'n': fecha.indice + 1, 'total': total})}$cobran',
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodyMedium!.copyWith(color: context.col.tintaSuave),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: tr('Fecha siguiente'),
              icon: const Icon(Icons.chevron_right),
              onPressed: p < fechas.length - 1 ? () => _irA(san, fechas[p + 1]) : null,
            ),
          ],
        ),
      ),
      if (espera != null)
        espera
      else if (bloques.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(tr('En esta fecha nadie le paga a nadie'), style: t.textTheme.bodyLarge),
        )
      else ...<Widget>[
        for (final BloqueReparto b in bloques) _bloque(context, san, fecha, b, partes),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text(
            repartoCuadra(bloques)
                ? (pagos == 1
                    ? tr('Cuadra · {dinero} en 1 pago', {'dinero': san.dinero(dinero)})
                    : tr('Cuadra · {dinero} en {n} pagos', {'dinero': san.dinero(dinero), 'n': pagos}))
                : tr('No cuadra: revisa los números del san'),
            textAlign: TextAlign.center,
            style: t.textTheme.titleSmall!.copyWith(color: repartoCuadra(bloques) ? null : context.col.error),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: FilledButton.icon(
            icon: const Icon(Icons.share_outlined),
            onPressed: () => _compartir(textoRepartoParaCompartir(
                san: san.nombre, fecha: fecha.dia, bloques: bloques, moneda: san.moneda)),
            label: Text(tr('Compartir')),
          ),
        ),
      ],
    ]);
  }

  Widget _bloque(BuildContext context, San san, _Fecha fecha, BloqueReparto b, Map<String, int> partes) {
    final ThemeData t = Theme.of(context);
    final String llave = '${fecha.indice}|${b.cobraId}';
    final bool abierto = _abiertos.contains(llave);
    final int otras = b.filas.length - filasALaVistaDeReparto;
    final TextStyle cifras =
        t.textTheme.bodyLarge!.copyWith(fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]);
    return Grupo(
      hijos: <Widget>[
        Semantics(
          header: true,
          child: Fila(
            titulo: '${b.nombre} · ${numerosDeQuienCobra(b.numeros)}',
            tituloFuerte: true,
            subtitulo: <String>[
              textoQuienesLePagan(b.filas.length, b.pagaron),
              if (b.porOrganizadora)
                tr('Le pagan a {organizadora}, que se lo pasa', {'organizadora': san.organizadora.corto}),
            ].join('\n'),
            fin: Text(san.dinero(b.neto), style: cifras.copyWith(fontWeight: FontWeight.w700)),
          ),
        ),
        for (final FilaReparto f in abierto ? b.filas : b.filas.take(filasALaVistaDeReparto))
          MergeSemantics(
            child: Fila(
              key: ValueKey<String>('reparto-${f.cobraId}-${f.deMiembroId}'),
              titulo: f.deNombre,
              subtitulo: (partes[f.deMiembroId] ?? 0) > 1 ? tr('Paga en dos partes') : null,
              pie: _estado(context, f.estado),
              fin: Text(san.dinero(f.monto), style: cifras),
            ),
          ),
        if (otras > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: context.col.secundario),
              onPressed: () => setState(() => abierto ? _abiertos.remove(llave) : _abiertos.add(llave)),
              child: Text(abierto
                  ? tr('Ver menos')
                  : (otras == 1 ? tr('Ver 1 persona más') : tr('Ver las otras {n} personas', {'n': otras}))),
            ),
          ),
      ],
    );
  }

  /// El estado de un pago: ícono, color y texto (nunca solo color), como en «Detalle de tu cobro».
  Widget _estado(BuildContext context, EstadoDeAporte e) {
    final ColoresMiSan col = context.col;
    final (IconData, Color, String) v = switch (e) {
      EstadoDeAporte.confirmado => (Icons.lock_outline_rounded, col.tintaSuave, tr('Pagó')),
      EstadoDeAporte.porConfirmar => (Icons.schedule_rounded, col.pendiente, tr('Por confirmar')),
      EstadoDeAporte.noLlego => (Icons.error_outline_rounded, col.error, tr('No llegó')),
      EstadoDeAporte.falta => (Icons.error_outline_rounded, col.error, tr('Falta')),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(v.$1, size: 16, color: v.$2)),
        const SizedBox(width: 4),
        Expanded(
          child: Text(v.$3,
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: v.$2, fontWeight: FontWeight.w500)),
        ),
      ],
    );
  }
}
