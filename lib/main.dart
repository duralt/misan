import 'red_de_seguridad.dart';
import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'almacen/almacen.dart';
import 'idioma.dart';
import 'sin_terminar.dart';
import 'datos.dart';
import 'navegador/fondo.dart';
import 'pantallas/apariencia.dart';
import 'pantallas/demostracion.dart';
import 'pantallas/dividir.dart';
import 'pantallas/armar.dart';
import 'pantallas/avisos.dart';
import 'pantallas/bienvenida.dart';
import 'pantallas/bloqueo.dart';
import 'pantallas/entrar.dart';
import 'pantallas/foto.dart';
import 'pantallas/importar.dart';
import 'pantallas/cuenta.dart';
import 'pantallas/barrio.dart';
import 'pantallas/estado_cuenta.dart';
import 'pantallas/invitacion.dart';
import 'pantallas/invitar.dart';
import 'pantallas/miembro.dart';
import 'pantallas/notificaciones.dart';
import 'pantallas/numeros.dart';
import 'calculadora.dart' show DatosCalculadora;
import 'pantallas/calculadora.dart';
import 'pantallas/nuevo.dart';
import 'pantallas/orden.dart';
import 'pantallas/pagar.dart';
import 'pantallas/principal.dart';
import 'pantallas/plus.dart';
import 'pantallas/proximo.dart';
import 'pantallas/recordatorios.dart';
import 'pantallas/registro.dart';
import 'pantallas/san.dart';
import 'pantallas/cuadre.dart';
import 'pantallas/salida.dart';
import 'pantallas/solo_organiza.dart';
import 'pantallas/splash.dart';
import 'pantallas/terminos.dart';
import 'pantallas/unirme.dart';
import 'pantallas/validar.dart';
import 'pantallas/real/arranque_real.dart';
import 'pantallas/real/rutas_real.dart';
import 'real/conectado.dart';
import 'real/idioma_cuenta.dart' show olvidarTextosDelIdiomaAnterior;
import 'real/sesion_real.dart' show sesionReal, usarAlmacenDeInvitacion;
import 'servidor/modo.dart';
import 'tema.dart';
import 'version/aviso_version.dart';
import 'widgets/boton_demo.dart' show rastroDeRutas;
import 'widgets/franja_fallo.dart';
import 'widgets/marco_escritorio.dart';
import 'real/fallos.dart';
import 'real/caja_negra.dart';
import 'version/aviso_apk.dart' show avisoApk;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    systemNavigationBarColor: Color(0x00000000),
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  ));
  // Lo guardado en el teléfono se lee antes del primer cuadro. En Android hay que leerlo primero del teléfono (en la
  // web, localStorage ya está).
  if (!kIsWeb) await prepararAlmacen();
  final AlmacenLocal almacen = almacenDelNavegador();
  apariencia.usarAlmacen(almacen);
  // El idioma guardado en el aparato, con su catálogo, antes de dibujar.
  usarAlmacenDeIdioma(almacen);
  await iniciarIdioma();
  // La invitación sin terminar se recuerda también en el modo real (solo su código).
  usarAlmacenDeInvitacion(almacen);
  // En el modo real no se lee nada de la maqueta guardado en el navegador (mismo sitio): solo
  // la apariencia es de las dos.
  if (!modoReal) {
    sinTerminar.usarAlmacen(almacen);
    estado.usarAlmacen(almacen);
    sinTerminar.revisar();
  }
  // Un error que nadie atrapó en un toque se dice con un aviso y no deja la pantalla muda.
  instalarRedDeSeguridad();
  // Avisa si se publicó otra versión (lee ahora.json al arrancar, cada 5 minutos y al volver).
  avisoDeVersion.empezar();
  // En la APK de Android (solo si se compiló con MISAN_APK_AVISO) avisa si hay una APK más nueva; si no, no hace nada.
  avisoApk.empezar();
  // Solo en el modo real (compilado con las llaves) se conecta a Supabase; si no se puede,
  // la app abre igual, con la marca y un botón para reintentar.
  if (modoReal) {
    // Los fallos se le ofrecen a la persona para reportarlos (sin quitar lo que ya hacía cada gancho).
    fallos.activo = true;
    fallos.pantalla = () => rutaVisible.value ?? '/';
    final void Function(FlutterErrorDetails)? alErrorAnterior = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails d) {
      fallos.alExcepcion(d.exception);
      if (alErrorAnterior != null) {
        alErrorAnterior(d);
      } else {
        FlutterError.presentError(d);
      }
    };
    final bool Function(Object, StackTrace)? alErrorDePlataforma = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (Object e, StackTrace pila) {
      fallos.alExcepcion(e);
      return alErrorDePlataforma?.call(e, pila) ?? false;
    };
    // El enlace con el que se abrió la página (p. ej. «/u/<código>») se lee ANTES del primer
    // runApp: mientras se conecta, la pantalla de espera le informa su ruta al navegador y el
    // motor web da por perdida la del enlace (la app abría en Inicio en vez de en la invitación).
    final String? enlace = rutaDelEnlace(WidgetsBinding.instance.platformDispatcher.defaultRouteName);
    // La caja negra: primero se lee cómo se cerró la vez anterior y solo después se apunta lo de esta vez.
    cajaNegra.almacen = almacen;
    final Arranque arranque = cajaNegra.leerArranque();
    rutaVisible.addListener(() => cajaNegra.rutaCambio(rutaVisible.value));
    cajaNegra.empezar();
    runApp(ArranqueReal(iniciar: iniciarModoReal, app: MisanApp(rutaInicial: enlace, arranque: arranque)));
  } else {
    runApp(const MisanApp());
  }
}

/// La ruta de un enlace con el que se abrió la app, o nulo si se abrió sin enlace («», «/»).
/// Vale el enlace de invitación («/u/<código>»), las pestañas «/sanes», «/pagos» y «/perfil» y «Tu fecha de cobro»
/// («/mi-fecha/<san>»): lo demás abre por el camino de siempre.
/// En Android llega la dirección entera («https://app.misan.do/#/u/<código>»): se lee igual (ver [rutaDeLaDireccion]).
String? rutaDelEnlace(String? nombre) {
  final String r = rutaDeLaDireccion(nombre ?? '');
  if (r.startsWith('/u/') && r.length > 3) return r;
  if (r.startsWith('/d/') && r.length > 3) return r;
  // F7: «Nuevo san» con los datos de la calculadora de la portada (solo si todos vienen y son buenos).
  if (r.startsWith('/nuevo?') && datosDeNuevoEnLaDireccion(r) != null) return r;
  // «Tu fecha de cobro» solo necesita el san, que va en la dirección.
  if (r.startsWith('/mi-fecha/') && r.length > 10) return r;
  // Recargar la página en una pestaña principal se queda en ella (las demás pantallas piden argumentos).
  if (r == '/sanes' || r == '/pagos' || r == '/perfil') return r;
  return null;
}

/// La ruta de la app dentro de una dirección. En la web ya llega como ruta («/u/K7M2QX9P») y no cambia. En Android
/// llega la dirección entera del enlace: «https://app.misan.do/#/u/K7M2QX9P» (como los comparte la app),
/// «https://app.misan.do/u/K7M2QX9P» o «misan://app/u/K7M2QX9P»; y con la app ya abierta, «/#/u/K7M2QX9P». De todas
/// sale «/u/K7M2QX9P»: lo que va después de «#» o, si no hay, después del anfitrión.
String rutaDeLaDireccion(String direccion) {
  final String d = direccion.trim();
  final Uri? u = Uri.tryParse(d);
  if (u == null) return d;
  if ((u.path.isEmpty || u.path == '/') && u.fragment.startsWith('/')) return u.fragment;
  if (!u.hasScheme) return d;
  return u.hasQuery ? '${u.path}?${u.query}' : u.path;
}

class MisanApp extends StatefulWidget {
  const MisanApp({super.key, this.rutaInicial, this.arranque});

  /// Ruta con la que abre la app (las pruebas la usan; en la web viene del navegador).
  final String? rutaInicial;

  /// Cómo se cerró la vez anterior (modo real): se reabre donde estaba, con Inicio debajo.
  final Arranque? arranque;

  static String _normalizar(String? nombre) {
    String ruta = '/';
    if (nombre != null && nombre.isNotEmpty) {
      final String r = rutaDeLaDireccion(nombre);
      final Uri? u = Uri.tryParse(r);
      ruta = u != null ? u.path : r;
    }
    if (ruta.isEmpty) ruta = '/';
    if (!ruta.startsWith('/')) ruta = '/$ruta';
    if (ruta.length > 1 && ruta.endsWith('/')) ruta = ruta.substring(0, ruta.length - 1);
    return ruta;
  }

  /// Todas las rutas con nombre de la tabla de [_generar] (una prueba comprueba que no falte
  /// ninguna). Además hay rutas con parámetro: «/recordatorios/<san>» y «/u/<código>».
  static const List<String> rutasConNombre = <String>[
    '/',
    '/inicio',
    '/entrar',
    '/entrar/correo',
    '/entrar/codigo',
    '/perfil/celular',
    '/perfil/celular/codigo',
    '/entrar/olvide',
    '/entrar/pin',
    '/entrar/pin-nuevo',
    '/sanes',
    '/pagos',
    '/perfil',
    '/san',
    '/san/oficina',
    '/familiar',
    '/san/familiar',
    '/cuotas',
    '/cambio',
    '/recordatorios',
    '/plus',
    '/validar',
    '/pagar',
    '/san/barrio',
    '/san/contabilidad',
    '/san/contabilidad/mes',
    '/san/contabilidad/miembros',
    '/cuenta',
    '/nuevo',
    '/calculadora',
    '/como-te-avisamos',
    '/apariencia',
    '/demostracion',
    '/bienvenida',
    '/registro',
    '/registro/correo',
    '/registro/correo-codigo',
    '/registro/telefono',
    '/registro/codigo',
    '/registro/datos',
    '/division',
    '/division/invitada',
    '/registro/cuenta',
    '/registro/terminos',
    '/registro/seguridad',
    '/bloqueo',
    '/unirme',
    '/miembro',
    '/avisos',
    '/estado',
    '/terminos',
    '/invitar',
    '/armar',
    '/asignar',
    '/proximo',
    '/importar',
    '/foto',
    '/invitacion',
    '/u',
    '/san/primas',
    '/orden',
    '/cuadre',
    '/salida',
  ];

  /// Pantallas que siempre se ven en la marca (Flamboyán claro).
  static bool _esDeMarca(String nombre) =>
      nombre == '/' ||
      nombre == '/bienvenida' ||
      nombre.startsWith('/registro') ||
      nombre.startsWith('/entrar') ||
      nombre == '/invitacion' ||
      nombre == '/unirme' ||
      nombre == '/u' ||
      nombre.startsWith('/u/') ||
      nombre.startsWith('/d/');

  /// Si [nombre] es de las pantallas que siempre se ven en la marca (el riel de computadora no sale en ellas).
  static bool esRutaDeMarca(String nombre) => _esDeMarca(nombre);

  /// En computadora, las rutas que se componen a lo ancho; las demás van en la columna de 640.
  static bool _esAncha(String nombre) => rutasDePestana.contains(nombre) || nombre.startsWith('/san/') || nombre == '/entrar' || nombre == '/entrar/codigo';

  static Route<dynamic> _generar(RouteSettings settings) {
    final String ruta = _normalizar(settings.name);
    // Modo real: pantallas propias (la maqueta no pasa por aquí).
    if (modoReal) {
      final ({Widget pantalla, String nombre, bool hoja}) real =
          pantallaDelModoReal(
              ruta,
              settings.arguments ?? (ruta == '/nuevo' ? datosDeNuevoEnLaDireccion(settings.name) : null),
              rutasConNombre);
      // Lo que aún no está conectado abre la hoja «Esto llega en la próxima entrega».
      if (real.hoja) return rutaProximaEntrega(RouteSettings(name: real.nombre));
      final Widget pantallaReal = AreaDeRuta(ancha: _esAncha(real.nombre), child: real.pantalla);
      final Widget vista = _esDeMarca(real.nombre) ? TemaMarca(child: pantallaReal) : pantallaReal;
      return MaterialPageRoute<void>(
        settings: RouteSettings(name: real.nombre),
        builder: (BuildContext context) => vista,
      );
    }
    Widget pantalla;
    String nombre = ruta;
    switch (ruta) {
      case '/':
        pantalla = const PantallaSplash();
        break;
      case '/inicio':
        pantalla = const PantallaPrincipal();
        break;
      case '/entrar':
        pantalla = const PantallaEntrar();
        break;
      case '/entrar/correo':
        pantalla = const PantallaRegistroCorreo(entrar: true);
        break;
      case '/entrar/codigo':
        pantalla = const PantallaRegistroCodigo(modo: ModoCodigo.entrarCorreo);
        break;
      case '/perfil/celular':
        pantalla = const PantallaRegistroTelefono(cambiar: true);
        break;
      case '/perfil/celular/codigo':
        pantalla = const PantallaRegistroCodigo(modo: ModoCodigo.cambiarCelular);
        break;
      case '/entrar/olvide':
        pantalla = const PantallaRegistroCodigo(modo: ModoCodigo.olvidePin);
        break;
      case '/entrar/pin':
        pantalla = const PantallaEntrarPin();
        break;
      case '/entrar/pin-nuevo':
        pantalla = const PantallaPinNuevo();
        break;
      case '/sanes':
        pantalla = const PantallaPrincipal(pestana: 1);
        break;
      case '/pagos':
        pantalla = const PantallaPrincipal(pestana: 2);
        break;
      case '/perfil':
        pantalla = const PantallaPrincipal(pestana: 3);
        break;
      case '/san':
      case '/san/oficina':
        pantalla = PantallaSan(id: oficina.id);
        break;
      case '/familiar':
      case '/san/familiar':
        pantalla = PantallaSan(id: familiar.id);
        break;
      case '/cuotas':
        pantalla = PantallaSan(id: oficina.id, pestana: 1);
        break;
      case '/cambio':
        pantalla = PantallaSan(id: oficina.id, abrirCambio: true);
        break;
      case '/recordatorios':
        pantalla = const PantallaListaRecordatorios();
        break;
      case '/plus':
        pantalla = const PantallaPlus();
        break;
      case '/validar':
        {
          final Object? args = settings.arguments;
          pantalla = args is San ? PantallaValidar(san: args) : const PantallaValidar();
        }
        break;
      case '/pagar':
        {
          final Object? args = settings.arguments;
          pantalla = args is ArgumentosAtrasada
              ? PantallaPagar(atrasada: args.cuota)
              : args is ArgumentosEntrega
              ? PantallaPagar(san: args.san, entrega: args)
              : (args is San ? PantallaPagar(san: args) : const PantallaPagar());
        }
        break;
      case '/san/barrio':
        pantalla = const PantallaSanBarrio();
        break;
      case '/san/contabilidad':
        pantalla = const PantallaSanNumeros();
        break;
      case '/san/contabilidad/mes':
        pantalla = const PantallaSanNumeros(pestana: 1);
        break;
      case '/san/contabilidad/miembros':
        pantalla = const PantallaSanNumeros(pestana: 2);
        break;
      case '/cuenta':
        pantalla = const PantallaCuenta();
        break;
      case '/nuevo':
        {
          final Object? args = settings.arguments;
          pantalla = PantallaNuevoSan(
              sinTerminarId: args is String ? args : null, inicial: args is DatosCalculadora ? args : null);
        }
        break;
      case '/calculadora':
        pantalla = PantallaCalculadora(primerCobroInicial: settings.arguments is DateTime ? settings.arguments as DateTime : null);
        break;
      case '/como-te-avisamos':
        pantalla = const PantallaAvisos();
        break;
      case '/apariencia':
        pantalla = const PantallaApariencia();
        break;
      case '/demostracion':
        pantalla = const PantallaDemostracion();
        break;
      case '/bienvenida':
        pantalla = const PantallaBienvenida();
        break;
      case '/registro':
        pantalla = const PantallaRegistroEntrada();
        break;
      case '/registro/correo':
        pantalla = const PantallaRegistroCorreo();
        break;
      case '/registro/correo-codigo':
        pantalla = const PantallaRegistroCodigo(modo: ModoCodigo.correo);
        break;
      case '/registro/telefono':
        pantalla = const PantallaRegistroTelefono();
        break;
      case '/registro/codigo':
        pantalla = const PantallaRegistroCodigo();
        break;
      case '/registro/datos':
        pantalla = const PantallaRegistroDatos();
        break;
      case '/registro/cuenta':
        pantalla = const PantallaCuenta(registro: true);
        break;
      case '/registro/terminos':
        pantalla = const PantallaRegistroTerminos();
        break;
      case '/registro/seguridad':
        pantalla = const PantallaRegistroSeguridad();
        break;
      case '/bloqueo':
        pantalla = PantallaBloqueo(entrando: settings.arguments == 'entrar');
        break;
      case '/unirme':
        pantalla = const PantallaUnirme();
        break;
      case '/miembro':
        {
          final Object? args = settings.arguments;
          pantalla = args is ArgumentosMiembro
              ? PantallaMiembro(sanId: args.sanId, miembro: args.miembro)
              : const PantallaMiembro();
        }
        break;
      case '/avisos':
        pantalla = const PantallaNotificaciones();
        break;
      case '/division':
        {
          final Object? args = settings.arguments;
          pantalla = PantallaDivision(id: args is String ? args : '');
        }
        break;
      case '/division/invitada':
        {
          final Object? args = settings.arguments;
          pantalla = PantallaDivisionInvitada(id: args is String ? args : '');
        }
        break;
      case '/salida':
        {
          final Object? args = settings.arguments;
          pantalla = PantallaSalida(id: args is String ? args : '');
        }
        break;
      case '/cuadre':
        {
          final Object? args = settings.arguments;
          pantalla = PantallaCuadre(sanId: args is String ? args : 'oficina');
        }
        break;
      case '/estado':
        {
          final Object? args = settings.arguments;
          pantalla = args is ArgumentosEstado
              ? PantallaEstadoCuenta(sanId: args.sanId, miembro: args.miembro)
              : const PantallaEstadoCuenta();
        }
        break;
      case '/terminos':
        pantalla = const PantallaTerminos();
        break;
      case '/invitar':
        {
          final Object? args = settings.arguments;
          // Invitar es de quien organiza el san: el que se está armando, o, de muestra, algún
          // san que la persona organice.
          final bool puede = args is SanNuevo
              ? puedeOrganizar(sanEnFormacion(args))
              : sanesQueAdministras.isNotEmpty;
          pantalla = puede
              ? PantallaInvitar(san: args is SanNuevo ? args : null)
              : const PantallaSoloOrganiza();
        }
        break;
      case '/armar':
      case '/asignar':
        {
          final Object? args = settings.arguments;
          final San sanArmar = args is San ? args : sanPorId('cooperativa')!;
          pantalla = puedeOrganizar(sanArmar)
              ? PantallaArmar(san: sanArmar)
              : const PantallaSoloOrganiza();
        }
        break;
      case '/proximo':
        {
          final Object? args = settings.arguments;
          // Sin argumentos no se asume un san: cae en el de Contabilidad y se comprueba el rol de ese.
          final San sanProximo = args is San ? args : contabilidad;
          pantalla = puedeOrganizar(sanProximo)
              ? PantallaProximo(san: sanProximo)
              : const PantallaSoloOrganiza();
        }
        break;
      case '/importar':
        pantalla = const PantallaImportar();
        break;
      case '/foto':
        pantalla = const PantallaFoto();
        break;
      case '/invitacion':
      case '/u':
        pantalla = const PantallaInvitacion();
        break;
      case '/san/primas':
        pantalla = const PantallaSanPrimas();
        break;
      case '/orden':
        {
          final Object? args = settings.arguments;
          // Con argumentos lo abre un flujo de quien organiza; sin ellos es el orden del San de la oficina.
          pantalla = args is ArgumentosOrden
              ? PantallaOrden(titulo: args.titulo, nombres: args.nombres)
              : (puedeOrganizar(oficina) ? const PantallaOrden() : const PantallaSoloOrganiza());
        }
        break;
      default:
        final String idRecordatorios =
            ruta.startsWith('/recordatorios/') ? ruta.substring('/recordatorios/'.length) : '';
        if (idRecordatorios.isNotEmpty &&
            sanesTodos.any((San s) => s.id == idRecordatorios)) {
          final San sanRec = sanPorId(idRecordatorios)!;
          pantalla = puedeOrganizar(sanRec)
              ? PantallaRecordatorios(san: sanRec)
              : const PantallaSoloOrganiza();
        } else if (ruta.startsWith('/u/')) {
          // El enlace de invitación: /u/K7M2QX9P.
          pantalla = PantallaInvitacion(codigo: ruta.substring(3));
        } else {
          pantalla = const PantallaSplash();
          nombre = '/';
        }
    }
    // Antes de entrar (y la invitación) siempre se ve la marca, elija lo que elija la persona.
    final bool deMarca = _esDeMarca(nombre);
    final Widget vista = deMarca ? TemaMarca(child: pantalla) : pantalla;
    return MaterialPageRoute<void>(
      settings: RouteSettings(name: nombre),
      builder: (BuildContext context) => vista,
    );
  }

  @override
  State<MisanApp> createState() => _EstadoMisanApp();
}

class _EstadoMisanApp extends State<MisanApp> {
  /// Tras cambiar de idioma: las rutas con que vuelve a arrancar la app. Nulo en el primer arranque.
  List<String>? _alVolver;

  @override
  void initState() {
    super.initState();
    idiomaEnUso.addListener(_cambioDeIdioma);
  }

  @override
  void dispose() {
    idiomaEnUso.removeListener(_cambioDeIdioma);
    super.dispose();
  }

  /// Toda la app se vuelve a crear: con sesión (y en la maqueta) en Inicio; sin ella, en el paso de entrada donde
  /// estaba. Un enlace de invitación o de división abierto se vuelve a abrir encima de Inicio.
  void _cambioDeIdioma() {
    final String ruta = rutaVisible.value ?? '/';
    final List<String> rutas = <String>[
      if (modoReal && sesionReal.actual == null) ...<String>[
        if (ruta.startsWith('/u/')) ruta else '/entrar',
        if (ruta == '/entrar/codigo') ruta,
      ] else ...<String>[
        '/inicio',
        if (ruta.startsWith('/u/') || ruta.startsWith('/d/')) ruta,
      ],
    ];
    // Con las mismas claves globales, el navegador de antes (con sus pantallas sin traducir) se mudaría al nuevo.
    claveNavegador = GlobalKey<NavigatorState>();
    claveAvisos = GlobalKey<ScaffoldMessengerState>();
    rastroDeRutas.pila.clear();
    olvidarTextosDelIdiomaAnterior();
    setState(() => _alVolver = rutas);
  }

  @override
  Widget build(BuildContext context) {
    final String? rutaInicial = widget.rutaInicial;
    final Arranque? arranque = widget.arranque;
    return ListenableBuilder(
      listenable: apariencia,
      builder: (BuildContext context, Widget? _) {
        final PaletaMiSan p = apariencia.paleta;
        return MaterialApp(
          key: ValueKey<Idioma>(idiomaEnUso.value),
          title: 'MiSan',
          debugShowCheckedModeBanner: false,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: <Locale>[for (final Idioma i in Idioma.values) Locale(i.codigo)],
          locale: Locale(idiomaEnUso.value.codigo),
          theme: construirTema(p, Brightness.light),
          darkTheme: construirTema(p, Brightness.dark),
          themeMode: apariencia.modo,
          builder: (BuildContext context, Widget? hijo) {
            // Íconos de la barra del sistema: oscuros sobre fondo claro y al revés.
            final bool oscuro = Theme.of(context).brightness == Brightness.dark;
            final Brightness iconos = oscuro ? Brightness.light : Brightness.dark;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: const Color(0x00000000),
                systemNavigationBarColor: const Color(0x00000000),
                statusBarIconBrightness: iconos,
                statusBarBrightness: oscuro ? Brightness.dark : Brightness.light,
                systemNavigationBarIconBrightness: iconos,
                systemNavigationBarContrastEnforced: false,
              ),
              child: _PintorFondo(
                // En teléfono, la columna de siempre; desde 1024 px (versión conectada), el riel y el área de trabajo.
                child: MarcoApp(
                  child: ConBandaDeVersion(child: ConFranjaDeFallo(child: hijo ?? const SizedBox.shrink())),
                ),
              ),
            );
          },
          navigatorKey: claveNavegador,
          scaffoldMessengerKey: claveAvisos,
          navigatorObservers: <NavigatorObserver>[ObservadorAvisos(), _ObservadorRuta(), rastroDeRutas],
          onGenerateRoute: MisanApp._generar,
          onGenerateInitialRoutes: (String inicial) {
            final List<String>? volver = _alVolver;
            if (volver != null) {
              return <Route<dynamic>>[for (final String r in volver) MisanApp._generar(RouteSettings(name: r))];
            }
            // Modo real: tras recargar la página se reabre donde estaba (en silencio), con Inicio
            // debajo. Un enlace en la dirección (invitación o pestaña) siempre gana.
            final Arranque? ar = arranque;
            final Reapertura? re = modoReal && ar != null
                ? planearReapertura(
                    ar,
                    haySesion: sesionReal.actual != null,
                    enlace: rutaInicial,
                  )
                : null;
            if (re != null) {
              final String? sanId = re.sanId;
              if (sanId != null) {
                // Armar se abre cuando ya se leyeron los sanes: mientras, Inicio.
                WidgetsBinding.instance.addPostFrameCallback((Duration _) => reabrirArmar(sanId));
              }
              return <Route<dynamic>>[
                for (final String r in re.rutas)
                  MisanApp._generar(RouteSettings(name: r, arguments: r == '/nuevo' ? restaurarNuevoSan : null)),
              ];
            }
            final Route<dynamic> r = MisanApp._generar(RouteSettings(name: rutaInicial ?? inicial));
            // Una hoja no puede ser la primera pantalla: debajo va Inicio.
            if (r is ModalBottomSheetRoute) {
              return <Route<dynamic>>[MisanApp._generar(const RouteSettings(name: '/inicio')), r];
            }
            return <Route<dynamic>>[r];
          },
          onUnknownRoute: (RouteSettings settings) => MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/'),
            builder: (BuildContext context) => TemaMarca(child: const PantallaSplash()),
          ),
        );
      },
    );
  }
}

/// Ancho máximo de la app: MiSan es de teléfono y en pantalla ancha se ve como una columna.
const double anchoMaximoApp = 640;

/// En pantallas de más de [anchoMaximoApp] el contenido (rutas, hojas, diálogos, avisos y barra
/// de abajo) va en una columna centrada, con una línea fina de contorno a cada lado. En teléfono
/// no cambia nada. Dentro, `MediaQuery` dice el ancho de la columna, no el de la ventana.
class ColumnaCentrada extends StatelessWidget {
  const ColumnaCentrada({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    if (mq.size.width <= anchoMaximoApp) return child;
    final ColorScheme c = Theme.of(context).colorScheme;
    return ColoredBox(
      color: c.surfaceContainerHighest,
      child: Center(
        child: SizedBox(
          width: anchoMaximoApp,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: Border.symmetric(vertical: BorderSide(color: c.outlineVariant)),
            ),
            child: MediaQuery(
              data: mq.copyWith(size: Size(anchoMaximoApp, mq.size.height)),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// La ruta de pantalla que se está viendo (sin contar hojas ni diálogos).
final ValueNotifier<String?> rutaVisible = ValueNotifier<String?>(null);

class _ObservadorRuta extends NavigatorObserver {
  void _poner(Route<dynamic>? ruta) {
    if (ruta is! PageRoute<dynamic>) return;
    // Se avisa después del cuadro: el navegador puede estar construyéndose.
    final String? nombre = ruta.settings.name;
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      rutaVisible.value = nombre;
      fallos.alCambiarDePantalla(nombre);
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _poner(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _poner(newRoute);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute<dynamic>) _poner(previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _poner(previousRoute);
}

/// Después de cada cuadro pinta el fondo de la página web con los colores de arriba y de abajo
/// de la pantalla visible: así cambia también con la paleta, el modo o el tema del teléfono.
class _PintorFondo extends StatefulWidget {
  const _PintorFondo({required this.child});

  final Widget child;

  @override
  State<_PintorFondo> createState() => _EstadoPintorFondo();
}

class _EstadoPintorFondo extends State<_PintorFondo> {
  @override
  void initState() {
    super.initState();
    rutaVisible.addListener(_programar);
  }

  @override
  void dispose() {
    rutaVisible.removeListener(_programar);
    super.dispose();
  }

  void _programar() {
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (mounted) _pintar();
    });
  }

  void _pintar() {
    final String? ruta = rutaVisible.value;
    final bool conBanda = esPantallaConBanda(ruta);
    final bool deMarca = ruta == null || MisanApp._esDeMarca(ruta);
    // Las pantallas de marca se ven siempre en Flamboyán claro; el resto, en el tema activo.
    final ColoresMiSan k = deMarca ? paletaMarca.claro! : context.col;
    if (ruta != null && ruta.startsWith('/entrar')) {
      // «Entrar» es rojo de arriba abajo: la barra del navegador (theme-color) también.
      pintarFondoNavegador(entrarRojoArriba, entrarRojoAbajo);
    } else if (conBanda) {
      // Arriba, el primer color del degradado de la banda; abajo, el fondo de la barra de
      // pestañas (en la bienvenida y el splash, el último color del degradado).
      pintarFondoNavegador(k.bandaDe, deMarca ? k.bandaA : k.tarjeta);
    } else {
      // Arriba, el fondo de la AppBar (k.superficie); abajo, el de la pantalla.
      pintarFondoNavegador(k.superficie, k.superficie);
    }
  }

  @override
  Widget build(BuildContext context) {
    _programar();
    return widget.child;
  }
}
