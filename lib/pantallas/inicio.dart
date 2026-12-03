import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../acciones.dart';
import '../datos.dart';
import '../tema.dart';
import '../widgets/grupo.dart';
import '../widgets/ronda.dart';
import 'cambio.dart';

class PantallaInicio extends StatelessWidget {
  const PantallaInicio({super.key, required this.alPerfil});

  /// Abre la pestaña Perfil.
  final VoidCallback alPerfil;

  static const SystemUiOverlayStyle _barraClara = SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );

  Widget _icono(IconData icono, ColorScheme c) => Icon(icono, size: 24, color: c.onSurfaceVariant);

  Widget _banda(BuildContext context) {
    final TextTheme tt = Theme.of(context).textTheme;
    final double arriba = MediaQuery.paddingOf(context).top;
    return Material(
      color: Paleta.verde,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, arriba + 16, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Mis sanes',
                    style: tt.headlineSmall!.copyWith(color: Paleta.blanco),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_rounded, color: Paleta.blanco),
                  tooltip: 'Nuevo san',
                  onPressed: () => avisar(context, 'Pronto podrás crear un san desde aquí'),
                ),
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Tu perfil',
                  child: InkWell(
                    onTap: alPerfil,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: Paleta.verdeBanda,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            'YR',
                            style: tt.labelLarge!.copyWith(
                              color: Paleta.blanco,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Miércoles 3 de diciembre · la quincena cierra el 15',
              style: tt.bodyMedium!.copyWith(color: Paleta.sobreVerde),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _teToca(BuildContext context, ColorScheme c) {
    final List<Widget> filas = <Widget>[];
    if (estado.cambio == EstadoCambio.pendiente) {
      filas.add(Fila(
        inicio: _icono(Icons.swap_vert_rounded, c),
        titulo: 'Aprobar un cambio de turno',
        subtitulo: 'San de la oficina · Franklin T. y Yudelka B.',
        flecha: true,
        alTocar: () => mostrarCambio(context),
      ));
    }
    final List<CuotaMiembro> cuotas = estado.cuotasOficina;
    final int deben = cuotas.where((CuotaMiembro q) => q.estado != EstadoCuota.pagado).length;
    if (deben > 0) {
      final List<CuotaMiembro> atrasados =
          cuotas.where((CuotaMiembro q) => q.estado == EstadoCuota.atrasado).toList();
      final String nota = atrasados.isEmpty
          ? 'San de la oficina · vencen el 15 dic'
          : (atrasados.length == 1
              ? 'San de la oficina · ${atrasados.first.miembro.corto} tiene una atrasada'
              : 'San de la oficina · ${atrasados.length} tienen cuotas atrasadas');
      filas.add(Fila(
        inicio: _icono(Icons.payments_outlined, c),
        titulo: deben == 1 ? 'Cobrar 1 cuota del 15 dic' : 'Cobrar $deben cuotas del 15 dic',
        subtitulo: nota,
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/cuotas'),
      ));
    }
    if (estado.esperando) {
      filas.add(Fila(
        inicio: _icono(Icons.hourglass_empty_rounded, c),
        titulo: 'Esperando que Altagracia R. confirme tu pago',
      ));
    } else {
      filas.add(Fila(
        inicio: _icono(Icons.schedule_rounded, c),
        titulo: 'Pagar tu cuota de ${rd(familiar.cuota)}',
        subtitulo: 'San familiar · vence el viernes 5 dic',
        fin: TextButton(
          onPressed: () => yaPague(context),
          child: const Text('Ya pagué'),
        ),
      ));
    }
    if (filas.isEmpty) {
      filas.add(Fila(
        inicio: _icono(Icons.check_rounded, c),
        titulo: 'Estás al día en todos tus sanes',
      ));
    }
    return filas;
  }

  Widget _tarjetaSan(BuildContext context, San san, List<String> lineas) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String rol = san.rol == Rol.administras ? 'Administras' : 'Participas';
    final String ruta = san.id == 'familiar' ? '/san/familiar' : '/san/oficina';
    return InkWell(
      onTap: () => Navigator.of(context).pushNamed(ruta),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 0),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(san.nombre, style: t.textTheme.titleMedium)),
                const SizedBox(width: 8),
                Text(rol, style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Ronda(san: san),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (int i = 0; i < lineas.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
                    child: Text(lineas[i], style: t.textTheme.bodyMedium),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actividad(BuildContext context, IconData icono, String titulo, String detalle) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return Fila(
      inicio: Icon(icono, size: 20, color: c.onSurfaceVariant),
      titulo: titulo,
      subtitulo: detalle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme c = Theme.of(context).colorScheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _barraClara,
      child: Scaffold(
        body: Column(
          children: <Widget>[
            _banda(context),
            Expanded(
              child: ListenableBuilder(
                listenable: estado,
                builder: (BuildContext context, Widget? _) {
                  final bool pagadaFamiliar = estado.esperando;
                  final List<String> lineasOficina = <String>[
                    'Tu turno: ${oficina.tuNumero} · recibes ${rd(oficina.entrega)} el ${oficina.tuTurno.fecha}',
                    'Tu cuota del 15 dic: pagada · ${estado.pagaronOficina} de ${oficina.numeros} pagaron',
                  ];
                  final List<String> lineasFamiliar = <String>[
                    'Tu turno: ${familiar.tuNumero} · recibes ${rd(familiar.entrega)} el ${familiar.tuTurno.fecha}',
                    pagadaFamiliar
                        ? 'Tu cuota de esta semana: enviada, falta confirmar'
                        : 'Tu cuota de esta semana: pendiente',
                  ];
                  return ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: <Widget>[
                      Grupo(titulo: 'Te toca', hijos: _teToca(context, c)),
                      Grupo(
                        titulo: 'Tus sanes',
                        hijos: <Widget>[_tarjetaSan(context, oficina, lineasOficina)],
                      ),
                      Grupo(
                        margen: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        hijos: <Widget>[_tarjetaSan(context, familiar, lineasFamiliar)],
                      ),
                      Grupo(
                        titulo: 'Actividad',
                        hijos: <Widget>[
                          _actividad(context, Icons.check_circle_outline_rounded,
                              'Wanda E. pagó la cuota del 15 dic', 'San de la oficina · hoy, 9:40 a. m.'),
                          _actividad(context, Icons.chat_bubble_outline_rounded,
                              'Recordatorio enviado por WhatsApp a 4 personas', 'San de la oficina · ayer'),
                          _actividad(context, Icons.account_balance_wallet_outlined,
                              'Rafael R. recibió RD\$4,000', 'San familiar · 28 nov'),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
