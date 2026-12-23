import 'dart:async';

import 'package:flutter/material.dart';

import '../../datos.dart';
import '../../real/acciones_reales.dart';
import '../../real/personas_san.dart' show textoVanEnInvitacion;
import '../../real/sanes_reales.dart' show frecuenciaDe, personaCargada, sanesReales;
import '../../real/sesion_real.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/selector_moneda.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/caja_eleccion.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/grupo.dart';
import '../../widgets/iconos.dart';
import '../../widgets/registro.dart' show CabezaRegistro, ErrorConIcono;
import '../../widgets/seleccion.dart' show BotonesContador;
import 'celular_obligatorio.dart';
import '../importar.dart' show verFechasAMedida;

/// «semana», «quincena» o «mes».
String _cada(String f) =>
    f == 'semanal' ? 'semana' : (f == 'quincenal' ? 'quincena' : (f == frecuenciaAMedida ? 'fecha' : 'mes'));

String _frecuenciaTexto(String f) {
  switch (f) {
    case 'semanal':
      return 'semanal';
    case 'quincenal':
      return 'quincenal';
    case frecuenciaAMedida:
      return 'en fechas a la medida';
    default:
      return 'mensual';
  }
}

/// Primera palabra del nombre, en minúsculas, sin tildes ni signos («Pedro R.» → «pedro»). Vacía si no hay.
String _primerNombre(String? texto) {
  const String con = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const String sin = 'aaaaaeeeeiiiiooooouuuunc';
  final StringBuffer b = StringBuffer();
  for (final int r in (texto ?? '').toLowerCase().runes) {
    final String c = String.fromCharCode(r);
    final int i = con.indexOf(c);
    b.write(i >= 0 ? sin[i] : c);
  }
  final List<String> palabras = b
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .split(' ')
      .where((String w) => w.isNotEmpty)
      .toList();
  return palabras.isEmpty ? '' : palabras.first;
}

/// Verdadero si la invitación y la cuenta son de la misma persona: la primera palabra de los dos nombres es
/// igual (sin mayúsculas, tildes ni signos). Si falta uno de los nombres, también: no se pregunta nada.
bool nombresCoinciden(String? invitado, String? cuenta) {
  final String a = _primerNombre(invitado);
  final String b = _primerNombre(cuenta);
  return a.isEmpty || b.isEmpty || a == b;
}

/// La página del enlace de invitación (/u/<clave>) en el modo real. Se ve sin sesión (con
/// `ver_invitacion`); para unirse hay que entrar, y después de entrar se vuelve aquí.
class PantallaInvitacionReal extends StatefulWidget {
  const PantallaInvitacionReal({super.key, required this.clave});

  final String clave;

  @override
  State<PantallaInvitacionReal> createState() => _EstadoInvitacionReal();
}

class _EstadoInvitacionReal extends State<PantallaInvitacionReal> {
  bool _cargando = true;
  bool _uniendo = false;
  String? _error;
  InvitacionReal? _inv;
  int _unidades = 1;

  /// Con sesión, después de «Aceptar invitación»: «¿Estás de acuerdo?» (y cuántos números).
  bool _confirmando = false;
  final ScrollController _lista = ScrollController();

  /// «Sí, entrar» queda apagado ~600 ms: un segundo toque rápido no entra sin leer.
  bool _sePuedeEntrar = false;
  Timer? _espera;

  /// 0.42.0: lo que responde `fechas_para_pedir` (solo por números); nulo si no aplica.
  FechasParaPedir? _fechas;

  /// En «¿Cuándo prefieres cobrar?» (paso 2), y la fecha que prefiere (nulo: «Me da igual»).
  bool _paso2 = false;
  int? _prefiere;

  bool get _pregunta => _fechas?.pregunta ?? false;

  /// Las cantidades que se pueden elegir según `fechas_para_pedir`; nulo si no hay lista.
  List<int>? get _opciones => _fechas?.opciones;

  /// El botón principal queda apagado un momento: un segundo toque rápido no sigue sin leer.
  void _bloquearUnMomento() {
    _sePuedeEntrar = false;
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _sePuedeEntrar = true);
    });
  }

  @override
  void dispose() {
    _espera?.cancel();
    _lista.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final InvitacionReal? inv = await verInvitacionReal(widget.clave);
      final FechasParaPedir? fechas =
          inv == null || !inv.porNumeros ? null : await fechasParaPedirReal(inv.clave, inv.escala);
      if (!mounted) return;
      setState(() {
        _inv = inv;
        _fechas = fechas;
        if (inv != null) {
          // En un san de medios donde lo más que se puede llevar es menos de 1 número (tope o lugares de ½), se
          // empieza en ese máximo; si no, en 1 número, como siempre.
          final int tope = inv.tope ?? inv.libres;
          final int maximo = inv.libres < tope ? inv.libres : tope;
          _unidades = maximo >= 1 && maximo < inv.escala ? maximo : inv.escala;
          _ajustarCantidad(inv);
        }
        _cargando = false;
      });
      // Una invitación abierta y sin terminar se recuerda (solo su código) para «Tienes una
      // invitación pendiente» en Inicio.
      if (inv != null && !_cerrado(inv) && inv.libres > 0) guardarInvitacion(widget.clave);
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.mensaje;
        _cargando = false;
      });
    }
  }

  /// La cantidad elegida tiene que ser una de [_opciones]: si no, 1 número o lo más cercano por debajo.
  void _ajustarCantidad(InvitacionReal inv) {
    final List<int>? op = _opciones;
    if (op == null || op.contains(_unidades)) return;
    final List<int> menores = <int>[for (final int x in op) if (x < _unidades) x];
    _unidades = op.contains(inv.escala) ? inv.escala : (menores.isEmpty ? op.first : menores.last);
  }

  /// La cantidad anterior que se puede llevar (nulo si no hay).
  int? _menos(InvitacionReal inv) {
    final List<int>? op = _opciones;
    if (op != null) {
      final List<int> m = <int>[for (final int x in op) if (x < _unidades) x];
      return m.isEmpty ? null : m.last;
    }
    final int a = anteriorCantidad(_unidades, inv.escala);
    return a >= 1 ? a : null;
  }

  /// La siguiente cantidad que se puede llevar (nulo si no hay).
  int? _mas(InvitacionReal inv, int maximo) {
    final List<int>? op = _opciones;
    if (op != null) {
      final List<int> m = <int>[for (final int x in op) if (x > _unidades && x <= maximo) x];
      return m.isEmpty ? null : m.first;
    }
    final int s = siguienteCantidad(_unidades, inv.escala);
    return s <= maximo ? s : null;
  }

  /// «+» cuando lo que frena es lo que queda (y no el tope por persona): se ofrece tomar eso.
  bool _pideMasDeLoQueQueda(InvitacionReal inv) {
    final int s = siguienteCantidad(_unidades, inv.escala);
    final int? porPersona = inv.tope ?? inv.numerosPorFecha;
    return s > inv.libres &&
        porPersona != null &&
        s <= porPersona &&
        (_opciones == null || _opciones!.contains(inv.libres));
  }

  /// «Solo quedan 2, ¿los tomas?». Verdadero si dice que sí (y queda esa cantidad elegida).
  Future<bool> _tomarLoQueQueda(InvitacionReal inv, int quedan) async {
    final bool uno = quedan <= inv.escala;
    final String cuanto = cantidadSola(quedan, inv.escala);
    final bool? si = await showDialog<bool>(
      context: context,
      builder: (BuildContext d) => AlertDialog(
        content: Text(uno ? 'Solo queda $cuanto, ¿lo tomas?' : 'Solo quedan $cuanto, ¿los tomas?'),
        actions: <Widget>[
          TextButton(onPressed: () => cerrarUnaVez(d, false), child: const Text('No')),
          FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(uno ? 'Sí, lo tomo' : 'Sí, los tomo')),
        ],
      ),
    );
    if (si != true || !mounted) return false;
    setState(() => _unidades = quedan);
    return true;
  }

  /// Lo que dice «Solo queda(n) N número(s)», en unidades; nulo si el mensaje es otro.
  int? _quedanSegun(String mensaje, int escala) {
    final RegExpMatch? m = RegExp(r'^Solo quedan? (½|\d+(?:[.,]\d+)?)').firstMatch(mensaje);
    final double? n = m == null
        ? null
        : (m.group(1) == '½' ? 0.5 : double.tryParse(m.group(1)!.replaceAll(',', '.')));
    return n == null ? null : (n * escala).round();
  }

  /// Vuelve a leer la invitación sin la rueda de carga (cambió lo que queda).
  Future<void> _releer() async {
    try {
      final InvitacionReal? inv = await verInvitacionReal(widget.clave);
      if (inv == null) return;
      final FechasParaPedir? fechas = !inv.porNumeros ? null : await fechasParaPedirReal(inv.clave, inv.escala);
      if (!mounted) return;
      setState(() {
        _inv = inv;
        _fechas = fechas;
      });
    } on ErrorDeServidor {
      // Se queda lo que había.
    }
  }

  /// Después de entrar, la fecha preferida. Si no se pudo guardar, ya está dentro: se dice aparte.
  Future<String?> _guardarPreferida(String? sanId) async {
    final int? n = _prefiere;
    if (!_paso2 || n == null || sanId == null) return null;
    try {
      await decirFechaReal(sanId, n);
      return null;
    } on ErrorDeServidor catch (e) {
      return e.mensaje;
    }
  }

  Future<void> _unirme() async {
    final InvitacionReal? inv = _inv;
    if (inv == null || _uniendo) return;
    final NavigatorState nav = Navigator.of(context);
    if (sesionReal.actual == null) {
      // Al entrar (o crear la cuenta), la app vuelve sola a esta invitación.
      invitacionPendiente = widget.clave;
      guardarInvitacion(widget.clave);
      nav.pushNamed('/entrar');
      return;
    }
    // Para entrar a un san hace falta el celular propio: si no lo hay, se pide antes.
    if (!await _conCelular() || !mounted) return;
    if (!_confirmando) {
      setState(() {
        _confirmando = true;
        _bloquearUnMomento();
      });
      // La pregunta sale arriba: si la persona había bajado, la lista vuelve al principio.
      if (_lista.hasClients) _lista.jumpTo(0);
      return;
    }
    if (!_sePuedeEntrar) return;
    if (_pregunta && !_paso2) {
      setState(() {
        _paso2 = true;
        _prefiere = null;
        _error = null;
        _bloquearUnMomento();
      });
      return;
    }
    setState(() {
      _uniendo = true;
      _error = null;
    });
    try {
      final String? id = await unirseReal(inv.clave, inv.porNumeros ? _unidades : 1, inv.porNumeros ? inv.escala : 1);
      guardarInvitacion(null);
      final String? falloFecha = await _guardarPreferida(id);
      if (!mounted) return;
      nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> _) => false);
      if (id != null) nav.pushNamed('/san/$id');
      avisar(context, falloFecha == null ? 'Ya estás en ${inv.nombre}.' : 'Ya estás en ${inv.nombre}. $falloFecha');
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      final int? quedan = inv.porNumeros ? _quedanSegun(e.original, inv.escala) : null;
      if (quedan != null && quedan > 0 && quedan < _unidades) {
        await _releer();
        if (!mounted) return;
        setState(() => _uniendo = false);
        if (_opciones == null || _opciones!.contains(quedan)) {
          if (await _tomarLoQueQueda(inv, quedan) && mounted) await _unirme();
          return;
        }
      }
      setState(() {
        _uniendo = false;
        _paso2 = false;
        _error = e.sesionVencida ? null : e.mensaje;
      });
    }
  }

  bool _pidiendoCelular = false;

  /// Pide el celular si falta (una sola vez a la vez, aunque se toque dos veces). Falso: no seguir.
  Future<bool> _conCelular() async {
    if (_pidiendoCelular) return false;
    _pidiendoCelular = true;
    try {
      // La hoja lleva el nombre de la cuenta: si aún no está cargada (enlace abierto en frío), se lee primero.
      await personaCargada();
      if (!mounted) return false;
      return await asegurarCelularReal(context);
    } finally {
      _pidiendoCelular = false;
    }
  }

  /// Invitación personal a nombre de otra persona: «¿Eres …?» antes de pedir el celular y de aceptar. Verdadero si
  /// puede seguir (los nombres coinciden, falta alguno, o dijo «Sí, soy yo»). Mismo candado que el celular:
  /// un segundo toque en «Aceptar» no abre otro diálogo.
  Future<bool> _esTuya(InvitacionReal inv) async {
    if (_pidiendoCelular) return false;
    final String crudo = (inv.paraNombre ?? '').trim();
    final String invitado = RegExp(r'^Invitación \d+$').hasMatch(crudo) ? '' : crudo;
    if (!inv.personal) return true;
    _pidiendoCelular = true;
    try {
      // Con el enlace abierto en frío la persona de la cuenta aún no está cargada: se espera (con el botón apagado).
      if (sanesReales.persona == null) {
        setState(() => _uniendo = true);
        await personaCargada();
        if (!mounted) return false;
        setState(() => _uniendo = false);
      }
      final String cuenta = (sanesReales.persona?.nombreCompleto ?? '').trim();
      if (nombresCoinciden(invitado, cuenta)) return true;
      final bool? si = await showDialog<bool>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          title: Text('¿Eres $invitado?'),
          content: Text('Esta invitación es para $invitado y tú entraste como $cuenta. '
              'Si no es tuya, no la aceptes: mándale el enlace a esa persona.'),
          actions: <Widget>[
            OutlinedButton(onPressed: () => cerrarUnaVez(d, false), child: const Text('No es mía')),
            FilledButton(onPressed: () => cerrarUnaVez(d, true), child: const Text('Sí, soy yo')),
          ],
        ),
      );
      return si == true;
    } finally {
      _pidiendoCelular = false;
    }
  }

  /// Invitación personal: «Aceptar» (`aceptar_invitacion`) o «No voy» (`rechazar_invitacion`).
  Future<void> _responder(bool acepta) async {
    final InvitacionReal? inv = _inv;
    if (inv == null || _uniendo) return;
    final NavigatorState nav = Navigator.of(context);
    if (sesionReal.actual == null) {
      invitacionPendiente = widget.clave;
      guardarInvitacion(widget.clave);
      nav.pushNamed('/entrar');
      return;
    }
    if (!acepta) {
      // «No voy» borra el turno y no se deshace: se confirma antes de llamar al servidor.
      final bool? seguro = await showDialog<bool>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          title: const Text('¿Seguro que no vas?'),
          content: const Text('Para entrar después tendrías que pedirle otro enlace a quien organiza.'),
          actions: <Widget>[
            TextButton(onPressed: () => cerrarUnaVez(d, false), child: const Text('Volver')),
            FilledButton(onPressed: () => cerrarUnaVez(d, true), child: const Text('Sí, no voy')),
          ],
        ),
      );
      if (seguro != true || !mounted) return;
    }
    if (acepta && !_paso2) {
      if (!await _esTuya(inv) || !mounted) return;
      if (!await _conCelular() || !mounted) return;
      if (_pregunta) {
        setState(() {
          _paso2 = true;
          _prefiere = null;
          _error = null;
          _bloquearUnMomento();
        });
        return;
      }
    }
    if (acepta && _paso2 && !_sePuedeEntrar) return;
    setState(() {
      _uniendo = true;
      _error = null;
    });
    try {
      guardarInvitacion(null);
      if (acepta) {
        final String? id = await aceptarInvitacionReal(widget.clave);
        final String? falloFecha = await _guardarPreferida(id);
        if (!mounted) return;
        nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> _) => false);
        if (id != null) nav.pushNamed('/san/$id');
        avisar(context, falloFecha == null ? 'Ya estás en ${inv.nombre}.' : 'Ya estás en ${inv.nombre}. $falloFecha');
      } else {
        await rechazarInvitacionReal(widget.clave);
        if (!mounted) return;
        nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> _) => false);
        avisar(context, 'Le avisamos a quien organiza que no vas.');
      }
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      setState(() {
        _uniendo = false;
        _paso2 = false;
        _error = e.sesionVencida ? null : e.mensaje;
      });
    }
  }

  /// «Ahora no»: la invitación queda guardada como pendiente (sale en Inicio).
  void _ahoraNo(bool haySesion) {
    final NavigatorState nav = Navigator.of(context);
    if (haySesion) {
      nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> _) => false);
    } else {
      nav.pushNamedAndRemoveUntil('/entrar', (Route<dynamic> _) => false);
    }
  }

  /// El san ya empezó o terminó y con este enlace ya no se entra. Una invitación personal con el san activo sí se
  /// responde: la base la deja para quien lleva quien organiza y para tomar el número de quien sale.
  bool _yaNoSeEntra(InvitacionReal inv) => inv.yaEmpezo && !(inv.personal && inv.estado == 'activo');

  /// Ya van todas las personas que caben (el servidor dice «Este san es de 3 personas y ya están completas»).
  bool _personasLlenas(InvitacionReal inv) =>
      inv.personas != null && inv.topePersonas != null && inv.personas! >= inv.topePersonas!;

  /// Un san lleno (sin lugares o sin cupo de personas) no deja entrar: solo el aviso y «Volver a Inicio» (F89).
  bool _lleno(InvitacionReal inv) => !inv.personal && !_cerrado(inv) && (inv.libres <= 0 || _personasLlenas(inv));

  /// Con la clave general de un san que no deja entrar solos no hay «Unirme».
  bool _cerrado(InvitacionReal inv) => !inv.personal && inv.entranSolos == false;

  /// Lo que cobra una vez quien entra por el enlace: lo que paga en cada fecha (sus números por el valor del número)
  /// por las fechas del san. [detalle] es la línea de abajo: en «por números», la cantidad por lo que cobra un número.
  /// Nulo si no se sabe.
  ({int total, String detalle})? _veCuantoCobra(InvitacionReal inv) {
    if (inv.personal) return null;
    int veces;
    if (inv.porNumeros) {
      final int? porFecha = inv.numerosPorFecha;
      if (porFecha == null || porFecha <= 0) return null;
      veces = inv.cupo * inv.escala ~/ porFecha;
    } else {
      veces = inv.cupo;
    }
    if (veces <= 0) return null;
    if (!inv.porNumeros) return (total: inv.cuota * veces, detalle: '$veces × ${inv.dinero(inv.cuota)}');
    return (
      total: inv.cuota * _unidades ~/ inv.escala * veces,
      detalle: '${cantidadTexto(_unidades, inv.escala)} × ${inv.dinero(inv.cuota * veces)}',
    );
  }

  /// Lo que paga por fecha quien recibe una invitación personal: sus números por el valor del número.
  int? _pagaPorFecha(InvitacionReal inv) =>
      inv.numeros == null ? null : inv.cuota * inv.numeros! ~/ inv.escala;

  /// Lo que recibe al cobrar: lo que paga por fecha por las fechas que hay (solo en «por números»).
  int? _recibeTotal(InvitacionReal inv) {
    final int? paga = _pagaPorFecha(inv);
    final int? porFecha = inv.numerosPorFecha;
    if (paga == null || !inv.porNumeros || porFecha == null || porFecha <= 0) return null;
    return paga * (inv.cupo * inv.escala ~/ porFecha);
  }

  String _textoOrden(OrdenSan o) {
    switch (o) {
      case OrdenSan.sorteo:
        return 'sorteo en la app';
      case OrdenSan.papelitos:
        return 'papelitos';
      case OrdenSan.acuerdo:
        return 'por acuerdo';
      case OrdenSan.rifaCadaEntrega:
        return 'se rifa en cada entrega';
    }
  }

  /// 0.34.0: «Son 10 fechas; la primera, jue 17 dic 2026.»
  String? _sonFechas(InvitacionReal inv) {
    if (!inv.aMedida) return null;
    final List<DateTime> f = inv.fechas;
    final DateTime? p = f.isNotEmpty ? f.first : inv.primeraFecha;
    if (p == null) return null;
    final int n = f.isNotEmpty ? f.length : inv.cupo * inv.escala ~/ ((inv.numerosPorFecha ?? 0) <= 0 ? 1 : inv.numerosPorFecha!);
    return 'Son $n fechas; la primera, ${fechaCorta(p)} ${p.year}.';
  }

  String _cuando(InvitacionReal inv) {
    if (_sonFechas(inv) != null) return _sonFechas(inv)!;
    final DateTime? d = inv.primeraFecha;
    if (inv.dias.isEmpty || d == null) return 'Se paga ${_frecuenciaTexto(inv.frecuencia)}';
    return frasePagoDelCalendario(Calendario(frecuenciaDe(inv.frecuencia), inv.dias), d);
  }

  /// Las fechas en que cobra quien recibe la invitación (0.33.0: `mis_fechas`; si no viene, `mi_fecha`).
  List<DateTime> _misFechas(InvitacionReal inv) =>
      inv.misFechas.isNotEmpty ? inv.misFechas : <DateTime>[if (inv.miFecha != null) inv.miFecha!];

  /// Cuántos turnos tiene: sus fechas, o (sin fechas todavía) sus números de lo que cobra una fecha en adelante.
  int _turnos(InvitacionReal inv) {
    if (inv.misFechas.length > 1) return inv.misFechas.length;
    final int? n = inv.numeros;
    final int? pf = inv.numerosPorFecha;
    if (n != null && pf != null && pf > 0 && n > pf) return (n + pf - 1) ~/ pf;
    return 1;
  }

  /// «Cobras RD$7,000 en cada turno (RD$14,000 en total)»; si los turnos no son iguales, el total y cuántos.
  String _cobrasEnTurnos(int total, int turnos, InvitacionReal inv) {
    final int? n = inv.numeros;
    if (n != null && n % turnos == 0 && total % turnos == 0) {
      return 'Cobras ${inv.dinero(total ~/ turnos)} en cada turno (${inv.dinero(total)} en total)';
    }
    return 'Cobras ${inv.dinero(total)} en total, en $turnos turnos';
  }

  /// «dom 17 ene 2027 y mié 17 mar 2027».
  String _juntarFechas(List<String> f) =>
      f.length <= 1 ? (f.isEmpty ? '' : f.first) : '${f.sublist(0, f.length - 1).join(', ')} y ${f.last}';

  /// 0.34.1: todas las fechas del san: las que manda el servidor (a la medida) o las del calendario. Vacía si no se sabe.
  List<DateTime> _fechasDelSan(InvitacionReal inv, int veces) {
    if (inv.fechas.isNotEmpty) return inv.fechas;
    final DateTime? d = inv.primeraFecha;
    if (inv.aMedida || inv.dias.isEmpty || d == null || veces <= 0) return const <DateTime>[];
    return fechasDePago(Calendario(frecuenciaDe(inv.frecuencia), inv.dias), d, veces);
  }

  bool _mismoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// «Pagas RD$2,000 cada mes, el día 17 (2 números × RD$1,000). Primera cuota: jueves 17 dic 2026.»; nulo si no
  /// se sabe el calendario. Con [cuotas] (0.34.1: en cuántas de las [fechasSan] fechas paga) dice cuántas veces
  /// paga y el total, y la primera cuota va aparte (ver [_grupoPersonal]).
  String? _lineaPago(InvitacionReal inv, int paga, {int? cuotas, int fechasSan = 0}) {
    if (cuotas != null && fechasSan > 0) {
      final String numeros = inv.numeros == null
          ? ''
          : ' (${cantidadTexto(inv.numeros!, inv.escala)} × ${inv.dinero(inv.cuota)})';
      final String total = '${inv.dinero(paga * cuotas)} en total';
      if (inv.aMedida) return 'Pagas ${inv.dinero(paga)} en $cuotas de las $fechasSan fechas$numeros: $total.';
      final DateTime? d = inv.primeraFecha;
      if (!inv.dias.isEmpty && d != null) {
        final (String cuando, DateTime primera) p =
            partesPagoDelCalendario(Calendario(frecuenciaDe(inv.frecuencia), inv.dias), d);
        return 'Pagas ${inv.dinero(paga)} ${p.$1}$numeros, en $cuotas de las $fechasSan fechas: $total.';
      }
    }
    if (inv.aMedida) {
      final String numeros = inv.numeros == null
          ? ''
          : ' (${cantidadTexto(inv.numeros!, inv.escala)} × ${inv.dinero(inv.cuota)})';
      final String? son = _sonFechas(inv);
      return 'Pagas ${inv.dinero(paga)} en cada fecha$numeros.${son == null ? '' : ' $son'}';
    }
    final DateTime? d = inv.primeraFecha;
    if (inv.dias.isEmpty || d == null) return null;
    final (String cuando, DateTime primera) p =
        partesPagoDelCalendario(Calendario(frecuenciaDe(inv.frecuencia), inv.dias), d);
    final String numeros = inv.numeros == null
        ? ''
        : ' (${cantidadTexto(inv.numeros!, inv.escala)} × ${inv.dinero(inv.cuota)})';
    return 'Pagas ${inv.dinero(paga)} ${p.$1}$numeros. Primera cuota: ${fechaCorta(p.$2)} ${p.$2.year}.';
  }

  /// Lo que le llega en un turno de [bruto]: menos su cuota [paga] y la comisión (la misma cuenta del san).
  int _netoDeTurno(InvitacionReal inv, int bruto, int paga) => bruto - paga - bruto * inv.gananciaPct ~/ 100;

  /// G6: la tarjeta de quien recibe una invitación personal, en este orden: lo que paga, lo que cobra,
  /// su fecha, cuántas personas son y quién organiza.
  Widget _grupoPersonal(InvitacionReal inv) {
    final int paga = _pagaPorFecha(inv) ?? inv.cuota;
    int veces = 0;
    if (inv.porNumeros) {
      final int? porFecha = inv.numerosPorFecha;
      if (porFecha != null && porFecha > 0) veces = inv.cupo * inv.escala ~/ porFecha;
    } else {
      veces = inv.cupo;
    }
    final int? personas = inv.topePersonas ?? (inv.porNumeros ? null : inv.cupo);
    final String quien = inv.organiza.isEmpty ? 'quien organiza' : inv.organiza;
    final int turnos = _turnos(inv);
    final List<DateTime> suyas = _misFechas(inv);
    final bool conFechas = suyas.isNotEmpty;
    final String? sinFecha = conFechas
        ? null
        : inv.orden == OrdenSan.sorteo
            ? 'Tu fecha sale por sorteo cuando todos acepten'
            : 'Tu fecha la pone $quien cuando termine de armar el san';
    final List<DateTime> fechasSan = conFechas ? _fechasDelSan(inv, veces) : const <DateTime>[];
    final int? cuotas = fechasSan.isEmpty
        ? null
        : fechasSan.where((DateTime f) => !suyas.any((DateTime x) => _mismoDia(x, f))).length;
    final DateTime? primeraCuota = fechasSan.isEmpty
        ? null
        : fechasSan.cast<DateTime?>().firstWhere((DateTime? f) => !suyas.any((DateTime x) => _mismoDia(x, f!)), orElse: () => null);
    final String? lineaPago = _lineaPago(inv, paga, cuotas: cuotas != null && cuotas >= 0 ? cuotas : null, fechasSan: fechasSan.length);
    final bool conCuotas = cuotas != null && cuotas >= 0 && lineaPago != null && fechasSan.isNotEmpty;
    final int total = paga * veces;
    final bool iguales = turnos > 0 && total % turnos == 0 && (inv.numeros == null || inv.numeros! % turnos == 0);
    final int porTurno = iguales ? total ~/ turnos : total;
    final int? neto = iguales ? _netoDeTurno(inv, porTurno, paga) : null;
    final List<String> fechasTexto = <String>[for (final DateTime d in suyas) '${fechaCorta(d)} ${d.year}'];
    final String frases = _juntarFechas(fechasTexto);
    final String cuandoNoMandas = turnos > 1 ? 'En esas $turnos fechas no mandas tu cuota' : 'Ese día no mandas tu cuota';
    final String cuandoNoPagas = turnos > 1 ? 'Esos días no pagas' : 'Ese día no pagas';
    final String? lineaNeto = !conFechas
        ? 'El día que cobras no mandas tu cuota: se descuenta.'
        : conCuotas
            ? (neto == null
                ? '$cuandoNoPagas: se descuenta tu cuota.'
                : '$cuandoNoPagas: ${inv.gananciaPct > 0 ? 'se descuenta también la comisión y ' : ''}te llegan ${inv.dinero(neto)}${turnos > 1 ? ' cada vez' : ''}.')
            : neto == null
                ? '$cuandoNoMandas: se descuenta.'
                : '$cuandoNoMandas: se descuenta${inv.gananciaPct > 0 ? ' junto con la comisión' : ''} y te llegan ${inv.dinero(neto)}${turnos > 1 ? ' cada vez' : ''}.';
    final String cobraTitulo = !conFechas
        ? (turnos > 1
            ? _cobrasEnTurnos(total, turnos, inv)
            : 'Cobras ${inv.dinero(total)} una vez ($veces × ${inv.dinero(paga)})')
        : turnos > 1
            ? (iguales
                ? 'Cobras $turnos veces, ${inv.dinero(porTurno)} cada vez: $frases.'
                : 'Cobras ${inv.dinero(total)} en total, en $turnos turnos: $frases.')
            : 'Cobras ${inv.dinero(total)} el $frases.';
    return Grupo(margen: const EdgeInsets.only(top: 16), sangria: 72, hijos: <Widget>[
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.cuota),
        titulo: lineaPago ?? 'Pagas ${inv.dinero(paga)} cada ${inv.frecuencia == 'semanal' ? _diaSemanaDe(inv) : _cada(inv.frecuencia)}',
        subtitulo: lineaPago == null
            ? _cuando(inv)
            : (conCuotas && primeraCuota != null ? 'Tu primera cuota: ${fechaCorta(primeraCuota)} ${primeraCuota.year}.' : null),
      ),
      if (veces > 0)
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.cuenta),
          titulo: cobraTitulo,
          subtitulo: lineaNeto,
        ),
      if (sinFecha != null) Fila(inicio: const CuadritoIcono(IconoMiSan.ronda), titulo: sinFecha),
      if (inv.aMedida && inv.fechas.isNotEmpty)
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.ronda),
          titulo: 'Ver las ${inv.fechas.length} fechas',
          alTocar: () => verFechasAMedida(context, inv.fechas,
              suyas: suyas,
              monto: iguales ? inv.dinero(porTurno) : null,
              puso: inv.organiza.isEmpty ? 'quien organiza' : inv.organiza),
        ),
      if (personas != null)
        Fila(inicio: const CuadritoIcono(IconoMiSan.gente), titulo: '$personas personas, contándote a ti'),
      if (inv.organiza.isNotEmpty)
        Fila(inicio: const CuadritoIcono(IconoMiSan.persona), titulo: 'Organiza ${inv.organiza}'),
    ]);
  }

  /// El servidor no mandó la moneda (el san ya empezó, igual que la cuota): sin importes, solo quién y cuántos.
  Widget _grupoSinImportes(InvitacionReal inv) {
    final int? personas = inv.topePersonas ?? (inv.porNumeros ? null : inv.cupo);
    return Grupo(margen: const EdgeInsets.only(top: 16), sangria: 72, hijos: <Widget>[
      if (inv.numeros != null)
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.persona),
          titulo: 'Tus números: ${cantidadTexto(inv.numeros!, inv.escala)}',
        ),
      if (personas != null && personas > 0)
        Fila(inicio: const CuadritoIcono(IconoMiSan.gente), titulo: '$personas personas, contándote a ti'),
      if (inv.organiza.isNotEmpty)
        Fila(inicio: const CuadritoIcono(IconoMiSan.persona), titulo: 'Organiza ${inv.organiza}'),
    ]);
  }

  String _diaSemanaDe(InvitacionReal inv) {
    final DateTime? d = inv.primeraFecha;
    if (inv.dias.isEmpty || d == null) return 'semana';
    return nombreDiaSemana(primeraFechaDelCalendario(Calendario(frecuenciaDe(inv.frecuencia), inv.dias), d).weekday).toLowerCase();
  }

  List<Widget> _detalle(BuildContext context, InvitacionReal inv) {
    final ThemeData t = Theme.of(context);
    // Lo más que se puede llevar: el tope por persona o lo que queda, lo menor.
    final int tope = inv.tope ?? inv.libres;
    final int maximo = (inv.libres < tope ? inv.libres : tope) < 1 ? 1 : (inv.libres < tope ? inv.libres : tope);
    // «Invitación 2» lo pone el servidor cuando nadie dijo para quién es: no se saluda por ese nombre.
    final String paraCrudo = (inv.paraNombre ?? '').trim();
    final String para = RegExp(r'^Invitación \d+$').hasMatch(paraCrudo) ? '' : paraCrudo;
    // F89: un san lleno no muestra cuentas ni botones de entrar: solo el aviso y «Volver a Inicio».
    final bool lleno = _lleno(inv);
    final bool llenoDePersonas = _personasLlenas(inv);
    final ({int total, String detalle})? cobra = _veCuantoCobra(inv);
    return <Widget>[
      Text(
        inv.porSalida && (inv.saleNombre ?? '').isNotEmpty
            ? 'Te proponen tomar el número de ${inv.saleNombre} en'
            : inv.personal && para.isNotEmpty
            ? '$para, te invitaron a'
            : (inv.organiza.isEmpty
                ? 'Te invitaron a formar parte de un san'
                : '${inv.organiza} te invita a su san'),
        style: t.textTheme.bodyLarge!.copyWith(color: t.colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 4),
      Semantics(header: true, child: Text(inv.nombre, style: t.textTheme.headlineSmall)),
      if (inv.moneda == Moneda.usd && !inv.sinImportes)
        const Padding(padding: EdgeInsets.only(top: 8), child: PastillaDolares()),
      // La pregunta y «¿Cuántos números quieres llevar?» van ARRIBA, antes de los datos del san: abajo quedaban
      // fuera de la vista y casi nadie bajaba a cambiar la cantidad.
      if (_confirmando && !inv.personal && !_cerrado(inv) && !lleno) ...<Widget>[
        const SizedBox(height: 16),
        Semantics(
          header: true,
          // Sin repetir quién invita ni el san: ya están justo arriba.
          child: Text('¿Estás de acuerdo?', style: t.textTheme.titleMedium),
        ),
        const SizedBox(height: 8),
        if (!inv.porNumeros && !inv.sinImportes)
          Text('Llevas 1 número: ${inv.dinero(inv.cuota)} cada ${_cada(inv.frecuencia)}.', style: t.textTheme.bodyLarge),
      ],
      if (_confirmando && !inv.sinImportes && inv.porNumeros && inv.libres > 0 && !_lleno(inv) && !inv.personal && !_cerrado(inv))
        Grupo(margen: const EdgeInsets.only(top: 8), hijos: <Widget>[
          Fila(
            titulo: '¿Cuántos números quieres llevar?',
            subtitulo: '${cantidadTexto(_unidades, inv.escala)} · Pagas ${inv.dinero(inv.cuota * _unidades ~/ inv.escala)} cada ${_cada(inv.frecuencia)}',
            fin: BotonesContador(
              texto: cantidadCorta(_unidades, inv.escala),
              escala: inv.escala,
              tooltipMenos: 'Uno menos',
              tooltipMas: 'Uno más',
              alMenos: _menos(inv) == null ? null : () => setState(() => _unidades = _menos(inv)!),
              alMas: _mas(inv, maximo) != null
                  ? () => setState(() => _unidades = _mas(inv, maximo)!)
                  : (_pideMasDeLoQueQueda(inv) ? () => _tomarLoQueQueda(inv, inv.libres) : null),
            ),
          ),
        ]),
      if (lleno)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            'Este san ya tiene sus ${llenoDePersonas ? '${inv.topePersonas} personas' : (inv.porNumeros ? '${inv.cupo} números' : '${inv.cupo} personas')}. '
            'Pídele a ${inv.organiza.isEmpty ? 'quien organiza' : inv.organiza} que te avise si se abre un lugar.',
            style: t.textTheme.bodyLarge,
          ),
        )
      else if (inv.sinImportes)
        _grupoSinImportes(inv)
      else if (inv.personal)
        _grupoPersonal(inv)
      else
      Grupo(margen: const EdgeInsets.only(top: 16), sangria: 72, hijos: <Widget>[
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.cuota),
          titulo: inv.porNumeros ? '${inv.dinero(inv.cuota)} el número' : '${inv.dinero(inv.cuota)} cada quien',
          subtitulo: _cuando(inv),
        ),
        if (inv.personal && inv.numeros != null)
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.persona),
            titulo: 'Tus números: ${cantidadTexto(inv.numeros!, inv.escala)}',
            subtitulo: inv.organiza.isEmpty ? null : 'Organiza ${inv.organiza}',
          ),
        if (inv.personal && inv.numeros != null && _pagaPorFecha(inv) != null)
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.cuota),
            titulo: 'Pagas ${inv.dinero(_pagaPorFecha(inv)!)} por fecha',
            subtitulo: _recibeTotal(inv) == null
                ? null
                : (_turnos(inv) > 1 ? _cobrasEnTurnos(_recibeTotal(inv)!, _turnos(inv), inv) : 'Al cobrar recibes ${inv.dinero(_recibeTotal(inv)!)}'),
          ),
        if (inv.personal && inv.miFecha != null)
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.ronda),
            titulo: _misFechas(inv).length > 1
                ? 'Cobras ${frasePuestos(_misFechas(inv))}'
                : 'Cobras el ${fechaLarga(inv.miFecha!).toLowerCase()}',
          ),
        if (inv.personal && inv.miFecha == null && !inv.yaEmpezo)
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.ronda),
            titulo:
                'Tu fecha de cobro se confirma cuando ${inv.organiza.isEmpty ? 'quien organiza' : inv.organiza} termine de armar el san.',
          ),
        if (inv.porNumeros && inv.numerosPorFecha != null)
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.ronda),
            titulo: 'Cada fecha cobran ${cantidadTexto(inv.numerosPorFecha!, inv.escala)}',
            subtitulo: inv.tope == null ? null : 'Máximo ${cantidadTexto(inv.tope!, inv.escala)} por persona',
          ),
        // Una sola unidad por fila: en un san de un número por persona se cuentan personas y lugares.
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.gente),
          titulo: inv.porNumeros && !(inv.tope == 1 && inv.escala == 1)
              ? contar(inv.cupo, 'número', 'números')
              : contar(inv.cupo, 'persona', 'personas'),
          subtitulo: inv.libres <= 0
              ? 'Ya no quedan lugares'
              : (inv.porNumeros && !(inv.tope == 1 && inv.escala == 1)
                  // «Queda 1 número» y «Queda medio número»; con más de uno, «Quedan».
                  ? '${inv.libres <= inv.escala ? 'Queda' : 'Quedan'} ${cantidadTexto(inv.libres, inv.escala)}'
                  : 'Quedan ${contar(inv.libres, 'lugar', 'lugares')}'.replaceFirst(RegExp(r'^Quedan 1 lugar$'), 'Queda 1 lugar')),
        ),
        if (textoVanEnInvitacion(inv.personas, inv.topePersonas) != null)
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.persona),
            titulo: textoVanEnInvitacion(inv.personas, inv.topePersonas)!,
          ),
        if (cobra != null)
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.cuenta),
            titulo: 'Cobras ${inv.dinero(cobra.total)} una vez',
            subtitulo: cobra.detalle,
          ),
        if (!inv.personal)
          Fila(
            inicio: const CuadritoIcono(IconoMiSan.ronda),
            titulo: [
              if (inv.orden != null) 'Orden: ${_textoOrden(inv.orden!)}',
              'Comisión: ${inv.gananciaPct > 0 ? '${inv.gananciaPct} % por cobro${inv.organiza.isEmpty ? '' : ' para ${inv.organiza}'}' : 'ninguna'}',
            ].join(' · '),
            subtitulo: inv.gananciaPct > 0 ? 'De cada entrega que cobra otra persona.' : null,
          ),
      ]),
      if (_cerrado(inv))
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text('Este san es por invitación', style: t.textTheme.titleLarge),
              ),
              const SizedBox(height: 8),
              Text(
                'Pídele a ${inv.organiza.isEmpty ? 'quien organiza' : inv.organiza} tu enlace personal o que encienda la entrada con el código del san.',
                style: t.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
    ];
  }

  /// Los números que lleva quien está respondiendo, en unidades.
  int _llevo(InvitacionReal inv) => inv.personal ? (inv.numeros ?? inv.escala) : _unidades;

  /// «12 de enero»; con el año solo si ese día se repite en el san.
  String _nombreDeFecha(FechaParaPedir f, List<FechaParaPedir> todas) {
    final bool repetida =
        todas.where((FechaParaPedir x) => x.fecha.day == f.fecha.day && x.fecha.month == f.fecha.month).length > 1;
    return repetida ? '${diaDelMesLargo(f.fecha)} de ${f.fecha.year}' : diaDelMesLargo(f.fecha);
  }

  String _cuantasLaPidieron(FechaParaPedir f) {
    final bool mia = _prefiere == f.n;
    final int n = f.pedidas + (mia ? 1 : 0);
    if (n == 0) return 'Nadie la ha pedido';
    final String base = n == 1 ? 'La pidió 1' : 'La pidieron $n';
    return mia ? '$base, contigo' : base;
  }

  /// Paso 2 (maquetas 5 y 6): «¿Cuándo prefieres cobrar?».
  List<Widget> _cuandoPrefieres(BuildContext context, InvitacionReal inv) {
    final ThemeData t = Theme.of(context);
    final ColoresMiSan k = context.col;
    final List<FechaParaPedir> fechas = _fechas!.fechas;
    final int llevo = _llevo(inv);
    final String cuantos = cantidadTexto(llevo, inv.escala);
    final String cobro = inv.dinero(inv.cuota * llevo * fechas.length ~/ inv.escala);
    const TextStyle fuerte = TextStyle(fontWeight: FontWeight.w700);
    final bool letraGrande = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final double ancho = MediaQuery.sizeOf(context).width - 32;
    final double deCada = letraGrande ? ancho : (ancho - 12) / 2;
    return <Widget>[
      const CabezaRegistro(
        paso: 2,
        total: 2,
        progreso: false,
        etiqueta: 'Paso 2 de 2',
        titulo: '¿Cuándo prefieres cobrar?',
        detalle: 'Si varios piden la misma fecha, se sortea entre ellos. No es seguro: se hará lo posible.',
        espacioAbajo: 16,
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
        decoration: BoxDecoration(
          color: Color.alphaBlend(k.primarioClaro.withValues(alpha: 0.5), k.tarjeta),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: k.borde),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: <Widget>[
            Text.rich(
              TextSpan(children: <InlineSpan>[
                const TextSpan(text: 'Llevas '),
                TextSpan(text: cuantos, style: fuerte),
                if (!inv.sinImportes) ...<InlineSpan>[
                  const TextSpan(text: ' · cobras '),
                  TextSpan(text: cobro, style: fuerte),
                ],
              ]),
              style: t.textTheme.bodyMedium,
            ),
            // En una invitación personal la cantidad la puso quien organiza. Angosto: cabe al lado de lo que llevas.
            if (!inv.personal)
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 8)),
                onPressed: () => setState(() => _paso2 = false),
                child: const Text('Cambiar'),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      CajaEleccion(
        titulo: 'Me da igual',
        detalle: 'La rifa decide mi fecha.',
        elegida: _prefiere == null,
        alTocar: () => setState(() => _prefiere = null),
      ),
      const SizedBox(height: 20),
      Text('O dinos cuál prefieres',
          style: t.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w600, color: k.tintaSuave)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 12,
        runSpacing: 10,
        children: <Widget>[
          for (final FechaParaPedir f in fechas)
            SizedBox(
              width: deCada,
              child: CajaEleccion(
                titulo: _nombreDeFecha(f, fechas),
                detalle: _cuantasLaPidieron(f),
                elegida: _prefiere == f.n,
                resaltado: _prefiere == f.n || f.pedidas >= 3,
                alTocar: () => setState(() => _prefiere = f.n),
              ),
            ),
        ],
      ),
    ];
  }

  Widget _barraPaso2(InvitacionReal inv) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: _uniendo ? null : () => setState(() => _paso2 = false),
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Atrás'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _uniendo || !_sePuedeEntrar ? null : (inv.personal ? () => _responder(true) : _unirme),
                  child: const Text('Aceptar invitación', textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final InvitacionReal? inv = _inv;
    final bool haySesion = sesionReal.actual != null;
    final List<Widget> hijos = <Widget>[];
    if (_cargando) {
      hijos.add(const Padding(
        padding: EdgeInsets.only(top: 48),
        child: Center(child: CircularProgressIndicator(semanticsLabel: 'Cargando')),
      ));
    } else if (inv == null && _error != null) {
      hijos.addAll(<Widget>[
        ErrorConIcono(_error!),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(onPressed: _leer, child: const Text('Reintentar')),
        ),
      ]);
    } else if (inv == null) {
      hijos.add(Text('Ese enlace o código no existe. Revisa que esté completo.', style: Theme.of(context).textTheme.bodyLarge));
    } else if (_yaNoSeEntra(inv)) {
      hijos.add(Text(
          inv.estado == 'activo' || inv.estado == 'formando'
              ? 'El san ${inv.nombre} ya empezó: ya no se puede entrar con este enlace.'
              : 'El san ${inv.nombre} ya terminó.',
          style: Theme.of(context).textTheme.bodyLarge));
    } else {
      // El rechazo del servidor (p. ej. «Este san es de 3 personas y ya están completas») va ARRIBA, a la vista y en
      // el árbol de accesibilidad (al final de la lista quedaba fuera de pantalla), con una salida a Inicio.
      if (_error != null) {
        hijos.addAll(<Widget>[
          ErrorConIcono(_error!),
          const SizedBox(height: 8),
          if (!_lleno(inv))
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(onPressed: () => _ahoraNo(haySesion), child: const Text('Volver a Inicio')),
            ),
          const SizedBox(height: 12),
        ]);
      }
      hijos.addAll(_paso2 && _pregunta ? _cuandoPrefieres(context, inv) : _detalle(context, inv));
    }
    final bool enPaso2 = _paso2 && _pregunta && inv != null;
    final bool puede = inv != null && inv.libres > 0 && !_lleno(inv) && !_uniendo;
    final bool personal = inv != null && inv.personal;
    final ThemeData t = Theme.of(context);
    final Widget pantalla = Scaffold(
      appBar: AppBar(
        title: enPaso2
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text('Invitación'),
                  Text(inv.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.labelSmall!.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ],
              )
            : const Text('Invitación'),
        leading: enPaso2
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => setState(() => _paso2 = false),
              )
            : BotonVolver(haySesion ? '/inicio' : '/entrar'),
      ),
      body: ListView(
          key: ValueKey<bool>(enPaso2),
          controller: enPaso2 ? null : _lista,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: hijos),
      bottomNavigationBar: inv == null || _yaNoSeEntra(inv) || (!personal && _cerrado(inv))
          ? null
          : enPaso2
          ? _barraPaso2(inv)
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: personal
                    ? (haySesion
                        ? Row(
                            children: <Widget>[
                              Expanded(
                                child: FilledButton(
                                  onPressed: _uniendo ? null : () => _responder(true),
                                  child: Text(_pregunta ? 'Seguir' : 'Aceptar'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _uniendo ? null : () => _responder(false),
                                  child: const Text('No voy'),
                                ),
                              ),
                            ],
                          )
                        : FilledButton(
                            onPressed: () => _responder(true),
                            child: const Text('Entrar para responder'),
                          ))
                    : (_lleno(inv)
                        ? FilledButton(
                            onPressed: () => _ahoraNo(haySesion),
                            child: const Text('Volver a Inicio'),
                          )
                        : Row(
                            children: <Widget>[
                              Expanded(
                                child: FilledButton(
                                  onPressed: puede && (!_confirmando || _sePuedeEntrar) ? _unirme : null,
                                  child: Text(_confirmando ? (_pregunta ? 'Seguir' : 'Sí, entrar') : 'Aceptar invitación'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _uniendo ? null : () => _ahoraNo(haySesion),
                                  child: const Text('Ahora no'),
                                ),
                              ),
                            ],
                          )),
              ),
            ),
    );
    // En el paso 2, «atrás» del teléfono vuelve al paso 1.
    return PopScope(
      canPop: !enPaso2,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) setState(() => _paso2 = false);
      },
      child: pantalla,
    );
  }
}

/// «Te invitaron» (/invitacion): los sanes donde quien organiza te puso y falta tu respuesta.
class PantallaInvitacionesReal extends StatefulWidget {
  const PantallaInvitacionesReal({super.key});

  @override
  State<PantallaInvitacionesReal> createState() => _EstadoInvitacionesReal();
}

class _EstadoInvitacionesReal extends State<PantallaInvitacionesReal> {
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    if (!sanesReales.cargado && !sanesReales.cargando) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) sanesReales.cargar();
      });
    }
  }

  Future<void> _responder(String sanId, String miembroId, bool acepta) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    if (acepta && (!await asegurarCelularReal(context) || !mounted)) {
      if (mounted) setState(() => _ocupado = false);
      return;
    }
    try {
      await responderInvitacionReal(miembroId, acepta);
      if (mounted) avisar(context, acepta ? 'Ya estás dentro.' : 'Le avisamos que no entras.');
    } on ErrorDeServidor catch (e) {
      if (mounted) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sanesReales,
      builder: (BuildContext context, Widget? _) {
        final List<MapEntry<String, String>> lista = sanesReales.misInvitaciones.entries.toList();
        return Scaffold(
          appBar: AppBar(title: const Text('Te invitaron'), leading: BotonVolver('/inicio')),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              if (!sanesReales.cargado)
                const Padding(
                  padding: EdgeInsets.only(top: 48),
                  child: Center(child: CircularProgressIndicator(semanticsLabel: 'Cargando')),
                )
              else if (lista.isEmpty)
                Grupo(hijos: const <Widget>[
                  Fila(titulo: 'No tienes invitaciones', subtitulo: 'Cuando te inviten a un san, sale aquí.'),
                ])
              else
                for (final MapEntry<String, String> e in lista)
                  if (sanPorId(e.key) case final San s)
                    Grupo(hijos: <Widget>[
                      Fila(
                        titulo: s.nombre,
                        tituloFuerte: true,
                        subtitulo: 'Organiza ${s.organizadora.nombre} · llevas ${cantidadTexto(s.numerosDe(yo), s.escala)}',
                        pie: Row(
                          children: <Widget>[
                            FilledButton.tonal(
                              onPressed: _ocupado ? null : () => _responder(s.id, e.value, true),
                              child: const Text('Aceptar'),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: _ocupado ? null : () => _responder(s.id, e.value, false),
                              child: const Text('No entro'),
                            ),
                          ],
                        ),
                      ),
                    ]),
            ],
          ),
        );
      },
    );
  }
}
