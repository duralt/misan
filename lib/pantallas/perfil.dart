import 'package:flutter/material.dart';

import '../widgets/cargando.dart';
import '../datos.dart';
import '../tema.dart';
import '../widgets/avatar.dart';
import '../widgets/banda.dart';
import '../widgets/foto_perfil.dart';
import '../widgets/grupo.dart';
import '../widgets/iconos.dart';
import 'reglas.dart';

class PantallaPerfil extends StatelessWidget {
  const PantallaPerfil({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      body: Column(
        children: <Widget>[
          const BandaPestana(titulo: 'Perfil', subtitulo: 'Yokasta Rodríguez'),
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
                      sangria: 72,
                      hijos: <Widget>[
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.recordatorio),
                          titulo: 'Cómo te avisamos',
                          subtitulo: estado.resumenCanales,
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/como-te-avisamos'),
                        ),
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
                          inicio: const CuadritoIcono(IconoMiSan.programado),
                          titulo: 'Recordatorios automáticos',
                          subtitulo: 'Gratis por notificación y correo · WhatsApp y SMS con Plus',
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/recordatorios'),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.ayuda),
                          titulo: 'Cómo funciona un san',
                          flecha: true,
                          alTocar: () => mostrarReglas(context, oficina, general: true),
                        ),
                      ],
                    ),
                    Grupo(
                      sangria: 72,
                      hijos: <Widget>[
                        MergeSemantics(
                          child: Fila(
                            inicio: const CuadritoIcono(IconoMiSan.telefono),
                            titulo: 'Que me puedan invitar por mi número',
                            subtitulo:
                                'Si alguien te tiene en sus contactos, MiSan le dice si ya tienes cuenta.',
                            fin: Switch(
                              value: estado.invitablePorNumero,
                              onChanged: estado.ponerInvitable,
                            ),
                          ),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.invitacion),
                          titulo: 'Unirme con un código',
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/unirme'),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.documento),
                          titulo: 'Estado de cuenta',
                          flecha: true,
                          alTocar: () => abrirConEspera(context, '/estado',
                              mensaje: 'Preparando tu estado de cuenta…',
                              duracion: const Duration(milliseconds: 1200)),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.contrato),
                          titulo: 'Términos y privacidad',
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/terminos'),
                        ),
                        Fila(
                          inicio: const CuadritoIcono(IconoMiSan.candado),
                          titulo: 'Bloquear ahora',
                          flecha: true,
                          alTocar: () => Navigator.of(context).pushNamed('/bloqueo'),
                        ),
                      ],
                    ),
                    const Grupo(
                      titulo: 'Acerca de',
                      hijos: <Widget>[
                        Fila(titulo: 'MiSan 0.9.1', subtitulo: 'Maqueta con datos de prueba'),
                      ],
                    ),
                    Grupo(
                      hijos: <Widget>[
                        Fila(
                          titulo: 'Cerrar sesión',
                          alTocar: () {
                            estado.cerrarSesion();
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
