import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../idioma.dart';
import '../../real/acciones_reales.dart';
import '../../real/sanes_reales.dart';
import '../../servidor/modo.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/piezas_telefono.dart' show radioTarjeta;
import '../../widgets/registro.dart' show ErrorConIcono;
import '../../widgets/seleccion.dart' show BotonesContador;

// 0.43.0: «Tú llevas N números» y la hoja «¿Cuántos números llevas tú?».

/// Si sale «Tú llevas…»: san por números que se está armando, ya estoy dentro y todavía no tengo fecha puesta.
bool puedeCambiarMisNumeros(San san) =>
    modoReal &&
    san.porNumeros &&
    sanesReales.estadoDe[san.id] == 'formando' &&
    !sanesReales.misInvitaciones.containsKey(san.id) &&
    san.numerosDe(yo) > 0 &&
    !(san.cobrosFijos ?? const <List<Cobro>>[]).any((List<Cobro> f) => f.any((Cobro c) => c.miembro == yo));

/// «semana», «quincena», «mes» (o «fecha», con fechas a la medida).
String periodoDeCobro(String? frecuencia, {bool aMedida = false}) =>
    aMedida ? tr('fecha') : (frecuencia == 'semanal' ? tr('semana') : (frecuencia == 'quincenal' ? tr('quincena') : tr('mes')));

String _periodo(San san) => periodoDeCobro(san.frecuencia, aMedida: san.aMedida);

int _fechasDe(San san) => san.numerosPorFecha <= 0 ? 0 : san.numeros ~/ san.numerosPorFecha;

/// La caja de borde redondeado de «¿Cuántos números llevas tú?».
class CajaTuLlevas extends StatelessWidget {
  const CajaTuLlevas({super.key, this.fondo, required this.child});

  final Color? fondo;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: fondo ?? context.col.tarjeta,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.col.borde),
        ),
        child: child,
      );
}

/// «Pagas cada mes» y «Cobras una vez» llevando [unidades]: la usan la hoja y el paso a paso de «Nuevo san».
class CuentasDeMisNumeros extends StatelessWidget {
  const CuentasDeMisNumeros(
      {super.key,
      required this.periodo,
      required this.unidades,
      required this.valorNumero,
      required this.escala,
      required this.fechas,
      required this.moneda});

  final String periodo;
  final int unidades;
  final int valorNumero;
  final int escala;
  final int fechas;
  final Moneda moneda;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    final int paga = unidades * valorNumero ~/ escala;
    Widget linea(String nombre, String valor) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: MergeSemantics(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 4,
              children: <Widget>[
                Text(nombre, style: t.textTheme.bodyLarge!.copyWith(color: k.tintaSuave)),
                Text(valor, style: t.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );
    return CajaTuLlevas(
      fondo: Color.alphaBlend(k.primarioClaro.withValues(alpha: 0.5), k.tarjeta),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          linea(tr('Pagas cada {periodo}', {'periodo': periodo}), moneda.escribe(paga)),
          Divider(height: 1, thickness: 1, color: k.borde),
          linea(tr('Cobras una vez'), moneda.escribe(paga * fechas)),
        ],
      ),
    );
  }
}

/// La fila «Tú llevas 1 número · Pagas… · cobras… · Cambiar».
class FilaTuLlevas extends StatelessWidget {
  const FilaTuLlevas({super.key, required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    final TextTheme tt = Theme.of(context).textTheme;
    final int mios = san.numerosDe(yo);
    final int paga = san.cuotaDeUnidades(mios);
    final String pagas = tr('Pagas {dinero} cada {periodo}', {'dinero': san.dinero(paga), 'periodo': _periodo(san)});
    final String cobras = tr('cobras {dinero}', {'dinero': san.dinero(paga * _fechasDe(san))});
    // La cifra nunca queda sola: va pegada a la palabra de antes (y el «·» a la primera mitad); lo demás se parte por
    // los espacios, que en otros idiomas la mitad entera no cabe en un renglón.
    String conCifraPegada(String t, String dinero) => t.replaceAll(' $dinero', '\u00A0$dinero');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(tr('Tú llevas {cantidadTexto}', {'cantidadTexto': cantidadTexto(mios, san.escala)}),
                      style: TextStyle(
                          fontFamily: familiaLetra, fontSize: 15.5, height: 1.3, fontWeight: FontWeight.w700, color: k.tinta)),
                  const SizedBox(height: 2),
                  Text('${conCifraPegada(pagas, san.dinero(paga))}\u00A0· ${conCifraPegada(cobras, san.dinero(paga * _fechasDe(san)))}',
                      semanticsLabel: '$pagas · $cobras',
                      style: tt.bodyMedium!.copyWith(color: k.tintaSuave)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(onPressed: () => hojaMisNumeros(context, san), child: Text(tr('Cambiar'))),
        ],
      ),
    );
  }
}

/// La tarjeta de quien no organiza (y la de computadora): la misma forma que «Para empezar…», solo con la fila.
class TarjetaTuLlevas extends StatelessWidget {
  const TarjetaTuLlevas({super.key, required this.san});

  final San san;

  @override
  Widget build(BuildContext context) {
    final ColoresMiSan k = context.col;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Material(
        color: k.tarjeta,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radioTarjeta),
          side: BorderSide(color: k.borde),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
          child: FilaTuLlevas(san: san),
        ),
      ),
    );
  }
}

Future<void> hojaMisNumeros(BuildContext context, San san) async {
  final int? quedo = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext h) => _HojaMisNumeros(san: san),
  );
  if (quedo != null && context.mounted) avisar(context, tr('Listo: ahora llevas {cantidadTexto}.', {'cantidadTexto': cantidadTexto(quedo, san.escala)}));
}

class _HojaMisNumeros extends StatefulWidget {
  const _HojaMisNumeros({required this.san});

  final San san;

  @override
  State<_HojaMisNumeros> createState() => _EstadoHojaMisNumeros();
}

class _EstadoHojaMisNumeros extends State<_HojaMisNumeros> {
  late final int _tenia = widget.san.numerosDe(yo);
  late int _unidades = _tenia;
  bool _guardando = false;
  String? _error;

  San get _san => widget.san;

  /// El máximo por persona: el menor entre el tope y lo que se cobra en una fecha.
  int get _tope => _san.topeNumeros < _san.numerosPorFecha ? _san.topeNumeros : _san.numerosPorFecha;

  int get _libres {
    final int l = _san.numeros - _san.totalNumeros;
    return l < 0 ? 0 : l;
  }

  /// Lo más que puedo llevar: el tope, sin pasar de lo mío más lo que queda.
  int get _maximo => _tope < _tenia + _libres ? _tope : _tenia + _libres;

  /// Lo menos: 1 número (½ si el san admite medios).
  static const int _minimo = 1;

  Future<void> _guardar() async {
    if (_guardando) return;
    if (_unidades == _tenia) {
      cerrarUnaVez(context);
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await cambiarMisNumerosReal(_san.id, _unidades, _san.escala);
      if (mounted) cerrarUnaVez(context, _unidades);
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.sesionVencida ? null : e.mensaje;
      });
    } catch (_) {
      // Sin conexión o sin respuesta: los botones vuelven a servir.
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = tr('No pudimos guardar. Revisa tu conexión e inténtalo de nuevo.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    final int escala = _san.escala;
    final int menos = anteriorCantidad(_unidades, escala);
    final int mas = siguienteCantidad(_unidades, escala);
    final String libres = _libres == 0
        ? tr('no quedan libres')
        : '${_libres <= escala ? tr('queda') : tr('quedan')} ${cantidadSola(_libres, escala)} '
            '${_libres <= escala ? tr('libre') : tr('libres')}';

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(header: true, child: Text(tr('¿Cuántos números llevas tú?'), style: t.textTheme.titleLarge)),
          const SizedBox(height: 4),
          Text(tr('Puedes cambiarlo mientras no se haya hecho la rifa.'),
              style: t.textTheme.bodyMedium!.copyWith(color: k.tintaSuave)),
          const SizedBox(height: 16),
          CajaTuLlevas(
            child: BotonesContador(
              texto: cantidadCorta(_unidades, escala),
              escala: escala,
              unidad: _unidades <= escala ? tr('número') : tr('números'),
              tooltipMenos: tr('Uno menos'),
              tooltipMas: tr('Uno más'),
              alMenos: _unidades > _minimo && menos >= _minimo ? () => setState(() => _unidades = menos) : null,
              alMas: mas <= _maximo ? () => setState(() => _unidades = mas) : null,
            ),
          ),
          const SizedBox(height: 12),
          CuentasDeMisNumeros(
            moneda: _san.moneda,
            periodo: _periodo(_san),
            unidades: _unidades,
            valorNumero: _san.valorNumero,
            escala: escala,
            fechas: _fechasDe(_san),
          ),
          const SizedBox(height: 10),
          Text(tr('Máximo {cantidadSola} por persona · {libres}.', {'cantidadSola': cantidadSola(_tope, escala), 'libres': libres}),
              style: t.textTheme.bodySmall!.copyWith(color: k.tintaSuave)),
          if (_error != null) ...<Widget>[const SizedBox(height: 8), ErrorConIcono(_error!)],
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: _guardando ? null : () => cerrarUnaVez(context),
                  child: Text(tr('Cancelar')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(onPressed: _guardando ? null : _guardar, child: Text(tr('Guardar'))),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
