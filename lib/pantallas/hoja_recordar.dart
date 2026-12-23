import 'package:flutter/material.dart';

import '../acciones.dart';
import '../datos.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/burbuja_mensaje.dart';
import '../widgets/grupo.dart';

/// Une nombres con comas y «y» al final: «A», «A y B», «A, B y C».
String unirNombres(List<String> nombres) {
  if (nombres.length <= 1) return nombres.join();
  return '${nombres.take(nombres.length - 1).join(', ')} y ${nombres.last}';
}

/// «Recordar a los 3»: una hoja con quiénes deben y el mensaje; nada se envía hasta tocar el botón.
Future<void> mostrarHojaRecordar(BuildContext context, San san) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (BuildContext hoja) => _HojaRecordar(san: san, contextoPadre: context),
  );
}

class _HojaRecordar extends StatelessWidget {
  const _HojaRecordar({required this.san, required this.contextoPadre});

  final San san;
  final BuildContext contextoPadre;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    // Quienes deben: los atrasados primero, después el resto en el orden de la lista.
    final List<CuotaMiembro> deben = estado.cuotasDe(san)
        .where((CuotaMiembro q) =>
            q.estado == EstadoCuota.pendiente ||
            q.estado == EstadoCuota.atrasado ||
            q.estado == EstadoCuota.noLlego)
        .toList();
    final List<CuotaMiembro> ordenados = <CuotaMiembro>[
      ...deben.where((CuotaMiembro q) => q.estado != EstadoCuota.pendiente),
      ...deben.where((CuotaMiembro q) => q.estado == EstadoCuota.pendiente),
    ];
    final List<CuotaMiembro> conWa =
        ordenados.where((CuotaMiembro q) => q.miembro.aceptoWhatsApp).toList();
    final List<Miembro> sin = <Miembro>[
      for (final CuotaMiembro q in ordenados)
        if (!q.miembro.aceptoWhatsApp) q.miembro,
    ];
    final List<CuotaMiembro> atrasados = ordenados
        .where((CuotaMiembro q) =>
            q.estado == EstadoCuota.atrasado && q.miembro.aceptoWhatsApp)
        .toList();
    final CuotaMiembro? ejemplo = atrasados.isNotEmpty
        ? atrasados.first
        : (conWa.isNotEmpty ? conWa.first : null);
    final String quienRecibe = san.turnoProximo.miembro.nombre;

    void enviar() {
      final List<String> nombres = <String>[for (final CuotaMiembro q in conWa) q.miembro.corto];
      Navigator.of(context).pop();
      avisar(contextoPadre, 'Enviamos el recordatorio a ${unirNombres(nombres)}');
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text('Recordar la cuota del ${san.fechaCuota}', style: t.textTheme.titleLarge),
            ),
            const SizedBox(height: 8),
            for (final CuotaMiembro q in ordenados)
              Fila(
                inicio: AvatarPersona(q.miembro, tam: 32),
                titulo: q.miembro.nombre,
                subtitulo: q.miembro.aceptoWhatsApp ? q.detalle : 'Sin WhatsApp',
              ),
            if (ejemplo != null) ...<Widget>[
              const SizedBox(height: 12),
              BurbujaMensaje(
                texto:
                    'Hola, ${ejemplo.miembro.nombre.split(' ').first}. Te recordamos la cuota del ${san.nombre} (${san.dinero(san.cuota)}) del ${san.fechaCuota}. Este turno recibe $quienRecibe. — MiSan',
              ),
              const SizedBox(height: 8),
              Text(
                atrasados.isEmpty
                    ? 'Cada quien recibe su nombre.'
                    : 'Cada quien recibe su nombre. A ${unirNombres(<String>[for (final CuotaMiembro q in atrasados) q.miembro.corto])} también le recordamos la del 30 nov.',
                style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: conWa.isEmpty ? null : enviar,
              child: Text('Enviar a ${conWa.length} por WhatsApp', textAlign: TextAlign.center),
            ),
            if (sin.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () {
                  for (final Miembro m in sin) {
                    invitar(contextoPadre, m);
                  }
                },
                child: Text(
                  'Invitar a ${unirNombres(<String>[for (final Miembro m in sin) m.corto.split(' ').first])} por WhatsApp',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
  }
}
