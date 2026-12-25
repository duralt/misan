import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../idioma.dart';
import '../paises.dart';
import '../tema.dart';
import '../widgets/codigo_correo.dart';
import '../widgets/foto_perfil.dart';
import '../widgets/campo_celular.dart';
import '../widgets/entrada.dart';
import '../widgets/formatos.dart';
import '../widgets/iconos.dart';
import '../widgets/nota_demo.dart';
import '../widgets/registro.dart';
import '../widgets/teclado.dart';

// ---------- Paso 1: cómo entrar ----------

class PantallaRegistroEntrada extends StatefulWidget {
  const PantallaRegistroEntrada({super.key});

  @override
  State<PantallaRegistroEntrada> createState() => _EstadoRegistroEntrada();
}

class _EstadoRegistroEntrada extends State<PantallaRegistroEntrada> {
  @override
  void initState() {
    super.initState();
    // Un registro nuevo empieza limpio (el san de la invitación, si viene, se conserva).
    estado.registro.reiniciar();
  }

  void _elegir(String via) {
    if (via == 'Correo') {
      estado.registro.via = 'Correo'; // idiomas: no
      Navigator.of(context).pushNamed('/registro/correo');
      return;
    }
    // Google o Apple: ya vienen el nombre y el correo, y se salta el paso del correo.
    entrarConProveedor(via);
    Navigator.of(context).pushNamed('/registro/telefono');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return PasoRegistro(
      paso: estado.registro.numeroDe(PasoDeRegistro.entrada),
      total: estado.registro.totalPasos,
      titulo: tr('¿Cómo quieres entrar?'),
      detalle: tr('Elige una. Con cualquiera entras sin contraseña.'),
      boton: null,
      alBoton: null,
      hijos: <Widget>[
        OpcionesEntrada(alElegir: _elegir),
        const SizedBox(height: 16),
        Text(
          tr('Después confirmamos tu celular, una sola vez.'),
          style: t.textTheme.bodyMedium!.copyWith(color: t.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

// ---------- Paso 2: correo ----------

class PantallaRegistroCorreo extends StatefulWidget {
  const PantallaRegistroCorreo({super.key, this.entrar = false});

  /// Viene de «Ya tengo cuenta»: sin pasos contados, sigue al código de entrada.
  final bool entrar;

  @override
  State<PantallaRegistroCorreo> createState() => _EstadoRegistroCorreo();
}

class _EstadoRegistroCorreo extends State<PantallaRegistroCorreo> {
  final TextEditingController _correo = TextEditingController();

  @override
  void dispose() {
    _correo.dispose();
    super.dispose();
  }

  bool get _valido => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_correo.text.trim());

  /// Enter y el botón son lo mismo: una sola vez hasta volver a esta pantalla.
  bool _enviado = false;

  void _enviar() {
    if (_enviado) return;
    _enviado = true;
    final DatosRegistro r = estado.registro;
    r.via = 'Correo'; // idiomas: no
    r.correoEntrada = _correo.text.trim();
    Navigator.of(context)
        .pushNamed(widget.entrar ? '/entrar/codigo' : '/registro/correo-codigo')
        .then((_) => _enviado = false);
  }

  @override
  Widget build(BuildContext context) {
    return PasoRegistro(
      paso: estado.registro.numeroDe(PasoDeRegistro.correo),
      total: estado.registro.totalPasos,
      progreso: !widget.entrar,
      titulo: tr('Tu correo'),
      detalle: tr('Te enviaremos un código para confirmar que el correo es tuyo.'),
      boton: tr('Enviarme el código'),
      alBoton: _valido ? _enviar : null,
      hijos: <Widget>[
        TextField(
          controller: _correo,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const <String>[AutofillHints.email],
          decoration: campo(tr('Correo')),
          textInputAction: TextInputAction.done,
          // Enter hace lo mismo que «Enviarme el código».
          onSubmitted: (String _) {
            if (_valido) _enviar();
          },
          onChanged: (String _) => setState(() {}),
        ),
        const SizedBox(height: 12),
        NotaDemostracion(tr('en esta maqueta no se manda ningún correo.')),
      ],
    );
  }
}

// ---------- Paso 3: teléfono ----------

class PantallaRegistroTelefono extends StatefulWidget {
  const PantallaRegistroTelefono({super.key, this.cambiar = false});

  /// Viene de Perfil › Celular › Cambiar: mismo paso, sin pasos contados.
  final bool cambiar;

  @override
  State<PantallaRegistroTelefono> createState() => _EstadoRegistroTelefono();
}

class _EstadoRegistroTelefono extends State<PantallaRegistroTelefono> {
  late final ControladorCelular _telefono;

  @override
  void initState() {
    super.initState();
    _telefono = ControladorCelular();
  }

  @override
  void dispose() {
    // Si sale de aquí sin confirmar, el número en espera no se guarda.
    estado.registro.telefonoEnEspera = null;
    _telefono.dispose();
    super.dispose();
  }

  /// Un solo error para todos los países: el del país elegido.
  bool get _malo => _telefono.error;

  bool get _valido => _telefono.e164 != null;

  /// Enter y el botón son lo mismo: una sola vez hasta volver a esta pantalla.
  bool _enviado = false;

  void _enviar() {
    if (_enviado) return;
    _enviado = true;
    // El número se guarda solo cuando el código es correcto.
    estado.registro.telefonoEnEspera = _telefono.e164;
    estado.registro.canalCodigo = 'WhatsApp';
    Navigator.of(context)
        .pushNamed(widget.cambiar ? '/perfil/celular/codigo' : '/registro/codigo')
        .then((_) => _enviado = false);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    return PasoRegistro(
      paso: estado.registro.numeroDe(PasoDeRegistro.celular),
      total: estado.registro.totalPasos,
      progreso: !widget.cambiar,
      titulo: tr('Tu número de celular'),
      detalle: tr('Lo confirmamos una sola vez. Así quien organiza un san sabe que eres tú.'),
      boton: tr('Confirmar mi número'),
      alBoton: _valido ? _enviar : null,
      hijos: <Widget>[
        CampoCelular(
          controlador: _telefono,
          decoracion: campoRegistro(context, tr('Celular'), error: _malo),
          // Enter hace lo mismo que «Confirmar mi número».
          alEnviar: (String _) {
            if (_valido) _enviar();
          },
          alCambiar: (String _) => setState(() {}),
        ),
        if (_malo) ErrorConIcono(_telefono.textoDeError),
        const SizedBox(height: 16),
        const SizedBox(height: 8),
        Text(tr('No te lo volvemos a pedir para entrar.'),
            style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
      ],
    );
  }
}

// ---------- El código (del correo o del celular) ----------

/// Para qué se pide el código: decide el texto, el número de paso y a dónde sigue.
enum ModoCodigo { celular, correo, entrarCorreo, olvidePin, cambiarCelular }


class PantallaRegistroCodigo extends StatefulWidget {
  const PantallaRegistroCodigo({super.key, this.modo = ModoCodigo.celular});

  final ModoCodigo modo;

  @override
  State<PantallaRegistroCodigo> createState() => _EstadoRegistroCodigo();
}

class _EstadoRegistroCodigo extends State<PantallaRegistroCodigo> {
  static const int _espera = 45;
  static const int _maximoReenvios = 3;
  static const Duration _vida = Duration(minutes: 10);

  late final TextEditingController _codigo;
  final CapturaDeCodigo _captura = CapturaDeCodigo();
  final FocusNode _foco = FocusNode();
  Timer? _reloj;
  Timer? _vence;
  int _segundos = _espera;

  /// Los intentos son de la pantalla, no de cada código: pedir otro código no los devuelve.
  int _intentos = 3;
  int _reenvios = 0;
  bool _vencido = false;
  bool _confirmado = false;
  String? _error;

  bool get _delCelular =>
      widget.modo == ModoCodigo.celular || widget.modo == ModoCodigo.cambiarCelular;

  @override
  void initState() {
    super.initState();
    _codigo = TextEditingController();
    _foco.addListener(_alCambiarFoco);
    _arrancarReloj();
    _arrancarVencimiento();
  }

  void _alCambiarFoco() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _vence?.cancel();
    // Salir sin confirmar: el número nuevo no se guarda y queda el de antes.
    if (_delCelular && !_confirmado) estado.registro.telefonoEnEspera = null;
    _foco.removeListener(_alCambiarFoco);
    _codigo.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _arrancarReloj() {
    _reloj?.cancel();
    _segundos = _espera;
    _reloj = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _segundos--);
      if (_segundos <= 0) t.cancel();
    });
  }

  /// El código vence a los 10 minutos de mandarlo.
  void _arrancarVencimiento() {
    _vence?.cancel();
    _vencido = false;
    _vence = Timer(_vida, () {
      if (!mounted) return;
      setState(() {
        _vencido = true;
        _codigo.clear();
        _error = tr('Ese código venció. Pide otro.');
      });
    });
  }

  void _reenviar() {
    if (_reenvios >= _maximoReenvios) return;
    setState(() {
      _reenvios++;
      _error = null;
      _codigo.clear();
    });
    _arrancarReloj();
    _arrancarVencimiento();
    avisar(context, tr('Te mandamos otro código'));
  }

  /// Enter y el botón son lo mismo: una sola vez hasta volver a esta pantalla.
  bool _enviado = false;

  void _verificar() {
    if (_enviado) return;
    if (_vencido) {
      setState(() {
        _codigo.clear();
        _error = tr('Ese código venció. Pide otro.');
      });
      return;
    }
    if (_codigo.text == '000000') {
      setState(() {
        _intentos--;
        _codigo.clear();
        _error = _intentos > 0
            ? tr('Ese código no es correcto. Te {v1}.', {'v1': _intentos == 1 ? tr('queda 1 intento') : tr('quedan {intentos} intentos', {'intentos': _intentos})})
            : tr('Ese código no es correcto. Vuelve atrás y empieza otra vez.');
      });
      return;
    }
    _enviado = true;
    final NavigatorState nav = Navigator.of(context);
    if (_delCelular) {
      // Recién ahora el número pasa a ser el de la persona.
      final String? nuevo = estado.registro.telefonoEnEspera;
      if (nuevo != null) estado.ponerTelefono(nuevo);
      estado.registro.telefonoEnEspera = null;
      _confirmado = true;
    }
    switch (widget.modo) {
      case ModoCodigo.celular:
        nav.pushNamed('/registro/datos').then((_) => _enviado = false);
      case ModoCodigo.correo:
        nav.pushNamed('/registro/telefono').then((_) => _enviado = false);
      case ModoCodigo.entrarCorreo:
        nav.pushNamed('/entrar/pin').then((_) => _enviado = false);
      case ModoCodigo.olvidePin:
        nav.pushNamed('/entrar/pin-nuevo').then((_) => _enviado = false);
      case ModoCodigo.cambiarCelular:
        nav.popUntil((Route<dynamic> r) => r.settings.name == '/perfil' || r.isFirst);
        avisar(context, tr('Tu número nuevo quedó confirmado.'));
    }
  }

  /// El código del correo trae 6 u 8 cifras; el del celular, 6.
  bool _completo(bool deCorreo) => deCorreo ? codigoDeCorreoCompleto(_codigo.text) : _codigo.text.length == 6;

  Widget _caja(int i) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String texto = _codigo.text;
    final bool lleno = i < texto.length;
    final bool activa = _foco.hasFocus && i == texto.length.clamp(0, 5);
    // Mínimo 48×56: con la letra grande las cajas crecen con la cifra.
    return Container(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 56),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _error != null ? c.error : (activa ? c.secondary : c.outline),
          width: activa || _error != null ? 2 : 1,
        ),
      ),
      child: Text(
        lleno ? texto[i] : '',
        style: t.textTheme.titleLarge!.copyWith(fontSize: 24),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool sinIntentos = _intentos <= 0;
    final DatosRegistro r = estado.registro;
    final bool deCorreo = widget.modo == ModoCodigo.correo ||
        widget.modo == ModoCodigo.entrarCorreo ||
        (widget.modo == ModoCodigo.olvidePin && r.via == 'Correo');
    final String telefonoCodigo = enmascararTelefono(r.telefonoEnEspera ?? estado.telefono);
    return PasoRegistro(
      paso: r.numeroDe(deCorreo ? PasoDeRegistro.correo : PasoDeRegistro.celular),
      total: r.totalPasos,
      progreso: widget.modo == ModoCodigo.celular || widget.modo == ModoCodigo.correo,
      titulo: deCorreo
          ? tr('Escribe el código que te llegó a {correoEnmascarado}', {'correoEnmascarado': r.correoEnmascarado})
          : tr('Escribe el código que te llegó al {telefonoCodigo}', {'telefonoCodigo': telefonoCodigo}),
      detalle: deCorreo ? tr('Lo mandamos a tu correo.') : tr('Lo mandamos por {canalCodigo}.', {'canalCodigo': r.canalCodigo}),
      boton: tr('Verificar código'),
      alBoton: _completo(deCorreo) && !sinIntentos && !_vencido ? _verificar : null,
      hijos: <Widget>[
        if (deCorreo)
          CampoCodigoCorreo(
            controlador: _codigo,
            captura: _captura,
            foco: _foco,
            decoracion: campoRegistro(context, tr('Código'), error: _error != null),
            alEnviar: () {
              if (_completo(true) && !sinIntentos && !_vencido) _verificar();
            },
            alCambiar: () {
              setState(() => _error = null);
              if (_captura.enviarYa(_codigo.text) && !sinIntentos && !_vencido) _verificar();
            },
          )
        else
        Semantics(
          label: tr('Código de 6 dígitos'),
          textField: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Stack(
              children: <Widget>[
                ExcludeSemantics(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[for (int i = 0; i < 6; i++) _caja(i)],
                  ),
                ),
                // Un solo campo oculto recibe lo que se escribe (y el autocompletado del SMS).
                Positioned.fill(
                  child: TextField(
                    controller: _codigo,
                    focusNode: _foco,
                    autofocus: true,
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    autofillHints: const <String>[AutofillHints.oneTimeCode],
                    enableInteractiveSelection: false,
                    showCursor: false,
                    inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(color: Color(0x00000000), fontSize: 1),
                    decoration: const InputDecoration(
                      counterText: '',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                    ),
                    textInputAction: TextInputAction.done,
                    // Enter hace lo mismo que el botón «Verificar código».
                    onSubmitted: (String _) {
                      if (_codigo.text.length == 6 && !sinIntentos && !_vencido) _verificar();
                    },
                    onChanged: (String _) => setState(() => _error = null),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_error != null) ErrorConIcono(_error!),
        const SizedBox(height: 24),
        if (_reenvios >= _maximoReenvios)
          Text(
            tr('Ya pediste tres códigos. Vuelve a intentarlo más tarde.'),
            style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
          )
        else if (_segundos > 0)
          Text(
            tr('Reenviar código en {segundos} s', {'segundos': _segundos}),
            style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: _reenviar, child: Text(tr('Reenviar código'))),
          ),
        const SizedBox(height: 12),
        NotaDemostracion(deCorreo
            ? tr('en esta maqueta no se manda ningún correo. Escribe cualquier código menos 000000.')
            : tr('en esta maqueta no se manda ningún mensaje. Escribe cualquier código menos 000000.')),
      ],
    );
  }
}

// ---------- Paso 3: datos ----------

class PantallaRegistroDatos extends StatefulWidget {
  const PantallaRegistroDatos({super.key});

  @override
  State<PantallaRegistroDatos> createState() => _EstadoRegistroDatos();
}

class _EstadoRegistroDatos extends State<PantallaRegistroDatos> {
  late final TextEditingController _nombre;
  late final TextEditingController _cedula;
  late final TextEditingController _pasaporte;
  late final TextEditingController _correo;
  TipoDocumento _tipo = TipoDocumento.cedula;
  String? _pais;

  @override
  void initState() {
    super.initState();
    // Con Google o Apple el nombre ya viene; se puede corregir.
    _nombre = TextEditingController(text: estado.registro.conCorreo ? '' : estado.registro.nombre);
    _cedula = TextEditingController();
    _pasaporte = TextEditingController();
    _correo = TextEditingController(text: estado.registro.correoEntrada);
  }

  /// El país del pasaporte sale de la misma lista y del mismo buscador que los celulares.
  Future<void> _elegirPaisPasaporte() async {
    final Pais? p = await elegirPais(context, paisPorDefecto);
    if (p != null) setState(() => _pais = p.nombre);
  }

  @override
  void dispose() {
    _nombre.dispose();
    _cedula.dispose();
    _pasaporte.dispose();
    _correo.dispose();
    super.dispose();
  }

  String get _digitosCedula => _cedula.text.replaceAll(RegExp(r'[^0-9]'), '');

  /// El error de validez de la cédula sale solo al tocar «Seguir», nunca mientras se escribe:
  /// así no sirve para ir probando dígitos.
  bool _cedulaFalla = false;

  bool get _pasaporteBueno => RegExp(r'^[A-Z0-9]{6,9}$').hasMatch(_pasaporte.text.trim());

  bool get _correoMalo {
    final String d = _correo.text.trim();
    return d.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(d);
  }

  bool get _listo {
    if (_nombre.text.trim().length < 3) return false;
    if (_correoMalo) return false;
    if (_tipo == TipoDocumento.cedula) return _digitosCedula.length == 11;
    return _pasaporteBueno && _pais != null;
  }

  void _seguir() {
    if (_tipo == TipoDocumento.cedula && !cedulaValida(_digitosCedula)) {
      setState(() => _cedulaFalla = true);
      return;
    }
    final DatosRegistro r = estado.registro;
    r.nombre = _nombre.text.trim();
    r.tipoDocumento = _tipo;
    r.documento =
        _tipo == TipoDocumento.cedula ? _digitosCedula : _pasaporte.text.trim().toUpperCase();
    r.paisPasaporte = _tipo == TipoDocumento.pasaporte ? _pais : null;
    r.correo = _correo.text.trim();
    Navigator.of(context).pushNamed('/registro/cuenta');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool esCedula = _tipo == TipoDocumento.cedula;
    return PasoRegistro(
      paso: estado.registro.numeroDe(PasoDeRegistro.datos),
      total: estado.registro.totalPasos,
      titulo: tr('Tus datos'),
      boton: tr('Seguir'),
      alBoton: _listo ? _seguir : null,
      hijos: <Widget>[
        const AgregarFotoRegistro(),
        const SizedBox(height: 16),
        TextField(
          controller: _nombre,
          textCapitalization: TextCapitalization.words,
          autofillHints: const <String>[AutofillHints.name],
          decoration: campo(tr('Nombre completo')),
          onChanged: (String _) => setState(() {}),
        ),
        const SizedBox(height: 16),
        SegmentedButton<TipoDocumento>(
          segments: <ButtonSegment<TipoDocumento>>[
            ButtonSegment<TipoDocumento>(value: TipoDocumento.cedula, label: Text(tr('Cédula'))),
            ButtonSegment<TipoDocumento>(
                value: TipoDocumento.pasaporte, label: Text(tr('Pasaporte'))),
          ],
          selected: <TipoDocumento>{_tipo},
          showSelectedIcon: false,
          onSelectionChanged: (Set<TipoDocumento> s) => setState(() => _tipo = s.first),
        ),
        const SizedBox(height: 16),
        if (esCedula) ...<Widget>[
          TextField(
            controller: _cedula,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[FormatoCedula()],
            decoration: campoRegistro(context, tr('Cédula'), error: _cedulaFalla, ayuda: '000-0000000-0'),
            onChanged: (String _) => setState(() => _cedulaFalla = false),
          ),
          if (_cedulaFalla) ErrorConIcono(tr('No pudimos validar esa cédula. Verifícala.')),
        ] else ...<Widget>[
          TextField(
            controller: _pasaporte,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
              FormatoMayusculas(),
              LengthLimitingTextInputFormatter(9),
            ],
            decoration: campo(tr('Número de pasaporte')),
            onChanged: (String _) => setState(() {}),
          ),
          const SizedBox(height: 4),
          Text(tr('De 6 a 9 letras o números.'),
              style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: 16),
          Semantics(
            button: true,
            label: tr('País del pasaporte: {v1}. Cambiar.', {'v1': _pais ?? tr('sin elegir')}),
            excludeSemantics: true,
            onTap: _elegirPaisPasaporte,
            child: InkWell(
              onTap: _elegirPaisPasaporte,
              child: InputDecorator(
                decoration: campo(tr('País del pasaporte')),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(_pais ?? tr('Elige el país'), style: t.textTheme.bodyLarge),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _correo,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const <String>[AutofillHints.email],
          decoration: campoRegistro(context, tr('Correo (opcional)'), error: _correoMalo),
          onChanged: (String _) => setState(() {}),
        ),
        if (_correoMalo) ErrorConIcono(tr('Escribe un correo válido o déjalo vacío.')),
        const SizedBox(height: 16),
        Text(
          tr('La cédula se usa para que los demás sepan que eres tú. No la mostramos completa.'),
          style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
        ),
      ],
    );
  }
}

// ---------- Paso 5: términos ----------

class PantallaRegistroTerminos extends StatefulWidget {
  const PantallaRegistroTerminos({super.key});

  @override
  State<PantallaRegistroTerminos> createState() => _EstadoRegistroTerminos();
}

class _EstadoRegistroTerminos extends State<PantallaRegistroTerminos> {
  static List<String> get _puntos => <String>[
    tr('MiSan no recibe, guarda ni mueve dinero. Los pagos son transferencias entre ustedes.'),
    tr('Lo que se acuerda en el san lo cumplen quien organiza y los participantes.'),
    tr('MiSan no garantiza que alguien pague: muestra quién pagó y quién no.'),
    tr('Un pago confirmado queda en la libreta y no se borra.'),
    tr('Tus datos se usan solo para el san. Puedes pedir verlos, corregirlos o borrarlos.'),
  ];

  bool _terminos = false;
  bool _datos = false;

  Widget _casilla(String texto, bool valor, ValueChanged<bool> alCambiar) {
    return CheckboxListTile(
      value: valor,
      onChanged: (bool? v) => alCambiar(v ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      title: Text(texto, style: Theme.of(context).textTheme.bodyLarge),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return PasoRegistro(
      paso: estado.registro.numeroDe(PasoDeRegistro.terminos),
      total: estado.registro.totalPasos,
      titulo: tr('Antes de empezar'),
      boton: tr('Aceptar y seguir'),
      alBoton: _terminos && _datos
          ? () => Navigator.of(context).pushNamed('/registro/seguridad')
          : null,
      hijos: <Widget>[
        for (final String p in _puntos)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Padding(
                  padding: EdgeInsets.only(top: 2, right: 12),
                  child: IconoMS(IconoMiSan.verificado, tam: 20),
                ),
                Expanded(child: Text(p, style: t.textTheme.bodyLarge)),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => Navigator.of(context).pushNamed('/terminos'),
            icon: const IconoMS(IconoMiSan.documento, tam: 20),
            label: Text(tr('Leer términos y privacidad completos')),
          ),
        ),
        const SizedBox(height: 8),
        _casilla(tr('Leí y acepto los Términos y la Política de privacidad'), _terminos,
            (bool v) => setState(() => _terminos = v)),
        _casilla(tr('Autorizo a MiSan a guardar mi cédula, teléfono y cuenta para operar el san'),
            _datos, (bool v) => setState(() => _datos = v)),
      ],
    );
  }
}

// ---------- Cierre: PIN y huella ----------

class PantallaRegistroSeguridad extends StatefulWidget {
  const PantallaRegistroSeguridad({super.key});

  @override
  State<PantallaRegistroSeguridad> createState() => _EstadoRegistroSeguridad();
}

class _EstadoRegistroSeguridad extends State<PantallaRegistroSeguridad> {
  /// 0 = crear el PIN, 1 = repetirlo, 2 = listo.
  int _fase = 0;
  String _pin = '';
  String _primero = '';
  String? _error;
  bool _biometria = true;

  void _digito(String d) {
    if (_fase > 1 || _pin.length >= 6) return;
    setState(() {
      _error = null;
      _pin += d;
    });
    if (_pin.length < 6) return;
    if (_fase == 0) {
      _primero = _pin;
      setState(() {
        _fase = 1;
        _pin = '';
      });
    } else if (_pin == _primero) {
      setState(() => _fase = 2);
    } else {
      setState(() {
        _fase = 0;
        _pin = '';
        _primero = '';
        _error = tr('Los PIN no coinciden. Vuelve a crearlo.');
      });
    }
  }

  void _borrar() {
    if (_pin.isEmpty || _fase > 1) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _listo() {
    // Abre la sesión y envía el pedido que hizo antes de tener cuenta, si lo hizo.
    final SanNuevo? san = estado.terminarRegistro();
    final NavigatorState nav = Navigator.of(context);
    nav.pushNamedAndRemoveUntil('/inicio', (Route<dynamic> r) => false);
    if (san == null) {
      avisar(context, tr('Tu cuenta está lista'));
      return;
    }
    // Venía de una invitación: queda dentro del san.
    nav.pushNamed('/san/primas');
    avisar(context, tr('Ya estás en {nombre}. {v1} de {participantes} dentro.', {'nombre': san.nombre, 'v1': san.dentro + 1, 'participantes': san.participantes}));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final String titulo = _fase == 0
        ? tr('Crea tu PIN de 6 dígitos')
        : (_fase == 1 ? tr('Repítelo') : tr('Tu PIN está listo'));
    return PasoRegistro(
      paso: estado.registro.numeroDe(PasoDeRegistro.pin),
      total: estado.registro.totalPasos,
      etiqueta: tr('Último paso'),
      titulo: titulo,
      detalle: _fase == 2
          ? null
          : tr('Lo usarás para abrir MiSan. No se lo des a nadie.'),
      boton: tr('Listo'),
      alBoton: _fase == 2 ? _listo : null,
      hijos: <Widget>[
        if (_fase < 2) ...<Widget>[
          Center(child: PuntosPin(llenos: _pin.length, color: c.onSurface)),
          if (_error != null) ErrorConIcono(_error!),
          const SizedBox(height: 16),
          Center(
            child: TecladoPin(alDigito: _digito, alBorrar: _borrar, color: c.onSurface),
          ),
        ] else
          Container(
            decoration: BoxDecoration(
              color: c.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: MergeSemantics(
              child: Row(
                children: <Widget>[
                  const IconoMS(IconoMiSan.huella, tam: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(tr('Abrir con huella o rostro'), style: t.textTheme.bodyLarge),
                  ),
                  Switch(
                    value: _biometria,
                    onChanged: (bool v) => setState(() => _biometria = v),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
