import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:misan/datos.dart' show Moneda;
import 'package:misan/idioma.dart';
import 'package:misan/main.dart';
import 'package:misan/widgets/piezas_telefono.dart' show CabeceraPestana;
import 'package:misan/widgets/selector_idioma.dart';

import 'real_ayuda.dart';
import 'servidor_falso.dart';

/// 0.45.0: las pantallas principales en inglés y francés, con los catálogos reales y la letra real, sin desbordes.
/// Datos inventados.
Map<String, Object?> _cuota(String fecha, String fechaId, int n, String miembro, String nombre, int debe,
        {int enviado = 0, int confirmado = 0}) =>
    <String, Object?>{
      'san_id': 's-1',
      'fecha_id': fechaId,
      'n': n,
      'fecha': fecha,
      'miembro_id': miembro,
      'nombre': nombre,
      'debe': debe,
      'enviado': enviado,
      'confirmado': confirmado,
      'al_dia': confirmado >= debe,
      'bruto': 0,
      'cuota_propia': 0,
      'ganancia': 0,
      'neto': 0,
      'cubierto': 0,
      'debe_a_quien_cubrio': 0,
    };

/// Ana debe la cuota del 15 ene (ya pasó) en «San de la Oficina del Centro», le toca confirmar el pago que le mandó
/// Dora, y está en un segundo san que se está armando.
ServidorFalso servidorCompleto() {
  final ServidorFalso f = servidorConSesion();
  ponerSanDeEjemplo(f, nombre: 'San de la Oficina del Centro');
  f.tablas['sanes']!.add(filaSan(id: 's-2', nombre: 'San de los Primos', estado: 'formando', organizadoraId: 'p-1'));
  f.tablas['miembros']!.add(filaMiembro('m-9', 's-2', 'p-1', 'Ana Pérez', 1, rol: 'organizadora'));
  f.tablas['estado_cuotas'] = <Map<String, Object?>>[
    _cuota('2020-01-15', 'f-1', 1, 'm-2', 'Ana Pérez', 1000),
    _cuota('2030-02-15', 'f-2', 2, 'm-4', 'Dora Sosa', 0),
  ];
  f.respuestasRpc['mis_pagos_de_fecha'] = <Object?>[
    <String, Object?>{
      'para_miembro_id': 'm-1',
      'para_nombre': 'Berta Luna',
      'monto': 1000,
      'estado': 'pendiente',
      'via': 'directo',
      'cubierta_por': null,
    },
  ];
  f.tablas['pagos'] = <Map<String, Object?>>[
    <String, Object?>{
      'id': 'g-1',
      'fecha_id': 'f-2',
      'de_miembro_id': 'm-4',
      'para_miembro_id': 'm-2',
      'tipo': 'cuota',
      'monto': 500,
      'estado': 'enviado',
      'captura_path': 'p-4/g-1.jpg',
      'enviado': '2030-02-14T10:00:00Z',
    },
  ];
  return f;
}

/// Lo que Flutter reporta mientras se recorre una prueba, con la pantalla donde pasó.
class _Recorrido {
  _Recorrido(this.tester, this.idioma, this.catalogo)
      : traducidos = <String>{
          for (final MapEntry<String, String> e in catalogo.entries)
            if (e.value != e.key && !catalogo.containsKey(e.value)) e.value,
        } {
    _antes = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails d) {
      final List<String> lineas = d.toString().split('\n');
      final int w = lineas.indexWhere((String l) => l.contains('relevant error-causing widget'));
      fallos.add('$donde: ${d.exceptionAsString().split('\n').first}'
          '${w < 0 ? '' : ' ${lineas.skip(w + 1).take(2).join(' ').trim()}'}');
    };
  }

  final WidgetTester tester;
  final Idioma idioma;
  final Map<String, String> catalogo;

  /// Los textos del catálogo que no se escriben como ningún texto en español.
  final Set<String> traducidos;
  final List<String> fallos = <String>[];
  String donde = 'al abrir';
  late final void Function(FlutterErrorDetails)? _antes;

  /// Deja asentar la pantalla y baja por todo lo que tenga, para que las listas perezosas se construyan.
  Future<void> ver(String pantalla) async {
    donde = pantalla;
    await tester.pumpAndSettle();
    // Una pantalla vacía o en español no vale como «sin desbordes».
    if (idiomaEnUso.value != idioma) fallos.add('$donde: el idioma es ${idiomaEnUso.value.codigo}');
    if (!tester.widgetList<Text>(find.byType(Text)).any((Text t) => traducidos.contains(t.data ?? t.textSpan?.toPlainText()))) {
      fallos.add('$donde: no hay ningún texto traducido');
    }
    final List<ScrollableState> listas = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .where((ScrollableState s) => s.position.axis == Axis.vertical)
        .toList();
    for (final ScrollableState s in listas) {
      if (!s.mounted) continue;
      final ScrollPosition p = s.position;
      final double inicio = p.pixels;
      for (double y = 0; y < p.maxScrollExtent; y += p.viewportDimension * 0.7) {
        p.jumpTo(y);
        await tester.pump();
      }
      p.jumpTo(p.maxScrollExtent);
      await tester.pump();
      p.jumpTo(inicio);
      await tester.pump();
    }
  }

  /// La pantalla a la que el recorrido tenía que llegar: [texto] es suyo y está traducido.
  void llegar(String es, {Map<String, Object?>? valores, Finder? dentroDe}) {
    final String texto = tr(es, valores);
    if ((catalogo[es] ?? es) == es) fallos.add('$donde: «$es» no tiene traducción');
    Finder f = find.textContaining(texto, findRichText: true);
    if (dentroDe != null) f = find.descendant(of: dentroDe, matching: f);
    if (f.evaluate().isEmpty) {
      final String hay = tester.widgetList<RichText>(find.byType(RichText)).map((RichText t) => t.text.toPlainText()).join(' ¦ ');
      fallos.add('$donde: no aparece «$texto» en: $hay');
    }
  }

  Future<void> terminar() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
    FlutterError.onError = _antes;
    expect(fallos, isEmpty, reason: fallos.join('\n'));
  }
}

Future<void> _tocar(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) await tester.scrollUntilVisible(f, 150, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

/// «Nuevo san» de principio a fin, mirando cada paso.
Future<void> _nuevoSan(WidgetTester tester, _Recorrido r, {required bool porNumeros}) async {
  final String clase = porNumeros ? 'por números' : 'igual';
  Future<void> paso(String nombre) => r.ver('Nuevo san ($clase), $nombre');
  Future<void> tocar(String texto) => _tocar(tester, find.text(tr(texto)));
  Future<void> escribir(String etiqueta, String valor) async {
    await tester.enterText(find.widgetWithText(TextField, etiqueta), valor);
    await tester.pump();
  }

  Future<void> seguir() => tocar('Seguir');

  await paso('qué quieres hacer');
  r.llegar('¿Qué quieres hacer?');
  await tocar('Crear un san');
  await paso('nombre');
  await escribir(tr('Nombre del san'), 'San de la Oficina del Centro');
  await seguir();
  await paso('modalidad');
  await tocar(porNumeros ? 'No, cada quien lleva los números que quiera' : 'Sí, todos pagan y cobran igual');
  await paso('cuota');
  final Map<String, Object?> simbolo = <String, Object?>{'simbolo': Moneda.dop.simbolo};
  await escribir(porNumeros ? tr('Cada número paga ({simbolo})', simbolo) : tr('Cuota en {simbolo}', simbolo), '1000');
  await seguir();
  await paso('frecuencia');
  await tocar('Quincenal');
  await paso('frecuencia elegida');
  await seguir();
  await paso('primer pago');
  await seguir();
  if (porNumeros) {
    await paso('números');
    await seguir();
    await paso('fechas');
    await seguir();
    await paso('orden');
    r.llegar('¿Cómo se decide quién cobra primero?');
    await tocar('Que lo sortee la app');
    await seguir();
    await paso('máximo');
    // La pregunta es obligatoria; según el san, la primera opción es «Sin tope» o «Hasta N».
    if (find.text(tr('Sin tope')).evaluate().isNotEmpty) {
      await tocar('Sin tope');
    } else {
      final String hasta = tr('Hasta {contar}', <String, Object?>{'contar': ''}).trim();
      await _tocar(tester, find.textContaining(hasta));
    }
    await paso('quién reparte');
    await tocar('Yo los asigno');
  } else {
    await paso('personas');
    await seguir();
    await paso('orden');
    await tocar('Que lo sortee la app');
  }
  await paso('a quién se le paga');
  r.llegar('¿A quién se le paga la cuota?');
  await tocar('Directo a quien cobra');
  await paso('comisión');
  r.llegar('¿Cobras comisión por organizar?');
  await tocar('No');
  await paso('resumen');
  r.llegar('Así queda tu san');
}

void main() {
  final Map<Idioma, Map<String, String>> catalogos = <Idioma, Map<String, String>>{};

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final Idioma i in <Idioma>[Idioma.en, Idioma.fr]) {
      catalogos[i] =
          (jsonDecode(File('assets/idiomas/${i.codigo}.json').readAsStringSync()) as Map<String, dynamic>).cast<String, String>();
    }
    Future<void> cargar(String familia, List<String> archivos) async {
      final FontLoader l = FontLoader(familia);
      for (final String a in archivos) {
        l.addFont(Future<ByteData>.value(ByteData.sublistView(File('assets/fonts/$a').readAsBytesSync())));
      }
      await l.load();
    }

    await cargar('IBMPlexSans', <String>[
      'IBMPlexSans-Regular.ttf',
      'IBMPlexSans-Medium.ttf',
      'IBMPlexSans-SemiBold.ttf',
      'IBMPlexSans-Bold.ttf',
    ]);
    await cargar('Fraunces', <String>['Fraunces-Medium.ttf', 'Fraunces-SemiBold.ttf']);
  });

  tearDown(() => fijarIdiomaParaPruebas(Idioma.es));

  for (final Idioma idioma in <Idioma>[Idioma.en, Idioma.fr]) {
    for (final Size talla in <Size>[const Size(320, 568), const Size(390, 844)]) {
      final String en = '${idioma.codigo} ${talla.width.toInt()}×${talla.height.toInt()}';

      void prueba(String nombre, ServidorFalso Function() servidor, String ruta,
          Future<void> Function(WidgetTester tester, _Recorrido r) recorrer) {
        testWidgets('sin desbordes, $en: $nombre', (WidgetTester tester) async {
          fijarIdiomaParaPruebas(idioma, catalogo: catalogos[idioma]);
          prepararReal(servidor());
          tester.view.physicalSize = talla;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);
          final _Recorrido r = _Recorrido(tester, idioma, catalogos[idioma]!);
          try {
            await tester.pumpWidget(MisanApp(rutaInicial: ruta));
            await r.ver(nombre);
            await recorrer(tester, r);
          } catch (e) {
            r.fallos.add('${r.donde}: el recorrido no terminó: $e');
          }
          await r.terminar();
        });
      }

      prueba('entrada', ServidorFalso.new, '/', (WidgetTester tester, _Recorrido r) async {
        r.llegar('Entra con tu correo');
        await _tocar(tester, find.byType(PastillaIdioma));
        await r.ver('entrada, hoja de idioma');
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'ana@ejemplo.com');
        await tester.pump();
        await _tocar(tester, find.byType(FilledButton));
        await r.ver('entrada, código');
        r.llegar('Revisa tu correo');
      });

      prueba('Tus datos', () => servidorConSesion(nombre: '', apellido: ''), '/', (WidgetTester tester, _Recorrido r) async {
        r.llegar('Tus datos');
        r.llegar('Continuar');
      });

      /// Cada pestaña se reconoce por el título de su cabecera; Inicio, por el botón de la cuota que se debe.
      void enPestana(_Recorrido r, String titulo) => r.llegar(titulo, dentroDe: find.byType(CabeceraPestana));

      prueba('Inicio y pestañas', servidorCompleto, '/', (WidgetTester tester, _Recorrido r) async {
        r.llegar('Pagar mi cuota');
        for (int i = 1; i < 4; i++) {
          await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.byType(NavigationDestination)).at(i));
          await r.ver(<String>['Sanes', 'Pagos', 'Perfil'][i - 1]);
          enPestana(r, <String>['Sanes', 'Pagos', 'Perfil'][i - 1]);
        }
      });

      for (final (String ruta, String titulo) in <(String, String)>[('/sanes', 'Sanes'), ('/pagos', 'Pagos'), ('/perfil', 'Perfil')]) {
        prueba('entrando por $ruta', servidorCompleto, ruta, (WidgetTester tester, _Recorrido r) async => enPestana(r, titulo));
      }

      for (final bool porNumeros in <bool>[false, true]) {
        prueba('Nuevo san ${porNumeros ? 'por números' : 'igual'}', servidorConSesion, '/nuevo',
            (WidgetTester tester, _Recorrido r) => _nuevoSan(tester, r, porNumeros: porNumeros));
      }

      prueba('la invitación', () {
        final ServidorFalso f = servidorConSesion();
        f.respuestasRpc['ver_invitacion'] = <Object?>[
          <String, Object?>{
            'nombre': 'San de la Oficina del Centro',
            'modalidad': 'por_numeros',
            'frecuencia': 'quincenal',
            'cuota': 1000,
            'cupo': 20,
            'organizadora': 'Berta Luna',
            'lugares_libres': 6,
            'medios': true,
            'ganancia_pct': 5,
            'ganancia_por_numero': 100,
          },
        ];
        return f;
      }, '/u/ABCDEFGH', (WidgetTester tester, _Recorrido r) async {
        r.llegar('{organiza} te invita a su san', valores: <String, Object?>{'organiza': 'Berta Luna'});
      });

      prueba('el detalle de un san por números', () {
        final ServidorFalso f = servidorConSesion();
        ponerSanDeEjemplo(f, nombre: 'San de la Oficina del Centro');
        return f;
      }, '/san/s-1', (WidgetTester tester, _Recorrido r) async {
        // La pantalla abre corrida hasta la próxima fecha: se sube al principio, donde están sus datos.
        for (final ScrollableState s in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
          if (s.position.axis == Axis.vertical) s.position.jumpTo(0);
        }
        await tester.pumpAndSettle();
        r.llegar(' el número');
      });
    }
  }
}
