import 'package:flutter/material.dart';

import '../datos.dart';
import '../idioma.dart';
import '../tema.dart';
import '../widgets/boton_volver.dart';
import '../widgets/burbuja_mensaje.dart';
import '../widgets/grupo.dart';
import '../widgets/plus.dart';
import '../widgets/por_donde.dart';

/// «Avisos a tu gente»: un san por fila, con si los recordatorios están activos.
class PantallaListaRecordatorios extends StatelessWidget {
  const PantallaListaRecordatorios({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Avisos a tu gente')),
        leading: BotonVolver('/perfil'),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  tr('MiSan les recuerda la cuota a los miembros de cada san que administras.'),
                  style: t.textTheme.bodyMedium,
                ),
              ),
              Grupo(
                sangria: 72,
                hijos: <Widget>[
                  for (final San s in sanesQueAdministras)
                    Fila(
                      titulo: s.nombre,
                      subtitulo: estado.resumenRecordatorios(s.id),
                      flecha: true,
                      alTocar: () => Navigator.of(context).pushNamed('/recordatorios/${s.id}'),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Recordatorios automáticos de un san.
class PantallaRecordatorios extends StatelessWidget {
  const PantallaRecordatorios({super.key, required this.san});

  final San san;

  static List<String> get _opciones => <String>[
    tr('Recordar la cuota 2 días antes'),
    tr('Avisar el día del pago'),
    tr('Avisar al grupo cuando alguien paga'),
    tr('Avisar a quien le toca recibir'),
    tr('Mensaje a quien se atrasó, al día siguiente'),
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool esOficina = san.id == 'oficina';
    final int aceptaron = oficina.turnos.where((Turno u) => u.miembro.aceptoWhatsApp).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Recordatorios automáticos')),
        leading: BotonVolver('/recordatorios'),
      ),
      body: ListenableBuilder(
        listenable: estado,
        builder: (BuildContext context, Widget? _) {
          final List<bool> avisos = estado.avisosDe(san.id);
          final List<bool> canales = estado.canalesRecordatorioDe(san.id);
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  tr('{nombre}: MiSan les recuerda la cuota a los miembros.', {'nombre': san.nombre}),
                  style: t.textTheme.bodyMedium,
                ),
              ),
              GrupoPorDonde(
                marcados: canales,
                alCambiar: (int i, bool v) {
                  if (v && i >= 2 && !estado.plusEn(san.id)) {
                    requierePlus(context, () => estado.ponerCanalRecordatorio(san.id, i, true),
                        sanId: san.id);
                    return;
                  }
                  estado.ponerCanalRecordatorio(san.id, i, v);
                },
              ),
              Grupo(
                hijos: <Widget>[
                  for (int i = 0; i < _opciones.length; i++)
                    MergeSemantics(
                      child: Fila(
                        titulo: _opciones[i],
                        fin: Switch(
                          value: avisos[i],
                          onChanged: (bool v) => estado.ponerAviso(san.id, i, v),
                        ),
                      ),
                    ),
                ],
              ),
              Grupo(
                titulo: tr('Vista previa'),
                hijos: <Widget>[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: BurbujaMensaje(texto: vistaPreviaRecordatorio(san.id)),
                  ),
                ],
              ),
              if (canales[2] || canales[3])
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Text(
                    esOficina
                        ? tr('Cada miembro debe aceptar recibir mensajes. {aceptaron} de {numeros} ya aceptaron.', {'aceptaron': aceptaron, 'numeros': oficina.numeros})
                        : tr('Cada miembro debe aceptar recibir mensajes por WhatsApp o SMS.'),
                    style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
