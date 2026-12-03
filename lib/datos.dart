import 'dart:math' show Random;

import 'package:flutter/foundation.dart';

enum Rol { administras, participas }

enum EstadoTurno { recibio, proximo, futuro }

enum EstadoCuota { confirmado, porConfirmar, pendiente, atrasado, noLlego, propia }

enum OrdenSan { sorteo, papelitos }

enum PagoFamiliar { pendiente, enviado, confirmado }

enum TipoDocumento { cedula, pasaporte }

enum EstadoCambio { pendiente, aprobado, rechazado }

/// 20000 -> «20,000».
String miles(int valor) {
  final String s = valor.abs().toString();
  final StringBuffer b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return valor < 0 ? '-${b.toString()}' : b.toString();
}

/// 2000 -> «RD$2,000».
String rd(int valor) => 'RD\$${miles(valor)}';

/// «Ana Lucía Féliz» -> «AF».
String inicialesDe(String nombre) {
  final List<String> partes =
      nombre.trim().split(RegExp(r'\s+')).where((String p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return '?';
  if (partes.length == 1) return partes.first.substring(0, 1).toUpperCase();
  return (partes[0].substring(0, 1) + partes[1].substring(0, 1)).toUpperCase();
}

/// 00112345673 -> «001-1234567-3».
String cedulaConGuiones(String digitos) {
  if (digitos.length <= 3) return digitos;
  if (digitos.length <= 10) return '${digitos.substring(0, 3)}-${digitos.substring(3)}';
  return '${digitos.substring(0, 3)}-${digitos.substring(3, 10)}-${digitos.substring(10)}';
}

/// Valida la cédula dominicana: 11 dígitos, sin «000» al inicio y dígito verificador.
bool cedulaValida(String texto) {
  final String d = texto.replaceAll('-', '').replaceAll(' ', '');
  if (d.length != 11) return false;
  for (int i = 0; i < d.length; i++) {
    final int u = d.codeUnitAt(i);
    if (u < 48 || u > 57) return false;
  }
  if (d.startsWith('000')) return false;
  int suma = 0;
  for (int i = 0; i < 10; i++) {
    int p = (d.codeUnitAt(i) - 48) * (i % 2 == 0 ? 1 : 2);
    if (p > 9) p -= 9;
    suma += p;
  }
  final int verificador = (10 - suma % 10) % 10;
  return verificador == d.codeUnitAt(10) - 48;
}

/// Cuenta donde cada persona quiere recibir.
class CuentaCobro {
  const CuentaCobro({
    required this.banco,
    required this.tipo,
    required this.numero,
    required this.titular,
    this.tipoDocumento = TipoDocumento.cedula,
    required this.documento,
    this.paisPasaporte,
  });

  final String banco;
  final String tipo;
  final String numero;
  final String titular;
  final TipoDocumento tipoDocumento;

  /// Solo dígitos si es cédula; letras y números en mayúsculas si es pasaporte.
  final String documento;
  final String? paisPasaporte;

  /// «•••• 4417».
  String get enmascarada {
    final String fin = numero.length >= 4 ? numero.substring(numero.length - 4) : numero;
    return '•••• $fin';
  }

  /// «012-345-678-9».
  String get numeroFormateado {
    final StringBuffer b = StringBuffer();
    for (int i = 0; i < numero.length; i++) {
      if (i > 0 && i % 3 == 0) b.write('-');
      b.write(numero[i]);
    }
    return b.toString();
  }

  /// Cédula «001-1234567-3» o el pasaporte tal cual.
  String get documentoFormateado =>
      tipoDocumento == TipoDocumento.cedula ? cedulaConGuiones(documento) : documento;

  /// Cédula «001-•••••••-3» o pasaporte «Pasaporte •••• 4821».
  String get documentoEnmascarado {
    if (tipoDocumento == TipoDocumento.cedula) {
      if (documento.length != 11) return documento;
      return '${documento.substring(0, 3)}-•••••••-${documento.substring(10)}';
    }
    final String fin =
        documento.length >= 4 ? documento.substring(documento.length - 4) : documento;
    return 'Pasaporte •••• $fin';
  }
}

class Miembro {
  const Miembro(
    this.nombre,
    this.corto,
    this.iniciales, {
    this.aceptoWhatsApp = true,
    required this.cuenta,
  });
  final String nombre;
  final String corto;
  final String iniciales;
  final bool aceptoWhatsApp;
  final CuentaCobro cuenta;
}

class Turno {
  const Turno(this.numero, this.miembro, this.fecha);
  final int numero;
  final Miembro miembro;
  final String fecha;
}

class CuotaMiembro {
  const CuotaMiembro(this.miembro, this.estado, this.detalle, {this.capturaRepetida = false});
  final Miembro miembro;
  final EstadoCuota estado;
  final String detalle;

  /// La captura que envió ya se había usado en otro pago.
  final bool capturaRepetida;
}

class San {
  const San({
    required this.id,
    required this.nombre,
    required this.rol,
    required this.cuota,
    required this.frecuencia,
    required this.numeros,
    required this.ganancia,
    required this.entrega,
    required this.fechaCuota,
    required this.proximo,
    required this.tuNumero,
    required this.administradora,
    required this.turnos,
    required this.cuotas,
    required this.gracia,
    required this.orden,
    required this.ordenFecha,
    required this.ordenPor,
    this.clave,
  });

  final String id;
  final String nombre;
  final Rol rol;
  final int cuota;
  final String frecuencia;
  final int numeros;

  /// 0 = sin ganancia.
  final int ganancia;
  final int entrega;
  final String fechaCuota;
  final int proximo;
  final int tuNumero;
  final String administradora;
  final List<Turno> turnos;
  final List<CuotaMiembro> cuotas;

  /// Días de gracia antes de marcar un atraso.
  final int gracia;
  final OrdenSan orden;
  final String ordenFecha;
  final String ordenPor;

  /// Clave del sorteo en la app (solo si [orden] es sorteo).
  final String? clave;

  Turno get turnoProximo => turnos.firstWhere((Turno t) => t.numero == proximo);
  Turno get tuTurno => turnos.firstWhere((Turno t) => t.numero == tuNumero);

  String get resumen {
    final String g = ganancia == 0 ? 'sin ganancia' : 'ganancia ${rd(ganancia)}';
    return '${rd(cuota)} $frecuencia · $numeros números · $g';
  }

  /// «Próximo: tú recibes el 15 dic» o «Próximo: Carolina M. recibe el vie 5 dic».
  String get proximoTexto {
    final Turno t = turnoProximo;
    final String f = frecuencia == 'semanal' ? 'el vie ${t.fecha}' : 'el ${t.fecha}';
    return proximo == tuNumero
        ? 'Próximo: tú recibes $f'
        : 'Próximo: ${t.miembro.corto} recibe $f';
  }

  EstadoTurno estadoDe(Turno t) {
    if (t.numero < proximo) return EstadoTurno.recibio;
    if (t.numero == proximo) return EstadoTurno.proximo;
    return EstadoTurno.futuro;
  }
}

class Gente {
  Gente._();

  static const Miembro ana = Miembro('Ana Lucía Féliz', 'Ana Lucía F.', 'AF',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '7701234561',
          titular: 'Ana Lucía Féliz', documento: '00100000017'));
  static const Miembro ramon = Miembro('Ramón Peña', 'Ramón P.', 'RP',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9602345672',
          titular: 'Ramón Peña', documento: '00200112233'));
  static const Miembro massiel = Miembro('Massiel Ureña', 'Massiel U.', 'MU',
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Corriente', numero: '0345678904',
          titular: 'Massiel Ureña', documento: '00300987617'));
  static const Miembro pedro = Miembro('Pedro Almonte', 'Pedro A.', 'PA',
      cuenta: CuentaCobro(
          banco: 'Scotiabank', tipo: 'Ahorro', numero: '1045678123',
          titular: 'Pedro Almonte', documento: '00400334421'));
  static const Miembro wanda = Miembro('Wanda Encarnación', 'Wanda E.', 'WE',
      cuenta: CuentaCobro(
          banco: 'Santa Cruz', tipo: 'Ahorro', numero: '3301298745',
          titular: 'Wanda Encarnación', documento: '00500110093'));
  static const Miembro junior = Miembro('Junior Matos', 'Junior M.', 'JM',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '5501234098',
          titular: 'Junior Matos', documento: '00600221139'));
  static const Miembro yokasta = Miembro('Yokasta Rodríguez', 'Yokasta R.', 'YR',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '2001234417',
          titular: 'Yokasta Rodríguez', documento: '00112345673'));
  static const Miembro yudelka = Miembro('Yudelka Batista', 'Yudelka B.', 'YB',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Corriente', numero: '7809876540',
          titular: 'Yudelka Batista', documento: '00700445513'));
  static const Miembro franklin = Miembro('Franklin Tavárez', 'Franklin T.', 'FT',
      aceptoWhatsApp: false,
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '0456789012',
          titular: 'Franklin Tavárez', documento: '00800556672'));
  static const Miembro dario = Miembro('Darío Santana', 'Darío S.', 'DS',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9608765431',
          titular: 'Darío Santana', documento: '00900667783'));

  static const Miembro altagracia = Miembro('Altagracia Rodríguez', 'Altagracia R.', 'AR',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '7703456789',
          titular: 'Altagracia Rodríguez', documento: '01000778892'));
  static const Miembro rafael = Miembro('Rafael Rodríguez', 'Rafael R.', 'RR',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9604567801',
          titular: 'Rafael Rodríguez', documento: '00100000017'));
  static const Miembro carolina = Miembro('Carolina Mejía', 'Carolina M.', 'CM',
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '0123456789',
          titular: 'Carolina Mejía', documento: '00198765430'));
  static const Miembro luis = Miembro('Luis Rodríguez', 'Luis R.', 'LR',
      cuenta: CuentaCobro(
          banco: 'Scotiabank', tipo: 'Ahorro', numero: '1046789012',
          titular: 'Luis Rodríguez', documento: '00200112233'));
  static const Miembro mildred = Miembro('Mildred Peña', 'Mildred P.', 'MP',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '5502345671',
          titular: 'Mildred Peña', documento: '00300987617'));
  static const Miembro nena = Miembro('Nena Rodríguez', 'Nena R.', 'NR',
      cuenta: CuentaCobro(
          banco: 'Santa Cruz', tipo: 'Ahorro', numero: '3302987651',
          titular: 'Nena Rodríguez', documento: '00400334421'));
  static const Miembro kelvin = Miembro('Kelvin Mejía', 'Kelvin M.', 'KM',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Corriente', numero: '7805678123',
          titular: 'Kelvin Mejía', documento: '00500110093'));
}

const San oficina = San(
  id: 'oficina',
  nombre: 'San de la oficina',
  rol: Rol.administras,
  cuota: 2000,
  frecuencia: 'quincenal',
  numeros: 10,
  ganancia: 0,
  entrega: 20000,
  fechaCuota: '15 dic',
  proximo: 6,
  tuNumero: 6,
  administradora: 'Yokasta R.',
  gracia: 2,
  orden: OrdenSan.sorteo,
  ordenFecha: '2 sep',
  ordenPor: 'Yokasta R.',
  clave: '7K3Q-92XD',
  turnos: <Turno>[
    Turno(1, Gente.ana, '30 sep'),
    Turno(2, Gente.ramon, '15 oct'),
    Turno(3, Gente.massiel, '30 oct'),
    Turno(4, Gente.pedro, '15 nov'),
    Turno(5, Gente.wanda, '30 nov'),
    Turno(6, Gente.yokasta, '15 dic'),
    Turno(7, Gente.junior, '30 dic'),
    Turno(8, Gente.yudelka, '15 ene'),
    Turno(9, Gente.franklin, '30 ene'),
    Turno(10, Gente.dario, '15 feb'),
  ],
  cuotas: <CuotaMiembro>[
    CuotaMiembro(Gente.yokasta, EstadoCuota.propia, 'Tu propia cuota · cuenta como pagada'),
    CuotaMiembro(Gente.ana, EstadoCuota.confirmado, 'Confirmado el 1 dic'),
    CuotaMiembro(Gente.ramon, EstadoCuota.confirmado, 'Confirmado el 2 dic'),
    CuotaMiembro(Gente.massiel, EstadoCuota.confirmado, 'Confirmado el 2 dic'),
    CuotaMiembro(Gente.pedro, EstadoCuota.confirmado, 'Confirmado el 3 dic'),
    CuotaMiembro(Gente.wanda, EstadoCuota.porConfirmar, 'Envió hoy, 9:40 a. m.'),
    CuotaMiembro(Gente.junior, EstadoCuota.porConfirmar, 'Envió el 2 dic', capturaRepetida: true),
    CuotaMiembro(Gente.yudelka, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.franklin, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.dario, EstadoCuota.atrasado, 'Debe la del 30 nov y la del 15 dic'),
  ],
);

const San familiar = San(
  id: 'familiar',
  nombre: 'San familiar',
  rol: Rol.participas,
  cuota: 500,
  frecuencia: 'semanal',
  numeros: 8,
  ganancia: 0,
  entrega: 4000,
  fechaCuota: '5 dic',
  proximo: 3,
  tuNumero: 8,
  administradora: 'Altagracia R.',
  gracia: 0,
  orden: OrdenSan.papelitos,
  ordenFecha: '14 nov',
  ordenPor: 'Altagracia R.',
  turnos: <Turno>[
    Turno(1, Gente.altagracia, '21 nov'),
    Turno(2, Gente.rafael, '28 nov'),
    Turno(3, Gente.carolina, '5 dic'),
    Turno(4, Gente.luis, '12 dic'),
    Turno(5, Gente.mildred, '19 dic'),
    Turno(6, Gente.nena, '26 dic'),
    Turno(7, Gente.kelvin, '2 ene'),
    Turno(8, Gente.yokasta, '9 ene'),
  ],
  cuotas: <CuotaMiembro>[],
);

San sanPorId(String id) => id == 'familiar' ? familiar : oficina;

const String _letrasClave = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// Clave de sorteo de 8 caracteres con formato XXXX-XXXX (sin O, I, 0 ni 1).
String generarClave() {
  final Random r = Random();
  final StringBuffer b = StringBuffer();
  for (int i = 0; i < 8; i++) {
    if (i == 4) b.write('-');
    b.write(_letrasClave[r.nextInt(_letrasClave.length)]);
  }
  return b.toString();
}

/// FNV-1a de 32 bits sobre los códigos de la clave. Sin `hashCode`.
int _semillaDeClave(String clave) {
  int h = 0x811C9DC5;
  for (final int u in clave.codeUnits) {
    h = (h ~/ 65536) * 65536 + ((h % 65536) ^ u);
    // h * 16777619 = (h << 24) + h * 403, sin pasar de 2^53 (seguro en la web).
    h = (((h % 256) * 16777216) + h * 403) % 4294967296;
  }
  return h;
}

/// Mismo nombre + misma clave = mismo orden. Los nombres se ordenan antes de barajar.
List<String> ordenPorSorteo(List<String> nombres, String clave) {
  final List<String> lista = List<String>.of(nombres)..sort();
  final Random r = Random(_semillaDeClave(clave));
  for (int i = lista.length - 1; i > 0; i--) {
    final int j = r.nextInt(i + 1);
    final String t = lista[i];
    lista[i] = lista[j];
    lista[j] = t;
  }
  return lista;
}

const String _horaConfirmacion = 'hoy, 10:05 a. m.';

/// Lo que cambia al tocar. Las pantallas escuchan con ListenableBuilder.
class EstadoApp extends ChangeNotifier {
  final Set<String> _confirmados = <String>{};
  final Set<String> _noLlego = <String>{};
  EstadoCambio _cambio = EstadoCambio.pendiente;
  PagoFamiliar _pagoFamiliar = PagoFamiliar.pendiente;
  bool _captura = false;
  bool _pidioCambio = false;
  bool _plus = false;
  final List<bool> _avisos = <bool>[true, true, true, true, true];
  CuentaCobro _cuenta = Gente.yokasta.cuenta;
  final List<bool> _canales = <bool>[true, true, false, false];
  String _correo = '';
  final List<bool> _tipos = <bool>[true, true, true, true];

  // ---------- Cuotas del san de la oficina ----------

  List<CuotaMiembro> get cuotasOficina {
    return oficina.cuotas.map((CuotaMiembro c) {
      final String n = c.miembro.nombre;
      final bool revisable =
          c.estado == EstadoCuota.porConfirmar ||
          c.estado == EstadoCuota.pendiente ||
          c.estado == EstadoCuota.atrasado;
      if (revisable && _confirmados.contains(n)) {
        return CuotaMiembro(c.miembro, EstadoCuota.confirmado, 'Confirmado $_horaConfirmacion');
      }
      if (c.estado == EstadoCuota.porConfirmar && _noLlego.contains(n)) {
        return CuotaMiembro(c.miembro, EstadoCuota.noLlego, 'Marcado $_horaConfirmacion');
      }
      return c;
    }).toList();
  }

  int _contar(bool Function(EstadoCuota e) f) =>
      cuotasOficina.where((CuotaMiembro c) => f(c.estado)).length;

  /// Confirmadas más la propia (que cuenta como pagada).
  int get confirmadosOficina =>
      _contar((EstadoCuota e) => e == EstadoCuota.confirmado || e == EstadoCuota.propia);

  int get porConfirmarOficina => _contar((EstadoCuota e) => e == EstadoCuota.porConfirmar);

  /// Pendientes, atrasadas y las que no llegaron.
  int get debenOficina => _contar((EstadoCuota e) =>
      e == EstadoCuota.pendiente || e == EstadoCuota.atrasado || e == EstadoCuota.noLlego);

  int atrasadosDe(San san) {
    if (san.id != 'oficina') return 0;
    return _contar((EstadoCuota e) => e == EstadoCuota.atrasado);
  }

  void confirmarPago(Miembro m) {
    _noLlego.remove(m.nombre);
    _confirmados.add(m.nombre);
    notifyListeners();
  }

  void deshacerConfirmacion(Miembro m) {
    _confirmados.remove(m.nombre);
    notifyListeners();
  }

  void marcarNoLlego(Miembro m) {
    _confirmados.remove(m.nombre);
    _noLlego.add(m.nombre);
    notifyListeners();
  }

  // ---------- Cambio de turno 8 <-> 9 ----------

  EstadoCambio get cambio => _cambio;

  void aprobarCambio() {
    _cambio = EstadoCambio.aprobado;
    notifyListeners();
  }

  void rechazarCambio() {
    _cambio = EstadoCambio.rechazado;
    notifyListeners();
  }

  void reponerCambio() {
    _cambio = EstadoCambio.pendiente;
    notifyListeners();
  }

  List<Turno> turnosDe(San san) {
    if (san.id != 'oficina' || _cambio != EstadoCambio.aprobado) return san.turnos;
    return san.turnos.map((Turno t) {
      if (t.numero == 8) return Turno(8, Gente.franklin, t.fecha);
      if (t.numero == 9) return Turno(9, Gente.yudelka, t.fecha);
      return t;
    }).toList();
  }

  // ---------- Tu cuota del san familiar ----------

  PagoFamiliar get pagoFamiliar => _pagoFamiliar;

  bool get esperando => _pagoFamiliar == PagoFamiliar.enviado;

  bool get capturaAdjunta => _captura;

  void adjuntarCaptura() {
    _captura = true;
    notifyListeners();
  }

  void enviarPagoFamiliar() {
    _pagoFamiliar = PagoFamiliar.enviado;
    notifyListeners();
  }

  /// Simula que Carolina M. confirma tu pago (no hay servidor en esta maqueta).
  void simularConfirmacionFamiliar() {
    _pagoFamiliar = PagoFamiliar.confirmado;
    notifyListeners();
  }

  // ---------- Solicitud de cambio de turno en el san familiar ----------

  bool get pidioCambio => _pidioCambio;

  void pedirCambio() {
    _pidioCambio = true;
    notifyListeners();
  }

  void cancelarPedidoCambio() {
    _pidioCambio = false;
    notifyListeners();
  }

  // ---------- Plus y recordatorios ----------

  bool get plus => _plus;

  void activarPlus() {
    _plus = true;
    notifyListeners();
  }

  void desactivarPlus() {
    _plus = false;
    notifyListeners();
  }

  List<bool> get avisos => List<bool>.unmodifiable(_avisos);

  void ponerAviso(int i, bool valor) {
    _avisos[i] = valor;
    notifyListeners();
  }

  // ---------- Tu cuenta de cobro ----------

  CuentaCobro get cuenta => _cuenta;

  void guardarCuenta(CuentaCobro nueva) {
    _cuenta = nueva;
    notifyListeners();
  }

  // ---------- Avisos (canales y motivos) ----------

  /// Teléfono, WhatsApp, SMS y correo.
  List<bool> get canales => List<bool>.unmodifiable(_canales);

  void ponerCanal(int i, bool valor) {
    _canales[i] = valor;
    notifyListeners();
  }

  String get correo => _correo;

  void ponerCorreo(String valor) {
    _correo = valor;
    notifyListeners();
  }

  List<bool> get tipos => List<bool>.unmodifiable(_tipos);

  void ponerTipo(int i, bool valor) {
    _tipos[i] = valor;
    notifyListeners();
  }

  /// «Teléfono y WhatsApp».
  String get resumenCanales {
    const List<String> nombres = <String>['Teléfono', 'WhatsApp', 'SMS', 'Correo'];
    final List<String> activos = <String>[
      for (int i = 0; i < nombres.length; i++)
        if (_canales[i]) nombres[i],
    ];
    if (activos.isEmpty) return 'Sin avisos';
    if (activos.length == 1) return activos.first;
    final String ultimo = activos.last;
    return '${activos.sublist(0, activos.length - 1).join(', ')} y $ultimo';
  }
}

final EstadoApp estado = EstadoApp();
