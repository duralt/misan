import 'package:flutter/material.dart';

import '../tema.dart';
import 'iconos.dart';

/// Una ficha de «Te toca» en computadora (Inicio): un icono, la cifra grande, qué es («cuotas por pagar») y, si hay,
/// una línea debajo y otra en rojo. Toda la ficha se toca y lleva a donde lleva su fila en el teléfono. F51 (0.41.0):
/// en la ficha de lo que hay que pagar ([oscura]) la cifra grande es el monto, como en el teléfono, y debajo cuántas
/// cuotas son («1 cuota por pagar»).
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
    // F51: lo que hay que pagar se lee por su monto (el mismo número grande que en el teléfono).
    final bool montoArriba = oscura && linea != null;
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
                  if (montoArriba)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        linea!,
                        style: estiloTitulo(52, peso: FontWeight.w700, altura: 1.1, color: cifraColor)
                            .copyWith(fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]),
                      ),
                    )
                  else
                    Text(
                      '$cifra',
                      style: estiloTitulo(64, peso: FontWeight.w700, altura: 1.1, color: cifraColor),
                    ),
                  const SizedBox(height: 4),
                  Text(montoArriba ? '$cifra $que' : que,
                      style: TextStyle(fontFamily: familiaLetra, fontSize: 16, fontWeight: FontWeight.w600, color: texto)),
                  if (linea != null && !montoArriba)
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
