import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import '../../idioma.dart';
import '../../real/admin_real.dart' show abrirPanelDeAdministracion;
import '../../real/avisos_reales.dart';
import '../../real/sanes_reales.dart';
import '../../tema.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/grupo.dart';
import '../../widgets/iconos.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import 'pagos_real.dart' show ArgumentosPagarReal;

/// A dónde lleva un aviso al tocarlo.
class DestinoDeAviso {
  const DestinoDeAviso(this.ruta, [this.argumentos]) : abrir = null;

  /// Un aviso que no abre una pantalla de la app sino que hace [abrir] en el mismo toque (el de un reporte abre el
  /// panel completo de administración). Su [ruta] va vacía.
  const DestinoDeAviso.accion(void Function() this.abrir)
      : ruta = '',
        argumentos = null;

  final String ruta;
  final Object? argumentos;

  /// Lo que hace al tocarlo, en vez de abrir [ruta].
  final void Function()? abrir;
}

/// A dónde lleva este aviso, según su tipo; nulo si no lleva a ningún lado. [sanEsMio]: el san del aviso es
/// uno de los míos (si no, no se abre).
DestinoDeAviso? destinoDeAviso(AvisoReal a, {required bool sanEsMio}) {
  final String t = a.tipo;
  // Las divisiones de número (y el pago enviado por una división) abren la división.
  if (a.divisionId != null && (t.startsWith('division_') || t == 'pago_enviado')) {
    return DestinoDeAviso('/division/${a.divisionId}');
  }
  // Un reporte abre el panel completo, igual que «Administración de MiSan» (el servidor ya no deja estos avisos y la
  // lista esconde los viejos: es por si vuelve a salir alguno).
  if (t == 'reporte') return const DestinoDeAviso.accion(abrirPanelDeAdministracion);
  if (t == 'pago_enviado') return const DestinoDeAviso('/validar');
  if (t == 'san_borrado') return null;
  if (!sanEsMio || a.sanId == null) return null;
  // 0.42.0: tras la rifa, mi fecha; si sobran números, tomar más.
  if (t == 'tu_fecha') return DestinoDeAviso('/mi-fecha/${a.sanId}');
  if (t == 'numeros_libres') return DestinoDeAviso('/tomar-mas/${a.sanId}');
  if ((t == 'pago_revisado' || t == 'recordatorio') && a.fechaId != null) {
    return DestinoDeAviso('/pagar', ArgumentosPagarReal(a.sanId!, a.fechaId!));
  }
  // El resto (se_unio, miembro_salio, quitado_del_san, cuota_cambiada, san_cambiado, cambio_numeros, invitacion*, salida_*) y los
  // avisos viejos sin fecha: el san.
  return DestinoDeAviso('/san/${a.sanId}');
}

/// El texto del aviso partido en título y segunda línea: lo anterior a « · » y el resto.
(String, String?) partesDelAviso(String texto) {
  final int i = texto.indexOf(' · ');
  if (i <= 0) return (texto, null);
  return (texto.substring(0, i), texto.substring(i + 3));
}

/// Avisos de la versión conectada (ruta `/avisos`): los que guarda el servidor, Hoy / Esta semana /
/// Antes. Al abrirla se marcan como leídos, pero los puntos de esta visita se quedan.
class PantallaAvisosReal extends StatefulWidget {
  const PantallaAvisosReal({super.key});

  @override
  State<PantallaAvisosReal> createState() => _EstadoAvisosReal();
}

class _EstadoAvisosReal extends State<PantallaAvisosReal> {
  /// Los avisos que estaban sin leer al entrar: llevan punto aunque ya se hayan marcado.
  final Set<String> _sinLeerAlEntrar = <String>{};

  @override
  void initState() {
    super.initState();
    _recordarSinLeer();
    avisosReales.addListener(_repintar);
    // Después del primer cuadro, para no avisar a otras pantallas en pleno armado.
    WidgetsBinding.instance.addPostFrameCallback((_) => _abrir());
  }

  @override
  void dispose() {
    avisosReales.removeListener(_repintar);
    super.dispose();
  }

  void _repintar() {
    if (mounted) setState(() {});
  }

  void _recordarSinLeer() {
    for (final AvisoReal a in avisosReales.lista) {
      if (!a.leida) _sinLeerAlEntrar.add(a.id);
    }
  }

  /// Carga; si salió bien guarda lo que estaba sin leer y enseguida lo marca como leído.
  Future<void> _abrir() async {
    await avisosReales.cargar();
    if (!mounted || avisosReales.error != null) return;
    _recordarSinLeer();
    await avisosReales.marcarLeidos();
  }

  static IconoMiSan _icono(String tipo) {
    if (tipo == 'se_unio' || tipo == 'invitacion' || tipo == 'invitacion_respondida') return IconoMiSan.invitacion;
    if (tipo == 'pago_enviado') return IconoMiSan.comprobante;
    if (tipo == 'pago_revisado') return IconoMiSan.verificado;
    if (tipo == 'tu_fecha') return IconoMiSan.sorteo;
    if (tipo == 'numeros_libres') return IconoMiSan.ronda;
    if (tipo == 'tomo_mas' || tipo == 'cambio_numeros') return IconoMiSan.persona;
    if (tipo == 'san_cambiado') return IconoMiSan.cambio;
    if (tipo.startsWith('salida')) return IconoMiSan.persona;
    if (tipo.startsWith('division') || tipo.startsWith('fecha_cambiada')) return IconoMiSan.cambio;
    return IconoMiSan.recordatorio;
  }

  Widget _fila(BuildContext context, AvisoReal a, DateTime ahora) {
    // Solo se abre el san si es uno de los míos.
    final bool mio = a.sanId != null && sanesReales.estadoDe.containsKey(a.sanId);
    final DestinoDeAviso? destino = destinoDeAviso(a, sanEsMio: mio);
    final (String, String?) partes = partesDelAviso(trServidor(a.texto));
    final String cuando = cuandoTexto(a.creada, ahora);
    final Widget fila = Fila(
      inicio: CuadritoIcono(_icono(a.tipo)),
      titulo: partes.$1,
      subtitulo: partes.$2 == null ? cuando : '${partes.$2} · $cuando',
      fin: a.pendiente
          ? Text(tr('Pendiente'),
              style: Theme.of(context)
                  .textTheme
                  .labelMedium!
                  .copyWith(color: context.col.secundario, fontWeight: FontWeight.w600))
          : _sinLeerAlEntrar.contains(a.id)
          ? Semantics(
              label: tr('Sin leer'),
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: context.col.primario, shape: BoxShape.circle),
              ),
            )
          : null,
      alTocar: destino == null && (a.pendiente || !avisosReales.puedeOcultar)
          ? null
          : () {
              final NavigatorState nav = Navigator.of(context);
              // Lo informativo se quita de la lista sin esperar la respuesta; lo pendiente se queda.
              if (avisosReales.puedeOcultar && !a.pendiente) _ocultar(a.id);
              final void Function()? abrir = destino?.abrir;
              if (abrir != null) {
                // En el mismo toque, sin esperar nada antes: en la web Safari solo abre pestañas así.
                abrir();
              } else if (destino != null) {
                // Al volver se lee otra vez: lo pendiente que ya se hizo no viene.
                nav.pushNamed(destino.ruta, arguments: destino.argumentos).then<void>((Object? _) {
                  if (mounted && a.pendiente) avisosReales.cargar();
                });
              }
            },
    );
    if (!avisosReales.puedeOcultar) return fila;
    return Dismissible(
      key: ValueKey<String>('aviso-${a.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: a.pendiente ? context.col.tarjeta : context.col.errorFondo,
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: 24),
        child: Text(a.pendiente ? tr('Ignorar') : tr('Borrar'),
            style: TextStyle(color: a.pendiente ? context.col.tinta : context.col.error, fontWeight: FontWeight.w600)),
      ),
      onDismissed: (_) {
        _ocultar(a.id);
        avisar(context,
            a.pendiente ? tr('Aviso ignorado. Lo pendiente sigue en Inicio.') : tr('Aviso borrado'));
      },
      // Lo mismo que deslizar, para el lector de pantalla (y quien no puede deslizar).
      child: Semantics(
        customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
          CustomSemanticsAction(label: a.pendiente ? tr('Ignorar') : tr('Borrar')): () {
            _ocultar(a.id);
            avisar(context, a.pendiente ? tr('Aviso ignorado. Lo pendiente sigue en Inicio.') : tr('Aviso borrado'));
          },
        },
        child: fila,
      ),
    );
  }

  /// Oculta el aviso; si falla por la red, vuelve a la lista y sale el aviso de sin conexión.
  Future<void> _ocultar(String id) async {
    final String? error = await avisosReales.ocultar(id);
    if (error != null && mounted) avisar(context, error);
  }

  Future<void> _borrarTodos() async {
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        title: Text(tr('¿Borrar los avisos?')),
        content: avisosReales.lista.any((AvisoReal a) => a.pendiente)
            ? Text(tr('Los que tienen algo pendiente se quedan.'))
            : null,
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Cancelar'))),
          FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('Borrar'))),
        ],
      ),
    );
    if (si != true || !mounted) return;
    final String? error = await avisosReales.ocultarLosNoPendientes();
    if (error != null && mounted) avisar(context, error);
  }

  Widget _grupo(BuildContext context, String titulo, List<AvisoReal> avisos, DateTime ahora) {
    if (avisos.isEmpty) return const SizedBox.shrink();
    return Grupo(
      titulo: titulo,
      sangria: 72,
      hijos: <Widget>[for (final AvisoReal a in avisos) _fila(context, a, ahora)],
    );
  }

  Widget _cuerpo(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final List<AvisoReal> todos = avisosReales.lista;
    if (avisosReales.cargando && todos.isEmpty) {
      return Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando')));
    }
    if (avisosReales.error != null && todos.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: <Widget>[
          ErrorConIcono(avisosReales.error!),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: _abrir, child: Text(tr('Reintentar'))),
          ),
        ],
      );
    }
    if (todos.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: <Widget>[
          Text(tr('No tienes avisos.'), textAlign: TextAlign.center, style: t.textTheme.bodyLarge),
          const SizedBox(height: 8),
          Text(
            tr('Aquí verás cuando alguien se una a tu san, te envíe un pago o te lo confirme.'),
            textAlign: TextAlign.center,
            style: t.textTheme.bodySmall,
          ),
        ],
      );
    }
    final DateTime ahora = DateTime.now();
    final List<AvisoReal> pendientes = <AvisoReal>[for (final AvisoReal a in todos) if (a.pendiente) a];
    final List<AvisoReal> demas = <AvisoReal>[for (final AvisoReal a in todos) if (!a.pendiente) a];
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        if (avisosReales.puedeOcultar)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              tr('Lo pendiente se queda hasta que lo hagas. Lo demás se quita al abrirlo; desliza a la izquierda para borrarlo.'),
              style: t.textTheme.bodySmall!.copyWith(color: context.col.tintaSuave),
            ),
          ),
        if (pendientes.isNotEmpty)
          Grupo(
            titulo: tr('Pendiente ({pendientes})', {'pendientes': pendientes.length}),
            sangria: 72,
            hijos: <Widget>[for (final AvisoReal a in pendientes) _fila(context, a, ahora)],
          ),
        _grupo(context, tr('Avisos'), demas, ahora),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Avisos')),
        leading: BotonVolver('/inicio'),
        actions: <Widget>[
          if (avisosReales.puedeOcultar && avisosReales.lista.any((AvisoReal a) => !a.pendiente))
            TextButton(onPressed: _borrarTodos, child: Text(tr('Borrar los avisos'))),
        ],
      ),
      body: RefreshIndicator(onRefresh: _abrir, child: _cuerpo(context)),
    );
  }
}
