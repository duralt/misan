import 'dart:ui' show FontFeature, PathMetric;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, LengthLimitingTextInputFormatter, TextInputFormatter;

import '../ayudas.dart';
import '../datos.dart';
import '../idioma.dart';
import '../real/acciones_reales.dart';
import '../real/celular_propio.dart';
import '../real/sanes_reales.dart';
import '../servidor/modo.dart';
import '../servidor/servidor.dart';
import '../sin_terminar.dart';
import '../widgets/titulo_se_guarda.dart';
import '../excel.dart' show miembroImportado;
import '../paises.dart';
import '../widgets/campo_celular.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/ayuda.dart';
import '../real/caja_negra.dart' show cajaNegra;
import '../widgets/cerrar_hoja.dart';
import '../widgets/barra.dart';
import '../widgets/boton_demo.dart';
import '../widgets/grupo.dart';
import '../widgets/registro.dart' show ErrorConIcono;
import '../widgets/iconos.dart';
import 'comprobar.dart';
import '../widgets/abrir_una_vez.dart';
import '../real/mensajes.dart' show mensajeInvitacionDeArmado;
import 'real/llenar_san_real.dart' show ArgumentosInvitaEnlace;
import 'invitar.dart' show HojaWhatsApp, contactosMuestra;
import 'numeros.dart';
import 'armar/textos_eleccion.dart';

export 'armar/textos_eleccion.dart';

part 'armar/hoja_agregar.dart';
part 'armar/hoja_persona.dart';
part 'armar/hojas_cuadre_y_eleccion.dart';
part 'armar/piezas.dart';

String _numerosTexto(int n, [int escala = 1]) => cantidadTexto(n, escala);

/// «Armar el san»: en una sola pantalla quien organiza decide quién lleva cuántos números y en qué
/// fecha cobra. Cada fecha tiene que sumar sus números; MiSan dice qué falta y puede acomodar a
/// quienes todavía no tienen fecha.
class PantallaArmar extends StatefulWidget {
  const PantallaArmar({super.key, required this.san});

  /// El san en formación: de él salen las fechas y la gente que ya trae.
  final San san;

  @override
  State<PantallaArmar> createState() => _EstadoPantallaArmar();
}

class _EstadoPantallaArmar extends State<PantallaArmar> with WidgetsBindingObserver {
  /// Lo armado vive en el estado de la app: si sales y vuelves, sigue igual.
  late Armado _a = modoReal
      ? conPedidosDelServidor(armadoInicial(widget.san), sanesReales.pedidos[widget.san.id] ?? const <String>{})
      : (estado.armadoDe(widget.san.id) ?? sinTerminar.de(widget.san.id)?.armado ?? armadoInicial(widget.san));

  /// La clave con la que se sorteó a quienes no pidieron turno; nula si no se ha acomodado.
  /// En el modo real, la del último sorteo del servidor.
  late String? _clave = modoReal
      ? (widget.san.orden == OrdenSan.sorteo ? widget.san.clave : null)
      : (estado.claveDeArmado(widget.san.id) ??
          (estado.armadoDe(widget.san.id) == null ? sinTerminar.de(widget.san.id)?.clave : null));

  // ---------- Modo real ----------

  /// Hay cambios en pantalla que el servidor todavía no tiene.
  bool _sucio = false;

  /// El servidor ya tiene fechas de este san (se guardó al menos una vez).
  late bool _guardado = widget.san.fechasFijas != null;

  /// Una llamada en curso: un segundo toque no hace nada.
  bool _ocupado = false;

  /// Lo que el servidor dijo al fallar «Listo» o «Sortear»: se queda a la vista sobre los botones.
  String? _errorGuardado;

  /// Lo que se ve ya está guardado como borrador en el servidor (solo entonces se dice
  /// «Quedó guardado»).
  bool _borradorOk = false;

  /// Espera corta antes de guardar el borrador: no se llama en cada toque.
  Timer? _temporizador;

  void _programarBorrador() {
    _borradorOk = false;
    _temporizador?.cancel();
    _temporizador = Timer(const Duration(milliseconds: 800), _guardarBorrador);
  }

  /// Guarda lo armado como borrador en el servidor (`guardar_borrador`). Si falla, el cambio
  /// sigue en pantalla y se ofrece «Reintentar».
  Future<bool> _guardarBorrador() async {
    _temporizador?.cancel();
    if (_terminado) return false;
    final Armado a = _a;
    try {
      await guardarBorradorArmar(widget.san, a);
      if (identical(a, _a)) _borradorOk = true;
      _volvioLaRed();
      return true;
    } on ErrorDeServidor catch (e) {
      _borradorOk = false;
      if (e.sinRed) {
        _sinConexion();
      } else if (mounted && !e.sesionVencida) {
        avisar(context, tr('No se pudo guardar. {mensaje}', {'mensaje': e.mensaje}), accion: tr('Reintentar'), alTocar: _guardarBorrador);
      }
      return false;
    }
  }

  /// El último guardado falló por falta de internet: se dice en Armar y se reintenta cada 10 s.
  bool _sinRed = false;
  Timer? _reintento;

  void _sinConexion() {
    if (!mounted) return;
    setState(() => _sinRed = true);
    _reintento ??= Timer.periodic(const Duration(seconds: 10), (Timer _) => _guardarBorrador());
  }

  void _volvioLaRed() {
    _reintento?.cancel();
    _reintento = null;
    if (_sinRed && mounted) setState(() => _sinRed = false);
  }

  /// Al salir con cambios sin guardar por falta de internet: se pregunta antes de perderlos.
  Future<bool> _puedeSalir() async {
    if (!modoReal || !_sinRed) return true;
    final bool? salir = await showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        title: Text(tr('Sin conexión: los últimos cambios no se guardaron.')),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Quedarme'))),
          FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('Salir igual'))),
        ],
      ),
    );
    return salir == true;
  }

  /// Después de guardar en el san de verdad, el borrador ya no hace falta.
  Future<void> _borrarBorrador() async {
    _temporizador?.cancel();
    final String? id = sanesReales.borradorDeSan[widget.san.id];
    if (id == null) return;
    try {
      await borrarBorradorReal(id);
    } on ErrorDeServidor catch (_) {
      // Si no se pudo, el servidor lo borra solo a los 30 días sin tocar.
    }
  }

  bool get _seSortea => widget.san.orden == OrdenSan.sorteo;

  /// Vuelve a poner lo armado tal como quedó en el servidor.
  void _recargarDelServidor() {
    final San? s = sanesReales.sanParaArmar(widget.san.id);
    if (s == null || !mounted) return;
    setState(() {
      _a = conPedidosDelServidor(armadoInicial(s), sanesReales.pedidos[s.id] ?? const <String>{});
      _clave = _seSortea ? s.clave : null;
      _guardado = s.fechasFijas != null;
      _sucio = false;
    });
  }

  /// Sorteo del servidor: primero guarda lo armado (solo los turnos pedidos) si cambió, y luego
  /// `sortear_reparto`. Si el servidor se niega, se enseña su mensaje.
  Future<void> _sortearEnServidor() async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _errorGuardado = null;
    });
    try {
      if (_sucio || !_guardado) {
        await armarSanReal(widget.san.id, _a, soloPedidos: true, cupoAnterior: _cupoEnElServidor);
        await _borrarBorrador();
      }
      _recargarDelServidor();
      final String clave = await sortearReal(widget.san.id);
      _recargarDelServidor();
      if (mounted) avisar(context, tr('Listo: se sortearon las fechas · clave {clave}', {'clave': clave}));
    } on ErrorDeServidor catch (e) {
      if (mounted) setState(() => _errorGuardado = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// El cupo que tiene el servidor ahora (en unidades de lo armado). Si lo armado trae otro, `armar_san`
  /// lo cambia en la misma llamada (`p_cupo`): o se guarda todo o no cambia nada.
  int get _cupoEnElServidor => sanPorId(widget.san.id)?.numeros ?? widget.san.numeros;

  bool _yendoAlEnlace = false;

  /// «Invitar con un enlace»: la pantalla del enlace del san; al volver, Armar sigue como estaba.
  Future<void> _irAlEnlace() async {
    if (_yendoAlEnlace) return;
    _yendoAlEnlace = true;
    try {
      await Navigator.of(context).pushNamed('/invita-enlace', arguments: ArgumentosInvitaEnlace(widget.san, desdeArmar: true));
    } finally {
      _yendoAlEnlace = false;
    }
  }

  /// «Listo» en el modo real: guarda con `armar_san` (si hay algo que guardar) y abre el san.
  Future<void> _guardarReal() async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _errorGuardado = null;
    });
    final NavigatorState nav = Navigator.of(context);
    try {
      if (_sucio || !_guardado) {
        await armarSanReal(widget.san.id, _a, soloPedidos: _seSortea, cupoAnterior: _cupoEnElServidor);
      }
      await _borrarBorrador();
      _terminado = true;
      if (!mounted) return;
      // Quienes tienen la app y aún no tienen su invitación: se les manda desde aquí, con su enlace.
      bool hayInvitaciones = false;
      {
        List<PorInvitar> porInvitar = const <PorInvitar>[];
        try {
          porInvitar = <PorInvitar>[
            for (final PorInvitar p in await porInvitarDelSan(widget.san.id))
              if (!invitacionesEnviadas.contains(p.fila)) p,
          ];
        } on ErrorDeServidor {
          // Sin la lista no se ofrece; en Miembros queda el botón de cada persona.
        }
        if (porInvitar.isNotEmpty && mounted) {
          hayInvitaciones = true;
        }
      }
      if (!mounted) return;
      nav.pushReplacementNamed('/san/${widget.san.id}');
      // La pantalla «Invitaciones» queda encima del san: al volver se ve el san.
      if (hayInvitaciones) nav.pushNamed('/invitaciones/${widget.san.id}');
      avisar(context, _seSortea ? tr('Guardado. Cuando todos acepten, sortea las fechas.') : tr('Guardado. Cuando todos acepten, ya puedes empezar el san.'));
    } on ErrorDeServidor catch (e) {
      final RegExpMatch? entro = RegExp(r'Falta incluir a (.+): ya entró al san').firstMatch(e.original);
      if (mounted) {
        setState(() {
          _ocupado = false;
          _errorGuardado = entro == null
              ? e.mensaje
              : tr('{group} entró al san mientras armabas. Ya está en la lista: colócale su turno y toca “Listo” otra vez.', {'group': entro.group(1)});
        });
        if (entro != null) _reconciliar();
      }
    } catch (_) {
      // Un fallo que no es del servidor: no se queda el botón apagado y en silencio.
      if (mounted) {
        setState(() {
          _ocupado = false;
          _errorGuardado = tr('No se pudo guardar. Vuelve a intentarlo.');
        });
      }
    }
  }

  /// «Cómo se comprueba» con lo que guarda el servidor (`ver_sorteo` y `repetir_sorteo`).
  Future<void> _comprobarReal() async {
    try {
      final ({String clave, int entraron, int fuera, RepeticionSorteo repeticion}) c =
          await comprobarSorteoReal(widget.san.id);
      if (!mounted) return;
      await mostrarComoSeComprueba(
        context,
        clave: c.clave,
        cifras: cifrasDelSorteo(c.entraron, c.fuera),
        repetir: () => c.repeticion,
      );
    } on ErrorDeServidor catch (e) {
      if (mounted) avisar(context, e.mensaje);
    }
  }

  /// Lo que falta para «Listo». En un san que se sortea en la app, las fechas las pone el sorteo
  /// del servidor: no hace falta que todos tengan fecha.
  String? get _razon {
    if (!modoReal || !_seSortea) return _a.razonPendiente;
    final List<String> r = <String>[
      for (final (TipoRazon tipo, String x) in _a.razonesConTipo)
        if (tipo != TipoRazon.sinFecha && tipo != TipoRazon.fechaIncompleta) x,
    ];
    return r.isEmpty ? null : '${r.first}.';
  }

  /// Conectado: lo único que falta es gente (hay números sin dueño y todo lo demás es válido). Entonces
  /// se puede guardar lo que hay: el servidor admite menos personas que el cupo.
  bool get _soloFaltaGente {
    if (!modoReal || _a.sinDueno <= 0) return false;
    final List<TipoRazon> r = <TipoRazon>[
      for (final (TipoRazon tipo, String _) in _a.razonesConTipo)
        if (!_seSortea || (tipo != TipoRazon.sinFecha && tipo != TipoRazon.fechaIncompleta)) tipo,
    ];
    return r.length == 1 && r.first == TipoRazon.porRepartir;
  }

  /// «Falta 1 número por repartir. Puedes agregar a esa persona después.»
  String get _lineaSoloGente {
    final String r = _razon ?? '';
    // La misma cuenta que «Falta 1 número por repartir» en [Armado.razonesConTipo].
    final bool una = _a.sinDueno == _a.escala || (_a.escala == 2 && _a.sinDueno == 1);
    return tr('{r} Puedes agregar a {v1} después.', {'r': r, 'v1': una ? tr('esa persona') : tr('esas personas')});
  }

  /// Las fechas completas que se abrieron para ver sus filas.
  final Set<int> _abiertas = <int>{};

  /// Para llevar la lista hasta una fecha, hasta «Sin fecha» o hasta una persona.
  final ScrollController _lista = ScrollController();
  final GlobalKey _claveSin = GlobalKey();
  final GlobalKey _clavePorAceptar = GlobalKey();

  /// Cuántos pedidos de demostración han llegado (para elegir al siguiente de la lista).
  int _demoPedidos = 0;
  final Map<int, GlobalKey> _clavesFecha = <int, GlobalKey>{};
  final Map<String, GlobalKey> _clavesPuesto = <String, GlobalKey>{};

  GlobalKey _claveDeFecha(int i) => _clavesFecha.putIfAbsent(i, GlobalKey.new);

  GlobalKey _claveDePuesto(Puesto p) =>
      _clavesPuesto.putIfAbsent('${p.personaId}|${p.fecha}', GlobalKey.new);

  /// Conectado: cómo está en el servidor cada persona que ya existe allá, por id de persona:
  /// `invitado` (sin aceptar), `activo` (aceptó) o `ya no` (retirada o no aceptó). El servidor manda.
  final Map<String, String> _estadoGente = <String, String>{};
  bool _reconciliando = false;

  /// Si el san deja entrar con su enlace (se lee al abrir; falso mientras no se sabe).
  bool _entranSolos = false;

  /// Lee el servidor y pone al día a quienes ya existen allá: nombre real de quien aceptó y «Ya no está».
  Future<void> _reconciliar() async {
    if (!modoReal || _reconciliando || _ocupado) return;
    _reconciliando = true;
    try {
      final Map<String, ({String estado, String nombre})>? datos = await leerGenteDelServidor(widget.san.id);
      if (datos == null || !mounted) return;
      Armado a = conFilasDelServidor(widget.san.id, _a);
      final Map<String, String> est = <String, String>{};
      for (final PersonaArmada p in a.personas) {
        final String? fila = p.filaId;
        if (fila == null) continue;
        final ({String estado, String nombre})? d = datos[fila];
        if (d == null || d.estado == 'rechazo') {
          est[p.id] = 'ya no'; // idiomas: no
        } else if (d.estado == 'activo') {
          est[p.id] = 'activo';
          if (d.nombre.trim().isNotEmpty && d.nombre != p.nombre) {
            a = a.conPersona(p.copiar(miembro: miembroImportado(d.nombre, null)));
          }
        } else {
          est[p.id] = 'invitado';
        }
      }
      // Quien ya está ACTIVO en el servidor y no está aquí (entró solo con el enlace del san, o aceptó desde otro
      // dispositivo) se suma como «Aceptó», con sus números y sin turno: así «Listo» lo manda con su miembro_id.
      final List<String> nuevos = <String>[];
      final Set<String> conocidos = <String>{for (final PersonaArmada p in a.personas) if (p.filaId != null) p.filaId!};
      final San? delServidor = sanesReales.sanParaArmar(widget.san.id);
      for (final MapEntry<String, ({String estado, String nombre})> e in datos.entries) {
        if (e.value.estado != 'activo' || conocidos.contains(e.key) || sanesReales.libro.esSinAppFila(e.key)) continue;
        int unidades = 0;
        for (final Participacion pa in delServidor?.participaciones ?? const <Participacion>[]) {
          if (sanesReales.filaDeMiembro(widget.san.id, pa.miembro) == e.key) unidades = pa.numeros;
        }
        if (unidades <= 0) continue;
        final (Armado conEl, String id) =
            a.agregar(miembroImportado(e.value.nombre, null), unidades, filaId: e.key);
        a = conEl;
        est[id] = 'activo';
        nuevos.add(e.value.nombre);
      }
      setState(() {
        _a = a;
        if (nuevos.isNotEmpty) _sucio = true;
        _estadoGente
          ..clear()
          ..addAll(est);
      });
      if (nuevos.isNotEmpty) {
        final int sobra = -a.sinDueno;
        avisar(
            context,
            sobra > 0
                ? tr('{nuevos} entró al san y ya tenía sus números reservados. El san tiene {cantidadTexto} '
                    'y ahora hay {cantidadSola} repartidos: sobran {cantidadSola2}. '
                    'Quítale números a alguien o sube el cupo.', {'nuevos': nuevos.join(', '), 'cantidadTexto': cantidadTexto(a.cupo, a.escala), 'cantidadSola': cantidadSola(a.cupo + sobra, a.escala), 'cantidadSola2': cantidadSola(sobra, a.escala)})
                : tr('{nuevos} entró al san. Ya está en la lista: colócale su turno.', {'nuevos': nuevos.join(', ')}));
      }
    } finally {
      _reconciliando = false;
    }
  }

  @override
  void initState() {
    super.initState();
    if (modoReal) {
      WidgetsBinding.instance.addObserver(this);
      _a = conFilasDelServidor(widget.san.id, _a);
      WidgetsBinding.instance.addPostFrameCallback((Duration _) => _reconciliar());
      entranSolosDeReal(widget.san.id).then((bool si) {
        if (mounted) setState(() => _entranSolos = si);
      }, onError: (Object _) {});
      // La caja negra apunta el san que se arma: si se recarga la página, se vuelve aquí.
      cajaNegra.armando(widget.san.id);
      // Abierto desde «Sanes sin terminar»: lo armado viene del borrador del servidor.
      final Armado? delBorrador = sanesReales.armadoPendiente.remove(widget.san.id);
      if (delBorrador != null) {
        _a = delBorrador;
        _sucio = true;
        _borradorOk = true;
      }
    }
    if (sinTerminar.de(widget.san.id) != null) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (!mounted) return;
        sinTerminar.abrir(widget.san.id);
        _guardarSinTerminar();
      });
    }
    // Al abrir por primera vez un san traído de Excel: quienes pidieron una fecha que no les cabe.
    if (estado.armadoDe(widget.san.id) == null) {
      final List<String> avisos = avisosDePedidos(widget.san);
      if (avisos.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((Duration _) {
          if (mounted) avisar(context, avisos.join(' '));
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    // Al volver a la pestaña: quien aceptó o ya no está se ve al momento.
    if (estado == AppLifecycleState.resumed) _reconciliar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reintento?.cancel();
    // Un cambio que esperaba su guardado se guarda igual al salir.
    if (_temporizador?.isActive ?? false) {
      _temporizador!.cancel();
      _guardarBorrador();
    }
    sinTerminar.cerrar();
    _lista.dispose();
    super.dispose();
  }

  /// Lo que pasa al tocar la razón de abajo: la lista se desplaza hasta donde falta algo.
  void _irALaRazon() {
    final Armado a = _a;
    GlobalKey? destino;
    int primeraIncompleta() {
      for (int i = 0; i < a.fechas.length; i++) {
        if (a.faltanEn(i) > 0) return i;
      }
      return -1;
    }

    if (a.sinDueno <= 0 && a.personasSinFecha == 0 && a.porAceptar.isNotEmpty) {
      destino = _clavePorAceptar;
    } else if (a.sinDueno > 0) {
      final int i = primeraIncompleta();
      destino = i >= 0 ? _claveDeFecha(i) : _claveSin;
    } else if (a.personasSinFecha > 0) {
      destino = _claveSin;
    } else if (primeraIncompleta() >= 0) {
      destino = _claveDeFecha(primeraIncompleta());
    } else if (a.sinTelefono > 0) {
      final List<Puesto> orden = <Puesto>[
        ...a.sinFecha,
        for (int i = 0; i < a.fechas.length; i++) ...a.puestosEn(i),
      ];
      for (final Puesto p in orden) {
        if (!modoReal && a.persona(p.personaId).telefono.trim().isEmpty &&
            !a.persona(p.personaId).sinApp &&
            p.personaId != a.organizaId) {
          if (p.fecha != null) setState(() => _abiertas.add(p.fecha!));
          destino = _claveDePuesto(p);
          break;
        }
      }
    }
    final GlobalKey? k = destino;
    if (k == null) return;
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      final BuildContext? c = k.currentContext;
      if (c == null || !mounted) return;
      Scrollable.ensureVisible(c,
          alignment: 0.1,
          duration: MediaQuery.disableAnimationsOf(c) ? Duration.zero : const Duration(milliseconds: 300),
          curve: Curves.easeOut);
    });
  }

  void _poner(Armado nuevo) {
    setState(() {
      _a = nuevo;
      _sucio = true;
      _errorGuardado = null;
    });
    if (modoReal) _programarBorrador();
    estado.guardarArmado(widget.san.id, nuevo);
    _guardarSinTerminar();
  }

  /// Se guarda solo: el estado completo de /armar queda en el san sin terminar.
  void _guardarSinTerminar() {
    final SinTerminar? st = sinTerminar.de(widget.san.id);
    if (st == null || _terminado) return;
    st.armado = _a;
    st.clave = _clave;
    st.enlace = _enlace;
    sinTerminar.guardar(st);
  }

  bool _terminado = false;

  Future<void> _salir() async {
    // En el modo real, lo pendiente se guarda antes de salir y solo se dice si se guardó.
    if (modoReal && (_temporizador?.isActive ?? false)) await _guardarBorrador();
    if (!mounted || !await _puedeSalir() || !mounted) return;
    final bool podia = Navigator.of(context).canPop();
    final bool guardado = modoReal
        ? _borradorOk && !_terminado
        : sinTerminar.de(widget.san.id) != null && !_terminado;
    volver(context, '/inicio');
    // Si se sale con un pop, lo avisa el PopScope; si se reemplaza la ruta, se avisa aquí.
    if (!podia && guardado) avisar(context, tr('Quedó guardado. Lo sigues cuando quieras.'));
  }

  String _fechaLarga(DateTime d) => '${fechaCorta(d)} ${d.year}';

  // ---------- Acciones ----------

  void _acomodar() {
    if (modoReal && _seSortea) {
      _sortearEnServidor();
      return;
    }
    final Armado antes = _a;
    final String? claveAntes = _clave;
    final int personasAntes = antes.personasSinFecha;
    final String semilla = generarClave();
    _aplicarAcomodo(antes, claveAntes, antes.acomodar(semilla: semilla), semilla, personasAntes);
  }

  /// Pone el resultado de [Armado.acomodar] (o del cierre de la elección) y lo cuenta. Con [cierre]
  /// el aviso empieza con «Elección cerrada.».
  void _aplicarAcomodo(Armado antes, String? claveAntes, ResultadoAcomodo r, String semilla,
      int personasAntes,
      {bool cierre = false}) {
    final int colocadas = personasAntes - r.armado.personasSinFecha;
    if (colocadas > 0) {
      estado.guardarSorteo(widget.san.id, cierre ? antes.sinEleccionAbierta : antes, semilla);
    }
    _poner(r.armado);
    // La clave se muestra solo si el sorteo decidió algo: se colocó a alguien.
    _ponerClave(colocadas > 0 ? semilla : claveAntes);
    void deshacer() {
      _poner(antes);
      _ponerClave(claveAntes);
    }

    final String noEncontre =
        tr('No encontré la forma de acomodar a todos. Vuelve a tocar “Acomodar” o pon a alguien a mano.');
    if (cierre) {
      final String cerrada = colocadas > 0
          ? tr('Elección cerrada. Sorteé a {colocadas} {v1}.', {'colocadas': colocadas, 'v1': colocadas == 1 ? tr('persona') : tr('personas')})
          : tr('Elección cerrada.');
      if (r.sinLugar.isEmpty) {
        avisar(context, r.agotado ? noEncontre : cerrada, accion: tr('Deshacer'), alTocar: deshacer);
        return;
      }
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (BuildContext hoja) => _HojaParaQueCuadre(
          resultado: r,
          armado: () => _a,
          alCambiar: _poner,
          alCambiarNumeros: _cambiarNumerosDe,
        ),
      ).then((_) {
        if (mounted) avisar(context, cerrada, accion: tr('Deshacer'), alTocar: deshacer);
      });
      return;
    }
    if (r.sinLugar.isEmpty) {
      final String texto = r.agotado
          ? noEncontre
          : r.armado.cuadra
          ? tr('Listo: acomodé a {colocadas} y las {fechas} fechas cuadran.', {'colocadas': colocadas, 'fechas': r.armado.fechas.length})
          : (colocadas == 0 ? tr('No había a quién acomodar.') : tr('Acomodé a {colocadas}.', {'colocadas': colocadas}));
      avisar(context, texto, accion: colocadas == 0 ? null : tr('Deshacer'), alTocar: deshacer);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaParaQueCuadre(
        resultado: r,
        armado: () => _a,
        alCambiar: _poner,
        alCambiarNumeros: _cambiarNumerosDe,
      ),
    ).then((_) {
      if (!mounted) return;
      if (r.agotado) {
        avisar(context, noEncontre, accion: colocadas == 0 ? null : tr('Deshacer'), alTocar: deshacer);
        return;
      }
      if (colocadas == 0) return;
      avisar(context, tr('Acomodé a {colocadas}.', {'colocadas': colocadas}), accion: tr('Deshacer'), alTocar: deshacer);
    });
  }

  // ---------- Que la gente elija ----------

  void _cerrarEleccion() {
    final Armado antes = _a;
    final String? claveAntes = _clave;
    final String semilla = generarClave();
    final CierreEleccion c = antes.cerrarEleccion(semilla: semilla);
    if (!c.cerro) {
      avisar(
          context,
          c.pendientes == 1
              ? tr('Primero acepta o di que no a la persona que falta.')
              : tr('Primero acepta o di que no a las {pendientes} personas que faltan.', {'pendientes': c.pendientes}));
      return;
    }
    final ResultadoAcomodo r = c.acomodo!;
    final int antesSin = antes.personasSinFecha;
    // El sorteo se aplica sobre el armado ya sin elección abierta.
    _aplicarAcomodo(antes, claveAntes, r, semilla, antesSin, cierre: true);
  }

  void _abrirEleccion() {
    // Con alguien que lleva una cantidad que no es de medio ni entera, no se abre: primero se corrige.
    final List<PersonaArmada> malas = _a.personasConCantidadMala;
    if (malas.isNotEmpty) {
      avisar(context,
          tr('{nombre} lleva una cantidad que no es de medio ni entera. Corrígela primero.', {'nombre': malas.first.nombre}));
      return;
    }
    _claveEnlace();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaEleccion(
        armado: () => _a,
        san: widget.san,
        clave: _claveEnlace,
        alAbrir: (Set<int> fechas, DateTime hasta) => _poner(_a.abrirEleccion(fechas, hasta)),
        alCerrar: () {
          if (!cerrarUnaVez(hoja)) return;
          _cerrarEleccion();
        },
      ),
    );
  }

  // idiomas: fuera
  static const List<(String, String)> _gentePedida = <(String, String)>[
    ('Nicolás Ferreira', '+18095550231'),
    ('Yahaira Montás', '+18295550232'),
    ('Brayan Taveras', '+18495550233'),
    ('Leidy Santana', '+18095550234'),
    ('Hugo Mercedes', '+18295550235'),
    ('Ámbar Valdez', '+18495550236'),
  ];
  // idiomas: dentro

  /// Demostración: llega el siguiente pedido de una lista fija de personas inventadas.
  void _llegaUnPedido() {
    final Armado a = _a;
    final int k = _demoPedidos;
    final (String, String) quien = _gentePedida[k % _gentePedida.length];
    final int esc = a.escala;
    // Alterna: elige la primera fecha abierta donde quepa · que se lo rifen · medio número.
    int cantidad = switch (k % 3) {
      0 => 2 * esc,
      1 => esc,
      _ => esc == 2 ? 1 : 3,
    };
    if (cantidad > a.sinDueno) cantidad = a.sinDueno;
    if (cantidad <= 0) {
      avisar(context, tr('Ya no queda espacio para más pedidos.'));
      return;
    }
    int? fecha;
    if (k % 3 != 1) {
      final List<int> libres = a.fechasElegibles(cantidad);
      fecha = libres.isEmpty ? null : libres.first;
    }
    final PedidoEleccion pedido = PedidoEleccion(
        a.idPedidoNuevo, miembroImportado(quien.$1, quien.$2), cantidad, fecha);
    final Armado nuevo = a.conPedido(pedido);
    if (identical(nuevo, a)) {
      avisar(context, tr('Ya no queda espacio para más pedidos.'));
      return;
    }
    _demoPedidos++;
    _poner(nuevo);
  }

  /// La clave del enlace de este san: la suya si la tiene; si no, se genera una y se guarda con el
  /// san sin terminar (nunca la de demostración de otro san).
  late String? _enlace = widget.san.clave ?? sinTerminar.de(widget.san.id)?.enlace;

  String _claveEnlace() {
    if (_enlace == null) {
      _enlace = generarClave();
      _guardarSinTerminar();
    }
    return _enlace!;
  }

  void _aceptar(PedidoEleccion p) {
    final Armado nuevo = _a.aceptarPedido(p.id);
    if (identical(nuevo, _a) && _a.porAceptar.any((PedidoEleccion q) => q.id == p.id)) {
      avisar(context,
          tr('A {nombre} ya no le cabe en la fecha que pidió. Dile que elija otra o acéptala sin fecha.', {'nombre': p.nombre}));
      return;
    }
    _poner(nuevo);
  }

  void _aceptarSinFecha(PedidoEleccion p) => _poner(_a.aceptarPedido(p.id, sinFecha: true));

  void _rechazar(PedidoEleccion p) {
    final Armado antes = _a;
    _poner(antes.rechazarPedido(p.id));
    avisar(context, tr('Le dije que no a {nombre}', {'nombre': p.nombre}), accion: tr('Deshacer'), alTocar: () => _poner(antes));
  }

  void _ponerClave(String? clave) {
    setState(() => _clave = clave);
    estado.guardarClaveArmado(widget.san.id, clave);
    _guardarSinTerminar();
  }

  /// Demostración: un san chico donde Raul J. no cabe completo y se ve «Para que cuadre».
  void _demoParaQueCuadre() {
    final Armado a = Armado(
      fechas: <DateTime>[DateTime(2027, 2, 28), DateTime(2027, 4, 12), DateTime(2027, 4, 28)],
      personas: <PersonaArmada>[
        PersonaArmada('p1', Gente.wanda),
        PersonaArmada('p2', Gente.ana),
        PersonaArmada('p3', Gente.pedro),
        PersonaArmada('p4', Gente.massiel),
        PersonaArmada('p5', miembroImportado('Raul Jimenez', '+18095550177')), // idiomas: no
      ],
      puestos: <Puesto>[
        Puesto('p1', 3, 0, true),
        Puesto('p2', 5, 0, false, true),
        Puesto('p3', 7, 1, false, true),
        Puesto('p4', 10, 2, false, true),
        Puesto('p5', 5),
      ],
      cupo: 30,
      porFecha: 10,
      tope: 10,
      cuota: 1000,
      escala: 1,
    );
    _ponerClave(null);
    _poner(a);
    _acomodar();
  }

  void _comoSeComprueba() {
    if (modoReal) {
      _comprobarReal();
      return;
    }
    final String? k = _clave;
    final SorteoGuardado? g = estado.sorteoDe(widget.san.id);
    if (k == null) return;
    // Sin la lista con la que se sorteó no se finge: la hoja lo dice y no ofrece repetir.
    final Armado? antes = g != null && g.clave == k ? g.antes : null;
    mostrarComoSeComprueba(
      context,
      clave: k,
      cifras: antes == null
          ? cifrasDelSorteo(_a.personasPorSortear, _a.personasConTurnoPedido)
          : cifrasDelSorteo(antes.personasPorSortear, antes.personasConTurnoPedido),
      repetir: antes == null
          ? null
          : () => repetirSorteo(antes, k, <String, int?>{
                for (final PersonaArmada p in _a.personas) p.miembro.nombre: _a.fechaDe(p.id),
              }),
    );
  }

  Future<void> _cambiarFecha(int i) async {
    final DateTime? nueva = await showDatePicker(
      context: context,
      initialDate: _a.fechas[i],
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
      helpText: tr('Cambiar la fecha {v1}', {'v1': i + 1}),
    );
    if (nueva == null || !mounted) return;
    final String? problema = _a.problemaDeFecha(i, nueva);
    if (problema != null) {
      avisar(context, problema);
      return;
    }
    _poner(_a.cambiarFecha(i, nueva));
  }

  /// Conectado: el tope de personas del san (nulo si no hay o el servidor no lo manda).
  int? get _topeP => modoReal && widget.san.sabePersonas ? widget.san.topePersonas : null;

  /// El tope de personas ya está lleno: no entra nadie nuevo (a quien ya está se le pueden dar más números).
  bool get _topeLleno => _topeP != null && _a.personas.length >= _topeP!;

  /// El tope de personas está lleno y quedan números sin dueño: solo se pueden repartir entre quienes ya están.
  bool get _repartirLibres => _topeLleno && _a.sinDueno > 0;

  /// Cuántos números más puede llevar [p] (el máximo que cabe, como en su hoja).
  int _maximoDe(Puesto p) {
    final Armado a = _a;
    final PersonaArmada persona = a.persona(p.personaId);
    final int otros = a.numerosDe(p.personaId) - p.numeros;
    int maximo = persona.excepcion ? a.cupo : a.tope - otros;
    if (p.numeros + a.sinDueno < maximo) maximo = p.numeros + a.sinDueno;
    if (p.fecha != null && p.numeros + a.faltanEn(p.fecha!) < maximo) maximo = p.numeros + a.faltanEn(p.fecha!);
    // Un turno con fecha lleva hasta lo que cobra una fecha; los números sin fecha de quien lleva varios
    // turnos (fechas a mano, 0.33.0) pueden ser más. Con sorteo, nadie pasa de lo que cobra una fecha.
    if ((p.fecha != null || (modoReal && _seSortea)) && maximo > a.porFecha) maximo = a.porFecha;
    return maximo < p.numeros ? p.numeros : maximo;
  }

  /// «− n +» en la fila de una persona para darle (o quitarle) números sin abrir su hoja.
  Widget _pasosDePuesto(Puesto p) {
    final int i = _a.puestos.indexWhere((Puesto x) => x.personaId == p.personaId && x.fecha == p.fecha);
    return _Pasos(
      valor: p.numeros,
      minimo: 1,
      maximo: _maximoDe(p),
      escala: _a.escala,
      quitar: _a.escala == 2 ? tr('Quitar medio número') : tr('Quitar un número'),
      agregar: _a.escala == 2 ? tr('Agregar medio número') : tr('Agregar un número'),
      alCambiar: (int v) {
        if (i >= 0) _poner(_a.cambiarPuesto(i, numeros: v, fecha: p.fecha));
      },
    );
  }

  String get _textoTopeLleno => tr('El san ya tiene sus {topeP} personas.', {'topeP': _topeP});

  void _abrirAgregar({int? fecha}) {
    if (_topeLleno) {
      avisar(context, _textoTopeLleno);
      return;
    }
    // Conectado: si ya no queda lugar, se agrega una fecha (y sus lugares) para que quepa alguien más;
    // al guardar, el servidor cambia el cupo (`cambiar_cupo`) antes de `armar_san`.
    if (modoReal && _a.sinDueno <= 0 && widget.san.calendario != null && _a.fechas.isNotEmpty) {
      final DateTime siguiente =
          fechasDePago(widget.san.calendario!, _a.fechas.last.add(const Duration(days: 1)), 1).first;
      _poner(_a.conOtraFecha(siguiente));
    }
    if (_a.sinDueno <= 0) {
      avisar(context, tr('Ya están los {cantidadSola} números repartidos.', {'cantidadSola': cantidadSola(_a.cupo, _a.escala)}));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaAgregar(
        armado: () => _a,
        fechaInicial: fecha,
        entranSolos: _entranSolos,
        alIrAlEnlace: _irAlEnlace,
        alAgregarConEnlace: _agregarConEnlace,
        alAgregar: (Miembro m, int numeros, int? f, bool sinApp) {
          _poner(_a.agregar(m, numeros, fecha: f, sinApp: sinApp).$1);
        },
      ),
    );
  }

  /// «Con su enlace»: se agrega YA en el servidor (`agregar_enlace`, que reserva sus números y crea su enlace)
  /// y luego en lo armado. Si falla, no se agrega nada y el error sube a la hoja.
  Future<({String mensaje, String fila, String nombre})> _agregarConEnlace(int numeros, String para, int? fecha) async {
    final String sanId = widget.san.id;
    if (_a.cupo != _cupoEnElServidor) await cambiarCupoReal(sanId, _a.cupo, _a.escala);
    final EnlaceNuevo e = await agregarEnlaceReal(sanId, numerosDelServidor(numeros, _a.escala), para: para);
    if (!mounted) return (mensaje: '', fila: e.fila, nombre: e.nombre);
    final (Armado nuevo, String id) = _a.agregar(miembroImportado(e.nombre, null), numeros, fecha: fecha, filaId: e.fila);
    _poner(nuevo);
    setState(() => _estadoGente[id] = 'invitado');
    return (mensaje: _mensajeDe(nuevo.persona(id), e.codigo), fila: e.fila, nombre: e.nombre);
  }

  /// «Cambiar los números de …»: abre la hoja de esa persona.
  void _cambiarNumerosDe(String personaId) {
    final int i = _a.puestos.indexWhere((Puesto p) => p.personaId == personaId);
    if (i < 0) return;
    _abrirPersona(_a.puestos[i]);
  }

  void _abrirPersona(Puesto puesto) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaPersona(
        moneda: widget.san.moneda,
        armado: () => _a,
        personaId: puesto.personaId,
        fecha: puesto.fecha,
        seSortea: modoReal && _seSortea,
        alCambiar: _poner,
        alQuitar: (Armado antes, String nombre) async {
          if (!cerrarUnaVez(hoja)) return;
          final PersonaArmada persona = _a.persona(puesto.personaId);
          if (modoReal && persona.filaId != null && !persona.sinApp) {
            // Existe en el servidor: se retira allá (y no se puede deshacer: su enlace ya murió).
            if (!await _retirarDelServidor(persona) || !mounted) return;
            _poner(_a.quitar(puesto.personaId));
            avisar(context, tr('{nombre} ya no está', {'nombre': nombre}));
            return;
          }
          _poner(antes.quitar(puesto.personaId));
          avisar(context, tr('{nombre} ya no está', {'nombre': nombre}), accion: tr('Deshacer'), alTocar: () => _poner(antes));
        },
      ),
    );
  }

  void _listo() {
    if (modoReal) {
      _guardarReal();
      return;
    }
    if (_a.eleccionAbierta) _a = _a.cerrarEleccion().armado;
    _terminado = true;
    sinTerminar.borrar(widget.san.id);
    final San armado = sanArmado(widget.san, _a);
    final NavigatorState nav = Navigator.of(context);
    final int dentro = armado.participaciones.length;
    nav.pushReplacement(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: '/san/${armado.id}'),
        builder: (BuildContext _) => PantallaSanNumeros(san: armado),
      ),
    );
    avisar(
      context,
      _a.fechas.length == 1 ? tr('Listo: armaste la fecha.') : tr('Listo: armaste las {fechas} fechas.', {'fechas': _a.fechas.length}),
      accion: tr('Invitar'),
      alTocar: () => nav.pushNamed(
        '/invitar',
        arguments: sanNuevoDeSan(armado, armado.totalNumeros, dentro),
      ),
    );
  }

  // ---------- Piezas ----------

  Widget _resumen(ThemeData t) {
    final Armado a = _a;
    final bool cuadra = a.cuadra;
    final TextStyle grande = t.textTheme.headlineSmall!.copyWith(fontWeight: FontWeight.w600);
    final TextStyle cifra = grande.copyWith(fontSize: 40);
    final int sin = a.personasSinFecha;
    final int tel = a.sinTelefono;
    // Con el tope de personas lleno y números libres, lo que de verdad falta es repartirlos entre quienes ya están
    // (con − n + en cada fila): esa es la razón del botón principal; «Acomodar» queda como texto.
    final bool repartir = _repartirLibres;
    final String segunda = (cuadra
            ? (a.fechas.length == 1
                ? tr('La fecha reparte {dinero}', {'dinero': widget.san.dinero(a.repartePorFecha)})
                : tr('Las {fechas} fechas reparten {dinero} cada una', {'fechas': a.fechas.length, 'dinero': widget.san.dinero(a.repartePorFecha)}))
            : tr('{fechasCompletas} de {contar}'
                '{v1}', {'fechasCompletas': a.fechasCompletas, 'contar': contar(a.fechas.length, tr('fecha completa'), tr('fechas completas')), 'v1': sin > 0 ? ' · $sin ${sin == 1 ? tr('persona sin fecha') : tr('personas sin fecha')}' : ''})) +
        (tel > 0 ? ' · ${tel == 1 ? tr('falta 1 teléfono') : tr('faltan {tel} teléfonos', {'tel': tel})}' : '');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            liveRegion: true,
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: <Widget>[
                Text.rich(
                  TextSpan(
                    style: grande,
                    children: <InlineSpan>[
                      // Conectado y con cambios que solo están en el borrador, «Cuadra» sería decir que ya quedó guardado.
                      TextSpan(text: cuadra ? (modoReal && _sucio ? tr('Cuadraría: ') : tr('Cuadra: ')) : tr('Quedan ')),
                      TextSpan(
                          text: cantidadSola(cuadra ? a.cupo : a.sinDueno, a.escala), style: cifra),
                      TextSpan(text: tr(' de {cantidadSola}', {'cantidadSola': cantidadSola(a.cupo, a.escala)})),
                    ],
                  ),
                ),
                if (!cuadra)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(tr('números sin dueño'), style: t.textTheme.bodyLarge),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Semantics(
            liveRegion: true,
            child: Text(
              segunda,
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 16),
          // El botón lleno es el paso que sigue: acomodar a quienes no tienen número, o agregar
          // a alguien. Los otros dos van debajo, iguales y lado a lado.
          Row(
            children: <Widget>[
              Expanded(
                child: repartir
                    ? FilledButton(
                        onPressed: _ocupado ? null : _irALaRazon,
                        child: Text(a.sinDueno == a.escala
                            ? tr('Repartir el número libre')
                            : tr('Repartir los {cantidadSola} números libres', {'cantidadSola': cantidadSola(a.sinDueno, a.escala)})),
                      )
                    : (sin == 0 && cuadra
                        // Con el san cuadrado el paso que sigue es «Listo» (abajo): agregar queda con borde.
                        ? OutlinedButton(
                            onPressed: _ocupado || _topeLleno ? null : () => _abrirAgregar(),
                            child: Text(tr('Agregar persona')),
                          )
                        : (sin > 0 && modoReal && _seSortea
                            // G18: en un san con sorteo en la app las fechas las sortea quien organiza cuando
                            // todos aceptan («Sortear» en el san): «Acomodar» aquí fallaba con invitaciones pendientes.
                            ? Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(tr('Las fechas salen por sorteo cuando todos acepten.'),
                                      style: t.textTheme.bodyLarge),
                                ),
                              )
                            : _botonAcomodar(sin))),
              ),
              if (sin > 0 && !repartir && !(modoReal && _seSortea)) const BotonAyuda(Ayudas.acomodar),
            ],
          ),
          if (repartir && sin > 0 && !(modoReal && _seSortea))
            Row(
              children: <Widget>[
                Flexible(
                  child: TextButton(
                    onPressed: _ocupado ? null : _acomodar,
                    child: Text(sin == 1 ? tr('Acomodar a quien falta') : tr('Acomodar a los que faltan ({sin})', {'sin': sin})),
                  ),
                ),
                const BotonAyuda(Ayudas.acomodar),
              ],
            ),
          if (_topeLleno) ...<Widget>[
            const SizedBox(height: 8),
            // Sin aviso del medio: «Quedan N» ya está en el título y en la barra de abajo.
            Semantics(
              liveRegion: true,
              child: Text(
                _textoTopeLleno,
                style: a.sinDueno > 0
                    ? t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)
                    : t.textTheme.bodyMedium,
              ),
            ),
          ],
          if (sin > 0 || a.eleccionAbierta || a.sinDueno > 0) ...<Widget>[
            const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (sin > 0)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _topeLleno ? null : () => _abrirAgregar(),
                        child: Text(tr('Agregar persona')),
                      ),
                    ),
                  if (!modoReal && sin > 0 && (a.eleccionAbierta || a.sinDueno > 0)) const SizedBox(width: 8),
                  if (!modoReal && (a.eleccionAbierta || a.sinDueno > 0))
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _abrirEleccion,
                        child: Text(a.eleccionAbierta ? tr('Elección abierta') : tr('Que la gente elija')),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (a.eleccionAbierta)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                tr('La gente puede elegir hasta el {fechaCorta}.', {'fechaCorta': fechaCorta(a.eligenHasta!)}),
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }

  Widget _porAceptar(ThemeData t) {
    final Armado a = _a;
    if (a.porAceptar.isEmpty && !a.eleccionAbierta) return const SizedBox.shrink();
    final List<Widget> hijos = <Widget>[
      for (final PedidoEleccion p in a.porAceptar)
        Fila(
          inicio: AvatarPersona(p.miembro),
          titulo: p.nombre,
          subtitulo: '${_numerosTexto(p.cantidad, a.escala)} · '
              '${p.fecha == null ? tr('que se lo rifen') : tr('pidió el {fechaCorta}{v1}', {'fechaCorta': fechaCorta(a.fechas[p.fecha!]), 'v1': a.pedidoVigente(p) ? '' : tr(' (ya no se puede elegir)')})}',
          pie: Row(
            children: <Widget>[
              if (p.telefono.isNotEmpty)
                Expanded(
                  child: Text(
                    celularBonito(p.telefono),
                    style: t.textTheme.labelMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                )
              else
                const Spacer(),
              if (a.pedidoVigente(p))
                FilledButton.tonal(onPressed: () => _aceptar(p), child: Text(tr('Aceptar')))
              else
                FilledButton.tonal(
                    onPressed: () => _aceptarSinFecha(p), child: Text(tr('Aceptar sin fecha'))),
              const SizedBox(width: 8),
              TextButton(onPressed: () => _rechazar(p), child: Text(tr('No'))),
            ],
          ),
        ),
    ];
    return KeyedSubtree(
      key: _clavePorAceptar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (a.porAceptar.isNotEmpty)
            Grupo(titulo: tr('Por aceptar ({porAceptar})', {'porAceptar': a.porAceptar.length}), sangria: 60, hijos: hijos),
          if (a.eleccionAbierta)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  DemoDePantalla(
                    id: 'pedido-armar',
                    titulo: tr('Llega un pedido'),
                    detalle: tr('Entra un pedido de números por aceptar.'),
                    alTocar: _llegaUnPedido,
                  ),
                  DemoDePantalla(
                    id: 'fecha-limite-armar',
                    titulo: tr('Llega la fecha límite'),
                    detalle: tr('Cierra la elección y reparte con sorteo los números que faltan.'),
                    alTocar: _cerrarEleccion,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _lineaClave(ThemeData t) {
    final String? k = _clave;
    // En el modo real solo se enseña la clave del sorteo del servidor.
    if (k == null || (modoReal && (!_seSortea || _sucio))) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          // Tocar la clave la copia.
          Semantics(
            button: true,
            hint: tr('Copia la clave'),
            child: InkWell(
              onTap: () => copiarClaveDeSorteo(context, k),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  child: Text(
                    tr('Los que no pidieron turno se sortearon · clave {k}', {'k': k}),
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            ),
          ),
          TextButton(onPressed: _comoSeComprueba, child: Text(tr('¿Cómo se comprueba?'))),
        ],
      ),
    );
  }

  Widget _sinFecha(ThemeData t) {
    final List<Puesto> sin = _a.sinFecha;
    if (sin.isEmpty) return const SizedBox.shrink();
    return KeyedSubtree(
      key: _claveSin,
      child: Grupo(
        titulo: tr('Sin turno todavía ({personasSinFecha})', {'personasSinFecha': _a.personasSinFecha}),
        sangria: 60,
        hijos: <Widget>[
          SeparadorGrupo(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                textoNoPidieronTurno(sorteoEnLaApp: modoReal && _seSortea),
                style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ),
          ),
          // Cada persona una sola vez (0.33.0: «Rafael · 1 sin fecha» si ya tiene otros turnos).
          for (final Puesto p in <Puesto>[
            for (int k = 0; k < sin.length; k++)
              if (sin.indexWhere((Puesto q) => q.personaId == sin[k].personaId) == k) sin[k],
          ])
            _filaPuesto(
              t,
              p,
              subtitulo: _a.fechasDe(p.personaId).isEmpty && _a.pendientesDe(p.personaId) <= _a.porFecha
                  ? tr('{numerosTexto} · cobra {dinero}', {'numerosTexto': _numerosTexto(p.numeros, _a.escala), 'dinero': widget.san.dinero(_a.montoDe(p.numeros))})
                  : tr('{cantidadCorta} sin fecha', {'cantidadCorta': cantidadCorta(_a.pendientesDe(p.personaId), _a.escala)}),
            ),
        ],
      ),
    );
  }

  // El «?» de «Con excepción» y de «Turno pedido» sale una sola vez por pantalla, en la primera
  // fila que lleva la marca, no en cada fila de la lista. Se reinicia en cada `build`.
  bool _vioExcepcion = false;
  bool _vioPedido = false;

  Widget _marcaConAyuda(ThemeData t, String marca, TextoAyuda ayuda, {required bool primera}) {
    final Widget texto = Text(
      marca,
      style: t.textTheme.labelMedium!
          .copyWith(color: t.colorScheme.secondary, fontWeight: FontWeight.w600),
    );
    if (!primera) return texto;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[texto, BotonAyuda(ayuda)],
    );
  }

  /// «Invitación 1» (lo que pone el servidor cuando nadie dijo para quién es) -> «Sin nombre (enlace 1)».
  String? _enlaceSinNombre(String nombre) {
    final RegExpMatch? m = RegExp(r'^Invitación (\d+)\.?$').firstMatch(nombre.trim());
    return m == null ? null : tr('Sin nombre (enlace {group})', {'group': m.group(1)});
  }

  /// G19: «Invitaciones · 2 sin aceptar ›»: sale siempre que haya alguien con enlace.
  /// Hay personas «con su enlace» o de una lista (sin marca de «la llevo yo»): «Listo» es el paso de enviar las invitaciones.
  bool get _hayParaInvitar =>
      modoReal && _a.personas.any((PersonaArmada p) => p.id != _a.organizaId && !p.sinApp);

  /// El paso que sigue: con «Listo» encendido, «Acomodar» va con borde (nunca dos botones llenos).
  Widget _botonAcomodar(int sin) {
    final bool listoEncendido = (_razon == null || _soloFaltaGente) && !_ocupado;
    final bool sinCupo = _ocupado || (sin == 0 && _topeLleno);
    final VoidCallback? alTocar = sinCupo ? null : (sin > 0 ? _acomodar : () => _abrirAgregar());
    final Widget texto = Text(sin == 0
        ? tr('Agregar persona')
        : (sin == 1 ? tr('Acomodar a quien falta') : tr('Acomodar a los que faltan ({sin})', {'sin': sin})));
    return listoEncendido
        ? OutlinedButton(onPressed: alTocar, child: texto)
        : FilledButton(onPressed: alTocar, child: texto);
  }

  Widget _filaInvitaciones() {
    final Set<String> ids = <String>{for (final PersonaArmada p in _a.personas) p.id};
    final List<String> conEnlace = <String>[
      for (final MapEntry<String, String> e in _estadoGente.entries)
        if (e.value == 'invitado' && ids.contains(e.key)) e.key,
    ];
    // H10: un solo nombre para lo mismo, el mismo de la pestaña Cobros del san: «sin aceptar» (que se haya mandado o
    // no solo se sabe en este dispositivo).
    final String cuenta = tr('{conEnlace} sin aceptar', {'conEnlace': conEnlace.length});
    return Grupo(
      margen: const EdgeInsets.only(top: 12),
      hijos: <Widget>[
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.invitacion),
          titulo: tr('Invitaciones · {cuenta}', {'cuenta': cuenta}),
          flecha: true,
          alTocar: () => unaVez('ver-invitaciones', () async {
            await Navigator.of(context).pushNamed('/invitaciones/${widget.san.id}');
            if (mounted) _reconciliar();
          }),
        ),
      ],
    );
  }

  Widget _filaPuesto(ThemeData t, Puesto p, {required String subtitulo, Widget? fin}) {
    final PersonaArmada persona = _a.persona(p.personaId);
    final bool ayudaExcepcion = persona.excepcion && !_vioExcepcion;
    final bool ayudaPedido = p.pedido && !_vioPedido;
    if (persona.excepcion) _vioExcepcion = true;
    if (p.pedido) _vioPedido = true;
    return KeyedSubtree(
      key: _claveDePuesto(p),
      child: Fila(
      // G17: sin «para quién», el servidor lo llama «Invitación n»; aquí se dice lo que es.
      inicio: _enlaceSinNombre(persona.nombre) != null
          ? const CuadritoIcono(IconoMiSan.invitacion)
          : AvatarPersona(persona.miembro),
      titulo: _enlaceSinNombre(persona.nombre) ?? persona.nombre,
      tituloSuave: _enlaceSinNombre(persona.nombre) != null,
      marca: persona.miembro == yo ? tr('Tú') : null,
      subtitulo: subtitulo,
      fin: fin ?? (_repartirLibres ? _pasosDePuesto(p) : null),
      pie: (p.pedido ||
              p.eligio ||
              persona.excepcion ||
              persona.sinApp ||
              (!modoReal && persona.telefono.trim().isEmpty && p.personaId != _a.organizaId) ||
              (modoReal && persona.filaId != null && !persona.sinApp) ||
              _a.marcas[p.personaId] == Armado.marcaCambiado ||
              (p.fecha == null && _a.notaSinFecha(p.personaId) != null))
          ? Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (_a.marcas[p.personaId] == Armado.marcaCambiado) ...<Widget>[
                  Text(
                    tr('Turno cambiado · avísale'),
                    style: t.textTheme.labelMedium!
                        .copyWith(color: context.col.pendiente, fontWeight: FontWeight.w600),
                  ),
                  TextButton(
                    onPressed: () => _poner(_a.sinMarca(p.personaId)),
                    child: Text(tr('Ya le avisé')),
                  ),
                ],
                if (p.fecha == null && _a.notaSinFecha(p.personaId) != null)
                  Text(
                    _a.notaSinFecha(p.personaId)!,
                    style: t.textTheme.labelMedium!
                        .copyWith(color: context.col.pendiente, fontWeight: FontWeight.w600),
                  ),
                if (p.eligio)
                  Text(
                    tr('Eligió este turno'),
                    style: t.textTheme.labelMedium!
                        .copyWith(color: t.colorScheme.secondary, fontWeight: FontWeight.w600),
                  ),
                if (persona.excepcion)
                  _marcaConAyuda(t, tr('Con excepción'), Ayudas.conExcepcion, primera: ayudaExcepcion),
                if (p.pedido)
                  _marcaConAyuda(t, tr('Turno pedido'), Ayudas.turnoPedido, primera: ayudaPedido),
                if (persona.sinApp)
                  Text(
                    tr('Sin la app · la llevas tú'),
                    style: t.textTheme.labelMedium!
                        .copyWith(color: t.colorScheme.secondary, fontWeight: FontWeight.w600),
                  ),
                if (modoReal && persona.filaId != null && !persona.sinApp) ..._marcasDeEnlace(t, persona),
                if (!modoReal && persona.telefono.trim().isEmpty && !persona.sinApp && p.personaId != _a.organizaId)
                  Text(
                    tr('Falta el teléfono'),
                    style: t.textTheme.labelMedium!
                        .copyWith(color: context.col.pendiente, fontWeight: FontWeight.w600),
                  ),
              ],
            )
          : null,
      alTocar: () => _abrirPersona(p),
    ),
    );
  }

  /// Conectado: lo de quien ya existe en el servidor: si aceptó, si ya no está, y cómo mandarle su invitación.
  List<Widget> _marcasDeEnlace(ThemeData t, PersonaArmada persona) {
    final String est = _estadoGente[persona.id] ?? 'invitado';
    final String? codigo = persona.filaId == null ? null : codigosPorFila[persona.filaId!];
    TextStyle? estilo(Color c) => t.textTheme.labelMedium!.copyWith(color: c, fontWeight: FontWeight.w600);
    if (est == 'activo') return <Widget>[Text(tr('Aceptó'), style: estilo(t.colorScheme.secondary))];
    if (est == 'ya no') {
      return <Widget>[
        Text(tr('Ya no está'), style: estilo(context.col.pendiente)),
        TextButton(onPressed: () => _quitarDeArmar(persona), child: Text(tr('Quitar'))),
      ];
    }
    return <Widget>[
      Text(tr('Sin aceptar'), style: estilo(context.col.pendiente)),
      if (codigo != null) ...<Widget>[
        TextButton(onPressed: () => _enviarInvitacion(persona, codigo), child: Text(tr('Enviarle la invitación'))),
        TextButton(onPressed: () => _copiarInvitacion(persona, codigo), child: Text(tr('Copiar el mensaje'))),
      ],
    ];
  }

  String _mensajeDe(PersonaArmada persona, String codigo) =>
      mensajeInvitacionDeArmado(widget.san, _a, persona, enlace: enlacePersonal(codigo));

  void _enviarInvitacion(PersonaArmada persona, String codigo) {
    final String fila = persona.filaId!;
    unaVez('invitacion-$fila', () async {
      final String mensaje = _mensajeDe(persona, codigo);
      marcarEnviada(fila);
      abrirEnlaceUnaVez(urlWhatsApp(sanesReales.telefonoDeFila(fila), texto: mensaje));
    });
  }

  void _copiarInvitacion(PersonaArmada persona, String codigo) {
    Clipboard.setData(ClipboardData(text: _mensajeDe(persona, codigo)));
    avisar(context, tr('Copiamos el mensaje de {nombre}', {'nombre': persona.nombre}));
  }

  /// Quita de Armar a quien ya no está en el servidor (sin llamar al servidor).
  void _quitarDeArmar(PersonaArmada persona) {
    final Armado antes = _a;
    _poner(antes.quitar(persona.id));
    avisar(context, tr('{nombre} ya no está', {'nombre': persona.nombre}));
  }

  /// Quita a quien existe en el servidor: con enlace y sin aceptar, confirma y retira la invitación (su enlace
  /// deja de servir); si ya entró, no se puede desde aquí. Verdadero si se puede quitar de Armar.
  Future<bool> _retirarDelServidor(PersonaArmada persona) async {
    final String? fila = persona.filaId;
    if (!modoReal || fila == null || persona.sinApp) return true;
    final String est = _estadoGente[persona.id] ?? 'invitado';
    if (est == 'activo') {
      if (mounted) avisar(context, tr('Ya entró al san'));
      return false;
    }
    if (est == 'ya no') return true;
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(tr('¿Quitar a {nombre}?', {'nombre': persona.nombre})),
        content: Text(tr('Su enlace dejará de servir.')),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(ctx, false), child: Text(tr('Cancelar'))),
          FilledButton(onPressed: () => cerrarUnaVez(ctx, true), child: Text(tr('Quitar'))),
        ],
      ),
    );
    if (si != true) return false;
    try {
      await retirarInvitacionReal(widget.san.id, fila);
      return true;
    } on ErrorDeServidor catch (e) {
      if (mounted) avisar(context, e.mensaje);
      return false;
    }
  }

  Widget _tira(int i) {
    final ColoresMiSan col = context.col;
    final int esc = _a.escala;
    final int tomadas = _a.ocupadosEn(i);
    final int apartadas = _a.apartadoEn(i);
    final int total = _a.porFecha;
    // Cada casilla es un número; con medio número, la mitad izquierda se pinta si solo hay medio.
    final int casillas = (total + esc - 1) ~/ esc;
    return SeparadorGrupo(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Semantics(
          container: true,
          label: apartadas > 0
              ? tr('{cantidadSola} tomados y {cantidadSola2} apartados de {cantidadSola3}', {'cantidadSola': cantidadSola(tomadas, esc), 'cantidadSola2': cantidadSola(apartadas, esc), 'cantidadSola3': cantidadSola(total, esc)})
              : tr('{cantidadSola} de {cantidadSola2} números tomados', {'cantidadSola': cantidadSola(tomadas, esc), 'cantidadSola2': cantidadSola(total, esc)}),
          excludeSemantics: true,
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: <Widget>[
              for (int c = 0; c < casillas; c++)
                _Casilla(
                  llena: tomadas >= (c + 1) * esc,
                  media: esc == 2 && tomadas == c * esc + 1,
                  apartada: tomadas < (c + 1) * esc && tomadas + apartadas > c * esc,
                  relleno: col.secundarioClaro,
                  borde: col.primario,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cabeza(ThemeData t, int i, {bool editar = true}) {
    final ColoresMiSan col = context.col;
    final int faltan = _a.faltanEn(i);
    final bool completa = faltan == 0;
    return SeparadorGrupo(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 24,
              child: Text('${i + 1}', style: t.textTheme.titleMedium),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('${fechaCortaInicial(_a.fechas[i])} ${_a.fechas[i].year}', style: t.textTheme.bodyLarge),
                  if (_a.eleccionAbierta && _a.abiertas.contains(i) && _a.faltanEn(i) > 0)
                    Text(
                      tr('Se puede elegir'),
                      style: t.textTheme.labelMedium!
                          .copyWith(color: col.primario, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            if (editar)
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 20),
                tooltip: tr('Cambiar la fecha {v1}', {'v1': i + 1}),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => _cambiarFecha(i),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: completa
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        IconoMS(IconoMiSan.verificado, tam: 18, color: col.secundario),
                        const SizedBox(width: 4),
                        Text(tr('Completa'), style: t.textTheme.labelLarge),
                      ],
                    )
                  : Text(
                      tr('Faltan {cantidadSola}', {'cantidadSola': cantidadSola(faltan, _a.escala)}),
                      style: t.textTheme.labelLarge!.copyWith(color: col.primario),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ayuda(ThemeData t, int i) {
    final int faltan = _a.faltanEn(i);
    final int tope = _a.tope < faltan ? _a.tope : faltan;
    final List<List<(int, int)>> formas = sugerenciasCupo(faltan, tope, _a.escala);
    return SeparadorGrupo(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Text(
          _a.escala != 1
              ? tr('Caben {cantidadSola}: {formas}', {'cantidadSola': cantidadSola(faltan, _a.escala), 'formas': formas.map((List<(int, int)> f) => textoSugerencia(f, _a.escala)).join(' · ')})
              : faltan == 1
                  ? tr('Queda 1 número libre en esta fecha.')
                  : tr('Quedan {faltan} números libres en esta fecha: {v1}.', {'faltan': faltan, 'v1': tope > 1 ? tr('una persona puede llevar hasta {tope}', {'tope': tope}) : tr('uno por persona')}),
          style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }

  /// H5: «1 número», o «1 de sus 2 números» si la persona cobra el resto en otras fechas.
  String _numerosDePuesto(Armado a, Puesto p) => textoNumerosDePuesto(p.numeros, a.numerosDe(p.personaId), a.escala);

  Widget _bloqueFecha(ThemeData t, int i) {
    final Armado a = _a;
    final List<Puesto> gente = a.puestosEn(i);
    final bool completa = a.faltanEn(i) == 0;
    // Una fecha con alguien a quien falta avisarle del cambio de turno se muestra abierta.
    final bool abierta = _abiertas.contains(i) ||
        (completa &&
            gente.any((Puesto p) =>
                (!modoReal &&
                    a.persona(p.personaId).telefono.trim().isEmpty &&
                    !a.persona(p.personaId).sinApp &&
                    p.personaId != a.organizaId) ||
                a.marcas[p.personaId] == Armado.marcaCambiado));
    // Una fecha completa y plegada es un bloque corto: el número, la fecha y «Completa», y debajo
    // los nombres. La tira y el lápiz aparecen al abrirla.
    final bool plegada = completa && !abierta;
    Widget fila(Puesto p) => _filaPuesto(
          t,
          p,
          subtitulo: _numerosDePuesto(a, p),
          fin: Text(
            widget.san.dinero(a.montoDe(p.numeros)),
            style: t.textTheme.bodyMedium!.copyWith(
              fontFamily: familiaLetra,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        );
    final List<Widget> hijos = <Widget>[_cabeza(t, i, editar: !plegada), if (!plegada) _tira(i)];
    if (completa) {
      final String linea = gente
          .map((Puesto p) => '${a.persona(p.personaId).miembro.corto} · ${_numerosDePuesto(a, p)}')
          .join(', ');
      hijos.add(SeparadorGrupo(
        child: Semantics(
          button: true,
          expanded: abierta,
          label: tr('{v1} la lista de la fecha {v2}: {linea}', {'v1': abierta ? tr('Cerrar') : tr('Abrir'), 'v2': i + 1, 'linea': linea}),
          excludeSemantics: true,
          child: InkWell(
            onTap: () => setState(() {
              if (!_abiertas.add(i)) _abiertas.remove(i);
            }),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text(linea, style: t.textTheme.bodyMedium)),
                  Icon(
                    abierta ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ));
      if (abierta) hijos.addAll(<Widget>[for (final Puesto p in gente) fila(p)]);
    } else {
      if (gente.isEmpty) {
        hijos.add(SeparadorGrupo(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(tr('Nadie cobra todavía en esta fecha.'), style: t.textTheme.bodyMedium),
          ),
        ));
      } else {
        hijos.addAll(<Widget>[for (final Puesto p in gente) fila(p)]);
      }
      hijos.add(Fila(
        inicio: Icon(Icons.add_rounded, color: t.colorScheme.primary),
        titulo: tr('Agregar aquí'),
        alTocar: _topeLleno ? null : () => _abrirAgregar(fecha: i),
      ));
      hijos.add(_ayuda(t, i));
    }
    return KeyedSubtree(
      key: _claveDeFecha(i),
      child: Grupo(
        margen: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        sangria: 60,
        hijos: hijos,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _vioExcepcion = false;
    _vioPedido = false;
    final ThemeData t = Theme.of(context);
    final San s = widget.san;
    final String? razon = _razon;
    return Scaffold(
      appBar: AppBar(
        title: TituloSeGuarda(tr('Armar el san'), pendiente: modoReal && _sucio),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: tr('Volver'),
          onPressed: _salir,
        ),
      ),
      body: PopScope(
        // Con cambios sin guardar por falta de internet, atrás pregunta antes de salir.
        canPop: !(modoReal && _sinRed),
        onPopInvokedWithResult: (bool didPop, Object? _) {
          if (!didPop && modoReal && _sinRed) {
            _salir();
            return;
          }
          final bool guardado = modoReal ? _borradorOk : sinTerminar.de(widget.san.id) != null;
          if (didPop && !_terminado && guardado) {
            avisar(context, tr('Quedó guardado. Lo sigues cuando quieras.'));
          }
        },
        child: SingleChildScrollView(
        controller: _lista,
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (modoReal && sanesReales.franjaArmar[widget.san.id] != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Semantics(liveRegion: true, child: ErrorConIcono(sanesReales.franjaArmar[widget.san.id]!)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              tr('{nombre} · {dinero} por número · {contar} de {dinero2}', {'nombre': s.nombre, 'dinero': s.dinero(_a.cuota), 'contar': contar(_a.fechas.length, tr('fecha'), tr('fechas')), 'dinero2': s.dinero(_a.repartePorFecha)}),
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
          _resumen(t),
          if (modoReal && _a.sinDueno > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: TextButton.icon(
                  icon: const Icon(Icons.link_rounded),
                  label: Text(tr('Enlace general del san')),
                  onPressed: _irAlEnlace,
                ),
              ),
            ),
          if (modoReal && _estadoGente.values.any((String e) => e == 'invitado'))
            _filaInvitaciones(),
          if (widget.san.id == 'cooperativa')
            DemoDePantalla(
              id: 'para-que-cuadre',
              titulo: tr('Alguien no cabe completo'),
              detalle: tr('Arma un san chico donde una persona no cabe completa en ninguna fecha.'),
              alTocar: _demoParaQueCuadre,
            ),
          _porAceptar(t),
          _lineaClave(t),
          _sinFecha(t),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            child: Semantics(
              header: true,
              child: Text(tr('Fechas'), style: t.textTheme.titleMedium),
            ),
          ),
          for (int i = 0; i < _a.fechas.length; i++) _bloqueFecha(t, i),
        ],
        ),
        ),
      ),
      bottomNavigationBar: BarraInferior(
        hijos: <Widget>[
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (_errorGuardado != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ErrorConIcono(_errorGuardado!),
                  ),
                if (modoReal && _sinRed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ErrorConIcono(tr('Sin conexión: tus cambios se guardarán cuando vuelva la señal.')),
                  ),
                if (razon != null && _soloFaltaGente)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_lineaSoloGente, textAlign: TextAlign.center, style: t.textTheme.labelLarge),
                  )
                else if (razon != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Semantics(
                      button: true,
                      label: tr('{razon}, ir', {'razon': razon}),
                      excludeSemantics: true,
                      child: TextButton(
                        onPressed: _irALaRazon,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                razon,
                                textAlign: TextAlign.center,
                                style: t.textTheme.labelLarge,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.arrow_forward_rounded, size: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: (razon == null || _soloFaltaGente) && !_ocupado ? _listo : null,
                  child: Text(razon != null && _soloFaltaGente ? tr('Guardar y seguir después') : (_hayParaInvitar ? tr('Listo: enviar las invitaciones') : tr('Listo'))),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
