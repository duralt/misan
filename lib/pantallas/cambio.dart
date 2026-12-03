import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/boton.dart';
import '../widgets/celda.dart';
import '../widgets/chip_estado.dart';
import '../widgets/vidrio.dart';

class PantallaCambio extends StatefulWidget {
  const PantallaCambio({super.key});

  @override
  State<PantallaCambio> createState() => _EstadoPantallaCambio();
}

class _EstadoPantallaCambio extends State<PantallaCambio> {
  bool _aprobado = false;

  Widget _ficha(Miembro m, String detalle) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Paleta.superficie, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: <Widget>[
          Avatar(nombre: m.nombre, tinte: m.tinte),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(m.nombre, style: Estilos.encabezado),
                Text(detalle, style: Estilos.secundario),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _estado(IconData icono, Color color, String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: <Widget>[
          Icon(icono, size: 22, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(texto, style: Estilos.texto)),
        ],
      ),
    );
  }

  Widget _solicitud() {
    return Column(
      key: const ValueKey<String>('solicitud'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text('Solicitud de cambio de turno', style: Estilos.seccion),
        const SizedBox(height: 16),
        _ficha(Datos.franklin, 'turno 9 · 30 ene'),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(color: Paleta.exitoFondo, shape: BoxShape.circle),
              child: const Icon(Icons.swap_vert_rounded, size: 22, color: Paleta.esmeralda),
            ),
          ),
        ),
        _ficha(Datos.yudelka, 'turno 8 · 15 ene'),
        const SizedBox(height: 16),
        _estado(Icons.check_circle_rounded, Paleta.esmeralda, 'Yudelka ya aceptó'),
        _estado(Icons.hourglass_empty_rounded, Paleta.avisoTexto, 'Falta tu aprobación como administradora'),
        const SizedBox(height: 4),
        const Text('Los dos siguen pagando igual; solo cambia la fecha en que reciben',
            style: Estilos.secundario),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(
              child: Boton(
                texto: 'Rechazar',
                primario: false,
                onTap: () => volver(context, '/'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: Boton(
                texto: 'Aprobar cambio',
                onTap: () => setState(() => _aprobado = true),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _exito() {
    return Column(
      key: const ValueKey<String>('exito'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 56,
          height: 56,
          decoration: const BoxDecoration(color: Paleta.exitoFondo, shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, size: 32, color: Paleta.esmeralda),
        ),
        const SizedBox(height: 16),
        const Text('Cambio aprobado', style: Estilos.seccion),
        const SizedBox(height: 4),
        const Text('Avisamos por WhatsApp a los 10 miembros', style: Estilos.texto),
        const SizedBox(height: 12),
        const Text('Franklin Tavárez recibe el 15 ene y Yudelka Batista el 30 ene.',
            style: Estilos.secundario),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: Boton(texto: 'Listo', onTap: () => volver(context, '/san')),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets p = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: Paleta.fondo,
      body: Stack(
        children: <Widget>[
          // Fondo: versión simplificada de la pantalla del san.
          IgnorePointer(
            child: ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, p.top + 8 + 44 + 12, 16, 16),
              children: <Widget>[
                const Text('San de la oficina', style: Estilos.titulo),
                const SizedBox(height: 4),
                const Text('RD\$2,000 quincenal · 10 números · sin ganancia', style: Estilos.secundario),
                const SizedBox(height: 16),
                GrupoCeldas(
                  sangria: 64,
                  celdas: <Widget>[
                    for (final Turno t in Datos.turnos.take(7))
                      Celda(
                        leading: Avatar(nombre: t.miembro.nombre, tinte: t.miembro.tinte),
                        titulo: t.miembro.nombre,
                        subtitulo: 'Turno ${t.numero} · ${t.fecha}',
                        trailing: t.estado == EstadoTurno.entregado
                            ? const ChipEstado('Entregado', tipo: TipoChip.exito)
                            : const ChipEstado('Pendiente'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          // Velo.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => volver(context, '/san'),
              child: const ColoredBox(color: Color(0x33111418)),
            ),
          ),
          // Hoja inferior de cristal.
          Align(
            alignment: Alignment.bottomCenter,
            child: Vidrio(
              radio: const BorderRadius.vertical(top: Radius.circular(28)),
              padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + p.bottom),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0x40111418),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    alignment: Alignment.topCenter,
                    child: _aprobado ? _exito() : _solicitud(),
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
