part of '../../datos.dart';

/* tr() llega por las importaciones de ../../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// El libro de movimientos: escribir, leer lo guardado y pasar lo que guardaban las versiones viejas.
extension _LibroDelEstado on EstadoApp {
  RegistroPago? _leer(String sanId, int k, String de, String para) =>
      _libro[RegistroPago.claveDe(sanId, k, de, para)];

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

  /// Lo que hace [EstadoApp.miembroDelLibro].
  Miembro? _miembroDelLibro(San san, String clave) {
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

  void _guardarLibro() {
    _almacen.guardar(
      EstadoApp.claveLibro,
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
    final String? texto = _almacen.leer(EstadoApp.claveLibro);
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

  /// Lo guardado no se pudo leer entero: se copia tal cual (una sola vez) y se avisa. Nunca se
  /// borra en silencio.
  void _problemaAlLeer(String texto, int filas) {
    _libroConProblemas = true;
    _filasNoLeidas += filas;
    if (_almacen.leer(EstadoApp.claveRespaldoLibro) == null) _almacen.guardar(EstadoApp.claveRespaldoLibro, texto);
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
      final Object? crudo = jsonDecode(_almacen.leer(EstadoApp._claveLibroV1) ?? 'null');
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
      final Object? crudo = jsonDecode(_almacen.leer(EstadoApp.claveSalidas) ?? 'null');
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
            EstadoApp._claveLibroV1: _almacen.leer(EstadoApp._claveLibroV1),
            EstadoApp.claveSalidas: _almacen.leer(EstadoApp.claveSalidas),
          }),
          sinAtribuir);
    }
    if (algo) _guardarLibro();
  }

  /// El día («3 dic») en que se escribió en el libro el pago de [m] en la entrega en curso de [san];
  /// el de hoy si no se sabe.
  String _diaConfirmado(San san, Miembro m) {
    final RegistroPago? p = _pagoEnCurso(san, m);
    return fechaSinDia(p == null || p.semilla ? sinTerminar.hoy : p.cuando);
  }
}
