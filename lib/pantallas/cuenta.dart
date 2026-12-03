import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../datos.dart';
import '../tema.dart';
import '../widgets/barra.dart';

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

/// Muestra la cédula como ###-#######-# mientras se escribe.
class _FormatoCedula extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    String d = nuevo.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length > 11) d = d.substring(0, 11);
    final String t = cedulaConGuiones(d);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

class _Mayusculas extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue viejo, TextEditingValue nuevo) {
    return nuevo.copyWith(text: nuevo.text.toUpperCase());
  }
}

class PantallaCuenta extends StatefulWidget {
  const PantallaCuenta({super.key});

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
    final CuentaCobro c = estado.cuenta;
    _banco = _bancos.contains(c.banco) ? c.banco : _bancos.first;
    _tipo = c.tipo == 'Corriente' ? 'Corriente' : 'Ahorro';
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
    if (d.length < 6 || d.length > 20) return 'Escribe el número de cuenta, solo los números';
    return null;
  }

  String? _validarTitular(String? v) {
    if ((v ?? '').trim().isEmpty) return 'Escribe el nombre como aparece en el banco';
    return null;
  }

  String? _validarCedula(String? v) {
    final String d = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (d.length != 11) return 'La cédula tiene 11 dígitos';
    if (!cedulaValida(d)) return 'Revisa la cédula: el número no cuadra';
    return null;
  }

  String? _validarPais(String? v) {
    if ((v ?? '').trim().isEmpty) return 'Escribe el país';
    return null;
  }

  String? _validarPasaporte(String? v) {
    final String d = (v ?? '').trim();
    if (!RegExp(r'^[A-Za-z0-9]{6,12}$').hasMatch(d)) return 'Revisa el número de pasaporte';
    return null;
  }

  void _guardar() {
    final FormState? f = _clave.currentState;
    if (f == null || !f.validate()) return;
    final bool esCedula = _documento == TipoDocumento.cedula;
    estado.guardarCuenta(CuentaCobro(
      banco: _banco,
      tipo: _tipo,
      numero: _numero.text.trim(),
      titular: _titular.text.trim(),
      tipoDocumento: _documento,
      documento: esCedula
          ? _cedula.text.replaceAll(RegExp(r'[^0-9]'), '')
          : _pasaporte.text.trim().toUpperCase(),
      paisPasaporte: esCedula ? null : _pais.text.trim(),
    ));
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed('/perfil');
    }
    avisar(context, 'Cuenta guardada');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final ColorScheme c = t.colorScheme;
    final bool esCedula = _documento == TipoDocumento.cedula;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cuenta de cobro'),
        leading: Navigator.of(context).canPop()
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Volver',
                onPressed: () => volver(context, '/perfil'),
              ),
      ),
      body: Form(
        key: _clave,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            Text(
              'Aquí te pagan cuando te toca recibir. MiSan no mueve dinero: solo le muestra esta cuenta a quien te tiene que pagar.',
              style: t.textTheme.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              initialValue: _banco,
              isExpanded: true,
              decoration: campo('Banco'),
              items: <DropdownMenuItem<String>>[
                for (final String b in _bancos)
                  DropdownMenuItem<String>(value: b, child: Text(b)),
              ],
              onChanged: (String? v) {
                if (v != null) setState(() => _banco = v);
              },
            ),
            const SizedBox(height: 16),
            Text('Tipo de cuenta', style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const <ButtonSegment<String>>[
                ButtonSegment<String>(value: 'Ahorro', label: Text('Ahorro')),
                ButtonSegment<String>(value: 'Corriente', label: Text('Corriente')),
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
              decoration: campo('Número de cuenta'),
              validator: _validarNumero,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _titular,
              textCapitalization: TextCapitalization.words,
              decoration: campo('Titular'),
              validator: _validarTitular,
            ),
            const SizedBox(height: 16),
            SegmentedButton<TipoDocumento>(
              segments: const <ButtonSegment<TipoDocumento>>[
                ButtonSegment<TipoDocumento>(value: TipoDocumento.cedula, label: Text('Cédula')),
                ButtonSegment<TipoDocumento>(
                    value: TipoDocumento.pasaporte, label: Text('Pasaporte')),
              ],
              selected: <TipoDocumento>{_documento},
              showSelectedIcon: false,
              onSelectionChanged: (Set<TipoDocumento> s) => setState(() => _documento = s.first),
            ),
            const SizedBox(height: 16),
            if (esCedula)
              TextFormField(
                controller: _cedula,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[_FormatoCedula()],
                decoration: campo('Cédula'),
                validator: _validarCedula,
              )
            else ...<Widget>[
              TextFormField(
                controller: _pais,
                textCapitalization: TextCapitalization.words,
                decoration: campo('País del pasaporte'),
                validator: _validarPais,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _pasaporte,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
                  _Mayusculas(),
                  LengthLimitingTextInputFormatter(12),
                ],
                decoration: campo('Número de pasaporte'),
                validator: _validarPasaporte,
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Si eres extranjero, puedes usar tu pasaporte.',
              style: t.textTheme.labelMedium!.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BarraInferior(
        hijos: <Widget>[
          Expanded(
            child: FilledButton(
              onPressed: _guardar,
              child: const Text('Guardar cuenta'),
            ),
          ),
        ],
      ),
    );
  }
}
