import 'package:flutter/material.dart';

import '../../idioma.dart';
import '../../paises.dart' show celularBonito;
import '../../real/celular_propio.dart';
import '../../real/mensajes.dart' show urlDeConexionWa;
import '../../real/whatsapp_real.dart';
import '../../widgets/abrir_una_vez.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/grupo.dart';
import '../../widgets/registro.dart' show ErrorConIcono;

/// Cada texto informativo es su propio nodo de lectura: si no, su etiqueta se funde con la del título del grupo
/// y la lectura web lo pinta como un grupo sin etiqueta (0.35.1).
Widget _nodo(Widget texto) => Semantics(container: true, child: texto);

/// El bloque «WhatsApp» de «Avisos a ti» (0.35.0). No sale si el servidor no lo tiene disponible.
class BloqueWhatsApp extends StatefulWidget {
  const BloqueWhatsApp({super.key, required this.control});

  final ControlWa control;

  @override
  State<BloqueWhatsApp> createState() => _EstadoBloqueWhatsApp();
}

class _EstadoBloqueWhatsApp extends State<BloqueWhatsApp> with WidgetsBindingObserver {
  bool _acepto = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Al volver a la app (de WhatsApp, por ejemplo) se pregunta otra vez cómo va.
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed && widget.control.esperando) widget.control.cargar(silencioso: true);
  }

  Future<void> _quitar() async {
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext c) => AlertDialog(
        title: Text(tr('¿Quitar los avisos por WhatsApp?')),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(c, false), child: Text(tr('No'))),
          FilledButton(onPressed: () => cerrarUnaVez(c, true), child: Text(tr('Sí, quitar'))),
        ],
      ),
    );
    if (si == true) await widget.control.quitar();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[widget.control, celularPropio]),
      builder: (BuildContext context, Widget? _) {
        final ControlWa c = widget.control;
        final EstadoWa? e = c.estado;
        if (e == null || !e.disponible) return const SizedBox.shrink();
        final ThemeData t = Theme.of(context);
        final TextStyle suave = t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant);
        const EdgeInsets lados = EdgeInsets.fromLTRB(16, 8, 16, 8);
        final List<Widget> hijos;
        // La muestra de un aviso solo sale mientras se ofrece activarlos («Sí, mándamelos»).
        bool ofrece = false;
        if (e.vinculado) {
          hijos = <Widget>[
            Padding(
              padding: lados,
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _nodo(Text(
                      e.terminaEn == null || e.terminaEn!.isEmpty
                          ? tr('Conectado a tu WhatsApp.')
                          : tr('Conectado al WhatsApp que termina en {terminaEn}.', {'terminaEn': e.terminaEn}),
                      style: t.textTheme.bodyLarge,
                    )),
                  ),
                  TextButton(onPressed: c.ocupado ? null : _quitar, child: Text(tr('Quitar'))),
                ],
              ),
            ),
          ];
        } else if (e.esperando) {
          hijos = <Widget>[
            Padding(
              padding: lados,
              child: _nodo(Text(tr('Falta un paso: en WhatsApp, toca el botón para compartir tu número (o responde SÍ).'),
                  style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600))),
            ),
          ];
        } else if (c.codigo != null) {
          final CodigoWa k = c.codigo!;
          hijos = <Widget>[
            Padding(
              padding: lados,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _nodo(Text(tr('1. Envía el mensaje que se abre en WhatsApp.'), style: t.textTheme.bodyLarge)),
                  const SizedBox(height: 4),
                  _nodo(Text(tr('2. MiSan te pregunta si quieres conectar. Toca el botón para compartir tu número (o responde SÍ).'), style: t.textTheme.bodyLarge)),
                  const SizedBox(height: 8),
                  _nodo(Text(tr('Tu código: {codigo} · vale 30 minutos', {'codigo': k.codigo}), style: suave)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      FilledButton(
                        onPressed: () => abrirEnlaceUnaVez(urlDeConexionWa(k.numero, k.codigo)),
                        child: Text(tr('Abrir WhatsApp')),
                      ),
                      TextButton(
                        onPressed: c.ocupado ? null : c.pedir,
                        child: Text(tr('Pedir otro código')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ];
        } else if (celularPropio.validado && celularPropio.telefono != null) {
          ofrece = true;
          // 0.41.1, F29: el celular ya está validado por WhatsApp; no se le pide validar otra vez ni marcar casilla.
          hijos = <Widget>[
            Padding(
              padding: lados,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _nodo(Text(tr('Tu WhatsApp {celularBonito} ya está validado. ¿Te mandamos los avisos ahí? Puedes quitarlos cuando quieras.', {'celularBonito': celularBonito(celularPropio.telefono!)}),
                      style: t.textTheme.bodyLarge)),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: c.ocupado ? null : c.pedir, child: Text(tr('Sí, mándamelos'))),
                ],
              ),
            ),
          ];
        } else {
          hijos = <Widget>[
            CheckboxListTile(
              value: _acepto,
              onChanged: (bool? v) => setState(() => _acepto = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(tr('Quiero recibir los avisos de mi san por WhatsApp. Puedo quitarlos cuando quiera.')),
            ),
            Padding(
              padding: lados,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (!_acepto) ...<Widget>[
                    _nodo(Text(tr('Marca la casilla para poder conectar.'), style: suave)),
                    const SizedBox(height: 8),
                  ],
                  FilledButton(
                  onPressed: _acepto && !c.ocupado ? c.pedir : null,
                  child: Text(tr('Conectar WhatsApp')),
                  ),
                ],
              ),
            ),
          ];
        }
        final Widget grupo = Grupo(
          titulo: 'WhatsApp',
          hijos: <Widget>[
            ...hijos,
            if (c.error != null && c.error!.isNotEmpty)
              Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: ErrorConIcono(c.error!)),
          ],
        );
        if (!ofrece) return grupo;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[grupo, const _MuestraDeAviso()],
        );
      },
    );
  }
}

/// La línea discreta de quien organiza: «3 de 5 personas reciben avisos por WhatsApp». No sale si no hay nada que decir.
/// F18 (0.41.0): si nadie los recibe, «Nadie recibe avisos por WhatsApp todavía» con «Conectar el mío»; con gente sin
/// la app ([sinApp]), «· 5 van sin la app (los llevas tú)».
class LineaWaDelSan extends StatefulWidget {
  const LineaWaDelSan({super.key, required this.sanId, this.sinApp = 0});

  final String sanId;

  /// Cuántas personas del san van sin la app (las lleva quien organiza).
  final int sinApp;

  @override
  State<LineaWaDelSan> createState() => _EstadoLineaWaDelSan();
}

class _EstadoLineaWaDelSan extends State<LineaWaDelSan> {
  ({int vinculados, int conApp})? _resumen;

  @override
  void initState() {
    super.initState();
    resumenWaDelSan(widget.sanId).then((({int vinculados, int conApp})? r) {
      if (mounted && r != null) setState(() => _resumen = r);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ({int vinculados, int conApp})? r = _resumen;
    if (r == null) return const SizedBox.shrink();
    final ThemeData t = Theme.of(context);
    final Widget texto = Semantics(
      container: true,
      child: Text(
        textoAvisosWaDelSan(r.vinculados, r.conApp, sinApp: widget.sinApp),
        style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
      child: r.vinculados > 0
          ? texto
          : Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: <Widget>[
                texto,
                // Nadie los recibe, tampoco quien organiza: su WhatsApp se conecta en «Avisos a ti».
                TextButton(
                  onPressed: () => Navigator.of(context).pushNamed('/como-te-avisamos'),
                  child: Text(tr('Conectar el mío')),
                ),
              ],
            ),
    );
  }
}

/// Cómo llega un aviso por WhatsApp: una burbuja de ejemplo (datos inventados) y lo que sí se manda. Solo se ve
/// mientras se ofrece activar los avisos. La burbuja no se lee: el lector de pantalla dice solo que es un ejemplo.
class _MuestraDeAviso extends StatelessWidget {
  const _MuestraDeAviso();

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final TextStyle suave = t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(tr('Así te llega un aviso'), style: suave.copyWith(fontWeight: FontWeight.w500)),
          const SizedBox(height: 8),
          Semantics(
            label: tr('Ejemplo de aviso por WhatsApp'),
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(right: 56),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border.all(color: c.outlineVariant),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(4),
                      topRight: Radius.circular(16),
                      bottomLeft: Radius.circular(16),
                      bottomRight: Radius.circular(16),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          tr('MiSan: mañana, viernes 25 dic, toca pagar tu cuota de RD\$1,000 en el san San de la oficina. Si ya pagaste, avísalo en la app.'),
                          style: t.textTheme.bodyMedium!.copyWith(color: c.onSurface),
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text('9:00 a. m.', style: t.textTheme.labelSmall!.copyWith(color: c.onSurfaceVariant)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(tr('Solo avisos de tu san: cuándo pagas y cuándo cobras.'), style: suave),
        ],
      ),
    );
  }
}
