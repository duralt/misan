import 'package:flutter/foundation.dart';

enum Rol { administras, participas }

enum EstadoTurno { recibio, proximo, futuro }

enum EstadoCuota { pagado, pendiente, atrasado }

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

class Miembro {
  const Miembro(this.nombre, this.corto, this.iniciales, {this.aceptoWhatsApp = true});
  final String nombre;
  final String corto;
  final String iniciales;
  final bool aceptoWhatsApp;
}

class Turno {
  const Turno(this.numero, this.miembro, this.fecha);
  final int numero;
  final Miembro miembro;
  final String fecha;
}

class CuotaMiembro {
  const CuotaMiembro(this.miembro, this.estado, this.detalle);
  final Miembro miembro;
  final EstadoCuota estado;
  final String detalle;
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

  Turno get turnoProximo => turnos.firstWhere((Turno t) => t.numero == proximo);
  Turno get tuTurno => turnos.firstWhere((Turno t) => t.numero == tuNumero);

  String get resumen {
    final String g = ganancia == 0 ? 'sin ganancia' : 'ganancia ${rd(ganancia)}';
    return '${rd(cuota)} $frecuencia · $numeros números · $g';
  }

  EstadoTurno estadoDe(Turno t) {
    if (t.numero < proximo) return EstadoTurno.recibio;
    if (t.numero == proximo) return EstadoTurno.proximo;
    return EstadoTurno.futuro;
  }
}

class Gente {
  Gente._();

  static const Miembro ana = Miembro('Ana Lucía Féliz', 'Ana Lucía F.', 'AF');
  static const Miembro ramon = Miembro('Ramón Peña', 'Ramón P.', 'RP');
  static const Miembro massiel = Miembro('Massiel Ureña', 'Massiel U.', 'MU');
  static const Miembro pedro = Miembro('Pedro Almonte', 'Pedro A.', 'PA');
  static const Miembro wanda = Miembro('Wanda Encarnación', 'Wanda E.', 'WE');
  static const Miembro junior = Miembro('Junior Matos', 'Junior M.', 'JM');
  static const Miembro yokasta = Miembro('Yokasta Rodríguez', 'Yokasta R.', 'YR');
  static const Miembro yudelka = Miembro('Yudelka Batista', 'Yudelka B.', 'YB');
  static const Miembro franklin =
      Miembro('Franklin Tavárez', 'Franklin T.', 'FT', aceptoWhatsApp: false);
  static const Miembro dario = Miembro('Darío Santana', 'Darío S.', 'DS');

  static const Miembro altagracia = Miembro('Altagracia Rodríguez', 'Altagracia R.', 'AR');
  static const Miembro rafael = Miembro('Rafael Rodríguez', 'Rafael R.', 'RR');
  static const Miembro carolina = Miembro('Carolina Mejía', 'Carolina M.', 'CM');
  static const Miembro luis = Miembro('Luis Rodríguez', 'Luis R.', 'LR');
  static const Miembro mildred = Miembro('Mildred Peña', 'Mildred P.', 'MP');
  static const Miembro nena = Miembro('Nena Rodríguez', 'Nena R.', 'NR');
  static const Miembro kelvin = Miembro('Kelvin Mejía', 'Kelvin M.', 'KM');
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
  tuNumero: 7,
  administradora: 'Yokasta R.',
  turnos: <Turno>[
    Turno(1, Gente.ana, '30 sep'),
    Turno(2, Gente.ramon, '15 oct'),
    Turno(3, Gente.massiel, '30 oct'),
    Turno(4, Gente.pedro, '15 nov'),
    Turno(5, Gente.wanda, '30 nov'),
    Turno(6, Gente.junior, '15 dic'),
    Turno(7, Gente.yokasta, '30 dic'),
    Turno(8, Gente.yudelka, '15 ene'),
    Turno(9, Gente.franklin, '30 ene'),
    Turno(10, Gente.dario, '15 feb'),
  ],
  cuotas: <CuotaMiembro>[
    CuotaMiembro(Gente.yokasta, EstadoCuota.pagado, 'Pagó el 1 dic'),
    CuotaMiembro(Gente.wanda, EstadoCuota.pagado, 'Pagó hoy, 9:40 a. m.'),
    CuotaMiembro(Gente.ramon, EstadoCuota.pagado, 'Pagó el 2 dic'),
    CuotaMiembro(Gente.ana, EstadoCuota.pagado, 'Pagó el 1 dic'),
    CuotaMiembro(Gente.massiel, EstadoCuota.pagado, 'Pagó el 2 dic'),
    CuotaMiembro(Gente.pedro, EstadoCuota.pagado, 'Pagó el 3 dic'),
    CuotaMiembro(Gente.junior, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.franklin, EstadoCuota.pendiente, 'Vence el 15 dic'),
    CuotaMiembro(Gente.yudelka, EstadoCuota.pendiente, 'Vence el 15 dic'),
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

/// Lo que cambia al tocar. Las pantallas escuchan con ListenableBuilder.
class EstadoApp extends ChangeNotifier {
  final Set<String> _marcados = <String>{};
  EstadoCambio _cambio = EstadoCambio.pendiente;
  bool _esperando = false;
  bool _pidioCambio = false;
  bool _plus = false;
  final List<bool> _avisos = <bool>[true, true, true, true, true];

  // Cuotas del san de la oficina
  List<CuotaMiembro> get cuotasOficina {
    return oficina.cuotas.map((CuotaMiembro c) {
      if (c.estado != EstadoCuota.pagado && _marcados.contains(c.miembro.nombre)) {
        return CuotaMiembro(c.miembro, EstadoCuota.pagado, 'Pagó hoy');
      }
      return c;
    }).toList();
  }

  int get pagaronOficina =>
      cuotasOficina.where((CuotaMiembro c) => c.estado == EstadoCuota.pagado).length;

  int get debenOficina => oficina.numeros - pagaronOficina;

  int atrasadosDe(San san) {
    if (san.id != 'oficina') return 0;
    return cuotasOficina.where((CuotaMiembro c) => c.estado == EstadoCuota.atrasado).length;
  }

  void marcarPagado(Miembro m) {
    _marcados.add(m.nombre);
    notifyListeners();
  }

  void deshacerPagado(Miembro m) {
    _marcados.remove(m.nombre);
    notifyListeners();
  }

  // Cambio de turno 8 <-> 9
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

  // Cuota del san familiar
  bool get esperando => _esperando;

  void marcarEsperando() {
    _esperando = true;
    notifyListeners();
  }

  void deshacerEsperando() {
    _esperando = false;
    notifyListeners();
  }

  // Solicitud de cambio de turno en el san familiar
  bool get pidioCambio => _pidioCambio;

  void pedirCambio() {
    _pidioCambio = true;
    notifyListeners();
  }

  void cancelarPedidoCambio() {
    _pidioCambio = false;
    notifyListeners();
  }

  // Plus y recordatorios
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
}

final EstadoApp estado = EstadoApp();
