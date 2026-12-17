import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../servidor/modo.dart';
import '../tema.dart';
import '../widgets/piezas_telefono.dart';
import 'abrir_enlace.dart';
import 'version.dart';

/// Cada cuánto, como mucho, se pregunta si hay una APK más nueva.
const Duration cadaCuantoAvisoApk = Duration(hours: 6);

/// Cuánto se espera la respuesta antes de dejarlo.
const Duration esperaAvisoApk = Duration(seconds: 8);

/// Los mensajes de la tarjeta.
const String textoTituloApk = 'Hay una versión nueva de MiSan';
const String textoLineaApk = 'Se instala encima de la que tienes. No pierdes nada.';
const String textoFalloApk = 'No se pudo abrir la descarga. Inténtalo otra vez.';

/// Avisa, en la APK de Android, de que hay una APK más nueva. Lee el JSON de `MISAN_APK_AVISO`
/// (`{"version":"0.38.0","compilacion":142,"url":"https://…/MiSan.apk","peso_mb":62}`) al arrancar y al volver a primer
/// plano, como mucho cada 6 horas y con `?t=` para saltar cachés. Avisa solo si `compilacion` es MAYOR que la de la app
/// instalada. Todo fallo (sin red, JSON raro, campos que faltan, `url` que no es https) se ignora en silencio.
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

  DateTime? _ultimaConsulta;
  bool _observando = false;
  Uri? _url;
  bool _hayNueva = false;
  bool _oculta = false;
  bool _fallo = false;

  /// La función existe en esta app (hay dirección, no es la web y es Android).
  bool get activo => _direccion.isNotEmpty && !_web && _plataforma == TargetPlatform.android;

  /// La tarjeta está a la vista.
  bool get visible => _hayNueva && !_oculta;

  /// Se intentó abrir la descarga y no se pudo.
  bool get fallo => _fallo;

  /// Adonde lleva «Descargar».
  Uri? get url => _url;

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
  }) {
    _direccion = direccion;
    _web = web;
    _plataforma = plataforma;
    _compilacion = compilacion ?? numeroDeCompilacion;
    _leer = leer ?? (Uri _) async => null;
    _ahora = ahora ?? DateTime.now;
    _abrir = abrir ?? (Uri _) async => false;
    _ultimaConsulta = null;
    _url = null;
    _hayNueva = false;
    _oculta = false;
    _fallo = false;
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

  /// Lee el JSON una vez, si ya pasaron 6 horas desde la última vez.
  Future<void> revisar() async {
    if (!activo) return;
    final DateTime ahora = _ahora();
    final DateTime? ultima = _ultimaConsulta;
    if (ultima != null && ahora.difference(ultima) < cadaCuantoAvisoApk) return;
    _ultimaConsulta = ahora;
    try {
      final Uri? base = Uri.tryParse(_direccion);
      if (base == null || !base.hasScheme) return;
      final Uri pedido = base.replace(queryParameters: <String, String>{
        ...base.queryParameters,
        't': '${ahora.millisecondsSinceEpoch}',
      });
      final String? texto = await _leer(pedido);
      if (texto == null) return;
      final Object? datos = jsonDecode(texto);
      if (datos is! Map) return;
      final Object? version = datos['version'];
      final Object? compilacion = datos['compilacion'];
      final Object? direccionApk = datos['url'];
      if (version is! String || version.trim().isEmpty) return;
      if (compilacion is! int) return;
      if (direccionApk is! String || !direccionApk.startsWith('https://')) return;
      final Uri? url = Uri.tryParse(direccionApk);
      if (url == null || url.host.isEmpty) return;
      final bool nueva = compilacion > _compilacion;
      if (nueva == _hayNueva && url == _url) return;
      _hayNueva = nueva;
      _url = url;
      notifyListeners();
    } catch (_) {
      // Sin red, JSON raro, tiempo agotado: en silencio.
    }
  }

  /// «Ahora no»: la esconde hasta el próximo arranque (solo en memoria).
  void ahoraNo() {
    _oculta = true;
    _fallo = false;
    notifyListeners();
  }

  /// «Descargar»: abre la dirección de la APK en el navegador del teléfono.
  Future<void> descargar() async {
    final Uri? url = _url;
    if (url == null) return;
    bool abierta;
    try {
      abierta = await _abrir(url);
    } catch (_) {
      abierta = false;
    }
    if (_fallo == !abierta) return;
    _fallo = !abierta;
    notifyListeners();
  }
}

Future<String?> _leerConRed(Uri direccion) async {
  final http.Response r = await http.get(direccion).timeout(esperaAvisoApk);
  return r.statusCode == 200 ? r.body : null;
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
                  const SizedBox(height: 4),
                  Text(textoLineaApk, style: tt.bodyMedium!.copyWith(color: k.tintaSuave)),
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
                        child: const Text('Descargar'),
                      ),
                      TextButton(
                        style: estiloEnlace(context),
                        onPressed: a.ahoraNo,
                        child: const Text('Ahora no'),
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
