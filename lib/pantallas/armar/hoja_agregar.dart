part of '../armar.dart';

/* tr() llega por las importaciones de ../armar.dart (esto es un `part`). La línea de abajo no importa nada: le dice a
   tools/idiomas/envolver.py que no agregue la importación, que en un `part` no compila.
import '../../idioma.dart';
*/

// ---------- Hoja «Agregar persona» ----------


/// Lo que está mal con un teléfono válido [e164] puesto a [personaId] (vacío: una persona nueva):
/// es el propio celular de quien organiza o ya lo tiene otra persona del san. Nulo si se puede usar.
String? _errorDeTelefonoArmado(Armado a, String personaId, String e164) {
  final String? propio = modoReal ? celularPropio.telefono : null;
  if (propio != null && (leerCelular(propio) ?? propio) == e164) return tr('Ese es tu propio número.');
  final PersonaArmada? otra = personaConTelefono(a, personaId, e164);
  if (otra == null) return null;
  if (otra.id == a.organizaId) return tr('Ese es tu propio número.');
  return tr('Ese número ya lo tiene {nombre} en este san.', {'nombre': otra.nombre});
}

class _HojaAgregar extends StatefulWidget {
  const _HojaAgregar({
    required this.armado,
    required this.alAgregar,
    this.fechaInicial,
    this.entranSolos = false,
    this.alIrAlEnlace,
    this.alAgregarConEnlace,
  });

  final ValueGetter<Armado> armado;

  /// Conectado: si el san deja entrar solos, al pie se ofrece el enlace del san.
  final bool entranSolos;
  final VoidCallback? alIrAlEnlace;

  /// Conectado, «Con su enlace»: agrega ya en el servidor; devuelve el mensaje de su invitación.
  final Future<({String mensaje, String fila, String nombre})> Function(int numeros, String para, int? fecha)? alAgregarConEnlace;
  final int? fechaInicial;
  final void Function(Miembro miembro, int numeros, int? fecha, bool sinApp) alAgregar;

  @override
  State<_HojaAgregar> createState() => _EstadoHojaAgregar();
}

class _EstadoHojaAgregar extends State<_HojaAgregar> {
  final TextEditingController _nombre = TextEditingController();
  final ControladorCelular _telefono = ControladorCelular();
  final FocusNode _foco = FocusNode();
  Miembro? _contacto;
  late int _numeros = _a.escala;
  late int? _fecha = widget.fechaInicial;

  /// «La llevo yo»: no usa la app (el celular es opcional y quien organiza anota por ella).
  bool _sinApp = false;

  /// Conectado y «Con su enlace»: sin teléfono ni nombre propio; el servidor crea su enlace al momento.
  bool get _conEnlace => modoReal && !_sinApp && widget.alAgregarConEnlace != null;
  bool _agregando = false;
  String? _errorEnlace;

  /// Lo que quedó agregado con su enlace: la hoja sigue abierta con sus dos botones (WhatsApp y copiar), que abren
  /// y copian en el MISMO toque. Safari no deja abrir WhatsApp ni copiar después de un `await`.
  ({String mensaje, String fila, String nombre})? _hecho;

  /// «Va a medias con otra persona»: dos personas con medio número cada una (solo con medios).
  bool _medias = false;
  final TextEditingController _nombre2 = TextEditingController();
  final ControladorCelular _telefono2 = ControladorCelular();
  String? _errorMedias;

  Armado get _a => widget.armado();

  @override
  void dispose() {
    _nombre2.dispose();
    _telefono2.dispose();
    _nombre.dispose();
    _telefono.dispose();
    _foco.dispose();
    super.dispose();
  }

  int get _maximo {
    int m = _a.sinDueno < _a.tope ? _a.sinDueno : _a.tope;
    // 0.33.0: sin fecha y con un máximo mayor que lo que cobra una fecha, puede llevar más (cobra en varias).
    if (m > _a.porFecha && (_fecha != null || _a.tope <= _a.porFecha)) m = _a.porFecha;
    if (_fecha == null) return m;
    final int f = _a.faltanEn(_fecha!);
    return f < m ? f : m;
  }

  bool get _telefonoMal => _telefono.malo;

  bool get _telefono2Mal => _telefono2.malo;

  /// El teléfono repetido o propio (nulo si se puede usar o no hay).
  String? get _errorTelefono {
    final String? e = _telefono.e164;
    return e == null ? null : _errorDeTelefonoArmado(_a, '', e);
  }

  String? get _errorTelefono2 {
    final String? e = _telefono2.e164;
    if (e == null) return null;
    if (e == _telefono.e164) return tr('Ese número ya lo tiene {nombre} en este san.', {'nombre': _nombre.text.trim()});
    return _errorDeTelefonoArmado(_a, '', e);
  }

  bool get _puede =>
      (_conEnlace || _nombre.text.trim().isNotEmpty) &&
      !_agregando &&
      !_telefonoMal &&
      _errorTelefono == null &&
      (!_medias || _errorTelefono2 == null) &&
      _maximo >= 1 &&
      _numeros >= 1 &&
      (!_medias ||
          (_nombre2.text.trim().isNotEmpty && !_telefono2Mal && _a.sinDueno >= 2));

  Miembro _miembro2() {
    final String? tel = _telefono2.e164;
    return miembroImportado(_nombre2.text.trim(), tel);
  }

  Miembro _miembro() {
    final String nombre = _nombre.text.trim();
    final String? tel = _telefono.e164;
    final Miembro? c = _contacto;
    if (c != null && c.nombre == nombre && (tel ?? '') == c.telefono) return c;
    return miembroImportado(nombre, tel);
  }

  /// «Agregar» de «Con su enlace»: agrega en el servidor y deja la hoja abierta con lo que sigue (no abre nada aquí:
  /// ya no estamos en el toque).
  Future<void> _agregarConEnlace() async {
    if (ModalRoute.of(context)?.isCurrent != true || !_puede) return;
    await unaVez('agregar-enlace', () async {
      setState(() {
        _agregando = true;
        _errorEnlace = null;
      });
      try {
        final ({String mensaje, String fila, String nombre}) r =
            await widget.alAgregarConEnlace!(_numeros, _nombre.text.trim(), _fecha);
        if (!mounted) return;
        setState(() {
          _agregando = false;
          _hecho = r;
        });
      } on ErrorDeServidor catch (e) {
        if (mounted) {
          setState(() {
            _agregando = false;
            _errorEnlace = e.mensaje;
          });
        }
      }
    });
  }

  /// En el toque, con el mensaje de ESA persona ya preparado.
  void _enviarAhora() {
    final ({String mensaje, String fila, String nombre})? h = _hecho;
    if (h == null) return;
    marcarEnviada(h.fila);
    abrirEnlaceUnaVez(urlWhatsApp('', texto: h.mensaje));
  }

  void _copiarAhora() {
    final ({String mensaje, String fila, String nombre})? h = _hecho;
    if (h == null) return;
    Clipboard.setData(ClipboardData(text: h.mensaje));
    avisar(context, tr('Copiamos el mensaje de {nombre}. Pégalo en WhatsApp.', {'nombre': h.nombre}));
  }

  Widget _confirmacion(ThemeData t) {
    final ({String mensaje, String fila, String nombre}) h = _hecho!;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(header: true, child: Text(tr('Agregar persona'), style: t.textTheme.titleLarge)),
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(tr('Listo: agregamos a {nombre}.', {'nombre': h.nombre}), style: t.textTheme.bodyLarge),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _enviarAhora, child: Text(tr('Enviarle la invitación por WhatsApp'))),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _copiarAhora, child: Text(tr('Copiar el mensaje'))),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => setState(() {
              _hecho = null;
              _nombre.clear();
              _fecha = null;
              _numeros = _a.escala;
            }),
            child: Text(tr('Agregar otra persona')),
          ),
          TextButton(
            onPressed: () {
              cerrarUnaVez(context);
            },
            child: Text(tr('Cerrar')),
          ),
        ],
      ),
    );
  }

  void _agregar({required bool otra}) {
    // Un segundo toque (o Enter) antes de que la hoja termine de cerrarse se ignora: si no, agregaba
    // otra vez y su segundo «pop» cerraba también la pantalla Armar.
    if (ModalRoute.of(context)?.isCurrent != true) return;
    if (!_puede) return;
    if (_medias) {
      final int? f = _fecha;
      if (f != null && _a.faltanEn(f) < 2) {
        setState(() => _errorMedias = tr('En la fecha {v1} solo cabe medio número.', {'v1': f + 1}));
        return;
      }
      widget.alAgregar(_miembro(), 1, f, _sinApp);
      widget.alAgregar(_miembro2(), 1, f, _sinApp);
    } else {
      widget.alAgregar(_miembro(), _numeros, _fecha, _sinApp);
    }
    if (!otra) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _nombre.clear();
      _telefono.clear();
      _nombre2.clear();
      _telefono2.clear();
      _errorMedias = null;
      _contacto = null;
      if (_a.sinDueno <= 0) {
        Navigator.of(context).pop();
        return;
      }
      if (_fecha != null && _a.faltanEn(_fecha!) <= 0) _fecha = null;
      _numeros = _numeros.clamp(1, _maximo < 1 ? 1 : _maximo);
    });
    _foco.requestFocus();
  }

  void _contactos() {
    final List<Miembro> ya = <Miembro>[for (final PersonaArmada p in _a.personas) p.miembro];
    final List<Miembro> faltan = <Miembro>[
      for (final Miembro m in contactosMuestra)
        if (!ya.contains(m)) m,
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) {
        final ThemeData t = Theme.of(hoja);
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Semantics(
                  header: true,
                  child: Text(tr('Mis contactos'), style: t.textTheme.titleLarge),
                ),
              ),
              if (faltan.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text(tr('Ya agregaste a todos tus contactos.'), style: t.textTheme.bodyLarge),
                )
              else
              Grupo(
                borde: true,
                sangria: 60,
                hijos: <Widget>[
                  for (final Miembro m in faltan)
                    Fila(
                      inicio: AvatarPersona(m),
                      titulo: m.nombre,
                      alTocar: () {
                        if (!cerrarUnaVez(hoja)) return;
                        setState(() {
                          _contacto = m;
                          _nombre.text = m.nombre;
                          _telefono.ponerCelular(m.telefono);
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    if (_hecho != null) return _confirmacion(t);
    final int maximo = _maximo;
    if (_numeros > maximo && maximo >= 1) _numeros = maximo;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(tr('Agregar persona'), style: t.textTheme.titleLarge),
                  ),
                ),
                if (!modoReal)
                TextButton.icon(
                  onPressed: _contactos,
                  icon: const Icon(Icons.contacts_outlined, size: 18),
                  label: Text(tr('Mis contactos')),
                ),
              ],
            ),
            const SizedBox(height: 4),
            EleccionSinApp(
              sinApp: _sinApp,
              alCambiar: (bool v) => setState(() => _sinApp = v),
              conEnlace: modoReal && widget.alAgregarConEnlace != null,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _nombre,
              focusNode: _foco,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: _conEnlace
                  ? campo(tr('¿A quién se lo mandas? (opcional)'))
                      .copyWith(helperText: tr('Solo tú lo ves. Al aceptar, sale su nombre de verdad.'), helperMaxLines: 2)
                  : campo(tr('Nombre')),
              inputFormatters: <TextInputFormatter>[LengthLimitingTextInputFormatter(60)], // límite del servidor
              onChanged: (String _) => setState(() {}),
            ),
            if (!_conEnlace) const SizedBox(height: 12),
            if (!_conEnlace)
            CampoCelular(
              controlador: _telefono,
              decoracion: campo(tr('Teléfono'), errorText: _telefonoMal ? _telefono.textoDeError : _errorTelefono)
                  .copyWith(
                helperText: _sinApp
                    ? tr('Opcional: con su celular le avisas por WhatsApp.')
                    : tr('Al terminar de armar el san podrás enviarle su invitación por WhatsApp con un toque.'),
                helperMaxLines: 3,
              ),
              alCambiar: (String _) => setState(() {}),
            ),
            if (_a.escala == 2 && !_conEnlace)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Va a medias con otra persona')),
                value: _medias,
                onChanged: (bool v) => setState(() {
                  _medias = v;
                  _errorMedias = null;
                }),
              )
            else
              const SizedBox(height: 8),
            if (_medias) ...<Widget>[
              TextField(
                controller: _nombre2,
                textCapitalization: TextCapitalization.words,
                decoration: campo(tr('Nombre de la otra persona')),
                inputFormatters: <TextInputFormatter>[LengthLimitingTextInputFormatter(60)],
                onChanged: (String _) => setState(() => _errorMedias = null),
              ),
              const SizedBox(height: 12),
              CampoCelular(
                controlador: _telefono2,
                decoracion: campo(tr('Teléfono'), errorText: _telefono2Mal ? _telefono2.textoDeError : _errorTelefono2)
                    .copyWith(
                  helperText:
                      tr('Al terminar de armar el san podrás enviarle su invitación por WhatsApp con un toque.'),
                  helperMaxLines: 3,
                ),
                alCambiar: (String _) => setState(() {}),
              ),
              const SizedBox(height: 8),
            ],
            // G16: si cada persona lleva siempre 1, el contador no se puede usar: no se pone.
            if (maximo > 1 || _a.escala == 2 || _medias)
            Row(
              children: <Widget>[
                Expanded(child: Text(tr('Números'), style: t.textTheme.bodyLarge)),
                _Pasos(
                  valor: _medias ? 1 : _numeros,
                  minimo: 1,
                  maximo: _medias ? 1 : (maximo < 1 ? 1 : maximo),
                  escala: _a.escala,
                  quitar: _a.escala == 2 ? tr('Quitar medio número') : tr('Quitar un número'),
                  agregar: _a.escala == 2 ? tr('Agregar medio número') : tr('Agregar un número'),
                  alCambiar: (int v) => setState(() => _numeros = v),
                ),
              ],
            ),
            if (_errorMedias != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_errorMedias!,
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.error)),
              ),
            if (_numeros >= _a.porFecha && _a.tope <= _a.porFecha && (maximo > 1 || _a.escala == 2 || _medias))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(textoTopePorFecha(_a.porFecha, _a.escala),
                    style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant)),
              ),
            const SizedBox(height: 8),
            _PreguntaTurno(
              armado: _a,
              fecha: _fecha,
              minimo: 1,
              cabe: _a.faltanEn,
              alElegir: (int? f) => setState(() {
                _fecha = f;
                if (f != null && _numeros > _a.faltanEn(f)) _numeros = _a.faltanEn(f);
              }),
            ),
            const SizedBox(height: 16),
            if (_errorEnlace != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ErrorConIcono(_errorEnlace!),
              ),
            if (_conEnlace) ...<Widget>[
              FilledButton(
                onPressed: _puede ? _agregarConEnlace : null,
                child: Text(tr('Agregar')),
              ),
            ] else ...<Widget>[
            FilledButton(
              onPressed: _puede ? () => _agregar(otra: false) : null,
              child: Text(tr('Agregar')),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _puede ? () => _agregar(otra: true) : null,
              child: Text(tr('Agregar y poner otra')),
            ),
            ],
          ],
        ),
      ),
    );
  }
}
