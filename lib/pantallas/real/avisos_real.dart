import 'package:flutter/material.dart';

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
  const DestinoDeAviso(this.ruta, [this.argumentos]);

  final String ruta;
  final Object? argumentos;
}

/// A dónde lleva este aviso, según su tipo; nulo si no lleva a ningún lado. [sanEsMio]: el san del aviso es
/// uno de los míos (si no, no se abre).
DestinoDeAviso? destinoDeAviso(AvisoReal a, {required bool sanEsMio}) {
  final String t = a.tipo;
  // Las divisiones de número (y el pago enviado por una división) abren la división.
  if (a.divisionId != null && (t.startsWith('division_') || t == 'pago_enviado')) {
    return DestinoDeAviso('/division/${a.divisionId}');
  }
  if (t == 'reporte') return const DestinoDeAviso('/admin');
  if (t == 'pago_enviado') return const DestinoDeAviso('/validar');
  if (t == 'san_borrado') return null;
  if (!sanEsMio || a.sanId == null) return null;
  if ((t == 'pago_revisado' || t == 'recordatorio') && a.fechaId != null) {
    return DestinoDeAviso('/pagar', ArgumentosPagarReal(a.sanId!, a.fechaId!));
  }
  // El resto (se_unio, miembro_salio, quitado_del_san, cuota_cambiada, invitacion*, salida_*) y los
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
    if (tipo.startsWith('salida')) return IconoMiSan.persona;
    if (tipo.startsWith('division') || tipo.startsWith('fecha_cambiada')) return IconoMiSan.cambio;
    return IconoMiSan.recordatorio;
  }

  Widget _fila(BuildContext context, AvisoReal a, DateTime ahora) {
    // Solo se abre el san si es uno de los míos.
    final bool mio = a.sanId != null && sanesReales.estadoDe.containsKey(a.sanId);
    final DestinoDeAviso? destino = destinoDeAviso(a, sanEsMio: mio);
    final (String, String?) partes = partesDelAviso(a.texto);
    final String cuando = cuandoTexto(a.creada, ahora);
    final Widget fila = Fila(
      inicio: CuadritoIcono(_icono(a.tipo)),
      titulo: partes.$1,
      subtitulo: partes.$2 == null ? cuando : '${partes.$2} · $cuando',
      fin: _sinLeerAlEntrar.contains(a.id)
          ? Semantics(
              label: 'Sin leer',
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: context.col.primario, shape: BoxShape.circle),
              ),
            )
          : null,
      alTocar: destino == null && !avisosReales.puedeOcultar
          ? null
          : () {
              final NavigatorState nav = Navigator.of(context);
              // Se quita de la lista sin esperar la respuesta para abrirlo.
              if (avisosReales.puedeOcultar) _ocultar(a.id);
              if (destino != null) nav.pushNamed(destino.ruta, arguments: destino.argumentos);
            },
    );
    if (!avisosReales.puedeOcultar) return fila;
    return Dismissible(
      key: ValueKey<String>('aviso-${a.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: context.col.errorFondo,
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: 24),
        child: Text('Borrar', style: TextStyle(color: context.col.error, fontWeight: FontWeight.w600)),
      ),
      onDismissed: (_) {
        _ocultar(a.id);
        avisar(context, 'Aviso borrado');
      },
      child: fila,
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
        title: const Text('¿Borrar todos los avisos?'),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => cerrarUnaVez(d, true), child: const Text('Borrar todos')),
        ],
      ),
    );
    if (si != true || !mounted) return;
    final String? error = await avisosReales.ocultarTodos();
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
      return const Center(child: CircularProgressIndicator());
    }
    if (avisosReales.error != null && todos.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: <Widget>[
          ErrorConIcono(avisosReales.error!),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: _abrir, child: const Text('Reintentar')),
          ),
        ],
      );
    }
    if (todos.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: <Widget>[
          Text('No tienes avisos.', textAlign: TextAlign.center, style: t.textTheme.bodyLarge),
          const SizedBox(height: 8),
          Text(
            'Aquí verás cuando alguien se una a tu san, te envíe un pago o te lo confirme.',
            textAlign: TextAlign.center,
            style: t.textTheme.bodySmall,
          ),
        ],
      );
    }
    final DateTime ahora = DateTime.now();
    final List<AvisoReal> hoy = <AvisoReal>[];
    final List<AvisoReal> semana = <AvisoReal>[];
    final List<AvisoReal> antes = <AvisoReal>[];
    for (final AvisoReal a in todos) {
      final int dias = diasEntre(a.creada, ahora);
      (dias <= 0 ? hoy : (dias < 7 ? semana : antes)).add(a);
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: <Widget>[
        if (avisosReales.puedeOcultar)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              'Toca un aviso para abrirlo; al abrirlo se quita de la lista. Desliza a la izquierda para borrarlo.',
              style: t.textTheme.bodySmall!.copyWith(color: context.col.tintaSuave),
            ),
          ),
        _grupo(context, 'Hoy', hoy, ahora),
        _grupo(context, 'Esta semana', semana, ahora),
        _grupo(context, 'Antes', antes, ahora),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Avisos'),
        leading: BotonVolver('/inicio'),
        actions: <Widget>[
          if (avisosReales.puedeOcultar && avisosReales.lista.isNotEmpty)
            TextButton(onPressed: _borrarTodos, child: const Text('Borrar todos')),
        ],
      ),
      body: RefreshIndicator(onRefresh: _abrir, child: _cuerpo(context)),
    );
  }
}
