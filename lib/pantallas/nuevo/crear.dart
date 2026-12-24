part of '../nuevo.dart';

/* tr() llega por las importaciones de ../nuevo.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// «Crear san»: armar lo respondido, crearlo (en el servidor o en la maqueta) y abrir lo que sigue.
extension _CrearNuevoSan on _EstadoPantallaNuevoSan {
  Future<void> _crearReal(SanNuevo san) async {
    if (_creando) return;
    _redibujar(() {
      _creando = true;
      _errorReal = null;
    });
    final NavigatorState nav = Navigator.of(context);
    String? id;
    try {
      final Set<String>? antes = _sanesAntes;
      if (antes != null) {
        // Un intento anterior no respondió: ¿sí llegó al servidor?
        id = await sanCreadoSinRespuesta(antes, san.nombre);
      }
      if (id == null) {
        _sanesAntes ??= <String>{for (final San x in sanesTodos) x.id};
        id = await crearSanReal(san).timeout(const Duration(seconds: 20));
      }
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      _redibujar(() {
        _creando = false;
        _errorReal = san.aMedida && servidorSinAMedida(e) ? _EstadoPantallaNuevoSan.textoSinAMedida : e.mensaje;
      });
      return;
    } catch (_) {
      // Sin respuesta en 20 s, o la conexión falló: el botón vuelve a servir y dice qué pasó.
      if (!mounted) return;
      _redibujar(() {
        _creando = false;
        _errorReal = _EstadoPantallaNuevoSan._noCreo;
      });
      return;
    }
    _terminado = true;
    if (!mounted) return;
    try {
      await _despuesDeCrear(nav, id, san);
    } catch (_) {
      // El san ya existe: nunca se queda el botón apagado. Se abre con lo que haya.
      if (mounted) {
        nav.pushReplacementNamed('/san/$id');
        avisar(context, tr('Creamos tu san. Revisa su gente desde aquí.'));
      }
    }
  }

  Future<void> _despuesDeCrear(NavigatorState nav, String id, SanNuevo san) async {
    final DatosExcel? ex = _excel;
    if (ex != null) {
      // Desde Excel: Armar se abre con esa gente puesta (lo que no cupo se dice).
      final List<String> avisos = <String>[];
      Armado? a;
      try {
        a = armadoDeExcel(id, ex, avisos, aMano: san.orden != OrdenSan.sorteo, fechas: san.fechasAMedida);
      } catch (_) {
        a = null;
      }
      if (a == null) {
        // Todavía no llegó el san a lo leído: se vuelve a leer una vez.
        try {
          await recargarTrasGuardar().timeout(const Duration(seconds: 10));
        } catch (_) {}
        try {
          a = armadoDeExcel(id, ex, avisos, aMano: san.orden != OrdenSan.sorteo, fechas: san.fechasAMedida);
        } catch (_) {
          a = null;
        }
      }
      if (a != null) {
        sanesReales.armadoPendiente[id] = a;
        final bool sorteo = san.orden == OrdenSan.sorteo;
        final String? falta = avisos.isNotEmpty ? avisos.join(' ') : faltaParaCerrarArmado(a, sorteo);
        if (falta == null) {
          // Armado completo: se hace «Listo» aquí mismo y se aterriza en «Invitaciones».
          try {
            await armarSanReal(id, a, soloPedidos: sorteo, cupoAnterior: sanPorId(id)?.numeros);
            sanesReales.armadoPendiente.remove(id);
            List<PorInvitar> porInvitar = const <PorInvitar>[];
            try {
              porInvitar = await porInvitarDelSan(id);
            } on ErrorDeServidor {
              // Sin la lista no se abre «Invitaciones»: el san queda con sus personas.
            }
            if (!mounted) return;
            nav.pushReplacementNamed('/san/$id');
            if (porInvitar.isNotEmpty) {
              nav.pushNamed('/invitaciones/$id');
              avisar(context, tr('Tu san quedó creado con {personas} personas. Mándale a cada una su invitación.', {'personas': a.personas.length}));
            } else {
              avisar(context, tr('Tu san quedó creado con {personas} personas.', {'personas': a.personas.length}));
            }
            return;
          } on ErrorDeServidor catch (e) {
            sanesReales.franjaArmar[id] = tr('{mensaje} Resuélvelo y toca “Listo: enviar las invitaciones”.', {'mensaje': e.mensaje});
          }
        } else if (avisos.isNotEmpty) {
          sanesReales.franjaArmar[id] = tr('{falta} Revísalo y toca “Listo: enviar las invitaciones”.', {'falta': falta});
        } else {
          sanesReales.franjaArmar[id] = tr('{falta} Resuélvelo y toca “Listo: enviar las invitaciones”.', {'falta': falta});
        }
        nav.pushReplacementNamed('/armar', arguments: sanPorId(id));
        return;
      }
      // No se pudo poner la gente de la lista: se dice, y se abre Armar vacío (nunca «Invita con el enlace»).
      sanesReales.franjaArmar[id] =
          tr('Creamos el san, pero no pudimos poner a la gente de tu lista. Agrégala desde aquí y toca “Listo: enviar las invitaciones”.');
      nav.pushReplacementNamed('/armar', arguments: sanPorId(id));
      return;
    }
    // Por números (lo reparte quien organiza) y cuota igual: a poner la gente y las fechas.
    if (san.orden != OrdenSan.rifaCadaEntrega &&
        (!san.porNumeros || san.asignaNumeros == AsignaNumeros.organizadora)) {
      // Primero se elige cómo llenarlo: con un enlace o agregando a mano.
      nav.pushReplacementNamed('/llenar', arguments: sanPorId(id));
    } else {
      nav.pushReplacementNamed('/san/$id');
    }
  }

  /// «Crear san»: arma lo que se creará con las respuestas y lo crea.
  SanNuevo _construirSan() => SanNuevo(
      nombre: _nombre.text.trim(),
      cuota: _porNumeros ? _valorNumero : _cuotaValor,
      moneda: _moneda,
      participantes: _cantidad,
      calendario: _calendario,
      primerPago: _primerPago,
      organiza: yo,
      orden: _ordenUsado,
      cuandoRifa: _cuando,
      diasAntesRifa: _diasAntes,
      entranSolos: _entranSolos,
      gracia: _gracia,
      codigo: _codigo,
      modalidad: _modalidad,
      pagoVia: _via,
      gananciaPct: _gananciaOn ? _gananciaPct : 0,
      dentro: widget.dentro,
      topeNumeros: _porNumeros ? _topeUsado * (_medios ? 2 : 1) : 1,
      sinTope: _porNumeros && _sinTope,
      numerosPorFecha: _porNumeros ? _porFecha * (_medios ? 2 : 1) : 1,
      asignaNumeros: _asigna,
      medios: _porNumeros && _medios,
      topePersonas: modoReal && _porNumeros ? _topePersonas : null,
      fechasAMedida: _medida,
      migrar: _migrar && modoReal,
      pideFecha: _pideFecha && _preguntaOrdenNumeros && !_aMano,
      misUnidades: _ofreceLlevo ? _llevo : null,
    );

  void _crear() {
    if (!_puedeCrear || _creando) return;
    final SanNuevo san = _construirSan();
    if (modoReal) {
      _crearReal(san);
      return;
    }
    _terminado = true;
    if (_porNumeros && _asigna == AsignaNumeros.organizadora) {
      // Sigue como «sin terminar»: ahora lo guarda /armar, con el san en formación.
      final SinTerminar st = sinTerminar.de('nuevo-$_codigo') ??
          SinTerminar(id: 'nuevo-$_codigo', origen: OrigenSinTerminar.nuevo, tocado: sinTerminar.hoy);
      st.nombre = san.nombre;
      st.paso = 99;
      st.campos = _campos();
      st.sanNuevo = sanNuevoAJson(san);
      sinTerminar.guardar(st);
      Navigator.of(context).pushReplacementNamed('/armar', arguments: sanEnFormacion(san));
      return;
    }
    sinTerminar.borrar('nuevo-$_codigo');
    Navigator.of(context).pushReplacementNamed('/invitar', arguments: san);
  }

  /// Crea el san desde una plantilla: con «La organizadora» abre /asignar; si no, /invitar.
  void _usarPlantilla(PlantillaSan p) {
    // Crear el san desde una plantilla también termina este borrador.
    _terminado = true;
    sinTerminar.borrar('nuevo-$_codigo');
    if (p.porNumeros && p.asigna == AsignaNumeros.organizadora) {
      Navigator.of(context)
          .pushReplacementNamed('/armar', arguments: estado.sanDesdePlantilla(p));
    } else {
      Navigator.of(context)
          .pushReplacementNamed('/invitar', arguments: estado.invitacionDesdePlantilla(p));
    }
  }
}
