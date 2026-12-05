import 'dart:ui' show FontFeature, PathMetric;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/boton_demo.dart';
import '../widgets/boton_volver.dart';
import '../widgets/cargando.dart';
import '../datos.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/formatos.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/avatar.dart';
import '../widgets/registro.dart';
import 'orden.dart';

/// Contactos de muestra de «Elegir de mis contactos»: tres ya tienen MiSan y cinco no.
const List<Miembro> contactosMuestra = <Miembro>[
  Gente.pedro,
  Gente.wanda,
  Gente.junior,
  Gente.yudelka,
  Gente.luis,
  Gente.dario,
  Gente.altagracia,
  Gente.carolina,
];
const Set<Miembro> _conMiSan = <Miembro>{Gente.wanda, Gente.yudelka, Gente.carolina};

/// Las 8 personas de «Así se ve cuando estén todos».
const List<Miembro> _todos = <Miembro>[
  Gente.yokasta,
  Gente.ana,
  Gente.ramon,
  Gente.massiel,
  Gente.pedro,
  Gente.wanda,
  Gente.junior,
  Gente.dario,
];

/// Una persona invitada y cómo va su invitación.
class _Invitado {
  _Invitado({required this.nombre, required this.tieneMiSan, this.numeros = 1});

  final String nombre;
  final bool tieneMiSan;

  /// Solo «por números»: cuántos números toma si acepta.
  final int numeros;

  /// 0 = le llegó la invitación, 1 = aceptó, 2 = no quiso entrar.
  int respuesta = 0;
}

/// Asiento vacío: borde punteado.
class _PintorPunteado extends CustomPainter {
  const _PintorPunteado(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint trazo = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final Path path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(0.75, 0.75, size.width - 1.5, size.height - 1.5),
        const Radius.circular(6),
      ));
    for (final PathMetric m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 3), trazo);
        d += 6;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PintorPunteado viejo) => viejo.color != color;
}

class PantallaInvitar extends StatefulWidget {
  const PantallaInvitar({super.key, this.san});

  /// Si es nulo, un san de muestra: «San del equipo».
  final SanNuevo? san;

  @override
  State<PantallaInvitar> createState() => _EstadoPantallaInvitar();
}

class _EstadoPantallaInvitar extends State<PantallaInvitar> {
  final List<_Invitado> _invitados = <_Invitado>[];
  bool _lleno = false;

  SanNuevo get _san => widget.san ?? sanEquipo;

  int get _aceptaron => _invitados.where((_Invitado i) => i.respuesta == 1).length;

  /// El san de muestra ya tiene a Massiel dentro (entró el mar 1 dic).
  bool get _demo => widget.san == null;

  /// «Por números»: yo llevo 4 (o el tope) y cada invitado que acepta toma 3 (o el tope).
  int get _misNumeros =>
      _san.topeNumeros < 4 * _san.escala ? _san.topeNumeros : 4 * _san.escala;

  int get _numerosMuestra =>
      _san.topeNumeros < 3 * _san.escala ? _san.topeNumeros : 3 * _san.escala;

  int get _numerosTomados => _misNumeros +
      _invitados.where((_Invitado i) => i.respuesta == 1).fold(0, (int a, _Invitado i) => a + i.numeros);

  int get _adentro => _lleno ? _san.participantes : (_demo ? 2 : 1) + _aceptaron;

  @override
  void initState() {
    super.initState();
    if (_demo) {
      // Estado de muestra: 2 de 8 dentro, un invitado que no quiso, uno pendiente y uno sin MiSan.
      _invitados.addAll(<_Invitado>[
        _Invitado(nombre: Gente.pedro.corto, tieneMiSan: true)..respuesta = 2,
        _Invitado(nombre: Gente.wanda.corto, tieneMiSan: true),
        _Invitado(nombre: 'Darío S.', tieneMiSan: false),
      ]);
    }
  }

  List<String> get _iniciales {
    if (_lleno) {
      return <String>[for (final Miembro m in _todos.take(_san.participantes)) m.iniciales];
    }
    return <String>[
      Gente.yokasta.iniciales,
      if (_demo) Gente.massiel.iniciales,
      for (final _Invitado i in _invitados)
        if (i.respuesta == 1) inicialesDe(i.nombre),
    ];
  }

  // ---------- acciones ----------

  void _copiar(String texto, String aviso) {
    Clipboard.setData(ClipboardData(text: texto));
    avisar(context, aviso);
  }

  String _mensaje() {
    final SanNuevo s = _san;
    return '${s.organiza.nombre} te invita a «${s.nombre}» en MiSan: ${s.cuotaTexto}, '
        '${s.participantes} participantes. Entra aquí: ${s.enlace}';
  }

  void _whatsApp({String? para}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => HojaWhatsApp(mensaje: _mensaje(), para: para),
    );
  }

  /// «Más formas de invitar»: contactos, número y enlace, cada uno como antes.
  void _masFormas() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) {
        Widget opcion(String texto, VoidCallback accion) => ListTile(
              title: Text(texto),
              onTap: () {
                Navigator.of(hoja).pop();
                accion();
              },
            );
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              opcion('Elegir de mis contactos', _contactosHoja),
              opcion('Invitar por número', _numeroHoja),
              opcion('Copiar enlace', () => _copiar(_san.enlace, 'Enlace copiado')),
            ],
          ),
        );
      },
    );
  }

  void _contactosHoja() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaContactos(
        alInvitar: (List<Miembro> elegidos) {
          setState(() {
            for (final Miembro m in elegidos) {
              _invitados.add(_Invitado(
                  nombre: m.corto, tieneMiSan: _conMiSan.contains(m), numeros: _numerosMuestra));
            }
          });
        },
      ),
    );
  }

  void _numeroHoja() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaNumero(
        alInvitar: (String digitos) {
          // En la maqueta, un número que termina en cifra par ya tiene MiSan.
          final bool tiene = int.parse(digitos.substring(9)).isEven;
          setState(() => _invitados.add(_Invitado(
              nombre: FormatoTelefono.conGuiones(digitos),
              tieneMiSan: tiene,
              numeros: _numerosMuestra)));
        },
      ),
    );
  }

  Future<void> _sortear() async {
    if (_san.orden == OrdenSan.rifaCadaEntrega) {
      // No hay orden que sortear al empezar: se rifa en cada entrega.
      Navigator.of(context).pushNamed('/san/barrio');
      return;
    }
    if (_san.orden == OrdenSan.sorteo) {
      await cargarCon(context,
          mensaje: 'Repartiendo las fechas…', duracion: const Duration(milliseconds: 1500));
      if (!mounted) return;
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (BuildContext hoja) => _HojaSorteoSan(san: _san),
      );
    } else {
      Navigator.of(context).pushNamed(
        '/orden',
        arguments: ArgumentosOrden(
          titulo: _san.orden == OrdenSan.papelitos
              ? 'Anota el orden de los papelitos'
              : 'Pon el orden',
          nombres: <String>[for (final Miembro m in _todos.take(_san.participantes)) m.nombre],
        ),
      );
    }
  }

  // ---------- piezas ----------

  Widget _asiento(int i, List<String> iniciales, double lado) {
    final bool lleno = i < iniciales.length;
    if (!lleno) {
      return SizedBox(
        width: lado,
        height: lado,
        child: CustomPaint(painter: _PintorPunteado(context.col.contorno)),
      );
    }
    return Container(
      width: lado,
      height: lado,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.col.secundarioClaro,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        iniciales[i],
        softWrap: false,
        style: TextStyle(
          fontFamily: familiaLetra,
          fontSize: lado >= 26 ? 12 : 11,
          fontWeight: FontWeight.w600,
          color: context.col.sobreSecundarioClaro,
        ),
      ),
    );
  }

  /// «63 de 100 números · 15 personas»: una barra de cupo en vez de asientos.
  Widget _barraCupo(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    final int cupo = _san.cupo;
    final int tomados = _numerosTomados.clamp(0, cupo);
    final int personas = 1 + _aceptaron;
    final String texto =
        '${cantidadSola(tomados, _san.escala)} de ${cantidadSola(cupo, _san.escala)} números · $personas ${personas == 1 ? 'persona' : 'personas'}';
    return Semantics(
      label: texto,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: cupo == 0 ? 0 : tomados / cupo,
                minHeight: 8,
                backgroundColor: c.surfaceContainerHigh,
                color: c.secondary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(texto, style: t.textTheme.bodyMedium),
        ],
      ),
    );
  }

  Widget _ronda(ThemeData t) {
    if (_san.porNumeros) return _barraCupo(t);
    final List<String> ini = _iniciales;
    final int n = _san.participantes;
    return Semantics(
      label: '$_adentro de $n dentro',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Una sola fila, con el tamaño que cabe.
          ExcludeSemantics(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints cons) {
                final double lado =
                    ((cons.maxWidth - (n - 1) * 4) / n).clamp(22.0, 28.0).toDouble();
                return Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: <Widget>[for (int i = 0; i < n; i++) _asiento(i, ini, lado)],
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Text('$_adentro de $n dentro', style: t.textTheme.bodyMedium),
        ],
      ),
    );
  }

  Widget _codigo(ThemeData t) {
    final ColorScheme c = t.colorScheme;
    return Grupo(
      hijos: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      label: 'Código de invitación ${_san.codigo.split('').join(' ')}',
                      child: ExcludeSemantics(
                        child: Text(
                          _san.codigo,
                          style: t.textTheme.headlineSmall!.copyWith(
                            fontFamily: familiaLetra,
                            letterSpacing: 1.5,
                            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded),
                    tooltip: 'Copiar código',
                    onPressed: () => _copiar(_san.codigo, 'Código copiado'),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  _san.enlace,
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _filaInvitado(_Invitado i) {
    if (!i.tieneMiSan) {
      return Fila(
        inicio: const CuadritoIcono(IconoMiSan.telefono),
        titulo: '${i.nombre} no tiene MiSan todavía',
        subtitulo: 'Esperando que entre',
        pie: Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => _whatsApp(para: i.nombre),
            child: const Text('Invitar por WhatsApp'),
          ),
        ),
      );
    }
    final String estadoTexto = i.respuesta == 0
        ? 'Le llegó la invitación'
        : (i.respuesta == 1 ? 'Aceptó' : 'No quiso entrar');
    return Fila(
      inicio: const CuadritoIcono(IconoMiSan.invitacion),
      titulo: i.nombre,
      subtitulo: estadoTexto,
      pie: i.respuesta == 0
          ? DemoDePantalla(
              id: 'respuesta-${i.nombre}',
              titulo: 'Simular respuesta de ${i.nombre}',
              detalle: 'Alterna entre «Aceptó» y «No quiso entrar».',
              alTocar: () => setState(() {
                // Maqueta: alterna entre «Aceptó» y «No quiso entrar».
                final int conRespuesta =
                    _invitados.where((_Invitado x) => x.tieneMiSan && x.respuesta != 0).length;
                i.respuesta = conRespuesta.isEven ? 1 : 2;
              }),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final SanNuevo san = _san;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Invita a tu gente'),
        leading: BotonVolver('/inicio'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              san.porNumeros
                  ? '${san.nombre} · ${rd(san.cuota)} el número · ${san.participantes} fechas · cupo de ${cantidadSola(san.cupo, san.escala)} números'
                  : '${san.nombre} · ${san.cuotaTexto} · ${san.participantes} participantes',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: _ronda(t),
          ),
          _codigo(t),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: FilledButton.icon(
              onPressed: _whatsApp,
              icon: IconoMS(IconoMiSan.invitacion, tam: 22, color: context.col.sobrePrimario),
              label: const Text('Enviar por WhatsApp'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: OutlinedButton(
              onPressed: _masFormas,
              child: const Text('Más formas de invitar'),
            ),
          ),
          Grupo(
            titulo: 'Dentro',
            hijos: <Widget>[
              if (san.porNumeros)
                ...<Widget>[
                  Fila(
                    inicio: AvatarPersona(Gente.yokasta),
                    titulo: '${Gente.yokasta.nombre} · ${cantidadTexto(_misNumeros, san.escala)}',
                    marca: 'Tú',
                    subtitulo: 'Organizas · entraste el ${fechaCorta(hoyMaqueta)}',
                  ),
                  for (final _Invitado i in _invitados)
                    if (i.respuesta == 1)
                      Fila(
                        titulo: '${i.nombre} · ${cantidadTexto(i.numeros, san.escala)}',
                        subtitulo: 'Entró el ${fechaCorta(hoyMaqueta)}',
                      ),
                ]
              else if (_lleno)
                ...<Widget>[
                  for (int i = 0; i < san.participantes && i < _todos.length; i++)
                    Fila(
                      inicio: AvatarPersona(_todos[i]),
                      titulo: _todos[i].nombre,
                      marca: i == 0 ? 'Tú' : null,
                      subtitulo: i == 0
                          ? 'Organizas · entraste el ${fechaCorta(hoyMaqueta)}'
                          : 'Entró el ${fechaCorta(hoyMaqueta.subtract(Duration(days: i % 5)))}',
                    ),
                ]
              else
                Fila(
                  inicio: AvatarPersona(Gente.yokasta),
                  titulo: Gente.yokasta.nombre,
                  marca: 'Tú',
                  subtitulo: _demo
                      ? 'Organizas · creaste el san el lun 30 nov'
                      : 'Organizas · entraste el ${fechaCorta(hoyMaqueta)}',
                ),
              if (!_lleno && _demo)
                Fila(
                  inicio: AvatarPersona(Gente.massiel),
                  titulo: Gente.massiel.nombre,
                  subtitulo: 'Entró el mar 1 dic',
                ),
            ],
          ),
          if (_invitados.isNotEmpty && !_lleno)
            Grupo(
              titulo: 'Invitados',
              sangria: 72,
              hijos: <Widget>[for (final _Invitado i in _invitados) _filaInvitado(i)],
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
            child: DemoDePantalla(
              id: 'ver-todos',
              titulo: _lleno ? 'Volver a como está' : 'Ver cuando estén todos',
              detalle: 'Muestra la lista como quedaría con todas las personas dentro.',
              alTocar: san.porNumeros
                  ? () => abrirConEspera(context, '/san/contabilidad',
                      mensaje: 'Armando quién le paga a quién…',
                      duracion: const Duration(milliseconds: 900),
                      soloLaPrimeraVez: true)
                  : () => setState(() => _lleno = !_lleno),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BarraInferior(
        hijos: <Widget>[
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (!_lleno)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      san.porNumeros
                          ? 'Se activa cuando se llene el cupo.'
                          : 'Se activa cuando estén todos.',
                      textAlign: TextAlign.center,
                      style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                    ),
                  ),
                FilledButton(
                  onPressed: _lleno ? _sortear : null,
                  child: Text(san.orden == OrdenSan.rifaCadaEntrega
                      ? 'Empezar a rifar'
                      : (san.porNumeros
                          ? 'Repartir las fechas'
                          : (san.orden == OrdenSan.sorteo ? 'Sortear ahora' : 'Poner el orden'))),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- hojas ----------

class HojaWhatsApp extends StatelessWidget {
  const HojaWhatsApp({required this.mensaje, this.para});

  final String mensaje;
  final String? para;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(para == null ? 'Enviar por WhatsApp' : 'Invitar a $para por WhatsApp',
                style: t.textTheme.titleLarge),
            const SizedBox(height: 12),
            Text('Este es el mensaje que se va a mandar:',
                style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surfaceContainerLowest,
                border: Border.all(color: c.outlineVariant),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(mensaje, style: t.textTheme.bodyMedium),
            ),
            const SizedBox(height: 12),
            Text(
              'Puedes mandarlo a un grupo y entra cada uno con el mismo enlace',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                avisar(context, 'En la app real aquí se abre WhatsApp');
              },
              child: const Text('Abrir WhatsApp'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HojaContactos extends StatefulWidget {
  const _HojaContactos({required this.alInvitar});

  final ValueChanged<List<Miembro>> alInvitar;

  @override
  State<_HojaContactos> createState() => _EstadoHojaContactos();
}

class _EstadoHojaContactos extends State<_HojaContactos> {
  final Set<Miembro> _elegidos = <Miembro>{};
  List<Miembro>? _enviados;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final List<Miembro>? enviados = _enviados;
    if (enviados != null) {
      final int con = enviados.where(_conMiSan.contains).length;
      final int sin = enviados.length - con;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('Invitaste a ${enviados.length} ${enviados.length == 1 ? 'persona' : 'personas'}',
                  style: t.textTheme.titleLarge),
              const SizedBox(height: 12),
              if (con > 0)
                Text('$con ya ${con == 1 ? 'tiene' : 'tienen'} MiSan: les llegó la invitación a su app.',
                    style: t.textTheme.bodyLarge),
              if (sin > 0) ...<Widget>[
                const SizedBox(height: 8),
                Text('$sin no ${sin == 1 ? 'tiene' : 'tienen'} MiSan todavía: mándales el enlace.',
                    style: t.textTheme.bodyLarge),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  avisar(context, 'En la app real aquí se abre WhatsApp');
                },
                child: const Text('Mandarles el enlace por WhatsApp'),
              ),
              const SizedBox(height: 4),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Listo')),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('Elegir de mis contactos', style: t.textTheme.titleLarge),
            const SizedBox(height: 12),
            Grupo(
              margen: EdgeInsets.zero,
              borde: true,
              hijos: <Widget>[
                for (final Miembro m in contactosMuestra)
                  MergeSemantics(
                    child: Fila(
                      inicio: AvatarPersona(m),
                      titulo: m.corto,
                      marca: _conMiSan.contains(m) ? 'Ya tiene MiSan' : null,
                      fin: Checkbox(
                        value: _elegidos.contains(m),
                        onChanged: (bool? v) => setState(() {
                          if (v == true) {
                            _elegidos.add(m);
                          } else {
                            _elegidos.remove(m);
                          }
                        }),
                      ),
                      alTocar: () => setState(() {
                        if (!_elegidos.add(m)) _elegidos.remove(m);
                      }),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'MiSan no lee tus grupos ni tus chats de WhatsApp; solo los números que tú elijas.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _elegidos.isEmpty
                  ? null
                  : () {
                      final List<Miembro> lista =
                          contactosMuestra.where(_elegidos.contains).toList();
                      widget.alInvitar(lista);
                      setState(() => _enviados = lista);
                    },
              child: Text(_elegidos.isEmpty ? 'Invitar' : 'Invitar a ${_elegidos.length}'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HojaNumero extends StatefulWidget {
  const _HojaNumero({required this.alInvitar});

  final ValueChanged<String> alInvitar;

  @override
  State<_HojaNumero> createState() => _EstadoHojaNumero();
}

class _EstadoHojaNumero extends State<_HojaNumero> {
  final TextEditingController _telefono = TextEditingController();

  @override
  void dispose() {
    _telefono.dispose();
    super.dispose();
  }

  String get _digitos => _telefono.text.replaceAll(RegExp(r'[^0-9]'), '');

  bool get _prefijoMalo =>
      _digitos.length >= 3 &&
      !const <String>['809', '829', '849'].contains(_digitos.substring(0, 3));

  bool get _valido => _digitos.length == 10 && !_prefijoMalo;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('Invitar por número', style: t.textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _telefono,
              keyboardType: TextInputType.phone,
              inputFormatters: <TextInputFormatter>[FormatoTelefono()],
              decoration: campoRegistro(context, 'Celular', error: _prefijoMalo, ayuda: '809-555-0123'),
              onChanged: (String _) => setState(() {}),
            ),
            if (_prefijoMalo) const ErrorConIcono('Usa un número dominicano (809, 829 u 849).'),
            const SizedBox(height: 8),
            Text(
              'Cuando esa persona se registre con este número, entra sola al san, aunque no use el enlace.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _valido
                  ? () {
                      widget.alInvitar(_digitos);
                      Navigator.of(context).pop();
                    }
                  : null,
              child: const Text('Invitar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HojaSorteoSan extends StatefulWidget {
  const _HojaSorteoSan({required this.san});

  final SanNuevo san;

  @override
  State<_HojaSorteoSan> createState() => _EstadoHojaSorteoSan();
}

class _EstadoHojaSorteoSan extends State<_HojaSorteoSan> {
  late final String _clave;
  late final List<String> _orden;
  late final List<DateTime> _fechas;
  bool _guardado = false;
  bool _copiada = false;

  @override
  void initState() {
    super.initState();
    _clave = generarClave();
    _orden = ordenPorSorteo(
      <String>[for (final Miembro m in _todos.take(widget.san.participantes)) m.nombre],
      _clave,
    );
    _fechas = widget.san.fechas;
  }

  String _fecha(int i) => '${fechaCorta(_fechas[i])} ${_fechas[i].year}';

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final SanNuevo san = widget.san;
    if (_guardado) {
      final int n = _orden.indexOf(Gente.yokasta.nombre) + 1;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('Orden guardado', style: t.textTheme.titleLarge),
              const SizedBox(height: 12),
              Text('Le mandamos a cada uno su número y su fecha', style: t.textTheme.bodyLarge),
              const SizedBox(height: 16),
              Text('Así le llega el aviso a cada persona:',
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.surfaceContainerLowest,
                  border: Border.all(color: c.outlineVariant),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${san.nombre}: te tocó el número $n. Cobras el ${_fecha(n - 1)}: te llegan ${rd(san.netoDeU(1))} (tu turno de ${rd(san.entrega)} menos tu cuota${san.gananciaPct > 0 ? ' y la ganancia de quien organiza' : ''}).',
                  style: t.textTheme.bodyMedium,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Listo')),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('Sorteo listo', style: t.textTheme.titleLarge),
            const SizedBox(height: 12),
            Grupo(
              margen: EdgeInsets.zero,
              borde: true,
              hijos: <Widget>[
                for (int i = 0; i < _orden.length; i++)
                  Fila(
                    inicio: SizedBox(
                      width: 24,
                      child: Text(
                        '${i + 1}',
                        textAlign: TextAlign.right,
                        style: t.textTheme.bodyMedium!.copyWith(
                          fontWeight: FontWeight.w600,
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ),
                    titulo: _orden[i],
                    subtitulo: _fecha(i),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(child: Text(_clave, style: t.textTheme.titleLarge!.copyWith(fontFamily: familiaLetra))),
                IconButton(
                  icon: Icon(_copiada ? Icons.check_rounded : Icons.copy_rounded),
                  tooltip: 'Copiar clave',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _clave));
                    setState(() => _copiada = true);
                  },
                ),
              ],
            ),
            Text(
              'Con esta clave, el sorteo siempre da este mismo orden.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => setState(() => _guardado = true),
              child: const Text('Guardar orden'),
            ),
          ],
        ),
      ),
    );
  }
}
