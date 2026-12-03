import 'package:flutter/material.dart';

import '../tema.dart';
import '../widgets/anillo.dart';
import '../widgets/avatar.dart';
import '../widgets/barra_pestanas.dart';
import '../widgets/celda.dart';
import '../widgets/chip_estado.dart';
import '../widgets/monto.dart';
import '../widgets/vidrio.dart';

class PantallaInicio extends StatelessWidget {
  const PantallaInicio({super.key});

  @override
  Widget build(BuildContext context) {
    final EdgeInsets p = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: Paleta.fondo,
      body: Stack(
        children: <Widget>[
          ListView(
            padding: EdgeInsets.fromLTRB(16, p.top + 12, 16, p.bottom + 12 + 64 + 24),
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Expanded(child: Text('Mis sanes', style: Estilos.titulo)),
                  BotonVidrio(
                    icono: Icons.add_rounded,
                    etiqueta: 'Nuevo san',
                    onTap: () => avisar(context, 'Pronto podrás crear un nuevo san'),
                  ),
                  const SizedBox(width: 12),
                  const Avatar(nombre: 'Yokasta Rodríguez', tinte: 6, tam: 40),
                ],
              ),
              const SizedBox(height: 20),
              const _TarjetaSan(),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Paleta.superficie,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('San familiar', style: Estilos.encabezado),
                    SizedBox(height: 4),
                    Text('RD\$500 semanal · 8 números · te toca el 9 ene', style: Estilos.secundario),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 12),
                child: Text('Actividad', style: Estilos.seccion),
              ),
              GrupoCeldas(
                celdas: <Widget>[
                  const Celda(
                    leading: Avatar(nombre: 'Wanda E.', tinte: 4),
                    titulo: 'Wanda E. pagó la cuota del 15 dic',
                    subtitulo: 'hace 2 h',
                  ),
                  const Celda(
                    leading: IconoCirculo(icono: Icons.chat_bubble_outline_rounded),
                    titulo: 'Recordatorio enviado por WhatsApp a 4 personas',
                    subtitulo: 'hoy 9:00 a. m.',
                  ),
                  const Celda(
                    leading: Avatar(nombre: 'Darío S.', tinte: 1),
                    titulo: 'Darío S. lleva 1 cuota atrasada',
                    subtitulo: '30 nov',
                    trailing: ChipEstado('Atrasado', tipo: TipoChip.peligro),
                  ),
                  Celda(
                    leading: const Avatar(nombre: 'Franklin T.', tinte: 2),
                    titulo: 'Franklin T. pidió cambiar su turno',
                    subtitulo: 'ayer',
                    chevron: true,
                    onTap: () => Navigator.pushNamed(context, '/cambio'),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 12 + p.bottom,
            child: const BarraPestanas(activa: 0),
          ),
        ],
      ),
    );
  }
}

class _TarjetaSan extends StatelessWidget {
  const _TarjetaSan();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.pushNamed(context, '/san'),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const RadialGradient(
            center: Alignment.topRight,
            radius: 1.1,
            colors: <Color>[Color(0xFF2A9A74), Color(0xFF0B6E4F)],
            stops: <double>[0.0, 0.75],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('San de la oficina',
                          style: Estilos.encabezado.copyWith(color: Colors.white)),
                      const SizedBox(height: 12),
                      const MontoRD('2,000', tam: 40, color: Colors.white),
                      const SizedBox(height: 4),
                      const Text(
                        'próxima cuota · 15 dic',
                        style: TextStyle(fontSize: 14, color: Color(0xCCFFFFFF)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const AnilloProgreso(
                  valor: 0.6,
                  tam: 96,
                  grosor: 8,
                  colorPista: Color(0x40FFFFFF),
                  colorBarra: Colors.white,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text('6 de 10',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                      Text('pagaron',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xCCFFFFFF))),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0x2EFFFFFF),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0x59FFFFFF)),
              ),
              child: const Text(
                'Turno 6 · Junior M. recibe RD\$20,000',
                maxLines: 2,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
