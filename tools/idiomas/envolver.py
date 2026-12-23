#!/usr/bin/env python3
"""Envuelve en `tr(…)` los textos para la gente de `lib/`. Se puede correr las veces que haga falta.

    python3 tools/idiomas/envolver.py                 # toda lib/
    python3 tools/idiomas/envolver.py --comprobar     # no escribe: dice qué cambiaría (sale con 1 si hay algo)
    python3 tools/idiomas/envolver.py lib/pantallas/nuevo.dart
"""
import argparse
import os
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import dart_textos as dt  # noqa: E402

INFORME = pathlib.Path(__file__).resolve().parent / 'informe.md'

# Métodos que no dicen nada de lo que se muestra: el nombre sale de lo que va antes (`${dia.toLowerCase()}` → `dia`).
_GENERICOS = {'toString', 'toLowerCase', 'toUpperCase', 'toStringAsFixed', 'round', 'floor', 'ceil', 'toInt', 'toDouble', 'trim', 'abs',
              'first', 'last', 'single', 'join', 'substring', 'padLeft', 'padRight', 'length', 'toList', 'replaceAll', 'replaceFirst',
              'split', 'map', 'sublist', 'take', 'name', 'value', 'value2', 'text'}
# Palabras que las pruebas de textos vigilan (no pueden salir en un texto de la app, ni como nombre de valor).
_SINONIMO = {'ganancia': 'comision', 'captura': 'comprobante'}
_RESERVADAS = {'if', 'in', 'is', 'as', 'new', 'this', 'super', 'null', 'true', 'false', 'const', 'await', 'switch', 'throw'}


def nombre_de(toks):
    """El nombre del valor según la expresión: `a.b(c)` → `b`; `f(x)` → `f`; si no es una cadena simple de nombres, None."""
    a = dt.Ambito(list(toks))
    nombres, i, n = [], 0, len(toks)
    while i < n:
        if not a.es_id(i) or a.tx(i) in _RESERVADAS - {'this'}:
            return None
        if a.tx(i) != 'this':
            nombres.append(a.tx(i))
        i += 1
        while i < n and a.tx(i) in ('(', '!', '['):
            i = a.pareja[i] + 1 if a.tx(i) in '([' else i + 1
        if i < n:
            if a.tx(i) not in ('.', '?.'):
                return None
            i += 1
            if i >= n:
                return None
    while len(nombres) > 1 and nombres[-1] in _GENERICOS:
        nombres.pop()
    if not nombres:
        return None
    x = nombres[-1].lstrip('_').replace('$', '')
    if not re.fullmatch(r'[A-Za-z]\w*', x):
        return None
    if x == 'escribe':
        return 'dinero'                          # `moneda.escribe(x)`: «RD$1,000»
    for malo, bueno in _SINONIMO.items():
        x = re.sub(malo, bueno, x)
        x = re.sub(malo.capitalize(), bueno.capitalize(), x)
    return x


def nombres_de_valores(g, src):
    """Un nombre por interpolación, en orden. La misma expresión repetida usa el mismo nombre."""
    usados, por_expr, sale, v = {}, {}, [], 0
    for p in g.partes:
        if not p.expr:
            continue
        expr = ' '.join(src[p.expr[0]:p.expr[1]].split())
        if expr in por_expr:
            sale.append(por_expr[expr])
            continue
        base = nombre_de(p.ambito.toks)
        if base is None:
            v += 1
            while f'v{v}' in usados:
                v += 1
            nombre = f'v{v}'
        else:
            nombre, k = base, 2
            while nombre in usados:
                nombre, k = f'{base}{k}', k + 1
        usados[nombre] = True
        por_expr[expr] = nombre
        sale.append(nombre)
    return sale


class Cambios:
    """Cambios sobre el texto de un archivo; uno puede llevar otros adentro."""

    def __init__(self, src):
        self.src, self.lista = src, []

    def poner(self, ini, fin, nuevo):
        self.lista.append((ini, fin, nuevo))

    def pintar(self, a, b, fuera=None):
        """El texto entre a y b con sus cambios (menos `fuera`)."""
        dentro = [c for c in self._orden if a <= c[0] and c[1] <= b and c is not fuera]
        sale, pos, i = [], a, 0
        while i < len(dentro):
            c = dentro[i]
            i += 1
            if c[0] < pos:
                continue                         # va dentro de otro: lo pinta ese
            sale.append(self.src[pos:c[0]])
            sale.append(c[2](c) if callable(c[2]) else c[2])
            pos = c[1]
        sale.append(self.src[pos:b])
        return ''.join(sale)

    def aplicar(self):
        # primero lo que empieza antes; a igual inicio, las inserciones y luego lo más ancho
        self._orden = sorted(self.lista, key=lambda c: (c[0], c[1] != c[0], -c[1]))
        return self.pintar(0, len(self.src))


def _envoltura(ar, cambios, g):
    src = ar.src
    con_valores = [p for p in g.partes if p.expr]
    nombres = nombres_de_valores(g, src)

    def pintar(yo):
        sale, pos, k = ['tr('], g.ini, 0
        pares, puestos = [], set()
        for p in con_valores:
            sale.append(src[pos:p.ini])
            sale.append('{%s}' % nombres[k])
            if nombres[k] not in puestos:
                puestos.add(nombres[k])
                pares.append(f"'{nombres[k]}': {cambios.pintar(p.expr[0], p.expr[1], yo).strip()}")
            pos, k = p.fin, k + 1
        sale.append(src[pos:g.fin])
        sale.append(', {%s})' % ', '.join(pares) if pares else ')')
        return ''.join(sale)
    cambios.poner(g.ini, g.fin, pintar)


def _elementos(amb, o):
    """Los elementos separados por comas entre `o` y su cierre: (ini, fin) en piezas."""
    c = amb.pareja[o]
    ini, k = o + 1, o + 1
    while k < c:
        t = amb.tx(k)
        if t == ',' and not amb._en_tipos(k, o):
            yield ini, k
            ini = k + 1
        k = amb.pareja[k] + 1 if t in ('(', '[', '{') and k in amb.pareja else k + 1
    if ini < c:
        yield ini, c


class Convertidor:
    def __init__(self, archivos):
        self.archivos = archivos
        self.publicos = set()       # nombres públicos que dejaron de ser constantes
        self.privados = {}          # ruta -> {nombre}
        self.avisos = []            # constantes que usan algo convertido y hay que arreglar a mano

    # -- qué queda sin poder ser constante

    def _locales(self, ar, g):
        d = g.declaracion
        return d is not None and d.nivel == 'local'

    def marcar(self):
        """Declaraciones que cambian (por traer texto, o por usar otra que cambió), hasta que no salga ninguna más."""
        for ar in self.archivos:
            ar.rotos = {}           # id(ámbito) -> piezas que ya no son constantes
            ar.decl = {}            # (id(ámbito), nombre_i) -> Declaracion
            ar.locales = []         # (nombre, ini, fin) alcance de las locales convertidas
            for g in ar.grupos:
                if g.decision == 'envolver' or g.decision == 'ya':
                    ar.rotos.setdefault(id(g.amb), (g.amb, set()))[1].add(g.i)
                    if g.declaracion is not None:
                        self._anotar(ar, g.declaracion)
        while self._propagar():
            pass

    def _anotar(self, ar, d):
        clave = (id(d.amb), d.nombre_i)
        if clave in ar.decl:
            return False
        ar.decl[clave] = d
        if d.nivel == 'local':
            o = d.amb.abre[d.nombre_i]
            fin = d.amb.toks[d.amb.pareja[o]].fin if o is not None else len(ar.src)
            ar.locales.append((d.nombre, d.amb.toks[d.nombre_i].ini, fin))
        elif d.nombre.startswith('_'):
            self.privados.setdefault(ar.ruta, set()).add(d.nombre)
        else:
            self.publicos.add((d.clase, d.nombre) if d.nivel == 'clase' else d.nombre)
        return True

    def _es_roto(self, ar, amb, k):
        t = amb.toks[k]
        if t.tipo != 'id' or amb.tx(k + 1) == ':' and amb.tx(k - 1) in ('(', ','):
            return False
        n = t.texto
        previo = amb.tx(k - 1)
        if previo in ('.', '?.'):
            return (amb.tx(k - 2), n) in self.publicos or n in self.privados.get(ar.ruta, ())
        if n in self.privados.get(ar.ruta, ()):
            return True
        if n in self.publicos:
            return True
        if any(n == x[1] for x in self.publicos if isinstance(x, tuple)):
            for d in ar.decl.values():
                if d.nombre == n and d.nivel == 'clase':
                    return True
        return any(n == x and a < t.ini < b for x, a, b in ar.locales)

    def _propagar(self):
        cambio = False
        for ar in self.archivos:
            for amb in ar.ambitos:
                for k, t in enumerate(amb.toks):
                    if t.tipo != 'id' or not self._es_roto(ar, amb, k):
                        continue
                    _, rotos = ar.rotos.setdefault(id(amb), (amb, set()))
                    if k in rotos:
                        continue
                    if any(d.nombre_i == k and d.amb is amb for d in ar.decl.values()):
                        continue
                    rotos.add(k)
                    cambio = True
                    g = dt.Grupo(amb, k, k + 1)
                    c = dt.analizar(ar, g)
                    d = c.declaracion
                    if d is not None and d.nombre_i != k:
                        if d.nivel == 'local' or d.con_tipo and dt.TIPO_SIMPLE.fullmatch(d.tipo(ar.src)):
                            self._anotar(ar, d)
                        elif d.const:
                            self.avisos.append(f'{ar.ruta}:{ar.linea(t.ini)}: «{d.nombre}» usa «{t.texto}», que ya no es constante')
                    ar.usos = getattr(ar, 'usos', [])
                    ar.usos.append((amb, k, c))
        return cambio

    # -- los cambios de un archivo

    def convertir(self, ar):
        src = ar.src
        cambios = Cambios(src)
        envueltos = [g for g in ar.grupos if g.decision == 'envolver']
        for g in envueltos:
            _envoltura(ar, cambios, g)
        quitar = {}
        for g in envueltos + [g for g in ar.grupos if g.decision == 'ya']:
            for amb, k in dt.analizar(ar, g).const if g.decision == 'ya' else g.contexto.const:
                quitar[(id(amb), k)] = (amb, k)
        for amb, k, c in getattr(ar, 'usos', []):
            for a2, k2 in c.const:
                quitar[(id(a2), k2)] = (a2, k2)
        for amb, k in quitar.values():
            cambios.poner(amb.toks[k].ini, amb.toks[k + 1].ini, '')
            o = k + 1
            while amb.tx(o) not in ('(', '[', '{'):
                o += 1
            self._repartir(ar, cambios, amb, o)
        for d in ar.decl.values():
            self._declaracion(ar, cambios, d)
        usa = envueltos or any(a.tx(k) in dt.ENVOLTURAS and a.tx(k + 1) == '(' for a in ar.ambitos for k in range(len(a.toks)))
        if usa and not re.search(r"^import '[^']*\bidioma\.dart'", src, re.M):
            self._importar(ar, cambios)
        return cambios.aplicar() if cambios.lista else src

    def _rotos_en(self, ar, amb, a, b):
        """Si entre las piezas a y b (con sus interpolaciones) hay algo que ya no es constante."""
        rotos = ar.rotos.get(id(amb), (amb, ()))[1]
        if any(a <= k < b for k in rotos):
            return True
        for k in range(a, b):
            t = amb.toks[k]
            if t.tipo == 'cadena':
                for p in t.partes:
                    if p.expr and self._rotos_en(ar, p.ambito, 0, len(p.ambito.toks)):
                        return True
        return False

    def _repartir(self, ar, cambios, amb, o):
        """Se quitó el `const` de lo que abre en `o`: se le pone a cada parte de adentro que siga siendo constante."""
        for a, b in _elementos(amb, o):
            if amb.es_id(a) and amb.tx(a + 1) == ':' and amb.tx(o) == '(':
                a += 2
            elif amb.tx(o) == '{':
                dp = dt._hay(amb, a, b, (':',))
                if dp is not None:
                    self._repartir_valor(ar, cambios, amb, a, dp)
                    a = dp + 1
            self._repartir_valor(ar, cambios, amb, a, b)

    def _repartir_valor(self, ar, cambios, amb, a, b):
        if a >= b or amb.tx(a) == 'const':
            return
        if not self._rotos_en(ar, amb, a, b):
            if self._es_constructor(amb, a, b):
                cambios.poner(amb.toks[a].ini, amb.toks[a].ini, 'const ')
            return
        k = a
        while k < b:
            if amb.tx(k) in ('(', '[', '{') and k in amb.pareja:
                self._repartir(ar, cambios, amb, k)
                k = amb.pareja[k]
            k += 1

    @staticmethod
    def _es_constructor(amb, a, b):
        """`Nombre(…)`, `Nombre.otro(…)`, `<T>[…]`, `[…]`, `{…}` enteros entre a y b."""
        k = a
        if amb.es_id(k):
            if not re.match(r'_?[A-Z]', amb.tx(k)):
                return False
            k += 1
            while amb.tx(k) == '.' and amb.es_id(k + 1):
                k += 2
            quiere = ('(',)
        else:
            quiere = ('[', '{')
        if amb.tx(k) == '<':
            hondo = 0
            while k < b:
                hondo += {'<': 1, '>': -1}.get(amb.tx(k), 0)
                k += 1
                if hondo == 0:
                    break
        return amb.tx(k) in quiere and k in amb.pareja and amb.pareja[k] == b - 1

    def _declaracion(self, ar, cambios, d):
        amb = d.amb
        m, n = amb.toks[d.mod], amb.toks[d.nombre_i]
        if d.nivel == 'local':
            cambios.poner(m.ini, m.fin, 'final')
        else:
            cambios.poner(m.ini, amb.toks[d.mod + 1].ini, '')
            cambios.poner(n.ini, n.ini, 'get ')
            i = amb.toks[d.igual]
            cambios.poner(i.ini, i.fin, '=>')
        if d.const:
            self._valor_const(ar, cambios, d)

    def _valor_const(self, ar, cambios, d):
        amb = d.amb
        a = d.igual + 1
        if amb.tx(a) == 'const':
            return      # ya lo quitó el paso de los `const` de adentro
        self._repartir_valor(ar, cambios, amb, a, d.fin)

    def _importar(self, ar, cambios):
        ruta = pathlib.PurePosixPath(ar.ruta)
        base = ruta.parent.as_posix()
        rel = os.path.relpath('lib/idioma.dart', base) if ar.ruta.startswith('lib/') else 'idioma.dart'
        linea = f"import '{rel}';"
        raiz = ar.raiz
        ultimo, k, relativo = None, 0, []
        while k < len(raiz.toks) and raiz.tx(k) in ('import', 'export', 'library', 'part'):
            fin = dt.fin_de_sentencia(raiz, k)
            if raiz.tx(k) == 'import':
                ultimo = fin
                u = ar.src[raiz.toks[k + 1].ini + 1:raiz.toks[k + 1].fin - 1]
                if not re.match(r'(dart|package):', u):
                    relativo.append((u, raiz.toks[k].ini, raiz.toks[fin].fin))
            k = fin + 1
        if relativo:
            for u, ini, fin in relativo:
                if u > rel:
                    cambios.poner(ini, ini, linea + '\n')
                    return
            cambios.poner(relativo[-1][2], relativo[-1][2], '\n' + linea)
        elif ultimo is not None:
            f = raiz.toks[ultimo].fin
            cambios.poner(f, f, '\n\n' + linea)
        elif k and raiz.tx(0) == 'library':      # `library` va siempre primero
            f = raiz.toks[dt.fin_de_sentencia(raiz, 0)].fin
            cambios.poner(f, f, '\n\n' + linea)
        elif k:
            cambios.poner(raiz.toks[0].ini, raiz.toks[0].ini, linea + '\n')
        else:
            cambios.poner(0, 0, linea + '\n\n')


def procesar(archivos):
    """Devuelve {ruta: texto nuevo} de los archivos que cambian."""
    c = Convertidor(archivos)
    c.marcar()
    sale = {}
    for ar in archivos:
        nuevo = c.convertir(ar)
        if nuevo != ar.src:
            sale[ar.ruta] = nuevo
    for a in dict.fromkeys(c.avisos):
        print('AVISO:', a)
    return sale


def convertir_texto(src, ruta='lib/prueba.dart'):
    """Para las pruebas: convierte un solo texto."""
    ar = dt.clasificar(dt.Archivo(src, ruta))
    return procesar([ar]).get(ruta, src)


def _dentro_de_error(ar, g):
    """`ErrorDeServidor(tr('…'))`: se traduciría al crearlo y el código que lee el original no lo reconocería."""
    o = g.amb.abre[g.i]
    return dt.analizar(ar, dt.Grupo(g.amb, o - 1, o)).al_mostrar


def informe(archivos):
    """Lo que parece texto y no se envolvió, por archivo."""
    grupos, total = {}, {}
    for ar in archivos:
        for g in ar.grupos:
            if g.decision not in ('fijo', 'duda'):
                continue
            motivo = g.motivo
            grupos.setdefault(ar.ruta, []).append((ar.linea(g.ini), ' '.join(ar.src[g.ini:g.fin].split()), motivo))
            corto = re.sub(r'^«[^»]*» ', '', motivo)
            corto = re.sub(r'^es .*: como', 'constante de otro tipo: como', corto)
            total[corto] = total.get(corto, 0) + 1
    sale = ['# Textos que `envolver.py` no envolvió', '',
            'Lo escribe `python3 tools/idiomas/envolver.py`. Cada línea parece texto para la gente y se quedó como estaba: si lo es, va a',
            'mano; si es un dato, se marca con `// idiomas: no`; si se traduce al mostrar, con `// idiomas: clave`.', '']
    for m, n in sorted(total.items(), key=lambda x: -x[1]):
        sale.append(f'- {n} · {m}')
    for ruta, filas in sorted(grupos.items()):
        sale += ['', f'## {ruta}', '']
        sale += [f'- {n}: `{t[:110]}` — {m}' for n, t, m in filas]
    if not grupos:
        sale.append('No quedó ninguno.')
    return '\n'.join(sale) + '\n'


def main(args=None):
    ap = argparse.ArgumentParser(description='Envuelve en tr(…) los textos para la gente.')
    ap.add_argument('--comprobar', action='store_true', help='no escribe; lista lo que cambiaría')
    ap.add_argument('rutas', nargs='*')
    op = ap.parse_args(args)
    archivos = [dt.leer(p) for p in dt.archivos_de_lib(rutas=op.rutas)]
    for ar in archivos:
        if ar.bloque_abierto:
            print(f'AVISO: {ar.ruta} abre un bloque «// idiomas:» y no lo cierra con «// idiomas: dentro»')
    for ar in archivos:
        for g in ar.grupos:
            if g.decision == 'ya' and _dentro_de_error(ar, g):
                print(f"AVISO: {ar.ruta}:{ar.linea(g.ini)}: ErrorDeServidor ya traduce al mostrar: quítale el tr(…)")
    nuevos = procesar(archivos)
    n = sum(1 for ar in archivos for g in ar.grupos if g.decision == 'envolver')
    if op.comprobar:
        for ar in archivos:
            for g in ar.grupos:
                if g.decision == 'envolver':
                    print(f"{ar.ruta}:{ar.linea(g.ini)}: {' '.join(ar.src[g.ini:g.fin].split())[:120]}")
        print(f'ENVOLVER: {n} textos por envolver en {len(nuevos)} archivos')
        return 1 if nuevos else 0
    por_ruta = {ar.ruta: ar for ar in archivos}
    for ruta, texto in nuevos.items():
        p = dt.RAIZ / ruta if (dt.RAIZ / ruta).exists() else pathlib.Path(ruta)
        with open(p, 'w', encoding='utf-8', newline='') as f:
            f.write(texto)
        por_ruta[ruta] = None
    if not op.rutas:
        INFORME.write_text(informe([dt.leer(p) for p in dt.archivos_de_lib()]), encoding='utf-8')
    print(f'ENVOLVER: {n} textos envueltos en {len(nuevos)} archivos')
    return 0


if __name__ == '__main__':
    sys.exit(main())
