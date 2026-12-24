import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../enlaces.dart';
import '../idioma.dart';
import '../servidor/modo.dart';
import '../tema.dart';
import '../widgets/piezas_telefono.dart';
import 'abrir_enlace.dart';
import 'version.dart';

/// Cada cuánto, como mucho, se pregunta si hay una APK más nueva.
const Duration cadaCuantoAvisoApk = Duration(hours: 6);

/// Si un intento falla, cuánto se espera para volver a intentar.
const Duration reintentoAvisoApk = Duration(minutes: 15);

/// Cuánto se espera la respuesta antes de dejarlo.
const Duration esperaAvisoApk = Duration(seconds: 8);

/// Los mensajes de la tarjeta.
String get textoTituloApk => tr('Hay una versión nueva de MiSan');
String get textoLineaApk => tr('Se instala encima de la que tienes. No pierdes nada.');
String get textoFalloApk => tr('No se pudo abrir la descarga. Inténtalo otra vez.');
String get textoRotuloNuevo => tr('Lo nuevo');
String get textoRotuloArreglado => tr('Lo arreglado');
String get textoVerTodoApk => tr('Ver todo lo nuevo');
String get textoVerCambiosApk => tr('Ver todo lo que cambió');

/// Lo que sigue después de tocar «Descargar» (0.41.1, F26): abrir el archivo, Instalar y el aviso de Android.
String get textoPasosApk =>
    tr('Cuando baje, ábrelo y toca Instalar. Si Android te avisa, toca «Instalar de todas formas»: es MiSan.');

/// «Ahora no» esconde la tarjeta tanto como esto (o hasta que salga otra versión).
const Duration escondeAhoraNoApk = Duration(days: 3);
const String _llaveAhoraNo = 'aviso_apk_ahora_no';

/// Lo más que cabe de cada texto de las novedades, cuántos entran por lista y cuántos se ven en la tarjeta.
const int maxLetrasNovedad = 120;
const int maxNovedadesPorLista = 6;
const int maxNovedadesVisibles = 3;

/// Avisa, en la APK de Android, de que hay una APK más nueva. Lee el JSON de `MISAN_APK_AVISO`
/// (`{"version":"0.38.0","compilacion":142,"url":"https://…/MiSan.apk","peso_mb":62}`) al arrancar y al volver a primer
/// plano, como mucho cada 6 horas y con `?t=` para saltar cachés. Avisa solo si `compilacion` es MAYOR que la de la app
/// instalada. Todo fallo (sin red, JSON raro, campos que faltan, `url` que no es https) se ignora en silencio.
///
/// Opcionales: `apk` (el .apk directo), `notas` (página con todo lo nuevo), `fecha` y `novedades`
/// (`{"nuevo":[…],"arreglado":[…]}`). `apk` y `notas` valen solo si son https del MISMO anfitrión que `MISAN_APK_AVISO`
/// (y `apk` termina en `.apk`); los textos se recortan a 120 letras y entran 6 por lista. Lo que no cumpla se ignora.
///
/// Si la dirección está vacía, o corre en la web, o no es Android, NO existe: no pide nada a la red ni dibuja nada.
class AvisoApk extends ChangeNotifier with WidgetsBindingObserver {
  String _direccion = misanApkAviso;
  bool _web = kIsWeb;
  TargetPlatform _plataforma = defaultTargetPlatform;
  int _compilacion = numeroDeCompilacion;
  Future<String?> Function(Uri direccion) _leer = _leerConRed;
  DateTime Function() _ahora = DateTime.now;
  Future<bool> Function(Uri direccion) _abrir = abrirEnlaceExterno;
  Future<bool> Function(Uri direccion) _abrirNotas = abrirEnlaceEnLaApp;
  Future<String?> Function() _leerAhoraNo = _leerAhoraNoDelTelefono;
  Future<void> Function(String valor) _guardarAhoraNo = _guardarAhoraNoEnElTelefono;

  DateTime? _ultimaBuena;
  DateTime? _ultimoIntento;
  bool _ultimoFallo = false;
  bool _enCurso = false;
  bool _observando = false;
  Uri? _url;
  Uri? _apk;
  Uri? _notas;
  String _versionNueva = '';
  String? _fecha;
  List<String> _nuevo = const <String>[];
  List<String> _arreglado = const <String>[];
  bool _hayNueva = false;
  bool _oculta = false;

  /// La versión que se escondió con «Ahora no»: una versión distinta vuelve a enseñar la tarjeta.
  String? _versionOculta;
  bool _fallo = false;
  bool _descargaPedida = false;

  /// La función existe en esta app (hay dirección, no es la web y es Android).
  bool get activo => _direccion.isNotEmpty && !_web && _plataforma == TargetPlatform.android;

  /// La tarjeta está a la vista.
  bool get visible => _hayNueva && !_oculta;

  /// Ya se tocó «Descargar» y el navegador abrió el archivo: toca decir qué sigue (F26).
  bool get descargaPedida => _descargaPedida;

  /// Se intentó abrir la descarga y no se pudo.
  bool get fallo => _fallo;

  /// Adonde lleva «Descargar».
  Uri? get url => _url;

  /// El .apk directo, si `ultima.json` lo trae y es válido (https, mismo anfitrión, termina en `.apk`).
  Uri? get apk => _apk;

  /// La página con todo lo nuevo, si `ultima.json` la trae y es válida (https, mismo anfitrión).
  Uri? get notas => _notas;

  /// La versión publicada («0.39.1»).
  String get versionNueva => _versionNueva;

  /// La fecha de publicación tal como viene («2026-12-19»), si viene.
  String? get fecha => _fecha;

  /// Las novedades limpias (máximo 6 de cada una, de 120 letras). Vacías si no vienen.
  List<String> get nuevo => _nuevo;
  List<String> get arreglado => _arreglado;

  /// Adonde abre «Descargar»: el .apk directo si lo hay; si no, [url].
  Uri? get destinoDescarga => _apk ?? _url;

  /// Hay novedades que enseñar en la tarjeta.
  bool get hayNovedades => _nuevo.isNotEmpty || _arreglado.isNotEmpty;

  /// Para las pruebas: pone la configuración, la plataforma, el cliente de red, el reloj y el lanzador a mano, y deja
  /// todo como recién arrancado (sin tarjeta, sin consulta hecha).
  void usarParaPruebas({
    String direccion = '',
    bool web = false,
    TargetPlatform plataforma = TargetPlatform.android,
    int? compilacion,
    Future<String?> Function(Uri direccion)? leer,
    DateTime Function()? ahora,
    Future<bool> Function(Uri direccion)? abrir,
    Future<bool> Function(Uri direccion)? abrirNotas,
    Future<String?> Function()? leerAhoraNo,
    Future<void> Function(String valor)? guardarAhoraNo,
  }) {
    _direccion = direccion;
    _web = web;
    _plataforma = plataforma;
    _compilacion = compilacion ?? numeroDeCompilacion;
    _leer = leer ?? (Uri _) async => null;
    _ahora = ahora ?? DateTime.now;
    _abrir = abrir ?? (Uri _) async => false;
    _abrirNotas = abrirNotas ?? (Uri _) async => false;
    _leerAhoraNo = leerAhoraNo ?? () async => null;
    _guardarAhoraNo = guardarAhoraNo ?? (String _) async {};
    _ultimaBuena = null;
    _ultimoIntento = null;
    _ultimoFallo = false;
    _enCurso = false;
    _url = null;
    _apk = null;
    _notas = null;
    _versionNueva = '';
    _fecha = null;
    _nuevo = const <String>[];
    _arreglado = const <String>[];
    _hayNueva = false;
    _oculta = false;
    _versionOculta = null;
    _fallo = false;
    _descargaPedida = false;
    _quitarObservador();
    notifyListeners();
  }

  /// Arranca: lee ya y cada vez que la app vuelve a primer plano. No hace nada si la función no está [activo]. Lo llama `main()`.
  void empezar() {
    if (!activo) return;
    if (!_observando) {
      WidgetsBinding.instance.addObserver(this);
      _observando = true;
    }
    revisar();
  }

  void _quitarObservador() {
    if (_observando) {
      WidgetsBinding.instance.removeObserver(this);
      _observando = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed) revisar();
  }

  /// Lee el JSON una vez, si ya pasaron 6 horas desde la última lectura buena. Si el último intento falló, reintenta
  /// pasados 15 minutos.
  Future<void> revisar() async {
    if (!activo || _enCurso) return;
    final DateTime ahora = _ahora();
    final DateTime? buena = _ultimaBuena;
    if (buena != null && ahora.difference(buena) < cadaCuantoAvisoApk) return;
    final DateTime? intento = _ultimoIntento;
    if (_ultimoFallo && intento != null && ahora.difference(intento) < reintentoAvisoApk) return;
    _ultimoIntento = ahora;
    _enCurso = true;
    bool buenaLectura = false;
    try {
      buenaLectura = await _leerYAplicar(ahora);
    } catch (_) {
      // Sin red, JSON raro, tiempo agotado: en silencio.
    } finally {
      _enCurso = false;
      _ultimoFallo = !buenaLectura;
      if (buenaLectura) _ultimaBuena = ahora;
    }
  }

  /// Devuelve true si la respuesta fue válida (haya o no versión nueva).
  Future<bool> _leerYAplicar(DateTime ahora) async {
    final Uri? base = Uri.tryParse(_direccion);
    if (base == null || !base.hasScheme) return false;
    final Uri pedido = base.replace(queryParameters: <String, String>{
      ...base.queryParameters,
      't': '${ahora.millisecondsSinceEpoch}',
    });
    final String? texto = await _leer(pedido);
    if (texto == null) return false;
    final Object? datos = jsonDecode(texto);
    if (datos is! Map) return false;
    final Object? version = datos['version'];
    final Object? compilacion = datos['compilacion'];
    final Object? direccionApk = datos['url'];
    if (version is! String || version.trim().isEmpty) return false;
    if (compilacion is! int) return false;
    if (direccionApk is! String || !direccionApk.startsWith('https://')) return false;
    final Uri? url = Uri.tryParse(direccionApk);
    if (url == null || url.host.isEmpty) return false;
    final bool nueva = compilacion > _compilacion;
    final Uri? apk = _enlaceValido(datos['apk'], base, terminaEn: '.apk');
    final Uri? notas = _enlaceValido(datos['notas'], base);
    final Object? fechaCruda = datos['fecha'];
    final String? fecha = fechaCruda is String ? _limpiarTexto(fechaCruda) : null;
    final Object? novedades = datos['novedades'];
    final List<String> nuevo = novedades is Map ? _limpiarLista(novedades['nuevo']) : const <String>[];
    final List<String> arreglado = novedades is Map ? _limpiarLista(novedades['arreglado']) : const <String>[];
    final String laVersion = version.trim();
    // «Ahora no» de antes: la misma versión, hace menos de 3 días, sigue escondida (0.41.1, F56).
    bool escondida = false;
    if (_oculta && _versionOculta != null && _versionOculta != laVersion) {
      _oculta = false;
      _versionOculta = null;
    }
    if (nueva && !_oculta) {
      try {
        escondida = _ahoraNoVigente(await _leerAhoraNo(), laVersion, ahora);
      } catch (_) {}
      if (escondida) {
        _oculta = true;
        _versionOculta = laVersion;
      }
    }
    if (nueva == _hayNueva &&
        url == _url &&
        apk == _apk &&
        notas == _notas &&
        laVersion == _versionNueva &&
        fecha == _fecha &&
        listEquals(nuevo, _nuevo) &&
        listEquals(arreglado, _arreglado)) {
      if (escondida) notifyListeners();
      return true;
    }
    _hayNueva = nueva;
    _url = url;
    _apk = apk;
    _notas = notas;
    _versionNueva = laVersion;
    _fecha = fecha;
    _nuevo = nuevo;
    _arreglado = arreglado;
    notifyListeners();
    return true;
  }

  /// [crudo] si es un https del MISMO anfitrión que [base] (y termina en [terminaEn], si se pide); si no, null.
  static Uri? _enlaceValido(Object? crudo, Uri base, {String? terminaEn}) {
    if (crudo is! String) return null;
    final String texto = crudo.trim();
    if (!texto.startsWith('https://')) return null;
    final Uri? u = Uri.tryParse(texto);
    if (u == null || !u.hasScheme || u.scheme != 'https' || u.host.isEmpty) return null;
    if (u.host.toLowerCase() != base.host.toLowerCase()) return null;
    if (terminaEn != null && !u.path.toLowerCase().endsWith(terminaEn)) return null;
    return u;
  }

  /// Un texto sin saltos de línea ni espacios de más, de 120 letras como mucho (si pasa, termina en «…»). Vacío = null.
  static String? _limpiarTexto(String crudo) {
    final String t = crudo.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty) return null;
    if (t.length <= maxLetrasNovedad) return t;
    return '${t.substring(0, maxLetrasNovedad - 1).trimRight()}…';
  }

  static List<String> _limpiarLista(Object? crudo) {
    if (crudo is! List) return const <String>[];
    final List<String> salida = <String>[];
    for (final Object? e in crudo) {
      if (e is! String) continue;
      final String? t = _limpiarTexto(e);
      if (t == null) continue;
      salida.add(t);
      if (salida.length == maxNovedadesPorLista) break;
    }
    return List<String>.unmodifiable(salida);
  }

  /// «Ahora no»: la esconde 3 días o hasta que salga otra versión, lo que pase primero. Se guarda en el teléfono.
  void ahoraNo() {
    _oculta = true;
    _versionOculta = _versionNueva;
    _fallo = false;
    notifyListeners();
    final String valor = '$_versionNueva|${_ahora().millisecondsSinceEpoch}';
    _guardarAhoraNo(valor).catchError((Object _) {});
  }

  /// [guardado] («0.41.0|1766000000000») vale si es de [version] y tiene menos de [escondeAhoraNoApk].
  static bool _ahoraNoVigente(String? guardado, String version, DateTime ahora) {
    if (guardado == null) return false;
    final int corte = guardado.indexOf('|');
    if (corte <= 0) return false;
    if (guardado.substring(0, corte) != version) return false;
    final int? ms = int.tryParse(guardado.substring(corte + 1));
    if (ms == null) return false;
    final Duration paso = ahora.difference(DateTime.fromMillisecondsSinceEpoch(ms));
    return !paso.isNegative && paso < escondeAhoraNoApk;
  }

  /// «Ver todo lo nuevo»: abre la página de novedades dentro de la app (vista de navegador del sistema); si no se
  /// puede, en el navegador. No hace nada si `notas` no es válida.
  Future<void> verNotas() async {
    final Uri? u = _notas;
    if (u == null) return;
    try {
      await _abrirNotas(enlaceMisan(u));
    } catch (_) {}
  }

  /// «Descargar»: abre el .apk directo (o, si no hay, la dirección de siempre) en el navegador del teléfono.
  Future<void> descargar() async {
    final Uri? url = destinoDescarga;
    if (url == null) return;
    bool abierta;
    try {
      // Sin .apk directo, «url» puede ser la página: en el idioma en uso.
      abierta = await _abrir(enlaceMisan(url));
    } catch (_) {
      abierta = false;
    }
    if (_fallo == !abierta && _descargaPedida == abierta) return;
    _fallo = !abierta;
    _descargaPedida = abierta;
    notifyListeners();
  }
}

Future<String?> _leerConRed(Uri direccion) async {
  final http.Response r = await http.get(direccion).timeout(esperaAvisoApk);
  return r.statusCode == 200 ? r.body : null;
}

Future<String?> _leerAhoraNoDelTelefono() async {
  try {
    return (await SharedPreferences.getInstance()).getString(_llaveAhoraNo);
  } catch (_) {
    return null;
  }
}

Future<void> _guardarAhoraNoEnElTelefono(String valor) async {
  try {
    await (await SharedPreferences.getInstance()).setString(_llaveAhoraNo, valor);
  } catch (_) {}
}

/// El aviso de la APK de la app.
final AvisoApk avisoApk = AvisoApk();

/// La tarjeta «Hay una versión nueva de MiSan» arriba de Inicio (teléfono). Sin aviso, no ocupa nada.
class AvisoApkEnInicio extends StatelessWidget {
  const AvisoApkEnInicio({super.key, this.aviso});

  /// Otro aviso (pruebas); por defecto el de la app.
  final AvisoApk? aviso;

  @override
  Widget build(BuildContext context) {
    final AvisoApk a = aviso ?? avisoApk;
    return ListenableBuilder(
      listenable: a,
      builder: (BuildContext context, Widget? _) {
        if (!a.visible) return const SizedBox.shrink();
        final ColoresMiSan k = context.col;
        final TextTheme tt = Theme.of(context).textTheme;
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Tarjeta(
            relleno: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            hijos: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(textoTituloApk, style: tt.titleMedium!.copyWith(color: k.tinta)),
                  ),
                  if (a.hayNovedades) ...<Widget>[
                    const SizedBox(height: 14),
                    _NovedadesApk(aviso: a),
                    const SizedBox(height: 14),
                    Divider(height: 1, thickness: 1, color: k.borde),
                    const SizedBox(height: 12),
                  ] else
                    const SizedBox(height: 4),
                  Text(textoLineaApk, style: tt.bodyMedium!.copyWith(color: k.tintaSuave)),
                  if (a.descargaPedida && !a.fallo) ...<Widget>[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(textoPasosApk, style: tt.bodyMedium!.copyWith(color: k.tinta)),
                    ),
                  ],
                  if (a.fallo) ...<Widget>[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(textoFalloApk, style: tt.bodyMedium!.copyWith(color: k.error)),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      FilledButton(
                        style: estiloRelleno(context),
                        onPressed: a.descargar,
                        child: Text(tr('Descargar')),
                      ),
                      TextButton(
                        style: estiloEnlace(context),
                        onPressed: a.ahoraNo,
                        child: Text(tr('Ahora no')),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// «LO NUEVO» (o «LO ARREGLADO») con la etiqueta de la versión, las viñetas y «Ver todo lo nuevo».
class _NovedadesApk extends StatelessWidget {
  const _NovedadesApk({required this.aviso});

  final AvisoApk aviso;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final TextTheme tt = Theme.of(context).textTheme;
    final bool hayNuevo = aviso.nuevo.isNotEmpty;
    final String rotulo = hayNuevo ? textoRotuloNuevo : textoRotuloArreglado;
    final List<String> lista = (hayNuevo ? aviso.nuevo : aviso.arreglado).take(maxNovedadesVisibles).toList();
    final String version = aviso.versionNueva;
    // El enlace dice lo mismo que el rótulo: con solo arreglos, «Ver todo lo que cambió» (F54).
    final String textoVerLink = hayNuevo ? textoVerTodoApk : textoVerCambiosApk;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Text(
                rotulo.toUpperCase(),
                style: TextStyle(
                  fontFamily: familiaLetra,
                  fontSize: 12,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.0,
                  color: k.tintaSuave,
                ),
              ),
            ),
            if (version.isNotEmpty) ...<Widget>[
              const SizedBox(width: 8),
              Semantics(
                label: tr('Versión {version}', {'version': version}),
                excludeSemantics: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: k.enlace, width: 1.5),
                  ),
                  child: Text(
                    version,
                    style: TextStyle(
                      fontFamily: familiaLetra,
                      fontSize: 12.5,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: k.enlace,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Semantics(
          container: true,
          label: tr('{rotulo} en la versión {version}: {lista} {v1}', {'rotulo': rotulo, 'version': version, 'lista': lista.length, 'v1': lista.length == 1 ? tr('cosa') : tr('cosas')}),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (int i = 0; i < lista.length; i++)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8, right: 12),
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(color: k.enlace, borderRadius: BorderRadius.circular(1.5)),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(tr(lista[i]), style: tt.bodyLarge!.copyWith(color: k.tinta, height: 1.4)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (aviso.notas != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              link: true,
              button: true,
              label: textoVerLink,
              excludeSemantics: true,
              onTap: aviso.verNotas,
              child: TextButton(
                style: estiloEnlace(context).copyWith(
                  padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(EdgeInsets.only(right: 8)),
                ),
                onPressed: aviso.verNotas,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Flexible(child: Text(textoVerLink)),
                    const SizedBox(width: 8),
                    const _FlechaLinea(),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// La flecha de línea de «Ver todo lo nuevo» (→), en el color de enlace.
class _FlechaLinea extends StatelessWidget {
  const _FlechaLinea();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: const Size(18, 18), painter: _PintorFlecha(context.col.enlace)),
    );
  }
}

class _PintorFlecha extends CustomPainter {
  const _PintorFlecha(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final double y = size.height / 2;
    canvas.drawLine(Offset(2, y), Offset(size.width - 2, y), p);
    final Path punta = Path()
      ..moveTo(size.width - 8, y - 6)
      ..lineTo(size.width - 2, y)
      ..lineTo(size.width - 8, y + 6);
    canvas.drawPath(punta, p);
  }

  @override
  bool shouldRepaint(_PintorFlecha viejo) => viejo.color != color;
}
