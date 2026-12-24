#!/usr/bin/env python3
"""Saca de `supabase/migrations/*.sql` los mensajes que la base le manda a la gente.

    python3 tools/idiomas/servidor.py            # resumen y lo que hay que mirar a mano
    python3 tools/idiomas/servidor.py --lista    # todas las claves, con la función que las manda

Solo cuenta la última definición de cada función (y ninguna si después se borró). Lo variable queda como `{0}`, `{1}`…
"""
import pathlib
import re
import sys

RAIZ = pathlib.Path(__file__).resolve().parents[2]
MIGRACIONES = RAIZ / 'supabase' / 'migrations'
# Estas las usan el panel de administración (se queda en español), la encuesta de la web y el robot de WhatsApp, no la app.
FUERA = re.compile(r'^(admin_|panel_|encuesta_|wa_recibir$|wa_numero_compartido$|wa_texto$)')

_SIN = {'int': 'integer', 'int4': 'integer', 'int8': 'bigint', 'int2': 'smallint', 'bool': 'boolean', 'varchar': 'text',
        'timestamptz': 'timestamp with time zone', 'decimal': 'numeric'}
_CREA = re.compile(r'\bcreate\s+(?:or\s+replace\s+)?(?:function|procedure)\s+((?:"?\w+"?\.)?"?\w+"?)\s*\(', re.I)
_BORRA = re.compile(r'\bdrop\s+(?:function|procedure)\s+(?:if\s+exists\s+)?([^;]+);', re.I)


def saltar(s, i):
    """Si en `i` hay un comentario o un texto de SQL, dónde termina; si no, `i`."""
    if s.startswith('--', i):
        j = s.find('\n', i)
        return len(s) if j < 0 else j
    if s.startswith('/*', i):
        j = s.find('*/', i)
        return len(s) if j < 0 else j + 2
    if s[i] == "'":
        j = i + 1
        while j < len(s):
            if s[j] == "'":
                if s.startswith("''", j):
                    j += 2
                    continue
                return j + 1
            j += 1
        return len(s)
    return i


def cierre(s, i):
    """La posición del paréntesis que cierra el que abre en `i`."""
    hondo = 0
    while i < len(s):
        j = saltar(s, i)
        if j != i:
            i = j
            continue
        if s[i] == '(':
            hondo += 1
        elif s[i] == ')':
            hondo -= 1
            if hondo == 0:
                return i
        i += 1
    return len(s)


def partir(s, sep=','):
    """Parte por `sep` sin entrar en paréntesis ni en textos."""
    sale, ini, i, hondo = [], 0, 0, 0
    while i < len(s):
        j = saltar(s, i)
        if j != i:
            i = j
            continue
        if s[i] in '([':
            hondo += 1
        elif s[i] in ')]':
            hondo -= 1
        elif hondo == 0 and s.startswith(sep, i):
            sale.append(s[ini:i])
            i += len(sep)
            ini = i
            continue
        i += 1
    sale.append(s[ini:])
    return sale


def _tipos(args, con_nombre):
    sale = []
    for a in partir(args):
        a = re.sub(r'--[^\n]*', ' ', a)
        a = re.split(r'\bdefault\b|=', a, flags=re.I)[0]
        a = ' '.join(a.lower().replace('"', '').split())
        if not a or re.match(r'(out|table)\s', a):
            continue
        a = re.sub(r'^(in|inout|variadic)\s+', '', a)
        partes = a.split(' ')
        if con_nombre and len(partes) > 1 and partes[0] not in ('double', 'timestamp', 'character'):
            partes = partes[1:]
        t = ' '.join(partes).replace('public.', '').replace('pg_catalog.', '')
        t = re.sub(r'\(\d+(,\d+)?\)', '', t)
        arr = '[]' if t.endswith('[]') else ''
        t = t[:-2] if arr else t
        sale.append(_SIN.get(t, t) + arr)
    return tuple(sale)


def funciones(textos):
    """{(nombre, tipos): cuerpo} de las funciones vivas, leyendo las migraciones en orden."""
    vivas = {}
    for s in textos:
        limpio = _tapar_comentarios(s)
        eventos = [(m.start(), 'crea', m) for m in _CREA.finditer(limpio)] + [(m.start(), 'borra', m) for m in _BORRA.finditer(limpio)]
        fin_cuerpo = 0
        for pos, que, m in sorted(eventos, key=lambda e: e[0]):
            if pos < fin_cuerpo:
                continue                         # está dentro del cuerpo de otra función
            if que == 'borra':
                for uno in partir(m.group(1)):
                    x = re.match(r'\s*((?:"?\w+"?\.)?"?\w+"?)\s*(\(.*\))?', uno, re.S)
                    if not x:
                        continue
                    nombre = x.group(1).replace('"', '').lower().removeprefix('public.')
                    if x.group(2):
                        t = x.group(2)[1:x.group(2).rindex(')')]
                        if (nombre, _tipos(t, False)) not in vivas and (nombre, _tipos(t, True)) in vivas:
                            vivas.pop((nombre, _tipos(t, True)))
                        vivas.pop((nombre, _tipos(t, False)), None)
                    else:
                        for k in [k for k in vivas if k[0] == nombre]:
                            vivas.pop(k)
                continue
            nombre = m.group(1).replace('"', '').lower().removeprefix('public.')
            c = cierre(s, m.end() - 1)
            args = limpio[m.end():c]
            d = re.compile(r'\bas\s+(\$\w*\$)', re.I).search(limpio, c)
            if not d:
                continue
            f = s.find(d.group(1), d.end())
            if f < 0:
                continue
            vivas[(nombre, _tipos(args, True))] = s[d.end():f]
            fin_cuerpo = f
    return vivas


def _tapar_comentarios(s):
    """Lo mismo con los comentarios en blanco (los textos y las posiciones no cambian)."""
    sale, i = [], 0
    while i < len(s):
        j = saltar(s, i)
        if j != i:
            sale.append(s[i:j] if s[i] == "'" else re.sub(r'[^\n]', ' ', s[i:j]))
            i = j
        else:
            sale.append(s[i])
            i += 1
    return ''.join(sale)


def plantilla(t, de_format=False):
    """`%`, `%s`, `%I`, `%L`, `%1$s` → `{0}`, `{1}`… en orden; `%%` → `%`. `t` ya sin comillas dobladas."""
    n = -1

    def uno(m):
        nonlocal n
        if m.group(0) == '%%':
            return '%'
        if m.group(1):
            return '{%d}' % (int(m.group(1)) - 1)
        n += 1
        return '{%d}' % n
    if de_format:
        return re.sub(r'%%|%(?:(\d+)\$)?-?\d*[sIL]', uno, t)
    return re.sub(r'%%|%()', uno, t)


def literal(s):
    """El texto si `s` es un solo literal; si no, None."""
    s = s.strip()
    if s.startswith("'") and saltar(s, 0) == len(s):
        return s[1:-1].replace("''", "'")
    return None


def es_para_la_gente(t):
    """Texto en español con palabras: no un código, un formato de fecha, un patrón ni un nombre de columna."""
    fijo = re.sub(r'\{\d+\}', '', t)
    if not re.search(r'[A-Za-zÁÉÍÓÚÑáéíóúñ]{2}', fijo):
        return False
    if re.search(r'^\s*[\^~]|\\[dwms]|\[\^?[a-z0-9]|https?:|(YYYY|HH24|FMDD|MM/|DD )', fijo):
        return False
    if re.fullmatch(r'\W*[a-zA-Z0-9_./:%-]+\W*', fijo) and not re.search(r'[áéíóúñÁÉÍÓÚÑ]', fijo) and not re.match(r'[A-Z][a-z]+[.:]?$', fijo.strip()):
        return False
    if re.match(r'\s*(alter|select|insert|update|delete|create|drop|grant|revoke|lock|\d+ (hour|minute|day|second)s?)\b', fijo, re.I):
        return False
    return True


def _sentencia(c, i):
    """Dónde termina la sentencia que contiene la posición `i`."""
    while i < len(c):
        j = saltar(c, i)
        if j != i:
            i = j
            continue
        if c[i] == ';':
            return i
        i += 1
    return len(c)


def mensajes(cuerpo):
    """(claves, avisos) del cuerpo de una función. `avisos`: lo armado a pedazos o totalmente dinámico."""
    c = _tapar_comentarios(cuerpo)
    claves, avisos, usados = [], [], set()

    def anotar(t):
        if es_para_la_gente(t) and t not in claves:
            claves.append(t)

    # 1. raise exception '…' [, valores] y using message = '…'
    for m in re.finditer(r"\braise\s+(?:exception\s+)?(?=(?:using\b|'|exception\b|sqlstate\b))", c, re.I):
        fin = _sentencia(c, m.end())
        q = m.end()
        if c.startswith("'", q):
            f = saltar(c, q)
            t = c[q + 1:f - 1].replace("''", "'")
            usados.add(q)
            if t == '%':
                avisos.append(('dinámico', ' '.join(c[m.start():fin].split())))
            else:
                anotar(plantilla(t))
        for u in re.finditer(r'\bmessage\s*=\s*', c[q:fin], re.I):
            p = q + u.end()
            if c.startswith("'", p) and '||' not in partir(c[p:fin])[0]:
                usados.add(p)
                anotar(c[p + 1:saltar(c, p) - 1].replace("''", "'"))
    # 2. format('…', …)
    for m in re.finditer(r"\bformat\s*\(\s*(?=')", c, re.I):
        q = m.end()
        usados.add(q)
        t = c[q + 1:saltar(c, q) - 1].replace("''", "'")
        antes = c[max(0, m.start() - 12):m.start()].lower()
        if not re.search(r'\bexecute\s*$', antes):
            anotar(plantilla(t, True))
            f = cierre(c, c.index('(', m.start())) + 1
            if c[f:].lstrip().startswith('||') and es_para_la_gente(plantilla(t, True)):
                avisos.append(('a pedazos', ' '.join(c[m.start():_sentencia(c, f)].split())))
    # 3. los demás textos (`then 'Falta 1 teléfono'`, `return '…'`), y lo armado con `||`
    i = 0
    while i < len(c):
        j = saltar(c, i)
        if j == i:
            i += 1
            continue
        if c[i] == "'" and i not in usados:
            a, b = c[:i].rstrip(), c[j:].lstrip()
            if a.endswith('||') or b.startswith('||'):
                ini, fin = _cadena(c, i)
                partes = [p.strip() for p in partir(c[ini:fin], '||')]
                k, sale = 0, ''
                for p in partes:
                    t = literal(p)
                    if t is None:
                        sale, k = sale + '{%d}' % k, k + 1
                    else:
                        sale += t
                if es_para_la_gente(sale) and re.search(r'[a-záéíóúñ]{3}', re.sub(r'\{\d+\}', '', sale)):
                    if re.search(r'\s', sale.strip()):
                        anotar(sale)
                        avisos.append(('a pedazos', f"{' '.join(c[ini:fin].split())} → {sale}"))
                i = max(j, fin)
                continue
            t = c[i + 1:j - 1].replace("''", "'")
            if re.search(r'\s', t.strip()) and es_para_la_gente(t) and (t[:1].isupper() or re.search(r'[áéíóúñ¿¡]', t) or re.match(r'[a-z]+ [a-z]+ ', t)):
                if not re.search(r"(\bin\s*\(|~\*?|\blike|\bilike|=|<>)\s*$", a[-12:], re.I) or re.search(r':=\s*$', a):
                    anotar(t)
        i = j
    return claves, avisos


def _cadena(c, i):
    """El tramo de la expresión con `||` donde está `i`: hasta la coma, el paréntesis o la palabra que la corta."""
    corta = re.compile(r'\b(then|else|when|return|end|values|select|into|from|where|and|or|case|using|loop|if)\b|:=|;|,|\(|\)', re.I)
    hitos, k = [], 0
    pila = []
    pos = 0
    while pos < len(c):
        j = saltar(c, pos)
        if j != pos:
            pos = j
            continue
        m = corta.match(c, pos)
        if m and (not m.group(1) or pos == 0 or not (c[pos - 1].isalnum() or c[pos - 1] in '_.')):
            x = m.group(0)
            if x == '(':
                pila.append(pos)
                hitos.append((pos, pos + 1, len(pila) - 1, '('))
            elif x == ')':
                if pila:
                    pila.pop()
                hitos.append((pos, pos + 1, len(pila), ')'))
            else:
                hitos.append((pos, m.end(), len(pila), x))
            pos = m.end()
        else:
            pos += 1
    # la hondura del literal
    hondo = 0
    for a, _, _, x in hitos:
        if a > i:
            break
        hondo += {'(': 1, ')': -1}.get(x, 0)
    ini, fin = 0, len(c)
    for a, b, h, x in hitos:
        if a < i:
            if (x == '(' and h == hondo - 1) or (x not in '()' and h == hondo):
                ini = b
        elif (x == ')' and h == hondo - 1) or (x not in '()' and h == hondo):
            fin = a
            break
    return ini, fin


def todo(carpeta=MIGRACIONES):
    """({clave: [funciones]}, [(función, tipo, detalle)])"""
    vivas = funciones([p.read_text(encoding='utf-8') for p in sorted(pathlib.Path(carpeta).glob('*.sql'))])
    claves, avisos = {}, []
    for (nombre, _), cuerpo in sorted(vivas.items()):
        if FUERA.match(nombre):
            continue
        k, a = mensajes(cuerpo)
        for x in k:
            claves.setdefault(x, [])
            if nombre not in claves[x]:
                claves[x].append(nombre)
        avisos += [(nombre, t, d) for t, d in a]
    return claves, avisos


def informe(avisos):
    sale = ['', '# Mensajes del servidor que conviene mirar a mano', '',
            'Dinámico: la base manda lo que traiga una variable o una función (sus textos fijos sí se sacaron, de donde se escriben).',
            'A pedazos: se armó una plantilla con `{0}`, `{1}`…; revisar que salga la frase entera.', '']
    vistos = set()
    for f, t, d in avisos:
        if (f, d) not in vistos:
            vistos.add((f, d))
            sale.append(f'- `{f}` · {t}: `{d[:240]}`')
    return '\n'.join(sale) + '\n'


if __name__ == '__main__':
    claves, avisos = todo()
    if '--lista' in sys.argv:
        for k, f in sorted(claves.items()):
            print(f'{k}\t{", ".join(f)}')
    else:
        print(informe(avisos))
    print(f'SERVIDOR: {len(claves)} mensajes · {len({(a, c) for a, b, c in avisos if b == "dinámico"})} dinámicos · '
          f'{len({(a, c) for a, b, c in avisos if b != "dinámico"})} a pedazos')
