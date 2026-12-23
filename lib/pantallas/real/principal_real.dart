import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../calculadora.dart' show DatosCalculadora;
import '../../datos.dart' show Moneda, San, fechaLarga, hoy, puedeOrganizar, sanPorId, sanesDelServidor, sumaDeMonedas;
import '../../idioma.dart';
import '../../real/pagos_reales.dart' show CuotaReal, PagoReal;
import '../../real/acciones_reales.dart' show InvitacionReal, verInvitacionReal;
import '../../real/admin_real.dart';
import '../../real/avisos_reales.dart';
import '../../real/cambios_reales.dart';
import '../../real/divisiones_reales.dart';
import '../../real/formas_de_cobro.dart';
import 'division_real.dart' show filasDeDivisionesReal;
import '../../real/textos_legales.dart' show correoDeSoporte, versionDeTerminos;
import '../../real/celular_propio.dart';
import '../../real/whatsapp_real.dart' show waPropio;
import '../../real/conectado.dart' show hojaProximaEntrega, textoProximaEntrega;
import '../../paises.dart' show celularBonito;
import '../../main.dart' show ColumnaCentrada, rutaVisible;
import '../../real/fallos.dart';
import '../../real/opiniones.dart';
import '../../real/persona_real.dart';
import '../../real/personas_san.dart' show textoTeInvito;
import '../../real/sanes_reales.dart';
import '../../real/sesion_real.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/muestra_de_lista.dart';
import '../../version/aviso_apk.dart' show AvisoApkEnInicio;
import '../../servidor/modo.dart' show esEntornoDePrueba;
import '../../version/version.dart';
import '../../widgets/banda.dart';
import '../../widgets/barra_pestanas.dart';
import '../../widgets/grupo.dart';
import '../../widgets/iconos.dart';
import '../../widgets/iniciales.dart';
import '../../widgets/marca.dart';
import '../../widgets/marco_escritorio.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import '../../widgets/resumen_san.dart';
import '../nuevo.dart' show argumentoPasarSan;
import 'opinion_real.dart';
import 'rutas_real.dart' show nuevoPendiente;
import 'pagos_escritorio.dart';
import '../../widgets/ficha_te_toca.dart';
import 'barra_san_real.dart' show borrarBorradorConAviso, seguirBorradorReal;
import 'pagos_real.dart'
    show ArgumentosPagarReal, diaYFecha, filasDePagosReal, hijosDePagosTelefono, queDePagosPorConfirmar, resumenDePagosReal;
import '../../widgets/piezas_telefono.dart';
import '../../widgets/tarjeta_san.dart' show TarjetaSan, sanVivo, textoDeEstadoSan;
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/selector_idioma.dart';

/// Lo que se dice de los pagos mientras no están conectados.
String get textoPagosLuego => tr('Cuando tengas cuotas que pagar o pagos que confirmar, salen aquí.');

/// El estado para la línea del rol: «se está armando», «en marcha»…
String textoDeEstadoEnLinea(String estado) {
  switch (estado) {
    case 'formando':
      return tr('se está armando');
    case 'activo':
      return tr('en marcha');
    default:
      return textoDeEstadoSan(estado).toLowerCase();
  }
}

/// El armazón del modo real con sesión: el mismo de la maqueta (banda, barra de 4 pestañas).
/// Carga mi persona y mis sanes una vez y las cuatro pestañas las comparten.
class PantallaPrincipalReal extends StatefulWidget {
  const PantallaPrincipalReal({super.key, this.pestana = 0});

  final int pestana;

  @override
  State<PantallaPrincipalReal> createState() => _EstadoPrincipalReal();
}

class _EstadoPrincipalReal extends State<PantallaPrincipalReal> with WidgetsBindingObserver {
  late int _actual = widget.pestana.clamp(0, 3).toInt();
  PersonaReal? _persona;
  String? _error;
  bool _verMasOrganizar = false;
  bool _cargando = true;

  /// Los sanes ya armados con el modelo de la maqueta (los lee [sanesReales]).
  List<San> get _sanes => sanesReales.cargado ? sanesDelServidor : const <San>[];

  @override
  void initState() {
    super.initState();
    sanesReales.addListener(_repintar);
    cambiosReales.addListener(_repintar);
    divisionesReales.addListener(_repintar);
    formasDeCobro.addListener(_repintar);
    avisosReales.addListener(_repintar);
    celularPropio.addListener(_repintar);
    waPropio.addListener(_repintar);
    WidgetsBinding.instance.addObserver(this);
    adminReal.addListener(_repintar);
    opiniones.addListener(_quizaOpinar);
    rutaVisible.addListener(_quizaOpinar);
    pestanaPrincipal.addListener(_alElegirEnRiel);
    // El riel de computadora marca la pestaña con la que abrió esta pantalla.
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted) pestanaPrincipal.value = _actual;
    });
    _cargar();
  }

  /// El riel (o la barra) cambió de pestaña.
  void _alElegirEnRiel() {
    final int i = pestanaPrincipal.value.clamp(0, 3).toInt();
    if (!mounted || i == _actual) return;
    ocultarAviso();
    setState(() => _actual = i);
    if (i == 3) _leerCelularYWhatsApp();
  }

  /// El celular y el WhatsApp se vuelven a leer al entrar a Perfil y al volver a la app (0.38.1): la validación
  /// ocurre en WhatsApp, fuera de la app.
  void _leerCelularYWhatsApp() {
    if (_persona == null || sesionReal.actual == null) return;
    celularPropio.cargar();
    waPropio.cargar();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed) _leerCelularYWhatsApp();
  }

  @override
  void dispose() {
    sanesReales.removeListener(_repintar);
    cambiosReales.removeListener(_repintar);
    divisionesReales.removeListener(_repintar);
    formasDeCobro.removeListener(_repintar);
    avisosReales.removeListener(_repintar);
    celularPropio.removeListener(_repintar);
    waPropio.removeListener(_repintar);
    WidgetsBinding.instance.removeObserver(this);
    adminReal.removeListener(_repintar);
    opiniones.removeListener(_quizaOpinar);
    rutaVisible.removeListener(_quizaOpinar);
    pestanaPrincipal.removeListener(_alElegirEnRiel);
    super.dispose();
  }

  void _repintar() {
    if (mounted) setState(() {});
  }

  bool _preguntandoOpinion = false;

  /// Tras algo bueno (pago confirmado, cuota pagada, san empezado), al volver a una pantalla principal se
  /// le pregunta una sola vez por sesión cómo le ha ido. Solo si la cuenta tiene 3 días o más, no opinó ni
  /// dijo «Ahora no» en 30 días y no acaba de ver la franja de un fallo.
  Future<void> _quizaOpinar() async {
    final String? momento = opiniones.momentoPendiente;
    final PersonaReal? p = _persona;
    if (momento == null || p == null || _preguntandoOpinion || opiniones.preguntadaEnSesion || !mounted) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    if (const <String>['/inicio', '/sanes', '/pagos', '/perfil'].contains(rutaVisible.value) == false) return;
    if (fallos.franjaReciente()) return;
    _preguntandoOpinion = true;
    try {
      final ({bool disponible, DateTime? cuando}) u = await miUltimaOpinionReal();
      if (!mounted || !u.disponible || opiniones.momentoPendiente == null) return;
      final DateTime ahora = DateTime.now();
      if (!opinionToca(
        cuentaCreada: p.creada,
        ultimaOpinion: u.cuando,
        ultimoAhoraNo: opiniones.ultimoAhoraNo,
        ahora: ahora,
        franjaReciente: fallos.franjaReciente(),
      )) {
        return;
      }
      opiniones.preguntadaEnSesion = true;
      final String? m = opiniones.tomarMomento();
      final bool mando = await mostrarHojaOpinion(context, momento: m);
      if (!mando) {
        opiniones.guardarAhoraNo(DateTime.now());
      } else if (mounted) {
        avisar(context, tr('Gracias por tu opinión.'));
      }
    } on ErrorDeServidor {
      // Preguntar es un extra: si falla, no se le dice nada.
    } finally {
      _preguntandoOpinion = false;
    }
  }

  bool _terminosPedidos = false;

  /// Cuenta sin aceptar (o con otra versión): una hoja que no se puede descartar. Una sola vez.
  Future<void> _pedirTerminos(PersonaReal p) async {
    if (_terminosPedidos || !p.debeAceptar(versionDeTerminos) || !mounted) return;
    _terminosPedidos = true;
    await showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      builder: (BuildContext hoja) => const _HojaTerminos(),
    );
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    final NavigatorState nav = Navigator.of(context);
    try {
      final PersonaReal p = await miPersona();
      // Una persona nueva no pasa sin nombre.
      if (p.sinNombre) {
        if (mounted) nav.pushReplacementNamed('/entrar/datos');
        return;
      }
      final PersonaReal? leida = await sanesReales.cargar();
      if (!mounted) return;
      if (leida == null) {
        final String? e = sanesReales.error;
        // Con la sesión vencida la app ya va a «Entrar».
        if (e != null) {
          setState(() {
            _error = e;
            _cargando = false;
          });
        }
        return;
      }
      setState(() {
        _persona = leida;
        _cargando = false;
      });
      // Los avisos se leen aparte: no frenan Inicio ni enseñan error aquí.
      avisosReales.cargar();
      cambiosReales.cargarTodos();
      divisionesReales.cargarTodos();
      formasDeCobro.cargar();
      celularPropio.cargar();
      waPropio.cargar();
      adminReal.preguntar();
      // La hoja de términos (que no se cierra sin aceptar) va primero: la invitación o la división se abren después.
      await _pedirTerminos(leida);
      if (!mounted) return;
      // Venía de una invitación sin sesión: vuelve a ella (ya con nombre y sesión).
      final String? pendiente = invitacionPendiente;
      if (pendiente != null) {
        invitacionPendiente = null;
        nav.pushNamed('/u/$pendiente');
      }
      // Venía del enlace de una división: se abre ya con la sesión.
      final String? division = divisionPendiente;
      if (division != null) {
        divisionPendiente = null;
        nav.pushNamed('/d/$division');
      }
      // Venía de la calculadora de la portada sin sesión: «Nuevo san» ya con sus datos.
      final DatosCalculadora? nuevo = nuevoPendiente;
      if (nuevo != null) {
        nuevoPendiente = null;
        nav.pushNamed('/nuevo', arguments: nuevo);
      }
    } on ErrorDeServidor catch (e) {
      // Con la sesión vencida la app ya va a «Entrar»: no se enseña un error aquí.
      if (mounted && !e.sesionVencida) {
        setState(() {
          _error = e.mensaje;
          _cargando = false;
        });
      }
    }
  }

  String get _resumenSanes {
    final int n = _sanes.length;
    if (_persona == null) return '';
    if (n == 0) return tr('Todavía en ningún san');
    return n == 1 ? tr('1 san') : tr('{n} sanes', {'n': n});
  }

  /// Lo de debajo de la banda: cargando, el error con «Reintentar», o la lista.
  Widget _cuerpo(List<Widget> Function() hijos) {
    if (_cargando) {
      return Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando')));
    }
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: <Widget>[
          ErrorConIcono(_error!),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: _cargar, child: Text(tr('Reintentar'))),
          ),
        ],
      );
    }
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: hijos());
  }

  Widget _filaVacia(IconoMiSan icono, String titulo, String linea) =>
      Fila(inicio: CuadritoIcono(icono), titulo: titulo, subtitulo: linea);

  /// F5: los tres caminos para empezar (la hoja del «+», Inicio vacío y la lista vacía de escritorio): un san nuevo,
  /// uno que ya empezó (libreta, Excel o WhatsApp) y entrar con un código. Dentro de una hoja, [hoja] la cierra antes.
  List<Widget> _filasDeCaminos(BuildContext context, {BuildContext? hoja}) {
    void ir(String ruta, [Object? argumentos]) {
      if (hoja != null && !cerrarUnaVez(hoja)) return;
      Navigator.of(context).pushNamed(ruta, arguments: argumentos);
    }

    return <Widget>[
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.ronda),
        titulo: tr('Empezar un san nuevo'),
        subtitulo: tr('Te pregunto lo necesario, paso a paso'),
        flecha: true,
        alTocar: () => ir('/nuevo'),
      ),
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.libreta),
        titulo: tr('Pasar un san que ya empezó'),
        subtitulo: tr('Libreta, Excel o WhatsApp'),
        flecha: true,
        alTocar: () => ir('/nuevo', argumentoPasarSan),
      ),
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.invitacion),
        titulo: tr('Unirme con un código'),
        subtitulo: tr('Si te mandaron una invitación'),
        flecha: true,
        alTocar: () => ir('/unirme'),
      ),
    ];
  }

  /// La hoja del «+»: empezar un san, pasar uno que ya empezó o unirme con un código.
  void _hojaNuevo(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) => SafeArea(
        child: Grupo(
          borde: true,
          sangria: 72,
          margen: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          hijos: _filasDeCaminos(context, hoja: ctx),
        ),
      ),
    );
  }

  Widget _botonUnirme(BuildContext context) => OutlinedButton.icon(
        onPressed: () => Navigator.of(context).pushNamed('/unirme'),
        icon: IconoMS(IconoMiSan.invitacion, tam: 22, color: context.col.secundario),
        label: Text(tr('Unirme con un código')),
      );

  Widget _acciones(BuildContext context) {
    final ColoresMiSan k = context.col;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          icon: Icon(Icons.add_rounded, color: k.sobreBanda),
          tooltip: tr('Nuevo san'),
          onPressed: () => _hojaNuevo(context),
        ),
        IconButton(
          icon: Icon(Icons.calculate_outlined, color: k.sobreBanda),
          tooltip: tr('Calculadora'),
          onPressed: () => Navigator.of(context).pushNamed('/calculadora'),
        ),
        _botonAvisos(context, k.sobreBanda),
      ],
    );
  }

  /// La campana de avisos (con su punto si hay sin leer), en el [color] de donde va.
  Widget _botonAvisos(BuildContext context, Color color) {
    final ColoresMiSan k = context.col;
    return Semantics(
      label: avisosReales.sinLeer > 0 ? tr('Avisos, {sinLeer} sin leer', {'sinLeer': avisosReales.sinLeer}) : tr('Avisos'),
      button: true,
      excludeSemantics: true,
      child: Tooltip(
        message: tr('Avisos'),
        child: InkWell(
          // Al volver de los avisos se repinta (el punto ya no está).
          onTap: () => Navigator.of(context).pushNamed('/avisos').then<void>((Object? _) {
            _repintar();
            avisosReales.cargar();
          }),
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                IconoMS(IconoMiSan.campana, tam: 24, color: color),
                // Punto de «hay avisos sin leer», sin número.
                if (avisosReales.sinLeer > 0)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: k.acento, shape: BoxShape.circle),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// La tarjeta de la maqueta para cada san, con su estado del servidor en la línea del rol («Administras · se está
  /// armando»): nunca como una etiqueta suelta entre tarjetas.
  Widget _tarjetaSan(BuildContext context, San s) {
    return ResumenSanNumeros(
      san: s,
      estadoTexto: textoDeEstadoEnLinea(sanesReales.estadoDe[s.id] ?? ''),
    );
  }

  /// En computadora: lo mismo que [_cuerpo], a lo ancho (con tope [anchoMaximoTrabajo]). Cargando o con error,
  /// en la columna de siempre.
  Widget _cuerpoAncho(List<Widget> Function() hijos) {
    if (_cargando || _error != null) return ColumnaCentrada(child: _cuerpo(hijos));
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints cs) {
        final double lado = math.max(44, (cs.maxWidth - anchoMaximoTrabajo) / 2);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(lado, 40, lado, 48),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos()),
        );
      },
    );
  }

  /// Encabezado de sección en computadora: título en Fraunces con raya de tinta debajo (y su acción a la derecha).
  Widget _tituloSeccion(BuildContext context, String texto, {Widget? accion, double arriba = 36}) {
    final ColoresMiSan k = context.col;
    return Padding(
      padding: EdgeInsets.only(top: arriba, bottom: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: k.tinta, width: 2))),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: Semantics(header: true, child: Text(texto, style: estiloTitulo(26, color: k.tinta))),
              ),
              if (accion != null) accion,
            ],
          ),
        ),
      ),
    );
  }

  /// Rejilla de [columnas] del mismo ancho; cada fila de la rejilla toma el alto de lo suyo.
  static Widget _rejilla(List<Widget> hijos, double ancho, int columnas) {
    const double hueco = 16;
    final double w = ((ancho - hueco * (columnas - 1)) / columnas).floorToDouble();
    return Wrap(
      spacing: hueco,
      runSpacing: hueco,
      children: <Widget>[for (final Widget h in hijos) SizedBox(width: w, child: h)],
    );
  }

  /// Inicio en computadora: el saludo con Calculadora y avisos; «Te toca» en tarjetas con «Para organizar» al
  /// lado; «Tus sanes» en rejilla. Los mismos datos, filas y acciones del teléfono.
  Widget _inicioEscritorio(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    return _cuerpoAncho(() {
      final List<Widget> organizar = _paraOrganizar(context);
      final List<Widget> fichas = _fichasTeToca(context);
      final List<Widget> otras = _teToca(context, escritorio: true);
      final List<Widget> tarjetas = <Widget>[
        ...fichas,
        for (final Widget f in otras) Grupo(margen: EdgeInsets.zero, borde: true, hijos: <Widget>[f]),
        if (fichas.isEmpty && otras.isEmpty)
          Grupo(margen: EdgeInsets.zero, borde: true, hijos: <Widget>[
            _filaVacia(IconoMiSan.verificado, tr('Nada por ahora'), textoPagosLuego),
          ]),
      ];
      return <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(fechaLarga(DateTime.now()),
                      style: t.textTheme.titleSmall!.copyWith(color: k.secundario, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Semantics(
                    header: true,
                    child: Text(tr('Hola, {v1}', {'v1': _persona?.nombre ?? ''}),
                        style: estiloTitulo(52, altura: 1.1, color: k.tinta)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pushNamed('/calculadora'),
              icon: const Icon(Icons.calculate_outlined),
              label: Text(tr('Calculadora')),
            ),
            const SizedBox(width: 12),
            DecoratedBox(
              decoration: BoxDecoration(
                color: k.tarjeta,
                border: Border.all(color: k.borde),
                borderRadius: BorderRadius.circular(12),
              ),
              child: _botonAvisos(context, k.tinta),
            ),
          ],
        ),
        _tituloSeccion(context, tr('Te toca')),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints cs) {
            if (organizar.isEmpty) return _rejilla(tarjetas, cs.maxWidth, cs.maxWidth >= 900 ? 3 : 2);
            // Angosto (cerca de 1024): «Para organizar» va debajo, a lo ancho.
            if (cs.maxWidth < 900) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
                _rejilla(tarjetas, cs.maxWidth, 2),
                const SizedBox(height: 16),
                _grupoParaOrganizar(context, margen: EdgeInsets.zero),
              ]);
            }
            final double der = (cs.maxWidth * 0.3).clamp(300, 340).toDouble();
            final double izq = cs.maxWidth - der - 16;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(width: izq, child: _rejilla(tarjetas, izq, izq >= 700 ? 3 : (izq >= 440 ? 2 : 1))),
                const SizedBox(width: 16),
                SizedBox(width: der, child: _grupoParaOrganizar(context, margen: EdgeInsets.zero)),
              ],
            );
          },
        ),
        _tituloSeccion(
          context,
          tr('Tus sanes'),
          accion: _sanes.isEmpty
              ? null
              : TextButton.icon(
                  onPressed: () => irAPestana(1),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.chevron_right_rounded),
                  label: Text(tr('Sanes')),
                ),
        ),
        if (_sanes.isEmpty)
          Grupo(margen: EdgeInsets.zero, borde: true, sangria: 72, hijos: _filasDeCaminos(context))
        else
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints cs) => _rejilla(
              <Widget>[
                for (final San s in _sanes)
                  ResumenSanNumeros(
                    san: s,
                    margen: EdgeInsets.zero,
                    escritorio: true,
                    estadoTexto: textoDeEstadoEnLinea(sanesReales.estadoDe[s.id] ?? ''),
                  ),
              ],
              cs.maxWidth,
              cs.maxWidth >= 900 ? 3 : 2,
            ),
          ),
      ];
    });
  }

  Widget _inicio(BuildContext context) {
    if (esEscritorio(context)) return _inicioEscritorio(context);
    return Column(
      children: <Widget>[
        CabeceraPestana(
          titulo: _persona?.nombre ?? '',
          saludo: true,
          marca: MarcaMiSan(tam: 40, navidad: temporadaNavidad),
          accion: CuadroAccion(child: _botonAvisos(context, context.col.tinta)),
        ),
        Expanded(child: _cuerpo(() => _inicioTelefono(context))),
      ],
    );
  }

  /// Inicio en el teléfono (maqueta `inicio-claro.png`): la ficha roja «Te toca» con el monto y «Pagar mi cuota»;
  /// debajo, en una tarjeta, lo demás que me toca (pagos por confirmar, invitaciones, salidas, cubiertas, divisiones,
  /// «Di cómo vas a cobrar», sanes sin terminar); «Para organizar»; «Tus sanes» con «Nuevo san»; y «Unirme con un
  /// código» y «Calculadora».
  List<Widget> _inicioTelefono(BuildContext context) {
    final ({List<CuotaReal> pagar, Map<Moneda?, int> total, String? atrasadas, List<PagoReal> confirmar}) r = resumenDePagosReal();
    final List<Widget> filas = _teTocaTelefono(context, r.confirmar.length);
    final List<Widget> organizar = _paraOrganizar(context);
    // F24: sin nada que pagar, sin nada que organizar y sin sanes, Inicio es un solo bloque: «Empieza tu primer san».
    final bool primeraVez = _sanes.isEmpty && r.pagar.isEmpty && filas.isEmpty && organizar.isEmpty;
    // F25: la tarjeta de la versión nueva va después de lo que le toca a la persona (Lo tuyo primero).
    const Widget avisoApkAbajo = AvisoApkEnInicio();
    if (primeraVez) {
      return <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 12),
          child: Semantics(
            header: true,
            child: Text(tr('Empieza tu primer san'),
                style: Theme.of(context).textTheme.titleLarge!.copyWith(fontSize: 32, height: 1.12)),
          ),
        ),
        Tarjeta(hijos: _filasDeCaminos(context)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: estiloEnlace(context),
              onPressed: () => Navigator.of(context).pushNamed('/calculadora'),
              icon: const Icon(Icons.calculate_outlined, size: 20),
              label: Text(tr('Probar números en la calculadora')),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 32, 16, 0),
          child: RondaConFrase(
            fuerte: 'Chin a chin, todos llegan.',
            suave: tr('Aquí verás cuánto pones y cuándo cobras.'),
            llenos: 0,
          ),
        ),
        avisoApkAbajo,
      ];
    }
    return <Widget>[
      if (r.pagar.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 16), child: _fichaTeToca(context, r.pagar, r.total, r.atrasadas)),
      if (filas.isNotEmpty)
        Padding(padding: EdgeInsets.only(top: r.pagar.isEmpty ? 16 : 10), child: Tarjeta(hijos: filas))
      else if (r.pagar.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Tarjeta(hijos: <Widget>[_filaVacia(IconoMiSan.verificado, tr('Nada por ahora'), textoPagosLuego)]),
        ),
      if (organizar.isNotEmpty) ...<Widget>[
        EtiquetaSeccion(tr('Para organizar ({organizar})', {'organizar': organizar.length})),
        Tarjeta(hijos: <Widget>[
          ...(organizar.length > 3 && !_verMasOrganizar ? organizar.take(3) : organizar),
          if (organizar.length > 3 && !_verMasOrganizar)
            Fila(
              titulo: tr('Ver {v1} más', {'v1': organizar.length - 3}),
              flecha: true,
              alTocar: () => setState(() => _verMasOrganizar = true),
            ),
        ]),
      ],
      // Solo en la APK de Android con una versión nueva publicada; si no, no ocupa nada.
      avisoApkAbajo,
      // Con sanes, «Ver todos» lleva a la pestaña Sanes (ahí está «Nuevo san»: junto a «Ver todos» no cabe a 320 px con
      // letra 1.3×). Sin sanes, «Nuevo san» se queda aquí.
      EtiquetaSeccion(tr('Tus sanes'), accion: _sanes.isEmpty ? _botonNuevoSan(context) : _botonVerTodos(context)),
      if (_sanes.isEmpty)
        Tarjeta(hijos: <Widget>[
          _filaVacia(IconoMiSan.ronda, tr('Todavía no estás en ningún san.'), tr('Crea uno, pasa uno que ya empezó o entra con una invitación.')),
        ])
      else if (_sanesVivos.isEmpty)
        Tarjeta(hijos: <Widget>[
          _filaVacia(IconoMiSan.ronda, tr('Ningún san en marcha'), tr('Los terminados están en Sanes.')),
        ])
      else
        for (final San s in _sanesVivos) TarjetaSan(san: s, estado: sanesReales.estadoDe[s.id] ?? ''),
      Padding(
        padding: EdgeInsets.fromLTRB(16, _sanes.isEmpty ? 12 : 4, 16, 0),
        child: _botonesDeAbajo(context),
      ),
    ];
  }

  /// Los sanes que siguen vivos (armándose o en marcha): los únicos de Inicio en el teléfono.
  List<San> get _sanesVivos => <San>[for (final San s in _sanes) if (sanVivo(sanesReales.estadoDe[s.id] ?? '')) s];

  /// Los terminados y cancelados (en Sanes, aparte y al final).
  List<San> get _sanesTerminados => <San>[for (final San s in _sanes) if (!sanVivo(sanesReales.estadoDe[s.id] ?? '')) s];

  /// «Ver todos» junto a «Tus sanes» en Inicio: la pestaña Sanes, con la lista completa.
  Widget _botonVerTodos(BuildContext context) => TextButton(
        style: estiloEnlace(context),
        onPressed: () => irAPestana(1),
        child: Text(tr('Ver todos'), semanticsLabel: tr('Ver todos los sanes')),
      );

  /// «+ Nuevo san» junto a «Tus sanes»: abre la hoja de crear un san o unirme con un código.
  Widget _botonNuevoSan(BuildContext context) => TextButton.icon(
        style: estiloEnlace(context),
        onPressed: () => _hojaNuevo(context),
        icon: const Icon(Icons.add_rounded, size: 20),
        label: Text(tr('Nuevo san')),
      );

  /// «Unirme con un código» y «Calculadora», uno al lado del otro (uno sobre otro si no caben).
  Widget _botonesDeAbajo(BuildContext context) {
    final Widget unirme = OutlinedButton(
      style: estiloContorno(context),
      onPressed: () => Navigator.of(context).pushNamed('/unirme'),
      child: Text(tr('Unirme con un código'), textAlign: TextAlign.center),
    );
    final Widget calculadora = OutlinedButton(
      style: estiloContorno(context),
      onPressed: () => Navigator.of(context).pushNamed('/calculadora'),
      child: Text(tr('Calculadora'), textAlign: TextAlign.center),
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints cs) {
        final bool angosto = cs.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 300;
        if (angosto) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[unirme, const SizedBox(height: 8), calculadora],
          );
        }
        return Row(
          children: <Widget>[
            Expanded(flex: 10, child: unirme),
            const SizedBox(width: 8),
            Expanded(flex: 7, child: calculadora),
          ],
        );
      },
    );
  }

  /// La ficha roja «Te toca»: lo que debo ahora (la cifra grande), de qué cuota y san, las atrasadas y el botón. Con
  /// una sola cuota, «Pagar mi cuota» abre esa cuota; con varias, «Ver mis cuotas» lleva a Pagos.
  Widget _fichaTeToca(BuildContext context, List<CuotaReal> pagar, Map<Moneda?, int> total, String? atrasadas) {
    final ColoresMiSan k = context.col;
    final DateTime h = hoy;
    final CuotaReal? una = pagar.length == 1 ? pagar.first : null;
    final bool todasHoy = pagar.every((CuotaReal c) => c.fecha.year == h.year && c.fecha.month == h.month && c.fecha.day == h.day);
    final List<String> sanes = <String>[];
    for (final CuotaReal c in pagar) {
      final String n = sanPorId(c.sanId)?.nombre ?? '';
      if (n.isNotEmpty && !sanes.contains(n)) sanes.add(n);
    }
    final String linea = una != null
        ? <String>[tr('Cuota del {diaYFecha}', {'diaYFecha': diaYFecha(una.fecha)}), if (sanes.isNotEmpty) sanes.first].join(' · ')
        : tr('{pagar} cuotas por pagar{v1}', {'pagar': pagar.length, 'v1': sanes.isEmpty ? '' : ' · ${sanes.join(', ')}'});
    final TextStyle suave = TextStyle(fontFamily: familiaLetra, fontSize: 13.5, height: 1.35, color: k.sobreFichaSuave);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[k.fichaDe, k.fichaA],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                label: todasHoy ? tr('Te toca hoy') : tr('Te toca'),
                excludeSemantics: true,
                child: Text(
                  todasHoy ? tr('TE TOCA HOY') : tr('TE TOCA'),
                  style: TextStyle(
                    fontFamily: familiaLetra,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.0,
                    color: k.sobreFichaSuave,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                sumaDeMonedas(total),
                // Con dos monedas la línea es larga: un poco más chica para que parta solo entre las dos cifras.
                style: estiloTitulo(total.length > 1 ? 30 : 36, altura: 1.1, color: k.sobreBanda)
                    .copyWith(fontFeatures: cifrasTabulares),
              ),
              const SizedBox(height: 2),
              Text(linea, style: suave),
              if (atrasadas != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(Icons.schedule_rounded, size: 16, color: k.sobreBanda),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          atrasadas,
                          style: TextStyle(
                            fontFamily: familiaLetra,
                            fontSize: 13.5,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: k.sobreBanda,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: k.sobreBanda,
                  foregroundColor: k.fichaA,
                  minimumSize: const Size(64, 48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  textStyle: const TextStyle(fontFamily: familiaLetra, fontSize: 15, fontWeight: FontWeight.w600),
                ),
                onPressed: () => una != null
                    ? Navigator.of(context).pushNamed('/pagar', arguments: ArgumentosPagarReal(una.sanId, una.fechaId))
                    : Navigator.of(context).pushNamed('/pagos'),
                child: Text(una != null ? tr('Pagar mi cuota') : tr('Ver mis cuotas'), textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Lo demás que me toca, en la tarjeta de debajo de la ficha: las mismas filas de siempre, con los pagos por
  /// confirmar y las invitaciones con su cifra en un cuadrito. Sin cuotas por pagar (van en la ficha).
  List<Widget> _teTocaTelefono(BuildContext context, int porConfirmar) {
    final int invitaciones = sanesReales.misInvitaciones.length;
    final List<String> sanesInvitado = <String>[
      for (final String id in sanesReales.misInvitaciones.keys)
        if ((sanPorId(id)?.nombre ?? '').isNotEmpty) sanPorId(id)!.nombre,
    ];
    return <Widget>[
      if (porConfirmar > 0)
        Fila(
          inicio: CuadritoCifra(porConfirmar, destacado: true),
          titulo: porConfirmar == 1 ? tr('Pago por confirmar') : tr('Pagos por confirmar'),
          subtitulo: tr('Revisa si te llegó el dinero.'),
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/validar'),
        ),
      if (invitaciones > 0)
        Fila(
          inicio: CuadritoCifra(invitaciones),
          titulo: invitaciones == 1 ? tr('Invitación sin responder') : tr('Invitaciones sin responder'),
          subtitulo: sanesInvitado.isEmpty ? null : sanesInvitado.join(', '),
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/invitacion'),
        ),
      // Una invitación abierta con el enlace y sin terminar (se recuerda solo su código).
      if (invitacionGuardada != null) TarjetaInvitacionPendiente(codigo: invitacionGuardada!),
      ...filasDePagosReal(context, resumen: true, sinCuotas: true),
      ...filasDeDivisionesReal(context),
      if (formasDeCobro.disponible == true)
        for (final FormaDeCobroReal f in formasDeCobro.lista)
          if (f.forma == null)
            Fila(
              inicio: const CuadritoIcono(IconoMiSan.cuota),
              titulo: tr('Di cómo vas a cobrar en {sanNombre}', {'sanNombre': f.sanNombre}),
              flecha: true,
              alTocar: () => Navigator.of(context).pushNamed('/san/${f.sanId}'),
            ),
      // Un borrador de un san que ya está en la lista no sale aparte (ya sale abajo).
      for (final BorradorReal b in sanesReales.borradores)
        if (b.sanId == null || !_sanes.any((San s) => s.id == b.sanId))
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.libreta),
            titulo: b.nombre.isEmpty ? tr('San sin terminar') : b.nombre,
            subtitulo: <String>[tr('Sin terminar'), if (b.lineaSeBorra.isNotEmpty) b.lineaSeBorra].join(' · '),
            flecha: true,
            alTocar: () => seguirBorradorReal(context, b),
          ),
    ];
  }

  Widget _pestanaSanes(BuildContext context) {
    final bool telefono = !esEscritorio(context);
    return Column(
      children: <Widget>[
        if (telefono)
          CabeceraPestana(titulo: tr('Sanes'), linea: _resumenSanes.isEmpty ? tr('Tus sanes') : _resumenSanes)
        else
          BandaPestana(titulo: tr('Sanes'), subtitulo: _resumenSanes.isEmpty ? tr('Tus sanes') : _resumenSanes),
        Expanded(
          child: _cuerpo(() => <Widget>[
                if (_sanes.isEmpty)
                  telefono
                      ? Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Tarjeta(hijos: <Widget>[
                            _filaVacia(IconoMiSan.ronda, tr('Aquí verás tus sanes'), tr('Todavía no estás en ninguno.')),
                          ]),
                        )
                      : Grupo(sangria: 72, hijos: <Widget>[
                          _filaVacia(IconoMiSan.ronda, tr('Aquí verás tus sanes'), tr('Todavía no estás en ninguno.')),
                        ])
                else if (telefono) ...<Widget>[
                  const SizedBox(height: 16),
                  // Todos: primero los vivos; los terminados y cancelados, aparte y al final.
                  for (final San s in _sanesVivos) TarjetaSan(san: s, estado: sanesReales.estadoDe[s.id] ?? ''),
                  if (_sanesTerminados.isNotEmpty) ...<Widget>[
                    EtiquetaSeccion(tr('Terminados'), margen: const EdgeInsets.fromLTRB(20, 10, 16, 8)),
                    for (final San s in _sanesTerminados) TarjetaSan(san: s, estado: sanesReales.estadoDe[s.id] ?? ''),
                  ],
                ] else
                  for (final San s in _sanes) _tarjetaSan(context, s),
                _sinTerminar(context),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: OutlinedButton.icon(
                    style: telefono ? estiloContorno(context) : null,
                    onPressed: () => Navigator.of(context).pushNamed('/nuevo'),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(tr('Nuevo san')),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: OutlinedButton.icon(
                    style: telefono ? estiloContorno(context) : null,
                    onPressed: () => Navigator.of(context).pushNamed('/calculadora'),
                    icon: const Icon(Icons.calculate_outlined),
                    label: Text(tr('Calculadora')),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: telefono
                      ? OutlinedButton.icon(
                          style: estiloContorno(context),
                          onPressed: () => Navigator.of(context).pushNamed('/unirme'),
                          icon: IconoMS(IconoMiSan.invitacion, tam: 22, color: context.col.tinta),
                          label: Text(tr('Unirme con un código')),
                        )
                      : _botonUnirme(context),
                ),
              ]),
        ),
      ],
    );
  }

  /// «Te toca» con lo que SÍ se sabe: invitaciones por responder, sanes míos por empezar y sanes
  /// sin terminar. Los pagos todavía no se leen: no se afirma nada de ellos.
  /// Las filas de «Te toca». En computadora ([escritorio]) sin las cuotas por pagar, los pagos por confirmar ni las
  /// invitaciones (van en fichas con la cifra grande) y sin la fila de vacío.
  List<Widget> _teToca(BuildContext context, {bool escritorio = false}) {
    final List<Widget> filas = <Widget>[
      // Una invitación abierta con el enlace y sin terminar (se recuerda solo su código).
      if (invitacionGuardada != null) TarjetaInvitacionPendiente(codigo: invitacionGuardada!),
      ...filasDePagosReal(context, resumen: true, sinCuotas: escritorio),
      ...filasDeDivisionesReal(context),
      if (formasDeCobro.disponible == true)
        for (final FormaDeCobroReal f in formasDeCobro.lista)
          if (f.forma == null)
            Fila(
              inicio: const CuadritoIcono(IconoMiSan.cuota),
              titulo: tr('Di cómo vas a cobrar en {sanNombre}', {'sanNombre': f.sanNombre}),
              flecha: true,
              alTocar: () => Navigator.of(context).pushNamed('/san/${f.sanId}'),
            ),
      if (sanesReales.misInvitaciones.isNotEmpty && !escritorio)
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.invitacion),
          titulo: sanesReales.misInvitaciones.length == 1
              ? tr('1 invitación sin responder')
              : tr('{misInvitaciones} invitaciones sin responder', {'misInvitaciones': sanesReales.misInvitaciones.length}),
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/invitacion'),
        ),
      // Un borrador de un san que ya está en la lista no sale aparte (ya sale arriba).
      for (final BorradorReal b in sanesReales.borradores)
        if (b.sanId == null || !_sanes.any((San s) => s.id == b.sanId))
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.libreta),
          titulo: b.nombre.isEmpty ? tr('San sin terminar') : b.nombre,
          subtitulo: <String>[tr('Sin terminar'), if (b.lineaSeBorra.isNotEmpty) b.lineaSeBorra].join(' · '),
          flecha: true,
          alTocar: () => seguirBorradorReal(context, b),
        ),
    ];
    if (filas.isNotEmpty || escritorio) return filas;
    return <Widget>[
      _filaVacia(IconoMiSan.verificado, tr('Nada por ahora'), textoPagosLuego),
    ];
  }

  /// «Te toca» en computadora: fichas con la cifra grande (cuotas por pagar con su total, pagos por confirmar e
  /// invitaciones sin responder), de los mismos datos que las filas del teléfono; cada una lleva a donde lleva su fila.
  List<Widget> _fichasTeToca(BuildContext context) {
    final ({List<CuotaReal> pagar, Map<Moneda?, int> total, String? atrasadas, List<PagoReal> confirmar}) r = resumenDePagosReal();
    final int invitaciones = sanesReales.misInvitaciones.length;
    return <Widget>[
      if (r.pagar.isNotEmpty)
        FichaTeToca(
          icono: IconoMiSan.cuota,
          cifra: r.pagar.length,
          que: r.pagar.length == 1 ? tr('cuota por pagar') : tr('cuotas por pagar'),
          linea: sumaDeMonedas(r.total),
          alerta: r.atrasadas,
          oscura: true,
          alTocar: () => Navigator.of(context).pushNamed('/pagos'),
        ),
      if (r.confirmar.isNotEmpty)
        FichaTeToca(
          icono: IconoMiSan.comprobante,
          cifra: r.confirmar.length,
          que: queDePagosPorConfirmar(r.confirmar.length),
          linea: tr('Revisa si te llegó el dinero.'),
          alTocar: () => Navigator.of(context).pushNamed('/validar'),
        ),
      if (invitaciones > 0)
        FichaTeToca(
          icono: IconoMiSan.invitacion,
          cifra: invitaciones,
          que: invitaciones == 1 ? tr('invitación sin responder') : tr('invitaciones sin responder'),
          alTocar: () => Navigator.of(context).pushNamed('/invitacion'),
        ),
    ];
  }

  /// «Para organizar (N)» (F1): lo que le toca hacer a quien organiza o responde un cambio, aparte de «Te toca»
  /// (que lleva solo lo de la persona: pagar y confirmar). Se ven 3 y «Ver N más» abre el resto.
  List<Widget> _paraOrganizar(BuildContext context) {
    return <Widget>[
      for (final CambioReal c in cambiosReales.todos)
        if (c.puedoResponder || c.puedoAprobar)
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.ronda),
            titulo: tr('Cambio de turno en {sanNombre}: falta tu respuesta', {'sanNombre': c.sanNombre}),
            flecha: true,
            alTocar: () => Navigator.of(context).pushNamed('/san/${c.sanId}'),
          ),
      for (final San s in _sanes)
        if (puedeOrganizar(s) && sanesReales.estadoDe[s.id] == 'formando')
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.ronda),
            titulo: s.nombre,
            // F4: un san por pasar dice su paso pendiente.
            subtitulo: s.porMigrar ? tr('Falta decir hasta dónde va') : tr('Se está armando: falta empezarlo'),
            flecha: true,
            alTocar: () => Navigator.of(context).pushNamed('/san/${s.id}'),
          ),
    ];
  }

  Widget _grupoParaOrganizar(BuildContext context, {EdgeInsets margen = const EdgeInsets.fromLTRB(16, 16, 16, 0)}) {
    final List<Widget> todas = _paraOrganizar(context);
    if (todas.isEmpty) return const SizedBox.shrink();
    final bool recortar = todas.length > 3 && !_verMasOrganizar;
    return Grupo(titulo: tr('Para organizar ({todas})', {'todas': todas.length}), sangria: 72, margen: margen, borde: margen == EdgeInsets.zero, hijos: <Widget>[
      ...(recortar ? todas.take(3) : todas),
      if (recortar)
        Fila(
          titulo: tr('Ver {v1} más', {'v1': todas.length - 3}),
          flecha: true,
          alTocar: () => setState(() => _verMasOrganizar = true),
        ),
    ]);
  }

  /// «Sin terminar» en Sanes: los borradores del servidor, con «Seguir» y «Borrar».
  Widget _sinTerminar(BuildContext context) {
    if (sanesReales.borradores.isEmpty) return const SizedBox.shrink();
    if (!esEscritorio(context)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        EtiquetaSeccion(tr('Sin terminar')),
        Tarjeta(hijos: _filasSinTerminar(context)),
      ]);
    }
    return Grupo(titulo: tr('Sin terminar'), hijos: _filasSinTerminar(context));
  }

  List<Widget> _filasSinTerminar(BuildContext context) {
    return <Widget>[
      for (final BorradorReal b in sanesReales.borradores)
        Fila(
          titulo: b.nombre.isEmpty ? tr('San sin terminar') : b.nombre,
          tituloFuerte: true,
          subtitulo: b.lineaSeBorra.isEmpty ? null : b.lineaSeBorra,
          pie: Wrap(
            spacing: 8,
            children: <Widget>[
              FilledButton.tonal(onPressed: () => seguirBorradorReal(context, b), child: Text(tr('Seguir'))),
              TextButton(onPressed: () => borrarBorradorConAviso(context, b), child: Text(tr('Borrar'))),
            ],
          ),
        ),
    ];
  }

  /// Pagos en computadora: tabla y panel «Pagar mi cuota» (ver [PagosEscritorio]). Lo que no es una cuota (salidas,
  /// cuotas cubiertas, comisiones) va con sus filas de siempre.
  Widget _pagosEscritorio(BuildContext context) =>
      _cuerpoAncho(() => <Widget>[PagosEscritorio(otras: filasDePagosReal(context, sinCuotas: true))]);

  Widget _pestanaPagos(BuildContext context) {
    if (esEscritorio(context)) return _pagosEscritorio(context);
    return Column(
      children: <Widget>[
        CabeceraPestana(titulo: tr('Pagos'), linea: tr('Tus cuotas y lo que falta confirmar')),
        Expanded(child: _cuerpo(() => hijosDePagosTelefono(context, textoVacio: textoPagosLuego))),
      ],
    );
  }

  Future<void> _confirmarSalida(BuildContext context) async {
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(tr('¿Cerrar sesión?')),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(ctx, false), child: Text(tr('Cancelar'))),
          FilledButton(onPressed: () => cerrarUnaVez(ctx, true), child: Text(tr('Cerrar sesión'))),
        ],
      ),
    );
    if (si == true) await sesionReal.salir();
  }

  Future<void> _cambiarNombre(BuildContext context) async {
    final PersonaReal? p = _persona;
    if (p == null) return;
    final Object? cambio = await Navigator.of(context).pushNamed('/entrar/datos', arguments: p);
    if (cambio == true && mounted) _cargar();
  }

  /// «Celular» de Perfil: el número y «Validado por WhatsApp» (con su marca verde) o «Sin validar todavía», o
  /// «Agregar tu celular».
  Widget _filaCelular(BuildContext context, ThemeData t) {
    if (celularPropio.noDisponible) {
      return Fila(
        inicio: const CuadritoIcono(IconoMiSan.telefono),
        titulo: tr('Celular'),
        subtitulo: textoProximaEntrega,
        flecha: true,
        alTocar: () => hojaProximaEntrega(context),
      );
    }
    final String? tel = celularPropio.telefono;
    return Fila(
      inicio: const CuadritoIcono(IconoMiSan.telefono),
      titulo: tel == null ? tr('Agregar tu celular') : tr('Celular'),
      subtitulo: tel == null ? null : (celularPropio.validado ? tr('Validado por WhatsApp') : tr('Sin validar todavía')),
      subtituloIcono: tel != null && celularPropio.validado ? Icons.check_rounded : null,
      subtituloColor: tel != null && celularPropio.validado ? context.col.exito : null,
      fin: tel == null ? null : _valor(t, celularBonito(tel)),
      flecha: true,
      subtituloAncho: tel != null,
      alTocar: () => Navigator.of(context).pushNamed('/perfil/celular'),
    );
  }

  Widget _pestanaPerfil(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final PersonaReal? p = _persona;
    final String correo = sesionReal.actual?.correo ?? '';
    return Column(
      children: <Widget>[
        if (esEscritorio(context))
          BandaPestana(titulo: tr('Perfil'), subtitulo: tr('Tu cuenta'))
        else
          CabeceraPestana(titulo: tr('Perfil'), linea: tr('Tu cuenta')),
        Expanded(
          child: _cuerpo(() => <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                  child: Row(
                    children: <Widget>[
                      Iniciales(_iniciales(p), tam: 72),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(p?.nombreCompleto ?? '', style: t.textTheme.titleLarge),
                            const SizedBox(height: 2),
                            Text(
                              correo,
                              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Grupo(titulo: tr('Sobre ti'), sangria: 72, hijos: <Widget>[
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.persona),
                    titulo: tr('Nombre'),
                    fin: _valor(t, p?.nombreCompleto ?? ''),
                    flecha: true,
                    alTocar: () => _cambiarNombre(context),
                  ),
                  _filaCelular(context, t),
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.cuenta),
                    titulo: tr('Cuenta de cobro'),
                    subtitulo: tr('Donde te pagan cuando cobras'),
                    flecha: true,
                    alTocar: () => Navigator.of(context).pushNamed('/cuenta'),
                  ),
                ]),
                Grupo(titulo: tr('Ajustes'), sangria: 72, hijos: <Widget>[
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.campana),
                    titulo: tr('Avisos por WhatsApp'),
                    subtitulo: waPropio.vinculado
                        ? tr('Conectado · te avisamos por WhatsApp')
                        : tr('Recibe en WhatsApp los avisos de tu san'),
                    flecha: true,
                    alTocar: () => Navigator.of(context).pushNamed('/como-te-avisamos'),
                  ),
                  const FilaIdioma(),
                  ListenableBuilder(
                    listenable: apariencia,
                    builder: (BuildContext context, Widget? _) => Fila(
                      inicio: const CuadritoIcono(IconoMiSan.paleta),
                      titulo: tr('Apariencia'),
                      subtitulo: apariencia.resumen,
                      flecha: true,
                      alTocar: () => Navigator.of(context).pushNamed('/apariencia'),
                    ),
                  ),
                ]),
                if (adminReal.esAdmin == true)
                  Grupo(titulo: tr('Administración'), sangria: 72, hijos: <Widget>[
                    // Abre el panel completo (en la web, en otra pestaña; en Android, dentro de la app).
                    Fila(
                      inicio: const CuadritoIcono(IconoMiSan.recordatorio),
                      titulo: tr('Administración de MiSan'),
                      subtitulo: subtituloDelPanel(adminReal.resumen?.reportesPersonas ?? 0),
                      flecha: true,
                      alTocar: abrirPanelDeAdministracion,
                    ),
                  ]),
                Grupo(titulo: tr('Ayuda'), sangria: 72, hijos: <Widget>[
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.ronda),
                    titulo: tr('Calculadora de san'),
                    subtitulo: tr('Prueba los números antes de crear'),
                    flecha: true,
                    alTocar: () => Navigator.of(context).pushNamed('/calculadora'),
                  ),
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.documento),
                    titulo: tr('Términos de uso'),
                    flecha: true,
                    alTocar: () => Navigator.of(context).pushNamed('/terminos'),
                  ),
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.verificado),
                    titulo: tr('Aviso de privacidad'),
                    flecha: true,
                    alTocar: () => Navigator.of(context).pushNamed('/privacidad'),
                  ),
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.libreta),
                    titulo: tr('Reportar un problema'),
                    subtitulo: tr('Cuéntanos qué pasó'),
                    flecha: true,
                    alTocar: () => Navigator.of(context).pushNamed('/reportar', arguments: '/perfil'),
                  ),
                  // 0.42.0: el correo de soporte, junto a «Reportar un problema». Al tocarlo se copia.
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.invitacion),
                    titulo: tr('Escribir a soporte'),
                    subtitulo: correoDeSoporte,
                    alTocar: () async {
                      await Clipboard.setData(const ClipboardData(text: correoDeSoporte));
                      if (context.mounted) avisar(context, tr('Correo copiado: {correoDeSoporte}', {'correoDeSoporte': correoDeSoporte}));
                    },
                  ),
                  Fila(
                    inicio: const CuadritoIcono(IconoMiSan.gente),
                    titulo: tr('Opinar sobre MiSan'),
                    subtitulo: tr('Pon una nota del 1 al 5'),
                    flecha: true,
                    alTocar: () async {
                      final bool mando = await mostrarHojaOpinion(context);
                      if (mando && context.mounted) avisar(context, tr('Gracias por tu opinión.'));
                    },
                  ),
                ]),
                ListenableBuilder(
                  listenable: sesionReal,
                  builder: (BuildContext context, Widget? _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Grupo(titulo: tr('Sesión'), hijos: <Widget>[
                        Fila(
                          titulo: tr('Cerrar sesión'),
                          alTocar: sesionReal.cargando ? null : () => _confirmarSalida(context),
                        ),
                      ]),
                      if (sesionReal.error != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: ErrorConIcono(sesionReal.error!),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                  child: Text(
                    esEntornoDePrueba ? tr('{textoVersion} · versión conectada de prueba', {'textoVersion': textoVersion}) : textoVersion,
                    textAlign: TextAlign.center,
                    style: t.textTheme.labelMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Center(
                    child: TextButton(
                      style: TextButton.styleFrom(foregroundColor: t.colorScheme.error),
                      onPressed: () => Navigator.of(context).pushNamed('/perfil/borrar'),
                      child: Text(tr('Borrar mi cuenta')),
                    ),
                  ),
                ),
              ]),
        ),
      ],
    );
  }

  Widget _valor(ThemeData t, String texto) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 180),
        child: Text(
          texto,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.end,
          style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      );

  static String _iniciales(PersonaReal? p) {
    if (p == null) return '';
    final String a = p.nombre.trim();
    final String b = p.apellido.trim();
    return '${a.isEmpty ? '' : a[0]}${b.isEmpty ? '' : b[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _actual,
        children: <Widget>[
          // En computadora cada pestaña decide su ancho: las que no se rediseñaron van en la columna de 640.
          // Inicio se compone a lo ancho (ver [_inicioEscritorio]).
          _inicio(context),
          ColumnaDeTrabajo(child: _pestanaSanes(context)),
          _pestanaPagos(context),
          ColumnaDeTrabajo(child: _pestanaPerfil(context)),
        ],
      ),
      // En computadora se navega con el riel de la izquierda: no hay barra de abajo.
      bottomNavigationBar: esEscritorio(context)
          ? null
          : BarraPestanas(
              seleccionada: _actual,
              puntoEnPerfil: adminReal.esAdmin == true && (adminReal.resumen?.reportesPersonas ?? 0) > 0,
              alElegir: (int i) {
                ocultarAviso();
                final bool aPerfil = i == 3 && _actual != 3;
                setState(() => _actual = i);
                pestanaPrincipal.value = i;
                if (aPerfil) _leerCelularYWhatsApp();
              },
            ),
    );
  }
}

/// «Tienes una invitación pendiente»: «{Organiza} te invitó al san {Nombre}» con «Ver invitación» y
/// «Descartar». Lo del san se lee del servidor con el código guardado.
class TarjetaInvitacionPendiente extends StatefulWidget {
  const TarjetaInvitacionPendiente({super.key, required this.codigo});

  final String codigo;

  @override
  State<TarjetaInvitacionPendiente> createState() => _EstadoTarjetaInvitacionPendiente();
}

class _EstadoTarjetaInvitacionPendiente extends State<TarjetaInvitacionPendiente> {
  InvitacionReal? _inv;
  bool _descartada = false;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    try {
      final InvitacionReal? inv = await verInvitacionReal(widget.codigo);
      if (!mounted) return;
      if (inv == null) {
        // Ya no está abierta: se olvida.
        guardarInvitacion(null);
        setState(() => _descartada = true);
        return;
      }
      setState(() => _inv = inv);
    } on ErrorDeServidor {
      // Sin red: la tarjeta sale igual, sin el nombre del san.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_descartada) return const SizedBox.shrink();
    final InvitacionReal? inv = _inv;
    return Fila(
      inicio: const CuadritoIcono(IconoMiSan.invitacion),
      titulo: tr('Tienes una invitación pendiente'),
      subtitulo: inv == null
          ? null
          : textoTeInvito(inv.organiza, inv.nombre),
      pie: Wrap(
        spacing: 8,
        children: <Widget>[
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).pushNamed('/u/${widget.codigo}'),
            child: Text(tr('Ver invitación')),
          ),
          TextButton(
            onPressed: () {
              guardarInvitacion(null);
              setState(() => _descartada = true);
            },
            child: Text(tr('Descartar')),
          ),
        ],
      ),
    );
  }
}


/// «Antes de seguir»: pide aceptar los términos y el aviso de privacidad. No se puede descartar.
class _HojaTerminos extends StatefulWidget {
  const _HojaTerminos();

  @override
  State<_HojaTerminos> createState() => _EstadoHojaTerminos();
}

class _EstadoHojaTerminos extends State<_HojaTerminos> {
  bool _enviando = false;
  String? _error;

  Future<void> _aceptar() async {
    if (_enviando) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      await aceptarTerminosReal(versionDeTerminos);
      if (mounted) cerrarUnaVez(context);
    } on ErrorDeServidor catch (e) {
      if (mounted) {
        setState(() {
          _enviando = false;
          _error = e.sesionVencida ? null : e.mensaje;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return PopScope(
      canPop: false,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(header: true, child: Text(tr('Antes de seguir'), style: t.textTheme.titleLarge)),
              const SizedBox(height: 8),
              Text(tr('MiSan anota tu san; no guarda ni mueve dinero. Lee los términos de uso y el aviso de privacidad.'),
                  style: t.textTheme.bodyLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  TextButton(
                      onPressed: () => Navigator.of(context).pushNamed('/terminos'), child: Text(tr('Términos de uso'))),
                  TextButton(
                      onPressed: () => Navigator.of(context).pushNamed('/privacidad'),
                      child: Text(tr('Aviso de privacidad'))),
                ],
              ),
              if (_error != null) ErrorConIcono(_error!),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _enviando ? null : _aceptar,
                child: _enviando
                    ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: tr('Enviando')))
                    : Text(tr('Acepto y sigo')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
