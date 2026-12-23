"""Lector, clasificador y envolvedor. Se corre con: python3 -m unittest discover -s tools/idiomas/pruebas"""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import claves  # noqa: E402
import dart_textos as dt  # noqa: E402
import envolver  # noqa: E402

IMP = "import '../idioma.dart';\n\n"


def grupos(src):
    return dt.clasificar(dt.Archivo(src, 'lib/x/prueba.dart')).grupos


def cuerpo(codigo):
    """Mete el código en una función y devuelve lo mismo ya convertido."""
    src = 'void f() {\n' + codigo + '\n}\n'
    r = envolver.convertir_texto(src, 'lib/x/prueba.dart')
    otra = envolver.convertir_texto(r, 'lib/x/prueba.dart')
    assert otra == r, f'la segunda pasada cambió algo:\n{otra}'
    r = r.removeprefix("import '../idioma.dart';\n\n")
    return r[len('void f() {\n'):-len('\n}\n')]


def archivo(src):
    r = envolver.convertir_texto(src, 'lib/x/prueba.dart')
    assert envolver.convertir_texto(r, 'lib/x/prueba.dart') == r, 'la segunda pasada cambió algo'
    return r


class Lector(unittest.TestCase):
    def test_comillas_escapes_y_crudas(self):
        g = grupos(r"""var a = ['It\'s', "di 'hola'", r'\d$x', 'RD\$5'];""")
        self.assertEqual([len([p for p in x.partes if p.expr]) for x in g], [0, 0, 0, 0])
        self.assertTrue(g[2].cruda)
        self.assertEqual(dt.valor(g[3], r"""var a = ['It\'s', "di 'hola'", r'\d$x', 'RD\$5'];"""), 'RD$5')

    def test_triples(self):
        src = "var a = '''\nUna 'cosa' y ''otra''\nmás $x''' ;"
        g = grupos(src)
        self.assertEqual(len(g), 1)
        self.assertEqual(dt.valor(g[0], src, ['x']), "Una 'cosa' y ''otra''\nmás {x}")

    def test_comentarios_con_comillas(self):
        src = "// it's 'esto'\n/* don't /* 'anidado' */ sigue' */\nvar a = 'Sí'; // 'no'\n/// l'autre\n"
        self.assertEqual([src[g.ini:g.fin] for g in grupos(src)], ["'Sí'"])

    def test_interpolacion_anidada_con_llaves_y_cadenas(self):
        src = "var a = 'Hola ${m.map((x) { return '${x['k']} de \"${y}\"'; }).join(', ')} fin';"
        g = grupos(src)
        self.assertEqual(src[g[0].ini:g[0].fin], src[8:-1])
        self.assertIn("'k'", [src[x.ini:x.fin] for x in g])

    def test_pegadas_son_un_solo_texto(self):
        src = "var a = 'Hola, '\n    // comentario\n    'gente $n';"
        g = grupos(src)
        self.assertEqual(len(g), 1)
        self.assertEqual(dt.valor(g[0], src, ['n']), 'Hola, gente {n}')

    def test_cadena_sin_cerrar_se_dice(self):
        with self.assertRaises(dt.ErrorDeLectura):
            dt.Archivo("var a = 'hola;\n")


class Envolver(unittest.TestCase):
    def test_sin_valores(self):
        self.assertEqual(cuerpo("  avisar(c, 'Guardar');"), "  avisar(c, tr('Guardar'));")

    def test_con_valores(self):
        self.assertEqual(cuerpo("  x('Hola $nombre, debes ${dinero(x)}.');"),
                         "  x(tr('Hola {nombre}, debes {dinero}.', {'nombre': nombre, 'dinero': dinero(x)}));")

    def test_nombres(self):
        self.assertEqual(
            cuerpo("  x('Uno ${a.b} dos ${a.c(d)} tres ${n + 1} cuatro ${dinero(x)} cinco ${dinero(y)} seis ${p!.q?.r}');"),
            "  x(tr('Uno {b} dos {c} tres {v1} cuatro {dinero} cinco {dinero2} seis {r}', "
            "{'b': a.b, 'c': a.c(d), 'v1': n + 1, 'dinero': dinero(x), 'dinero2': dinero(y), 'r': p!.q?.r}));")

    def test_la_misma_expresion_usa_el_mismo_nombre(self):
        self.assertEqual(cuerpo("  x('De $n a $n');"), "  x(tr('De {n} a {n}', {'n': n}));")

    def test_cadenas_dentro_de_la_interpolacion(self):
        self.assertEqual(cuerpo("  x('Pagas $n ${n == 1 ? 'vez' : 'veces'}');"),
                         "  x(tr('Pagas {n} {v1}', {'n': n, 'v1': n == 1 ? tr('vez') : tr('veces')}));")

    def test_interpolacion_dentro_de_interpolacion(self):
        self.assertEqual(cuerpo("  x('Hola${n == '' ? '' : ' a ti, $n'}.');"),
                         "  x(tr('Hola{v1}.', {'v1': n == '' ? '' : tr(' a ti, {n}', {'n': n})}));")

    def test_pegadas(self):
        self.assertEqual(cuerpo("  x('Hola $a. '\n      'Chao $b.');"),
                         "  x(tr('Hola {a}. '\n      'Chao {b}.', {'a': a, 'b': b}));")

    def test_escapes_byte_por_byte(self):
        self.assertEqual(cuerpo(r"  x('Son RD\$5, it\'s $n');"), r"  x(tr('Son RD\$5, it\'s {n}', {'n': n}));")

    def test_llaves_propias_van_al_informe(self):
        src = "void f() { x('Usa {esto} así'); }"
        self.assertEqual(archivo(src), src)
        self.assertEqual(grupos(src)[0].decision, 'duda')

    def test_palabras_que_vigilan_las_pruebas_de_textos(self):
        self.assertIn('{comision}', cuerpo("  x('Van $ganancia pesos');"))

    def test_importacion_relativa_y_en_orden(self):
        r = archivo("import 'package:flutter/material.dart';\n\nimport '../datos.dart';\nimport '../tema.dart';\n\nfinal x = () => Text('Hola');\n")
        self.assertIn("import '../datos.dart';\nimport '../idioma.dart';\nimport '../tema.dart';\n", r)

    def test_importacion_despues_de_library_y_con_solo_una_variable(self):
        r = archivo("/// Países.\nlibrary;\n\nclass A {\n  A(this._t);\n  final String _t;\n  String get t => tr(_t);\n}\n")
        self.assertTrue(r.startswith("/// Países.\nlibrary;\n\nimport '../idioma.dart';\n\nclass A"), r)

    def test_una_sola_importacion(self):
        r = archivo("import '../idioma.dart';\nvoid f() { avisar('Hola'); }\n")
        self.assertEqual(r.count('idioma.dart'), 1)


class Constantes(unittest.TestCase):
    def test_const_directo(self):
        self.assertEqual(cuerpo("  x(const Text('Hola'));"), "  x(Text(tr('Hola')));")

    def test_const_anidado_se_reparte(self):
        self.assertEqual(
            cuerpo("  x(const Padding(padding: EdgeInsets.all(8), child: Column(children: <Widget>[Icon(Icons.add), Text('Hola'), SizedBox(height: 8)])));"),
            "  x(Padding(padding: const EdgeInsets.all(8), child: Column(children: <Widget>[const Icon(Icons.add), Text(tr('Hola')), const SizedBox(height: 8)])));")

    def test_solo_el_const_que_lo_encierra(self):
        self.assertEqual(cuerpo("  x(<Widget>[const SizedBox(), const Text('Hola'), const Divider()]);"),
                         "  x(<Widget>[const SizedBox(), Text(tr('Hola')), const Divider()]);")

    def test_listas_const(self):
        self.assertEqual(cuerpo("  x(const <Widget>[Text('Hola')]);\n  x(const ['Buenos días']);"),
                         "  x(<Widget>[Text(tr('Hola'))]);\n  x([tr('Buenos días')]);")

    def test_el_const_no_pasa_de_una_funcion(self):
        self.assertEqual(cuerpo("  x(() => const Text('Hola'));"), "  x(() => Text(tr('Hola')));")

    def test_local(self):
        self.assertEqual(cuerpo("  const String a = 'Hola';\n  y(const Text(a));"),
                         "  final String a = tr('Hola');\n  y(Text(a));")

    def test_captador_superior_y_static(self):
        r = archivo("const String saludo = 'Hola';\nclass A {\n  static const List<String> _x = <String>['Uno solo', 'Dos más'];\n"
                    "  Widget w() => const Text(saludo);\n}\n")
        self.assertIn("String get saludo => tr('Hola');", r)
        self.assertIn("static List<String> get _x => <String>[tr('Uno solo'), tr('Dos más')];", r)
        self.assertIn('Widget w() => Text(saludo);', r)

    def test_final_static_tambien(self):
        self.assertIn("static String get a => tr('Hola');", archivo("class A {\n  static final String a = 'Hola';\n}\n"))

    def test_constante_que_usa_otra(self):
        r = archivo("const String a = 'Hola';\nconst String b = a;\n")
        self.assertIn('String get b => a;', r)

    def test_sin_tipo_o_de_otra_clase_no(self):
        for src in ("const x = 'Hola';\n", "const Cosa x = Cosa('Hola');\n", "final Estado e = Estado('Hola');\n"):
            self.assertEqual(archivo(src), src)
            self.assertEqual(grupos(src)[0].decision, 'fijo')

    def test_lo_que_exige_constante_va_al_informe(self):
        for src in ("enum E { a('Hola'), b('Adiós'); const E(this.t); final String t; }\n",
                    "void f({String a = 'Hola'}) {}\n", "void f([String a = 'Hola']) {}\n",
                    "class A { const A({this.t = 'Hola'}); final String t; }\n",
                    "class A { const A() : t = 'Hola'; final String t; }\n",
                    "class A { const A(); final String t = 'Hola'; }\n"):
            self.assertEqual(archivo(src), src)
            self.assertEqual(grupos(src)[0].decision, 'fijo', src)

    def test_mayor_o_igual_no_es_un_valor_por_defecto(self):
        self.assertIn("tr('Hola')", cuerpo("  x(a: n >= 2 ? const Text('Hola') : null);"))


class NoEnvolver(unittest.TestCase):
    def igual(self, *codigos):
        for c in codigos:
            self.assertEqual(cuerpo('  ' + c), '  ' + c)

    def test_directivas_y_anotaciones(self):
        src = "import 'Hola mundo.dart';\nexport 'Otra cosa.dart';\npart 'Una parte.dart';\n\n@Deprecated('Usa otra cosa')\nvoid f() {}\n"
        self.assertEqual(archivo(src), src)

    def test_llaves_regexp_y_crudas(self):
        self.igual("x(key: const ValueKey<String>('Una llave'));", "x(key: Key('Otra llave $n'));", "x(RegExp('Hola mundo'));",
                   "x(r'Hola mundo');")

    def test_mapas_e_indices(self):
        self.igual("x({'Mi clave': 1});", "x(m['Mi clave']);", "x(m!['Mi clave']);")

    def test_valor_de_mapa_y_ternario_dentro_de_mapa(self):
        self.assertEqual(cuerpo("  x({'k': a ? 'Hola' : 'Chao'});"), "  x({'k': a ? tr('Hola') : tr('Chao')});")

    def test_comparaciones(self):
        self.igual("if (a == 'Hola mundo') {}", "if ('Hola mundo' != a) {}", "a.contains('Hola mundo');", "a.startsWith('Hola mundo');",
                   "a.endsWith('Hola mundo');", "a.split('Hola mundo');", "a.replaceAll('Hola mundo', 'Otra cosa');",
                   "a.indexOf('Hola mundo');", "r.hasMatch('Hola mundo');", "<String>['Hola mundo'].contains(a);")

    def test_case_y_switch(self):
        self.igual("switch (a) { case 'Hola mundo': break; }")
        self.assertEqual(cuerpo("  x(switch (a) { 'Hola' => 'Buenas tardes', _ => 'Otra cosa' });"),
                         "  x(switch (a) { 'Hola' => tr('Buenas tardes'), _ => tr('Otra cosa') });")

    def test_servidor(self):
        self.igual("c.from('Mi tabla');", "c.rpc('Mi función', d);", "c.select('id, nombre, monto');", "c.eq('Mi columna', 1);",
                   "leer('Mi tabla', columnas: 'Una cosa');")

    def test_errores_de_programacion(self):
        self.igual("assert(a, 'No puede ser');", "print('Hola mundo');", "debugPrint('Hola mundo');", "log('Hola mundo');",
                   "throw StateError('No puede ser');", "throw ArgumentError('No puede ser');", "throw UnsupportedError('No puede ser');",
                   "throw FlutterError('No puede ser');", "throw AssertionError('No puede ser');")

    def test_error_de_servidor_traduce_al_mostrar(self):
        self.igual("throw ErrorDeServidor('Tu sesión venció.');", "throw ErrorDeServidor(a ? 'Una cosa' : 'Otra cosa', sinRed: true);",
                   "throw ErrorDeServidor('${m['mensaje'] ?? 'No se pudo sortear.'}');", "throw ErrorDeServidor('Faltan $n de ${x.y} números');")
        self.assertIn("avisar(tr('Otra cosa'))", cuerpo("  avisar('Otra cosa');"))
        ar = dt.clasificar(dt.Archivo("void f() { throw ErrorDeServidor(tr('Hola mundo')); }", 'lib/x.dart'))
        self.assertTrue(envolver._dentro_de_error(ar, next(g for g in ar.grupos if g.decision == 'ya')))

    def test_trx(self):
        self.igual("x(trx('día', 'mar'));", "x(trx('día', d));")

    def test_to_string(self):
        src = "class A {\n  @override\n  String toString() => 'Una cosa: $a';\n}\n"
        self.assertEqual(archivo(src), src)

    def test_rutas_ids_direcciones_codigos(self):
        self.igual("x('/registro/seguridad');", "x('/san/${s.id}');", "x('moneda-DOP');", "x('pago-$id');", "x('https://ejemplo.do/a');",
                   "x('ana@ejemplo.do');", "x('DOP');", "x(r'RD$');", "x('a_medida');", "x('$a · $b');", "x('sorteoApp');", "x('');")

    def test_no_se_traducen(self):
        self.igual("x('MiSan');", "x('MiSan Plus');", "x('¡Chin a chin, todos llegan!');")

    def test_palabra_suelta_en_minusculas_va_al_informe(self):
        src = "void f() { poner('confirmado'); }"
        self.assertEqual(archivo(src), src)
        self.assertEqual(grupos(src)[0].decision, 'duda')
        self.assertEqual(cuerpo("  Text('confirmado');"), "  Text(tr('confirmado'));")

    def test_lo_envuelto_no_se_toca(self):
        self.igual("x(tr('Hola'));", "x(tn(n, '1 vez', '{n} veces'));", "x(trServidor('Hola mundo'));", "x(tr('Hola {a}', {'a': b}));")

    def test_marcas(self):
        self.igual("x('Hola mundo'); // idiomas: no")
        src = "void f() {\n  // idiomas: fuera\n  x('Hola mundo');\n  // idiomas: dentro\n  x('Chao mundo');\n}\n"
        r = archivo(src)
        self.assertIn("x('Hola mundo')", r)
        self.assertIn("x(tr('Chao mundo'))", r)


class Claves(unittest.TestCase):
    def reunir(self, src):
        return {d['clave']: d for d in claves.reunir([dt.clasificar(dt.Archivo(src, 'lib/x.dart'))], {'Falta {0}': ['f']})}

    def test_claves(self):
        r = self.reunir("var a = [tr('It\\'s RD\\$5 '\n 'y {n}', {'n': 1}), tn(n, '1 vez', '{n} veces'), tr('{a} · {b}'), 'suelto'];\n"
                        "const m = ['ene', 'feb']; // idiomas: clave\n")
        self.assertEqual(set(r), {"It's RD$5 y {n}", '1 vez', '{n} veces', '{a} · {b}', 'ene', 'feb', 'Falta {0}'})
        self.assertTrue(r['{a} · {b}']['neutra'])
        self.assertNotIn('neutra', r['ene'])
        self.assertEqual(r['Falta {0}']['origen'], 'servidor')

    def test_error_de_servidor_es_clave_por_plantilla(self):
        r = self.reunir("var a = [ErrorDeServidor('Faltan $n de ${x.y} números'), ErrorDeServidor('${m['k'] ?? 'No se pudo.'}')];\n")
        self.assertEqual(set(r), {'Faltan {0} de {1} números', 'No se pudo.', 'Falta {0}'})
        self.assertEqual(r['No se pudo.']['origen'], 'app')

    def test_contexto(self):
        r = self.reunir("const d = ['lun', 'mar']; // idiomas: clave (día)\nconst m = ['mar']; // idiomas: clave\n"
                        "// idiomas: claves (inicial)\nconst i = ['Lu'];\n// idiomas: dentro\nvar a = trx('verbo', 'cobra');\n")
        self.assertEqual(set(r), {'día|lun', 'día|mar', 'mar', 'inicial|Lu', 'verbo|cobra', 'Falta {0}'})
        self.assertTrue(claves.con_contexto('día|mar'))
        self.assertFalse(claves.con_contexto('mar'))

    def test_tabla(self):
        r = self.reunir('const String d = """\nDO|República Dominicana|1\nES|España|34\n"""; // idiomas: columna 2\n')
        self.assertEqual(set(r), {'República Dominicana', 'España', 'Falta {0}'})


if __name__ == '__main__':
    unittest.main()
