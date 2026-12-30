import 'dart:ui' show FontFeature, PathMetric;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../idioma.dart';
import '../widgets/boton_demo.dart';
import '../paises.dart';
import '../widgets/boton_volver.dart';
import '../widgets/campo_celular.dart';
import '../widgets/cargando.dart';
import '../datos.dart';
import '../tema.dart';
import '../widgets/barra.dart';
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
        _Invitado(nombre: 'Darío S.', tieneMiSan: false), // idiomas: no
      ]);
    }
  }

  List<String> get _iniciales {
    if (_lleno) {
      return <String>[for (final Miembro m in _todos.take(_san.participantes)) m.iniciales];
    }
    return <String>[
      yo.iniciales,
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
    return tr('{nombre} te invita a «{nombre2}» en MiSan: {cuotaTexto}, '
        '{participantes} participantes. Entra aquí: {enlace}', {'nombre': s.organiza.nombre, 'nombre2': s.nombre, 'cuotaTexto': s.cuotaTexto, 'participantes': s.participantes, 'enlace': s.enlace});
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
              opcion(tr('Elegir de mis contactos'), _contactosHoja),
              opcion(tr('Invitar por número'), _numeroHoja),
              opcion(tr('Copiar enlace'), () => _copiar(_san.enlace, tr('Enlace copiado'))),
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
        alInvitar: (String celular) {
          // En la maqueta, un número que termina en cifra par ya tiene MiSan.
          final bool tiene = int.parse(celular.substring(celular.length - 1)).isEven;
          setState(() => _invitados.add(_Invitado(
              nombre: celularBonito(celular),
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
          mensaje: tr('Repartiendo las fechas…'), duracion: const Duration(milliseconds: 1500));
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
              ? tr('Anota el orden de los papelitos')
              : tr('Pon el orden'),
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
        tr('{cantidadSola} de {cantidadSola2} números · {personas} {v1}', {'cantidadSola': cantidadSola(tomados, _san.escala), 'cantidadSola2': cantidadSola(cupo, _san.escala), 'personas': personas, 'v1': personas == 1 ? tr('persona') : tr('personas')});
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
      label: tr('{adentro} de {n} dentro', {'adentro': _adentro, 'n': n}),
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
          Text(tr('{adentro} de {n} dentro', {'adentro': _adentro, 'n': n}), style: t.textTheme.bodyMedium),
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
                      label: tr('Código de invitación {codigo}', {'codigo': _san.codigo.split('').join(' ')}),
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
                    tooltip: tr('Copiar código'),
                    onPressed: () => _copiar(_san.codigo, tr('Código copiado')),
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
        titulo: tr('{nombre} no tiene MiSan todavía', {'nombre': i.nombre}),
        subtitulo: tr('Esperando que entre'),
        pie: Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => _whatsApp(para: i.nombre),
            child: Text(tr('Invitar por WhatsApp')),
          ),
        ),
      );
    }
    final String estadoTexto = i.respuesta == 0
        ? tr('Le llegó la invitación')
        : (i.respuesta == 1 ? tr('Aceptó') : tr('No quiso entrar'));
    return Fila(
      inicio: const CuadritoIcono(IconoMiSan.invitacion),
      titulo: i.nombre,
      subtitulo: estadoTexto,
      pie: i.respuesta == 0
          ? DemoDePantalla(
              id: 'respuesta-${i.nombre}',
              titulo: tr('Simular respuesta de {nombre}', {'nombre': i.nombre}),
              detalle: tr('Alterna entre «Aceptó» y «No quiso entrar».'),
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
        title: Text(tr('Invita a tu gente')),
        leading: BotonVolver('/inicio'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              san.porNumeros
                  ? tr('{nombre} · {dinero} el número · {participantes} fechas · cupo de {cantidadSola} números', {'nombre': san.nombre, 'dinero': san.dinero(san.cuota), 'participantes': san.participantes, 'cantidadSola': cantidadSola(san.cupo, san.escala)})
                  : tr('{nombre} · {cuotaTexto} · {participantes} participantes', {'nombre': san.nombre, 'cuotaTexto': san.cuotaTexto, 'participantes': san.participantes}),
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
              label: Text(tr('Enviar por WhatsApp')),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: OutlinedButton(
              onPressed: _masFormas,
              child: Text(tr('Más formas de invitar')),
            ),
          ),
          Grupo(
            titulo: tr('Dentro'),
            hijos: <Widget>[
              if (san.porNumeros)
                ...<Widget>[
                  Fila(
                    inicio: AvatarPersona(yo),
                    titulo: '${yo.nombre} · ${cantidadTexto(_misNumeros, san.escala)}',
                    marca: tr('Tú'),
                    subtitulo: tr('Organizas · entraste el {fechaCorta}', {'fechaCorta': fechaCorta(hoy)}),
                  ),
                  for (final _Invitado i in _invitados)
                    if (i.respuesta == 1)
                      Fila(
                        titulo: '${i.nombre} · ${cantidadTexto(i.numeros, san.escala)}',
                        subtitulo: tr('Entró el {fechaCorta}', {'fechaCorta': fechaCorta(hoy)}),
                      ),
                ]
              else if (_lleno)
                ...<Widget>[
                  for (int i = 0; i < san.participantes && i < _todos.length; i++)
                    Fila(
                      inicio: AvatarPersona(_todos[i]),
                      titulo: _todos[i].nombre,
                      marca: i == 0 ? tr('Tú') : null,
                      subtitulo: i == 0
                          ? tr('Organizas · entraste el {fechaCorta}', {'fechaCorta': fechaCorta(hoy)})
                          : tr('Entró el {fechaCorta}', {'fechaCorta': fechaCorta(hoy.subtract(Duration(days: i % 5)))}),
                    ),
                ]
              else
                Fila(
                  inicio: AvatarPersona(yo),
                  titulo: yo.nombre,
                  marca: tr('Tú'),
                  subtitulo: _demo
                      ? tr('Organizas · creaste el san el lun 30 nov')
                      : tr('Organizas · entraste el {fechaCorta}', {'fechaCorta': fechaCorta(hoy)}),
                ),
              if (!_lleno && _demo)
                Fila(
                  inicio: AvatarPersona(Gente.massiel),
                  titulo: Gente.massiel.nombre,
                  subtitulo: tr('Entró el mar 1 dic'),
                ),
            ],
          ),
          if (_invitados.isNotEmpty && !_lleno)
            Grupo(
              titulo: tr('Invitados'),
              sangria: 72,
              hijos: <Widget>[for (final _Invitado i in _invitados) _filaInvitado(i)],
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
            child: DemoDePantalla(
              id: 'ver-todos',
              titulo: _lleno ? tr('Volver a como está') : tr('Ver cuando estén todos'),
              detalle: tr('Muestra la lista como quedaría con todas las personas dentro.'),
              alTocar: san.porNumeros
                  ? () => abrirConEspera(context, '/san/contabilidad',
                      mensaje: tr('Armando quién le paga a quién…'),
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
                          ? tr('Se activa cuando se llene el cupo.')
                          : tr('Se activa cuando estén todos.'),
                      textAlign: TextAlign.center,
                      style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                    ),
                  ),
                FilledButton(
                  onPressed: _lleno ? _sortear : null,
                  child: Text(san.orden == OrdenSan.rifaCadaEntrega
                      ? tr('Empezar a rifar')
                      : (san.porNumeros
                          ? tr('Repartir las fechas')
                          : (san.orden == OrdenSan.sorteo ? tr('Sortear ahora') : tr('Poner el orden')))),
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
  const HojaWhatsApp({required this.mensaje, this.para, this.nota = _notaDelEnlace, this.alAbrir, this.alCopiar});

  static const String _notaDelEnlace = 'Puedes mandarlo a un grupo y entra cada uno con el mismo enlace'; // idiomas: clave

  final String mensaje;
  final String? para;

  /// La línea bajo el mensaje (nula: ninguna).
  final String? nota;

  /// Qué hace «Abrir WhatsApp»; sin él, el aviso de la maqueta.
  final VoidCallback? alAbrir;

  /// Con él, sale además «Copiar mensaje».
  final VoidCallback? alCopiar;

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
            Text(para == null ? tr('Enviar por WhatsApp') : tr('Invitar a {para} por WhatsApp', {'para': para}),
                style: t.textTheme.titleLarge),
            const SizedBox(height: 12),
            Text(tr('Este es el mensaje que se va a mandar:'),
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
            if (nota != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(tr(nota!), style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                if (alAbrir != null) {
                  alAbrir!();
                } else {
                  avisar(context, tr('En la app real aquí se abre WhatsApp'));
                }
              },
              child: Text(tr('Abrir WhatsApp')),
            ),
            if (alCopiar != null)
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  alCopiar!();
                },
                child: Text(tr('Copiar mensaje')),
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
              Text(tr('Invitaste a {enviados} {v1}', {'enviados': enviados.length, 'v1': enviados.length == 1 ? tr('persona') : tr('personas')}),
                  style: t.textTheme.titleLarge),
              const SizedBox(height: 12),
              if (con > 0)
                Text(con == 1
                    ? tr('1 ya tiene MiSan: les llegó la invitación a su app.')
                    : tr('{con} ya tienen MiSan: les llegó la invitación a su app.', {'con': con}),
                    style: t.textTheme.bodyLarge),
              if (sin > 0) ...<Widget>[
                const SizedBox(height: 8),
                Text(sin == 1
                    ? tr('1 no tiene MiSan todavía: mándales el enlace.')
                    : tr('{sin} no tienen MiSan todavía: mándales el enlace.', {'sin': sin}),
                    style: t.textTheme.bodyLarge),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  avisar(context, tr('En la app real aquí se abre WhatsApp'));
                },
                child: Text(tr('Mandarles el enlace por WhatsApp')),
              ),
              const SizedBox(height: 4),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Listo'))),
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
            Text(tr('Elegir de mis contactos'), style: t.textTheme.titleLarge),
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
                      marca: _conMiSan.contains(m) ? tr('Ya tiene MiSan') : null,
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
              tr('MiSan no lee tus grupos ni tus chats de WhatsApp; solo los números que tú elijas.'),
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
              child: Text(_elegidos.isEmpty ? tr('Invitar') : tr('Invitar a {elegidos}', {'elegidos': _elegidos.length})),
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
  final ControladorCelular _telefono = ControladorCelular();

  @override
  void dispose() {
    _telefono.dispose();
    super.dispose();
  }

  bool get _malo => _telefono.error;

  bool get _valido => _telefono.e164 != null;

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
            Text(tr('Invitar por número'), style: t.textTheme.titleLarge),
            const SizedBox(height: 12),
            CampoCelular(
              controlador: _telefono,
              decoracion: campoRegistro(context, tr('Celular'), error: _malo),
              alCambiar: (String _) => setState(() {}),
            ),
            if (_malo) ErrorConIcono(_telefono.textoDeError),
            const SizedBox(height: 8),
            Text(
              tr('Cuando esa persona se registre con este número, entra sola al san, aunque no use el enlace.'),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _valido
                  ? () {
                      widget.alInvitar(_telefono.e164!);
                      Navigator.of(context).pop();
                    }
                  : null,
              child: Text(tr('Invitar')),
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
      final int n = _orden.indexOf(yo.nombre) + 1;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(tr('Orden guardado'), style: t.textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(tr('Le mandamos a cada uno su número y su fecha'), style: t.textTheme.bodyLarge),
              const SizedBox(height: 16),
              Text(tr('Así le llega el aviso a cada persona:'),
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
                  tr('{nombre}: te tocó el número {n}. Cobras el {fecha}: te llegan {dinero} (tu turno de {dinero2} menos tu cuota{v1}).', {'nombre': san.nombre, 'n': n, 'fecha': _fecha(n - 1), 'dinero': san.dinero(san.netoDeU(1)), 'dinero2': san.dinero(san.entrega), 'v1': san.gananciaPct > 0 ? tr(' y la comisión de quien organiza') : ''}),
                  style: t.textTheme.bodyMedium,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Listo'))),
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
            Text(tr('Sorteo listo'), style: t.textTheme.titleLarge),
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
                  tooltip: tr('Copiar clave'),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _clave));
                    setState(() => _copiada = true);
                  },
                ),
              ],
            ),
            Text(
              tr('Con esta clave, el sorteo siempre da este mismo orden.'),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => setState(() => _guardado = true),
              child: Text(tr('Guardar orden')),
            ),
          ],
        ),
      ),
    );
  }
}
