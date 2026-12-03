import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/anillo.dart';
import '../widgets/avatar.dart';
import '../widgets/boton.dart';
import '../widgets/celda.dart';
import '../widgets/chip_estado.dart';
import '../widgets/monto.dart';
import '../widgets/vidrio.dart';

class PantallaCuotas extends StatefulWidget {
  const PantallaCuotas({super.key});

  @override
  State<PantallaCuotas> createState() => _EstadoPantallaCuotas();
}

class _EstadoPantallaCuotas extends State<PantallaCuotas> {
  // 0 todos, 1 pagaron, 2 pendientes, 3 atrasado
  int _filtro = 0;

  static const List<String> _filtros = <String>['Todos', 'Pagaron 6', 'Pendientes 3', 'Atrasado 1'];

  bool _pasa(CuotaMiembro c) {
    switch (_filtro) {
      case 1:
        return c.estado == EstadoCuota.pago;
      case 2:
        return c.estado == EstadoCuota.pendiente;
      case 3:
        return c.estado == EstadoCuota.atrasado;
      default:
        return true;
    }
  }

  Widget _chipFiltro(int i) {
    final bool sel = i == _filtro;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _filtro = i),
      child: SizedBox(
        height: 44,
        child: Center(
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sel ? Paleta.esmeralda : Paleta.superficie,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              _filtros[i],
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: sel ? Colors.white : Paleta.texto,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _celda(CuotaMiembro c) {
    String sub = '';
    Color colorSub = Paleta.secundario;
    Widget? trailing;
    switch (c.estado) {
      case EstadoCuota.pago:
        sub = 'RD\$2,000';
        trailing = const ChipEstado('Pagó', tipo: TipoChip.exito);
        break;
      case EstadoCuota.pendiente:
        sub = 'Pendiente';
        trailing = _botonRecordar(c);
        break;
      case EstadoCuota.atrasado:
        sub = 'Atrasado · debe también la del 30 nov';
        colorSub = Paleta.peligroTexto;
        trailing = _botonRecordar(c);
        break;
    }
    return Celda(
      leading: Avatar(nombre: c.miembro.nombre, tinte: c.miembro.tinte),
      titulo: c.miembro.nombre,
      subtitulo: sub,
      colorSubtitulo: colorSub,
      trailing: trailing,
    );
  }

  Widget _botonRecordar(CuotaMiembro c) {
    return Boton(
      texto: 'Recordar',
      primario: false,
      compacto: true,
      alto: 44,
      onTap: () => avisar(context, 'Recordatorio enviado a ${c.miembro.corto}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets p = MediaQuery.paddingOf(context);
    final List<CuotaMiembro> visibles = Datos.cuotas.where(_pasa).toList();
    return Scaffold(
      backgroundColor: Paleta.fondo,
      body: Stack(
        children: <Widget>[
          ListView(
            padding: EdgeInsets.fromLTRB(16, p.top + 8 + 44 + 12, 16, p.bottom + 16 + 112 + 24),
            children: <Widget>[
              const Text('Cuota del 15 dic', style: Estilos.titulo),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Paleta.superficie, borderRadius: BorderRadius.circular(20)),
                child: const Row(
                  children: <Widget>[
                    AnilloProgreso(
                      valor: 0.6,
                      tam: 132,
                      grosor: 12,
                      colorPista: Paleta.pista,
                      colorBarra: Paleta.esmeralda,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text('6 de 10', style: Estilos.encabezado),
                          Text('pagaron', style: Estilos.leyenda),
                        ],
                      ),
                    ),
                    SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('Recibido', style: Estilos.secundario),
                          SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: MontoRD('12,000', tam: 32),
                          ),
                          SizedBox(height: 4),
                          Text('de RD\$20,000', style: Estilos.secundario),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (int i = 0; i < _filtros.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(width: 8),
                      _chipFiltro(i),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              GrupoCeldas(celdas: <Widget>[for (final CuotaMiembro c in visibles) _celda(c)]),
            ],
          ),
          Positioned(
            top: p.top + 8,
            left: 16,
            child: BotonVidrio(
              icono: Icons.arrow_back_ios_new_rounded,
              etiqueta: 'Atrás',
              onTap: () => volver(context, '/san'),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16 + p.bottom,
            child: BarraAccion(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Boton(
                    texto: 'Recordar a 4 por WhatsApp',
                    onTap: () => avisar(context, 'Recordatorio enviado por WhatsApp a 4 personas'),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.pushNamed(context, '/recordatorios'),
                    child: const SizedBox(
                      height: 44,
                      child: Center(
                        child: Text(
                          'Configurar recordatorios',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Paleta.esmeralda),
                        ),
                      ),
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
