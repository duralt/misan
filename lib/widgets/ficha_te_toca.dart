import 'package:flutter/material.dart';

import '../tema.dart';
import 'iconos.dart';

/// Una ficha de «Te toca» en computadora (Inicio): un icono, la cifra grande, qué es («cuotas por pagar») y, si hay,
/// una línea debajo y otra en rojo. Toda la ficha se toca y lleva a donde lleva su fila en el teléfono.
class FichaTeToca extends StatelessWidget {
  const FichaTeToca({
    super.key,
    required this.icono,
    required this.cifra,
    required this.que,
    this.linea,
    this.alerta,
    this.oscura = false,
    required this.alTocar,
  });

  final IconoMiSan icono;
  final int cifra;

  /// «cuotas por pagar», «pago por confirmar»…
  final String que;

  /// Debajo, en tinta suave (por ejemplo el total).
  final String? linea;

  /// En rojo con reloj (por ejemplo «1 atrasada: San de las vacaciones»).
  final String? alerta;

  /// La primera ficha (lo que hay que pagar) va en tinta, con la cifra en oro.
  final bool oscura;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final Color fondo = oscura ? k.tinta : k.tarjeta;
    final Color texto = oscura ? k.superficie : k.tinta;
    final Color suave = oscura ? k.superficie.withValues(alpha: 0.72) : k.tintaSuave;
    final Color cifraColor = oscura ? k.acento : k.primario;
    final Color alertaColor = oscura ? k.marcaVacio : k.error;
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: fondo,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: oscura ? BorderSide.none : BorderSide(color: k.borde),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 220),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      IconoMS(icono, tam: 20, color: oscura ? k.acento : k.secundario),
                      const Spacer(),
                      Icon(Icons.chevron_right_rounded, size: 20, color: suave),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$cifra',
                    style: estiloTitulo(64, peso: FontWeight.w700, altura: 1.1, color: cifraColor),
                  ),
                  const SizedBox(height: 4),
                  Text(que, style: TextStyle(fontFamily: familiaLetra, fontSize: 16, fontWeight: FontWeight.w600, color: texto)),
                  if (linea != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        linea!,
                        style: TextStyle(
                          fontFamily: familiaLetra,
                          fontSize: 14,
                          color: suave,
                          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  if (alerta != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(Icons.schedule_rounded, size: 15, color: alertaColor),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              alerta!,
                              style: TextStyle(
                                fontFamily: familiaLetra,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: alertaColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
