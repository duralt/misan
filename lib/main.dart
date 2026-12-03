import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import 'datos.dart';
import 'pantallas/avisos.dart';
import 'pantallas/cuenta.dart';
import 'pantallas/nuevo.dart';
import 'pantallas/orden.dart';
import 'pantallas/pagar.dart';
import 'pantallas/principal.dart';
import 'pantallas/recordatorios.dart';
import 'pantallas/san.dart';
import 'pantallas/validar.dart';
import 'tema.dart';

void main() {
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
  runApp(const MisanApp());
}

class MisanApp extends StatelessWidget {
  const MisanApp({super.key});

  static String _normalizar(String? nombre) {
    String ruta = '/';
    if (nombre != null && nombre.isNotEmpty) {
      final Uri? u = Uri.tryParse(nombre);
      ruta = u != null ? u.path : nombre;
    }
    if (ruta.isEmpty) ruta = '/';
    if (!ruta.startsWith('/')) ruta = '/$ruta';
    if (ruta.length > 1 && ruta.endsWith('/')) ruta = ruta.substring(0, ruta.length - 1);
    return ruta;
  }

  static Route<dynamic> _generar(RouteSettings settings) {
    final String ruta = _normalizar(settings.name);
    Widget pantalla;
    String nombre = ruta;
    switch (ruta) {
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
        pantalla = const PantallaRecordatorios();
        break;
      case '/validar':
        pantalla = const PantallaValidar();
        break;
      case '/pagar':
        pantalla = const PantallaPagar();
        break;
      case '/cuenta':
        pantalla = const PantallaCuenta();
        break;
      case '/nuevo':
        pantalla = const PantallaNuevoSan();
        break;
      case '/avisos':
        pantalla = const PantallaAvisos();
        break;
      case '/orden':
        {
          final Object? args = settings.arguments;
          pantalla = args is ArgumentosOrden
              ? PantallaOrden(titulo: args.titulo, nombres: args.nombres)
              : const PantallaOrden();
        }
        break;
      default:
        pantalla = const PantallaPrincipal();
        nombre = '/';
    }
    return MaterialPageRoute<void>(
      settings: RouteSettings(name: nombre),
      builder: (BuildContext context) => pantalla,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MiSan',
      debugShowCheckedModeBanner: false,
      theme: construirTema(),
      themeMode: ThemeMode.light,
      scaffoldMessengerKey: claveAvisos,
      navigatorObservers: <NavigatorObserver>[ObservadorAvisos()],
      onGenerateRoute: _generar,
      onGenerateInitialRoutes: (String inicial) =>
          <Route<dynamic>>[_generar(RouteSettings(name: inicial))],
      onUnknownRoute: (RouteSettings settings) => MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/'),
        builder: (BuildContext context) => const PantallaPrincipal(),
      ),
    );
  }
}
