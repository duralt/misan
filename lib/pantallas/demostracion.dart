import 'package:flutter/material.dart';

import '../datos.dart';
import '../salidas.dart';
import '../sin_terminar.dart';
import '../tema.dart';
import '../widgets/boton_demo.dart';
import '../widgets/boton_volver.dart';
import '../widgets/grupo.dart';

/// Perfil → Demostración: todas las acciones que solo existen en la maqueta, en un solo sitio.
/// Ninguna pantalla real las dibuja.
class PantallaDemostracion extends StatelessWidget {
  const PantallaDemostracion({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Demostración'),
        leading: BotonVolver('/perfil'),
      ),
      body: ValueListenableBuilder<List<AccionDemo>>(
        valueListenable: accionesDemo,
        builder: (BuildContext context, List<AccionDemo> todas, Widget? _) {
          // Solo las de la pantalla que de verdad quedó abierta, no las de otras vivas debajo.
          final Route<dynamic>? yo = ModalRoute.of(context);
          final List<AccionDemo> deLaPantalla = <AccionDemo>[
            for (final AccionDemo a in todas)
              if (rastroDeRutas.alFrente(a.ruta, yo)) a,
          ];
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Esto solo existe en la maqueta.',
                  style: t.textTheme.bodyLarge,
                ),
              ),
              Grupo(
                titulo: 'En toda la app',
                hijos: <Widget>[
                  Fila(
                    titulo: 'Pasar 23 días',
                    subtitulo: 'Mueve la fecha de la app para ver los avisos de sanes sin terminar.',
                    alTocar: () => sinTerminar.pasarDias(23),
                  ),
                  Fila(
                    titulo: 'Pasar 7 días más',
                    subtitulo: 'Adelanta una semana más la fecha de la app.',
                    alTocar: () => sinTerminar.pasarDias(7),
                  ),
                  Fila(
                    titulo: 'Ver la invitación que recibe la otra persona',
                    subtitulo: 'Abre lo que ve quien recibe una solicitud de dividir un número.',
                    alTocar: () => _verInvitacion(context, conElSanAndando: false),
                  ),
                  Fila(
                    titulo: 'Ver una división que espera a quien organiza',
                    subtitulo:
                        'Deja la solicitud de otra persona en un san tuyo que no ha empezado y abre «Aceptar una división».',
                    alTocar: () => _verPorOrganizar(context),
                  ),
                  Fila(
                    titulo: 'Recibir una invitación a llevar parte de un número',
                    subtitulo: 'Rafael R. te invita: sale en Avisos y se abre desde ahí.',
                    alTocar: () {
                      estado.sembrarInvitacionParaTi();
                      avisar(context, 'La invitación de Rafael R. ya está en Avisos.');
                    },
                  ),
                  Fila(
                    titulo: 'Pedir dividir con el san ya andando',
                    subtitulo: 'Crea una solicitud en un san que ya empezó y abre su estado.',
                    alTocar: () => _verInvitacion(context, conElSanAndando: true),
                  ),
                  Fila(
                    titulo: 'Rafael R. pide salir',
                    subtitulo: 'Deja un pedido de salida en un san tuyo que ya anda y lo abre.',
                    alTocar: () {
                      final SalidaDeSan? s = estado.sembrarSalidaPorOrganizar();
                      if (s == null) {
                        avisar(context, 'No hay un san tuyo, ya andando, donde se pueda mostrar esto.');
                        return;
                      }
                      Navigator.of(context).pushNamed('/salida', arguments: s.id);
                    },
                  ),
                  Fila(
                    titulo: 'Hacer que la persona nueva acepte y pague',
                    subtitulo: 'Pasa la salida o la división en curso a «pagó, falta que lo confirmen».',
                    alTocar: () {
                      bool hecho = false;
                      for (final SalidaDeSan s in estado.salidasEnCurso) {
                        estado.adjuntarComprobanteSalida(s.id, comoQuienPaga: true);
                        if (estado.salidaPagada(s.id, comoQuienPaga: true)) hecho = true;
                      }
                      for (final DivisionDeNumero d in estado.divisiones) {
                        estado.adjuntarComprobanteDivision(d.id, comoQuienPaga: true);
                        if (estado.divisionPagada(d.id, comoQuienPaga: true)) hecho = true;
                      }
                      avisar(context, hecho ? 'La persona nueva ya pagó.' : 'No hay nada esperando un pago.');
                    },
                  ),
                  Fila(
                    titulo: 'Hacer que quien sale confirme',
                    subtitulo: 'Quien sale (o divide) confirma que le llegó el pago.',
                    alTocar: () {
                      bool hecho = false;
                      for (final SalidaDeSan s in estado.salidas) {
                        if (estado.confirmarSalida(s.id, comoQuienSale: true)) hecho = true;
                      }
                      for (final DivisionDeNumero d in estado.divisiones) {
                        if (estado.confirmarPagoDivision(d.id, llego: true, comoQuienDivide: true)) {
                          hecho = true;
                        }
                      }
                      avisar(context, hecho ? 'Quien sale confirmó el pago.' : 'No hay ningún pago por confirmar.');
                    },
                  ),
                  Fila(
                    titulo: 'Ver el cuadre de alguien que ya cobró y debe cuotas',
                    subtitulo: 'Abre un san de ejemplo donde Ramón P. ya cobró y le faltan dos cuotas.',
                    alTocar: () => Navigator.of(context).pushNamed('/cuadre', arguments: 'demo-deuda'),
                  ),
                  Fila(
                    titulo: 'Quitar Plus',
                    subtitulo: 'Apaga Plus en todos tus sanes.',
                    alTocar: estado.desactivarPlus,
                  ),
                ],
              ),
              Grupo(
                titulo: 'En la pantalla que dejaste abierta',
                hijos: deLaPantalla.isEmpty
                    ? const <Widget>[Fila(titulo: 'Ninguna por ahora')]
                    : <Widget>[
                        for (final AccionDemo a in deLaPantalla)
                          Fila(titulo: a.titulo, subtitulo: a.detalle, alTocar: a.alTocar),
                      ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Deja una división de otra persona esperando a quien organiza y abre su pantalla.
void _verPorOrganizar(BuildContext context) {
  final DivisionDeNumero? d = estado.sembrarDivisionPorOrganizar();
  if (d == null) {
    avisar(context, 'No hay un san tuyo, sin empezar, donde se pueda mostrar esto.');
    return;
  }
  Navigator.of(context).pushNamed('/division', arguments: d.id);
}

/// Crea (o reutiliza) una solicitud de dividir y la abre: la invitación de la otra persona, o el
/// estado de la solicitud cuando el san ya está andando. Solo toca los datos si se pide aquí.
void _verInvitacion(BuildContext context, {required bool conElSanAndando}) {
  final NavigatorState nav = Navigator.of(context);
  bool sirve(DivisionDeNumero x) =>
      x.abierta && x.contexto.de == yo && (!conElSanAndando || x.contexto.empezo);
  DivisionDeNumero? d;
  for (final DivisionDeNumero x in estado.divisiones) {
    if (sirve(x)) {
      d = x;
      break;
    }
  }
  if (d == null) {
    // Para la invitación sirve cualquier san; con el san andando, uno que ya empezó.
    for (final San san in sanesTodos) {
      final ContextoDivision? c = contextoDeSan(san);
      if (c == null || !c.puedeDividir || (conElSanAndando && !c.empezo)) continue;
      if (estado.divisionActiva(c.clave) != null) continue;
      d = estado.crearDivision(c,
          nombre: 'Nena Rosario', celular: '+18095550166', mitadesPasa: c.mitades > 2 ? 2 : 1); // idiomas: no
      break;
    }
  }
  // Ninguno de tus sanes sirve (en los que organizas no divides tu número): un san de otra
  // persona, donde tú solo participas.
  d ??= estado.crearDivision(
    ContextoDivision(
      clave: conElSanAndando ? 'cuadra-andando' : 'cuadra-nuevo',
      sanNombre: 'San de la cuadra', // idiomas: no
      mitades: 2,
      cuotaNumero: 1000,
      cobroNumero: 10000,
      empezo: conElSanAndando,
      organiza: Gente.ana,
      enlace: 'misan.do/u/CUADRA2026',
    ),
    nombre: 'Nena Rosario', // idiomas: no
    celular: '+18095550166',
    mitadesPasa: 1,
  );
  nav.pushNamed(conElSanAndando ? '/division' : '/division/invitada', arguments: d.id);
}
