part of '../../datos.dart';

/* tr() llega por las importaciones de ../../datos.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

/// «Se rifa en cada entrega»: hacer la rifa, guardarla, leerla y avisarla.
extension _RifasDelEstado on EstadoApp {
  /// Lo que hace [EstadoApp.rifasDe].
  List<Rifa> _rifasDe(San san) {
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
        final String clave = san.claveDeRifa(fechas[i], resta.length, EstadoApp._sufijosDeMuestra[i]);
        hechas.add(Rifa(
          fecha: fechas[i],
          salieron: rifarEntrega(bolsa: resta, cuantos: san.numerosPorFecha, clave: clave),
          clave: clave,
        ));
      }
      return hechas;
    }));
  }

  /// Lo que hace [EstadoApp.pagaronDe].
  Set<Miembro> _pagaronDe(San san) {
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

  /// Lo que hace [EstadoApp.rifarAhora].
  Rifa? _rifarAhora(San san, {String? sufijo}) {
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

  /// Lo que hace [EstadoApp.anotarPapelito].
  Rifa? _anotarPapelito(San san, List<Boleto> salieron) {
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
    _avisarCambio();
  }

  /// Las rifas hechas en la app (las de muestra no se guardan: salen de su clave).
  void _guardarRifas() {
    _almacen.guardar(
      EstadoApp.claveRifas,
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
    final String? texto = _almacen.leer(EstadoApp.claveRifas);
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
}
