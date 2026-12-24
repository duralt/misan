part of '../datos.dart';

/* tr() llega por las importaciones de ../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../idioma.dart';
*/

/// Dónde se guardaba lo de «Confirmar pagos» antes de 0.16.4 (solo se lee para pasarlo al libro).
const String claveRevisiones = 'misan.revisiones';
const int versionRevisiones = 1;

String get _horaConfirmacion => tr('hoy, 10:05 a. m.');

/// Lo que cambia al tocar. Las pantallas escuchan con ListenableBuilder.
class EstadoApp extends ChangeNotifier {
  /// Avisa a quien escucha. Lo usan las extensiones de `lib/datos/estado/`, que no pueden llamar a [notifyListeners].
  void _avisarCambio() => notifyListeners();

  AlmacenLocal _almacen = const AlmacenNulo();

  // ---------- El libro de movimientos (véase libro.dart): la única fuente del dinero ----------

  /// Lo escrito en el libro, por [RegistroPago.clave]. Es lo ÚNICO que se guarda del estado de los
  /// pagos: cuotas enviadas, confirmadas, «No me llegó», con otro comprobante pedido o cubiertas por
  /// quien organiza, y los pagos de las salidas y las divisiones. Todo va por identificador de
  /// persona (san, entrega, quien paga, quien recibe). Lo que no está escrito sale de la historia
  /// de muestra ([semillaDelLibro]).
  final Map<String, RegistroPago> _libro = <String, RegistroPago>{};

  /// Las personas que aparecen en el libro, por identificador (para reconocerlas al recargar).
  final Map<String, Miembro> _personasDelLibro = <String, Miembro>{};

  static const String claveLibro = 'misan.libro.v2';
  static const String _claveLibroV1 = 'misan.libro.v1';

  /// Lo escrito en el libro (sin la historia de muestra).
  List<RegistroPago> get libroEscrito => List<RegistroPago>.unmodifiable(_libro.values);

  /// Cómo está el pago de [de] a [para] en la entrega [k] de [san]: lo escrito o, si no hay, la
  /// historia de muestra. Nulo si no hay pago. Lo escrito para todos ([RegistroPago.todos]) vale
  /// para cualquiera a quien [de] le pague; en un san que se rifa, y a quien cobra a través de
  /// quien organiza, el pago se le hace a quien organiza.
  RegistroPago? pagoEn(San san, int k, Miembro de, Miembro para, {DateTime? fecha}) {
    final RegistroPago? escrito = _leer(san.id, k, de.clave, para.clave) ??
        _leer(san.id, k, de.clave, RegistroPago.todos) ??
        (_vaPorQuienOrganiza(san, para) ? _leer(san.id, k, de.clave, san.organizadora.clave) : null);
    if (escrito != null) return escrito;
    final DateTime? f = fecha ?? _fechaDeEntrega(san, k);
    return f == null ? null : semillaDelLibro(san, k, de, para, f);
  }

  /// La persona de [san] con ese identificador (también quien ya salió), o nula.
  Miembro? miembroDelLibro(San san, String clave) => _miembroDelLibro(san, clave);

  /// Solo para pruebas: deja escrito el pago de [m] en la entrega [k] de [sanId] (a quien le toque).
  @visibleForTesting
  void sellarParaPrueba(String sanId, int k, Miembro m, EstadoMovimiento e, DateTime cuando,
      {bool comprobante = true}) {
    final RegistroPago r = RegistroPago(
      sanId: sanId,
      entrega: k,
      de: m.clave,
      para: RegistroPago.todos,
      estado: e,
      cuando: cuando,
      comprobante: comprobante,
    );
    _libro[r.clave] = r;
    _conocer(m);
  }

  /// Dónde queda la copia de un libro guardado que no se pudo leer entero (no se pisa nunca).
  static const String claveRespaldoLibro = 'misan.libro.v2.respaldo';

  /// Cuántos pagos guardados no se pudieron leer al abrir (0 si todo se leyó). Con alguno, Inicio
  /// avisa una vez y lo guardado queda copiado en [claveRespaldoLibro].
  int get filasNoLeidas => _filasNoLeidas;
  int _filasNoLeidas = 0;

  /// Lo guardado del libro no se leyó entero.
  bool get libroConProblemas => _libroConProblemas;
  bool _libroConProblemas = false;
  bool _avisoLibroCerrado = false;

  /// El aviso de Inicio: se ve una vez, hasta que se cierra.
  bool get avisoDelLibro => _libroConProblemas && !_avisoLibroCerrado;

  void cerrarAvisoDelLibro() {
    _avisoLibroCerrado = true;
    notifyListeners();
  }

  /// Usa [almacen] para que lo confirmado sobreviva a recargar la página, y lee lo ya guardado.
  void usarAlmacen(AlmacenLocal almacen) {
    _almacen = almacen;
    _sinApp = null;
    _leerSorteos();
    _leerDivisiones();
    _leerSalidas();
    _leerRifas();
    _leerLibro();
    notifyListeners();
  }

  /// Borra lo confirmado solo en memoria (sin tocar lo guardado).
  void limpiarEnMemoria() {
    _libro.clear();
    _personasDelLibro.clear();
    _salidas.clear();
    _paisCelular = null;
    _sorteos.clear();
    _sinApp = null;
  }

  final Set<String> _leidos = <String>{'turno-15dic', 'rafael-recibio'};
  String _telefono = '+18095550142';
  final DatosRegistro registro = DatosRegistro();
  bool _sesion = true;
  bool _invitablePorNumero = true;
  EstadoCambio _cambio = EstadoCambio.pendiente;
  bool _captura = false;
  bool _pidioCambio = false;
  final Set<String> _sanesPlus = <String>{};
  CuentaCobro _cuenta = Gente.yokasta.cuenta;
  /// Avisos a ti: notificación, correo, WhatsApp y SMS (el orden de «Por dónde»).
  final List<bool> _canales = <bool>[true, false, false, false];
  String _correo = '';
  final List<bool> _tipos = <bool>[true, true, true, true];

  // ---------- Se rifa en cada entrega ----------

  final Map<String, List<Rifa>> _rifas = <String, List<Rifa>>{};

  /// Las rifas ya hechas, de la más vieja a la más nueva. En «San del barrio» ya hubo tres
  /// (14, 21 y 28 nov), sacadas con [rifarEntrega] y su clave; la del 21 fue con papelito.
  List<Rifa> rifasDe(San san) => _rifasDe(san);

  /// Sufijos escritos en los datos de las rifas de muestra (14 y 28 nov).
  static const List<String> _sufijosDeMuestra = <String>['H4TZ', '', 'R7WE'];

  /// De dónde sale el sufijo de cada rifa. En las pruebas se puede fijar.
  String Function() generadorDeSufijo = generarSufijo;

  /// Los boletos que faltan por cobrar.
  List<Boleto> bolsaDe(San san) => bolsa(san, rifasDe(san));

  /// La próxima entrega, o nulo si ya cobraron todos.
  DateTime? proximaEntrega(San san) {
    final int n = rifasDe(san).length;
    return n >= san.nFechas ? null : san.fechasCobro[n];
  }

  /// Quiénes ya le pagaron a quien organiza y ya está confirmado, para la próxima entrega (sale
  /// del libro). La cuota de quien organiza ya está contada.
  Set<Miembro> pagaronDe(San san) => _pagaronDe(san);

  int faltanPorPagar(San san) => san.participaciones.length - pagaronDe(san).length;

  /// Quien organiza confirma el pago de [m] («Me llegó»).
  bool confirmarPagoRifa(San san, Miembro m) {
    if (pagaronDe(san).contains(m)) return false;
    if (!_confirmarSiToca(san, m, EstadoMovimiento.confirmado)) return false;
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Lo que se entregó en total en las rifas hechas.
  int entregadoEnRifas(San san) => rifasDe(san)
      .fold(0, (int a, Rifa r) => a + r.salieron.length * san.cobroPorNumero);

  bool listoParaRifar(San san) =>
      proximaEntrega(san) != null && faltanPorPagar(san) == 0 && bolsaDe(san).isNotEmpty;

  /// Rifa con la app. No se puede repetir ni deshacer: si no está lista, no hace nada.
  Rifa? rifarAhora(San san, {String? sufijo}) => _rifarAhora(san, sufijo: sufijo);

  /// Rifa con papelito: se anota quién salió. Queda registrada con quién la anotó.
  /// En «por números» hay que anotar exactamente `numerosPorFecha` boletos distintos.
  Rifa? anotarPapelito(San san, List<Boleto> salieron) => _anotarPapelito(san, salieron);

  static const String claveRifas = 'misan.rifas.v1';

  // ---------- Cuotas de un san de turnos: vistas del libro ----------

  /// Las cuotas de la entrega en curso de un san de turnos, una por persona, calculadas del libro
  /// con la estructura vigente del san ([sanPorId]: con las salidas ya hechas). Vacío en los
  /// sanes por números y en los que se rifan. Atrasado es quien tiene cuotas vencidas sin pagar
  /// ([deudasDe]), también la que quien organiza le cubrió y todavía no le paga.
  List<CuotaMiembro> cuotasDe(San san) => _cuotasDe(san);

  List<CuotaMiembro> get cuotasOficina => cuotasDe(_oficina);

  /// Confirmadas más la propia (que cuenta como pagada).
  int get confirmadosOficina =>
      _contarEn(_oficina, (EstadoCuota e) => e == EstadoCuota.confirmado || e == EstadoCuota.propia);

  /// Lo que ya te llegó de los demás en la oficina (sin tu propia cuota, que no se paga a ti misma).
  /// Con ganancia, ya sin ella: es lo que cuenta para lo que te llega.
  int get llegadoOficina => cuentaDeFecha(_oficina, cuotasOficina).confirmadoNeto;

  int get porConfirmarOficina => porConfirmarDe(_oficina);

  int porConfirmarDe(San san) => _contarEn(san, (EstadoCuota e) => e == EstadoCuota.porConfirmar);

  /// Pendientes, atrasadas y las que no llegaron.
  int get debenOficina => debenDe(_oficina);

  int debenDe(San san) => _contarEn(san, (EstadoCuota e) =>
      e == EstadoCuota.pendiente || e == EstadoCuota.atrasado || e == EstadoCuota.noLlego);

  /// Atrasadas y las que no llegaron, en un san de turnos.
  int atrasadosDe(San san) =>
      _contarEn(san, (EstadoCuota e) => e == EstadoCuota.atrasado || e == EstadoCuota.noLlego);

  /// Confirma la cuota de [m] en la quincena en curso del San de la oficina.
  /// Solo quien recibe esa cuota; falso si no le toca o si la cuota está cubierta.
  bool confirmarPago(Miembro m) {
    if (_pagoEnCurso(_oficina, m)?.estado == EstadoMovimiento.confirmado) return false;
    if (!_confirmarSiToca(_oficina, m, EstadoMovimiento.confirmado)) return false;
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Los pagos de [san] que quien recibe revisa en «Confirmar pagos» (los tres tipos de san), con
  /// lo ya confirmado, lo que no llegó y lo que falta por revisar. Todo sale del libro.
  List<PagoRevisable> pagosParaRevisar(San san) => _pagosParaRevisar(san);

  /// Guarda en el libro lo que se confirmó al final de «Confirmar pagos»: los que [llegaron]
  /// quedan confirmados y los que [noLlegaron] quedan como no llegados (y se les avisa). Va por
  /// persona y por san: nunca toca a otra persona que se llame igual.
  /// [entrega] es la de esos pagos (la en curso si no se dice; una atrasada, la suya). Solo
  /// escribe lo que le toca confirmar a la persona de la sesión y nunca sobre una cuota cubierta:
  /// devuelve falso si algo no se escribió.
  bool confirmarRevision(San san,
      {required Iterable<Miembro> llegaron, required Iterable<Miembro> noLlegaron, int? entrega}) => _confirmarRevision(san, llegaron: llegaron, noLlegaron: noLlegaron, entrega: entrega);

  /// Quien recibe le pide otro comprobante a [m]: el pago sigue por revisar.
  bool pedirOtroComprobante(San san, Miembro m, {int? entrega}) {
    if (!_confirmarSiToca(san, m, EstadoMovimiento.pideOtro, entrega: entrega)) return false;
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Pagar una cuota atrasada en SU entrega [k], a quien cobró esa fecha: queda enviada, por
  /// confirmar. Solo la paga quien la debe ([de], la persona de la sesión si no se dice;
  /// [comoQuienPaga] es para la demostración). Falso si no está atrasada o está cubierta.
  bool pagarCuotaAtrasada(San san, int k,
      {Miembro? de, bool comoQuienPaga = false, bool comprobante = true}) => _pagarCuotaAtrasada(san, k, de: de, comoQuienPaga: comoQuienPaga, comprobante: comprobante);

  /// Las cuotas atrasadas que le mandaron a la persona de la sesión, cada una en su entrega
  /// («Cuota del 15 nov · atrasada»), para confirmarlas o marcar que no llegaron.
  List<PagoRevisable> pagosAtrasadosParaRevisar(San san) => _pagosAtrasadosParaRevisar(san);

  /// La fecha de la cuota anterior a la próxima de [san] («30 nov»), de sus turnos.
  static String _fechaAnterior(San san) {
    final int i = san.turnos.indexWhere((Turno t) => t.numero == san.proximo - 1);
    return i < 0 ? '' : san.turnos[i].fecha;
  }

  /// Las cuotas de fechas pasadas que la persona de la sesión debe o ya envió sin confirmar,
  /// de todos sus sanes. Solo lee el libro.
  List<CuotaAtrasadaYo> cuotasAtrasadasDeYokasta({Iterable<San>? sanes}) => _cuotasAtrasadasDeYokasta(sanes: sanes);

  /// Cómo quedó el pago de [m] en [san] después de «Confirmar pagos»; nulo si no se ha tocado.
  EstadoRevision? revisionDe(San san, Miembro m) => _revisionDe(san, m);

  /// Cuánto de lo que te llega en la próxima fecha de [san] ya está confirmado. Nulo si no te
  /// llega nada ahí.
  AvanceDeCobro? avanceDe(San san) => _avanceDe(san);

  /// Borra lo confirmado en «Confirmar pagos» (para las pruebas).
  void limpiarRevisiones() {
    limpiarEnMemoria();
    _guardarLibro();
  }

  /// Deshace lo que se escribió de la cuota de [m] en la quincena en curso de la oficina.
  void deshacerConfirmacion(Miembro m) {
    final San san = _oficina;
    if (!_leTocaConfirmar(san, _fechaActual(san), m)) return;
    _libro.remove(RegistroPago.claveDe(
        san.id, _fechaActual(san), m.clave, _recibeEnCurso(san).clave));
    _guardarLibro();
    notifyListeners();
  }

  bool marcarNoLlego(Miembro m) {
    if (!_confirmarSiToca(_oficina, m, EstadoMovimiento.noLlego)) return false;
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Quien recibe le pide otra captura a quien pagó: la cuota vuelve a pendiente.
  bool pedirOtraCaptura(Miembro m) {
    if (!_confirmarSiToca(_oficina, m, EstadoMovimiento.pideOtro)) return false;
    _guardarLibro();
    notifyListeners();
    return true;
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

  /// Tu pago de la entrega en curso del San familiar, tal como está en el libro.
  PagoFamiliar get pagoFamiliar => _pagoFamiliar;

  bool get esperando => pagoFamiliar == PagoFamiliar.enviado;

  /// Si ya adjuntaste el comprobante (antes de mandar el pago, o el que va con él).
  bool get capturaAdjunta =>
      _captura || (_pagoEnCurso(_familiar, yo)?.comprobante ?? false);

  void adjuntarCaptura() {
    _captura = true;
    notifyListeners();
  }

  /// Mandas tu cuota: queda en el libro como enviada, con o sin comprobante.
  void enviarPagoFamiliar() {
    final San san = _familiar;
    _anotar(san, _fechaActual(san), yo, _recibeEnCurso(san), EstadoMovimiento.enviado,
        comprobante: _captura);
    _guardarLibro();
    notifyListeners();
  }

  /// Simula que Carolina M. confirma tu pago (no hay servidor en esta maqueta).
  void simularConfirmacionFamiliar() {
    _anotarEnCurso(_familiar, yo, EstadoMovimiento.confirmado);
    _guardarLibro();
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

  // ---------- 0.20: personas «sin la app» ----------

  static const String claveSinApp = 'misan.sinapp.v1';

  /// Lo que quien organiza cambió a mano («Ahora tiene la app» / «La llevo yo»), por «san|persona».
  Map<String, bool>? _sinApp;

  /// La muestra: en el San familiar, Nena no usa la app (la lleva quien organiza).
  static const Set<String> _sinAppDeMuestra = <String>{'familiar|g-nena'};

  /// Si [m] no usa la app en el san [sanId]: lo cambiado a mano, lo puesto al armar o la muestra.
  bool esSinApp(String sanId, Miembro m) => _esSinApp(sanId, m);

  /// «Ahora tiene la app» (falso) o «La llevo yo» (verdadero).
  void ponerSinApp(String sanId, Miembro m, bool si) {
    _sinAppLeido['$sanId|${m.clave}'] = si;
    _almacen.guardar(claveSinApp, jsonEncode(_sinAppLeido));
    notifyListeners();
  }

  /// Quien organiza anota que [m] (sin la app) ya le pagó la cuota de la fecha en curso.
  void anotarPagoPor(San san, Miembro m) => _anotarPagoPor(san, m);

  /// Quién anotó el pago de [m] en la fecha en curso de [san] (su nombre corto), o nulo.
  String? anotadoPorEnCurso(San san, Miembro m) => _anotadoPorEnCurso(san, m);

  // ---------- 0.10: lo que se arma en /armar ----------

  final Map<String, Armado> _armados = <String, Armado>{};

  /// Lo que la organizadora ya armó para el san [id], o nulo si no ha tocado nada.
  Armado? armadoDe(String id) => _armados[id];

  void guardarArmado(String id, Armado armado) {
    _armados[id] = armado;
  }

  void limpiarArmados() {
    _armados.clear();
    _clavesArmado.clear();
    _sorteos.clear();
  }

  final Map<String, SorteoGuardado> _sorteos = <String, SorteoGuardado>{};

  /// El último sorteo que se hizo en /armar para el san [id] (para repetirlo y comprobarlo).
  SorteoGuardado? sorteoDe(String id) =>
      _sorteos[id] ??
      (id == 'contabilidad'
          ? SorteoGuardado(_contabilidadBase.clave!, _listaDeContabilidad)
          : null);

  void guardarSorteo(String id, Armado antes, String clave) {
    _sorteos[id] = SorteoGuardado(clave, antes);
    _guardarSorteos();
  }

  static const String claveSorteos = 'misan.sorteos.v1';

  // ---------- 0.13: lo que pide quien recibe el enlace ----------

  final Map<String, PedidoPropio> _pedidosPropios = <String, PedidoPropio>{};
  final Set<String> _eleccionesCerradas = <String>{};

  /// El pedido de esta persona en el san con ese [codigo] de invitación, o nulo.
  PedidoPropio? pedidoPropio(String codigo) => _pedidosPropios[codigo];

  /// Los códigos de los sanes donde esta persona pidió su puesto y todavía no la aceptan.
  List<String> get pedidosPendientes => <String>[
        for (final MapEntry<String, PedidoPropio> e in _pedidosPropios.entries)
          if (!e.value.aceptado && !_eleccionesCerradas.contains(e.key)) e.key,
      ];

  void ponerPedidoPropio(String codigo, PedidoPropio pedido) {
    _pedidosPropios[codigo] = pedido;
    notifyListeners();
  }

  void quitarPedidoPropio(String codigo) {
    _pedidosPropios.remove(codigo);
    notifyListeners();
  }

  /// Si la fecha límite de ese san ya pasó (en la maqueta, con un botón de demostración).
  /// También se cierra sola cuando «hoy» (el reloj de la app) pasó de la fecha límite.
  bool eleccionCerrada(String codigo) {
    if (_eleccionesCerradas.contains(codigo)) return true;
    final DateTime? hasta = sanDeInvitacion(codigo)?.eleccion?.hasta;
    if (hasta == null) return false;
    final DateTime hoy = sinTerminar.hoy;
    return DateTime(hoy.year, hoy.month, hoy.day).isAfter(DateTime(hasta.year, hasta.month, hasta.day));
  }

  void cerrarEleccionPropia(String codigo) {
    _eleccionesCerradas.add(codigo);
    notifyListeners();
  }

  void limpiarPedidosPropios() {
    _pedidosPropios.clear();
    _eleccionesCerradas.clear();
  }

  // ---------- 0.15.7: dividir mi número ----------

  final List<DivisionDeNumero> _divisiones = <DivisionDeNumero>[];
  int _seqDivision = 0;

  /// Las divisiones como están: lo de cada solicitud, con el pago tal como está en el libro.
  List<DivisionDeNumero> get divisiones => List<DivisionDeNumero>.unmodifiable(_vistasDivisiones);

  static const String claveDivisiones = 'misan.divisiones.v1';

  DivisionDeNumero? divisionPorId(String id) {
    for (final DivisionDeNumero d in _vistasDivisiones) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// La división abierta de Yokasta en ese san (una a la vez), o nula.
  DivisionDeNumero? divisionActiva(String clave) {
    for (final DivisionDeNumero d in _vistasDivisiones) {
      if (d.contexto.clave == clave && d.contexto.de == yo && d.abierta) return d;
    }
    return null;
  }

  /// Lo que Yokasta ya pasó (en mitades) por divisiones aceptadas en ese san.
  int mitadesCedidas(String clave) => _mitadesCedidas(clave);

  /// Las divisiones que esperan a quien organiza uno de los sanes de Yokasta: solo si
  /// puede organizarlo, y nunca las suyas.
  List<DivisionDeNumero> get divisionesPorOrganizar => <DivisionDeNumero>[
        for (final DivisionDeNumero d in _vistasDivisiones)
          if (d.abierta && !d.orgAcepto && _laOrganizaYokasta(d)) d,
      ];

  /// Las divisiones ya aceptadas por las dos partes en ese san, en el orden en que se aceptaron.
  List<DivisionDeNumero> divisionesAceptadas(String clave) => <DivisionDeNumero>[
        for (final DivisionDeNumero d in _vistasDivisiones)
          if (d.contexto.clave == clave && d.fase == EstadoDivision.aceptada) d,
      ];

  final Map<String, Miembro> _miembrosDeDivision = <String, Miembro>{};

  /// La persona nueva que entra al san por [d]: siempre la misma para esa división.
  Miembro miembroDeDivision(DivisionDeNumero d) => _miembrosDeDivision.putIfAbsent(
      d.id, () => miembroImportado(d.nombre, d.celular, id: '${d.contexto.clave}-${d.id}-persona'));

  /// La invitación a llevar parte de un número que te hicieron a ti (la de Avisos), o nula.
  DivisionDeNumero? get invitacionParaTi {
    for (final DivisionDeNumero d in _vistasDivisiones) {
      if (d.paraTi && d.abierta && !d.otraAcepto) return d;
    }
    return null;
  }

  /// La última invitación que te hicieron a ti, aunque ya la hayas respondido.
  DivisionDeNumero? get ultimaInvitacionParaTi {
    for (final DivisionDeNumero d in _vistasDivisiones.reversed) {
      if (d.paraTi) return d;
    }
    return null;
  }

  /// Demostración: la división de otra persona que espera a quien organiza, en un san que
  /// Yokasta organiza y todavía no empezó. Reutiliza la que ya está abierta.
  DivisionDeNumero? sembrarDivisionPorOrganizar() => _sembrarDivisionPorOrganizar();

  /// Demostración: Rafael R. (o quien se pueda) pide salir de un san que Yokasta organiza y ya
  /// anda. Reutiliza la solicitud abierta; nulo si ninguno de esos sanes lo permite.
  SalidaDeSan? sembrarSalidaPorOrganizar() => _sembrarSalidaPorOrganizar();

  /// Demostración: te invitan a llevar la mitad de un número (lo que sale en Avisos).
  DivisionDeNumero sembrarInvitacionParaTi() => _sembrarInvitacionParaTi();

  DivisionDeNumero crearDivision(
    ContextoDivision contexto, {
    required String nombre,
    required String celular,
    required int mitadesPasa,
  }) => _crearDivision(contexto, nombre: nombre, celular: celular, mitadesPasa: mitadesPasa);

  void cancelarDivision(String id) => _cambiarDivision(id, (DivisionDeNumero d) => d.copia(cancelada: true));

  /// La otra persona responde a la invitación.
  void respondeLaOtra(String id, {required bool acepta}) => _cambiarDivision(
      id,
      (DivisionDeNumero d) =>
          !d.abierta ? d : (acepta ? d.copia(otraAcepto: true) : d.copia(otraRechazo: true)));

  /// Quien organiza responde. Con el san ya andando, aceptar no cambia nada: las cuentas de lo
  /// ya pagado se cuadran aparte y la solicitud sigue pendiente. Devuelve verdadero si aceptó
  /// de verdad.
  bool respondeQuienOrganiza(String id, {required bool acepta}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || !d.abierta) return false;
    // Solo responde quien organiza ese san, y nunca quien divide.
    if (!_laOrganizaYokasta(d)) return false;
    return _responde(d, acepta: acepta);
  }

  /// Demostración: simula que quien organiza (otra persona) responde. No pasa por el rol de
  /// quien divide: la división se acepta como si lo hiciera la otra persona.
  bool simulaQuienOrganiza(String id, {required bool acepta}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || !d.abierta) return false;
    return _responde(d, acepta: acepta);
  }

  /// [d] con lo que la persona nueva le pagaría a quien divide, calculado ahora con el libro.
  DivisionDeNumero conPagoCalculado(DivisionDeNumero d) {
    final San? san = sanPorId(d.contexto.clave);
    if (san == null) return d;
    final CuentaDeSalida c = cuentaDeSalida(san, d.contexto.de);
    return d.copia(pagoMonto: c.pagado * d.mitadesPasa ~/ d.contexto.mitades, pagoCuotas: c.cuotas);
  }

  /// Quien divide ya cobró: ese número ya no se puede dividir.
  bool yaCobroQuienDivide(DivisionDeNumero d) {
    final San? san = sanPorId(d.contexto.clave);
    return san != null && cuentaDeSalida(san, d.contexto.de).yaCobro;
  }

  /// La persona nueva adjunta el comprobante de su pago. Solo lo hace quien paga: tú, si la
  /// invitación es para ti; [comoQuienPaga] es para la demostración, que hace de la otra persona.
  bool adjuntarComprobanteDivision(String id, {bool comoQuienPaga = false}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || d.pagoEstado != EstadoPagoDivision.esperando) return false;
    if (!d.paraTi && !comoQuienPaga) return false;
    _cambiarDivision(id, (DivisionDeNumero x) => x.copia(pagoComprobante: true));
    return true;
  }

  /// La persona nueva avisa que ya pagó: queda en el libro como enviado. Sin comprobante no se
  /// puede marcar pagado, y solo lo marca quien paga (véase [adjuntarComprobanteDivision]).
  bool divisionPagada(String id, {bool comoQuienPaga = false}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || d.pagoEstado != EstadoPagoDivision.esperando || !d.pagoComprobante) return false;
    if (!d.paraTi && !comoQuienPaga) return false;
    _anotarPagoDivision(d, EstadoMovimiento.enviado, comprobante: true);
    notifyListeners();
    return true;
  }

  /// Quien divide confirma que le llegó (o no): queda en el libro. Al confirmarse, la división
  /// vale desde la primera fecha del san posterior a hoy; si en medio cambió lo ya pagado, el
  /// monto se recalcula y la persona nueva tiene que pagar el nuevo (no se confirma).
  /// [comoQuienDivide] es para la demostración.
  bool confirmarPagoDivision(String id, {required bool llego, bool comoQuienDivide = false}) => _confirmarPagoDivision(id, llego: llego, comoQuienDivide: comoQuienDivide);

  void limpiarDivisiones() {
    _divisiones.clear();
    _miembrosDeDivision.clear();
    _libro.removeWhere((String k, RegistroPago x) => x.tramite.startsWith('division'));
    _seqDivision = 0;
  }

  // ---------- 0.16.2: salir del san, sacar a alguien y cubrir una cuota ----------

  final List<SalidaDeSan> _salidas = <SalidaDeSan>[];
  int _seqSalida = 0;

  static const String claveSalidas = 'misan.salidas.v1';

  /// Las salidas como están: lo de cada solicitud, con el pago tal como está en el libro.
  List<SalidaDeSan> get salidas => List<SalidaDeSan>.unmodifiable(_vistasSalidas);

  SalidaDeSan? salidaPorId(String id) {
    for (final SalidaDeSan s in _vistasSalidas) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// La solicitud de salida abierta de [m] en [sanId], o nula (una a la vez por persona).
  SalidaDeSan? salidaAbiertaDe(String sanId, Miembro m) {
    for (final SalidaDeSan s in _vistasSalidas) {
      if (s.sanId == sanId && s.quien == m && s.abierta) return s;
    }
    return null;
  }

  /// Las salidas ya hechas de ese san, en el orden en que se hicieron.
  List<SalidaDeSan> salidasCompletas(String sanId) => <SalidaDeSan>[
        for (final SalidaDeSan s in _vistasSalidas)
          if (s.sanId == sanId && s.completada) s,
      ];

  /// Las solicitudes de salida que esperan a quien organiza (de un san que la persona organiza).
  List<SalidaDeSan> get salidasPorOrganizar => <SalidaDeSan>[
        for (final SalidaDeSan s in _vistasSalidas)
          if (s.estado == EstadoSalida.pedida && _laOrganizaYokastaSan(s.sanId)) s,
      ];

  /// Lo que se está haciendo con un número: a quien decide le sirven las solicitudes abiertas con
  /// el pago en camino.
  List<SalidaDeSan> get salidasEnCurso => <SalidaDeSan>[
        for (final SalidaDeSan s in _vistasSalidas)
          if (s.estado == EstadoSalida.aceptada || s.estado == EstadoSalida.pagoEnviado) s,
      ];

  /// Quien participa pide salir (o quien organiza saca a [quien]). Nulo si no se puede: esa
  /// persona ya cobró, debe cuotas atrasadas, no está en el san o ya tiene una solicitud abierta.
  SalidaDeSan? pedirSalir(San san, Miembro quien, {Miembro? inicia}) => _pedirSalir(san, quien, inicia: inicia);

  /// Quien pidió la salida (quien sale, o quien organiza si la sacó) la cancela, mientras no haya
  /// pagado nadie. [como] es quien llama; por defecto, la persona de la sesión.
  bool cancelarSalida(String id, {Miembro? como}) => _cancelarSalida(id, como: como);

  /// Quien organiza no acepta la salida.
  bool rechazarSalida(String id) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pedida || !_laOrganizaYokastaSan(s.sanId)) {
      return false;
    }
    _cambiarSalida(id, (SalidaDeSan x) => x.copia(estado: EstadoSalida.rechazada));
    return true;
  }

  /// Quien organiza decide quién toma el número: otra persona o quien organiza. Fija lo que se le
  /// devuelve a quien sale (lo ya pagado) y desde qué entrega paga quien toma el número.
  bool aceptarSalida(String id, {required Miembro tomador}) => _aceptarSalida(id, tomador: tomador);

  /// Quien toma el número adjunta el comprobante de su pago. [comoQuienPaga] es para la demostración.
  bool adjuntarComprobanteSalida(String id, {bool comoQuienPaga = false}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.aceptada) return false;
    if (s.tomador != yo && !comoQuienPaga) return false;
    _cambiarSalida(id, (SalidaDeSan x) => x.copia(comprobante: true));
    return true;
  }

  /// Quien toma el número avisa que ya pagó: queda en el libro como enviado. Sin comprobante no
  /// se puede marcar pagado, y solo lo marca quien paga.
  bool salidaPagada(String id, {bool comoQuienPaga = false}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.aceptada || !s.comprobante) return false;
    if (s.tomador != yo && !comoQuienPaga) return false;
    _anotarPagoSalida(s, EstadoMovimiento.enviado, comprobante: true);
    notifyListeners();
    return true;
  }

  /// Quien sale confirma que le llegó el pago: desde ahí el número es de quien lo toma, a partir
  /// de la primera fecha del san posterior a hoy. Si en medio cambió lo que había pagado, el monto
  /// se recalcula y quien toma el número tiene que pagar el nuevo (no se confirma).
  /// [comoQuienSale] es para la demostración, que hace de la otra persona.
  bool confirmarSalida(String id, {bool comoQuienSale = false}) => _confirmarSalida(id, comoQuienSale: comoQuienSale);

  /// Quien sale dice que no le llegó: la salida sigue esperando el pago.
  bool noLlegoSalida(String id, {bool comoQuienSale = false}) => _noLlegoSalida(id, comoQuienSale: comoQuienSale);

  /// Los traspasos de números de [san]: los de las salidas hechas (y, con el san andando, los de
  /// las divisiones ya pagadas). El libro los usa para no reescribir lo que pasó antes.
  List<Traspaso> traspasosDe(San san) => _traspasosDe(san);

  /// Las cuotas que quien organiza cubrió en [sanId]: salen del libro (los renglones con quien
  /// cubrió). [san] es el san ya armado, si se tiene a mano.
  List<Cubierta> cubiertasDe(String sanId, {San? san}) => _cubiertasDe(sanId, san: san);

  /// Quien organiza cubre una cuota atrasada: a quien cobra ya le llegó y la persona le debe esa
  /// cuota a quien organiza. Queda escrito en el libro. Nulo si no puede (no organiza el san, o
  /// ya está cubierta).
  Cubierta? cubrirCuota(San san, int entrega, Miembro deudor) => _cubrirCuota(san, entrega, deudor);

  /// La persona le pagó a quien cubrió su cuota (lo confirma quien cubrió). Queda en el libro.
  /// Solo lo confirma quien cubrió ([comoQuienCubrio] es para la demostración).
  bool cubiertaPagada(String id, {bool comoQuienCubrio = false}) => _cubiertaPagada(id, comoQuienCubrio: comoQuienCubrio);

  /// Quien debía avisa que ya le pagó a quien cubrió su cuota (falta que lo confirme). Solo lo
  /// marca quien debe ([comoQuienPaga] es para la demostración).
  bool marcarDevolucionEnviada(String id, {bool comoQuienPaga = false}) => _marcarDevolucionEnviada(id, comoQuienPaga: comoQuienPaga);

  /// La cuota tuya que quien organiza cubrió en la entrega en curso de [san] y todavía no le
  /// pagas, o nula.
  Cubierta? cubiertaDeLaSesion(San san) {
    final int k = _fechaActual(san);
    for (final Cubierta c in cubiertasDe(san.id, san: san)) {
      if (c.entrega == k && c.deudor == yo && !c.pagada) return c;
    }
    return null;
  }

  /// Borra las salidas y las cuotas cubiertas (para las pruebas).
  void limpiarSalidas() {
    _salidas.clear();
    _libro.removeWhere((String k, RegistroPago x) => x.cubierta || x.tramite.startsWith('salida'));
    _seqSalida = 0;
  }

  /// La clave con la que se sorteó a quienes no pidieron fecha en el último «Acomodar» de [id].
  final Map<String, String> _clavesArmado = <String, String>{};

  String? claveDeArmado(String id) => _clavesArmado[id];

  void guardarClaveArmado(String id, String? clave) {
    if (clave == null) {
      _clavesArmado.remove(id);
    } else {
      _clavesArmado[id] = clave;
    }
  }

  // ---------- 0.9: plantillas ----------

  final List<PlantillaSan> _plantillas = <PlantillaSan>[];
  int _seqPlantilla = 0;

  /// Las plantillas guardadas (en memoria; vacía al empezar).
  List<PlantillaSan> get plantillas => List<PlantillaSan>.unmodifiable(_plantillas);

  /// Guarda [san] como plantilla; si ya hay una con ese nombre, la reemplaza.
  PlantillaSan guardarPlantilla(San san) {
    final PlantillaSan p = plantillaDe(san);
    _plantillas.removeWhere((PlantillaSan q) => q.nombre == p.nombre);
    _plantillas.add(p);
    notifyListeners();
    return p;
  }

  void borrarPlantillas() {
    _plantillas.clear();
    notifyListeners();
  }

  /// El san en formación que sale de una plantilla «por números». [primeraFecha] es, por defecto,
  /// la siguiente de la misma regla después de la última del san de origen.
  San sanDesdePlantilla(
    PlantillaSan p, {
    DateTime? primeraFecha,
    String? nombre,
    List<Participacion>? gente,
  }) => _sanDesdePlantilla(p, primeraFecha: primeraFecha, nombre: nombre, gente: gente);

  /// La invitación que sale de una plantilla «igual para todos» o de «cada quien al entrar».
  SanNuevo invitacionDesdePlantilla(PlantillaSan p, {DateTime? primeraFecha}) => _invitacionDesdePlantilla(p, primeraFecha: primeraFecha);

  // ---------- 0.9: «¿Vas en el próximo?» ----------

  final Map<String, int> _diasAvisoRenovacion = <String, int>{};
  final Set<String> _preguntados = <String>{};
  final Map<String, DateTime> _programados = <String, DateTime>{};
  final Map<String, Map<Miembro, RespuestaRenovacion>> _respuestas =
      <String, Map<Miembro, RespuestaRenovacion>>{};

  /// Cuántos días antes de la última entrega se pregunta (15 por defecto).
  int diasAvisoRenovacion(San san) => _diasAvisoRenovacion[san.id] ?? 15;

  void ponerDiasAvisoRenovacion(San san, int dias) {
    _diasAvisoRenovacion[san.id] = dias;
    notifyListeners();
  }

  /// La fecha desde la que toca preguntar.
  DateTime fechaDeRenovacion(San san) =>
      ultimaFechaDe(san).subtract(Duration(days: diasAvisoRenovacion(san)));

  /// Hoy (el de la maqueta) ya se está en la ventana de aviso y el san no ha terminado.
  bool enVentanaDeRenovacion(San san) {
    final DateTime h = hoy;
    final DateTime desde = fechaDeRenovacion(san);
    return !h.isBefore(desde) && !h.isAfter(ultimaFechaDe(san));
  }

  bool renovacionPreguntada(San san) => _preguntados.contains(san.id);

  DateTime? renovacionProgramada(San san) => _programados[san.id];

  /// Marca que ya se les preguntó (o que quedó programado para [programada]).
  void preguntarRenovacion(San san, {DateTime? programada}) {
    _preguntados.add(san.id);
    if (programada != null) {
      _programados[san.id] = programada;
    } else {
      _programados.remove(san.id);
    }
    notifyListeners();
  }

  RespuestaRenovacion respuestaDe(San san, Miembro m) =>
      _respuestas[san.id]?[m] ?? RespuestaRenovacion.sinResponder;

  /// Respuestas de demostración: todos «sí», salvo Junior M. y Nena R. (otra cantidad), Darío S.,
  /// Wanda E. y Kelvin M. («no») y Altagracia R. y Luis R. (sin responder).
  void simularRespuestas(San san) => _simularRespuestas(san);

  void limpiarRenovacion() {
    _diasAvisoRenovacion.clear();
    _preguntados.clear();
    _programados.clear();
    _respuestas.clear();
  }

  // ---------- Plus y recordatorios ----------

  /// Tienes Plus en algún san.
  bool get plus => _sanesPlus.isNotEmpty;

  bool plusEn(String sanId) => _sanesPlus.contains(sanId);

  Set<String> get sanesPlus => Set<String>.unmodifiable(_sanesPlus);

  /// [sanId] es el id de un san o `'nuevo'` (el san que se está creando).
  void activarPlus(String sanId) {
    _sanesPlus.add(sanId);
    notifyListeners();
  }

  void desactivarPlus() {
    _sanesPlus.clear();
    // Sin Plus no quedan marcados WhatsApp ni SMS (índices 2 y 3); notificación y correo siguen.
    _canales[2] = false;
    _canales[3] = false;
    for (final List<bool> c in _canalesRec.values) {
      c[2] = false;
      c[3] = false;
    }
    notifyListeners();
  }

  /// Recordatorios por san (los que administras): «Por dónde» y los 5 avisos.
  final Map<String, List<bool>> _canalesRec = <String, List<bool>>{
    for (final String id in idsSanesAdministrados) id: <bool>[true, false, false, false],
  };
  final Map<String, List<bool>> _avisosRec = <String, List<bool>>{
    for (final String id in idsSanesAdministrados)
      id: List<bool>.filled(5, id == 'oficina'),
  };

  List<bool> canalesRecordatorioDe(String id) =>
      List<bool>.unmodifiable(_canalesRec[id] ?? <bool>[true, false, false, false]);

  void ponerCanalRecordatorio(String id, int i, bool valor) {
    _canalesRec[id]![i] = valor;
    notifyListeners();
  }

  List<bool> avisosDe(String id) =>
      List<bool>.unmodifiable(_avisosRec[id] ?? List<bool>.filled(5, false));

  void ponerAviso(String id, int i, bool valor) {
    _avisosRec[id]![i] = valor;
    notifyListeners();
  }

  /// «Apagados» o «Activos · por notificación».
  String resumenRecordatorios(String id) => _recordatoriosActivos(id)
      ? tr('Activos · por {textoCanales}', {'textoCanales': textoCanales(_canalesRec[id]!)})
      : tr('Apagados');

  /// Cuántos de los sanes que administras tienen recordatorios activos.
  int get recordatoriosActivos =>
      idsSanesAdministrados.where(_recordatoriosActivos).length;

  /// Vuelve los recordatorios y los avisos a ti a como arrancan.
  void reiniciarCanalesRecordatorio() {
    for (final String id in idsSanesAdministrados) {
      _canalesRec[id] = <bool>[true, false, false, false];
      _avisosRec[id] = List<bool>.filled(5, id == 'oficina');
    }
    _canales
      ..[0] = true
      ..[1] = false
      ..[2] = false
      ..[3] = false;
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

  /// «Por notificación y correo».
  String get resumenCanales =>
      _canales.contains(true) ? tr('Por {textoCanales}', {'textoCanales': textoCanales(_canales)}) : tr('Sin avisos');

  // ---------- Sesión e invitaciones ----------

  bool get sesion => _sesion;

  void cerrarSesion() {
    _sesion = false;
    notifyListeners();
  }

  void abrirSesion() {
    _sesion = true;
    notifyListeners();
  }

  /// Avatar elegido por la persona de la sesión (0 a 7); null usa las iniciales.
  int? _avatarYo;
  int? get avatarYo => _avatarYo;

  void ponerAvatar(int? indice) {
    _avatarYo = indice;
    notifyListeners();
  }

  /// Solo quien recibe el turno de la quincena puede confirmar los pagos de ese san.
  /// La persona de la sesión es Yokasta.
  bool puedeConfirmar(San san) {
    if (san.seRifa) return puedeOrganizar(san);
    if (san.porNumeros) return transferenciasQueRecibe(san).isNotEmpty;
    return san.turnoProximo.miembro == yo;
  }

  /// Las transferencias de la próxima fecha que le llegan a la persona de la sesión.
  List<Transferencia> transferenciasQueRecibe(San san) => <Transferencia>[
        for (final Transferencia t in planDePagos(
            san: san, cobranEsaFecha: san.cobros[san.proximaFecha]))
          if (t.para == yo) t,
      ];

  /// Lo que le toca pagar a la persona de la sesión en la próxima fecha (vacío si ese día cobra).
  /// Se calcula «directo»: la parte de la organizadora nunca pasa por ella misma.
  List<Transferencia> pagosDeLaSesion(San san) => <Transferencia>[
        for (final Transferencia t in planDePagos(
            san: san,
            cobranEsaFecha: san.cobros[san.proximaFecha],
            todosVia: PagoVia.directo))
          if (t.de == yo) t,
      ];

  /// Lo que Yokasta paga en cada san, por fecha: la misma lista alimenta Inicio («Te toca») y
  /// Pagos («Tus pagos»), para que nunca se contradigan.
  List<PagoDeYokasta> pagosDeYokasta() => _pagosDeYokasta();

  /// Los pagos de otros sanes que Yokasta ya hizo y se confirmaron, del más nuevo al más viejo
  /// (sin contar las cuotas propias).
  List<PagoDeYokasta> pagosHechosDeYokasta() => _pagosHechosDeYokasta();

  /// Si otros pueden invitarte por tu número (y saber que ya tienes cuenta).
  bool get invitablePorNumero => _invitablePorNumero;

  void ponerInvitable(bool valor) {
    _invitablePorNumero = valor;
    notifyListeners();
  }

  // ---------- Teléfono del registro ----------

  /// En formato internacional: «+18095550142».
  String get telefono => _telefono;

  void ponerTelefono(String celular) {
    _telefono = leerCelular(celular) ?? celular;
    notifyListeners();
  }

  /// El último país que se eligió al escribir un celular (el de siempre es República Dominicana).
  Pais get paisCelular =>
      _paisCelular ?? paisPorIso(_almacen.leer(clavePaisCelular) ?? '') ?? paisPorDefecto;

  set paisCelular(Pais p) {
    _paisCelular = p;
    _almacen.guardar(clavePaisCelular, p.iso);
  }

  Pais? _paisCelular;

  static const String clavePaisCelular = 'misan.pais.celular';

  /// «+1 (809) •••-0123».
  String get telefonoEnmascarado => enmascararTelefono(_telefono);

  /// Termina el registro: abre la sesión y, si venía de una invitación con un pedido hecho antes
  /// de tener cuenta, lo envía ahora. Devuelve el san al que venía, si había.
  SanNuevo? terminarRegistro() {
    abrirSesion();
    final SanNuevo? san = registro.entrandoA;
    final PedidoPropio? pedido = registro.pedidoPendiente;
    registro.entrandoA = null;
    registro.pedidoPendiente = null;
    if (san != null && pedido != null) ponerPedidoPropio(san.codigo, pedido);
    return san;
  }

  // ---------- Bandeja de avisos ----------

  /// Los avisos de la bandeja, coherentes con el estado de las cuotas.
  List<Aviso> get bandeja => _bandeja;

  bool leido(Aviso a) => _leidos.contains(a.id);

  int get sinLeer => bandeja.where((Aviso a) => !leido(a)).length;

  void marcarLeido(Aviso a) {
    if (_leidos.add(a.id)) notifyListeners();
  }

  void marcarTodoLeido() {
    _leidos.addAll(bandeja.map((Aviso a) => a.id));
    notifyListeners();
  }

  // ---------- Historial de una persona ----------

  static const List<String> _horas = <String>[
    '8:12 a. m.', '9:40 a. m.', '11:05 a. m.', '1:30 p. m.', '4:15 p. m.', '7:20 p. m.',
  ];

  /// Cuotas de [m] en [san], la más reciente primero. Sale del libro, como Cuotas y el cuadre.
  List<CuotaHistorial> historialDe(San san, Miembro m) => _historialDe(san, m);
}
