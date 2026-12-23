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
        id == 'nuevo' ? 'el san que estás creando' : sanPorId(id)?.nombre ?? 'un san que ya no existe',
    ];
    if (n.length == 1) return n.first;
    return '${n.sublist(0, n.length - 1).join(', ')} y ${n.last}';
  }

  /// «Google · yokasta.rodriguez@gmail.com»; en la demostración, por defecto, Google.
  static String _entrasCon() {
    final DatosRegistro r = estado.registro;
    if (r.via.isEmpty) return 'Google · ${correoDeMuestra('Google')}';
    return '${r.via} · ${r.correoEntrada}';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      body: Column(
        children: <Widget>[
          BandaPestana(titulo: 'Perfil', subtitulo: resumenSanes),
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
                            label: 'Cambiar foto de perfil',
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
                                  'Toca el círculo para cambiar tu foto',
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
                      titulo: 'Tu cuenta de cobro',
                      sangria: 72,
                      hijos: <Widget>[
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.cuenta),
                          titulo: '${cuenta.banco} · ${cuenta.tipo}',
                          subtitulo: '${cuenta.enmascarada} · a nombre de ${cuenta.titular}',
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/cuenta'),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Text(
                        'Solo la ve completa quien te tiene que pagar en tu turno.',
                        style: t.textTheme.labelMedium!
                            .copyWith(color: t.colorScheme.onSurfaceVariant),
                      ),
                    ),
                    Grupo(
                      titulo: 'Tu plan',
                      sangria: 72,
                      hijos: <Widget>[
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.cuota),
                          titulo: estado.plus ? 'MiSan Plus' : 'MiSan gratis',
                          subtitulo: estado.plus
                              ? 'Activo en ${_nombresPlus()}'
                              : 'WhatsApp, SMS y Excel con Plus · RD\$199 al mes por san',
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/plus'),
                        ),
                      ],
                    ),
                    Grupo(
                      titulo: 'Avisos',
                      sangria: 72,
                      hijos: <Widget>[
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.campana),
                          titulo: 'A ti',
                          subtitulo: estado.resumenCanales,
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/como-te-avisamos'),
                        ),
                        if (sanesQueAdministras.isNotEmpty)
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.gente),
                          titulo: 'A tu gente',
                          subtitulo:
                              'Recordatorios activos en ${estado.recordatoriosActivos} de ${sanesQueAdministras.length} sanes',
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/recordatorios'),
                        ),
                      ],
                    ),
                    Grupo(
                      titulo: 'Seguridad y privacidad',
                      sangria: 72,
                      hijos: <Widget>[
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.candado),
                          titulo: 'Bloquear ahora',
                          alTocar: () => Navigator.of(context).pushNamed('/bloqueo'),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.persona),
                          titulo: 'Entras con',
                          subtitulo: _entrasCon(),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.telefono),
                          titulo: 'Celular',
                          subtitulo: '${estado.telefonoEnmascarado} · confirmado',
                          fin: TextButton(
                            onPressed: () => Navigator.of(context).pushNamed('/perfil/celular'),
                            child: const Text('Cambiar'),
                          ),
                        ),
                        MergeSemantics(
                          child: Fila(
                            inicio: const CuadritoIcono(IconoMiSan.telefono),
                            titulo: 'Encontrarme por mi número',
                            subtitulo: 'Quien te tenga en sus contactos te puede invitar.',
                            fin: Switch(
                              value: estado.invitablePorNumero,
                              onChanged: estado.ponerInvitable,
                            ),
                          ),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.contrato),
                          titulo: 'Términos y privacidad',
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/terminos'),
                        ),
                      ],
                    ),
                    Grupo(
                      titulo: 'La app',
                      sangria: 72,
                      hijos: <Widget>[
                        const FilaIdioma(),
                        ListenableBuilder(
                          listenable: apariencia,
                          builder: (BuildContext context, Widget? _) => Fila(
                            inicio: const CuadritoIcono(IconoMiSan.paleta),
                            titulo: 'Apariencia',
                            subtitulo: apariencia.resumen,
                            flecha: true,
                            alTocar: () => Navigator.of(context).pushNamed('/apariencia'),
                          ),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.ayuda),
                          titulo: '¿Cómo funciona un san?',
                          flecha: true,
                          alTocar: () => mostrarReglas(context, oficina, general: true),
                        ),
                        Fila(
                          titulo: 'Demostración',
                          subtitulo: 'Acciones que solo existen en la maqueta',
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/demostracion'),
                        ),
                        Fila(titulo: textoVersion, subtitulo: 'Maqueta con datos de prueba'),
                      ],
                    ),
                    Grupo(
                      hijos: <Widget>[
                        Fila(
                          titulo: 'Cerrar sesión',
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
