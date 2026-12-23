import '../archivos/descarga.dart';
import '../idioma.dart';
import '../real/conectado.dart';
import '../servidor/modo.dart';
import 'package:flutter/material.dart';

import '../archivos/archivos.dart';
import '../datos.dart';
import '../excel.dart';
import '../libro.dart';
import '../pantallas/nuevo.dart' show EtiquetaNuevo, etiquetaNuevoVisible;
import '../sin_terminar.dart' show sinTerminar;
import '../pantallas/salida.dart' show hojaPedirSalir;
import '../pantallas/real/salida_real.dart' show pedirSalirReal;
import '../pantallas/real/gestion_san_real.dart';
import '../pantallas/real/cambios_real.dart' show cambiarDeTurnoDesdeMenu, puedoOfrecerCambio;
import '../real/cambios_reales.dart' show cambiosReales;
import '../real/formas_de_cobro.dart' show formasDeCobro;
import '../pantallas/real/division_real.dart' show dividirMiNumeroReal, etiquetaDeDividirReal, ofreceDividirReal;
import '../real/exportar_real.dart' show exportarSanReal;
import '../real/sanes_reales.dart' show sanesReales;
import '../pantallas/dividir.dart';
import '../pantallas/estado_cuenta.dart';
import '../tema.dart';
import 'cargando.dart';
import 'plus.dart';
import 'cerrar_hoja.dart';

/// Los sanes que tienen estado de cuenta de muestra.
bool _tieneEstado(San san) =>
    san.id == 'oficina' || san.id == 'familiar' || san.id == 'contabilidad' || san.id == 'barrio';

/// El san ya anda: llegó la fecha de su primera entrega.
bool _yaAnda(San san) => entregaVencida(entregasDe(san), sinTerminar.hoy) >= 0;

/// Hoja «Guardar como plantilla»: el resumen y el botón «Guardar plantilla».
void hojaGuardarPlantilla(BuildContext context, San san) {
  if (!puedeOrganizar(san)) {
    avisar(context, tr('Esto lo hace quien organiza este san.'));
    return;
  }
  final PlantillaSan p = plantillaDe(san);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) {
      final ThemeData t = Theme.of(hoja);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(tr('Guardar como plantilla'), style: t.textTheme.titleLarge),
            ),
            const SizedBox(height: 8),
            Text(p.resumen, style: t.textTheme.bodyLarge),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                estado.guardarPlantilla(san);
                if (!cerrarUnaVez(hoja)) return;
                avisar(context, tr('Plantilla guardada. La usas en Nuevo san → Desde una plantilla.'));
              },
              child: Text(tr('Guardar plantilla')),
            ),
          ],
        ),
      );
    },
  );
}

/// Descarga el san como .xlsx y avisa.
void exportarSan(BuildContext context, San san) {
  if (!puedeOrganizar(san)) {
    avisar(context, tr('Esto lo hace quien organiza este san.'));
    return;
  }
  final String nombre = '${san.nombre}.xlsx';
  descargarConAviso(context, nombre, exportarXlsx(san));
}

/// El menú trae «Cuadre del san» / «Mi cuadre» (en el modo real, solo con el san andando).
bool menuSanConCuadre(San san) => !modoReal || sanesReales.estadoDe[san.id] != 'formando';

/// El menú trae «Descargar Excel completo del san» (modo real).
bool menuSanConExcel(San san) => modoReal && entradaVisible('menuExportarExcel');

/// Lo que hace cada entrada del menú del san ([v] es su valor). La usan el menú y, en computadora, los botones
/// «Cuadre del san» y «Descargar Excel completo del san» de arriba.
void elegirEnMenuSan(BuildContext context, San san, String v) {
        // En el modo real solo el cuadre y pedir salir están conectados; lo demás abre la hoja.
        if (modoReal) {
          if (v == 'cuadre') {
            Navigator.of(context).pushNamed('/cuadre', arguments: san.id);
          } else if (v == 'salir') {
            pedirSalirReal(context, san);
          } else if (v == 'nombre') {
            cambiarNombreDelSanReal(context, san);
          } else if (v == 'editar') {
            Navigator.of(context).pushNamed('/editar-san/${san.id}');
          } else if (v == 'excel') {
            // PLUS: en el piloto no se pide Plus (no hay cómo pagarlo); activarlo después con requierePlus.
            exportarSanReal(context, san);
          } else if (v == 'borrar') {
            borrarSanConAvisoReal(context, san);
          } else if (v == 'salirFormando') {
            salirDeEsteSanReal(context, san);
          } else if (v == 'dividir') {
            dividirMiNumeroReal(context, san);
          } else if (v == 'formaCobro') {
            Navigator.of(context).pushNamed('/forma-cobro/${san.id}');
          } else if (v == 'cambiarTurno') {
            cambiarDeTurnoDesdeMenu(context, san);
          } else if (v == 'reportar') {
            Navigator.of(context).pushNamed('/reportar', arguments: '/san/${san.id}');
          } else {
            hojaProximaEntrega(context);
          }
          return;
        }
        switch (v) {
          case 'estado':
            abrirConEspera(
              context,
              '/estado',
              arguments: ArgumentosEstado(sanId: san.id),
              mensaje: tr('Preparando tu estado de cuenta…'),
              duracion: const Duration(milliseconds: 1200),
            );
            break;
          case 'salir':
            hojaPedirSalir(context, san);
            break;
          case 'cuadre':
            Navigator.of(context).pushNamed('/cuadre', arguments: san.id);
            break;
          case 'plantilla':
            hojaGuardarPlantilla(context, san);
            break;
          case 'excel':
            requierePlus(context, () => exportarSan(context, san), sanId: san.id);
            break;
          case 'dividir':
            final ContextoDivision? c = contextoDeSan(san);
            if (c != null) dividirMiNumero(context, c);
            break;
          case 'proximo':
            Navigator.of(context).pushNamed('/proximo', arguments: san);
            break;
        }
}

/// El menú ⋮ «Más opciones» de los detalles de san. Quien administra ve las cuatro entradas;
/// quien participa, solo el estado de cuenta.
class MenuSan extends StatelessWidget {
  const MenuSan({super.key, required this.san, this.sinAtajos = false});

  final San san;

  /// En computadora el cuadre y el Excel ya están a la vista como botones: no se repiten en el menú.
  final bool sinAtajos;

  @override
  Widget build(BuildContext context) {
    final bool admin = puedeOrganizar(san);
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded),
      tooltip: tr('Más opciones'),
      onSelected: (String v) => elegirEnMenuSan(context, san, v),
      itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
        if (_tieneEstado(san))
          PopupMenuItem<String>(
            value: 'estado',
            child: Text(tr('Estado de cuenta (PDF)')),
          ),
        // En el modo real, el cuadre solo con el san andando (antes no hay nada que cuadrar).
        if (menuSanConCuadre(san) && !sinAtajos)
          PopupMenuItem<String>(
            value: 'cuadre',
            child: Text(admin ? tr('Cuadre del san') : tr('Mi cuadre')),
          ),
        if (!admin && (modoReal ? sanesReales.estadoDe[san.id] == 'activo' : _yaAnda(san)))
          PopupMenuItem<String>(
            value: 'salir',
            child: Text(tr('Pedir salir del san')),
          ),
        if (!modoReal && ofreceDividir(contextoDeSan(san)))
          PopupMenuItem<String>(
            value: 'dividir',
            child: Text(etiquetaDeDividir(contextoDeSan(san)!)),
          ),
        if (modoReal && ofreceDividirReal(san))
          PopupMenuItem<String>(value: 'dividir', child: Text(etiquetaDeDividirReal(san))),
        // Real: cualquier miembro exporta lo que ya ve (quien organiza, también los celulares).
        if (menuSanConExcel(san) && !sinAtajos)
          PopupMenuItem<String>(value: 'excel', child: Text(tr('Descargar Excel completo del san'))),
        if (modoReal && formasDeCobro.disponible == true && (formasDeCobro.de(san.id)?.puedoCambiar ?? false))
          PopupMenuItem<String>(value: 'formaCobro', child: Text(tr('¿Cómo cobro en este san?'))),
        if (modoReal && puedoOfrecerCambio(san))
          PopupMenuItem<String>(value: 'cambiarTurno', child: Text(tr('Cambiar de turno'))),
        // En formación se edita todo en «Editar el san»; ya empezado solo queda el nombre.
        if (modoReal && admin && sanesReales.estadoDe[san.id] == 'formando')
          PopupMenuItem<String>(
            value: 'editar',
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(tr('Editar el san')),
                if (etiquetaNuevoVisible(hoy)) const EtiquetaNuevo(),
              ],
            ),
          ),
        if (modoReal && admin && sanesReales.estadoDe[san.id] != 'formando')
          PopupMenuItem<String>(value: 'nombre', child: Text(tr('Cambiar el nombre'))),
        if (modoReal && !admin && sanesReales.estadoDe[san.id] == 'formando')
          PopupMenuItem<String>(value: 'salirFormando', child: Text(tr('Salir de este san'))),
        if (admin) ...<PopupMenuEntry<String>>[
          if (entradaVisible('menuGuardarPlantilla'))
            PopupMenuItem<String>(
              value: 'plantilla',
              child: Text(tr('Guardar como plantilla')),
            ),
          if (!modoReal && entradaVisible('menuExportarExcel'))
            PopupMenuItem<String>(
              value: 'excel',
              child: TextoConPlus(tr('Exportar a Excel')),
            ),
          if (entradaVisible('menuProximoSan'))
            PopupMenuItem<String>(
              value: 'proximo',
              child: Text(tr('Preparar el próximo san')),
            ),
        ],
        if (modoReal) PopupMenuItem<String>(value: 'reportar', child: Text(tr('Reportar un problema'))),
        if (modoReal && admin && sanesReales.estadoDe[san.id] == 'formando')
          PopupMenuItem<String>(
            value: 'borrar',
            child: Text(tr('Borrar este san'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
      ],
    );
  }
}
