import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';

/// Bandeja de avisos: Hoy, Esta semana y Antes.
class PantallaNotificaciones extends StatelessWidget {
  const PantallaNotificaciones({super.key});

  static IconoMiSan _icono(TipoAviso tipo) {
    switch (tipo) {
      case TipoAviso.captura:
        return IconoMiSan.comprobante;
      case TipoAviso.confirmado:
        return IconoMiSan.verificado;
      case TipoAviso.recordatorio:
        return IconoMiSan.recordatorio;
      case TipoAviso.cambio:
        return IconoMiSan.cambio;
      case TipoAviso.turno:
        return IconoMiSan.ronda;
      case TipoAviso.invitacion:
        return IconoMiSan.invitacion;
      case TipoAviso.cancelado:
        return IconoMiSan.persona;
    }
  }

  Widget _fila(BuildContext context, Aviso a) {
    final bool leido = estado.leido(a);
    return Fila(
      inicio: CuadritoIcono(_icono(a.tipo)),
      titulo: a.texto,
      subtitulo: a.hora,
      fin: leido
          ? null
          : Semantics(
              label: 'Sin leer',
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: context.col.primario, shape: BoxShape.circle),
              ),
            ),
      alTocar: () {
        estado.marcarLeido(a);
        Navigator.of(context).pushNamed(a.ruta);
      },
    );
  }

  Widget _grupo(BuildContext context, String titulo, List<Aviso> avisos) {
    if (avisos.isEmpty) return const SizedBox.shrink();
    return Grupo(
      titulo: titulo,
      sangria: 72,
      hijos: <Widget>[for (final Aviso a in avisos) _fila(context, a)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificaciones'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/inicio'),
              ),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          final List<Aviso> todos = estado.bandeja;
          if (todos.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'No tienes avisos.',
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodyLarge,
                ),
              ),
            );
          }
          List<Aviso> de(GrupoAviso g) => todos.where((Aviso a) => a.grupo == g).toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TextButton(
                    onPressed: estado.sinLeer == 0 ? null : estado.marcarTodoLeido,
                    child: const Text('Marcar todo como leído'),
                  ),
                ),
              ),
              _grupo(context, 'Hoy', de(GrupoAviso.hoy)),
              _grupo(context, 'Esta semana', de(GrupoAviso.semana)),
              _grupo(context, 'Antes', de(GrupoAviso.antes)),
            ],
          );
        },
      ),
    );
  }
}
