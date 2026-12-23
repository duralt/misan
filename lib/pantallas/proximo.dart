import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../archivos/archivos.dart';
import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/barra.dart';
import '../widgets/boton_demo.dart';
import '../widgets/boton_volver.dart';
import '../widgets/burbuja_mensaje.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/plus.dart';
import '../widgets/por_donde.dart';
import '../widgets/seleccion.dart';

/// «Preparar el próximo san»: pregunta por WhatsApp quién sigue y arma el siguiente con quienes
/// dijeron que sí. Sin argumentos, el San de Contabilidad.
class PantallaProximo extends StatefulWidget {
  const PantallaProximo({super.key, this.san});

  final San? san;

  @override
  State<PantallaProximo> createState() => _EstadoPantallaProximo();
}

class _EstadoPantallaProximo extends State<PantallaProximo> {
  late int _opcion;
  final List<bool> _canales = <bool>[true, false, false, false];

  San get _san => widget.san ?? contabilidad;

  DateTime get _hoy => DateTime(hoy.year, hoy.month, hoy.day);
  DateTime get _ultima => ultimaFechaDe(_san);
  DateTime get _quince => _ultima.subtract(const Duration(days: 15));
  DateTime get _mes => DateTime(_ultima.year, _ultima.month - 1, _ultima.day);

  bool _pasada(DateTime f) => f.isBefore(_hoy);

  @override
  void initState() {
    super.initState();
    _opcion = 0;
  }

  /// Con «Ahora, lo mando yo» no hay fecha; con las automáticas, la de envío.
  DateTime? get _fecha => _opcion == 1 ? _quince : (_opcion == 2 ? _mes : null);

  /// «vie 27 ago 2027»: en esta pantalla las fechas llevan el año.
  String _conAnio(DateTime d) => '${fechaCorta(d)} ${d.year}';

  String _diaMes(DateTime d) => '${d.day} ${fechaCorta(d).split(' ').last} ${d.year}';

  /// Quienes responden: todas las personas menos la organizadora, que sigue con sus números.
  List<Participacion> get _gente => <Participacion>[
        for (final Participacion p in _san.participaciones)
          if (p.miembro != _san.organizadora) p,
      ];

  /// Los números con los que sigue la organizadora.
  int get _suyos {
    for (final Participacion p in _san.participaciones) {
      if (p.miembro == _san.organizadora) return p.numeros;
    }
    return 0;
  }

  String _mensaje() {
    final San san = _san;
    final Participacion p = _gente.first;
    final String nombre = p.miembro.nombre.split(' ').first;
    final String suyos = p.numeros == san.escala
        ? tr('mi 1 número')
        : (san.escala == 2 && p.numeros == 1 ? tr('mi medio número') : tr('mis {cantidadTexto}', {'cantidadTexto': cantidadTexto(p.numeros, san.escala)}));
    final String codigo = (san.clave ?? san.id).split('-').first;
    return tr('Hola, {nombre}. El {nombre2} termina el {diaMes}. '
        '¿Vas a participar en el próximo? Responde aquí: Sí, con {suyos} · '
        'Sí, con otra cantidad · No. misan.do/p/{codigo} — MiSan', {'nombre': nombre, 'nombre2': san.nombre, 'diaMes': _diaMes(_ultima), 'suyos': suyos, 'codigo': codigo});
  }

  /// «Ahora, lo mando yo»: abre WhatsApp con el mensaje y pasa a las respuestas.
  void _enviarPorWhatsApp() {
    abrirEnlace('https://wa.me/?text=${Uri.encodeComponent(_mensaje())}');
    estado.ponerDiasAvisoRenovacion(_san, 0);
    estado.preguntarRenovacion(_san);
  }

  void _copiar() {
    Clipboard.setData(ClipboardData(text: _mensaje()));
    avisar(context, tr('Mensaje copiado'));
  }

  /// Envío automático: MiSan pregunta solo en la fecha, por los canales marcados.
  void _programar() {
    final DateTime f = _fecha!;
    estado.ponerDiasAvisoRenovacion(_san, _opcion == 1 ? 15 : 30);
    estado.preguntarRenovacion(_san, programada: f);
    avisar(context,
        tr('Listo: el {fechaCorta} MiSan les pregunta por {textoCanales}.', {'fechaCorta': fechaCorta(f), 'textoCanales': textoCanales(_canales)}));
  }

  /// WhatsApp y SMS cuestan por mensaje: sin Plus abren la hoja; con «Ahora no» quedan sin marcar.
  void _cambiarCanal(int i, bool valor) {
    if (valor && i >= 2 && !estado.plusEn(_san.id)) {
      requierePlus(context, () => setState(() => _canales[i] = true), sanId: _san.id);
      return;
    }
    setState(() => _canales[i] = valor);
  }

  /// Lo que cada persona llevaría en el próximo: null si no entra.
  int? _numerosEnElProximo(Participacion p) {
    final RespuestaRenovacion r = estado.respuestaDe(_san, p.miembro);
    switch (r.tipo) {
      case TipoRespuesta.si:
        return p.numeros > _san.topeNumeros ? _san.topeNumeros : p.numeros;
      case TipoRespuesta.otraCantidad:
        return r.numeros > _san.topeNumeros ? _san.topeNumeros : r.numeros;
      case TipoRespuesta.no:
      case TipoRespuesta.sinResponder:
        return null;
    }
  }

  void _crearProximo() {
    final San san = _san;
    final List<Participacion> gente = <Participacion>[];
    for (final Participacion p in san.participaciones) {
      // La organizadora entra siempre, con sus números.
      final int? n = p.miembro == san.organizadora
          ? (p.numeros > san.topeNumeros ? san.topeNumeros : p.numeros)
          : _numerosEnElProximo(p);
      if (n != null && n > 0) gente.add(Participacion(p.miembro, n, recibeVia: p.recibeVia));
    }
    final San nuevo = estado.sanDesdePlantilla(
      plantillaDe(san),
      nombre: tr('{nombre} · 2.ª ronda', {'nombre': san.nombre}),
      gente: gente,
    );
    Navigator.of(context).pushNamed('/armar', arguments: nuevo);
  }

  String _estadoDe(Participacion p) {
    final RespuestaRenovacion r = estado.respuestaDe(_san, p.miembro);
    final int tope = _san.topeNumeros;
    switch (r.tipo) {
      case TipoRespuesta.si:
        return tr('Sí · {cantidadTexto}', {'cantidadTexto': cantidadTexto(p.numeros, _san.escala)});
      case TipoRespuesta.otraCantidad:
        return r.numeros > tope
            ? tr('Quiere {cantidadSola}; el tope es {cantidadSola2}', {'cantidadSola': cantidadSola(r.numeros, _san.escala), 'cantidadSola2': cantidadSola(tope, _san.escala)})
            : tr('Quiere {cantidadSola} (antes {cantidadSola2})', {'cantidadSola': cantidadSola(r.numeros, _san.escala), 'cantidadSola2': cantidadSola(p.numeros, _san.escala)});
      case TipoRespuesta.no:
        return tr('No va en el próximo');
      case TipoRespuesta.sinResponder:
        return tr('Sin responder');
    }
  }

  Widget _opciones() {
    Widget opcion(int i, String texto, DateTime? f, IconoMiSan icono, {String? detalle}) {
      final bool pasada = f != null && _pasada(f);
      final Widget o = OpcionSeleccion(
        icono: icono,
        titulo: pasada ? tr('{texto} · ya pasó', {'texto': texto}) : texto,
        detalle: detalle,
        elegida: _opcion == i,
        alTocar: pasada ? () {} : () => setState(() => _opcion = i),
      );
      return pasada ? Opacity(opacity: 0.5, child: o) : o;
    }

    return Grupo(
      titulo: tr('¿Cómo preguntar?'),
      sangria: 72,
      hijos: <Widget>[
        opcion(0, tr('Ahora, lo mando yo'), null, IconoMiSan.invitacion,
            detalle: tr('Lo envías por WhatsApp al grupo o a cada persona.')),
        opcion(1, tr('MiSan lo manda solo 15 días antes · {conAnio}', {'conAnio': _conAnio(_quince)}), _quince, IconoMiSan.programado),
        opcion(2, tr('MiSan lo manda solo un mes antes · {conAnio}', {'conAnio': _conAnio(_mes)}), _mes, IconoMiSan.programado),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final San san = _san;
    return ListenableBuilder(
      listenable: estado,
      builder: (BuildContext context, Widget? _) {
        final bool preguntado = estado.renovacionPreguntada(san);
        final List<Participacion> gente = _gente;
        final (int, int, int, int) cuenta = contarRespuestas(<RespuestaRenovacion>[
          for (final Participacion p in gente) estado.respuestaDe(san, p.miembro),
        ]);
        final int van = cuenta.$1 + cuenta.$2;
        final DateTime? fecha = _fecha;
        return Scaffold(
          appBar: AppBar(
            title: Text(tr('Preparar el próximo san')),
            leading: BotonVolver('/inicio'),
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  tr('{nombre} · termina el {conAnio}', {'nombre': san.nombre, 'conAnio': _conAnio(_ultima)}),
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Text(
                  tr('{contar} · {cantidadSola} números', {'contar': contar(san.participaciones.length, tr('persona'), tr('personas')), 'cantidadSola': cantidadSola(san.numeros, san.escala)}),
                  style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                ),
              ),
              _opciones(),
              Grupo(
                titulo: tr('El mensaje'),
                hijos: <Widget>[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: BurbujaMensaje(texto: _mensaje()),
                  ),
                ],
              ),
              if (!preguntado && fecha != null) ...<Widget>[
                GrupoPorDonde(marcados: _canales, alCambiar: _cambiarCanal),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    tr('La notificación y el correo son gratis. WhatsApp y SMS cuestan por mensaje: van con MiSan Plus.'),
                    style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
              ],
              if (!preguntado)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: FilledButton(
                    onPressed: fecha == null
                        ? _enviarPorWhatsApp
                        : (_canales.contains(true) ? _programar : null),
                    child: Text(fecha == null
                        ? tr('Enviar por WhatsApp')
                        : tr('Programar para el {fechaCorta}', {'fechaCorta': fechaCorta(fecha)})),
                  ),
                ),
              if (!preguntado && fecha == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: TextButton(onPressed: _copiar, child: Text(tr('Copiar mensaje'))),
                ),
              if (preguntado) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      tr('Sí {v1} · Otra cantidad {v2} · No {v3} · Sin responder {v4}', {'v1': cuenta.$1, 'v2': cuenta.$2, 'v3': cuenta.$3, 'v4': cuenta.$4}),
                      style: t.textTheme.titleMedium,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: DemoDePantalla(
                    id: 'simular-respuestas',
                    titulo: tr('Simular respuestas'),
                    detalle: tr('Llena las respuestas de la gente al aviso del próximo san.'),
                    alTocar: () => estado.simularRespuestas(san),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text(
                    _suyos == 1 ? tr('Tú sigues con tu 1 número.') : tr('Tú sigues con tus {suyos} números.', {'suyos': _suyos}),
                    style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
                Grupo(
                  sangria: 60,
                  hijos: <Widget>[
                    for (final Participacion p in gente)
                      Fila(
                        inicio: AvatarPersona(p.miembro),
                        titulo: p.miembro.nombre,
                        subtitulo: _estadoDe(p),
                      ),
                  ],
                ),
              ],
            ],
          ),
          bottomNavigationBar: preguntado && van > 0
              ? BarraInferior(
                  hijos: <Widget>[
                    Expanded(
                      child: FilledButton(
                        onPressed: _crearProximo,
                        child: Text(tr('Crear el próximo san con {v1} personas', {'v1': van + 1})),
                      ),
                    ),
                  ],
                )
              : null,
        );
      },
    );
  }
}
