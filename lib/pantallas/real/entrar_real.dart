import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../idioma.dart';
import '../../real/correo_sugerido.dart';
import '../../real/sesion_real.dart';
import '../../tema.dart';
import '../../widgets/cerrar_hoja.dart' show cerrarUnaVez;
import '../../widgets/registro.dart';
import 'marco_entrar.dart';

/// «Tu correo»: el primer paso del modo real. Sin Google ni Apple hasta la fase C5.
class PantallaEntrarReal extends StatefulWidget {
  const PantallaEntrarReal({super.key});

  @override
  State<PantallaEntrarReal> createState() => _EstadoEntrarReal();
}

class _EstadoEntrarReal extends State<PantallaEntrarReal> {
  /// Al volver con «Cambiar» el correo ya está escrito.
  final TextEditingController _correo = TextEditingController(text: sesionReal.correoPedido ?? '');

  @override
  void initState() {
    super.initState();
    sesionReal.olvidarError(avisar: false);
  }

  @override
  void dispose() {
    _correo.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final NavigatorState nav = Navigator.of(context);
    final bool ok = await sesionReal.pedir(_correo.text);
    if (ok && mounted) await nav.pushNamed('/entrar/codigo');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sesionReal,
      builder: (BuildContext context, Widget? _) {
        final String? error = sesionReal.error;
        return MarcoEntrar(
          aviso: sesionReal.aviso,
          titulo: tr('Entra con tu correo'),
          detalle: tr('Te enviaremos un código de 6 cifras para confirmar que el correo es tuyo.'),
          boton: tr('Enviarme el código'),
          alBoton: sesionReal.cargando ? null : _enviar,
          ocupado: sesionReal.cargando,
          hijos: <Widget>[
            TextField(
              controller: _correo,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const <String>[AutofillHints.email],
              decoration: campoEntrar(context, tr('Correo'), error: error != null),
              textInputAction: TextInputAction.done,
              onSubmitted: (String _) {
                if (!sesionReal.cargando) _enviar();
              },
              onChanged: (String _) {
                sesionReal.olvidarError();
                setState(() {});
              },
            ),
            if (error != null) ErrorConIcono(error),
            // 0.42.0: «¿Quisiste decir …@gmail.com?» si el dominio parece mal escrito; al tocarlo se corrige.
            if (sugerirCorreo(_correo.text) case final String sugerido)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const ValueKey<String>('correo sugerido'),
                  onPressed: () {
                    _correo.text = sugerido;
                    sesionReal.olvidarError();
                    setState(() {});
                  },
                  child: Text(tr('¿Quisiste decir {sugerido}?', {'sugerido': sugerido})),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// «Revisa tu correo» (0.38.1, maqueta `docs/maquetas/0381/entrar-codigo.png`): título corto; «Te enviamos un código
/// de 6 cifras a» en texto normal; el correo en su propia línea, en negrita y siempre en una línea, con «Cambiar»;
/// el campo «Código» con cifras grandes; «Entrar»; y la ayuda para pedir otro código.
class PantallaCodigoReal extends StatefulWidget {
  const PantallaCodigoReal({super.key});

  @override
  State<PantallaCodigoReal> createState() => _EstadoCodigoReal();
}

class _EstadoCodigoReal extends State<PantallaCodigoReal> {
  /// Segundos de espera antes de poder pedir otro código.
  static const int espera = 60;

  final TextEditingController _codigo = TextEditingController();
  Timer? _reloj;
  int _segundos = espera;

  @override
  void initState() {
    super.initState();
    sesionReal.olvidarError(avisar: false);
    _arrancarReloj();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _codigo.dispose();
    super.dispose();
  }

  void _arrancarReloj() {
    _reloj?.cancel();
    _segundos = espera;
    _reloj = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _segundos--);
      if (_segundos <= 0) t.cancel();
    });
  }

  bool get _completo => _codigo.text.length == 6;

  Future<void> _entrar() async {
    if (!_completo) return;
    final bool ok = await sesionReal.entrar(_codigo.text);
    // Si falló, la persona sigue aquí con el mensaje del servidor; si entró, VigilaSesion la lleva a Inicio.
    if (!ok && mounted) _codigo.clear();
  }

  /// «Pegar el código» (0.41.1, F61): toma las primeras 6 cifras de lo copiado (los correos traen el código con
  /// espacios o con texto alrededor).
  Future<void> _pegar() async {
    final ClipboardData? d = await Clipboard.getData(Clipboard.kTextPlain);
    final String cifras = (d?.text ?? '').replaceAll(RegExp(r'\D'), '');
    if (!mounted) return;
    if (cifras.length < 6) {
      avisar(context, tr('Lo copiado no tiene un código de 6 cifras.'));
      return;
    }
    sesionReal.olvidarError();
    _codigo.value = TextEditingValue(text: cifras.substring(0, 6), selection: const TextSelection.collapsed(offset: 6));
    setState(() {});
  }

  Future<void> _otro() async {
    final String? correo = sesionReal.correoPedido;
    if (correo == null) return;
    final bool ok = await sesionReal.pedir(correo);
    if (ok && mounted) {
      _codigo.clear();
      _arrancarReloj();
      avisar(context, tr('Te enviamos otro código.'));
    }
  }

  /// «Cambiar»: vuelve al paso del correo, con el correo ya escrito.
  void _cambiar() {
    sesionReal.olvidarError(avisar: false);
    if (Navigator.of(context).canPop()) {
      cerrarUnaVez(context);
    } else {
      Navigator.of(context).pushReplacementNamed('/entrar');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    final TextStyle ayuda = t.textTheme.bodyMedium!.copyWith(fontSize: 15, height: 1.45, color: entrarTintaSuave);
    return ListenableBuilder(
      listenable: sesionReal,
      builder: (BuildContext context, Widget? _) {
        final String? error = sesionReal.error;
        final String correo = sesionReal.correoPedido ?? '';
        return MarcoEntrar(
          conVolver: true,
          titulo: tr('Revisa tu correo'),
          cuerpo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(tr('Te enviamos un código de 6 cifras a'), style: estiloDetalleEntrar(context)),
              Row(
                children: <Widget>[
                  Expanded(child: CorreoEnUnaLinea(correo)),
                  const SizedBox(width: 8),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: t.textTheme.bodyMedium!.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    onPressed: sesionReal.cargando ? null : _cambiar,
                    child: Text(tr('Cambiar'), semanticsLabel: tr('Cambiar el correo')),
                  ),
                ],
              ),
            ],
          ),
          boton: tr('Entrar'),
          alBoton: _completo && !sesionReal.cargando ? _entrar : null,
          ocupado: sesionReal.cargando,
          hijos: <Widget>[
            ExcludeSemantics(
              child: Text(
                tr('Código'),
                style: t.textTheme.bodyMedium!.copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: entrarTintaSuave),
              ),
            ),
            const SizedBox(height: 6),
            Semantics(
              label: tr('Código'),
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  TextField(
                    key: const ValueKey<String>('campo del código'),
                    controller: _codigo,
                    autofocus: true,
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    autofillHints: const <String>[AutofillHints.oneTimeCode],
                    inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                    textAlign: TextAlign.center,
                    // Las cifras y los puntos los pinta [_CifrasDelCodigo]; el campo solo recibe lo que se teclea o se pega.
                    style: t.textTheme.bodyLarge!.copyWith(
                      fontSize: 28,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: const Color(0x00000000),
                    ),
                    cursorColor: const Color(0x00000000),
                    decoration: campoEntrar(context, null, error: error != null)
                        .copyWith(counterText: '', contentPadding: const EdgeInsets.fromLTRB(18, 16, 18, 16)),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (String _) {
                      if (_completo && !sesionReal.cargando) _entrar();
                    },
                    onChanged: (String _) {
                      sesionReal.olvidarError();
                      setState(() {});
                    },
                  ),
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: IgnorePointer(child: _CifrasDelCodigo(cifras: _codigo.text)),
                    ),
                  ),
                ],
              ),
            ),
            if (_codigo.text.length < 6)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 0)),
                  onPressed: sesionReal.cargando ? null : _pegar,
                  child: Text(tr('Pegar el código')),
                ),
              ),
            if (error != null) ErrorConIcono(error),
          ],
          despues: <Widget>[
            const SizedBox(height: 20),
            Text(tr('¿No te llegó? Mira en Spam.'), style: ayuda),
            if (_segundos > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(tr('Pedir otro código en {segundos} s', {'segundos': _segundos}), style: ayuda),
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 0)),
                  onPressed: sesionReal.cargando ? null : _otro,
                  child: Text(tr('Pedir otro código')),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Recorta [correo] por el medio para que [cabe] diga que sí: conserva el principio y el dominio completo
/// («ana.maria.de…@ejemplo.com»). Si ni así cabe (o no tiene «@»), lo devuelve entero y quien lo pinta lo corta al
/// final.
String recortarCorreo(String correo, bool Function(String) cabe) {
  if (cabe(correo)) return correo;
  final int arroba = correo.lastIndexOf('@');
  if (arroba <= 1) return correo;
  final String usuario = correo.substring(0, arroba);
  final String dominio = correo.substring(arroba);
  for (int n = usuario.length - 1; n >= 1; n--) {
    final String corto = '${usuario.substring(0, n)}…$dominio';
    if (cabe(corto)) return corto;
  }
  return correo;
}

/// El correo en negrita, SIEMPRE en una línea: si no cabe se recorta por el medio ([recortarCorreo]). El lector de
/// pantalla lee el correo completo.
class CorreoEnUnaLinea extends StatelessWidget {
  const CorreoEnUnaLinea(this.correo, {super.key});

  final String correo;

  @override
  Widget build(BuildContext context) {
    final TextStyle estilo = Theme.of(context)
        .textTheme
        .bodyMedium!
        .copyWith(fontSize: 16, height: 1.45, fontWeight: FontWeight.w600, color: entrarTinta);
    final TextScaler escala = MediaQuery.textScalerOf(context);
    final TextDirection dir = Directionality.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints caja) {
        bool cabe(String texto) {
          final TextPainter p = TextPainter(
            text: TextSpan(text: texto, style: estilo),
            textDirection: dir,
            textScaler: escala,
            maxLines: 1,
          )..layout();
          final bool si = p.width <= caja.maxWidth;
          p.dispose();
          return si;
        }

        final String visible = caja.maxWidth.isFinite ? recortarCorreo(correo, cabe) : correo;
        return Text(
          visible,
          key: const ValueKey<String>('correo del código'),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: estilo,
          semanticsLabel: correo,
        );
      },
    );
  }
}

/// Las 6 casillas del código (0.41.1, F60, maqueta 0381): la cifra escrita en tinta y un punto suave por cada una que
/// falta, centradas. La siguiente casilla lleva el punto en rojo.
class _CifrasDelCodigo extends StatelessWidget {
  const _CifrasDelCodigo({required this.cifras});

  final String cifras;

  @override
  Widget build(BuildContext context) {
    final TextStyle estilo = Theme.of(context).textTheme.bodyLarge!.copyWith(
          fontSize: 28,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: entrarTinta,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        );
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (int i = 0; i < 6; i++)
            SizedBox(
              width: 34,
              child: Center(
                child: i < cifras.length
                    ? Text(cifras[i], style: estilo)
                    : Container(
                        key: ValueKey<String>('punto $i'),
                        width: i == cifras.length ? 10 : 8,
                        height: i == cifras.length ? 10 : 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == cifras.length ? entrarContornoCampo : entrarContornoCampo.withValues(alpha: 0.7),
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
