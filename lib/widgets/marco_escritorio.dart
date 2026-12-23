import 'package:flutter/material.dart';

import '../datos.dart' show sanesDelServidor;
import '../idioma.dart';
import '../main.dart' show ColumnaCentrada, MisanApp, anchoMaximoApp, rutaVisible;
import '../real/sanes_reales.dart';
import '../real/persona_real.dart';
import '../real/sesion_real.dart';
import '../servidor/modo.dart';
import '../tema.dart';
import 'franja_fallo.dart' show claveNavegador;
import 'iconos.dart';
import 'marca.dart';

/// Desde este ancho de VENTANA la app se ve como de computadora (riel a la izquierda). Por debajo, como hoy.
const double anchoEscritorio = 1024;

/// Ancho del riel de la izquierda.
const double anchoRiel = 248;

/// Lo más que se estira el contenido de las pantallas anchas dentro del área de trabajo.
const double anchoMaximoTrabajo = 1120;

/// La única regla del modo de computadora: la decide [MarcoApp] con el ancho de la ventana real.
bool ventanaDeEscritorio(Size ventana) => ventana.width >= anchoEscritorio;

/// Verdadero dentro del marco de computadora (en cualquier pantalla, hoja o diálogo de la app).
bool esEscritorio(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Escritorio>() != null;

class _Escritorio extends InheritedWidget {
  const _Escritorio({required super.child});

  @override
  bool updateShouldNotify(_Escritorio oldWidget) => false;
}

/// La pestaña de la pantalla principal que se ve (Inicio 0, Sanes 1, Pagos 2, Perfil 3). La cambian el riel y la
/// barra de abajo; la pantalla principal la escucha.
final ValueNotifier<int> pestanaPrincipal = ValueNotifier<int>(0);

/// Las rutas de las cuatro pestañas, en su orden.
const List<String> rutasDePestana = <String>['/inicio', '/sanes', '/pagos', '/perfil'];

/// Vuelve a la pantalla principal (sin recargarla) y pone la pestaña [i]. Si no está abierta, la abre.
void irAPestana(int i) {
  final NavigatorState? nav = claveNavegador.currentState;
  if (nav == null) return;
  bool hallada = false;
  nav.popUntil((Route<dynamic> r) {
    if (r is PageRoute<dynamic> && rutasDePestana.contains(r.settings.name)) {
      hallada = true;
      return true;
    }
    return r.isFirst;
  });
  pestanaPrincipal.value = i;
  if (!hallada) nav.pushNamedAndRemoveUntil(rutasDePestana[i], (Route<dynamic> _) => false);
}

/// Qué destino del riel se marca para la ruta visible (-1: ninguno).
int destinoDeRuta(String? ruta, int pestana) {
  if (ruta == null) return -1;
  if (rutasDePestana.contains(ruta)) return pestana;
  if (ruta.startsWith('/san/') || ruta.startsWith('/invitaciones/')) return 1;
  if (ruta.startsWith('/perfil/') || ruta == '/cuenta' || ruta == '/apariencia' || ruta == '/como-te-avisamos') {
    return 3;
  }
  return -1;
}

/// El riel sale con sesión y fuera de las pantallas de marca (entrar, registro, enlaces de invitación).
bool rielVisible(String? ruta) =>
    sesionReal.actual != null && ruta != null && ruta != '/' && !MisanApp.esRutaDeMarca(ruta);

/// Envuelve el navegador de la app. Por debajo de [anchoEscritorio], o en la maqueta, es la [ColumnaCentrada] de
/// siempre. Desde ahí, en la versión conectada: riel a la izquierda y el área de trabajo a la derecha, donde
/// `MediaQuery` dice el ancho del área (no el de la ventana).
///
/// Al cruzar 1024 px (una tableta que se gira) el contenido se MUDA de un marco al otro, no se vuelve a crear: va en
/// un [KeyedSubtree] con una [GlobalKey] propia en las dos ramas, así la banda, la franja, el navegador, las rutas
/// abiertas y lo escrito en los campos siguen siendo los mismos.
class MarcoApp extends StatefulWidget {
  const MarcoApp({super.key, required this.child});

  final Widget child;

  @override
  State<MarcoApp> createState() => _EstadoMarcoApp();
}

class _EstadoMarcoApp extends State<MarcoApp> {
  final GlobalKey _contenido = GlobalKey(debugLabel: 'contenido del marco');

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    final Widget child = KeyedSubtree(key: _contenido, child: widget.child);
    if (!modoReal) return ColumnaCentrada(child: child);
    if (!ventanaDeEscritorio(mq.size)) {
      if (mq.size.width <= anchoMaximoApp) return ColumnaCentrada(child: child);
      // Tableta: «Entrar» ocupa todo el ancho (fondo rojo de borde a borde); lo demás, en la columna de siempre.
      return ValueListenableBuilder<String?>(
        valueListenable: rutaVisible,
        builder: (BuildContext context, String? ruta, Widget? _) =>
            ruta == '/entrar' || ruta == '/entrar/codigo' ? child : ColumnaCentrada(child: child),
      );
    }
    return _Escritorio(
      child: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[rutaVisible, sesionReal]),
        builder: (BuildContext context, Widget? _) {
          final bool riel = rielVisible(rutaVisible.value);
          final double ancho = mq.size.width - (riel ? anchoRiel : 0);
          return ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(width: riel ? anchoRiel : 0, child: riel ? const RielEscritorio() : null),
                Expanded(
                  // Contenedor propio: la barrera de cada ruta (BlockSemantics) tapa lo de debajo dentro del área,
                  // no el riel; sin esto el lector de pantalla no veía el riel.
                  child: Semantics(
                    container: true,
                    explicitChildNodes: true,
                    child: MediaQuery(
                      data: mq.copyWith(size: Size(ancho, mq.size.height)),
                      child: child,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// En computadora, las pantallas que no se rediseñaron van en la columna de 640 de siempre, centrada en el área de
/// trabajo. En teléfono no hace nada.
///
/// Como [MarcoApp], el contenido va en un [KeyedSubtree] con su [GlobalKey]: al cruzar 1024 px se muda, no se
/// vuelve a crear (lo escrito en un campo se queda).
class ColumnaDeTrabajo extends StatefulWidget {
  const ColumnaDeTrabajo({super.key, required this.child});

  final Widget child;

  @override
  State<ColumnaDeTrabajo> createState() => _EstadoColumnaDeTrabajo();
}

class _EstadoColumnaDeTrabajo extends State<ColumnaDeTrabajo> {
  final GlobalKey _contenido = GlobalKey(debugLabel: 'contenido de la columna');

  @override
  Widget build(BuildContext context) {
    final Widget child = KeyedSubtree(key: _contenido, child: widget.child);
    return esEscritorio(context) ? ColumnaCentrada(child: child) : child;
  }
}

/// Una ruta dentro del área de trabajo: ancha (la pantalla se compone para computadora) o en la columna de 640.
class AreaDeRuta extends StatelessWidget {
  const AreaDeRuta({super.key, required this.ancha, required this.child});

  final bool ancha;
  final Widget child;

  @override
  Widget build(BuildContext context) => ancha ? child : ColumnaDeTrabajo(child: child);
}

/// El riel de la izquierda: el logo, los mismos cuatro destinos de la barra de abajo, «Nuevo san», «Unirme con un
/// código» y, abajo, la persona (abre Perfil). Siempre en la marca (Flamboyán), como la portada.
class RielEscritorio extends StatelessWidget {
  const RielEscritorio({super.key});

  static List<({String rotulo, IconData icono, IconData elegido})> get _destinos =>
      <({String rotulo, IconData icono, IconData elegido})>[
    (rotulo: tr('Inicio'), icono: Icons.home_outlined, elegido: Icons.home_rounded),
    (rotulo: tr('Sanes'), icono: Icons.groups_outlined, elegido: Icons.groups_rounded),
    (rotulo: tr('Pagos'), icono: Icons.receipt_long_outlined, elegido: Icons.receipt_long_rounded),
    (rotulo: tr('Perfil'), icono: Icons.person_outline_rounded, elegido: Icons.person_rounded),
  ];

  static void _abrir(String ruta) => claveNavegador.currentState?.pushNamed(ruta);

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = paletaMarca.claro!;
    final Color texto = k.superficie;
    return TemaMarca(
      child: Material(
        color: k.tinta,
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: tr('Principal'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 26, 18, 22),
            child: ListenableBuilder(
              listenable: Listenable.merge(<Listenable>[pestanaPrincipal, rutaVisible, sanesReales]),
              builder: (BuildContext context, Widget? _) {
                final int elegido = destinoDeRuta(rutaVisible.value, pestanaPrincipal.value);
                // En una ventana bajita el riel se desplaza en vez de desbordarse.
                return CustomScrollView(primary: false, slivers: <Widget>[
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Semantics(
                        container: true,
                        button: true,
                        label: tr('MiSan, inicio'),
                        excludeSemantics: true,
                        child: InkWell(
                          onTap: () => irAPestana(0),
                          borderRadius: BorderRadius.circular(12),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 44),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                                MarcaMiSan(tam: 36, navidad: temporadaNavidad),
                                const SizedBox(width: 10),
                                Text('MiSan', style: estiloTitulo(23, color: texto)),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 34),
                    for (int i = 0; i < _destinos.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(height: 4),
                      _Destino(
                        rotulo: _destinos[i].rotulo,
                        icono: i == elegido ? _destinos[i].elegido : _destinos[i].icono,
                        elegido: i == elegido,
                        alTocar: () => irAPestana(i),
                      ),
                    ],
                    const SizedBox(height: 26),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: k.primario,
                        foregroundColor: k.sobrePrimario,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => _abrir('/nuevo'),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: Text(tr('Nuevo san')),
                    ),
                    const SizedBox(height: 6),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        foregroundColor: texto.withValues(alpha: 0.78),
                      ),
                      onPressed: () => _abrir('/unirme'),
                      icon: IconoMS(IconoMiSan.invitacion, tam: 18, color: texto.withValues(alpha: 0.78)),
                      label: Text(tr('Unirme con un código')),
                    ),
                    const Spacer(),
                    _Persona(persona: sanesReales.persona, texto: texto, alTocar: () => irAPestana(3)),
                  ],
                    ),
                  ),
                ]);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Destino extends StatelessWidget {
  const _Destino({required this.rotulo, required this.icono, required this.elegido, required this.alTocar});

  final String rotulo;
  final IconData icono;
  final bool elegido;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = paletaMarca.claro!;
    final Color color = elegido ? k.acento : k.superficie.withValues(alpha: 0.86);
    return Semantics(
      container: true,
      button: true,
      selected: elegido,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Material(
            color: elegido ? k.acento.withValues(alpha: 0.11) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: alTocar,
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(children: <Widget>[
                    Icon(icono, size: 21, color: color),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        rotulo,
                        style: TextStyle(
                            fontFamily: familiaLetra, fontSize: 15, fontWeight: FontWeight.w600, color: color),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          if (elegido)
            Positioned(
              left: -18,
              top: 12,
              bottom: 12,
              child: Container(
                width: 4,
                decoration: BoxDecoration(
                  color: k.acento,
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Abajo del riel: las iniciales, «Elena M.» y cuántos sanes. Abre Perfil.
class _Persona extends StatelessWidget {
  const _Persona({required this.persona, required this.texto, required this.alTocar});

  final PersonaReal? persona;
  final Color texto;
  final VoidCallback alTocar;

  static String nombreCorto(PersonaReal p) {
    final String a = p.apellido.trim();
    return a.isEmpty ? p.nombre.trim() : '${p.nombre.trim()} ${a[0].toUpperCase()}.';
  }

  static String iniciales(PersonaReal p) {
    final String a = p.nombre.trim();
    final String b = p.apellido.trim();
    return '${a.isEmpty ? '' : a[0]}${b.isEmpty ? '' : b[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final PersonaReal? p = persona;
    if (p == null) return const SizedBox.shrink();
    final ColoresMiSan k = paletaMarca.claro!;
    final int n = sanesDelServidor.length;
    final String sanes = n == 0 ? tr('Todavía en ningún san') : (n == 1 ? tr('1 san') : tr('{n} sanes', {'n': n}));
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: texto.withValues(alpha: 0.14)))),
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Semantics(
          container: true,
          button: true,
          child: InkWell(
            onTap: alTocar,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(children: <Widget>[
                  ExcludeSemantics(
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: k.primarioClaro, shape: BoxShape.circle),
                      child: Text(iniciales(p),
                          style: TextStyle(
                              fontFamily: familiaLetra,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: k.sobrePrimarioClaro)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(nombreCorto(p),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontFamily: familiaLetra, fontSize: 14, fontWeight: FontWeight.w600, color: texto)),
                        Text(sanes,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontFamily: familiaLetra, fontSize: 12, color: texto.withValues(alpha: 0.6))),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 20, color: texto.withValues(alpha: 0.6)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
