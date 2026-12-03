import 'package:flutter/material.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/marca.dart';

/// Perfil → Apariencia: elegir el color de la app y el modo claro u oscuro.
class PantallaApariencia extends StatelessWidget {
  const PantallaApariencia({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Apariencia'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/perfil'),
              ),
      ),
      body: ListenableBuilder(
        listenable: apariencia,
        builder: (BuildContext context, Widget? _) {
          final ThemeData t = Theme.of(context);
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _VistaPrevia(paleta: apariencia.paleta, brillo: t.brightness),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                child: Semantics(
                  header: true,
                  child: Text('Color de la app', style: t.textTheme.titleMedium),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _Cuadricula(brillo: t.brightness),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                child: Semantics(
                  header: true,
                  child: Text('Modo', style: t.textTheme.titleMedium),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: _Modo(),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Fecha del turno de Yokasta en el San de la oficina, con día: «mar 15 dic».
final String _turnoYo = fechaConDia(
    oficina.turnos.firstWhere((Turno t) => t.miembro == Gente.yokasta).fecha);

/// Cache de los temas de la pantalla: armar un tema cuesta, y son 7 más la vista previa.
final Map<String, ThemeData> _temas = <String, ThemeData>{};

ThemeData _temaDe(PaletaMiSan p, Brightness b) {
  return _temas.putIfAbsent('${p.id}-${b.name}', () => construirTema(p, b));
}

/// Mini pantalla en vivo con la paleta elegida.
class _VistaPrevia extends StatelessWidget {
  const _VistaPrevia({required this.paleta, required this.brillo});

  final PaletaMiSan paleta;
  final Brightness brillo;

  @override
  Widget build(BuildContext context) {
    final ThemeData tema = _temaDe(paleta, brillo);
    return Theme(
      data: tema,
      child: Builder(
        builder: (BuildContext context) {
          final ColoresMiSan k = context.col;
          final TextTheme tt = Theme.of(context).textTheme;
          return Semantics(
            container: true,
            label: 'Vista previa del color ${paleta.nombre}',
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: DecoratedBox(
                  key: const Key('vista-previa'),
                  decoration: BoxDecoration(
                    color: k.superficie,
                    border: Border.all(color: k.borde),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[k.bandaDe, k.bandaA],
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          child: Row(
                            children: <Widget>[
                              const MarcaMiSan(tam: 28),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Mis sanes',
                                  style: estiloTitulo(22, color: k.sobreBanda),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: k.tarjeta,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: k.borde),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text('Tú recibes', style: tt.labelMedium),
                                const SizedBox(height: 2),
                                Text('RD\$20,000', style: tt.titleLarge),
                                const SizedBox(height: 8),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: k.primarioClaro,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    child: Text(
                                      'Te toca el $_turnoYo',
                                      style: tt.labelMedium!
                                          .copyWith(color: k.sobrePrimarioClaro),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton(
                                    key: const Key('vista-previa-boton'),
                                    onPressed: () {},
                                    child: const Text('Ver mi turno'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Las 7 opciones, en dos columnas.
class _Cuadricula extends StatelessWidget {
  const _Cuadricula({required this.brillo});

  final Brightness brillo;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints caja) {
        const double hueco = 12;
        final double ancho = (caja.maxWidth - hueco) / 2;
        return Wrap(
          spacing: hueco,
          runSpacing: hueco,
          children: <Widget>[
            for (final PaletaMiSan p in paletasMiSan)
              SizedBox(
                width: ancho,
                child: _Opcion(paleta: p, brillo: brillo),
              ),
          ],
        );
      },
    );
  }
}

class _Opcion extends StatelessWidget {
  const _Opcion({required this.paleta, required this.brillo});

  final PaletaMiSan paleta;
  final Brightness brillo;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan yo = context.col;
    final ColoresMiSan k = paleta.colores(brillo);
    final bool elegida = apariencia.paletaId == paleta.id;
    final String? etiqueta =
        paleta.id == 'flamboyan' ? 'de MiSan' : (paleta.soloOscuro ? 'solo oscuro' : null);
    return Semantics(
      button: true,
      selected: elegida,
      label: 'Color ${paleta.nombre}, ${elegida ? 'elegido' : 'sin elegir'}',
      child: ExcludeSemantics(
        child: Material(
          color: yo.tarjeta,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: elegida ? yo.secundario : yo.borde, width: elegida ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => apariencia.elegirPaleta(paleta.id),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[k.bandaDe, k.bandaA],
                    ),
                  ),
                  child: SizedBox(
                    height: 52,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: <Widget>[
                          Theme(
                            data: _temaDe(paleta, brillo),
                            child: const MarcaMiSan(tam: 26),
                          ),
                          const Spacer(),
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: k.primario,
                              shape: BoxShape.circle,
                              border: Border.all(color: k.sobreBanda, width: 1.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              paleta.nombre,
                              style: t.textTheme.bodyMedium!
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                            if (etiqueta != null)
                              Text(
                                etiqueta,
                                style: t.textTheme.labelMedium!
                                    .copyWith(color: t.colorScheme.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ),
                      if (elegida)
                        Icon(Icons.check_circle_rounded, size: 22, color: yo.secundario),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Claro, Oscuro o Como el teléfono. Con un color solo oscuro queda apagado.
class _Modo extends StatelessWidget {
  const _Modo();

  static const List<(ThemeMode, String)> _opciones = <(ThemeMode, String)>[
    (ThemeMode.light, 'Claro'),
    (ThemeMode.dark, 'Oscuro'),
    (ThemeMode.system, 'Como el teléfono'),
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    final bool apagado = apariencia.paleta.soloOscuro;
    final ThemeMode actual = apariencia.modo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Opacity(
          opacity: apagado ? 0.5 : 1,
          child: Row(
            children: <Widget>[
              for (int i = 0; i < _opciones.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: actual == _opciones[i].$1,
                    enabled: !apagado,
                    label: 'Modo ${_opciones[i].$2}',
                    child: ExcludeSemantics(
                      child: Material(
                        color: actual == _opciones[i].$1 ? k.primarioClaro : k.tarjeta,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: actual == _opciones[i].$1 ? k.secundario : k.contorno,
                            width: actual == _opciones[i].$1 ? 2 : 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: apagado ? null : () => apariencia.elegirModo(_opciones[i].$1),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 56),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                              child: Center(
                                child: Text(
                                  _opciones[i].$2,
                                  textAlign: TextAlign.center,
                                  style: t.textTheme.bodyMedium!.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: actual == _opciones[i].$1
                                        ? k.sobrePrimarioClaro
                                        : k.tinta,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (apagado)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Este color es solo oscuro',
              style: t.textTheme.labelMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}
