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

  RegistroPago? _leer(String sanId, int k, String de, String para) =>
      _libro[RegistroPago.claveDe(sanId, k, de, para)];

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

  /// La entrega en curso de [san] en este estado (en un san que se rifa, la que sigue a las rifas
  /// hechas aquí).
  int _fechaActual(San san) {
    if (!san.seRifa) return fechaActualDe(san);
    final int n = rifasDe(san).length;
    return n >= san.nFechas ? san.nFechas - 1 : n;
  }

  bool _vaPorQuienOrganiza(San san, Miembro para) =>
      para != san.organizadora &&
      (san.seRifa || (san.porNumeros && san.recibeViaDe(para) == PagoVia.organizadora));

  DateTime? _fechaDeEntrega(San san, int k) {
    final List<EntregaDelSan> es = entregasDe(san);
    return k >= 0 && k < es.length ? es[k].fecha : null;
  }

  /// El pago de [m] en la entrega [k], juntando lo que le paga a cada quien: el que va peor
  /// (no llegó, falta otro comprobante, enviado, confirmado). Nulo si alguno no tiene pago.
  RegistroPago? _pagoSuyo(San san, int k, Miembro m) {
    final List<EntregaDelSan> es = entregasDe(san);
    if (k < 0 || k >= es.length) return null;
    int rango(EstadoMovimiento e) => switch (e) {
          EstadoMovimiento.noLlego => 0,
          EstadoMovimiento.pideOtro => 1,
          EstadoMovimiento.enviado => 2,
          EstadoMovimiento.confirmado => 3,
        };
    RegistroPago? peor;
    for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, es[k], traspasosDe(san))) {
      if (t.$1 != m) continue;
      final RegistroPago? p = pagoEn(san, k, m, t.$2, fecha: es[k].fecha);
      if (p == null) return null;
      if (peor == null || rango(p.estado) < rango(peor.estado)) peor = p;
    }
    return peor;
  }

  /// A quién le llega lo que la persona de la sesión confirma en la entrega en curso de [san].
  Miembro _recibeEnCurso(San san) => _recibeEn(san, _fechaActual(san));

  /// A quién le llega lo que se confirma en la entrega [k] de [san]: quien organiza en un san que
  /// se rifa, la persona de la sesión en uno por números, quien cobra esa fecha en uno de turnos.
  Miembro _recibeEn(San san, int k) {
    if (san.seRifa) return san.organizadora;
    if (san.porNumeros) return yo;
    final List<EntregaDelSan> es = entregasDe(san);
    return k >= 0 && k < es.length && es[k].cobran.isNotEmpty
        ? es[k].cobran.first.$1
        : san.turnoProximo.miembro;
  }

  /// Si a la persona de la sesión le toca confirmar lo que [de] paga en la entrega [k] de [san]:
  /// solo quien recibe ese pago (o quien organiza, cuando el pago le llega a través de ella).
  bool _leTocaConfirmar(San san, int k, Miembro de) {
    if (san.seRifa) return puedeOrganizar(san);
    final List<EntregaDelSan> es = entregasDe(san);
    if (k < 0 || k >= es.length) return false;
    if (san.porNumeros) {
      if (k == _fechaActual(san)) {
        return transferenciasQueRecibe(san).any((Transferencia t) => t.de == de);
      }
      return transferenciasDeEntrega(san, es[k], traspasosDe(san)).any(((Miembro, Miembro, int) t) =>
          t.$1 == de &&
          (t.$2 == yo || (puedeOrganizar(san) && _vaPorQuienOrganiza(san, t.$2))));
    }
    // De turnos: quien recibe esa fecha es la persona de la sesión, y [de] le paga ahí.
    return de != yo && es[k].cobran.any(((Miembro, int) c) => c.$1 == yo);
  }

  /// La cuota que quien organiza le cubrió a [de] en la entrega [k] de [san], o nula. Desde que
  /// está cubierta, [de] le debe a quien la cubrió y no a quien cobra.
  RegistroPago? _cubiertaEn(San san, int k, Miembro de) {
    final RegistroPago? r = _leer(san.id, k, de.clave, RegistroPago.todos);
    return r != null && r.cubierta ? r : null;
  }

  /// El pago de [m] en la entrega en curso de [san], a quien recibe ahí.
  RegistroPago? _pagoEnCurso(San san, Miembro m) =>
      pagoEn(san, _fechaActual(san), m, _recibeEnCurso(san));

  void _conocer(Miembro m) => _personasDelLibro[m.clave] = m;

  /// La persona de [san] con ese identificador (también quien ya salió), o nula.
  Miembro? miembroDelLibro(San san, String clave) {
    if (san.organizadora.clave == clave) return san.organizadora;
    for (final Participacion p in san.participaciones) {
      if (p.miembro.clave == clave) return p.miembro;
    }
    for (final Turno t in san.turnos) {
      if (t.miembro.clave == clave) return t.miembro;
    }
    for (final Traspaso t in traspasosDe(san)) {
      if (t.de.clave == clave) return t.de;
      if (t.a.clave == clave) return t.a;
    }
    final Miembro? visto = _personasDelLibro[clave];
    if (visto != null) return visto;
    for (final Miembro m in <Miembro>[...Gente.todos, ...GenteConta.todos]) {
      if (m.clave == clave) return m;
    }
    return null;
  }

  /// Escribe en el libro cómo quedó el pago de [de] a [para] en la entrega [k] de [san]. Lo que
  /// ya traía (comprobante, cuándo lo mandó, referencia) se conserva. Una cuota cubierta no se
  /// paga a quien cobra: no se escribe nada y devuelve falso.
  bool _anotar(San san, int k, Miembro de, Miembro para, EstadoMovimiento e,
      {bool? comprobante, String? hora}) {
    if (_cubiertaEn(san, k, de) != null) return false;
    final RegistroPago? antes = pagoEn(san, k, de, para);
    final RegistroPago r = RegistroPago(
      sanId: san.id,
      entrega: k,
      de: de.clave,
      para: para.clave,
      estado: e,
      cuando: _soloDia(sinTerminar.hoy),
      comprobante: comprobante ?? (antes != null && !antes.cubierta && antes.comprobante),
      hora: hora ?? antes?.hora ?? '',
      referencia: antes?.referencia ?? '',
      repetido: antes?.repetido ?? false,
    );
    _libro[r.clave] = r;
    _conocer(de);
    _conocer(para);
    return true;
  }

  /// Escribe [e] para lo que [m] paga en la entrega [entrega] de [san] (la en curso si no se dice)
  /// a quien lo recibe ahí.
  bool _anotarEnCurso(San san, Miembro m, EstadoMovimiento e, {int? entrega}) {
    final int k = entrega ?? _fechaActual(san);
    return _anotar(san, k, m, _recibeEn(san, k), e);
  }

  /// Escribe [e] para [m] en la entrega [entrega] solo si a la persona de la sesión le toca
  /// confirmarlo. Falso si no le toca o si la cuota está cubierta.
  bool _confirmarSiToca(San san, Miembro m, EstadoMovimiento e, {int? entrega}) {
    final int k = entrega ?? _fechaActual(san);
    if (!_leTocaConfirmar(san, k, m)) return false;
    return _anotarEnCurso(san, m, e, entrega: k);
  }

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

  void _guardarLibro() {
    _almacen.guardar(
      claveLibro,
      jsonEncode(<String, Object?>{
        'v': 2,
        'pagos': <Object?>[for (final RegistroPago r in _libro.values) r.aJson()],
        'personas': <Object?>[for (final Miembro m in _personasDelLibro.values) miembroAJson(m)],
      }),
    );
  }

  void _leerLibro() {
    _libro.clear();
    _personasDelLibro.clear();
    _filasNoLeidas = 0;
    _libroConProblemas = false;
    _avisoLibroCerrado = false;
    final String? texto = _almacen.leer(claveLibro);
    if (texto == null) {
      _migrarGuardadosViejos();
    } else {
      _leerLibroGuardado(texto);
    }
    _pasarPagosDeSalidasViejas();
  }

  /// Una salida guardada antes de 0.16.4 con el pago enviado: el pago pasa al libro.
  void _pasarPagosDeSalidasViejas() {
    bool algo = false;
    for (int i = 0; i < _salidas.length; i++) {
      final SalidaDeSan s = _salidas[i];
      if (s.tomador == null) continue;
      final String clave = RegistroPago.claveDeTramite(s.sanId, s.id);
      if (s.estado == EstadoSalida.pagoEnviado) {
        if (_libro[clave] == null) _anotarPagoSalida(s, EstadoMovimiento.enviado, comprobante: s.comprobante);
        _salidas[i] = s.copia(estado: EstadoSalida.aceptada);
        algo = true;
      } else if (s.estado == EstadoSalida.completada && _libro[clave] == null) {
        _anotarPagoSalida(s, EstadoMovimiento.confirmado, comprobante: s.comprobante);
        algo = true;
      }
    }
    if (algo) _guardarSalidas();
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

  /// Lo guardado no se pudo leer entero: se copia tal cual (una sola vez) y se avisa. Nunca se
  /// borra en silencio.
  void _problemaAlLeer(String texto, int filas) {
    _libroConProblemas = true;
    _filasNoLeidas += filas;
    if (_almacen.leer(claveRespaldoLibro) == null) _almacen.guardar(claveRespaldoLibro, texto);
  }

  void _leerLibroGuardado(String texto) {
    Object? crudo;
    try {
      crudo = jsonDecode(texto);
    } catch (_) {
      _problemaAlLeer(texto, 1);
      return;
    }
    if (crudo is! Map || crudo['v'] != 2) {
      final Object? pagos = crudo is Map ? crudo['pagos'] : null;
      _problemaAlLeer(texto, pagos is List && pagos.isNotEmpty ? pagos.length : 1);
      return;
    }
    // Lo que se lee se conserva; lo que no, se cuenta.
    int malas = 0;
    final Object? personas = crudo['personas'];
    if (personas is List) {
      for (final Object? o in personas) {
        try {
          final Miembro m = miembroDeJson(Map<String, Object?>.from(o! as Map<Object?, Object?>));
          _personasDelLibro[m.clave] = m;
        } catch (_) {
          // Una persona que no se lee: sus pagos igual se leen por su identificador.
        }
      }
    }
    final Object? pagos = crudo['pagos'];
    if (pagos is List) {
      for (final Object? o in pagos) {
        final RegistroPago? r = RegistroPago.deJson(o);
        if (r == null) {
          malas++;
        } else {
          _libro[r.clave] = r;
        }
      }
    } else if (pagos != null) {
      malas++;
    }
    if (malas > 0) _problemaAlLeer(texto, malas);
  }

  /// La persona de [san] que un guardado de antes de 0.16.4 nombraba por su celular o su nombre.
  Miembro? _personaVieja(San san, String quien) {
    final List<Miembro> gente = <Miembro>[
      for (final Participacion p in san.participaciones) p.miembro,
      for (final Turno t in san.turnos) t.miembro,
    ];
    for (final Miembro m in gente) {
      if ((m.id.isNotEmpty && m.id == quien) || (m.telefono.isNotEmpty && m.telefono == quien)) return m;
    }
    // Por nombre solo si nadie más en el san se llama igual: con dos, el pago no se atribuye.
    final Set<String> conEseNombre = <String>{
      for (final Miembro m in gente)
        if (m.nombre == quien) m.clave,
    };
    if (conEseNombre.length != 1) return null;
    return gente.firstWhere((Miembro m) => m.nombre == quien);
  }

  /// Un guardado de antes de 0.16.4 (lo confirmado por nombre o por celular, y las cuotas
  /// cubiertas que vivían con las salidas) pasa al libro, por identificador, y queda guardado así.
  void _migrarGuardadosViejos() {
    bool algo = false;
    // Lo que no se puede atribuir a una sola persona (dos con el mismo nombre) no se adivina.
    int sinAtribuir = 0;
    DateTime hoy() => _soloDia(sinTerminar.hoy);
    EstadoMovimiento? estadoDe(Object? e) =>
        EstadoMovimiento.values.where((EstadoMovimiento x) => x.name == e).firstOrNull;
    void escribir(San san, int k, Miembro m, String para, EstadoMovimiento e, DateTime cuando) {
      final RegistroPago r = RegistroPago(
        sanId: san.id,
        entrega: k,
        de: m.clave,
        para: para,
        estado: e,
        cuando: cuando,
        comprobante: pagoEn(san, k, m, miembroDelLibro(san, para) ?? _recibeEnCurso(san))
                ?.comprobante ??
            false,
      );
      _libro[r.clave] = r;
      _conocer(m);
      algo = true;
    }

    // 1. Los sellos del libro de 0.16.x: «san|entrega|celular o nombre».
    try {
      final Object? crudo = jsonDecode(_almacen.leer(_claveLibroV1) ?? 'null');
      if (crudo is Map && crudo['v'] == 1 && crudo['sellos'] is Map) {
        (crudo['sellos'] as Map<Object?, Object?>).forEach((Object? k, Object? v) {
          if (k is! String || v is! Map) return;
          final List<String> partes = k.split('|');
          if (partes.length != 3) return;
          final San? san = sanPorId(partes[0]);
          final int? i = int.tryParse(partes[1]);
          final EstadoMovimiento? e = estadoDe(v['e']);
          final DateTime? c = v['c'] is String ? DateTime.tryParse(v['c']! as String) : null;
          if (san == null || i == null || e == null || c == null) return;
          final Miembro? m = _personaVieja(san, partes[2]);
          if (m == null) {
            sinAtribuir++;
          } else {
            escribir(san, i, m, RegistroPago.todos, e, c);
          }
        });
      }
    } catch (_) {
      // Un sello dañado se pierde; lo demás sigue.
    }

    // 2. Lo de «Confirmar pagos», por nombre, en la entrega en curso de cada san.
    try {
      final Object? crudo = jsonDecode(_almacen.leer(claveRevisiones) ?? 'null');
      if (crudo is Map && crudo['v'] == versionRevisiones) {
        void pasar(String sanId, Object? nombres, EstadoMovimiento e, Object? cuandos) {
          final San? san = sanPorId(sanId);
          if (san == null || nombres is! List) return;
          for (final Object? n in nombres) {
            if (n is! String) continue;
            final Miembro? m = _personaVieja(san, n);
            if (m == null) {
              sinAtribuir++;
              continue;
            }
            final Object? iso = cuandos is Map ? cuandos[n] : null;
            final DateTime c = (iso is String ? DateTime.tryParse(iso) : null) ?? hoy();
            escribir(san, _fechaActual(san), m, _recibeEnCurso(san).clave, e, c);
          }
        }

        final Object? ofi = crudo['oficina'];
        if (ofi is Map) {
          pasar(oficina.id, ofi['otro'], EstadoMovimiento.pideOtro, null);
          pasar(oficina.id, ofi['no'], EstadoMovimiento.noLlego, null);
          pasar(oficina.id, ofi['conf'], EstadoMovimiento.confirmado, null);
        }
        final Object? cuando = crudo['cuando'];
        for (final (String grupo, EstadoMovimiento e) in <(String, EstadoMovimiento)>[
          ('otro', EstadoMovimiento.pideOtro), // idiomas: no
          ('conf', EstadoMovimiento.confirmado), // idiomas: no
          ('no', EstadoMovimiento.noLlego), // idiomas: no
        ]) {
          final Object? porSan = crudo[grupo];
          if (porSan is! Map) continue;
          porSan.forEach((Object? id, Object? nombres) {
            if (id is String) pasar(id, nombres, e, cuando is Map ? cuando[id] : null);
          });
        }
      }
    } catch (_) {
      // Guardado dañado o de otra versión: se ignora.
    }

    // 3. Las cuotas cubiertas, que vivían con las salidas.
    try {
      final Object? crudo = jsonDecode(_almacen.leer(claveSalidas) ?? 'null');
      final Object? lista = crudo is Map ? crudo['cubiertas'] : null;
      if (lista is List) {
        for (final Object? o in lista) {
          if (o is! Map) continue;
          final Cubierta c = cubiertaDeJson(Map<String, Object?>.from(o));
          final San? san = sanPorId(c.sanId);
          if (san == null) continue;
          final Miembro? deudor = c.deudor.telefono.isNotEmpty
              ? _personaVieja(san, c.deudor.telefono)
              : _personaVieja(san, c.deudor.nombre);
          if (deudor == null) {
            sinAtribuir++;
            continue;
          }
          final RegistroPago r = RegistroPago(
            sanId: c.sanId,
            entrega: c.entrega,
            de: deudor.clave,
            para: RegistroPago.todos,
            estado: EstadoMovimiento.confirmado,
            cuando: c.cuando,
            cubrio: c.cubrio.clave,
            devuelta: c.pagada,
            devueltaCuando: c.pagada ? c.cuando : null,
          );
          _libro[r.clave] = r;
          _conocer(deudor);
          _conocer(c.cubrio);
          algo = true;
        }
      }
    } catch (_) {
      // Guardado dañado: se ignora.
    }
    if (sinAtribuir > 0) {
      _problemaAlLeer(
          jsonEncode(<String, Object?>{
            claveRevisiones: _almacen.leer(claveRevisiones),
            _claveLibroV1: _almacen.leer(_claveLibroV1),
            claveSalidas: _almacen.leer(claveSalidas),
          }),
          sinAtribuir);
    }
    if (algo) _guardarLibro();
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

  /// El día («3 dic») en que se escribió en el libro el pago de [m] en la entrega en curso de [san];
  /// el de hoy si no se sabe.
  String _diaConfirmado(San san, Miembro m) {
    final RegistroPago? p = _pagoEnCurso(san, m);
    return fechaSinDia(p == null || p.semilla ? sinTerminar.hoy : p.cuando);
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
  List<Rifa> rifasDe(San san) {
    return List<Rifa>.unmodifiable(_rifas.putIfAbsent(san.id, () {
      if (san.id != 'barrio') return <Rifa>[];
      final List<Rifa> hechas = <Rifa>[];
      final List<DateTime> fechas = san.fechasCobro;
      for (int i = 0; i < 3; i++) {
        if (i == 1) {
          // La del 21 nov fue con papelito: se anotó quién salió, no se calcula.
          hechas.add(Rifa(
            fecha: fechas[i],
            salieron: const <Boleto>[Boleto(Gente.pedro, 1)],
            clave: '',
            conPapelito: true,
            anotadaPor: yo,
          ));
          continue;
        }
        final List<Boleto> resta = bolsa(san, hechas);
        final String clave = san.claveDeRifa(fechas[i], resta.length, _sufijosDeMuestra[i]);
        hechas.add(Rifa(
          fecha: fechas[i],
          salieron: rifarEntrega(bolsa: resta, cuantos: san.numerosPorFecha, clave: clave),
          clave: clave,
        ));
      }
      return hechas;
    }));
  }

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
  Set<Miembro> pagaronDe(San san) {
    if (!san.seRifa) return <Miembro>{for (final Participacion p in san.participaciones) p.miembro};
    final int k = _fechaActual(san);
    final Miembro org = san.organizadora;
    return <Miembro>{
      for (final Participacion p in san.participaciones)
        if (p.miembro == org ||
            pagoEn(san, k, p.miembro, org)?.estado == EstadoMovimiento.confirmado)
          p.miembro,
    };
  }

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
  Rifa? rifarAhora(San san, {String? sufijo}) {
    final DateTime? fecha = proximaEntrega(san);
    if (fecha == null || !listoParaRifar(san)) return null;
    final List<Boleto> resta = bolsaDe(san);
    final String clave = san.claveDeRifa(fecha, resta.length, sufijo ?? generadorDeSufijo());
    final Rifa r = Rifa(
      fecha: fecha,
      salieron: rifarEntrega(bolsa: resta, cuantos: san.numerosPorFecha, clave: clave),
      clave: clave,
    );
    _guardarRifa(san, r);
    return r;
  }

  /// Rifa con papelito: se anota quién salió. Queda registrada con quién la anotó.
  /// En «por números» hay que anotar exactamente `numerosPorFecha` boletos distintos.
  Rifa? anotarPapelito(San san, List<Boleto> salieron) {
    final DateTime? fecha = proximaEntrega(san);
    if (fecha == null || !listoParaRifar(san)) return null;
    final List<Boleto> resta = bolsaDe(san);
    final int cuantos = san.numerosPorFecha < resta.length ? san.numerosPorFecha : resta.length;
    if (salieron.length != cuantos ||
        salieron.toSet().length != cuantos ||
        !salieron.every(resta.contains)) {
      return null;
    }
    final Rifa r = Rifa(
      fecha: fecha,
      salieron: List<Boleto>.of(salieron),
      clave: '',
      conPapelito: true,
      anotadaPor: san.organizadora,
    );
    _guardarRifa(san, r);
    return r;
  }

  void _guardarRifa(San san, Rifa r) {
    // Lo de esta entrega ya está en el libro. Los pagos de la próxima llegan simulados como
    // enviados, por confirmar (los mandaron todos); la cuota de quien organiza ya está contada.
    _rifas[san.id] = <Rifa>[...rifasDe(san), r];
    _guardarRifas();
    if (proximaEntrega(san) != null) {
      for (final Participacion p in san.participaciones) {
        if (p.miembro != san.organizadora) _anotarEnCurso(san, p.miembro, EstadoMovimiento.enviado);
      }
    }
    _guardarLibro();
    notifyListeners();
  }

  static const String claveRifas = 'misan.rifas.v1';

  /// Las rifas hechas en la app (las de muestra no se guardan: salen de su clave).
  void _guardarRifas() {
    _almacen.guardar(
      claveRifas,
      jsonEncode(<String, Object?>{
        'v': 1,
        'sanes': <String, Object?>{
          for (final MapEntry<String, List<Rifa>> e in _rifas.entries)
            e.key: <Object?>[
              for (final Rifa x in e.value.skip(e.key == 'barrio' ? 3 : 0))
                <String, Object?>{
                  'f': x.fecha.toIso8601String(),
                  'clave': x.clave,
                  'papelito': x.conPapelito,
                  if (x.anotadaPor != null) 'anoto': miembroAJson(x.anotadaPor!),
                  'salieron': <Object?>[
                    for (final Boleto b in x.salieron)
                      <String, Object?>{'n': b.n, ...miembroAJson(b.miembro)},
                  ],
                },
            ],
        },
      }),
    );
  }

  void _leerRifas() {
    _rifas.clear();
    final String? texto = _almacen.leer(claveRifas);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1 || crudo['sanes'] is! Map) return;
      (crudo['sanes'] as Map<Object?, Object?>).forEach((Object? id, Object? lista) {
        if (id is! String || lista is! List) return;
        final San? san = sanPorId(id);
        if (san == null) return;
        final List<Rifa> hechas = <Rifa>[...rifasDe(san)];
        for (final Object? o in lista) {
          final Map<String, Object?> j = Map<String, Object?>.from(o! as Map<Object?, Object?>);
          hechas.add(Rifa(
            fecha: DateTime.parse(j['f']! as String),
            clave: j['clave']! as String,
            conPapelito: j['papelito'] == true,
            anotadaPor: j['anoto'] == null
                ? null
                : miembroDeJson(Map<String, Object?>.from(j['anoto']! as Map<Object?, Object?>)),
            salieron: <Boleto>[
              for (final Object? b in j['salieron']! as List<Object?>)
                Boleto(
                  _deLaRifa(san, Map<String, Object?>.from(b! as Map<Object?, Object?>)),
                  (b as Map<Object?, Object?>)['n']! as int,
                ),
            ],
          ));
        }
        _rifas[id] = hechas;
      });
    } catch (_) {
      // Guardado dañado: se ignora y se empieza con las rifas de muestra.
      _rifas.clear();
    }
  }

  /// La persona del san que salió en una rifa guardada (la misma del san, no una copia).
  Miembro _deLaRifa(San san, Map<String, Object?> j) {
    final Miembro m = miembroDeJson(j);
    for (final Participacion p in san.participaciones) {
      if (p.miembro.clave == m.clave) return p.miembro;
    }
    return m;
  }

  /// Avisos de la bandeja por las rifas hechas en esta sesión.
  List<Aviso> get _avisosDeRifa {
    final List<Rifa> hechas = rifasDe(barrio);
    final List<Aviso> r = <Aviso>[];
    for (int i = 3; i < hechas.length; i++) {
      final Rifa x = hechas[i];
      r.add(Aviso(
        id: 'rifa-${x.fecha.month}-${x.fecha.day}',
        tipo: TipoAviso.turno,
        grupo: GrupoAviso.hoy,
        texto: tr('Salió {salieron} '
            'en la rifa del {fechaCorta}', {'salieron': x.salieron.map((Boleto b) => b.miembro.corto).join(tr(' y ')), 'fechaCorta': fechaCorta(x.fecha)}),
        hora: tr('ahora'),
        cuando: DateTime(2026, 12, 3, 23, 59),
        ruta: '/san/barrio',
      ));
    }
    return r;
  }

  // ---------- Cuotas de un san de turnos: vistas del libro ----------

  /// Las cuotas de la entrega en curso de un san de turnos, una por persona, calculadas del libro
  /// con la estructura vigente del san ([sanPorId]: con las salidas ya hechas). Vacío en los
  /// sanes por números y en los que se rifan. Atrasado es quien tiene cuotas vencidas sin pagar
  /// ([deudasDe]), también la que quien organiza le cubrió y todavía no le paga.
  List<CuotaMiembro> cuotasDe(San san) {
    if (san.porNumeros || san.seRifa) return <CuotaMiembro>[];
    final List<EntregaDelSan> entregas = entregasDe(san);
    final int k = _fechaActual(san);
    if (k < 0 || k >= entregas.length) return <CuotaMiembro>[];
    final EntregaDelSan e = entregas[k];
    final Miembro recibe = _recibeEnCurso(san);
    final List<Miembro> gente = <Miembro>[];
    void sumar(Miembro m) {
      if (!gente.any((Miembro x) => x.clave == m.clave)) gente.add(m);
    }

    for (final CuotaMiembro c in san.cuotas) {
      sumar(c.miembro);
    }
    for (final Participacion p in san.participaciones) {
      if (p.numeros > 0) sumar(p.miembro);
    }
    // Quien ya salió no está: sus cuotas viejas siguen en el cuadre, no en Cuotas.
    final Set<String> estan = <String>{
      for (final Participacion p in san.participaciones)
        if (p.numeros > 0) p.miembro.clave,
    };
    gente.removeWhere((Miembro m) => !estan.contains(m.clave));
    return <CuotaMiembro>[
      for (final Miembro m in gente) _cuotaDe(san, k, e, m, recibe),
    ];
  }

  CuotaMiembro _cuotaDe(San san, int k, EntregaDelSan e, Miembro m, Miembro recibe) {
    if (m.clave == recibe.clave) {
      return CuotaMiembro(
          m,
          EstadoCuota.propia,
          m == yo
              ? tr('Tu propia cuota · cuenta como pagada')
              : tr('Cobra en esta fecha · su cuota se descuenta de lo que cobra'));
    }
    // Cubierta en esta entrega: a quien cobra ya le llegó; la persona le debe a quien la cubrió.
    final RegistroPago? cubierta = _cubiertaEn(san, k, m);
    if (cubierta != null) {
      final Miembro? quien = miembroDelLibro(san, cubierta.cubrio);
      return CuotaMiembro(m, EstadoCuota.confirmado, tr('La cubrió {v1}', {'v1': quien?.corto ?? tr('quien organiza')}));
    }
    final RegistroPago? p = pagoEn(san, k, m, recibe, fecha: e.fecha);
    if (p != null && !p.cubierta) {
      switch (p.estado) {
        case EstadoMovimiento.confirmado:
          return CuotaMiembro(
              m, EstadoCuota.confirmado, p.nota.isNotEmpty ? p.nota : tr('Confirmado {horaConfirmacion}', {'horaConfirmacion': _horaConfirmacion}));
        case EstadoMovimiento.enviado:
          return CuotaMiembro(
            m,
            EstadoCuota.porConfirmar,
            p.nota.isNotEmpty ? p.nota : tr('Envió el {fechaSinDia}', {'fechaSinDia': fechaSinDia(p.cuando)}),
            capturaRepetida: p.repetido,
          );
        case EstadoMovimiento.noLlego:
          return CuotaMiembro(m, EstadoCuota.noLlego, tr('Marcado {horaConfirmacion}', {'horaConfirmacion': _horaConfirmacion}));
        case EstadoMovimiento.pideOtro:
          return CuotaMiembro(m, EstadoCuota.pendiente, tr('Le pediste otro comprobante'));
      }
    }
    final List<DeudaDeCuota> deudas = deudasDe(san, m);
    if (p != null && p.cubierta && p.devuelta && deudas.isEmpty) {
      return CuotaMiembro(m, EstadoCuota.confirmado, tr('Le pagó a quien cubrió su cuota'));
    }
    final String esta = tr('la del {fechaSinDia}', {'fechaSinDia': fechaSinDia(e.fecha)});
    if (deudas.isEmpty) return CuotaMiembro(m, EstadoCuota.pendiente, tr('Vence el {fechaSinDia}', {'fechaSinDia': fechaSinDia(e.fecha)}));
    final List<String> partes = <String>[
      for (final DeudaDeCuota d in deudas)
        if (d.cubiertaPor == null)
          tr('la del {fechaSinDia}', {'fechaSinDia': fechaSinDia(d.fecha)})
        else
          tr('la del {fechaSinDia} (la cubrió {corto})', {'fechaSinDia': fechaSinDia(d.fecha), 'corto': d.cubiertaPor!.corto}),
      if (!deudas.any((DeudaDeCuota d) => d.entrega == k)) esta,
    ];
    final String lista = partes.length == 1
        ? partes.first
        : tr('{partes} y {partes2}', {'partes': partes.sublist(0, partes.length - 1).join(', '), 'partes2': partes.last});
    return CuotaMiembro(m, EstadoCuota.atrasado, tr('Debe {lista}', {'lista': lista}));
  }

  /// El San de la oficina como está hoy (con las salidas ya hechas).
  San get _oficina => sanPorId(oficina.id) ?? oficina;

  List<CuotaMiembro> get cuotasOficina => cuotasDe(_oficina);

  int _contarEn(San san, bool Function(EstadoCuota e) f) =>
      cuotasDe(san).where((CuotaMiembro c) => f(c.estado)).length;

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
  List<PagoRevisable> pagosParaRevisar(San san) {
    // Solo los pagos que le llegan a la persona de la sesión; nunca la lista de todos.
    if (!puedeConfirmar(san)) return <PagoRevisable>[];
    final int k = _fechaActual(san);
    final Miembro recibe = _recibeEnCurso(san);
    if (san.seRifa) {
      return <PagoRevisable>[
        for (final Participacion p in san.participaciones)
          if (p.miembro == san.organizadora)
            PagoRevisable(de: p.miembro, monto: san.cuotaDe(p.miembro), estado: EstadoRevision.propia)
          else
            _revisable(p.miembro, san.cuotaDe(p.miembro), pagoEn(san, k, p.miembro, recibe)),
      ];
    }
    if (san.porNumeros) {
      return <PagoRevisable>[
        for (final Transferencia t in transferenciasQueRecibe(san))
          _revisable(t.de, t.monto, pagoEn(san, k, t.de, recibe)),
      ];
    }
    // San de turnos: los pagos que le mandaron a quien cobra (lo confirmado de la historia no se
    // revisa otra vez).
    final List<EntregaDelSan> entregas = entregasDe(san);
    if (k < 0 || k >= entregas.length) return <PagoRevisable>[];
    final List<PagoRevisable> r = <PagoRevisable>[];
    for (final CuotaMiembro c in cuotasDe(san)) {
      if (c.estado == EstadoCuota.propia) continue;
      final RegistroPago? p = pagoEn(san, k, c.miembro, recibe, fecha: entregas[k].fecha);
      if (p == null || p.cubierta || (p.semilla && p.estado == EstadoMovimiento.confirmado)) continue;
      final PagoRevisable x = _revisable(c.miembro, san.cuotaDe(c.miembro), p);
      r.add(PagoRevisable(
        de: x.de,
        monto: x.monto,
        estado: x.estado,
        tieneComprobante: x.tieneComprobante,
        cuando: x.cuando,
        referencia: x.referencia,
        repetido: p.repetido,
        usadaEn: p.repetido ? _fechaAnterior(san) : '',
        pidioOtro: x.pidioOtro,
      ));
    }
    return r;
  }

  PagoRevisable _revisable(Miembro m, int monto, RegistroPago? p) => PagoRevisable(
        de: m,
        monto: monto,
        estado: switch (p?.estado) {
          EstadoMovimiento.confirmado => EstadoRevision.confirmado,
          EstadoMovimiento.noLlego => EstadoRevision.noLlego,
          _ => EstadoRevision.porRevisar,
        },
        tieneComprobante: p?.comprobante ?? false,
        cuando: p?.hora ?? '',
        referencia: p?.referencia ?? '',
        pidioOtro: p?.estado == EstadoMovimiento.pideOtro,
      );

  /// Guarda en el libro lo que se confirmó al final de «Confirmar pagos»: los que [llegaron]
  /// quedan confirmados y los que [noLlegaron] quedan como no llegados (y se les avisa). Va por
  /// persona y por san: nunca toca a otra persona que se llame igual.
  /// [entrega] es la de esos pagos (la en curso si no se dice; una atrasada, la suya). Solo
  /// escribe lo que le toca confirmar a la persona de la sesión y nunca sobre una cuota cubierta:
  /// devuelve falso si algo no se escribió.
  bool confirmarRevision(San san,
      {required Iterable<Miembro> llegaron, required Iterable<Miembro> noLlegaron, int? entrega}) {
    bool todo = true;
    for (final Miembro m in llegaron) {
      todo = _confirmarSiToca(san, m, EstadoMovimiento.confirmado, entrega: entrega) && todo;
    }
    for (final Miembro m in noLlegaron) {
      todo = _confirmarSiToca(san, m, EstadoMovimiento.noLlego, entrega: entrega) && todo;
    }
    _guardarLibro();
    notifyListeners();
    return todo;
  }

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
      {Miembro? de, bool comoQuienPaga = false, bool comprobante = true}) {
    de ??= yo;
    if (de != yo && !comoQuienPaga) return false;
    if (_cubiertaEn(san, k, de) != null) return false;
    final List<DeudaDeCuota> deudas = <DeudaDeCuota>[
      for (final DeudaDeCuota d in deudasDe(san, de))
        if (d.entrega == k && d.cubierta == null) d,
    ];
    if (deudas.isEmpty) return false;
    for (final DeudaDeCuota d in deudas) {
      _anotar(san, k, de, d.para, EstadoMovimiento.enviado, comprobante: comprobante);
    }
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Las cuotas atrasadas que le mandaron a la persona de la sesión, cada una en su entrega
  /// («Cuota del 15 nov · atrasada»), para confirmarlas o marcar que no llegaron.
  List<PagoRevisable> pagosAtrasadosParaRevisar(San san) {
    final List<EntregaDelSan> es = entregasDe(san);
    final int actual = _fechaActual(san);
    final List<PagoRevisable> r = <PagoRevisable>[];
    for (final EntregaDelSan e in es) {
      if (e.indice >= actual) break;
      for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, traspasosDe(san))) {
        if (!_leTocaConfirmar(san, e.indice, t.$1)) continue;
        final RegistroPago? p = pagoEn(san, e.indice, t.$1, t.$2, fecha: e.fecha);
        if (p == null || p.semilla || p.cubierta) continue;
        if (p.estado == EstadoMovimiento.confirmado) continue;
        final PagoRevisable x = _revisable(t.$1, t.$3, p);
        r.add(PagoRevisable(
          de: x.de,
          monto: x.monto,
          estado: x.estado,
          tieneComprobante: x.tieneComprobante,
          cuando: x.cuando,
          referencia: x.referencia,
          pidioOtro: x.pidioOtro,
          entrega: e.indice,
          etiqueta: tr('Cuota del {fechaSinDia} · atrasada', {'fechaSinDia': fechaSinDia(e.fecha)}),
        ));
      }
    }
    return r;
  }

  /// La fecha de la cuota anterior a la próxima de [san] («30 nov»), de sus turnos.
  static String _fechaAnterior(San san) {
    final int i = san.turnos.indexWhere((Turno t) => t.numero == san.proximo - 1);
    return i < 0 ? '' : san.turnos[i].fecha;
  }

  /// Las cuotas de fechas pasadas que la persona de la sesión debe o ya envió sin confirmar,
  /// de todos sus sanes. Solo lee el libro.
  List<CuotaAtrasadaYo> cuotasAtrasadasDeYokasta({Iterable<San>? sanes}) {
    final List<CuotaAtrasadaYo> r = <CuotaAtrasadaYo>[];
    for (final San san in sanes ?? sanesTodos) {
      final int actual = _fechaActual(san);
      for (final DeudaDeCuota d in deudasDe(san, yo)) {
        if (d.cubierta != null || d.entrega >= actual) continue;
        r.add(CuotaAtrasadaYo(
            san: san, entrega: d.entrega, fecha: d.fecha, para: d.para, monto: d.monto, enviada: false));
      }
      for (final EntregaDelSan e in entregasDe(san)) {
        if (e.indice >= actual) break;
        for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, e, traspasosDe(san))) {
          if (t.$1 != yo) continue;
          final RegistroPago? p = pagoEn(san, e.indice, t.$1, t.$2, fecha: e.fecha);
          if (p == null || p.semilla || p.cubierta || p.estado != EstadoMovimiento.enviado) continue;
          r.add(CuotaAtrasadaYo(
              san: san, entrega: e.indice, fecha: e.fecha, para: t.$2, monto: t.$3, enviada: true));
        }
      }
    }
    return r;
  }

  /// Cómo quedó el pago de [m] en [san] después de «Confirmar pagos»; nulo si no se ha tocado.
  EstadoRevision? revisionDe(San san, Miembro m) {
    final RegistroPago? p = _pagoEnCurso(san, m);
    if (p == null || p.semilla || p.cubierta) return null;
    return switch (p.estado) {
      EstadoMovimiento.confirmado => EstadoRevision.confirmado,
      EstadoMovimiento.noLlego => EstadoRevision.noLlego,
      _ => null,
    };
  }

  /// Lo que paga [m] en la próxima fecha de [san], para los avisos.
  int _montoDe(San san, Miembro m) {
    if (san.porNumeros) {
      return planDePagos(san: san, cobranEsaFecha: san.cobros[san.proximaFecha])
          .where((Transferencia t) => t.de == m && t.para == yo)
          .fold(0, (int a, Transferencia t) => a + t.monto);
    }
    return san.cuotaDe(m);
  }

  /// Cuánto de lo que te llega en la próxima fecha de [san] ya está confirmado. Nulo si no te
  /// llega nada ahí.
  AvanceDeCobro? avanceDe(San san) {
    if (!puedeConfirmar(san)) return null;
    if (san.seRifa || san.porNumeros) {
      final List<PagoRevisable> pagos =
          pagosParaRevisar(san).where((PagoRevisable p) => !p.propia).toList();
      if (pagos.isEmpty) return null;
      // Con ganancia, lo que te llega es lo que pagan los demás menos lo que le pasas a quien organiza.
      final int ganancia = san.porNumeros
          ? (desgloseDeCobro(san, yo, san.proximaFecha)?.ganancia ?? 0)
          : 0;
      int sinGanancia(int v) => v > ganancia ? v - ganancia : 0;
      return AvanceDeCobro(
        moneda: san.moneda,
        total: sinGanancia(pagos.fold(0, (int a, PagoRevisable p) => a + p.monto)),
        confirmado: sinGanancia(pagos
            .where((PagoRevisable p) => p.estado == EstadoRevision.confirmado)
            .fold(0, (int a, PagoRevisable p) => a + p.monto)),
      );
    }
    final DesgloseCobro? d = desgloseTuyo(san);
    if (d == null) return null;
    return AvanceDeCobro(
        total: d.neto, confirmado: cuentaDeFecha(san, cuotasDe(san)).confirmadoNeto, moneda: san.moneda);
  }

  /// Los avisos que recibiría cada persona cuando confirmas o marcas sus pagos (demostración).
  List<Aviso> get _avisosDeRevision {
    final DateTime h = sinTerminar.hoy;
    final List<Aviso> r = <Aviso>[];
    final Map<String, San> sanes = <String, San>{
      for (final San s in <San>[oficina, barrio, ...sanesTodos]) s.id: sanPorId(s.id) ?? s,
    };
    for (final San san in sanes.values) {
      final int k = _fechaActual(san);
      final Set<String> vistos = <String>{};
      for (final RegistroPago x in _libro.values) {
        if (x.sanId != san.id || x.entrega != k || x.tramite.isNotEmpty || x.cubierta) continue;
        if (!vistos.add(x.de)) continue;
        final Miembro? m = miembroDelLibro(san, x.de);
        if (m == null) continue;
        final String quien = m.corto;
        final String pago = tr('su pago de {dinero} en «{nombre}»', {'dinero': san.dinero(_montoDe(san, m)), 'nombre': san.nombre});
        final String texto;
        final TipoAviso tipo;
        if (x.estado == EstadoMovimiento.confirmado) {
          texto = tr('Le avisamos a {quien}: {pago} fue confirmado.', {'quien': quien, 'pago': pago});
          tipo = TipoAviso.confirmado;
        } else if (x.estado == EstadoMovimiento.noLlego) {
          texto = tr('Le avisamos a {quien}: {pago} no llegó. Puede volver a mandar el comprobante.', {'quien': quien, 'pago': pago});
          tipo = TipoAviso.captura;
        } else if (x.estado == EstadoMovimiento.pideOtro) {
          texto = tr('Le avisamos a {quien}: falta otro comprobante de {pago}.', {'quien': quien, 'pago': pago});
          tipo = TipoAviso.captura;
        } else {
          continue;
        }
        r.add(Aviso(
          id: 'revision-${san.id}-${m.clave}',
          tipo: tipo,
          grupo: GrupoAviso.hoy,
          texto: texto,
          hora: tr('ahora'),
          cuando: DateTime(h.year, h.month, h.day, 23, 58),
          ruta: rutaDeSan(san),
        ));
      }
    }
    return r;
  }

  /// La fila del historial de [m] en [san] para la fecha [fecha] si «Confirmar pagos» la tocó.
  CuotaHistorial? _filaDeRevision(San san, Miembro m, String fecha) {
    switch (revisionDe(san, m)) {
      case EstadoRevision.confirmado:
        return CuotaHistorial(
          fecha: fecha,
          estado: EstadoCuota.confirmado,
          confirmo: 'tú', // idiomas: no
          confirmadoEn: _diaConfirmado(san, m),
          conCaptura: true,
          deRevision: true,
        );
      case EstadoRevision.noLlego:
        return CuotaHistorial(fecha: fecha, estado: EstadoCuota.noLlego, conCaptura: true);
      default:
        return null;
    }
  }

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

  /// El San familiar como está hoy.
  San get _familiar => sanPorId(familiar.id) ?? familiar;

  /// Tu pago de la entrega en curso del San familiar, tal como está en el libro.
  PagoFamiliar get pagoFamiliar {
    final RegistroPago? p = _pagoEnCurso(_familiar, yo);
    if (p == null || p.cubierta) return PagoFamiliar.pendiente;
    return switch (p.estado) {
      EstadoMovimiento.confirmado => PagoFamiliar.confirmado,
      EstadoMovimiento.enviado => PagoFamiliar.enviado,
      _ => PagoFamiliar.pendiente,
    };
  }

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

  Map<String, bool> get _sinAppLeido {
    final Map<String, bool>? ya = _sinApp;
    if (ya != null) return ya;
    final Map<String, bool> m = <String, bool>{};
    try {
      final Object? j = jsonDecode(_almacen.leer(claveSinApp) ?? 'null');
      if (j is Map) {
        for (final MapEntry<Object?, Object?> e in j.entries) {
          if (e.key is String && e.value is bool) m[e.key! as String] = e.value! as bool;
        }
      }
    } on FormatException {
      // Un guardado que no se entiende se ignora.
    }
    return _sinApp = m;
  }

  /// La muestra: en el San familiar, Nena no usa la app (la lleva quien organiza).
  static const Set<String> _sinAppDeMuestra = <String>{'familiar|g-nena'};

  /// Si [m] no usa la app en el san [sanId]: lo cambiado a mano, lo puesto al armar o la muestra.
  bool esSinApp(String sanId, Miembro m) {
    final bool? aMano = _sinAppLeido['$sanId|${m.clave}'];
    if (aMano != null) return aMano;
    final Armado? a = _armados[sanId];
    if (a != null) {
      for (final PersonaArmada p in a.personas) {
        if (p.miembro.clave == m.clave) return p.sinApp;
      }
    }
    return _sinAppDeMuestra.contains('$sanId|${m.clave}');
  }

  /// «Ahora tiene la app» (falso) o «La llevo yo» (verdadero).
  void ponerSinApp(String sanId, Miembro m, bool si) {
    _sinAppLeido['$sanId|${m.clave}'] = si;
    _almacen.guardar(claveSinApp, jsonEncode(_sinAppLeido));
    notifyListeners();
  }

  /// Quien organiza anota que [m] (sin la app) ya le pagó la cuota de la fecha en curso.
  void anotarPagoPor(San san, Miembro m) {
    final int k = _fechaActual(san);
    final RegistroPago r = RegistroPago(
      sanId: san.id,
      entrega: k,
      de: m.clave,
      para: RegistroPago.todos,
      estado: EstadoMovimiento.confirmado,
      cuando: _soloDia(sinTerminar.hoy),
      anotadoPor: yo.clave,
    );
    _libro[r.clave] = r;
    _conocer(m);
    _guardarLibro();
    notifyListeners();
  }

  /// Quién anotó el pago de [m] en la fecha en curso de [san] (su nombre corto), o nulo.
  String? anotadoPorEnCurso(San san, Miembro m) {
    final int k = _fechaActual(san);
    for (final RegistroPago r in _libro.values) {
      if (r.sanId == san.id && r.entrega == k && r.de == m.clave && r.anotadoPor.isNotEmpty) {
        if (r.anotadoPor == yo.clave) return yo.corto;
        return miembroDelLibro(san, r.anotadoPor)?.corto ?? '';
      }
    }
    return null;
  }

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

  /// Lo que se sorteó (clave y lista que entró) sobrevive a recargar la página.
  void _guardarSorteos() {
    _almacen.guardar(
      claveSorteos,
      jsonEncode(<String, Object?>{
        'v': 1,
        'sorteos': <String, Object?>{
          for (final MapEntry<String, SorteoGuardado> e in _sorteos.entries)
            e.key: <String, Object?>{'clave': e.value.clave, 'antes': armadoAJson(e.value.antes)},
        },
      }),
    );
  }

  void _leerSorteos() {
    final String? texto = _almacen.leer(claveSorteos);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1 || crudo['sorteos'] is! Map) return;
      final Map<String, SorteoGuardado> leidos = <String, SorteoGuardado>{};
      (crudo['sorteos'] as Map<Object?, Object?>).forEach((Object? k, Object? v) {
        if (k is String && v is Map) {
          final Map<String, Object?> m = Map<String, Object?>.from(v);
          leidos[k] = SorteoGuardado(m['clave']! as String,
              armadoDeJson(Map<String, Object?>.from(m['antes']! as Map<Object?, Object?>)));
        }
      });
      _sorteos
        ..clear()
        ..addAll(leidos);
    } catch (_) {
      // Guardado dañado: se ignora.
    }
  }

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

  List<DivisionDeNumero> get _vistasDivisiones =>
      <DivisionDeNumero>[for (final DivisionDeNumero d in _divisiones) _divisionConPago(d)];

  /// [d] con su pago leído del libro (el pago de una división vive solo ahí). Sin renglón en el
  /// libro, el pago está por hacer (o no hace falta) y el comprobante es solo el que se adjuntó.
  DivisionDeNumero _divisionConPago(DivisionDeNumero d) {
    final RegistroPago? p = _libro[RegistroPago.claveDeTramite(d.contexto.clave, d.id)];
    if (p == null) return d;
    if (p.estado == EstadoMovimiento.confirmado) {
      return d.copia(
          pagoEstado: EstadoPagoDivision.confirmado,
          pagoComprobante: p.comprobante,
          cuandoConfirmo: p.cuando);
    }
    if (p.estado == EstadoMovimiento.enviado) {
      return d.copia(pagoEstado: EstadoPagoDivision.enviado, pagoComprobante: p.comprobante);
    }
    return d;
  }

  /// Escribe en el libro el pago de la persona nueva a quien divide.
  void _anotarPagoDivision(DivisionDeNumero d, EstadoMovimiento e, {required bool comprobante}) {
    final Miembro nueva = miembroDeDivision(d);
    final RegistroPago r = RegistroPago(
      sanId: d.contexto.clave,
      entrega: -1,
      de: nueva.clave,
      para: d.contexto.de.clave,
      estado: e,
      cuando: _soloDia(sinTerminar.hoy),
      comprobante: comprobante,
      tramite: d.id,
      monto: d.pagoMonto,
    );
    _libro[r.clave] = r;
    _conocer(nueva);
    _conocer(d.contexto.de);
    _guardarLibro();
  }

  static const String claveDivisiones = 'misan.divisiones.v1';

  void _guardarDivisiones() {
    _almacen.guardar(
      claveDivisiones,
      jsonEncode(<String, Object?>{
        'v': 1,
        'divisiones': <Object?>[for (final DivisionDeNumero d in _divisiones) divisionAJson(d)],
      }),
    );
  }

  void _leerDivisiones() {
    _divisiones.clear();
    _miembrosDeDivision.clear();
    final String? texto = _almacen.leer(claveDivisiones);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1 || crudo['divisiones'] is! List) return;
      for (final Object? o in crudo['divisiones']! as List<Object?>) {
        _divisiones.add(divisionDeJson(Map<String, Object?>.from(o! as Map<Object?, Object?>)));
      }
      _seqDivision = _divisiones.length;
    } catch (_) {
      // Guardado dañado: se empieza sin divisiones.
      _divisiones.clear();
    }
  }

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
  int mitadesCedidas(String clave) {
    int n = 0;
    for (final DivisionDeNumero d in _vistasDivisiones) {
      if (d.contexto.clave == clave &&
          d.contexto.de == yo &&
          d.fase == EstadoDivision.aceptada) {
        n += d.mitadesPasa;
      }
    }
    return n;
  }

  /// Las divisiones que esperan a quien organiza uno de los sanes de Yokasta: solo si
  /// puede organizarlo, y nunca las suyas.
  List<DivisionDeNumero> get divisionesPorOrganizar => <DivisionDeNumero>[
        for (final DivisionDeNumero d in _vistasDivisiones)
          if (d.abierta && !d.orgAcepto && _laOrganizaYokasta(d)) d,
      ];

  /// Yokasta puede aceptar [d]: el san es de los que organiza y no es ella quien divide.
  bool _laOrganizaYokasta(DivisionDeNumero d) {
    if (d.contexto.de == yo) return false;
    final San? san = sanDeDivision(d.contexto.sanId);
    return san != null && puedeOrganizar(san);
  }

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
  DivisionDeNumero? sembrarDivisionPorOrganizar() {
    for (final DivisionDeNumero d in divisionesPorOrganizar) {
      return d;
    }
    for (final San san in <San>[...sanesQueAdministras, sanDeDivision('cooperativa')!]) {
      if (san.proximo > 0) continue;
      for (final Participacion p in san.participaciones) {
        final ContextoDivision? c = contextoDeSan(san, de: p.miembro);
        if (p.miembro == yo || c == null || !c.puedeDividir) continue;
        if (_vistasDivisiones.any((DivisionDeNumero d) =>
            d.abierta && d.contexto.clave == c.clave && d.contexto.de == p.miembro)) {
          continue;
        }
        final DivisionDeNumero d = crearDivision(c,
            nombre: 'Nena Rosario', celular: '+18095550166', mitadesPasa: c.mitades > 2 ? 2 : 1); // idiomas: no
        _cambiarDivision(d.id, (DivisionDeNumero x) => x.copia(otraAcepto: true));
        return divisionPorId(d.id);
      }
    }
    return null;
  }

  /// Demostración: Rafael R. (o quien se pueda) pide salir de un san que Yokasta organiza y ya
  /// anda. Reutiliza la solicitud abierta; nulo si ninguno de esos sanes lo permite.
  SalidaDeSan? sembrarSalidaPorOrganizar() {
    for (final SalidaDeSan s in salidasPorOrganizar) {
      return s;
    }
    final List<(San, Miembro)> opciones = <(San, Miembro)>[];
    for (final San san in sanesQueAdministras) {
      final ContextoDivision? c = contextoDeSan(san);
      if (c == null || !c.empezo) continue;
      for (final Participacion p in san.participaciones) {
        if (p.miembro == yo) continue;
        if (salidaAbiertaDe(san.id, p.miembro) != null) continue;
        if (!cuentaDeSalida(san, p.miembro).puedeSalir) continue;
        opciones.add((san, p.miembro));
      }
    }
    if (opciones.isEmpty) return null;
    final (San, Miembro) elegida = opciones.firstWhere(
      ((San, Miembro) o) => o.$2 == Gente.rafael,
      orElse: () => opciones.first,
    );
    return pedirSalir(elegida.$1, elegida.$2);
  }

  /// Demostración: te invitan a llevar la mitad de un número (lo que sale en Avisos).
  DivisionDeNumero sembrarInvitacionParaTi() {
    final DivisionDeNumero? ya = invitacionParaTi;
    if (ya != null) return ya;
    final DivisionDeNumero d = crearDivision(
      const ContextoDivision(
        clave: 'invitacion-rafael',
        sanNombre: 'San de la cuadra', // idiomas: no
        mitades: 2,
        cuotaNumero: 1000,
        cobroNumero: 10000,
        empezo: false,
        organiza: Gente.ana,
        enlace: 'misan.do/u/CUADRA2026',
        de: Gente.rafael,
      ),
      nombre: yo.nombre,
      celular: yo.telefono,
      mitadesPasa: 1,
    );
    _cambiarDivision(d.id, (DivisionDeNumero x) => DivisionDeNumero(
          id: x.id,
          contexto: x.contexto,
          nombre: x.nombre,
          celular: x.celular,
          mitadesPasa: x.mitadesPasa,
          paraTi: true,
        ));
    return divisionPorId(d.id)!;
  }

  DivisionDeNumero crearDivision(
    ContextoDivision contexto, {
    required String nombre,
    required String celular,
    required int mitadesPasa,
  }) {
    // Validación de verdad: nadie queda con 0, con menos de ½ ni con 1½.
    if (!contexto.parteValida(mitadesPasa)) {
      throw ArgumentError('Esa división dejaría a alguien con una cantidad que no se puede.');
    }
    _seqDivision++;
    final DivisionDeNumero d = DivisionDeNumero(
      id: 'division-$_seqDivision',
      contexto: contexto,
      nombre: nombre,
      celular: leerCelular(celular) ?? celular,
      mitadesPasa: mitadesPasa,
    );
    _divisiones.add(d);
    _guardarDivisiones();
    notifyListeners();
    return d;
  }

  /// Cambia lo guardado de una división (su pago se escribe en el libro, no aquí). [cambio]
  /// recibe la división como está, con su pago.
  void _cambiarDivision(String id, DivisionDeNumero Function(DivisionDeNumero) cambio) {
    final int i = _divisiones.indexWhere((DivisionDeNumero d) => d.id == id);
    if (i < 0) return;
    final DivisionDeNumero antes = _divisiones[i];
    final DivisionDeNumero vista = _divisionConPago(antes);
    final DivisionDeNumero nueva = cambio(vista);
    // Lo que viene del libro no se copia a la división: se queda lo que ella tenía.
    _divisiones[i] = identical(vista, antes)
        ? nueva
        : nueva.copia(
            pagoEstado: nueva.pagoEstado == vista.pagoEstado ? antes.pagoEstado : nueva.pagoEstado,
            pagoComprobante:
                nueva.pagoComprobante == vista.pagoComprobante ? antes.pagoComprobante : nueva.pagoComprobante,
          );
    _guardarDivisiones();
    notifyListeners();
  }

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

  bool _responde(DivisionDeNumero d, {required bool acepta}) {
    final String id = d.id;
    if (!acepta) {
      _cambiarDivision(id, (DivisionDeNumero x) => x.copia(orgRechazo: true));
      return false;
    }
    if (d.contexto.empezo) return _aceptarAndando(d);
    // Si quien divide ya no lleva esos números, no se calla: queda «No se pudo aplicar…».
    // (Una invitación todavía en formación no es un san de la persona: ahí no se comprueba.)
    final San? san = sanPorId(d.contexto.clave);
    final int unidades = san == null ? 1 : d.mitadesPasa * san.escala ~/ 2;
    if (san != null && (unidades <= 0 || san.numerosDe(d.contexto.de) < unidades)) {
      _cambiarDivision(id, (DivisionDeNumero x) => x.copia(orgAcepto: true, sinAplicar: true));
      return false;
    }
    _cambiarDivision(id, (DivisionDeNumero x) => x.copia(orgAcepto: true));
    return true;
  }

  /// Con el san ya andando: quien divide no puede haber cobrado, y la persona nueva le paga su
  /// parte de lo ya pagado. Hasta que le llegue ese pago, la división no se aplica.
  bool _aceptarAndando(DivisionDeNumero d) {
    final San? san = sanPorId(d.contexto.clave);
    if (san == null) return false;
    final int unidades = d.mitadesPasa * san.escala ~/ 2;
    if (unidades <= 0 || san.numerosDe(d.contexto.de) < unidades) {
      _cambiarDivision(d.id, (DivisionDeNumero x) => x.copia(orgAcepto: true, sinAplicar: true));
      return false;
    }
    final CuentaDeSalida c = cuentaDeSalida(san, d.contexto.de);
    if (c.yaCobro) return false;
    _cambiarDivision(
      d.id,
      (DivisionDeNumero x) => x.copia(
        orgAcepto: true,
        pagoMonto: c.pagado * d.mitadesPasa ~/ d.contexto.mitades,
        pagoCuotas: c.cuotas,
        desdeEntrega: cierreDeSalida(san, d.contexto.de, sinTerminar.hoy).desde,
        pagoEstado: EstadoPagoDivision.esperando,
      ),
    );
    // Si quien divide no ha pagado nada, no hay nada que devolver: queda confirmado en el libro.
    if (c.pagado == 0) {
      _anotarPagoDivision(divisionPorId(d.id)!, EstadoMovimiento.confirmado, comprobante: false);
      notifyListeners();
    }
    return true;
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
  bool confirmarPagoDivision(String id, {required bool llego, bool comoQuienDivide = false}) {
    final DivisionDeNumero? d = divisionPorId(id);
    if (d == null || d.pagoEstado != EstadoPagoDivision.enviado) return false;
    if (d.contexto.de != yo && !comoQuienDivide) return false;
    final San? san = sanPorId(d.contexto.clave);
    final String clave = RegistroPago.claveDeTramite(d.contexto.clave, d.id);
    if (llego && san != null) {
      final ({int desde, int monto, int cuotas}) c = cierreDeSalida(san, d.contexto.de, sinTerminar.hoy);
      final int monto = c.monto * d.mitadesPasa ~/ d.contexto.mitades;
      if (monto != d.pagoMonto) {
        _libro.remove(clave);
        _guardarLibro();
        _cambiarDivision(
          id,
          (DivisionDeNumero x) => x.copia(
            pagoMonto: monto,
            pagoCuotas: c.cuotas,
            pagoComprobante: false,
            pagoEstado: EstadoPagoDivision.esperando,
          ),
        );
        return false;
      }
      _anotarPagoDivision(d, EstadoMovimiento.confirmado,
          comprobante: _libro[clave]?.comprobante ?? d.pagoComprobante);
      _cambiarDivision(id, (DivisionDeNumero x) => x.copia(desdeEntrega: c.desde));
      return true;
    }
    _anotarPagoDivision(d, llego ? EstadoMovimiento.confirmado : EstadoMovimiento.noLlego,
        comprobante: _libro[clave]?.comprobante ?? d.pagoComprobante);
    // Si no llegó, hay que mandar otro comprobante.
    _cambiarDivision(
        id,
        (DivisionDeNumero x) => llego
            ? x
            : x.copia(pagoEstado: EstadoPagoDivision.esperando, pagoComprobante: false));
    return llego;
  }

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

  List<SalidaDeSan> get _vistasSalidas =>
      <SalidaDeSan>[for (final SalidaDeSan s in _salidas) _salidaConPago(s)];

  /// [s] con su pago leído del libro (el pago de una salida vive solo ahí): enviado es «dice que
  /// pagó», y el comprobante es el del pago. Sin renglón, el comprobante es solo el adjuntado.
  SalidaDeSan _salidaConPago(SalidaDeSan s) {
    final RegistroPago? p = _libro[RegistroPago.claveDeTramite(s.sanId, s.id)];
    if (p == null) return s;
    if (s.estado == EstadoSalida.aceptada && p.estado == EstadoMovimiento.enviado) {
      return s.copia(estado: EstadoSalida.pagoEnviado, comprobante: p.comprobante);
    }
    if (s.estado == EstadoSalida.completada) return s.copia(comprobante: p.comprobante);
    return s;
  }

  /// Escribe en el libro el pago de quien toma el número a quien sale.
  void _anotarPagoSalida(SalidaDeSan s, EstadoMovimiento e, {required bool comprobante}) {
    final RegistroPago r = RegistroPago(
      sanId: s.sanId,
      entrega: -1,
      de: s.tomador!.clave,
      para: s.quien.clave,
      estado: e,
      cuando: _soloDia(sinTerminar.hoy),
      comprobante: comprobante,
      tramite: s.id,
      monto: s.monto,
    );
    _libro[r.clave] = r;
    _conocer(s.tomador!);
    _conocer(s.quien);
    _guardarLibro();
  }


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

  bool _laOrganizaYokastaSan(String sanId) {
    final San? san = sanPorId(sanId);
    return san != null && puedeOrganizar(san);
  }

  /// Lo que se está haciendo con un número: a quien decide le sirven las solicitudes abiertas con
  /// el pago en camino.
  List<SalidaDeSan> get salidasEnCurso => <SalidaDeSan>[
        for (final SalidaDeSan s in _vistasSalidas)
          if (s.estado == EstadoSalida.aceptada || s.estado == EstadoSalida.pagoEnviado) s,
      ];

  /// Quien participa pide salir (o quien organiza saca a [quien]). Nulo si no se puede: esa
  /// persona ya cobró, debe cuotas atrasadas, no está en el san o ya tiene una solicitud abierta.
  SalidaDeSan? pedirSalir(San san, Miembro quien, {Miembro? inicia}) {
    if (salidaAbiertaDe(san.id, quien) != null) return null;
    if (san.numerosDe(quien) <= 0) return null;
    if (!cuentaDeSalida(san, quien).puedeSalir) return null;
    final SalidaDeSan s = SalidaDeSan(
      id: 'salida-${++_seqSalida}',
      sanId: san.id,
      sanNombre: san.nombre,
      quien: quien,
      inicia: inicia ?? quien,
    );
    _salidas.add(s);
    _guardarSalidas();
    notifyListeners();
    return s;
  }

  void _cambiarSalida(String id, SalidaDeSan Function(SalidaDeSan) cambio) {
    final int i = _salidas.indexWhere((SalidaDeSan s) => s.id == id);
    if (i < 0) return;
    _salidas[i] = cambio(_salidas[i]);
    _guardarSalidas();
    notifyListeners();
  }

  /// Quien pidió la salida (quien sale, o quien organiza si la sacó) la cancela, mientras no haya
  /// pagado nadie. [como] es quien llama; por defecto, la persona de la sesión.
  bool cancelarSalida(String id, {Miembro? como}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || (s.estado != EstadoSalida.pedida && s.estado != EstadoSalida.aceptada)) {
      return false;
    }
    if (s.inicia != (como ?? yo)) return false;
    _cambiarSalida(id, (SalidaDeSan x) => x.copia(estado: EstadoSalida.cancelada));
    return true;
  }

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
  bool aceptarSalida(String id, {required Miembro tomador}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pedida || !_laOrganizaYokastaSan(s.sanId)) return false;
    final San? san = sanPorId(s.sanId);
    if (san == null || tomador == s.quien) return false;
    if (noPuedeTomarElNumero(san, tomador, s.quien) != null) return false;
    final CuentaDeSalida c = cuentaDeSalida(san, s.quien);
    if (!c.puedeSalir) return false;
    _cambiarSalida(
      id,
      (SalidaDeSan x) => x.copia(
        estado: EstadoSalida.aceptada,
        tomador: tomador,
        monto: c.pagado,
        cuotas: c.cuotas,
        unidades: c.unidades,
        desdeEntrega: c.desdeEntrega,
      ),
    );
    return true;
  }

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
  bool confirmarSalida(String id, {bool comoQuienSale = false}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pagoEnviado) return false;
    if (s.quien != yo && !comoQuienSale) return false;
    final San? san = sanPorId(s.sanId);
    if (san == null) return false;
    final ({int desde, int monto, int cuotas}) c = cierreDeSalida(san, s.quien, sinTerminar.hoy);
    final String clave = RegistroPago.claveDeTramite(s.sanId, s.id);
    if (c.monto != s.monto) {
      _libro.remove(clave);
      _guardarLibro();
      _cambiarSalida(
        id,
        (SalidaDeSan x) => x.copia(
          estado: EstadoSalida.aceptada,
          monto: c.monto,
          cuotas: c.cuotas,
          comprobante: false,
        ),
      );
      return false;
    }
    _anotarPagoSalida(s, EstadoMovimiento.confirmado,
        comprobante: _libro[clave]?.comprobante ?? s.comprobante);
    _cambiarSalida(
      id,
      (SalidaDeSan x) => x.copia(
        estado: EstadoSalida.completada,
        desdeEntrega: c.desde,
        cuandoSalio: _soloDia(sinTerminar.hoy),
      ),
    );
    return true;
  }

  /// Quien sale dice que no le llegó: la salida sigue esperando el pago.
  bool noLlegoSalida(String id, {bool comoQuienSale = false}) {
    final SalidaDeSan? s = salidaPorId(id);
    if (s == null || s.estado != EstadoSalida.pagoEnviado) return false;
    if (s.quien != yo && !comoQuienSale) return false;
    final String clave = RegistroPago.claveDeTramite(s.sanId, s.id);
    _anotarPagoSalida(s, EstadoMovimiento.noLlego,
        comprobante: _libro[clave]?.comprobante ?? s.comprobante);
    notifyListeners();
    return true;
  }

  /// Los traspasos de números de [san]: los de las salidas hechas (y, con el san andando, los de
  /// las divisiones ya pagadas). El libro los usa para no reescribir lo que pasó antes.
  List<Traspaso> traspasosDe(San san) => <Traspaso>[
        for (final DivisionDeNumero d in divisionesAceptadas(san.id))
          if (d.contexto.empezo)
            Traspaso(
              id: d.id,
              de: d.contexto.de,
              a: miembroDeDivision(d),
              unidades: d.mitadesPasa * san.escala ~/ 2,
              desde: d.desdeEntrega,
              monto: d.pagoMonto,
              cuando: d.cuandoConfirmo ?? _soloDia(sinTerminar.hoy),
              comprobante: d.pagoComprobante,
            ),
        for (final SalidaDeSan s in salidasCompletas(san.id))
          Traspaso(
            id: s.id,
            de: s.quien,
            a: s.tomador!,
            unidades: s.unidades,
            desde: s.desdeEntrega,
            monto: s.monto,
            cuando: s.cuandoSalio ?? _soloDia(sinTerminar.hoy),
            nota: s.notaDeSalida,
            comprobante: s.comprobante,
          ),
      ];

  /// Las cuotas que quien organiza cubrió en [sanId]: salen del libro (los renglones con quien
  /// cubrió). [san] es el san ya armado, si se tiene a mano.
  List<Cubierta> cubiertasDe(String sanId, {San? san}) {
    final San? s = san ?? sanPorId(sanId);
    final List<Cubierta> r = <Cubierta>[];
    for (final RegistroPago x in _libro.values) {
      if (x.sanId != sanId || !x.cubierta) continue;
      final Miembro? deudor = s == null ? _personasDelLibro[x.de] : miembroDelLibro(s, x.de);
      final Miembro? cubrio = s == null ? _personasDelLibro[x.cubrio] : miembroDelLibro(s, x.cubrio);
      if (deudor == null || cubrio == null) continue;
      r.add(Cubierta(
        id: x.clave,
        sanId: sanId,
        entrega: x.entrega,
        deudor: deudor,
        cubrio: cubrio,
        cuando: x.cuando,
        pagada: x.devuelta,
        enviada: x.devueltaEnviada,
      ));
    }
    return r;
  }

  /// Quien organiza cubre una cuota atrasada: a quien cobra ya le llegó y la persona le debe esa
  /// cuota a quien organiza. Queda escrito en el libro. Nulo si no puede (no organiza el san, o
  /// ya está cubierta).
  Cubierta? cubrirCuota(San san, int entrega, Miembro deudor) {
    if (!puedeOrganizar(san) || deudor == san.organizadora) return null;
    // Solo se cubre una cuota que de verdad está sin pagar: vencida y sin pago, o la de la
    // entrega en curso sin nada enviado ni confirmado.
    final bool vencidaSinPagar =
        deudasDe(san, deudor).any((DeudaDeCuota d) => d.entrega == entrega && d.cubierta == null);
    bool enCursoSinPagar = false;
    if (!vencidaSinPagar && entrega == _fechaActual(san)) {
      final List<EntregaDelSan> es = entregasDe(san);
      if (entrega >= 0 && entrega < es.length) {
        final List<(Miembro, Miembro, int)> suyas = <(Miembro, Miembro, int)>[
          for (final (Miembro, Miembro, int) t in transferenciasDeEntrega(san, es[entrega], traspasosDe(san)))
            if (t.$1 == deudor) t,
        ];
        enCursoSinPagar = suyas.isNotEmpty &&
            suyas.every(((Miembro, Miembro, int) t) {
              final EstadoMovimiento? e = pagoEn(san, entrega, deudor, t.$2)?.estado;
              return e != EstadoMovimiento.confirmado && e != EstadoMovimiento.enviado;
            });
      }
    }
    if (!vencidaSinPagar && !enCursoSinPagar) return null;
    final String clave = RegistroPago.claveDe(san.id, entrega, deudor.clave, RegistroPago.todos);
    if (_libro[clave]?.cubierta ?? false) return null;
    // Lo que hubiera de esa cuota (un «No me llegó») queda dentro de la cubierta.
    _libro.removeWhere((String k, RegistroPago x) =>
        x.sanId == san.id && x.entrega == entrega && x.de == deudor.clave && x.tramite.isEmpty);
    _libro[clave] = RegistroPago(
      sanId: san.id,
      entrega: entrega,
      de: deudor.clave,
      para: RegistroPago.todos,
      estado: EstadoMovimiento.confirmado,
      cuando: _soloDia(sinTerminar.hoy),
      cubrio: san.organizadora.clave,
    );
    _conocer(deudor);
    _conocer(san.organizadora);
    _guardarLibro();
    notifyListeners();
    for (final Cubierta c in cubiertasDe(san.id, san: san)) {
      if (c.id == clave) return c;
    }
    return null;
  }

  /// La persona le pagó a quien cubrió su cuota (lo confirma quien cubrió). Queda en el libro.
  /// Solo lo confirma quien cubrió ([comoQuienCubrio] es para la demostración).
  bool cubiertaPagada(String id, {bool comoQuienCubrio = false}) {
    final RegistroPago? x = _libro[id];
    if (x == null || !x.cubierta || x.devuelta) return false;
    if (x.cubrio != yo.clave && !comoQuienCubrio) return false;
    _libro[id] = x.copia(devuelta: true, devueltaCuando: _soloDia(sinTerminar.hoy));
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// Quien debía avisa que ya le pagó a quien cubrió su cuota (falta que lo confirme). Solo lo
  /// marca quien debe ([comoQuienPaga] es para la demostración).
  bool marcarDevolucionEnviada(String id, {bool comoQuienPaga = false}) {
    final RegistroPago? x = _libro[id];
    if (x == null || !x.cubierta || x.devuelta || x.devueltaEnviada) return false;
    if (x.de != yo.clave && !comoQuienPaga) return false;
    _libro[id] = x.copia(devueltaEnviada: true);
    _guardarLibro();
    notifyListeners();
    return true;
  }

  /// La cuota tuya que quien organiza cubrió en la entrega en curso de [san] y todavía no le
  /// pagas, o nula.
  Cubierta? cubiertaDeLaSesion(San san) {
    final int k = _fechaActual(san);
    for (final Cubierta c in cubiertasDe(san.id, san: san)) {
      if (c.entrega == k && c.deudor == yo && !c.pagada) return c;
    }
    return null;
  }

  void _guardarSalidas() {
    _almacen.guardar(
      claveSalidas,
      jsonEncode(<String, Object?>{
        'v': 1,
        'salidas': <Object?>[for (final SalidaDeSan s in _salidas) salidaAJson(s)],
      }),
    );
  }

  void _leerSalidas() {
    _salidas.clear();
    final String? texto = _almacen.leer(claveSalidas);
    if (texto == null) return;
    try {
      final Object? crudo = jsonDecode(texto);
      if (crudo is! Map || crudo['v'] != 1) return;
      for (final Object? o in (crudo['salidas'] as List<Object?>? ?? <Object?>[])) {
        _salidas.add(salidaDeJson(Map<String, Object?>.from(o! as Map<Object?, Object?>)));
      }
      _seqSalida = _salidas.length;
    } catch (_) {
      _salidas.clear();
    }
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
  }) {
    _seqPlantilla++;
    final DateTime primera = primeraFecha ?? fechaSiguiente(p.calendario, p.ultimaFecha);
    return San(
      id: 'plantilla-$_seqPlantilla',
      nombre: nombre ?? p.nombre,
      rol: Rol.administras,
      cuota: p.valor,
      frecuencia: p.calendario.frecuencia.name,
      numeros: p.cupo,
      ganancia: 0,
      entrega: p.valor * p.cupo ~/ p.escala,
      fechaCuota: fechaSinDia(primera),
      proximo: 0,
      tuNumero: 0,
      administradora: yo.corto,
      gracia: 2,
      orden: p.orden,
      ordenFecha: '',
      ordenPor: yo.corto,
      clave: generarClave(),
      turnos: const <Turno>[],
      cuotas: const <CuotaMiembro>[],
      modalidad: ModalidadSan.porNumeros,
      pagoVia: p.pagoVia,
      asignaNumeros: AsignaNumeros.organizadora,
      valorNumero: p.valor,
      topeNumeros: p.tope,
      numerosPorFecha: p.porFecha,
      escala: p.escala,
      moneda: p.moneda,
      participaciones: gente ??
          <Participacion>[
            for (final IntegrantePlantilla i in p.integrantes)
              Participacion(i.miembro, i.numeros, recibeVia: i.recibeVia),
          ],
      calendario: p.calendario,
      primerPago: primera,
    );
  }

  /// La invitación que sale de una plantilla «igual para todos» o de «cada quien al entrar».
  SanNuevo invitacionDesdePlantilla(PlantillaSan p, {DateTime? primeraFecha}) => SanNuevo(
        nombre: p.nombre,
        cuota: p.valor,
        participantes: p.fechas,
        calendario: p.calendario,
        primerPago: primeraFecha ?? fechaSiguiente(p.calendario, p.ultimaFecha),
        organiza: yo,
        orden: p.orden,
        codigo: generarClave(),
        modalidad: p.modalidad,
        pagoVia: p.pagoVia,
        topeNumeros: p.tope,
        numerosPorFecha: p.porFecha,
        asignaNumeros: p.asigna,
        medios: p.escala == 2,
        gananciaPct: p.gananciaPct,
        moneda: p.moneda,
      );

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
  void simularRespuestas(San san) {
    final Map<Miembro, RespuestaRenovacion> r = <Miembro, RespuestaRenovacion>{};
    for (final Participacion p in san.participaciones) {
      final Miembro m = p.miembro;
      if (m == Gente.junior) {
        r[m] = const RespuestaRenovacion.otraCantidad(4);
      } else if (m == Gente.nena) {
        r[m] = const RespuestaRenovacion.otraCantidad(8);
      } else if (m == Gente.dario || m == Gente.wanda || m == Gente.kelvin) {
        r[m] = RespuestaRenovacion.no;
      } else if (m == Gente.altagracia || m == Gente.luis) {
        r[m] = RespuestaRenovacion.sinResponder;
      } else {
        r[m] = RespuestaRenovacion.si;
      }
    }
    _respuestas[san.id] = r;
    notifyListeners();
  }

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

  bool _recordatoriosActivos(String id) =>
      _canalesRec[id]!.contains(true) && _avisosRec[id]!.contains(true);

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
  List<PagoDeYokasta> pagosDeYokasta() {
    final List<PagoDeYokasta> r = <PagoDeYokasta>[
      PagoDeYokasta(
        san: familiar,
        fecha: fechaDe(familiar.fechaCuota),
        monto: familiar.cuota,
        para: familiar.turnoProximo.miembro.corto,
        estado: switch (pagoFamiliar) {
          PagoFamiliar.pendiente => EstadoPagoYo.porPagar,
          PagoFamiliar.enviado => EstadoPagoYo.enviado,
          PagoFamiliar.confirmado => EstadoPagoYo.confirmado,
        },
      ),
    ];
    final DateTime? entrega = proximaEntrega(barrio);
    if (entrega != null) {
      r.add(PagoDeYokasta(
        san: barrio,
        fecha: entrega,
        monto: barrio.cuotaDe(yo),
        para: '',
        estado: EstadoPagoYo.propiaLaRecoges,
      ));
    }
    r.add(PagoDeYokasta(
      san: oficina,
      fecha: fechaDe(oficina.fechaCuota),
      monto: oficina.cuota,
      para: '',
      estado: EstadoPagoYo.propiaCuentaPagada,
    ));
    final List<Transferencia> deConta = pagosDeLaSesion(contabilidad);
    if (deConta.isNotEmpty) {
      r.add(PagoDeYokasta(
        san: contabilidad,
        fecha: contabilidad.fechasCobro[contabilidad.proximaFecha],
        monto: deConta.fold(0, (int a, Transferencia x) => a + x.monto),
        para: deConta.length == 1
            ? deConta.first.para.corto
            : deConta.map((Transferencia x) => '${x.para.corto} ${contabilidad.dinero(x.monto)}').join(tr(' y a ')),
        // Cómo va tu pago: lo que diga el libro.
        estado: switch (pagoEn(contabilidad, contabilidad.proximaFecha, yo, deConta.first.para)
            ?.estado) {
          EstadoMovimiento.confirmado => EstadoPagoYo.confirmado,
          EstadoMovimiento.enviado => EstadoPagoYo.enviado,
          _ => EstadoPagoYo.porPagar,
        },
      ));
    }
    // Solo los sanes que la persona tiene.
    r.removeWhere((PagoDeYokasta p) => !sanesTodos.contains(p.san));
    r.sort((PagoDeYokasta a, PagoDeYokasta b) => a.fecha.compareTo(b.fecha));
    return r;
  }

  /// Los pagos de otros sanes que Yokasta ya hizo y se confirmaron, del más nuevo al más viejo
  /// (sin contar las cuotas propias).
  List<PagoDeYokasta> pagosHechosDeYokasta() {
    final List<PagoDeYokasta> r = <PagoDeYokasta>[
      PagoDeYokasta(
        san: oficina,
        fecha: fechaDe('30 nov'),
        monto: oficina.cuota,
        para: Gente.wanda.corto,
        estado: EstadoPagoYo.confirmado,
        pagoEl: '25 nov',
      ),
      PagoDeYokasta(
        san: familiar,
        fecha: fechaDe('28 nov'),
        monto: familiar.cuota,
        para: Gente.rafael.corto,
        estado: EstadoPagoYo.confirmado,
        pagoEl: '27 nov',
      ),
      PagoDeYokasta(
        san: familiar,
        fecha: fechaDe('21 nov'),
        monto: familiar.cuota,
        para: Gente.altagracia.corto,
        estado: EstadoPagoYo.confirmado,
        pagoEl: '20 nov',
      ),
    ];
    // Contabilidad, primera fecha (27 nov): a quién le tocó pagar según el plan de ese día.
    final List<Transferencia> primera = <Transferencia>[
      for (final Transferencia t in planDePagos(
          san: contabilidad, cobranEsaFecha: contabilidad.cobros[0], todosVia: PagoVia.directo))
        if (t.de == yo) t,
    ];
    if (primera.isNotEmpty) {
      r.add(PagoDeYokasta(
        san: contabilidad,
        fecha: contabilidad.fechasCobro[0],
        monto: primera.fold(0, (int a, Transferencia x) => a + x.monto),
        para: primera.map((Transferencia x) => x.para.corto).join(tr(' y ')),
        estado: EstadoPagoYo.confirmado,
        pagoEl: '27 nov',
      ));
    }
    // Solo los sanes que la persona tiene.
    r.removeWhere((PagoDeYokasta p) => !sanesTodos.contains(p.san));
    r.sort((PagoDeYokasta a, PagoDeYokasta b) => b.fecha.compareTo(a.fecha));
    return r;
  }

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
  List<Aviso> get bandeja {
    final String quien = familiar.turnoProximo.miembro.corto;
    final bool wandaPorConfirmar = cuotasOficina.any((CuotaMiembro c) =>
        c.miembro == Gente.wanda && c.estado == EstadoCuota.porConfirmar);
    final List<Aviso> lista = <Aviso>[
      ..._avisosDeRifa,
      ..._avisosDeRevision,
      if (invitacionParaTi case final DivisionDeNumero d)
        Aviso(
          id: 'division-${d.id}',
          tipo: TipoAviso.invitacion,
          grupo: GrupoAviso.hoy,
          texto: d.lineaInvitacion,
          hora: '10:15 a. m.',
          cuando: DateTime(2026, 12, 3, 10, 15),
          ruta: '/division/invitada',
        ),
      if (wandaPorConfirmar)
        Aviso(
          id: 'wanda-captura',
          tipo: TipoAviso.captura,
          grupo: GrupoAviso.hoy,
          texto: tr('Wanda E. te envió la cuota del {fechaCuota}. Falta que la confirmes.', {'fechaCuota': oficina.fechaCuota}),
          hora: '9:40 a. m.',
          cuando: DateTime(2026, 12, 3, 9, 40),
          ruta: '/validar',
        )
      else
        Aviso(
          id: 'wanda-captura',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: tr('Confirmaste la cuota del {fechaCuota} de Wanda E.', {'fechaCuota': oficina.fechaCuota}),
          hora: '9:40 a. m.',
          cuando: DateTime(2026, 12, 3, 9, 40),
          ruta: '/cuotas',
        ),
      if (pagoFamiliar == PagoFamiliar.enviado)
        Aviso(
          id: 'familiar-enviado',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: tr('Enviaste tu cuota a {quien} · falta que confirme', {'quien': quien}),
          hora: '10:02 a. m.',
          cuando: DateTime(2026, 12, 3, 10, 2),
          ruta: '/pagos',
        ),
      if (pagoFamiliar == PagoFamiliar.confirmado)
        Aviso(
          id: 'familiar-confirmado',
          tipo: TipoAviso.confirmado,
          grupo: GrupoAviso.hoy,
          texto: tr('{quien} confirmó tu cuota', {'quien': quien}),
          hora: '10:20 a. m.',
          cuando: DateTime(2026, 12, 3, 10, 20),
          ruta: '/pagos',
        ),
      Aviso(
        id: 'familiar-recordatorio',
        tipo: TipoAviso.recordatorio,
        grupo: GrupoAviso.semana,
        texto: tr('Tu cuota de {dinero} del San familiar vence el {fechaConDia}', {'dinero': familiar.dinero(familiar.cuota), 'fechaConDia': fechaConDia(familiar.fechaCuota)}),
        hora: fechaCorta(DateTime(2026, 12, 1)),
          cuando: DateTime(2026, 12, 1, 9, 0),
        ruta: '/pagar',
      ),
      Aviso(
        id: 'almacen-invitacion',
        tipo: TipoAviso.invitacion,
        grupo: GrupoAviso.hoy,
        texto: tr('{corto} te invitó a «{nombre}»', {'corto': sanAlmacen.organiza.corto, 'nombre': sanAlmacen.nombre}),
        hora: '7:50 a. m.',
        cuando: DateTime(2026, 12, 3, 7, 50),
        ruta: '/u/R9T4ALMC',
      ),
      Aviso(
        id: 'primas-invitacion',
        tipo: TipoAviso.invitacion,
        grupo: GrupoAviso.hoy,
        texto: tr('{corto} te invitó a «{nombre}»', {'corto': sanPrimas.organiza.corto, 'nombre': sanPrimas.nombre}),
        hora: '8:15 a. m.',
          cuando: DateTime(2026, 12, 3, 8, 15),
        ruta: '/invitacion',
      ),
      Aviso(
        id: 'primas-acepto',
        tipo: TipoAviso.confirmado,
        grupo: GrupoAviso.semana,
        texto: tr('Massiel U. aceptó entrar a San del equipo (2 de 8)'),
        hora: 'mar 1 dic', // idiomas: no
          cuando: DateTime(2026, 12, 1, 12, 0),
        ruta: '/invitar',
      ),
      Aviso(
        id: 'primas-no-quiso',
        tipo: TipoAviso.cancelado,
        grupo: GrupoAviso.semana,
        texto: tr('Pedro A. no quiso entrar a San del equipo'),
        hora: 'lun 30 nov', // idiomas: no
          cuando: DateTime(2026, 11, 30, 12, 0),
        ruta: '/invitar',
      ),
      Aviso(
        id: 'cambio-turno',
        tipo: TipoAviso.cambio,
        grupo: GrupoAviso.semana,
        texto: tr('Franklin T. pidió cambiar su turno con Yudelka B.'),
        hora: tr('ayer'),
          cuando: DateTime(2026, 12, 2, 17, 0),
        ruta: '/cambio',
      ),
      Aviso(
        id: 'turno-15dic',
        tipo: TipoAviso.turno,
        grupo: GrupoAviso.antes,
        texto: tr('Te toca cobrar el 15 dic: te llegan {dinero} (tu turno de {dinero2} menos tu cuota).', {'dinero': oficina.dinero(18000), 'dinero2': oficina.dinero(20000)}),
        hora: 'sáb 28 nov', // idiomas: no
          cuando: DateTime(2026, 11, 28, 9, 0),
        ruta: '/san/oficina',
      ),
      Aviso(
        id: 'rafael-recibio',
        tipo: TipoAviso.confirmado,
        grupo: GrupoAviso.antes,
        alguienRecibio: true,
        texto: tr('Rafael R. recibió {dinero} del San familiar', {'dinero': familiar.dinero(4000)}),
        hora: 'sáb 28 nov', // idiomas: no
          cuando: DateTime(2026, 11, 28, 15, 0),
        ruta: '/familiar',
      ),
    ];
    // Cada grupo va de lo más reciente a lo más viejo, por la fecha real del aviso.
    lista.sort((Aviso a, Aviso b) {
      final int g = a.grupo.index.compareTo(b.grupo.index);
      return g != 0 ? g : b.cuando.compareTo(a.cuando);
    });
    return lista;
  }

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
  List<CuotaHistorial> historialDe(San san, Miembro m) {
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
        confirmadoEn: '${fechaSinDia(dia)} ${_horas[(i + m.nombre.length) % _horas.length]}',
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
          ? '${d.substring(14)} ${_horas[(m.nombre.length + 3) % _horas.length]}'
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
