import '../idioma.dart';
import '../servidor/servidor.dart' show ErrorDeServidor;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/barra.dart';
import '../widgets/boton_volver.dart';
import '../widgets/formatos.dart';
import '../widgets/registro.dart';

// idiomas: fuera
const List<String> _bancos = <String>[
  'Banco Popular',
  'Banreservas',
  'BHD',
  'Scotiabank',
  'Banco Santa Cruz',
  'Banco Caribe',
  'Banesco',
  'Promerica',
  'APAP',
  'Asociación Cibao',
  'Banco López de Haro',
  'Banco Vimenca',
  'Banco BDI',
  'Banco Ademi',
];
// idiomas: dentro

class PantallaCuenta extends StatefulWidget {
  const PantallaCuenta({super.key, this.registro = false, this.inicial, this.alGuardar});

  /// Paso 4 del registro: otro título, el botón dice «Seguir» y sigue a los términos.
  final bool registro;

  /// Modo real: la cuenta que trae el servidor y cómo se guarda allá (si falla, se dice y la
  /// persona sigue en la pantalla con lo escrito).
  final CuentaCobro? inicial;
  final Future<void> Function(CuentaCobro cuenta)? alGuardar;

  /// Una llamada en curso (un segundo toque no hace nada).
  static bool _guardando = false;

  @override
  State<PantallaCuenta> createState() => _EstadoPantallaCuenta();
}

class _EstadoPantallaCuenta extends State<PantallaCuenta> {
  final GlobalKey<FormState> _clave = GlobalKey<FormState>();
  late String _banco;
  late String _tipo;
  late TipoDocumento _documento;
  late final TextEditingController _numero;
  late final TextEditingController _titular;
  late final TextEditingController _cedula;
  late final TextEditingController _pais;
  late final TextEditingController _pasaporte;

  @override
  void initState() {
    super.initState();
    final DatosRegistro r = estado.registro;
    // En el registro la cuenta empieza vacía, con el nombre y el documento del paso 4.
    final CuentaCobro c = widget.registro
        ? CuentaCobro(
            banco: _bancos.first,
            tipo: 'Ahorro', // idiomas: no
            numero: '',
            titular: r.nombre,
            tipoDocumento: r.tipoDocumento,
            documento: r.documento,
            paisPasaporte: r.paisPasaporte,
          )
        : (widget.inicial ?? estado.cuenta);
    _banco = _bancos.contains(c.banco) ? c.banco : _bancos.first;
    _tipo = c.tipo == 'Corriente' ? 'Corriente' : 'Ahorro'; // idiomas: no
    _documento = c.tipoDocumento;
    _numero = TextEditingController(text: c.numero);
    _titular = TextEditingController(text: c.titular);
    final bool esCedula = c.tipoDocumento == TipoDocumento.cedula;
    _cedula = TextEditingController(text: esCedula ? cedulaConGuiones(c.documento) : '');
    _pais = TextEditingController(text: esCedula ? '' : (c.paisPasaporte ?? ''));
    _pasaporte = TextEditingController(text: esCedula ? '' : c.documento);
  }

  @override
  void dispose() {
    _numero.dispose();
    _titular.dispose();
    _cedula.dispose();
    _pais.dispose();
    _pasaporte.dispose();
    super.dispose();
  }

  String? _validarNumero(String? v) {
    final String d = (v ?? '').trim();
    if (d.length < 6 || d.length > 20) return tr('Escribe el número de cuenta, solo los números');
    return null;
  }

  String? _validarTitular(String? v) {
    if ((v ?? '').trim().isEmpty) return tr('Escribe el nombre como aparece en el banco');
    return null;
  }

  /// La validez de la cédula solo se dice al tocar el botón, nunca mientras se escribe (ni al
  /// escribir en otro campo): así no sirve para ir probando dígitos. Igual que en el registro.
  bool _cedulaFalla = false;

  String? _validarCedula(String? v) {
    final String d = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length != 11) return tr('La cédula tiene 11 dígitos');
    return null;
  }

  String? _validarPais(String? v) {
    if ((v ?? '').trim().isEmpty) return tr('Escribe el país');
    return null;
  }

  String? _validarPasaporte(String? v) {
    final String d = (v ?? '').trim();
    if (!RegExp(r'^[A-Za-z0-9]{6,12}$').hasMatch(d)) return tr('Revisa el número de pasaporte');
    return null;
  }

  /// En el registro el botón se apaga hasta que todo esté bien.
  bool get _listo {
    if (_validarNumero(_numero.text) != null || _validarTitular(_titular.text) != null) {
      return false;
    }
    if (_documento == TipoDocumento.cedula) {
      return _cedula.text.replaceAll(RegExp(r'[^0-9]'), '').length == 11;
    }
    return _validarPais(_pais.text) == null && _validarPasaporte(_pasaporte.text) == null;
  }

  Future<void> _guardar() async {
    final FormState? f = _clave.currentState;
    if (f == null || !f.validate()) return;
    final bool esCedula = _documento == TipoDocumento.cedula;
    if (esCedula && !cedulaValida(_cedula.text.replaceAll(RegExp(r'[^0-9]'), ''))) {
      setState(() => _cedulaFalla = true);
      return;
    }
    final CuentaCobro cuenta = CuentaCobro(
      banco: _banco,
      tipo: _tipo,
      numero: _numero.text.trim(),
      titular: _titular.text.trim(),
      tipoDocumento: _documento,
      documento: esCedula
          ? _cedula.text.replaceAll(RegExp(r'[^0-9]'), '')
          : _pasaporte.text.trim().toUpperCase(),
      paisPasaporte: esCedula ? null : _pais.text.trim(),
    );
    final Future<void> Function(CuentaCobro cuenta)? alGuardar = widget.alGuardar;
    if (alGuardar != null) {
      if (PantallaCuenta._guardando) return;
      PantallaCuenta._guardando = true;
      try {
        await alGuardar(cuenta);
      } on ErrorDeServidor catch (e) {
        PantallaCuenta._guardando = false;
        if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
        return;
      }
      PantallaCuenta._guardando = false;
      if (!mounted) return;
    } else {
      estado.guardarCuenta(cuenta);
    }
    if (widget.registro) {
      Navigator.of(context).pushNamed('/registro/terminos');
      return;
    }
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed('/perfil');
    }
    avisar(context, tr('Cuenta guardada'));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool esCedula = _documento == TipoDocumento.cedula;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.registro ? '' : tr('Cuenta de cobro')),
        leading: BotonVolver(widget.registro ? '/bienvenida' : '/perfil'),
      ),
      body: Form(
        key: _clave,
        autovalidateMode:
            widget.registro ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
        onChanged: widget.registro ? () => setState(() {}) : null,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            if (widget.registro)
              CabezaRegistro(
                paso: estado.registro.numeroDe(PasoDeRegistro.cuenta),
                total: estado.registro.totalPasos,
                titulo: tr('¿Dónde quieres recibir tu turno?'),
              ),
            Text(
              tr('Aquí te pagan cuando te toca recibir. MiSan no mueve dinero: solo le muestra esta cuenta a quien te tiene que pagar.'),
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              initialValue: _banco,
              isExpanded: true,
              decoration: campo(tr('Banco')),
              items: <DropdownMenuItem<String>>[
                for (final String b in _bancos)
                  DropdownMenuItem<String>(value: b, child: Text(b)),
              ],
              onChanged: (String? v) {
                if (v != null) setState(() => _banco = v);
              },
            ),
            const SizedBox(height: 16),
            Text(tr('Tipo de cuenta'), style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: <ButtonSegment<String>>[
                ButtonSegment<String>(
                    value: 'Ahorro', // idiomas: no
                    label: Text(tr('Ahorro'))),
                ButtonSegment<String>(
                    value: 'Corriente', // idiomas: no
                    label: Text(tr('Corriente'))),
              ],
              selected: <String>{_tipo},
              showSelectedIcon: false,
              onSelectionChanged: (Set<String> s) => setState(() => _tipo = s.first),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _numero,
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
              decoration: campo(tr('Número de cuenta')),
              validator: _validarNumero,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _titular,
              textCapitalization: TextCapitalization.words,
              decoration: campo(tr('Titular')),
              validator: _validarTitular,
            ),
            const SizedBox(height: 16),
            SegmentedButton<TipoDocumento>(
              segments: <ButtonSegment<TipoDocumento>>[
                ButtonSegment<TipoDocumento>(value: TipoDocumento.cedula, label: Text(tr('Cédula'))),
                ButtonSegment<TipoDocumento>(
                    value: TipoDocumento.pasaporte, label: Text(tr('Pasaporte'))),
              ],
              selected: <TipoDocumento>{_documento},
              showSelectedIcon: false,
              onSelectionChanged: (Set<TipoDocumento> s) => setState(() => _documento = s.first),
            ),
            const SizedBox(height: 16),
            if (esCedula) ...<Widget>[
              TextFormField(
                controller: _cedula,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[FormatoCedula()],
                decoration: campo(tr('Cédula')),
                validator: _validarCedula,
                onChanged: (String _) {
                  if (_cedulaFalla) setState(() => _cedulaFalla = false);
                },
              ),
              if (_cedulaFalla) ErrorConIcono(tr('No pudimos validar esa cédula. Verifícala.')),
            ]
            else ...<Widget>[
              TextFormField(
                controller: _pais,
                textCapitalization: TextCapitalization.words,
                decoration: campo(tr('País del pasaporte')),
                validator: _validarPais,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _pasaporte,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                  FormatoMayusculas(),
                  LengthLimitingTextInputFormatter(12),
                ],
                decoration: campo(tr('Número de pasaporte')),
                validator: _validarPasaporte,
              ),
            ],
            const SizedBox(height: 8),
            Text(
              tr('Si eres extranjero, puedes usar tu pasaporte.'),
              style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BarraInferior(
        hijos: <Widget>[
          Expanded(
            child: FilledButton(
              onPressed: widget.registro && !_listo ? null : _guardar,
              child: Text(widget.registro ? tr('Seguir') : tr('Guardar cuenta')),
            ),
          ),
        ],
      ),
    );
  }
}
