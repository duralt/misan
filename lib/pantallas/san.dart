import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/boton.dart';
import '../widgets/celda.dart';
import '../widgets/chip_estado.dart';
import '../widgets/segmentado.dart';
import '../widgets/vidrio.dart';

class PantallaSan extends StatefulWidget {
  const PantallaSan({super.key});

  @override
  State<PantallaSan> createState() => _EstadoPantallaSan();
}

class _EstadoPantallaSan extends State<PantallaSan> {
  int _indice = 0;

  void _cambiar(int i) {
    if (i == 1) {
      Navigator.pushNamed(context, '/cuotas');
      return;
    }
    setState(() => _indice = i);
  }

  Widget _dato(String etiqueta, String valor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(color: Paleta.superficie, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(etiqueta, style: Estilos.leyenda),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valor, maxLines: 1, style: Estilos.encabezado),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chipTurno(Turno t) {
    switch (t.estado) {
      case EstadoTurno.entregado:
        return const ChipEstado('Entregado', tipo: TipoChip.exito);
      case EstadoTurno.proximo:
        return const ChipEstado('Próximo', tipo: TipoChip.solido);
      case EstadoTurno.pendiente:
        return const ChipEstado('Pendiente', tipo: TipoChip.neutro);
    }
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets p = MediaQuery.paddingOf(context);
    final Widget lista = _indice == 0
        ? GrupoCeldas(
            sangria: 96,
            celdas: <Widget>[
              for (final Turno t in Datos.turnos)
                Celda(
                  resaltada: t.estado == EstadoTurno.proximo,
                  leading: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SizedBox(
                        width: 20,
                        child: Text('${t.numero}',
                            textAlign: TextAlign.center,
                            style: Estilos.secundario.copyWith(fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 8),
                      Avatar(nombre: t.miembro.nombre, tinte: t.miembro.tinte),
                    ],
                  ),
                  titulo: t.miembro.nombre,
                  subtitulo: t.fecha,
                  trailing: _chipTurno(t),
                ),
            ],
          )
        : GrupoCeldas(
            celdas: <Widget>[
              for (final Turno t in Datos.turnos)
                Celda(
                  leading: Avatar(nombre: t.miembro.nombre, tinte: t.miembro.tinte),
                  titulo: t.miembro.nombre,
                  subtitulo: 'Turno ${t.numero} · ${t.fecha}',
                ),
            ],
          );
    return Scaffold(
      backgroundColor: Paleta.fondo,
      body: Stack(
        children: <Widget>[
          ListView(
            padding: EdgeInsets.fromLTRB(16, p.top + 8 + 44 + 12, 16, p.bottom + 16 + 64 + 24),
            children: <Widget>[
              const Text('San de la oficina', style: Estilos.titulo),
              const SizedBox(height: 4),
              const Text('RD\$2,000 quincenal · 10 números · sin ganancia', style: Estilos.secundario),
              const SizedBox(height: 16),
              Segmentado(
                opciones: const <String>['Turnos', 'Cuotas', 'Miembros'],
                indice: _indice,
                onCambio: _cambiar,
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  _dato('Entrega', 'RD\$20,000'),
                  const SizedBox(width: 8),
                  _dato('Acuerdo', '10/10'),
                  const SizedBox(width: 8),
                  _dato('Al día', '9 de 10'),
                ],
              ),
              const SizedBox(height: 16),
              lista,
            ],
          ),
          Positioned(
            top: p.top + 8,
            left: 16,
            child: BotonVidrio(
              icono: Icons.arrow_back_ios_new_rounded,
              etiqueta: 'Atrás',
              onTap: () => volver(context, '/'),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16 + p.bottom,
            child: BarraAccion(
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Boton(
                      texto: 'Intercambiar turno',
                      primario: false,
                      onTap: () => Navigator.pushNamed(context, '/cambio'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Boton(
                      texto: 'Recordar cuota',
                      onTap: () => avisar(context, 'Recordatorio enviado a quienes no han pagado'),
                    ),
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
