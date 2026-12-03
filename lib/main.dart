import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pantallas/cambio.dart';
import 'pantallas/cuotas.dart';
import 'pantallas/inicio.dart';
import 'pantallas/recordatorios.dart';
import 'pantallas/san.dart';
import 'tema.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
      case '/san':
        pantalla = const PantallaSan();
        break;
      case '/cuotas':
        pantalla = const PantallaCuotas();
        break;
      case '/cambio':
        pantalla = const PantallaCambio();
        break;
      case '/recordatorios':
        pantalla = const PantallaRecordatorios();
        break;
      default:
        pantalla = const PantallaInicio();
        nombre = '/';
    }
    final RouteSettings s = RouteSettings(name: nombre);
    if (ruta == '/cambio') {
      return PageRouteBuilder<void>(
        settings: s,
        opaque: true,
        transitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (BuildContext context, Animation<double> animation, Animation<double> secondary) =>
            pantalla,
        transitionsBuilder: (BuildContext context, Animation<double> animation,
                Animation<double> secondary, Widget child) =>
            FadeTransition(opacity: animation, child: child),
      );
    }
    return MaterialPageRoute<void>(settings: s, builder: (BuildContext context) => pantalla);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MiSan',
      debugShowCheckedModeBanner: false,
      theme: construirTema(),
      themeMode: ThemeMode.light,
      onGenerateRoute: _generar,
      onUnknownRoute: (RouteSettings settings) => MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/'),
        builder: (BuildContext context) => const PantallaInicio(),
      ),
    );
  }
}
