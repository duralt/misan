import 'package:flutter/material.dart';

import '../datos.dart';
import '../real/personas_san.dart';
import '../servidor/modo.dart' show modoReal;
import '../tema.dart';
import '../pantallas/real/barra_san_real.dart' show BotonCompartirInvitacion, puedeInvitarReal;
import 'piezas_telefono.dart';

/// Si el san sigue vivo (se arma o está en marcha): los terminados y cancelados no salen en Inicio.
bool sanVivo(String estado) => estado != 'terminado' && estado != 'cancelado';

/// «Armándose», «En marcha»…: el estado del san como lo ve una persona.
String textoDeEstadoSan(String estado) {
  switch (estado) {
    case 'formando':
      return 'Armándose';
    case 'activo':
      return 'En marcha';
    case 'terminado':
      return 'Terminado';
    case 'cancelado':
      return 'Cancelado';
    default:
      return estado;
  }
}

/// El tono de la píldora de cada estado: en marcha en verde, armándose en ámbar, lo demás neutro.
TonoPildora tonoDeEstadoSan(String estado) {
  switch (estado) {
    case 'activo':
      return TonoPildora.exito;
    case 'formando':
      return TonoPildora.pendiente;
    default:
      return TonoPildora.neutro;
  }
}

/// La tarjeta de un san en el teléfono (Inicio y Sanes, maqueta `inicio-claro.png`): el nombre en Fraunces con la
/// píldora de su estado; debajo, quién lo administra y cuánta gente va; y, si ya tiene fechas, una raya por fecha
/// (la de hoy en ámbar, las mías con borde) con «Fecha 1 de 10 · hoy» y «Tú cobras en la 3». Toda la tarjeta abre el
/// san.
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
    final List<DateTime> fechas = san.fechasCobro;
    final int n = fechas.length < san.cobros.length ? fechas.length : san.cobros.length;
    final bool conFechas = n > 0 && san.proximaFecha < n;
    final int prox = san.proximaFecha;
    final DateTime h = hoy;
    final Set<int> mias = <int>{
      for (int i = 0; i < n; i++)
        if (san.cobros[i].any((Cobro c) => c.miembro == yo)) i,
    };
    int? miProxima;
    for (final int i in mias) {
      if (i >= prox && (miProxima == null || i < miProxima)) miProxima = i;
    }
    final String rol = puedeOrganizar(san) ? 'Administras' : 'Participas';
    final String linea = <String>[
      san.porNumeros ? 'Por números · ${rol.toLowerCase()}' : rol,
      if (textoPersonasDelSan(san) != null) textoPersonasDelSan(san)!,
    ].join(' · ');
    String izquierda = '';
    String derecha = '';
    if (conFechas) {
      final DateTime f = fechas[prox];
      final bool esHoy = f.year == h.year && f.month == h.month && f.day == h.day;
      izquierda = 'Fecha ${prox + 1} de $n · ${esHoy ? 'hoy' : fechaCorta(f)}';
      if (miProxima != null && miProxima == prox) {
        derecha = esHoy ? 'Hoy cobras tú' : 'Cobras tú';
      } else if (miProxima != null) {
        derecha = 'Tú cobras en la ${miProxima + 1}';
      } else {
        final List<Cobro> cobran = san.cobros[prox];
        if (cobran.isNotEmpty) {
          derecha = '${cobran.length == 1 ? 'Cobra' : 'Cobran'} ${cobran.map((Cobro c) => c.miembro.corto).join(' y ')}';
        }
      }
    }
    final Color avance = k.avance;
    final String estadoTexto = textoDeEstadoSan(estado);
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
                      if (estadoTexto.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 8),
                        PildoraEstado(estadoTexto, tono: tonoDeEstadoSan(estado)),
                      ],
                    ],
                  ),
                  if (linea.isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 2), child: Text(linea, style: apoyo)),
                  if (conFechas) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 11, bottom: 8),
                      child: ExcludeSemantics(
                        child: Row(
                          children: <Widget>[
                            for (int i = 0; i < n; i++)
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(left: i == 0 ? 0 : 4),
                                  child: Container(
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: i <= prox ? avance : k.elevado,
                                      borderRadius: BorderRadius.circular(3),
                                      border: mias.contains(i) && i > prox
                                          ? Border.all(color: k.error, width: 1.5)
                                          : null,
                                    ),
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
            if (compartir)
              Positioned(top: 2, right: 2, child: BotonCompartirInvitacion(san: san)),
          ],
        ),
      ),
    );
  }
}
