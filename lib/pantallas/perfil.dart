import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../sin_terminar.dart';
import '../tema.dart';
import '../version/version.dart';
import '../widgets/avatar.dart';
import '../widgets/entrada.dart' show correoDeMuestra;
import '../widgets/banda.dart';
import '../widgets/foto_perfil.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import '../widgets/selector_idioma.dart';
import 'reglas.dart';

class PantallaPerfil extends StatelessWidget {
  const PantallaPerfil({super.key});

  /// «San de la oficina y San de Contabilidad»; el san que se está creando, «el san que estás creando».
  static String _nombresPlus() {
    final List<String> n = <String>[
      for (final String id in estado.sanesPlus)
        id == 'nuevo' ? tr('el san que estás creando') : sanPorId(id)?.nombre ?? tr('un san que ya no existe'),
    ];
    if (n.length == 1) return n.first;
    return tr('{n} y {n2}', {'n': n.sublist(0, n.length - 1).join(', '), 'n2': n.last});
  }

  /// «Google · yokasta.rodriguez@gmail.com»; en la demostración, por defecto, Google.
  static String _entrasCon() {
    final DatosRegistro r = estado.registro;
    if (r.via.isEmpty) return tr('Google · {correoDeMuestra}', {'correoDeMuestra': correoDeMuestra('Google')});
    return '${tr(r.via)} · ${r.correoEntrada}';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      body: Column(
        children: <Widget>[
          BandaPestana(titulo: tr('Perfil'), subtitulo: resumenSanes),
          Expanded(
            child: ListenableBuilder(
              listenable: estado,
              builder: (BuildContext context, Widget? _) {
                final CuentaCobro cuenta = estado.cuenta;
                return ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                      child: Row(
                        children: <Widget>[
                          Semantics(
                            button: true,
                            label: tr('Cambiar foto de perfil'),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => mostrarHojaFoto(context),
                              child: SizedBox(
                                width: 80,
                                height: 80,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: <Widget>[
                                    const Positioned(
                                      left: 4,
                                      top: 4,
                                      child: AvatarPersona(Gente.yokasta, tam: 72),
                                    ),
                                    const Positioned(right: 0, bottom: 0, child: InsigniaCamara()),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(Gente.yokasta.nombre, style: t.textTheme.titleLarge),
                                const SizedBox(height: 2),
                                Text(
                                  tr('Toca el círculo para cambiar tu foto'),
                                  style: t.textTheme.bodyMedium!
                                      .copyWith(color: t.colorScheme.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Grupo(
                      titulo: tr('Tu cuenta de cobro'),
                      sangria: 72,
                      hijos: <Widget>[
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.cuenta),
                          titulo: '${cuenta.banco} · ${tr(cuenta.tipo)}',
                          subtitulo: tr('{enmascarada} · a nombre de {titular}', {'enmascarada': cuenta.enmascarada, 'titular': cuenta.titular}),
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/cuenta'),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Text(
                        tr('Solo la ve completa quien te tiene que pagar en tu turno.'),
                        style: t.textTheme.labelMedium!
                            .copyWith(color: t.colorScheme.onSurfaceVariant),
                      ),
                    ),
                    Grupo(
                      titulo: tr('Tu plan'),
                      sangria: 72,
                      hijos: <Widget>[
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.cuota),
                          titulo: estado.plus ? 'MiSan Plus' : tr('MiSan gratis'),
                          subtitulo: estado.plus
                              ? tr('Activo en {nombresPlus}', {'nombresPlus': _nombresPlus()})
                              : tr('WhatsApp, SMS y Excel con Plus · RD\$199 al mes por san'),
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/plus'),
                        ),
                      ],
                    ),
                    Grupo(
                      titulo: tr('Avisos'),
                      sangria: 72,
                      hijos: <Widget>[
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.campana),
                          titulo: tr('A ti'),
                          subtitulo: estado.resumenCanales,
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/como-te-avisamos'),
                        ),
                        if (sanesQueAdministras.isNotEmpty)
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.gente),
                          titulo: tr('A tu gente'),
                          subtitulo:
                              tr('Recordatorios activos en {recordatoriosActivos} de {sanesQueAdministras} sanes', {'recordatoriosActivos': estado.recordatoriosActivos, 'sanesQueAdministras': sanesQueAdministras.length}),
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/recordatorios'),
                        ),
                      ],
                    ),
                    Grupo(
                      titulo: tr('Seguridad y privacidad'),
                      sangria: 72,
                      hijos: <Widget>[
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.candado),
                          titulo: tr('Bloquear ahora'),
                          alTocar: () => Navigator.of(context).pushNamed('/bloqueo'),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.persona),
                          titulo: tr('Entras con'),
                          subtitulo: _entrasCon(),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.telefono),
                          titulo: tr('Celular'),
                          subtitulo: tr('{telefonoEnmascarado} · confirmado', {'telefonoEnmascarado': estado.telefonoEnmascarado}),
                          fin: TextButton(
                            onPressed: () => Navigator.of(context).pushNamed('/perfil/celular'),
                            child: Text(tr('Cambiar')),
                          ),
                        ),
                        MergeSemantics(
                          child: Fila(
                            inicio: const CuadritoIcono(IconoMiSan.telefono),
                            titulo: tr('Encontrarme por mi número'),
                            subtitulo: tr('Quien te tenga en sus contactos te puede invitar.'),
                            fin: Switch(
                              value: estado.invitablePorNumero,
                              onChanged: estado.ponerInvitable,
                            ),
                          ),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.contrato),
                          titulo: tr('Términos y privacidad'),
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/terminos'),
                        ),
                      ],
                    ),
                    Grupo(
                      titulo: tr('La app'),
                      sangria: 72,
                      hijos: <Widget>[
                        const FilaIdioma(),
                        ListenableBuilder(
                          listenable: apariencia,
                          builder: (BuildContext context, Widget? _) => Fila(
                            inicio: const CuadritoIcono(IconoMiSan.paleta),
                            titulo: tr('Apariencia'),
                            subtitulo: apariencia.resumen,
                            flecha: true,
                            alTocar: () => Navigator.of(context).pushNamed('/apariencia'),
                          ),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.ayuda),
                          titulo: tr('¿Cómo funciona un san?'),
                          flecha: true,
                          alTocar: () => mostrarReglas(context, oficina, general: true),
                        ),
                        Fila(
                          titulo: tr('Demostración'),
                          subtitulo: tr('Acciones que solo existen en la maqueta'),
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/demostracion'),
                        ),
                        Fila(titulo: textoVersion, subtitulo: tr('Maqueta con datos de prueba')),
                      ],
                    ),
                    Grupo(
                      hijos: <Widget>[
                        Fila(
                          titulo: tr('Cerrar sesión'),
                          alTocar: () {
                            estado.cerrarSesion();
                            sinTerminar.reiniciar();
                            Navigator.of(context).pushNamedAndRemoveUntil(
                              '/bienvenida',
                              (Route<dynamic> r) => false,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
