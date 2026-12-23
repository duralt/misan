import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../datos.dart';
import '../../idioma.dart';
import '../../paises.dart' show urlWhatsApp;
import '../../real/acciones_reales.dart';
import '../../real/mensajes.dart' show fechaDeCobroDe, fechasDeCobroDe;
import '../../real/sanes_reales.dart';
import 'gestion_san_real.dart' show corregirNombreDePersonaReal;
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/abrir_una_vez.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/grupo.dart';
import '../../widgets/registro.dart' show ErrorConIcono;

/// El estado de una invitación, como se le dice a quien organiza.
String estadoDeInvitacion(String estado, {required bool enviada, bool conMarca = false}) {
  switch (estado) {
    case 'activo':
      return tr('Aceptó');
    case 'rechazo':
      return tr('No aceptó');
    default:
      // H10: mientras el servidor no guarde quién recibió el enlace, no se afirma «sin enviar» ni «enviada».
      // 0.34.1: con `enviada_en` del servidor (conMarca) son tres estados.
      if (!conMarca) return tr('Sin aceptar');
      return enviada ? tr('Enviada · falta que acepte') : tr('Por enviar');
  }
}

/// «Invitaciones»: una fila por persona con la app, con su estado y los botones para mandarle su
/// invitación (su mensaje con sus números, lo que paga, cuándo cobra y su enlace personal). «Enviada»
/// solo se sabe en este dispositivo: el servidor no guarda quién ya recibió el enlace.
class PantallaInvitacionesDelSan extends StatefulWidget {
  const PantallaInvitacionesDelSan({super.key, required this.sanId});

  final String sanId;

  @override
  State<PantallaInvitacionesDelSan> createState() => _EstadoInvitacionesDelSan();
}

class _EstadoInvitacionesDelSan extends State<PantallaInvitacionesDelSan> {
  Map<String, PorInvitar>? _porFila;
  String? _error;

  /// «Enviar a todos, uno por uno»: la cola de quienes faltan, en el orden de la lista, y cuántas van.
  bool _guiado = false;
  List<String> _cola = <String>[];
  int _pos = 0;
  int _enviadasAhora = 0;
  bool _terminoGuiado = false;

  /// «Buscar por nombre»: filtra mientras se escribe, sin tildes ni mayúsculas.
  String _buscar = '';

  static String _sinTildes(String t) {
    const String con = 'áàäâéèëêíìïîóòöôúùüûñ';
    const String sin = 'aaaaeeeeiiiioooouuuun';
    final StringBuffer b = StringBuffer();
    for (final int r in t.toLowerCase().runes) {
      final String c = String.fromCharCode(r);
      final int i = con.indexOf(c);
      b.write(i >= 0 ? sin[i] : c);
    }
    return b.toString();
  }

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    setState(() => _error = null);
    try {
      final List<PorInvitar> gente = await porInvitarDelSan(widget.sanId);
      if (mounted) setState(() => _porFila = <String, PorInvitar>{for (final PorInvitar p in gente) p.fila: p});
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    }
  }

  void _enviar(PorInvitar p) => unaVez('invitacion-${p.fila}', () async {
        marcarEnviada(p.fila);
        // Con celular va directo a su chat; sin él, WhatsApp deja elegir el contacto.
        abrirEnlaceUnaVez(urlWhatsApp(p.telefono, texto: p.mensaje));
        if (mounted) setState(() {});
      });

  void _copiar(PorInvitar p) {
    Clipboard.setData(ClipboardData(text: p.mensaje));
    marcarEnviada(p.fila);
    setState(() {});
    avisar(context, tr('Copiamos el mensaje con el enlace.'));
  }

  /// Los números de la persona, lo que paga y cuándo cobra.
  String? _detalle(San san, String fila) {
    for (final Participacion pa in san.participaciones) {
      if (sanesReales.filaDeMiembro(san.id, pa.miembro) != fila) continue;
      if (san.aMedida) {
        // «5 números · RD$5,000 por fecha (10 fechas)».
        return tr('{cantidadTexto} · {dinero} por fecha '
            '({fechasCobro} fechas)', {'cantidadTexto': cantidadTexto(pa.numeros, san.escala), 'dinero': san.dinero(san.cuotaDeUnidades(pa.numeros)), 'fechasCobro': san.fechasCobro.length});
      }
      final String frec = san.calendario == null
          ? san.frecuencia
          : frecuenciaTextoDeFechas(san.calendario!, san.fechasCobro);
      return '${cantidadTexto(pa.numeros, san.escala)} · ${san.dinero(san.cuotaDeUnidades(pa.numeros))} $frec';
    }
    return null;
  }

  DateTime? _fecha(San san, String fila) {
    for (final Participacion pa in san.participaciones) {
      if (sanesReales.filaDeMiembro(san.id, pa.miembro) == fila) return fechaDeCobroDe(san, pa.miembro);
    }
    return null;
  }

  /// «cobra el jueves 17 de diciembre de 2026» o, si cobra en varias fechas (0.33.0), «cobra el 17 dic y el 17 mar».
  String? _cobra(San san, String fila) {
    for (final Participacion pa in san.participaciones) {
      if (sanesReales.filaDeMiembro(san.id, pa.miembro) != fila) continue;
      final List<DateTime> todas = fechasDeCobroDe(san, pa.miembro);
      if (todas.isEmpty) return null;
      return todas.length == 1 ? tr('cobra el {fechaLarga}', {'fechaLarga': fechaLarga(todas.first).toLowerCase()}) : tr('cobra {frasePuestos}', {'frasePuestos': frasePuestos(todas)});
    }
    return null;
  }

  /// Quienes siguen sin enviar y no han aceptado ni rechazado, en el orden de la lista.
  List<String> _sinEnviar(List<({String fila, String nombre, String estado})> gente) => <String>[
        for (final ({String fila, String nombre, String estado}) g in gente)
          if (g.estado != 'activo' && g.estado != 'rechazo' && _porFila?[g.fila] != null && !invitacionesEnviadas.contains(g.fila))
            g.fila,
      ];

  void _empezarGuiado(List<String> cola) => setState(() {
        _guiado = true;
        _terminoGuiado = false;
        _cola = cola;
        _pos = 0;
        _enviadasAhora = 0;
      });

  /// El toque de «Enviar a X por WhatsApp»: abre en ESE toque (Safari lo exige) y pasa a la siguiente.
  void _enviarGuiado(PorInvitar p) {
    marcarEnviada(p.fila);
    abrirEnlaceUnaVez(urlWhatsApp(p.telefono, texto: p.mensaje));
    setState(() {
      _enviadasAhora++;
      _siguiente();
    });
  }

  void _siguiente() {
    if (_pos + 1 >= _cola.length) {
      _terminoGuiado = true;
    } else {
      _pos++;
    }
  }

  Widget _cuerpoGuiado(ThemeData t, San san, List<({String fila, String nombre, String estado})> gente) {
    if (_terminoGuiado || _pos >= _cola.length) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        children: <Widget>[
          Semantics(
            liveRegion: true,
            child: Text(
                _enviadasAhora == 1 ? tr('Listo: enviaste 1 invitación.') : tr('Listo: enviaste {enviadasAhora} invitaciones.', {'enviadasAhora': _enviadasAhora}),
                style: t.textTheme.headlineSmall),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: () => volver(context, '/san/${widget.sanId}'), child: Text(tr('Ir al san'))),
          const SizedBox(height: 8),
          TextButton(onPressed: () => setState(() => _guiado = false), child: Text(tr('Ver la lista'))),
        ],
      );
    }
    final String fila = _cola[_pos];
    final PorInvitar? p = _porFila![fila];
    final ({String fila, String nombre, String estado}) g =
        gente.firstWhere((({String fila, String nombre, String estado}) x) => x.fila == fila);
    final DateTime? f = _fecha(san, fila);
    final String? det = _detalle(san, fila);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
      children: <Widget>[
        Text(tr('{v1} de {cola}', {'v1': _pos + 1, 'cola': _cola.length}), style: t.textTheme.labelLarge!.copyWith(color: context.col.tintaSuave)),
        const SizedBox(height: 8),
        Semantics(header: true, child: Text(g.nombre, style: t.textTheme.headlineSmall)),
        const SizedBox(height: 4),
        Text(
          <String>[if (det != null) det, if (f != null) _cobra(san, fila) ?? ''].join(' · '),
          style: t.textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: p == null ? null : () => _enviarGuiado(p),
          child: Text(tr('Enviar a {nombre} por WhatsApp', {'nombre': g.nombre})),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => setState(_siguiente), child: Text(tr('Saltar'))),
        TextButton(onPressed: () => setState(() => _terminoGuiado = true), child: Text(tr('Terminar'))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final San? san = sanPorId(widget.sanId);
    final List<({String fila, String nombre, String estado})> gente = <({String fila, String nombre, String estado})>[
      for (final ({String fila, String nombre, String estado}) g in sanesReales.genteDe(widget.sanId))
        if (!sanesReales.libro.esSinAppFila(g.fila)) g,
    ];
    if (_guiado && san != null && _porFila != null) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('Invitaciones')), leading: BotonVolver('/san/${widget.sanId}')),
        body: _cuerpoGuiado(t, san, gente),
      );
    }
    final List<String> pendientes = _sinEnviar(gente);
    final bool conMarca = invitacionesConEnviada;
    final List<({String fila, String nombre, String estado})> invitados = <({String fila, String nombre, String estado})>[
      for (final ({String fila, String nombre, String estado}) g in gente)
        if (g.estado == 'activo' || g.estado == 'invitado') g,
    ];
    final int aceptaron = invitados.where((({String fila, String nombre, String estado}) g) => g.estado == 'activo').length;
    final int enviadas = invitados
        .where((({String fila, String nombre, String estado}) g) => g.estado == 'activo' || invitacionesEnviadas.contains(g.fila))
        .length;
    final String q = _sinTildes(_buscar.trim());
    final List<({String fila, String nombre, String estado})> vistas = q.isEmpty
        ? gente
        : <({String fila, String nombre, String estado})>[
            for (final ({String fila, String nombre, String estado}) g in gente)
              if (_sinTildes(g.nombre).contains(q)) g,
          ];
    return Scaffold(
      appBar: AppBar(title: Text(tr('Invitaciones')), leading: BotonVolver('/san/${widget.sanId}')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              tr('Manda a cada persona su enlace. Verá sus números, lo que paga y cuándo cobra antes de aceptar.'),
              style: t.textTheme.bodyMedium!.copyWith(color: context.col.tintaSuave),
            ),
          ),
          if (_error != null) ErrorConIcono(_error!),
          if (_porFila != null && gente.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                decoration: campo(tr('Buscar por nombre')),
                textInputAction: TextInputAction.search,
                onChanged: (String v) => setState(() => _buscar = v),
              ),
            ),
          if (_porFila != null && conMarca && invitados.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Semantics(
                liveRegion: true,
                child: Text(tr('Enviadas {enviadas} de {invitados} · aceptaron {aceptaron}', {'enviadas': enviadas, 'invitados': invitados.length, 'aceptaron': aceptaron}), style: t.textTheme.titleMedium),
              ),
            ),
          if (_porFila != null && pendientes.length >= 2)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: FilledButton(
                onPressed: () => _empezarGuiado(pendientes),
                child: Text(conMarca
                    ? tr('Enviar a los {pendientes} que faltan, uno por uno', {'pendientes': pendientes.length})
                    : tr('Enviar a todos, uno por uno ({pendientes})', {'pendientes': pendientes.length})),
              ),
            ),
          if (_porFila == null && _error == null)
            Padding(padding: const EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando')))),
          if (san != null && _porFila != null)
            Grupo(
              margen: const EdgeInsets.only(top: 16),
              hijos: <Widget>[
                for (final ({String fila, String nombre, String estado}) g in vistas)
                  Builder(builder: (BuildContext context) {
                    final PorInvitar? p = _porFila![g.fila];
                    final DateTime? f = _fecha(san, g.fila);
                    final String estado = estadoDeInvitacion(g.estado,
                        enviada: invitacionesEnviadas.contains(g.fila), conMarca: conMarca);
                    return Fila(
                      titulo: g.nombre,
                      subtitulo: <String>[
                        if (_detalle(san, g.fila) != null) _detalle(san, g.fila)!,
                        if (f != null) tr('C{v1}', {'v1': (_cobra(san, g.fila) ?? '').substring(1)}),
                      ].join('\n'),
                      pie: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(estado, style: t.textTheme.labelLarge),
                          // 0.35.2: quien organiza corrige un nombre mal escrito antes de enviar (solo sin cuenta).
                          if (g.estado == 'invitado')
                            TextButton(
                              onPressed: () async {
                                if (await corregirNombreDePersonaReal(context, g.fila, g.nombre) && mounted) _leer();
                              },
                              child: Text(tr('Corregir el nombre')),
                            ),
                          if (p != null)
                            Wrap(
                              spacing: 8,
                              children: <Widget>[
                                FilledButton.tonal(
                                    onPressed: () => _enviar(p), child: Text(tr('Enviar invitación'))),
                                TextButton(onPressed: () => _copiar(p), child: Text(tr('Copiar su mensaje'))),
                              ],
                            ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          if (san != null && _porFila != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
              // H11: con «Enviar a todos» a la vista, ese es el único botón lleno; «Ir al san» va con borde.
              child: (_porFila != null && pendientes.length >= 2)
                  ? OutlinedButton(
                      onPressed: () => volver(context, '/san/${widget.sanId}'),
                      child: Text(tr('Ir al san')),
                    )
                  : FilledButton(
                      onPressed: () => volver(context, '/san/${widget.sanId}'),
                      child: Text(tr('Ir al san')),
                    ),
            ),
          if (san != null && _porFila != null && gente.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(tr('No hay personas con la app todavía.'), style: t.textTheme.bodyLarge),
            ),
        ],
      ),
    );
  }
}
