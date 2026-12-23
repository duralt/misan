import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../real/personas_san.dart';
import '../servidor/modo.dart' show modoReal;
import '../tema.dart';
import '../pantallas/real/barra_san_real.dart' show BotonCompartirInvitacion, puedeInvitarReal;
import 'piezas_telefono.dart';
import 'ronda.dart';

/// Si el san sigue vivo (se arma o está en marcha): los terminados y cancelados no salen en Inicio.
bool sanVivo(String estado) => estado != 'terminado' && estado != 'cancelado';

/// «Armándose», «En marcha»…: el estado del san como lo ve una persona.
String textoDeEstadoSan(String estado) {
  switch (estado) {
    case 'formando':
      return tr('Armándose');
    case 'activo':
      return tr('En marcha');
    case 'terminado':
      return tr('Terminado');
    case 'cancelado':
      return tr('Cancelado');
    default:
      return estado;
  }
}

/// El tono de la píldora de cada estado: armándose en ámbar (hay algo que hacer), lo demás neutro.
TonoPildora tonoDeEstadoSan(String estado) {
  switch (estado) {
    case 'formando':
      return TonoPildora.pendiente;
    default:
      return TonoPildora.neutro;
  }
}

/// F52 (0.41.0): si el estado lleva píldora. «En marcha» no: es lo normal y no pide nada (el color de estado solo va
/// donde hay algo que hacer). Igual en el teléfono y en la computadora.
bool estadoConPildora(String estado) => estado.isNotEmpty && estado != 'activo';

/// F14: un san «clásico», donde cada quien lleva un turno: todo de «todos iguales», o por números con un número cada
/// quien y uno por fecha. Ahí no se habla de números.
bool esSanClasico(San san) {
  if (!san.porNumeros) return true;
  if (san.numerosPorFecha != san.escala) return false;
  final List<Participacion> gente = san.participaciones;
  return gente.isNotEmpty && gente.every((Participacion p) => p.numeros == san.escala);
}

/// F14/F53: la gente del san en corto: «6 personas» en un san clásico, «7 personas · 10 números» en uno por números.
/// Nulo si el servidor todavía no manda cuántas personas van.
String? textoGenteDelSan(San san) {
  final String? t = textoPersonasDelSan(san);
  if (t == null || !san.porNumeros || !esSanClasico(san)) return t;
  final int i = t.indexOf(' · ');
  return i < 0 ? t : t.substring(0, i);
}

/// F53: «Lo administras · 6 personas» o «Participas · 7 personas · 10 números».
String textoRolDelSan(San san) => <String>[
      puedeOrganizar(san) ? tr('Lo administras') : tr('Participas'),
      if (textoGenteDelSan(san) != null) textoGenteDelSan(san)!,
    ].join(' · ');

/// La tarjeta de un san en el teléfono (Inicio y Sanes, maqueta `inicio-claro.png`): el nombre en Fraunces (con la
/// píldora de su estado si pide algo); debajo, quién lo administra y cuánta gente va; y, si ya tiene fechas, la raya
/// de la ronda (un tramo por fecha con los colores de la ronda, F3/F21) con «Fecha 1 de 10 · hoy» y «Tú cobras en la
/// 3». Toda la tarjeta abre el san.
class TarjetaSan extends StatelessWidget {
  const TarjetaSan({
    super.key,
    required this.san,
    required this.estado,
    this.margen = const EdgeInsets.fromLTRB(16, 0, 16, 8),
  });

  final San san;

  /// El estado del servidor (`formando`, `activo`…); vacío si no se sabe.
  final String estado;
  final EdgeInsets margen;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final TextStyle apoyo = TextStyle(
      fontFamily: familiaLetra,
      fontSize: 12.5,
      height: 1.3,
      color: k.tintaSuave,
      fontFeatures: cifrasTabulares,
    );
    final List<PuestoRonda> puestos = puestosDeFechas(san);
    final int n = puestos.length;
    final bool conFechas = n > 0;
    final int prox = indiceDeLaProxima(san);
    final DateTime h = hoy;
    int? miProxima;
    for (final PuestoRonda p in puestos) {
      if (p.mio && p.numero - 1 >= prox && prox >= 0) {
        miProxima = p.numero - 1;
        break;
      }
    }
    final String linea = textoRolDelSan(san);
    String izquierda = '';
    String derecha = '';
    if (conFechas && prox >= 0) {
      final DateTime f = puestos[prox].fecha ?? h;
      final bool esHoy = f.year == h.year && f.month == h.month && f.day == h.day;
      izquierda = tr('Fecha {v1} de {n} · {v2}', {'v1': prox + 1, 'n': n, 'v2': esHoy ? tr('hoy') : fechaCorta(f)});
      if (miProxima != null && miProxima == prox) {
        derecha = esHoy ? tr('Hoy cobras tú') : tr('Cobras tú');
      } else if (miProxima != null) {
        derecha = tr('Tú cobras en la {v1}', {'v1': miProxima + 1});
      } else {
        final List<String> cobran = puestos[prox].cobran;
        if (cobran.isNotEmpty) derecha = '${cobran.length == 1 ? tr('Cobra') : tr('Cobran')} ${cobran.join(tr(' y '))}';
      }
    } else if (conFechas) {
      izquierda = n == 1 ? tr('Ya cobró la única fecha') : tr('Ya cobraron las {n} fechas', {'n': n});
    }
    // Quien puede invitar tiene «Compartir invitación» en la esquina: fuera del toque de la tarjeta (un solo destino).
    final bool compartir = modoReal && puedeInvitarReal(san);
    return Padding(
      padding: margen,
      child: Material(
        color: k.tarjeta,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radioTarjeta),
          side: BorderSide(color: k.borde),
        ),
        child: Stack(
          children: <Widget>[
            Semantics(
              button: true,
              child: InkWell(
                onTap: () => Navigator.of(context).pushNamed(rutaDeSan(san)),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(14, 13, compartir ? 52 : 14, 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Expanded(
                            child: Text(san.nombre, style: estiloTitulo(16.5, altura: 1.25, color: k.tinta)),
                          ),
                          if (estadoConPildora(estado)) ...<Widget>[
                            const SizedBox(width: 8),
                            PildoraEstado(textoDeEstadoSan(estado), tono: tonoDeEstadoSan(estado)),
                          ],
                        ],
                      ),
                      if (linea.isNotEmpty)
                        Padding(padding: const EdgeInsets.only(top: 2), child: Text(linea, style: apoyo)),
                      if (conFechas) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.only(top: 11, bottom: 8),
                          // La raya es decorativa: lo que dice va en las dos líneas de abajo.
                          child: ExcludeSemantics(
                            child: Row(
                              children: <Widget>[
                                for (int i = 0; i < n; i++)
                                  Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.only(left: i == 0 ? 0 : 4),
                                      child: AsientoRonda(
                                        puesto: puestos[i],
                                        lado: 8,
                                        ancho: double.infinity,
                                        conNumero: false,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 12,
                          runSpacing: 2,
                          children: <Widget>[
                            Text(izquierda, style: apoyo),
                            if (derecha.isNotEmpty) Text(derecha, style: apoyo),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (compartir) Positioned(top: 2, right: 2, child: BotonCompartirInvitacion(san: san)),
          ],
        ),
      ),
    );
  }
}
