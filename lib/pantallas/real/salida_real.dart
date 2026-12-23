import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../archivos/archivos.dart' show ArchivoElegido, NoSePudoLeerArchivo;
import '../../datos.dart';
import '../../idioma.dart';
import '../../real/mensajes.dart' show fechasDeCobroDe;
import '../../real/pagos_reales.dart';
import '../../real/sanes_reales.dart';
import '../../real/sesion_real.dart';
import '../../servidor/servidor.dart';
import '../../tema.dart';
import '../../widgets/cerrar_hoja.dart';
import '../../widgets/boton_volver.dart';
import '../../widgets/campo_celular.dart';
import '../../widgets/grupo.dart';
import '../../widgets/iconos.dart';
import '../../widgets/registro.dart' show ErrorConIcono;
import 'pagos_real.dart' show cargarSiFalta;

/// Una llamada al servidor desde un botón: avisa el mensaje del servidor si dice que no.
Future<bool> _probar(BuildContext context, Future<void> Function() accion, {String? listo}) async {
  try {
    await accion();
    if (context.mounted && listo != null) avisar(context, listo);
    return true;
  } on ErrorDeServidor catch (e) {
    if (context.mounted && !e.sesionVencida) avisar(context, e.mensaje);
    return false;
  }
}

bool _ocupadoPedir = false;

/// H14: lo que se dice a quien tiene más de un turno antes de pedir salir.
String textoPedirSalirVarios(
        {required String san, required String numeros, required String fechas, required String organiza}) =>
    tr('Dejarías tus {numeros} (cobras {fechas}). {organiza} decide y te dice si te toca devolver o recibir dinero.', {'numeros': numeros, 'fechas': fechas, 'organiza': organiza});

/// «Pedir salir del san» (quien participa, desde el menú del san): `pedir_salida`.
Future<void> pedirSalirReal(BuildContext context, San san) async {
  final List<DateTime> suyas = fechasDeCobroDe(san, yo);
  final bool varios = suyas.length > 1;
  final bool? si = await showDialog<bool>(
    context: context,
    builder: (BuildContext d) => AlertDialog(
      title: Text(varios ? tr('¿Pedir salir de {nombre}?', {'nombre': san.nombre}) : tr('Pedir salir del san')),
      content: Text(varios
          ? textoPedirSalirVarios(
              san: san.nombre,
              numeros: cantidadTexto(san.numerosDe(yo), san.escala),
              fechas: frasePuestos(suyas),
              organiza: san.organizadora.corto)
          : tr('Quien organiza decide. Te decimos cómo quedan las cuentas.')),
      actions: <Widget>[
        TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Cancelar'))),
        FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('Pedir salir'))),
      ],
    ),
  );
  if (si != true || !context.mounted || _ocupadoPedir) return;
  _ocupadoPedir = true;
  try {
    await _probar(context, () => pedirSalidaReal(san.id), listo: tr('Pediste salir. Falta quien organiza.'));
  } finally {
    _ocupadoPedir = false;
  }
}

/// «Sacar del san» (quien organiza, en Miembros): abre la salida abierta o la pide (`pedir_salida` con el miembro).
Future<void> sacarDelSanReal(BuildContext context, San san, Miembro m) async {
  final String? fila = sanesReales.filaDe[san.id]?[m.id];
  if (fila == null || _ocupadoPedir) return;
  final SalidaReal? abierta = sanesReales.libro.salidaAbiertaDe(fila);
  if (abierta != null) {
    Navigator.of(context).pushNamed('/salida', arguments: abierta.id);
    return;
  }
  final bool? si = await showDialog<bool>(
    context: context,
    builder: (BuildContext d) => AlertDialog(
      title: Text(tr('Sacar del san')),
      content: Text(tr('Después buscas quién toma el número de {corto}.', {'corto': m.corto})),
      actions: <Widget>[
        TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Cancelar'))),
        FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('Sacar del san'))),
      ],
    ),
  );
  if (si != true || !context.mounted) return;
  _ocupadoPedir = true;
  try {
    String? id;
    final bool ok = await _probar(context, () async => id = await pedirSalidaReal(san.id, miembro: fila));
    if (ok && id != null && context.mounted) Navigator.of(context).pushNamed('/salida', arguments: id);
  } finally {
    _ocupadoPedir = false;
  }
}

/// Las salidas abiertas que me tocan, para Inicio y Pagos.
List<Widget> filasDeSalidasReal(BuildContext context) {
  final LibroReal l = sanesReales.libro;
  return <Widget>[
    for (final SalidaReal x in l.misSalidasAbiertas())
      Fila(
        inicio: const CuadritoIcono(IconoMiSan.cuota),
        titulo: tr('Pedido de salida'),
        subtitulo: '${sanPorId(x.sanId)?.nombre ?? ''} · ${x.saleNombre ?? l.nombreDe(x.miembro)}',
        flecha: true,
        alTocar: () => Navigator.of(context).pushNamed('/salida', arguments: x.id),
      ),
  ];
}

/// El pedido de salida con lo que da el servidor: quién sale, quién toma el número, lo que falta
/// devolver (`cuenta_de_salida`) y lo que le toca hacer a cada quien.
class PantallaSalidaReal extends StatefulWidget {
  const PantallaSalidaReal({super.key, required this.id});

  final String id;

  @override
  State<PantallaSalidaReal> createState() => _EstadoSalidaReal();
}

class _EstadoSalidaReal extends State<PantallaSalidaReal> {
  ({int monto, int devuelto, int falta})? _cuenta;
  String? _estadoLeido;
  String? _error;
  bool _ocupado = false;
  Uint8List? _comprobante;

  @override
  void initState() {
    super.initState();
    cargarSiFalta(this);
  }

  @override
  void dispose() {
    super.dispose();
  }

  /// Lee la cuenta cuando cambia el estado de la salida (y la primera vez).
  void _leerCuentaSiCambio(SalidaReal x) {
    // Con `ver_salidas` la cuenta ya viene en la fila: no hace falta pedirla aparte.
    final int? m = x.monto, d = x.devuelto, f = x.falta;
    if (m != null && d != null && f != null) {
      _cuenta = (monto: m, devuelto: d, falta: f);
      _estadoLeido = x.estado;
      return;
    }
    if (_estadoLeido == x.estado) return;
    _estadoLeido = x.estado;
    WidgetsBinding.instance.addPostFrameCallback((Duration _) async {
      try {
        final ({int monto, int devuelto, int falta})? c = await cuentaDeSalidaReal(x.id);
        if (!mounted) return;
        setState(() => _cuenta = c);
      } on ErrorDeServidor catch (e) {
        if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
      }
    });
  }

  Future<void> _hacer(Future<void> Function() accion, {String? listo}) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await accion();
      if (mounted && listo != null) avisar(context, listo);
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) setState(() => _error = e.mensaje);
    } finally {
      // Lo que falta devolver se vuelve a pedir al servidor.
      _estadoLeido = null;
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// «Lo tomo yo»: si quien organiza ya cobra en otra fecha, antes se le avisa.
  Future<void> _tomoYo(LibroReal l, SalidaReal x) async {
    final String? org = l.filaOrganiza(x.sanId);
    String? fechaDe(String? fila) {
      for (final Map<String, Object?> c in l.cobros) {
        if (c['miembro_id'] == fila && c['tomado_de'] == null) return '${c['fecha_id']}';
      }
      return null;
    }

    final String? propia = fechaDe(org);
    final String? deQuien = fechaDe(x.miembro);
    if (propia != null && deQuien != null && propia != deQuien) {
      String f(String id) {
        final DateTime? d = l.diaDeFecha(id);
        return d == null ? '' : fechaSinDia(d);
      }

      final bool? si = await showDialog<bool>(
        context: context,
        builder: (BuildContext d) => AlertDialog(
          content: Text(tr('Vas a cobrar en dos fechas: la tuya ({f}) y la de {nombreDe} '
              '({f2}). También te toca pagar las dos cuotas en cada fecha.', {'f': f(propia), 'nombreDe': l.nombreDe(x.miembro), 'f2': f(deQuien)})),
          actions: <Widget>[
            TextButton(onPressed: () => cerrarUnaVez(d, false), child: Text(tr('Cancelar'))),
            FilledButton(onPressed: () => cerrarUnaVez(d, true), child: Text(tr('Sí, lo tomo yo'))),
          ],
        ),
      );
      if (si != true || !mounted) return;
    }
    await _hacer(() => tomarNumeroReal(x.id));
  }

  void _otraPersona(SalidaReal x) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (BuildContext hoja) => _HojaOtraPersonaReal(
        alMandar: (String nombre, String telefono) async {
          if (!cerrarUnaVez(hoja)) return;
          await _hacer(() => tomarNumeroReal(x.id, nombre: nombre, telefono: telefono));
        },
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sanesReales,
      builder: (BuildContext context, Widget? _) {
        final ThemeData t = Theme.of(context);
        final LibroReal l = sanesReales.libro;
        final SalidaReal? x = l.salida(widget.id);
        final List<Widget> cuerpo = <Widget>[];
        if (x == null) {
          cuerpo.add(sanesReales.cargado
              ? Text(tr('Esa salida no está en tu lista.'), style: t.textTheme.bodyLarge)
              : Center(child: CircularProgressIndicator(semanticsLabel: tr('Cargando'))));
        } else {
          _leerCuentaSiCambio(x);
          final Set<String> mias = l.misFilas;
          final String? org = l.filaOrganiza(x.sanId);
          final bool organiza = org != null && mias.contains(org);
          final bool soyQuienSale = mias.contains(x.miembro);
          final bool soyQuienToma = x.toma != null && mias.contains(x.toma);
          final bool puedeCancelar = x.abierta &&
              (organiza ||
                  x.pedidaPor == sesionReal.actual?.personaId ||
                  (x.pedidaPor == null && x.pedidaPorOrganiza == false && soyQuienSale));
          final String quien = x.saleNombre ?? l.nombreDe(x.miembro);
          final String? toma = x.toma == null ? null : (x.tomaNombre ?? l.nombreDe(x.toma!));
          final ({int monto, int devuelto, int falta})? c = _cuenta;
          cuerpo.add(Text('${sanPorId(x.sanId)?.nombre ?? ''} · $quien', style: t.textTheme.titleMedium));
          cuerpo.add(const SizedBox(height: 8));
          if (c != null && x.abierta) {
            cuerpo.add(Text(
                tr('Lo que puso: {dineroDe} · devuelto {dineroDe2} · falta {dineroDe3}', {'dineroDe': dineroDe(x.sanId, c.monto), 'dineroDe2': dineroDe(x.sanId, c.devuelto), 'dineroDe3': dineroDe(x.sanId, c.falta)}),
                style: t.textTheme.bodyLarge));
            cuerpo.add(const SizedBox(height: 12));
          }
          switch (x.estado) {
            case 'buscando':
              if (organiza) {
                cuerpo.add(Text(tr('¿Quién toma el número de {quien}?', {'quien': quien}), style: t.textTheme.bodyLarge));
                cuerpo.add(const SizedBox(height: 12));
                cuerpo.add(FilledButton(
                    onPressed: _ocupado ? null : () => _tomoYo(l, x), child: Text(tr('Lo tomo yo'))));
                cuerpo.add(const SizedBox(height: 8));
                cuerpo.add(OutlinedButton(
                    onPressed: _ocupado ? null : () => _otraPersona(x), child: Text(tr('Lo toma otra persona'))));
              } else {
                cuerpo.add(Text(tr('Falta que quien organiza busque quién toma el número.'),
                    style: t.textTheme.bodyLarge));
              }
              break;
            case 'esperando_persona':
              if (soyQuienToma) {
                cuerpo.add(Text(conPunto(tr('Te proponen tomar el número de {quien}', {'quien': quien})), style: t.textTheme.bodyLarge));
                cuerpo.add(const SizedBox(height: 12));
                cuerpo.add(FilledButton(
                  onPressed: _ocupado ? null : () => _hacer(() => responderSalidaReal(x.id, true)),
                  child: Text(tr('Acepto')),
                ));
                cuerpo.add(const SizedBox(height: 8));
                cuerpo.add(OutlinedButton(
                  onPressed: _ocupado ? null : () => _hacer(() => responderSalidaReal(x.id, false)),
                  child: Text(tr('No acepto')),
                ));
              } else {
                cuerpo.add(Text(tr('Esperando que {v1} acepte tomar el número.', {'v1': toma ?? ''}), style: t.textTheme.bodyLarge));
              }
              break;
            case 'por_devolver':
              {
              final List<PagoReal> pagos = l.pagosDeSalida(x.id);
              final List<PagoReal> enviados = <PagoReal>[
                for (final PagoReal p in pagos)
                  if (p.estado == 'enviado') p,
              ];
              if (soyQuienToma) {
                cuerpo.add(Text(tr('Le devuelves a {quien} lo que ya puso.', {'quien': quien}), style: t.textTheme.bodyLarge));
                cuerpo.add(Text(tr('Hasta que {quien} confirme que le llegó, sigue en el san.', {'quien': quien}),
                    style: t.textTheme.bodyMedium));
                cuerpo.add(CuentaParaDevolver(nombre: quien, salida: x.id));
                cuerpo.add(const SizedBox(height: 12));
                // El monto es lo que falta según el servidor: no se escribe a mano. Con una devolución
                // enviada y sin confirmar, se espera a que quien sale diga si le llegó.
                if (c != null && c.falta > 0 && enviados.isEmpty) {
                  final int falta = c.falta;
                  cuerpo.add(Text(tr('Le mandas {dineroDe}', {'dineroDe': dineroDe(x.sanId, falta)}), style: t.textTheme.titleMedium));
                  cuerpo.add(const SizedBox(height: 8));
                  cuerpo.add(OutlinedButton.icon(
                    onPressed: _ocupado ? null : _adjuntar,
                    icon: Icon(_comprobante != null ? Icons.check_rounded : Icons.photo_outlined),
                    label: Text(_comprobante != null ? tr('Comprobante listo') : tr('Adjuntar comprobante')),
                  ));
                  cuerpo.add(const SizedBox(height: 8));
                  cuerpo.add(FilledButton(
                    onPressed: _ocupado
                        ? null
                        : () => _hacer(() => pagarDevolucionReal(x.id, falta, _comprobante),
                            listo: tr('Le avisamos a {quien}', {'quien': quien})),
                    child: Text(tr('Ya pagué')),
                  ));
                }
              } else if (!soyQuienSale) {
                cuerpo.add(Text(tr('Esperando que {v1} le devuelva a {quien} lo que puso.', {'v1': toma ?? '', 'quien': quien}),
                    style: t.textTheme.bodyLarge));
              }
              for (final PagoReal p in enviados) {
                cuerpo.add(const SizedBox(height: 8));
                cuerpo.add(Text(tr('{nombreDe} dice que pagó {dineroDe}.', {'nombreDe': l.nombreDe(p.de), 'dineroDe': dineroDe(x.sanId, p.monto)}), style: t.textTheme.bodyLarge));
                if (soyQuienSale) {
                  cuerpo.add(FilledButton(
                    onPressed: _ocupado ? null : () => _hacer(() => revisarPagoReal(p, true)),
                    child: Text(tr('Me llegó')),
                  ));
                  cuerpo.add(OutlinedButton(
                    onPressed: _ocupado ? null : () => _hacer(() => revisarPagoReal(p, false)),
                    child: Text(tr('No llegó')),
                  ));
                }
              }
              }
              break;
            case 'aplicada':
              cuerpo.add(Text(tr('{quien} salió del san{v1}.', {'quien': quien, 'v1': toma == null ? '' : tr(': su número lo tomó {toma}', {'toma': toma})}),
                  style: t.textTheme.bodyLarge));
              break;
            case 'rechazada':
              cuerpo.add(Text(conPunto(tr('No se aceptó la salida de {quien}', {'quien': quien})), style: t.textTheme.bodyLarge));
              break;
            default:
              cuerpo.add(Text(tr('Esta salida se canceló.'), style: t.textTheme.bodyLarge));
          }
          if (_error != null) {
            cuerpo.add(const SizedBox(height: 12));
            cuerpo.add(ErrorConIcono(_error!));
          }
          if (puedeCancelar) {
            cuerpo.add(const SizedBox(height: 16));
            cuerpo.add(TextButton(
              onPressed: _ocupado ? null : () => _hacer(() => cancelarSalidaReal(x.id), listo: tr('Cancelamos la salida')),
              child: Text(tr('Cancelar la salida')),
            ));
          }
        }
        return Scaffold(
          appBar: AppBar(title: Text(tr('Pedido de salida')), leading: BotonVolver('/inicio')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: cuerpo,
          ),
        );
      },
    );
  }
}

/// «¿Quién toma el número?»: nombre y celular de una persona nueva.
class _HojaOtraPersonaReal extends StatefulWidget {
  const _HojaOtraPersonaReal({required this.alMandar});

  final Future<void> Function(String nombre, String telefono) alMandar;

  @override
  State<_HojaOtraPersonaReal> createState() => _EstadoHojaOtraPersonaReal();
}

class _EstadoHojaOtraPersonaReal extends State<_HojaOtraPersonaReal> {
  final TextEditingController _nombre = TextEditingController();
  final ControladorCelular _celular = ControladorCelular();

  @override
  void dispose() {
    _nombre.dispose();
    _celular.dispose();
    super.dispose();
  }

  bool get _listo => _nombre.text.trim().length >= 2 && _celular.e164 != null;

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(header: true, child: Text(tr('¿Quién toma el número?'), style: t.textTheme.titleLarge)),
            const SizedBox(height: 12),
            TextField(
              controller: _nombre,
              textCapitalization: TextCapitalization.words,
              decoration: campo(tr('Nombre')),
              onChanged: (String _) => setState(() {}),
            ),
            const SizedBox(height: 12),
            CampoCelular(
              controlador: _celular,
              decoracion: campo(tr('Celular'), errorText: _celular.error ? _celular.textoDeError : null),
              alCambiar: (String _) => setState(() {}),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _listo ? () => widget.alMandar(_nombre.text.trim(), _celular.e164!) : null,
              child: Text(tr('Mandar invitación')),
            ),
          ],
        ),
      ),
    );
  }
}

/// La cuenta de quien recibe una devolución (`cuenta_para_devolver`), al tocar «Ver su cuenta».
/// Si no la tiene guardada: «Pregúntale a {Nombre} cómo quiere que le pagues.»
class CuentaParaDevolver extends StatefulWidget {
  const CuentaParaDevolver({super.key, required this.nombre, this.salida, this.cubierta, this.division});

  final String nombre;
  final String? salida;
  final String? cubierta;
  final String? division;

  @override
  State<CuentaParaDevolver> createState() => _EstadoCuentaParaDevolver();
}

class _EstadoCuentaParaDevolver extends State<CuentaParaDevolver> {
  bool _leida = false;
  bool _leyendo = false;
  Map<String, Object?>? _cuenta;

  Future<void> _ver() async {
    if (_leyendo) return;
    setState(() => _leyendo = true);
    try {
      final Map<String, Object?>? c = await cuentaParaDevolverReal(salida: widget.salida, cubierta: widget.cubierta, division: widget.division);
      if (mounted) setState(() {
        _cuenta = c;
        _leida = true;
      });
    } on ErrorDeServidor catch (e) {
      if (mounted && !e.sesionVencida) avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _leyendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    if (!_leida) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton(onPressed: _leyendo ? null : _ver, child: Text(tr('Ver su cuenta'))),
      );
    }
    final Map<String, Object?>? c = _cuenta;
    if (c == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(tr('Pregúntale a {nombre} cómo quiere que le pagues.', {'nombre': widget.nombre}), style: t.textTheme.bodyMedium),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        <String>[
          '${c['banco'] ?? ''} · ${c['tipo'] ?? ''}',
          tr('Cuenta {v1}', {'v1': c['numero'] ?? ''}),
          tr('A nombre de {v1}', {'v1': c['titular'] ?? ''}),
          if ((c['documento'] ?? '') != '') tr('Documento {c}', {'c': c['documento']}),
        ].join('\n'),
        style: t.textTheme.bodyMedium,
      ),
    );
  }
}
