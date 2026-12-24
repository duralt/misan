part of '../../datos.dart';

/* tr() llega por las importaciones de ../../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// El historial de cuotas de una persona.
extension _HistorialDelEstado on EstadoApp {
  /// Lo que hace [EstadoApp.historialDe].
  List<CuotaHistorial> _historialDe(San san, Miembro m) {
    if (san.porNumeros) return _historialNumeros(san, m);
    if (san.seRifa && san.turnos.isEmpty) return _historialRifa(san, m);
    final bool semanal = san.frecuencia == 'semanal';
    final List<Turno> turnos = san.turnos.where((Turno t) => t.numero <= san.proximo).toList();
    // Días antes de la fecha en que se suele confirmar.
    final int antes = semanal ? 0 : 4;
    final Set<int> tarde = <int>{
      if (san.id == 'oficina' && m == Gente.junior) 2,
      if (san.id == 'oficina' && m == Gente.pedro) 3,
    };
    final List<CuotaHistorial> filas = <CuotaHistorial>[];
    for (int i = 0; i < turnos.length; i++) {
      final Turno t = turnos[i];
      final bool ultima = i == turnos.length - 1;
      final Miembro recibe = t.miembro;
      final String quien = recibe == yo ? 'tú' : recibe.corto; // idiomas: no
      if (recibe == m) {
        filas.add(CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.propia));
        continue;
      }
      if (ultima) {
        filas.add(_filaActual(san, t, m, quien));
        continue;
      }
      final RegistroPago? p = pagoEn(san, i, m, recibe);
      if (p == null ||
          (p.cubierta && !p.devuelta) ||
          p.estado == EstadoMovimiento.noLlego ||
          p.estado == EstadoMovimiento.pideOtro) {
        filas.add(CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.atrasado, conAtraso: true));
        continue;
      }
      if (p.estado == EstadoMovimiento.enviado) {
        filas.add(CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.porConfirmar, conCaptura: p.comprobante));
        continue;
      }
      final DateTime dia = fechaDe(t.fecha).subtract(Duration(days: antes));
      filas.add(CuotaHistorial(
        fecha: t.fecha,
        estado: EstadoCuota.confirmado,
        conAtraso: tarde.contains(i),
        confirmo: quien,
        confirmadoEn: '${fechaSinDia(dia)} ${EstadoApp._horas[(i + m.nombre.length) % EstadoApp._horas.length]}',
        conCaptura: true,
      ));
    }
    return filas.reversed.toList();
  }

  /// La fila de una entrega ya pasada en los sanes por números y que se rifan, según el libro.
  CuotaHistorial _filaPasada(San san, int i, Miembro m, String fecha, Miembro recibe, DateTime dia) {
    final RegistroPago? p = _pagoSuyo(san, i, m);
    if (p == null || p.estado == EstadoMovimiento.noLlego || p.estado == EstadoMovimiento.pideOtro) {
      return CuotaHistorial(fecha: fecha, estado: EstadoCuota.atrasado, conAtraso: true);
    }
    if (p.estado == EstadoMovimiento.enviado) {
      return CuotaHistorial(fecha: fecha, estado: EstadoCuota.porConfirmar, conCaptura: p.comprobante);
    }
    return CuotaHistorial(
      fecha: fecha,
      estado: EstadoCuota.confirmado,
      confirmo: recibe == yo ? 'tú' : recibe.corto, // idiomas: no
      confirmadoEn: tr('{fechaSinDia} 10:05 a. m.', {'fechaSinDia': fechaSinDia(dia)}),
      conCaptura: true,
    );
  }

  /// Historial de [m] en un san que se rifa en cada entrega (no tiene turnos): una fila por entrega
  /// hecha, y la entrega en curso con lo que «Confirmar pagos» haya marcado (confirmado o «no llegó»).
  List<CuotaHistorial> _historialRifa(San san, Miembro m) {
    final List<DateTime> fechas = san.fechasCobro;
    if (fechas.isEmpty) return <CuotaHistorial>[];
    final List<Rifa> hechas = rifasDe(san);
    final int actual = hechas.length.clamp(0, fechas.length - 1);
    final Miembro recibe = san.organizadora;
    final List<CuotaHistorial> filas = <CuotaHistorial>[];
    for (int i = 0; i <= actual; i++) {
      final String fecha = fechaSinDia(fechas[i]);
      if (i < hechas.length) {
        if (hechas[i].salieron.any((Boleto b) => b.miembro == m)) {
          filas.add(CuotaHistorial(fecha: fecha, estado: EstadoCuota.propia));
        } else {
          filas.add(_filaPasada(san, i, m, fecha, recibe, fechas[i]));
        }
      } else {
        filas.add(_filaDeRevision(san, m, fecha) ??
            CuotaHistorial(fecha: fecha, estado: EstadoCuota.pendiente));
      }
    }
    return filas.reversed.toList();
  }

  List<CuotaHistorial> _historialNumeros(San san, Miembro m) {
    final List<DateTime> fechas = san.fechasCobro;
    final List<List<Cobro>> cobros = san.cobros;
    // En el san que se rifa la entrega en curso es la que sigue a las rifas ya hechas: es donde
    // «Confirmar pagos» deja lo confirmado y lo que «no llegó».
    final int prox = san.seRifa && fechas.isNotEmpty
        ? rifasDe(san).length.clamp(0, fechas.length - 1)
        : san.proximaFecha;
    final List<CuotaHistorial> filas = <CuotaHistorial>[];
    final DateTime hoyApp = sinTerminar.hoy;
    // Hasta la próxima fecha, y las que el reloj de la app ya pasó.
    for (int i = 0; i < fechas.length && (i <= prox || !fechas[i].isAfter(hoyApp)); i++) {
      final String fecha = fechaSinDia(fechas[i]);
      if (cobros[i].any((Cobro c) => c.miembro == m)) {
        filas.add(CuotaHistorial(fecha: fecha, estado: EstadoCuota.propia));
        continue;
      }
      if (i < prox) {
        filas.add(_filaPasada(san, i, m, fecha, cobros[i].first.miembro, fechas[i]));
      } else {
        // Solo la próxima fecha tiene lo confirmado en «Confirmar pagos»; las que el reloj ya pasó
        // después de ella siguen sin confirmar.
        filas.add((i == prox ? _filaDeRevision(san, m, fecha) : null) ??
            CuotaHistorial(fecha: fecha, estado: EstadoCuota.pendiente));
      }
    }
    return filas.reversed.toList();
  }

  /// La fila de la entrega en curso de un san de turnos: la misma que sale en Cuotas.
  CuotaHistorial _filaActual(San san, Turno t, Miembro m, String quien) {
    CuotaMiembro? c;
    for (final CuotaMiembro q in cuotasDe(san)) {
      if (q.miembro.clave == m.clave) c = q;
    }
    if (c == null) return CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.pendiente);
    if (c.estado == EstadoCuota.confirmado) {
      final String d = c.detalle;
      final bool deMuestra = d.startsWith('Confirmado el ');
      // Lo confirmas tú en «Confirmar pagos»; tu propio pago lo confirma quien cobra.
      final bool porTi = m != yo;
      final String cuando = deMuestra
          ? '${d.substring(14)} ${EstadoApp._horas[(m.nombre.length + 3) % EstadoApp._horas.length]}'
          : '${fechaSinDia(hoy)} ${porTi ? '10:05 a. m.' : '10:20 a. m.'}';
      return CuotaHistorial(
        fecha: t.fecha,
        estado: EstadoCuota.confirmado,
        confirmo: quien,
        confirmadoEn: cuando,
        conCaptura: true,
        deRevision: !deMuestra && porTi,
      );
    }
    if (c.estado == EstadoCuota.propia) return CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.propia);
    if (c.estado == EstadoCuota.atrasado) {
      return CuotaHistorial(fecha: t.fecha, estado: EstadoCuota.atrasado, conAtraso: true);
    }
    return CuotaHistorial(fecha: t.fecha, estado: c.estado, conCaptura: c.estado != EstadoCuota.pendiente);
  }
}
