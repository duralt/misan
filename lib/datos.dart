enum EstadoTurno { entregado, proximo, pendiente }

enum EstadoCuota { pago, pendiente, atrasado }

class Miembro {
  const Miembro(this.nombre, this.corto, this.tinte);
  final String nombre;
  final String corto;
  final int tinte;
}

class Turno {
  const Turno(this.numero, this.miembro, this.fecha, this.estado);
  final int numero;
  final Miembro miembro;
  final String fecha;
  final EstadoTurno estado;
}

class CuotaMiembro {
  const CuotaMiembro(this.miembro, this.estado);
  final Miembro miembro;
  final EstadoCuota estado;
}

class Datos {
  Datos._();

  static const Miembro ana = Miembro('Ana Lucía Féliz', 'Ana Lucía F.', 0);
  static const Miembro ramon = Miembro('Ramón Peña', 'Ramón P.', 1);
  static const Miembro massiel = Miembro('Massiel Ureña', 'Massiel U.', 2);
  static const Miembro pedro = Miembro('Pedro Almonte', 'Pedro A.', 3);
  static const Miembro wanda = Miembro('Wanda Encarnación', 'Wanda E.', 4);
  static const Miembro junior = Miembro('Junior Matos', 'Junior M.', 5);
  static const Miembro yokasta = Miembro('Yokasta Rodríguez', 'Yokasta R.', 6);
  static const Miembro yudelka = Miembro('Yudelka Batista', 'Yudelka B.', 7);
  static const Miembro franklin = Miembro('Franklin Tavárez', 'Franklin T.', 2);
  static const Miembro dario = Miembro('Darío Santana', 'Darío S.', 1);

  static const List<Turno> turnos = <Turno>[
    Turno(1, ana, '30 sep', EstadoTurno.entregado),
    Turno(2, ramon, '15 oct', EstadoTurno.entregado),
    Turno(3, massiel, '30 oct', EstadoTurno.entregado),
    Turno(4, pedro, '15 nov', EstadoTurno.entregado),
    Turno(5, wanda, '30 nov', EstadoTurno.entregado),
    Turno(6, junior, '15 dic', EstadoTurno.proximo),
    Turno(7, yokasta, '30 dic', EstadoTurno.pendiente),
    Turno(8, yudelka, '15 ene', EstadoTurno.pendiente),
    Turno(9, franklin, '30 ene', EstadoTurno.pendiente),
    Turno(10, dario, '15 feb', EstadoTurno.pendiente),
  ];

  static const List<CuotaMiembro> cuotas = <CuotaMiembro>[
    CuotaMiembro(yokasta, EstadoCuota.pago),
    CuotaMiembro(wanda, EstadoCuota.pago),
    CuotaMiembro(ramon, EstadoCuota.pago),
    CuotaMiembro(ana, EstadoCuota.pago),
    CuotaMiembro(massiel, EstadoCuota.pago),
    CuotaMiembro(pedro, EstadoCuota.pago),
    CuotaMiembro(junior, EstadoCuota.pendiente),
    CuotaMiembro(franklin, EstadoCuota.pendiente),
    CuotaMiembro(yudelka, EstadoCuota.pendiente),
    CuotaMiembro(dario, EstadoCuota.atrasado),
  ];
}
