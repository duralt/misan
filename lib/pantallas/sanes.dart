import 'package:flutter/material.dart';

import '../ayudas.dart';
import '../datos.dart';
import '../idioma.dart';
import '../sin_terminar.dart';
import '../widgets/ayuda.dart';
import '../widgets/banda.dart';
import '../tema.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/resumen_san.dart';
import '../widgets/ronda.dart';

/// «Seguir» un san sin terminar: abre /armar o /nuevo donde iba.
void seguirSinTerminar(BuildContext context, SinTerminar s) {
  final San? san = s.enArmar ? s.san : null;
  if (san != null) {
    Navigator.of(context).pushNamed('/armar', arguments: san);
  } else {
    Navigator.of(context).pushNamed('/nuevo', arguments: s.id);
  }
}

/// «Borrar» un san sin terminar, con «Deshacer».
void borrarSinTerminar(BuildContext context, SinTerminar s) {
  final SinTerminar? q = sinTerminar.borrar(s.id);
  if (q == null) return;
  avisar(context, tr('Borré “{titulo}”', {'titulo': q.titulo}), accion: tr('Deshacer'), alTocar: () => sinTerminar.devolver(q));
}

class PantallaSanes extends StatefulWidget {
  const PantallaSanes({super.key});

  @override
  State<PantallaSanes> createState() => _EstadoPantallaSanes();
}

class _EstadoPantallaSanes extends State<PantallaSanes> {
  @override
  void initState() {
    super.initState();
    sinTerminar.revisar();
  }

  /// «Nuevo san» y «Unirme con un código»: iguales, lado a lado; con letra muy grande no caben
  /// y van uno encima del otro, del mismo ancho.
  Widget _dosBotones(BuildContext context) {
    final Widget nuevo = OutlinedButton.icon(
      onPressed: () => Navigator.of(context).pushNamed('/nuevo'),
      icon: const Icon(Icons.add_rounded),
      label: Text(tr('Nuevo san')),
    );
    final Widget unirme = OutlinedButton.icon(
      onPressed: () => Navigator.of(context).pushNamed('/unirme'),
      icon: IconoMS(IconoMiSan.invitacion, tam: 22, color: context.col.secundario),
      label: Text(tr('Unirme con un código')),
    );
    final Widget calculadora = OutlinedButton.icon(
      onPressed: () => Navigator.of(context).pushNamed('/calculadora'),
      icon: const Icon(Icons.calculate_outlined),
      label: Text(tr('Calculadora')),
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[nuevo, const SizedBox(height: 8), unirme, const SizedBox(height: 8), calculadora],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(child: nuevo),
              const SizedBox(width: 8),
              Expanded(child: unirme),
            ],
          ),
        ),
        const SizedBox(height: 8),
        calculadora,
      ],
    );
  }

  /// Los sanes donde pediste tu puesto y todavía no te aceptan.
  Widget _pendientes(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final List<SanNuevo> lista = <SanNuevo>[
      for (final String c in estado.pedidosPendientes)
        if (sanDeInvitacion(c) != null) sanDeInvitacion(c)!,
    ];
    if (lista.isEmpty) return const SizedBox.shrink();
    return Grupo(
      hijos: <Widget>[
        for (final SanNuevo s in lista)
          Fila(
            titulo: s.nombre,
            tituloFuerte: true,
            subtitulo: tr('Pendiente de que te acepten'),
            fin: Text(
              tr('Pediste {cantidadTexto}', {'cantidadTexto': cantidadTexto(estado.pedidoPropio(s.codigo)!.unidades, s.escala)}),
              style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
            flecha: true,
            alTocar: () => Navigator.of(context).pushNamed('/u/${s.codigo.replaceAll('-', '')}'),
          ),
      ],
    );
  }

  Widget _sinTerminar(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final List<SinTerminar> lista = sinTerminar.lista;
    if (lista.isEmpty) return const SizedBox.shrink();
    final DateTime hoy = sinTerminar.hoy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Grupo(
          titulo: tr('Sin terminar'),
          accion: const BotonAyuda(Ayudas.sanSinTerminar),
          hijos: <Widget>[
            for (final SinTerminar s in lista) ...<Widget>[
              Fila(
                titulo: s.titulo,
                tituloFuerte: true,
                subtitulo: s.lineaFalta,
              ),
              SeparadorGrupo(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(
                    s.lineaTocado(hoy),
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
              SeparadorGrupo(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Wrap(
                    spacing: 8,
                    children: <Widget>[
                      FilledButton.tonal(
                        onPressed: () => seguirSinTerminar(context, s),
                        child: Text(tr('Seguir')),
                      ),
                      TextButton(
                        onPressed: () => borrarSinTerminar(context, s),
                        child: Text(tr('Borrar')),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _grupoSan(BuildContext context, San san) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String ruta = rutaDeSan(san);
    return Grupo(
      hijos: <Widget>[
        Fila(
          titulo: san.nombre,
          tituloFuerte: true,
          fin: Text(
            puedeOrganizar(san) ? tr('Administras') : tr('Participas'),
            style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
          ),
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed(ruta),
        ),
        SeparadorGrupo(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Ronda(san: san),
                const SizedBox(height: 12),
                Text(san.proximoTexto, style: t.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: <Widget>[
          BandaPestana(titulo: tr('Sanes'), subtitulo: resumenSanes),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge(<Listenable>[sinTerminar, estado]),
              builder: (BuildContext context, Widget? _) => ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: <Widget>[
                for (final San s in sanesTodos)
                  if (s.modalidad == ModalidadSan.porNumeros)
                    ResumenSanNumeros(san: s)
                  else if (s.seRifa)
                    ResumenSanBarrio(san: s)
                  else
                    _grupoSan(context, s),
                _pendientes(context),
                _sinTerminar(context),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: _dosBotones(context),
                ),
              ],
            ),
            ),
          ),
        ],
      ),
    );
  }
}
