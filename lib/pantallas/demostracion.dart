import 'package:flutter/material.dart';

import '../datos.dart';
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
                    titulo: 'Pedir dividir con el san ya andando',
                    subtitulo: 'Crea una solicitud en un san que ya empezó y abre su estado.',
                    alTocar: () => _verInvitacion(context, conElSanAndando: true),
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

/// Crea (o reutiliza) una solicitud de dividir y la abre: la invitación de la otra persona, o el
/// estado de la solicitud cuando el san ya está andando. Solo toca los datos si se pide aquí.
void _verInvitacion(BuildContext context, {required bool conElSanAndando}) {
  final NavigatorState nav = Navigator.of(context);
  bool sirve(DivisionDeNumero x) =>
      x.abierta && x.contexto.de == Gente.yokasta && (!conElSanAndando || x.contexto.empezo);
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
          nombre: 'Nena Rosario', celular: '809-555-0166', mitadesPasa: c.mitades > 2 ? 2 : 1);
      break;
    }
  }
  if (d == null) {
    avisar(context, 'No hay un san donde se pueda mostrar esto ahora.');
    return;
  }
  nav.pushNamed(conElSanAndando ? '/division' : '/division/invitada', arguments: d.id);
}
