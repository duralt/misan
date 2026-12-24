part of '../datos.dart';

// idiomas: fuera
/// Once personas inventadas que completan el San de Contabilidad (28 participantes).
class GenteConta {
  GenteConta._();

  static const Miembro marisol = Miembro(id: 'g-marisol', 'Marisol Cabrera', 'Marisol C.', 'MC', telefono: '+18095550101',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '4400000000',
          titular: 'Marisol Cabrera', documento: '02134000005'));
  static const Miembro eddy = Miembro(id: 'g-eddy', 'Eddy Núñez', 'Eddy N.', 'EN', telefono: '+18295550102',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '4401234567',
          titular: 'Eddy Núñez', documento: '02234811376'));
  static const Miembro yaneris = Miembro(id: 'g-yaneris', 'Yaneris Polanco', 'Yaneris P.', 'YP', telefono: '+18495550103',
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '4402469134',
          titular: 'Yaneris Polanco', documento: '02335622748'));
  static const Miembro wilkin = Miembro(id: 'g-wilkin', 'Wilkin Sosa', 'Wilkin S.', 'WS', telefono: '+18095550104',
      cuenta: CuentaCobro(
          banco: 'Scotiabank', tipo: 'Ahorro', numero: '4403703701',
          titular: 'Wilkin Sosa', documento: '02436434118'));
  static const Miembro rosaura = Miembro(id: 'g-rosaura', 'Rosaura Guzmán', 'Rosaura G.', 'RG', telefono: '+18295550105',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '4404938268',
          titular: 'Rosaura Guzmán', documento: '02537245488'));
  static const Miembro esmeralda = Miembro(id: 'g-esmeralda', 'Esmeralda Cruz', 'Esmeralda C.', 'EC', telefono: '+18495550106',
      cuenta: CuentaCobro(
          banco: 'Santa Cruz', tipo: 'Ahorro', numero: '4406172835',
          titular: 'Esmeralda Cruz', documento: '02638056859'));
  static const Miembro anderson = Miembro(id: 'g-anderson', 'Anderson Vólquez', 'Anderson V.', 'AV', telefono: '+18095550107',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Corriente', numero: '4407407402',
          titular: 'Anderson Vólquez', documento: '02738868229'));
  static const Miembro katherine = Miembro(id: 'g-katherine', 'Katherine Ventura', 'Katherine V.', 'KV', telefono: '+18295550108',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '4408641969',
          titular: 'Katherine Ventura', documento: '02839679590'));
  static const Miembro domingo = Miembro(id: 'g-domingo', 'Domingo Báez', 'Domingo B.', 'DB', telefono: '+18495550109',
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '4409876536',
          titular: 'Domingo Báez', documento: '02940490960'));
  static const Miembro lisbeth = Miembro(id: 'g-lisbeth', 'Lisbeth Ortiz', 'Lisbeth O.', 'LO', telefono: '+18095550110',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '4411111103',
          titular: 'Lisbeth Ortiz', documento: '02104130238'));
  static const Miembro johan = Miembro(id: 'g-johan', 'Johan Tejeda', 'Johan T.', 'JT', telefono: '+18295550111',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '4412345670',
          titular: 'Johan Tejeda', documento: '02114211374'));

  static const List<Miembro> todos = <Miembro>[marisol, eddy, yaneris, wilkin, rosaura, esmeralda, anderson, katherine, domingo, lisbeth, johan];
}

class Gente {
  Gente._();

  /// Todas las personas de muestra.
  static const List<Miembro> todos = <Miembro>[
    ana, ramon, massiel, pedro, wanda, junior, yokasta, yudelka, franklin, dario,
    altagracia, rafael, carolina, luis, mildred, nena, kelvin,
  ];

  static const Miembro ana = Miembro(id: 'g-ana', 'Ana Lucía Féliz', 'Ana Lucía F.', 'AF', telefono: '+18495550112',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '7701234561',
          titular: 'Ana Lucía Féliz', documento: '00100000017'));
  static const Miembro ramon = Miembro(id: 'g-ramon', 'Ramón Peña', 'Ramón P.', 'RP', telefono: '+18095550113', avatar: 0,
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9602345672',
          titular: 'Ramón Peña', documento: '00200112233'));
  static const Miembro massiel = Miembro(id: 'g-massiel', 'Massiel Ureña', 'Massiel U.', 'MU', telefono: '+18295550114', avatar: 3,
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Corriente', numero: '0345678904',
          titular: 'Massiel Ureña', documento: '00300987617'));
  static const Miembro pedro = Miembro(id: 'g-pedro', 'Pedro Almonte', 'Pedro A.', 'PA', telefono: '+18495550115', avatar: 2,
      cuenta: CuentaCobro(
          banco: 'Scotiabank', tipo: 'Ahorro', numero: '1045678123',
          titular: 'Pedro Almonte', documento: '00400334421'));
  static const Miembro wanda = Miembro(id: 'g-wanda', 'Wanda Encarnación', 'Wanda E.', 'WE', telefono: '+18095550116',
      cuenta: CuentaCobro(
          banco: 'Santa Cruz', tipo: 'Ahorro', numero: '3301298745',
          titular: 'Wanda Encarnación', documento: '00500110093'));
  static const Miembro junior = Miembro(id: 'g-junior', 'Junior Matos', 'Junior M.', 'JM', telefono: '+18295550117',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '5501234098',
          titular: 'Junior Matos', documento: '00600221139'));
  static const Miembro yokasta = Miembro(id: 'g-yokasta', 'Yokasta Rodríguez', 'Yokasta R.', 'YR', telefono: '+18495550118',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '2001234417',
          titular: 'Yokasta Rodríguez', documento: '00112345673'));
  static const Miembro yudelka = Miembro(id: 'g-yudelka', 'Yudelka Batista', 'Yudelka B.', 'YB', telefono: '+18095550119',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Corriente', numero: '7809876540',
          titular: 'Yudelka Batista', documento: '00700445513'));
  static const Miembro franklin = Miembro(id: 'g-franklin', 'Franklin Tavárez', 'Franklin T.', 'FT', telefono: '+18295550120',
      aceptoWhatsApp: false,
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '0456789012',
          titular: 'Franklin Tavárez', documento: '00800556672'));
  static const Miembro dario = Miembro(id: 'g-dario', 'Darío Santana', 'Darío S.', 'DS', telefono: '+18495550121',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9608765431',
          titular: 'Darío Santana', documento: '00900667783'));

  static const Miembro altagracia = Miembro(id: 'g-altagracia', 'Altagracia Rodríguez', 'Altagracia R.', 'AR', telefono: '+18095550122',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Ahorro', numero: '7703456789',
          titular: 'Altagracia Rodríguez', documento: '01000778892'));
  static const Miembro rafael = Miembro(id: 'g-rafael', 'Rafael Rodríguez', 'Rafael R.', 'RR', telefono: '+18295550123',
      cuenta: CuentaCobro(
          banco: 'Banreservas', tipo: 'Ahorro', numero: '9604567801',
          titular: 'Rafael Rodríguez', documento: '01100455219'));
  static const Miembro carolina = Miembro(id: 'g-carolina', 'Carolina Mejía', 'Carolina M.', 'CM', telefono: '+18495550124',
      cuenta: CuentaCobro(
          banco: 'BHD', tipo: 'Ahorro', numero: '0123456789',
          titular: 'Carolina Mejía', documento: '00198765430'));
  static const Miembro luis = Miembro(id: 'g-luis', 'Luis Rodríguez', 'Luis R.', 'LR', telefono: '+18095550125',
      cuenta: CuentaCobro(
          banco: 'Scotiabank', tipo: 'Ahorro', numero: '1046789012',
          titular: 'Luis Rodríguez', documento: '01200788345'));
  static const Miembro mildred = Miembro(id: 'g-mildred', 'Mildred Peña', 'Mildred P.', 'MP', telefono: '+18295550126',
      cuenta: CuentaCobro(
          banco: 'APAP', tipo: 'Ahorro', numero: '5502345671',
          titular: 'Mildred Peña', documento: '01300566799'));
  static const Miembro nena = Miembro(id: 'g-nena', 'Nena Rodríguez', 'Nena R.', 'NR', telefono: '+18495550127',
      cuenta: CuentaCobro(
          banco: 'Santa Cruz', tipo: 'Ahorro', numero: '3302987651',
          titular: 'Nena Rodríguez', documento: '01400912455'));
  static const Miembro kelvin = Miembro(id: 'g-kelvin', 'Kelvin Mejía', 'Kelvin M.', 'KM', telefono: '+18095550128',
      cuenta: CuentaCobro(
          banco: 'Popular', tipo: 'Corriente', numero: '7805678123',
          titular: 'Kelvin Mejía', documento: '01500337686'));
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
  clave: 'KLK6-PSJY',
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

/// Las 28 personas del San de Contabilidad y los números que lleva cada una (100 en total).
/// Junior M. prefiere cobrar a través de la organizadora.
const List<Participacion> _gentContabilidad = <Participacion>[
  Participacion(Gente.ana, 4),
  Participacion(Gente.ramon, 2),
  Participacion(Gente.altagracia, 1),
  Participacion(Gente.massiel, 5),
  Participacion(Gente.pedro, 4),
  Participacion(Gente.wanda, 1),
  Participacion(Gente.junior, 6, recibeVia: PagoVia.organizadora),
  Participacion(Gente.yudelka, 5),
  Participacion(Gente.franklin, 5),
  Participacion(Gente.yokasta, 4),
  Participacion(Gente.dario, 3),
  Participacion(Gente.rafael, 5),
  Participacion(Gente.carolina, 4),
  Participacion(Gente.luis, 2),
  Participacion(Gente.mildred, 5),
  Participacion(Gente.nena, 6),
  Participacion(Gente.kelvin, 1),
  Participacion(GenteConta.marisol, 3),
  Participacion(GenteConta.eddy, 4),
  Participacion(GenteConta.yaneris, 2),
  Participacion(GenteConta.wilkin, 4),
  Participacion(GenteConta.rosaura, 6),
  Participacion(GenteConta.esmeralda, 2),
  Participacion(GenteConta.anderson, 2),
  Participacion(GenteConta.katherine, 3),
  Participacion(GenteConta.domingo, 3),
  Participacion(GenteConta.lisbeth, 5),
  Participacion(GenteConta.johan, 3),
];

/// San de muestra «por números»: Yokasta lo organiza y lleva 4 números. Quién cobra en cada
/// fecha sale de [Armado.acomodar] con la clave de la demostración; no se escribe a mano.
/// El San de Contabilidad se sortea con el MISMO algoritmo con que se comprueba: su reparto es lo
/// que da [Armado.acomodar] sobre la lista que entró y su clave. Si con la clave de la demostración
/// alguien se queda sin fecha, se toma la primera clave que deja a todos con fecha.
San _sortear(San base) {
  final Armado lista = armadoInicial(base, sinFechas: true);
  for (int i = 0; i < 200; i++) {
    final String clave = i == 0 ? base.clave! : 'CONT-${2026 + i}';
    final Armado re = lista.acomodar(semilla: clave).armado;
    if (re.personasSinFecha == 0) {
      return sanArmado(base, re, fechaCuota: base.fechaCuota, clave: clave);
    }
  }
  return base;
}

final San _contabilidadBase = _sortear(_contabilidadSinSortear);

/// La lista del sorteo del San de Contabilidad, tal como entró (la guarda su sorteo).
final Armado _listaDeContabilidad = armadoInicial(_contabilidadSinSortear, sinFechas: true);

final San _contabilidadSinSortear = San(
  id: 'contabilidad',
  nombre: 'San de Contabilidad',
  rol: Rol.administras,
  cuota: 1000,
  frecuencia: 'mensual',
  numeros: 100,
  ganancia: 0,
  entrega: 100000,
  fechaCuota: '27 dic',
  proximo: 2,
  tuNumero: 0,
  administradora: 'Yokasta R.',
  gracia: 2,
  orden: OrdenSan.sorteo,
  ordenFecha: '2 nov',
  ordenPor: 'Yokasta R.',
  clave: 'CONTA-2026-1369',
  turnos: <Turno>[],
  cuotas: <CuotaMiembro>[],
  modalidad: ModalidadSan.porNumeros,
  pagoVia: PagoVia.directo,
  valorNumero: 1000,
  topeNumeros: 6,
  numerosPorFecha: 10,
  participaciones: _gentContabilidad,
  calendario: const Calendario(Frecuencia.mensual, <int>[27]),
  primerPago: DateTime(2026, 11, 27),
);

// idiomas: dentro
