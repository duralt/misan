#!/usr/bin/env python3
"""Lector de literales de Dart y clasificador «¿es texto para la gente?». Solo biblioteca estándar.

No es un compilador: parte el código en piezas (`tokenizar`), empareja paréntesis y, para cada texto, mira hacia afuera
en qué está metido (una llamada, una lista, una constante, un `enum`…). Con eso alcanza para decidir si se envuelve.
"""
import bisect
import pathlib
import re

RAIZ = pathlib.Path(__file__).resolve().parents[2]
ENVOLTURAS = {'tr': (0,), 'tn': (1, 2), 'trServidor': (0,), 'trx': (1,)}
# Traducen al mostrar (`trServidor`): el texto se queda en español en el código, pero es una clave.
TRADUCEN_AL_MOSTRAR = {'ErrorDeServidor'}

# ---------------------------------------------------------------- lector


class ErrorDeLectura(Exception):
    pass


class Parte:
    """Un pedazo de una cadena: texto fijo (`expr` nulo) o una interpolación, con su expresión ya partida en piezas."""
    __slots__ = ('ini', 'fin', 'expr', 'ambito')

    def __init__(self, ini, fin, expr=None):
        self.ini, self.fin, self.expr, self.ambito = ini, fin, expr, None


class Token:
    __slots__ = ('tipo', 'ini', 'fin', 'texto', 'partes', 'cruda', 'triple', 'comilla')

    def __init__(self, tipo, ini, fin, texto):
        self.tipo, self.ini, self.fin, self.texto = tipo, ini, fin, texto
        self.partes = None
        self.cruda = self.triple = False
        self.comilla = ''

    def __repr__(self):
        return f'{self.tipo}:{self.texto}'


_ID = re.compile(r'[A-Za-z_$][A-Za-z0-9_$]*')
_ID_INTERP = re.compile(r'[A-Za-z_][A-Za-z0-9_]*')
_NUM = re.compile(r'0[xX][0-9a-fA-F_]+|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE][+-]?\d+)?')
# `>` siempre va suelto: así `List<List<int>>` se empareja sin adivinar.
_OP = re.compile(r'>=|\.\.\.\?|\.\.\.|\?\.\.|\.\.|\?\?=|\?\?|\?\.|=>|==|!=|<=|&&|\|\||\+\+|--|[+\-*/%&|^~]=|~/=?|<<=?|.', re.S)


def _saltar_comentario(s, i, fin):
    """Si en `i` empieza un comentario devuelve dónde termina; si no, `i`."""
    if s.startswith('//', i):
        j = s.find('\n', i, fin)
        return fin if j < 0 else j
    if s.startswith('/*', i):
        hondo, j = 1, i + 2
        while j < fin and hondo:
            if s.startswith('/*', j):
                hondo, j = hondo + 1, j + 2
            elif s.startswith('*/', j):
                hondo, j = hondo - 1, j + 2
            else:
                j += 1
        if hondo:
            raise ErrorDeLectura(f'comentario sin cerrar en {i}')
        return j
    return i


def _leer_cadena(s, i, fin, comentarios):
    cruda = s[i] == 'r'
    k = i + 1 if cruda else i
    q = s[k]
    triple = s.startswith(q * 3, k)
    cierre = q * 3 if triple else q
    k += len(cierre)
    t = Token('cadena', i, 0, '')
    t.cruda, t.triple, t.comilla = cruda, triple, q
    partes, desde = [], k
    while True:
        if k >= fin:
            raise ErrorDeLectura(f'cadena sin cerrar en {i}')
        if s.startswith(cierre, k):
            break
        c = s[k]
        if c == '\n' and not triple:
            raise ErrorDeLectura(f'cadena sin cerrar en {i}')
        if cruda:
            k += 1
        elif c == '\\':
            k += 2
        elif c == '$':
            if s.startswith('${', k):
                toks, j = _tokenizar(s, k + 2, fin, comentarios, hasta_llave=True)
                if k > desde:
                    partes.append(Parte(desde, k))
                p = Parte(k, j + 1, (k + 2, j))
                p.ambito = toks
                partes.append(p)
                k = desde = j + 1
            else:
                m = _ID_INTERP.match(s, k + 1)
                if not m:
                    raise ErrorDeLectura(f'«$» suelto en {k}')
                if k > desde:
                    partes.append(Parte(desde, k))
                p = Parte(k, m.end(), (k + 1, m.end()))
                p.ambito = [Token('id', k + 1, m.end(), m.group())]
                partes.append(p)
                k = desde = m.end()
        else:
            k += 1
    if k > desde:
        partes.append(Parte(desde, k))
    t.partes, t.fin = partes, k + len(cierre)
    t.texto = s[i:t.fin]
    return t


def _tokenizar(s, i, fin, comentarios, hasta_llave=False):
    toks, hondo = [], 0
    while i < fin:
        c = s[i]
        if c.isspace():
            i += 1
            continue
        j = _saltar_comentario(s, i, fin)
        if j != i:
            comentarios.append((i, j))
            i = j
            continue
        if c in '\'"' or (c == 'r' and i + 1 < fin and s[i + 1] in '\'"'):
            t = _leer_cadena(s, i, fin, comentarios)
        else:
            m = _ID.match(s, i)
            if m:
                t = Token('id', i, m.end(), m.group())
            elif c.isdigit():
                m = _NUM.match(s, i)
                t = Token('num', i, m.end(), m.group())
            else:
                m = _OP.match(s, i)
                t = Token('op', i, m.end(), m.group())
                if c == '{':
                    hondo += 1
                elif c == '}':
                    if hasta_llave and hondo == 0:
                        return toks, i
                    hondo -= 1
        toks.append(t)
        i = t.fin
    if hasta_llave:
        raise ErrorDeLectura('interpolación sin cerrar')
    return toks, fin


def tokenizar(s):
    """Todas las piezas de `s` y los comentarios (ini, fin). Las interpolaciones traen sus piezas dentro."""
    comentarios = []
    toks, _ = _tokenizar(s, 0, len(s), comentarios)
    return toks, comentarios


# ---------------------------------------------------------------- estructura

_ABRE = {'(': ')', '[': ']', '{': '}'}
_NO_LLAMADA = {'if', 'while', 'for', 'switch', 'catch', 'return', 'await', 'in', 'case', 'when', 'throw', 'else', 'is',
               'as', 'yield', 'on', 'async', 'const', 'new', 'do', 'var', 'final'}


class Ambito:
    """Una lista de piezas al mismo nivel de cadena: el archivo entero o lo de adentro de un `${…}`."""

    def __init__(self, toks, padre=None):
        self.toks, self.padre = toks, padre  # padre: el Grupo que lo contiene
        self.pareja, self.abre = {}, [None] * len(toks)
        pila = []
        for i, t in enumerate(toks):
            self.abre[i] = pila[-1] if pila else None
            if t.tipo != 'op':
                continue
            if t.texto in _ABRE:
                pila.append(i)
            elif t.texto in ')]}':
                if not pila or _ABRE[toks[pila[-1]].texto] != t.texto:
                    raise ErrorDeLectura(f'«{t.texto}» sin pareja en {t.ini}')
                o = pila.pop()
                self.pareja[o], self.pareja[i] = i, o
                self.abre[i] = pila[-1] if pila else None
        if pila:
            raise ErrorDeLectura(f'«{toks[pila[-1]].texto}» sin cerrar en {toks[pila[-1]].ini}')
        self._marcos = {}

    def tx(self, i):
        return self.toks[i].texto if 0 <= i < len(self.toks) and self.toks[i].tipo != 'cadena' else ''

    def es_id(self, i):
        return 0 <= i < len(self.toks) and self.toks[i].tipo == 'id'

    def antes_de_tipos(self, i):
        """Si en `i` termina `<…>` devuelve el índice de su `<`; si no, None."""
        if self.tx(i) != '>':
            return None
        hondo = 0
        while i >= 0:
            t = self.toks[i]
            if t.tipo == 'op':
                if t.texto == '>':
                    hondo += 1
                elif t.texto == '<':
                    hondo -= 1
                    if hondo == 0:
                        return i
                elif t.texto in ')}' and i in self.pareja:
                    i = self.pareja[i]
                elif t.texto not in ',.?':
                    return None
            elif t.tipo != 'id':
                return None
            i -= 1
        return None

    def marco(self, o):
        """Qué es el paréntesis que abre en `o`: (clase, nombre, índice del `const` que lleva delante o None)."""
        if o not in self._marcos:
            self._marcos[o] = self._marco(o)
        return self._marcos[o]

    def _marco(self, o):
        c = self.toks[o].texto
        p = o - 1
        q = self.antes_de_tipos(p)
        con_tipos = q is not None
        if con_tipos:
            p = q - 1
        previo = self.tx(p)
        if c == '(':
            if self.es_id(p) and previo not in _NO_LLAMADA:
                nombre, i, cadena = previo, p, [previo]
                while self.tx(i - 1) in ('.', '?.', '..', '?..'):
                    j = i - 2
                    while self.tx(j) in ('!', ')', ']', '}', '>'):
                        if self.tx(j) == '!':
                            j -= 1
                        elif self.tx(j) == '>':
                            r = self.antes_de_tipos(j)
                            if r is None:
                                break
                            j = r - 1
                        else:
                            j = self.pareja[j] - 1
                    if not self.es_id(j):
                        i = j + 1
                        break
                    cadena.insert(0, self.tx(j))
                    i = j
                const = i - 1 if self.tx(i - 1) == 'const' else None
                return ('llamada', '.'.join(cadena), const)
            if previo in ('if', 'while', 'for', 'switch', 'catch'):
                return ('control', previo, None)
            return ('agrupa', previo, p if previo == 'const' else None)
        if c == '[':
            if previo == 'const':
                return ('lista', '', p)
            if not con_tipos and (p >= 0 and (self.toks[p].tipo == 'cadena' or previo in (')', ']', '}', '!', '?') or
                                              (self.es_id(p) and previo not in _NO_LLAMADA))):
                return ('indice', previo, None)
            return ('lista', '', None)
        # llaves
        if previo == 'const':
            return ('mapa', '', p)
        ini = self.inicio_de_sentencia(o)
        cabeza = [self.tx(k) for k in range(ini, min(ini + 5, o))]
        for palabra in ('enum', 'class', 'mixin', 'extension'):
            if palabra in cabeza and '=' not in cabeza and '(' not in cabeza:
                return (palabra, self.tx(ini + cabeza.index(palabra) + 1), None)
        if con_tipos:
            return ('mapa', '', None)
        if previo == ')':
            a = self.marco(self.pareja[p])
            return ('switch', '', None) if a[:2] == ('control', 'switch') else ('bloque', '', None)
        if previo in ('*', '{', '}', ';', '') or self.es_id(p) and previo not in ('return', 'in', 'yield', 'await', 'throw'):
            # `async {`, `else {`, `String get x {`, una llave tras otra o tras `;`: un bloque.
            return ('bloque', '', None)
        if previo == ':' and self._es_etiqueta_de_case(p):
            return ('bloque', '', None)
        return ('mapa', '', None)

    def _es_etiqueta_de_case(self, p):
        i = p - 1
        while i >= 0:
            if self.tx(i) in (')', ']', '}') and i in self.pareja:
                i = self.pareja[i] - 1
                continue
            if self.tx(i) in ('case', 'default'):
                return True
            if self.tx(i) in (';', '{', ',', '(', '[', '?'):
                return False
            i -= 1
        return False

    def inicio_de_sentencia(self, i):
        """Primera pieza de la sentencia o miembro donde está `i`, sin salir de su paréntesis."""
        tope = self.abre[i]
        tope = -1 if tope is None else tope
        k = i - 1
        while k > tope:
            t = self.tx(k)
            if t == ';':
                return k + 1
            if t in (')', ']', '}') and k in self.pareja:
                o = self.pareja[k]
                if t == '}' and self.tx(k + 1) not in ('.', '?.', ',', ')', ']', '..', '??', '?', ':', '!', '==', '!='):
                    if self.marco(o)[0] != 'mapa':
                        return k + 1
                k = o - 1
                continue
            k -= 1
        return tope + 1

    def inicio_de_elemento(self, i):
        """Primera pieza del elemento (entre comas) donde está `i`, sin salir de su paréntesis."""
        tope = self.abre[i]
        tope = -1 if tope is None else tope
        k = i - 1
        while k > tope:
            t = self.tx(k)
            if t in (',', ';'):
                # la coma de unos tipos (`Map<String, int>`) no separa elementos
                if not (t == ',' and self._en_tipos(k, tope)):
                    return k + 1
            if t in (')', ']', '}') and k in self.pareja:
                k = self.pareja[k] - 1
                continue
            k -= 1
        return tope + 1

    def _en_tipos(self, k, tope):
        j = k + 1
        n = len(self.toks)
        while j < n:
            t = self.toks[j]
            if t.tipo == 'op' and t.texto == '>':
                a = self.antes_de_tipos(j)
                return a is not None and a < k
            if t.tipo == 'op' and t.texto == '(' and j in self.pareja:
                j = self.pareja[j] + 1
                continue
            if t.tipo not in ('id',) and t.texto not in (',', '.', '?', '<'):
                return False
            j += 1
        return False


class Grupo:
    """Un texto completo: una cadena o varias pegadas."""

    def __init__(self, amb, i, j):
        self.amb, self.i, self.j = amb, i, j  # piezas [i, j)
        self.toks = amb.toks[i:j]
        self.ini, self.fin = self.toks[0].ini, self.toks[-1].fin
        self.decision = self.motivo = None
        self.const = []      # (ámbito, índice) de los `const` que lo encierran
        self.declaracion = None

    @property
    def partes(self):
        return [p for t in self.toks for p in t.partes]

    @property
    def cruda(self):
        return any(t.cruda for t in self.toks)

    def fijo(self, src):
        """El texto fijo, con las interpolaciones como un hueco (\\x00)."""
        return ''.join('\x00' if p.expr else src[p.ini:p.fin] for p in self.partes)


class Archivo:
    def __init__(self, src, ruta=''):
        self.src, self.ruta = src, ruta
        toks, self.comentarios = tokenizar(src)
        self.lineas = [0] + [m.end() for m in re.finditer('\n', src)]
        self.grupos, self.ambitos = [], []
        self.raiz = Ambito(toks)
        self._recorrer(self.raiz)
        self._marcas()
        self._depuracion()

    def linea(self, pos):
        return bisect.bisect_right(self.lineas, pos)

    def _recorrer(self, amb):
        self.ambitos.append(amb)
        i, n = 0, len(amb.toks)
        while i < n:
            if amb.toks[i].tipo != 'cadena':
                i += 1
                continue
            j = i + 1
            while j < n and amb.toks[j].tipo == 'cadena':
                j += 1
            g = Grupo(amb, i, j)
            self.grupos.append(g)
            for p in g.partes:
                if p.expr:
                    p.ambito = Ambito(p.ambito, g)
                    self._recorrer(p.ambito)
            i = j

    def _marcas(self):
        """`// idiomas: no|clave` en la línea; `// idiomas: fuera|claves` … `// idiomas: dentro` para bloques;
        `clave (día)`: va al catálogo como `día|texto` y se muestra con `trx('día', …)`;
        `// idiomas: columna N` al final de una tabla `a|b|c`: su columna N son textos que se traducen al mostrar."""
    
        self.marca = {}
        self.contexto_de = {}    # línea -> contexto de `clave (día)`
        abierto, con = None, None
        eventos, contextos = {}, {}
        for a, b in self.comentarios:
            m = re.match(r'//\s*idiomas:\s*(no|clave|fuera|claves|dentro|columna \d)\b(?:\s*\(([^)]*)\))?', self.src[a:b])
            if m:
                eventos[self.linea(a)] = m.group(1)
                if m.group(1) in ('clave', 'claves') and m.group(2):
                    contextos[self.linea(a)] = m.group(2).strip()
        for n in range(1, len(self.lineas) + 1):
            e = eventos.get(n)
            if e in ('fuera', 'claves'):
                abierto, con = 'no' if e == 'fuera' else 'clave', contextos.get(n)
            elif e == 'dentro':
                abierto = con = None
            if e in ('no', 'clave') or e and e.startswith('columna'):
                self.marca[n] = e
            elif abierto:
                self.marca[n] = abierto
            if contextos.get(n) or abierto and con:
                self.contexto_de[n] = contextos.get(n) or con
        self.bloque_abierto = abierto

    def _depuracion(self):
        """Tramos de `String toString()`: solo sirven para depurar."""
        self.de_depuracion = []
        a = self.raiz
        for i, t in enumerate(a.toks):
            if t.texto == 'toString' and a.tx(i - 1) == 'String' and a.tx(i + 1) == '(':
                k = a.pareja[i + 1] + 1
                if a.tx(k) == '{':
                    self.de_depuracion.append((t.ini, a.toks[a.pareja[k]].fin))
                else:
                    while a.tx(k) != ';':
                        k = a.pareja[k] + 1 if k in a.pareja and a.tx(k) in _ABRE else k + 1
                    self.de_depuracion.append((t.ini, a.toks[k].fin))


# ---------------------------------------------------------------- clasificador

# Si el texto está dentro de una de estas llamadas, aunque sea hondo, no es para la gente.
EXCLUIR_HONDO = {
    'RegExp', 'Key', 'ValueKey', 'GlobalKey', 'PageStorageKey', 'ObjectKey', 'GlobalObjectKey', 'print', 'debugPrint', 'log',
    'assert', 'StateError', 'ArgumentError', 'UnsupportedError', 'UnimplementedError', 'FlutterError', 'AssertionError',
    'RangeError', 'FormatException', 'fromEnvironment', 'DateFormat', 'NumberFormat', 'MethodChannel', 'EventChannel',
    'AssetImage', 'debugPrintStack', 'ErrorDescription',
}
# Solo si es la llamada más cercana.
EXCLUIR_CERCA = {
    'contains', 'startsWith', 'endsWith', 'split', 'replaceAll', 'replaceFirst', 'replaceAllMapped', 'indexOf', 'lastIndexOf',
    'hasMatch', 'containsKey', 'remove', 'compareTo', 'allMatches', 'matchAsPrefix', 'splitMapJoin',
    'from', 'rpc', 'select', 'eq', 'neq', 'order', 'inFilter', 'upsert', 'leer', 'cambiar', 'tryParse', 'parse', 'pushNamed',
    'pushReplacementNamed', 'pushNamedAndRemoveUntil', 'popAndPushNamed', 'getItem', 'setItem', 'removeItem', 'padLeft', 'padRight',
    '_llamarYLeer', 'llamar', 'getProperty', 'setProperty', 'callMethod', 'canPop', 'withName', 'asset',
}
EXCLUIR_NOMBRE = {
    'id', 'fontFamily', 'debugLabel', 'restorationId', 'identifier', 'heroTag', 'semanticsIdentifier', 'columnas', 'orden_columna',
    'mimeType', 'contentType', 'package', 'fontPackage', 'fontFamilyFallback',
}
# Se dicen igual en los tres idiomas (diseño 0.45.0) o son marcas.
NO_SE_TRADUCEN = {'MiSan', 'MiSan Plus', '¡Chin a chin, todos llegan!', 'Chin a chin, todos llegan.', 'San', 'san', 'WhatsApp', 'Google',
                  'Apple', 'Excel'}
LETRA = re.compile(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]')
ACENTO = re.compile(r'[ÁÉÍÓÚÜÑáéíóúüñ¿¡«»“”…½]')
_ESCAPE = re.compile(r'\\(u\{[0-9a-fA-F]+\}|u[0-9a-fA-F]{4}|x[0-9a-fA-F]{2}|\n|.)', re.S)


def desescapar(t):
    """El valor que tiene en marcha el texto fijo de un literal de Dart."""
    def uno(m):
        x = m.group(1)
        if x[0] == 'u' and len(x) > 1:
            return chr(int(x.strip('u{}'), 16))
        if x[0] == 'x' and len(x) > 1:
            return chr(int(x[1:], 16))
        return {'n': '\n', 't': '\t', 'r': '\r', 'b': '\b', 'f': '\f', 'v': '\v'}.get(x, x)
    return _ESCAPE.sub(uno, t)


def valor(g, src, nombres=None):
    """El texto del grupo tal como lo ve la app; las interpolaciones salen como `{nombre}`."""
    sale, k = [], 0
    for t in g.toks:
        primera = True
        for p in t.partes:
            if p.expr:
                sale.append('{%s}' % nombres[k] if nombres else '{}')
                k += 1
            else:
                x = src[p.ini:p.fin]
                if t.triple and primera:
                    x = re.sub(r'^[ \t]*\r?\n', '', x)  # Dart se come el primer salto de una triple
                sale.append(x if t.cruda else desescapar(x))
            primera = False
    return ''.join(sale)


def parece_texto(fijo):
    """'texto', 'dudoso' (una palabra suelta en minúsculas) o None, solo por lo que dice."""
    if desescapar(fijo) in NO_SE_TRADUCEN:
        return None
    t = desescapar(fijo).replace('\x00', ' \x00 ').strip()
    limpio = re.sub(r'\s*\x00\s*', '\x00', t)
    letras = LETRA.findall(limpio)
    if not letras:
        return None
    if re.fullmatch(r'(\d{1,2} \w{3}, )?\d{1,2}:\d{2} [ap]\. m\.|Ref\. \d+', limpio):
        return None  # una hora o una referencia fija de la demostración
    if re.search(r'áéí|áàä|aaaa', limpio):
        return None  # tablas para quitar acentos
    if re.search(r'^\s*<[?/a-zA-Z]|="', limpio):
        return None  # XML
    if re.fullmatch(r'\d{1,2} (ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic)', limpio):
        return None  # «15 dic»: una fecha de la demostración, guardada como dato
    if re.search(r'https?:|://|^(package|dart|mailto|tel|sms|data):|^assets/|^wa\.me', limpio):
        return None if ' ' not in limpio.strip() else 'texto'
    sin = limpio.replace('\x00', '')
    if re.fullmatch(r'[A-Z]{1,3}\$?', sin.strip()) and '\x00' not in limpio and sin not in ('A', 'Y', 'O', 'NO', 'SÍ', 'No'):
        return None  # DOP, RD$, US
    palabras = re.sub(r'\x00', ' ', limpio).split()
    if '\x00' not in limpio and len(palabras) == 1:
        p = palabras[0]
        if re.search(r'[/_@#=&%]|\w\.\w|\d', p) and not ACENTO.search(p):
            return None
        if ACENTO.search(p):
            return 'texto'
        if re.fullmatch(r'[a-z]+[A-Z]\w*', p):
            return None
        if re.search(r'\w-\w', p) and not re.fullmatch(r'[A-Z][a-z]+-[a-z]+[.?!:]?', p):
            return None
        return 'texto' if p[0].isupper() else 'dudoso'
    # con valores o con varias palabras
    f = desescapar(fijo)
    if not re.search(r'\s', f.strip()):
        if re.search(r'[/_@#=&|]|\w[.\-]\x00|\x00[.\-]\w', f) and not ACENTO.search(f):
            return None  # rutas, identificadores, correos
        return 'texto' if ACENTO.search(f) or re.match(r'[A-Z][a-z]{2,}', f) else 'dudoso'
    if re.fullmatch(r'[a-z_]+(\([a-z_, *]*\))?(\s*,\s*[a-z_*]+(\([a-z_, *]*\))?)+', limpio):
        return None  # lista de columnas
    return 'texto'


class Contexto:
    __slots__ = ('excluye', 'const', 'fijo', 'declaracion', 'nombrado', 'llamada', 'texto_afuera', 'clave_de_mapa', 'envuelto',
                 'valor_de_mapa', 'llamada_dentro', 'con', 'al_mostrar')

    def __init__(self):
        self.excluye = self.fijo = self.declaracion = self.nombrado = self.llamada = self.texto_afuera = None
        self.llamada_dentro = None  # la llamada más cercana sin salir del `${…}`
        self.clave_de_mapa = self.envuelto = self.valor_de_mapa = False
        self.const = []
        self.con = None               # el contexto de un `trx('día', 'mar')`
        self.al_mostrar = False       # va dentro de algo que ya traduce al mostrar


def _hay(amb, a, b, cuales):
    """Índice de la primera pieza de `cuales` entre a y b al mismo nivel, o None."""
    k = a
    while k < b:
        t = amb.tx(k)
        if t in cuales:
            return k
        k = amb.pareja[k] + 1 if t in _ABRE and k in amb.pareja and amb.pareja[k] < b else k + 1
    return None


def _es_ternario(amb, a, i):
    """Si entre el principio del elemento y `i` hay un `?` de condición sin su `:`."""
    abiertos, k = 0, a
    while k < i:
        t = amb.tx(k)
        if t == '?' and not (amb.tx(k + 1) in ('>', ',', ')', '=') or
                             (amb.es_id(k + 1) and amb.tx(k + 2) in ('=', ',', ')') and amb.es_id(k - 1) and amb.tx(k - 1)[0].isupper())):
            abiertos += 1
        elif t == ':' and abiertos:
            abiertos -= 1
        k = amb.pareja[k] + 1 if t in _ABRE and k in amb.pareja and amb.pareja[k] < i else k + 1
    return abiertos > 0


def analizar(ar, g):
    """Mira hacia afuera desde el grupo y dice en qué está metido."""
    c = Contexto()
    amb, i, j = g.amb, g.i, g.j
    antes, despues = amb.tx(i - 1), amb.tx(j)
    if antes in ('==', '!=') or despues in ('==', '!='):
        c.excluye = 'comparación'
        return c
    if despues in ('.', '?.') and amb.tx(j + 1) in ('contains', 'startsWith', 'endsWith', 'indexOf', 'codeUnitAt', 'codeUnits', 'split'):
        c.excluye = 'se usa como dato'
        return c
    if despues == '=>' or antes == 'case' or (antes in ('||', '&&') and amb.tx(i - 2) == '') and despues in ('||', '=>', ':', 'when') \
            or despues == '||':
        c.excluye = 'patrón de case'
        return c
    primera_llamada = True
    cerrado = False   # ya se salió de una función: afuera no importa si es constante
    pos = i
    while True:
        o = amb.abre[pos]
        ini = amb.inicio_de_elemento(pos)
        if o is None:
            if amb.padre is not None:           # dentro de ${…}: se sigue por el texto que lo contiene
                g2 = amb.padre
                if c.texto_afuera is None:
                    c.texto_afuera, c.llamada_dentro = g2, c.llamada
                if not cerrado and _hay(amb, 0, pos, ('=>',)) is not None:
                    cerrado = True
                amb, pos = g2.amb, g2.i
                if amb.tx(pos - 1) in ('==', '!='):
                    c.excluye = 'comparación'
                    return c
                continue
            _nivel_de_declaracion(ar, c, amb, pos, None, cerrado)
            return c
        clase, nombre, const = amb.marco(o)
        flecha = _hay(amb, ini, pos, ('=>',))
        if flecha is not None:
            cerrado = True
        if clase in ('bloque', 'switch', 'class', 'enum', 'mixin', 'extension'):
            _nivel_de_declaracion(ar, c, amb, pos, o, cerrado)
            return c
        igual = _hay(amb, ini, pos, ('=',))
        if igual is not None and not cerrado and clase in ('llamada', 'agrupa', 'mapa', 'lista', 'indice'):
            c.fijo = 'valor por defecto de un parámetro'
            return c
        if const is not None and not cerrado:
            c.const.append((amb, const))
        if clase == 'indice' and pos == i:
            c.excluye = 'índice'
            return c
        if clase == 'mapa':
            dp = _hay(amb, ini, pos, (':',))
            es_clave = pos == i and amb.tx(j) == ':' and not _es_ternario(amb, ini, i)
            if es_clave:
                c.excluye = 'clave de mapa'
                return c
            if dp is not None and primera_llamada:
                c.valor_de_mapa = True
        if clase == 'llamada':
            corto = nombre.split('.')[-1]
            if amb.tx(ini + 1) == ':' and amb.es_id(ini):
                arg = amb.tx(ini)
            else:
                arg = None
            if primera_llamada:
                c.llamada, c.nombrado = nombre, arg
                if corto in ENVOLTURAS and '.' not in nombre:
                    n = _cuantas_comas(amb, o, pos)
                    if n in ENVOLTURAS[corto]:
                        c.envuelto = True
                        if corto == 'trx':
                            c.con = amb.toks[o + 1]
                        return c
                    if corto == 'trx':
                        c.excluye = 'contexto de trx()'
                        return c
                    if c.texto_afuera is None and c.valor_de_mapa:
                        c.texto_afuera, c.llamada_dentro = 'tr', None
                if corto in TRADUCEN_AL_MOSTRAR and arg is None and _cuantas_comas(amb, o, pos) == 0:
                    c.al_mostrar = True
                if corto in EXCLUIR_CERCA and corto not in ENVOLTURAS:
                    c.excluye = f'argumento de {corto}()'
                    return c
                primera_llamada = False
            if arg in EXCLUIR_NOMBRE:
                c.excluye = f'argumento {arg}:'
                return c
            if set(nombre.split('.')) & EXCLUIR_HONDO:
                c.excluye = f'dentro de {nombre}()'
                return c
            k = o
            while k >= 0 and amb.tx(k) != '@' and (k == o or amb.es_id(k) or amb.tx(k) == '.'):
                k -= 1
            if amb.tx(k) == '@':
                c.excluye = 'anotación'
                return c
        if clase == 'control' and nombre == 'if' and _hay(amb, ini, pos, ('case',)) is not None:
            c.excluye = 'patrón de case'
            return c
        cierre = amb.pareja[o]
        if clase in ('lista', 'mapa') and amb.tx(cierre + 1) in ('.', '?.') and amb.tx(cierre + 2) in ('contains', 'indexOf', 'containsKey'):
            c.excluye = 'lista de comparación'
            return c
        pos = o


def _cuantas_comas(amb, o, pos):
    n, k = 0, o + 1
    while k < pos:
        t = amb.tx(k)
        if t == ',':
            n += 1
        k = amb.pareja[k] + 1 if t in _ABRE and k in amb.pareja and amb.pareja[k] < pos else k + 1
    return n


class Declaracion:
    """`const`/`final` de nivel superior, de clase o local, con su nombre, su tipo y dónde empieza el valor."""

    def __init__(self, amb, ini, igual, fin, nivel, clase):
        self.amb, self.ini, self.igual, self.fin, self.nivel, self.clase = amb, ini, igual, fin, nivel, clase
        self.estatica = self.tarde = False
        self.mod = None
        k = ini
        while amb.tx(k) == '@':                 # anotaciones
            k += 2
            while amb.tx(k) == '.':
                k += 2
            if amb.tx(k) == '(':
                k = amb.pareja[k] + 1
        self.ini = k
        while amb.tx(k) in ('static', 'late', 'const', 'final', 'external', 'var', 'covariant'):
            if amb.tx(k) == 'static':
                self.estatica = True
            elif amb.tx(k) == 'late':
                self.tarde = True
            elif amb.tx(k) in ('const', 'final', 'var'):
                self.mod = k
            k += 1
        self.tipo_ini, self.nombre_i = k, igual - 1
        self.nombre = amb.tx(igual - 1)
        self.con_tipo = self.nombre_i > k
        self.const = self.mod is not None and amb.tx(self.mod) == 'const'
        self.final = self.mod is not None and amb.tx(self.mod) == 'final'

    def tipo(self, src):
        if not self.con_tipo:
            return ''
        return re.sub(r'\s+', ' ', src[self.amb.toks[self.tipo_ini].ini:self.amb.toks[self.nombre_i - 1].fin])


def fin_de_sentencia(amb, k):
    n = len(amb.toks)
    while k < n and amb.tx(k) != ';':
        k = amb.pareja[k] + 1 if amb.tx(k) in _ABRE and k in amb.pareja else k + 1
    return k


def _nivel_de_declaracion(ar, c, amb, pos, o, cerrado):
    marco = amb.marco(o)[0] if o is not None else 'raiz'
    nombre_marco = amb.marco(o)[1] if o is not None else ''
    ini = amb.inicio_de_sentencia(pos)
    if marco == 'switch':
        k = pos - 1
        while k > o and amb.tx(k) not in (';', ':', '=>'):
            if amb.tx(k) == 'case':
                c.excluye = 'patrón de case'
                return
            k = amb.pareja[k] - 1 if amb.tx(k) in (')', ']', '}') and k in amb.pareja else k - 1
        ini = max(ini, k + 1) if amb.tx(k) == ':' and amb._es_etiqueta_de_case(k) else ini
    if amb.tx(ini) in ('import', 'export', 'part', 'library'):
        c.excluye = 'importación'
        return
    if amb.tx(ini) == 'assert':
        c.excluye = 'dentro de assert()'
        return
    if cerrado:
        return
    if marco == 'enum':
        k = o + 1
        while k < pos and amb.tx(k) != ';':
            k = amb.pareja[k] + 1 if amb.tx(k) in _ABRE and k in amb.pareja and amb.pareja[k] < pos else k + 1
        if k >= pos:
            c.fijo = 'constante de enum'
            return
    if _hay(amb, ini, pos, ('=>',)) is not None:
        return
    igual = _hay(amb, ini, pos, ('=',))
    if marco in ('raiz', 'class', 'enum', 'mixin', 'extension'):
        # constructor `const X(...) : a = 'x', super('y')`
        dp = _hay(amb, ini, pos, (':',))
        if amb.tx(ini) == 'const' and dp is not None and amb.tx(dp - 1) == ')':
            c.fijo = 'constructor const'
            return
        if igual is None:
            return
        if dp is not None and dp < igual and amb.tx(dp - 1) == ')':
            return
        d = Declaracion(amb, ini, igual, fin_de_sentencia(amb, pos), 'superior' if marco == 'raiz' else 'clase', nombre_marco)
        if d.nivel == 'superior' or d.estatica:
            if d.const or d.final or d.mod is None or amb.tx(d.mod) == 'var':
                c.declaracion = d
        elif _tiene_const(amb, o, nombre_marco):
            c.fijo = 'campo de una clase con constructor const'
        return
    if igual is not None:
        d = Declaracion(amb, ini, igual, fin_de_sentencia(amb, pos), 'local', '')
        if d.const:
            c.declaracion = d


def _tiene_const(amb, o, clase):
    k = o + 1
    fin = amb.pareja[o]
    while k < fin:
        if amb.tx(k) == 'const' and amb.tx(k + 1) == clase and amb.tx(k + 2) in ('(', '.'):
            return True
        k = amb.pareja[k] + 1 if amb.tx(k) in _ABRE and k in amb.pareja else k + 1
    return False


TIPO_SIMPLE = re.compile(r'(?:(?:List|Map|Set|Iterable|String|int|double|num|bool|DateTime|ThemeMode)\b|[<>,?() ])+')


def clasificar(ar):
    """Pone en cada grupo `decision`:
    'ya' (envuelto), 'envolver', 'fijo' (texto en constante: a mano), 'clave' (marcado: se traduce al mostrar),
    'mostrar' (dentro de `ErrorDeServidor(…)`: se queda en español y es clave), 'duda' (parece texto y no se envuelve), 'no'.
    Y `motivo`."""
    src = ar.src
    for g in ar.grupos:
        c = analizar(ar, g)
        g.contexto = c
        linea = ar.linea(g.ini)
        marca = ar.marca.get(linea) or ar.marca.get(ar.linea(g.fin - 1))
        fijo = g.fijo(src)
        g.motivo, g.con = '', None
        if c.envuelto:
            g.decision = 'ya'
            if c.con is not None:
                if c.con.tipo != 'cadena':
                    raise ErrorDeLectura(f'línea {linea}: el contexto de trx() va escrito ahí mismo')
                g.con = desescapar(src[c.con.partes[0].ini:c.con.partes[0].fin])
            continue
        if marca == 'no':
            g.decision, g.motivo = 'no', 'marcado'
            continue
        que = parece_texto(fijo)
        if c.excluye:
            g.decision, g.motivo = 'no', c.excluye
            continue
        if marca and marca.startswith('columna'):
            g.decision, g.columna = 'tabla', int(marca.split()[1])
            continue
        if marca == 'clave':
            g.decision, g.con = ('clave' if que else 'no'), ar.contexto_de.get(linea)
            continue
        if que is None:
            g.decision, g.motivo = 'no', 'sin texto'
            continue
        if any(a <= g.ini < b for a, b in ar.de_depuracion):
            g.decision, g.motivo = 'no', 'toString()'
            continue
        if c.al_mostrar:
            g.decision = 'mostrar'
            continue
        if g.cruda:
            g.decision, g.motivo = 'no', 'cadena cruda'
            continue
        if que == 'dudoso':
            padre = c.texto_afuera
            en_texto = (padre == 'tr' or getattr(padre, 'decision', None) in ('envolver', 'ya')) and not c.llamada_dentro
            visible = (c.llamada or '').split('.')[-1] in VISIBLES or c.nombrado in ARG_VISIBLES
            if not (en_texto or visible):
                g.decision, g.motivo = 'duda', 'palabra suelta en minúsculas: puede ser un dato'
                continue
        if re.search(r'[{}]', fijo):
            g.decision, g.motivo = 'duda', 'trae llaves propias'
            continue
        if c.fijo:
            g.decision, g.motivo = 'fijo', c.fijo
            continue
        d = c.declaracion
        if d is not None and d.nivel != 'local':
            tipo = d.tipo(src)
            if not d.con_tipo:
                g.decision, g.motivo = 'fijo', f'«{d.nombre}» no tiene el tipo escrito'
                continue
            if d.tarde or not (d.const or d.final):
                g.decision, g.motivo = 'fijo', f'«{d.nombre}» puede cambiar: no es una constante'
                continue
            if not TIPO_SIMPLE.fullmatch(tipo):
                g.decision, g.motivo = 'fijo', f'«{d.nombre}» es {tipo}: como captador daría un objeto nuevo cada vez'
                continue
        g.decision = 'envolver'
        g.declaracion = d
    return ar


VISIBLES = {'Text', 'TextSpan', 'Tooltip', 'avisar', 'ErrorDeServidor', 'contar', 'join'}
ARG_VISIBLES = {
    'titulo', 'subtitulo', 'texto', 'label', 'labelText', 'hintText', 'helperText', 'errorText', 'tooltip', 'semanticLabel',
    'semanticsLabel', 'etiqueta', 'ayuda', 'boton', 'mensaje', 'title', 'message', 'hint', 'suffixText', 'prefixText',
}


def excluido_entero(ruta):
    r = str(ruta).replace('\\', '/')
    return r.endswith('lib/idioma.dart') or r == 'idioma.dart' or '/idiomas/' in r or r.endswith('.g.dart')


def archivos_de_lib(raiz=RAIZ, rutas=None):
    if rutas:
        sale = []
        for r in rutas:
            p = pathlib.Path(r)
            sale += sorted(p.rglob('*.dart')) if p.is_dir() else [p]
    else:
        sale = sorted((raiz / 'lib').rglob('*.dart'))
    return [p for p in sale if not excluido_entero(p)]


def leer(ruta, raiz=RAIZ):
    with open(ruta, encoding='utf-8', newline='') as f:
        src = f.read()
    try:
        rel = pathlib.Path(ruta).resolve().relative_to(raiz).as_posix()
    except ValueError:
        rel = str(ruta)
    try:
        return clasificar(Archivo(src, rel))
    except ErrorDeLectura as e:
        raise ErrorDeLectura(f'{rel}: {e}') from None
