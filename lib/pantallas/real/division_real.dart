import '../../idioma.dart';
import '../../widgets/abrir_una_vez.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../archivos/archivos.dart' show ArchivoElegido, NoSePudoLeerArchivo;
import '../../datos.dart';
import '../../paises.dart' show celularBonito, urlWhatsApp;
import '../../real/divisiones_reales.dart';
import '../../real/mensajes.dart';
import '../../real/pagos_reales.dart';
import '../../real/sanes_reales.dart';
import '../../real/sesion_real.dart';
import '../../servidor/modo.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/selector_moneda.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/campo_celular.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/grupo.dart';
import '../../widgets/iconos.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import 'salida_real.dart' show CuentaParaDevolver;

String _corto(String n) => n.trim().split(' ').first;

/// «la mitad», «1 número», «2 números»: lo que lleva la persona invitada.
String parteTexto(double numeros) {
  final int mitades = (numeros * 2).round();
  return mitades == 1 ? tr('la mitad') : cantidadTexto(mitades, 2);
}

/// Quién organiza el san [sanId] (primer nombre), o «quien organiza» si no se sabe.
String _organiza(String sanId) {
  final LibroReal l = sanesReales.libro;
  final String? fila = l.filaOrganiza(sanId);
  return fila == null ? tr('quien organiza') : _corto(l.nombreDe(fila));
}

String textoCuentaNoDa(Moneda moneda) =>
    tr('La cuenta de lo que hay que devolver no da {palabra} enteros; pídele a quien organiza que lo revise.', {'palabra': moneda.palabra});

/// Lo que dice la división, según quién la mira y en qué va.
String textoDeDivision(DivisionReal d) {
  final String b = d.paraNombre.isEmpty ? tr('la otra persona') : _corto(d.paraNombre);
  final String tel = d.paraTelefono == null || d.paraTelefono!.isEmpty ? '' : ' (${celularBonito(d.paraTelefono!)})';
  final String org = _organiza(d.sanId);
  switch (d.estado) {
    case 'esperando':
      if (d.puedoResponder) return tr('{deNombre} te invita a llevar {parteTexto} de su número.', {'deNombre': d.deNombre, 'parteTexto': parteTexto(d.numeros)});
      if (d.miPapel == 'organizo') {
        return tr('{deNombre} quiere dividir su número con {b}{tel}. Falta que {b} acepte.', {'deNombre': d.deNombre, 'b': b, 'tel': tel});
      }
      return tr('Esperando que {b} abra el enlace y acepte.', {'b': b});
    case 'aceptada_por_persona':
      if (d.puedoAprobar) {
        return tr('{deNombre} quiere dividir su número con {b}{tel}: {parteTexto} para {b}. {b} ya aceptó.', {'deNombre': d.deNombre, 'b': b, 'tel': tel, 'parteTexto': parteTexto(d.numeros)});
      }
      return tr('Falta que {org} lo apruebe.', {'org': org});
    case 'por_devolver':
      if (d.puedoPagar) return tr('Para entrar, le pagas a {deNombre} tu parte de lo que ya se pagó.', {'deNombre': d.deNombre});
      if (d.miPapel == 'divido') return tr('{b} tiene que pagarte su parte de lo que ya se pagó.', {'b': b});
      return tr('Falta que {b} pague su parte de lo que ya se pagó.', {'b': b});
    case 'aceptada':
      return d.miPapel == 'me_invitan' ? tr('Ya estás en {sanNombre}.', {'sanNombre': d.sanNombre}) : tr('Listo: {b} entró al san con {parteTexto}.', {'b': b, 'parteTexto': parteTexto(d.numeros)});
    case 'rechazada':
      return tr('No se aprobó la división.');
    case 'no_aceptada':
      return d.miPapel == 'me_invitan' ? tr('No aceptaste la división.') : tr('{b} no aceptó la división.', {'b': b});
    case 'cancelada':
      return tr('Se canceló la división.');
  }
  return '';
}

/// La división abierta que pedí yo en [sanId], si la hay.
DivisionReal? divisionAbiertaMia(String sanId) {
  for (final DivisionReal d in divisionesReales.de(sanId)) {
    if (d.abierta && d.miPapel == 'divido') return d;
  }
  return null;
}

/// ¿El menú ⋮ ofrece «Dividir mi número» en [san]? Con una abierta, siempre («División en espera»); si no, solo
/// donde el servidor tiene las funciones y la cuenta da.
bool ofreceDividirReal(San san) {
  if (!modoReal || divisionesReales.disponible != true) return false;
  if (divisionAbiertaMia(san.id) != null) return true;
  final String? e = sanesReales.estadoDe[san.id];
  if (e != 'formando' && e != 'activo') return false;
  return contextoDeSan(san)?.puedeDividir ?? false;
}

String etiquetaDeDividirReal(San san) {
  if (divisionAbiertaMia(san.id) != null) return tr('División en espera');
  return contextoDeSan(san)?.etiqueta ?? tr('Dividir mi número');
}

/// «Dividir mi número»: abre la hoja, o la división en espera.
Future<void> dividirMiNumeroReal(BuildContext context, San san) async {
  final NavigatorState nav = Navigator.of(context);
  final DivisionReal? abierta = divisionAbiertaMia(san.id);
  if (abierta != null) {
    nav.pushNamed('/division/${abierta.id}');
    return;
  }
  final ContextoDivision? c = contextoDeSan(san);
  if (c == null || !c.puedeDividir) return;
  final String? id = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (BuildContext hoja) => _HojaDividirReal(contexto: c, san: san),
  );
  if (id != null) nav.pushNamed('/division/$id');
}

class _HojaDividirReal extends StatefulWidget {
  const _HojaDividirReal({required this.contexto, required this.san});

  final ContextoDivision contexto;
  final San san;

  @override
  State<_HojaDividirReal> createState() => _EstadoHojaDividirReal();
}

class _EstadoHojaDividirReal extends State<_HojaDividirReal> {
  final TextEditingController _nombre = TextEditingController();
  final ControladorCelular _celular = ControladorCelular();
  late int _pasa = _opciones.isEmpty
      ? 1
      : _opciones.firstWhere((int m) => m * 2 >= _c.mitades, orElse: () => _opciones.first);
  String? _error;

  ContextoDivision get _c => widget.contexto;

  /// Las partes que se pueden pasar, en mitades de número.
  List<int> get _opciones => <int>[
        for (int m = 1; m < _c.mitades; m++)
          if (_c.parteValida(m)) m,
      ];

  @override
  void dispose() {
    _nombre.dispose();
    _celular.dispose();
    super.dispose();
  }

  bool get _listo => _nombre.text.trim().length >= 2 && _celular.e164 != null;

  Future<void> _pedir() async {
    final String? tel = _celular.e164;
    if (!_listo || tel == null) return;
    await unaVez('pedir-division-${widget.san.id}', () async {
      try {
        final String id = await pedirDivisionReal(widget.san.id, _nombre.text.trim(), tel, _pasa / 2);
        if (!mounted) return;
        cerrarUnaVez(context, id);
      } on ErrorDeServidor catch (e) {
        if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final List<int> opciones = _opciones;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(header: true, child: Text(_c.etiqueta, style: t.textTheme.titleLarge)),
            const SizedBox(height: 12),
            TextField(
              controller: _nombre,
              textCapitalization: TextCapitalization.words,
              decoration: campo(tr('Nombre de la otra persona')),
              onChanged: (String _) => setState(() {}),
            ),
            const SizedBox(height: 12),
            CampoCelular(
              controlador: _celular,
              decoracion: campo(tr('Celular'), errorText: _celular.error ? _celular.textoDeError : null),
              alCambiar: (String _) => setState(() {}),
            ),
            if (opciones.length > 1) ...<Widget>[
              const SizedBox(height: 16),
              Text(tr('¿Cuánto le pasas?'), style: t.textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                for (final int m in opciones)
                  ChoiceChip(
                    label: Text(cantidadTexto(m, 2)),
                    selected: _pasa == m,
                    onSelected: (bool _) => setState(() => _pasa = m),
                  ),
              ]),
            ],
            const SizedBox(height: 8),
            Text(
              tr('Te quedas con {cantidadTexto}. Le pasas {cantidadTexto2}. '
              'Cobran en la misma fecha. Quien organiza tiene que aprobarlo.', {'cantidadTexto': cantidadTexto(_c.mitades - _pasa, 2), 'cantidadTexto2': cantidadTexto(_pasa, 2)}),
              style: t.textTheme.bodyMedium,
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 8),
              ErrorConIcono(_error!),
            ],
            const SizedBox(height: 16),
            FilledButton(onPressed: _listo ? _pedir : null, child: Text(tr('Pedir la división'))),
          ],
        ),
      ),
    );
  }
}

/// La clave de [unaVez] de cada acción de la división (la misma apaga el botón mientras envía).
String _claveDeDivision(String clave, DivisionReal d) => 'division-$clave-${d.id}';

/// Una acción de la división: una llamada a la vez, con el mensaje del servidor tal cual si dice que no.
Future<void> _accionDeDivision(BuildContext context, String clave, DivisionReal d, Future<void> Function() hacer,
    {String? listo}) async {
  await unaVez(_claveDeDivision(clave, d), () async {
    try {
      await hacer();
      if (context.mounted && listo != null) avisar(context, listo);
    } on ErrorDeServidor catch (e) {
      if (context.mounted && !e.sesionVencida) avisar(context, e.mensaje);
    }
  });
}

/// Los botones de la división según lo que el servidor dice que puedo hacer.
List<Widget> botonesDeDivision(BuildContext context, DivisionReal d) {
  return <Widget>[
    if (d.puedoAprobar) ...<Widget>[
      MientrasUnaVez(
        clave: _claveDeDivision('aprueba', d),
        builder: (BuildContext _, bool ocupado) => FilledButton.tonal(
          onPressed: ocupado
              ? null
              : () => _accionDeDivision(context, 'aprueba', d, () => responderDivisionReal(d, true),
                  listo: tr('Listo: aprobaste la división.')),
          child: Text(tr('Aprobar')),
        ),
      ),
      MientrasUnaVez(
        clave: _claveDeDivision('noaprueba', d),
        builder: (BuildContext _, bool ocupado) => TextButton(
          onPressed: ocupado
              ? null
              : () => _accionDeDivision(context, 'noaprueba', d, () => responderDivisionReal(d, false)),
          child: Text(tr('No aprobar')),
        ),
      ),
    ] else if (d.miPapel == 'organizo' && d.estado == 'por_devolver')
      // Con el san andando y el pago por venir, quien organiza solo puede no aprobarla.
      MientrasUnaVez(
        clave: _claveDeDivision('noaprueba', d),
        builder: (BuildContext _, bool ocupado) => TextButton(
          onPressed: ocupado
              ? null
              : () => _accionDeDivision(context, 'noaprueba', d, () => responderDivisionReal(d, false)),
          child: Text(tr('No aprobar')),
        ),
      ),
    if (d.puedoCancelar)
      TextButton(
        onPressed: () => _accionDeDivision(context, 'cancela', d, () => cancelarDivisionReal(d),
            listo: tr('Cancelamos la división.')),
        child: Text(tr('Cancelar la división')),
      ),
  ];
}

/// «Divisiones» en la pantalla del san: una fila por división, con sus botones.
class TarjetaDivisiones extends StatelessWidget {
  const TarjetaDivisiones({super.key, required this.san, this.margen = const EdgeInsets.fromLTRB(16, 16, 16, 0)});

  final San san;

  /// En computadora va arriba a la derecha, sin el margen del teléfono.
  final EdgeInsets margen;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: divisionesReales,
      builder: (BuildContext context, Widget? _) {
        final List<DivisionReal> lista = divisionesReales.de(san.id);
        if (divisionesReales.disponible != true || lista.isEmpty) return const SizedBox.shrink();
        return Grupo(titulo: tr('Divisiones'), margen: margen, borde: margen == EdgeInsets.zero, hijos: <Widget>[
          for (final DivisionReal d in lista) _FilaDivision(key: ValueKey<String>('division-${d.id}'), division: d),
        ]);
      },
    );
  }
}

class _FilaDivision extends StatelessWidget {
  const _FilaDivision({super.key, required this.division});

  final DivisionReal division;

  @override
  Widget build(BuildContext context) {
    final DivisionReal d = division;
    final List<Widget> botones = <Widget>[
      ...botonesDeDivision(context, d),
      if (d.puedoPagar)
        FilledButton.tonal(
          onPressed: () => Navigator.of(context).pushNamed('/division/${d.id}'),
          child: Text(tr('Pagar mi parte')),
        ),
    ];
    return Fila(
      inicio: const CuadritoIcono(IconoMiSan.ronda),
      titulo: textoDeDivision(d),
      flecha: true,
      alTocar: () => Navigator.of(context).pushNamed('/division/${d.id}'),
      pie: botones.isEmpty ? null : Wrap(spacing: 8, runSpacing: 4, children: botones),
    );
  }
}

/// Las divisiones que me tocan resolver, para «Te toca» de Inicio.
List<Widget> filasDeDivisionesReal(BuildContext context) {
  if (divisionesReales.disponible != true) return const <Widget>[];
  return <Widget>[
    for (final DivisionReal d in divisionesReales.todos)
      if (d.abierta && (d.puedoResponder || d.puedoAprobar || d.puedoPagar))
        Fila(
          inicio: const CuadritoIcono(IconoMiSan.ronda),
          titulo: d.puedoPagar
              ? tr('División en {sanNombre}: falta tu pago', {'sanNombre': d.sanNombre})
              : tr('División de número en {sanNombre}: falta tu respuesta', {'sanNombre': d.sanNombre}),
          flecha: true,
          alTocar: () => Navigator.of(context).pushNamed('/division/${d.id}'),
        ),
  ];
}

/// La división con todo lo que da el servidor: enlace, cuentas, botones y pago.
class PantallaDivisionReal extends StatefulWidget {
  const PantallaDivisionReal({super.key, required this.id});

  final String id;

  @override
  State<PantallaDivisionReal> createState() => _EstadoDivisionReal();
}

class _EstadoDivisionReal extends State<PantallaDivisionReal> {
  bool _leida = false;
  Uint8List? _comprobante;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    await divisionesReales.cargarTodos();
    if (mounted) setState(() => _leida = true);
  }

  Future<void> _adjuntar() async {
    try {
      final ArchivoElegido? a = await elegirComprobanteReal();
      if (a == null || !mounted) return;
      setState(() => _comprobante = a.bytes);
    } on NoSePudoLeerArchivo {
      if (mounted) avisar(context, tr('No pudimos leer esa foto. Prueba con otra.'));
    }
  }

  List<Widget> _enlace(BuildContext context, DivisionReal d) {
    final String? clave = d.clave;
    if (clave == null || d.miPapel != 'divido' || d.estado != 'esperando') return const <Widget>[];
    final ThemeData t = Theme.of(context);
    final String enlace = enlaceDeDivision(clave);
    final String b = d.paraNombre.isEmpty ? tr('La otra persona') : _corto(d.paraNombre);
    return <Widget>[
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => abrirEnlaceUnaVez(urlWhatsApp(d.paraTelefono ?? '', texto: mensajeDivisionDe(d, enlace))),
        child: Text(tr('Enviarle el enlace por WhatsApp')),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: mensajeDivisionDe(d, enlace)));
          if (context.mounted) avisar(context, tr('Copiamos el mensaje con el enlace.'));
        },
        child: Text(tr('Copiar el mensaje')),
      ),
      const SizedBox(height: 8),
      SelectableText(enlace, style: t.textTheme.bodySmall),
      const SizedBox(height: 8),
      Text(
        tr('{b} tiene que abrir este enlace con su cuenta de MiSan para aceptar. '
        'Después lo aprueba quien organiza ({organiza}).', {'b': b, 'organiza': _organiza(d.sanId)}),
        style: t.textTheme.bodyMedium,
      ),
    ];
  }

  List<Widget> _pago(BuildContext context, DivisionReal d) {
    if (d.estado != 'por_devolver') return const <Widget>[];
    final ThemeData t = Theme.of(context);
    final LibroReal l = sanesReales.libro;
    final List<PagoReal> enviados = <PagoReal>[
      for (final PagoReal p in l.pagos)
        if (p.divisionId == d.id && p.estado == 'enviado') p,
    ];
    final bool soyA = d.miPapel == 'divido';
    final List<Widget> w = <Widget>[const SizedBox(height: 16)];
    final int? monto = d.monto, falta = d.falta;
    if (monto == null || falta == null) {
      if (d.puedoPagar || soyA || d.miPapel == 'organizo') w.add(Text(textoCuentaNoDa(d.moneda), style: t.textTheme.bodyLarge));
      return w;
    }
    w.add(Text(tr('Lo ya pagado que le toca: {dinero} · devuelto {dinero2} · falta {dinero3}', {'dinero': d.dinero(monto), 'dinero2': d.dinero(d.devuelto ?? 0), 'dinero3': d.dinero(falta)}),
        style: t.textTheme.bodyLarge));
    for (final PagoReal p in enviados) {
      w.add(const SizedBox(height: 8));
      w.add(Text(tr('{corto} dice que pagó {dinero}.', {'corto': _corto(l.nombreDe(p.de)), 'dinero': d.dinero(p.monto)}), style: t.textTheme.bodyLarge));
      if (soyA) {
        w.add(FilledButton(
          onPressed: () => _accionDeDivision(context, 'llego-${p.id}', d, () async {
            await revisarPagoReal(p, true);
            await divisionesReales.cargarSan(d.sanId);
            await divisionesReales.cargarTodos();
          }),
          child: Text(tr('Me llegó')),
        ));
        w.add(OutlinedButton(
          onPressed: () => _accionDeDivision(context, 'nollego-${p.id}', d, () async {
            await revisarPagoReal(p, false);
            await divisionesReales.cargarSan(d.sanId);
            await divisionesReales.cargarTodos();
          }),
          child: Text(tr('No llegó')),
        ));
      }
    }
    if (d.puedoPagar && falta > 0) {
      w.add(CuentaParaDevolver(nombre: d.deNombre, division: d.id));
      if (enviados.isEmpty) {
        w.add(const SizedBox(height: 8));
        w.add(Text(tr('Le mandas {dinero}', {'dinero': d.dinero(falta)}), style: t.textTheme.titleMedium));
        w.add(const SizedBox(height: 8));
        w.add(OutlinedButton.icon(
          onPressed: _adjuntar,
          icon: Icon(_comprobante != null ? Icons.check_rounded : Icons.photo_outlined),
          label: Text(_comprobante != null ? tr('Comprobante listo') : tr('Adjuntar comprobante')),
        ));
        w.add(const SizedBox(height: 8));
        w.add(FilledButton(
          onPressed: () => _accionDeDivision(context, 'paga', d, () => pagarDevolucionDivisionReal(d, falta, _comprobante),
              listo: tr('Le avisamos a {deNombre}', {'deNombre': d.deNombre})),
          child: Text(tr('Ya pagué')),
        ));
      } else {
        w.add(Text(tr('Falta que {deNombre} confirme que le llegó.', {'deNombre': d.deNombre}), style: t.textTheme.bodyMedium));
      }
    }
    return w;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[divisionesReales, sanesReales]),
      builder: (BuildContext context, Widget? _) {
        final ThemeData t = Theme.of(context);
        final DivisionReal? d = divisionesReales.porId(widget.id);
        final List<Widget> cuerpo = <Widget>[];
        if (d == null) {
          cuerpo.add(_leida
              ? Text(tr('Esa división no está en tu lista.'), style: t.textTheme.bodyLarge)
              : Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))));
        } else {
          final String b = d.paraNombre.isEmpty ? tr('La otra persona') : _corto(d.paraNombre);
          cuerpo.add(Text(d.sanNombre, style: t.textTheme.titleMedium));
          cuerpo.add(const SizedBox(height: 8));
          cuerpo.add(Text(textoDeDivision(d), style: t.textTheme.bodyLarge));
          cuerpo.add(const SizedBox(height: 12));
          cuerpo.add(Text(
              tr('{deNombre} se queda con {cantidadTexto} y {b} lleva {cantidadTexto2}.', {'deNombre': d.deNombre, 'cantidadTexto': cantidadTexto(d.mitadesQuedan, 2), 'b': b, 'cantidadTexto2': cantidadTexto(d.mitadesPasa, 2)}),
              style: t.textTheme.bodyMedium));
          if (d.cuotaB != null) {
            cuerpo.add(Text(tr('Cada fecha, {v1} {dinero}'
                '{v2}.', {'v1': d.miPapel == 'me_invitan' ? tr('tú pagas') : tr('{b} paga', {'b': b}), 'dinero': d.dinero(d.cuotaB!), 'v2': d.llegaB == null ? '' : tr(' y le llegan {dinero}', {'dinero': d.dinero(d.llegaB!)})})));
          }
          if (d.fechaCobro != null) {
            cuerpo.add(Text(tr('Cobran el {fechaCorta} {year}.', {'fechaCorta': fechaCorta(d.fechaCobro!), 'year': d.fechaCobro!.year})));
          }
          cuerpo.addAll(_enlace(context, d));
          cuerpo.addAll(_pago(context, d));
          final List<Widget> botones = botonesDeDivision(context, d);
          if (botones.isNotEmpty) {
            cuerpo.add(const SizedBox(height: 16));
            cuerpo.add(Wrap(spacing: 8, runSpacing: 4, children: botones));
          }
        }
        return Scaffold(
          appBar: AppBar(
              title: Text(d != null && d.miPapel == 'organizo' ? tr('Dividir un número') : tr('Dividir mi número')),
              leading: const BotonVolver('/inicio')),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: cuerpo),
        );
      },
    );
  }
}

/// La división vista con su enlace (`/d/<clave>`): lo que da `ver_division` y «Aceptar» / «No aceptar».
class PantallaDivisionClaveReal extends StatefulWidget {
  const PantallaDivisionClaveReal({super.key, required this.clave});

  final String clave;

  @override
  State<PantallaDivisionClaveReal> createState() => _EstadoDivisionClave();
}

class _EstadoDivisionClave extends State<PantallaDivisionClaveReal> {
  bool _cargando = true;
  bool _ocupado = false;
  String? _error;
  String? _respuesta;
  DivisionReal? _d;

  bool get _haySesion => sesionReal.actual != null;

  @override
  void initState() {
    super.initState();
    if (_haySesion) {
      _leer();
    } else {
      // Sin cuenta abierta: se recuerda el enlace y se abre al entrar.
      divisionPendiente = widget.clave;
      _cargando = false;
    }
  }

  Future<void> _leer() async {
    try {
      final DivisionReal? d = await verDivisionReal(widget.clave);
      if (!mounted) return;
      setState(() {
        _d = d;
        _error = d == null ? tr('Ese enlace de división no existe o ya no sirve.') : null;
        _cargando = false;
      });
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.sesionVencida ? null : e.mensaje;
        _cargando = false;
      });
    }
  }

  Future<void> _responder(bool acepta) async {
    final DivisionReal? d = _d;
    if (d == null || _ocupado) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await responderDivisionConClaveReal(widget.clave, acepta);
      divisionPendiente = null;
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _respuesta = acepta
            ? tr('Listo: aceptaste. Falta que quien organiza lo apruebe.')
            : tr('Listo: le avisamos a {deNombre} que no aceptaste.', {'deNombre': d.deNombre});
      });
    } on ErrorDeServidor catch (e) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _error = e.sesionVencida ? null : e.mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final DivisionReal? d = _d;
    final List<Widget> cuerpo = <Widget>[];
    if (!_haySesion) {
      cuerpo.add(Text(tr('Entra con tu cuenta de MiSan para ver esta división y responder.'), style: t.textTheme.bodyLarge));
      cuerpo.add(const SizedBox(height: 16));
      cuerpo.add(FilledButton(
        onPressed: () => Navigator.of(context).pushNamed('/entrar'),
        child: Text(tr('Entrar')),
      ));
    } else if (_cargando) {
      cuerpo.add(Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))));
    } else if (d == null) {
      cuerpo.add(ErrorConIcono(_error ?? tr('Ese enlace de división no existe o ya no sirve.')));
    } else {
      cuerpo.add(Text(d.sanNombre, style: t.textTheme.titleMedium));
      cuerpo.add(const SizedBox(height: 8));
      if (d.moneda == Moneda.usd) {
        cuerpo.add(const PastillaDolares());
        cuerpo.add(const SizedBox(height: 8));
      }
      cuerpo.add(Text(
          d.numerosQuedan > 0 && d.numeros >= 1
              ? tr('{deNombre} se queda con {numerosTexto} y tú llevarías {numerosTexto2}.', {'deNombre': d.deNombre, 'numerosTexto': numerosTexto(d.numerosQuedan), 'numerosTexto2': numerosTexto(d.numeros)})
              : tr('{deNombre} quiere dividir su número contigo: tú llevarías {parteDeDivisionTexto}.', {'deNombre': d.deNombre, 'parteDeDivisionTexto': parteDeDivisionTexto(d.numeros, d.numerosQuedan)}),
          style: t.textTheme.bodyLarge));
      if (d.cuotaB != null) {
        cuerpo.add(const SizedBox(height: 8));
        cuerpo.add(Text(
            tr('Pagarías {dinero} cada fecha'
            '{v1}.', {'dinero': d.dinero(d.cuotaB!), 'v1': d.llegaB == null ? '' : tr(' · cobrarías {dinero}{v1}', {'dinero': d.dinero(d.llegaB!), 'v1': d.fechaCobro == null ? '' : tr(' el {fechaLarga}', {'fechaLarga': fechaLarga(d.fechaCobro!).toLowerCase()})})})));
      }
      if (d.sanEmpezado && d.monto != null) {
        cuerpo.add(Text(tr('El san ya empezó: para entrar pagas {dinero}.', {'dinero': d.dinero(d.monto!)})));
      }
      if (_respuesta != null) {
        cuerpo.add(const SizedBox(height: 16));
        cuerpo.add(Text(_respuesta!, style: t.textTheme.titleMedium));
      } else if (d.puedoResponder) {
        cuerpo.add(const SizedBox(height: 16));
        cuerpo.add(FilledButton(onPressed: _ocupado ? null : () => _responder(true), child: Text(tr('Aceptar'))));
        cuerpo.add(const SizedBox(height: 8));
        cuerpo.add(OutlinedButton(onPressed: _ocupado ? null : () => _responder(false), child: Text(tr('No aceptar'))));
      } else {
        cuerpo.add(const SizedBox(height: 12));
        cuerpo.add(Text(textoDeDivision(d), style: t.textTheme.bodyMedium));
      }
      if (_error != null) {
        cuerpo.add(const SizedBox(height: 12));
        cuerpo.add(ErrorConIcono(_error!));
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('Dividir un número')), leading: const BotonVolver('/inicio')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: cuerpo),
    );
  }
}
