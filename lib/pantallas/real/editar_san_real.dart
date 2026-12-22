import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../real/sanes_reales.dart';
import '../nuevo.dart';
import 'san_real.dart';

/// «Editar el san» (/editar-san/<san>): el paso a paso de «Nuevo san» con los datos del san. Solo quien organiza y
/// mientras el san se arma; en otro caso se ve el san.
class PantallaEditarSanReal extends StatefulWidget {
  const PantallaEditarSanReal({super.key, required this.sanId});

  final String sanId;

  @override
  State<PantallaEditarSanReal> createState() => _EstadoEditarSan();
}

class _EstadoEditarSan extends State<PantallaEditarSanReal> {
  /// El san tal como estaba al abrir: volver a leer (al guardar) no rehace la pantalla a medias.
  San? _san;

  @override
  void initState() {
    super.initState();
    if (!sanesReales.cargado && !sanesReales.cargando) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) sanesReales.cargar();
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: sanesReales,
        builder: (BuildContext context, Widget? _) {
          final San? san = sanPorId(widget.sanId);
          if (_san == null && san != null && puedeOrganizar(san) && sanesReales.estadoDe[san.id] == 'formando') {
            _san = san;
          }
          final San? fijo = _san;
          return fijo == null ? PantallaSanReal(id: widget.sanId) : PantallaNuevoSan(editar: fijo);
        },
      );
}
