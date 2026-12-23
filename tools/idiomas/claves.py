#!/usr/bin/env python3
"""Escribe `claves.json`: todos los textos que se traducen, los de la app (`lib/`) y los que manda la base.

    python3 tools/idiomas/claves.py
"""
import json
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import dart_textos as dt  # noqa: E402
import servidor  # noqa: E402

SALIDA = pathlib.Path(__file__).resolve().parent / 'claves.json'
# Palabras que la base mete como VALOR dentro de un mensaje (`{1}` = «aceptó»): `trServidor` las traduce si son clave.
EXTRAS = pathlib.Path(__file__).resolve().parent / 'extras.json'
_VALOR = re.compile(r'\{\w+\}')


def valores(clave):
    """Los `{valores}` de un texto."""
    return set(_VALOR.findall(clave))


def neutra(clave):
    """Sin letras fuera de los valores (`{a} · {b}`): se queda igual en los tres idiomas."""
    return not dt.LETRA.search(_VALOR.sub('', clave))


def con_contexto(clave):
    """`día|mar`: la palabra «mar» cuando es un día. Solo se traduce lo que va después de la barra."""
    return bool(re.match(r'\w+\|', clave))


def de_archivo(ar):
    """Los textos traducibles de un archivo de Dart, tal como los ve la app en marcha."""
    for g in ar.grupos:
        if g.decision == 'tabla':
            for fila in dt.valor(g, ar.src).splitlines():
                partes = fila.split('|')
                if len(partes) >= g.columna and partes[g.columna - 1].strip():
                    yield partes[g.columna - 1]
        elif g.decision in ('ya', 'clave'):
            # con contexto (`trx`): `día|mar`
            yield (f'{g.con}|' if g.con else '') + dt.valor(g, ar.src)
        elif g.decision == 'mostrar':
            # como las del servidor: `trServidor` las reconoce por plantilla
            yield dt.valor(g, ar.src, range(sum(1 for p in g.partes if p.expr)))


def novedades():
    """Las líneas de `novedades/<versión de pubspec>.json`: la tarjeta «Hay una versión nueva» las muestra con `tr`."""
    raiz = pathlib.Path(__file__).resolve().parents[2]
    m = re.search(r'^version:\s*([0-9.]+)', (raiz / 'pubspec.yaml').read_text(encoding='utf-8'), re.M)
    f = raiz / 'novedades' / f'{m.group(1)}.json' if m else None
    if not f or not f.exists():
        return []
    d = json.loads(f.read_text(encoding='utf-8'))
    return [t for t in d.get('nuevo', []) + d.get('arreglado', []) if isinstance(t, str) and t.strip()]


def reunir(archivos=None, mensajes=None):
    """La lista ordenada de `{"clave", "donde", "origen"[, "neutra"]}`."""
    todas = {}
    for ar in archivos if archivos is not None else [dt.leer(p) for p in dt.archivos_de_lib()]:
        for k in de_archivo(ar):
            d = todas.setdefault(k, {'clave': k, 'donde': [], 'origen': 'app'})
            if ar.ruta not in d['donde']:
                d['donde'].append(ar.ruta)
    for k, funciones in (servidor.todo()[0] if mensajes is None else mensajes).items():
        d = todas.setdefault(k, {'clave': k, 'donde': [], 'origen': 'servidor'})
        d['donde'] += [f'supabase:{f}' for f in funciones]
    if archivos is None and mensajes is None and EXTRAS.exists():
        for x in json.loads(EXTRAS.read_text(encoding='utf-8')):
            d = todas.setdefault(x['clave'], {'clave': x['clave'], 'donde': [], 'origen': 'servidor'})
            d['donde'].append(f"extras:{x.get('de', '')}")
    if archivos is None and mensajes is None:
        for k in novedades():
            d = todas.setdefault(k, {'clave': k, 'donde': [], 'origen': 'app'})
            d['donde'].append('novedades')
    for d in todas.values():
        d['donde'].sort()
        if neutra(d['clave']):
            d['neutra'] = True
    return [todas[k] for k in sorted(todas)]


def main():
    lista = reunir()
    filas = ',\n'.join(json.dumps(d, ensure_ascii=False) for d in lista)
    SALIDA.write_text(f'[\n{filas}\n]\n', encoding='utf-8')
    app = sum(d['origen'] == 'app' for d in lista)
    print(f"CLAVES: {len(lista)} · app: {app} · servidor: {len(lista) - app} · con contexto: "
          f"{sum(con_contexto(d['clave']) for d in lista)} · neutras: {sum('neutra' in d for d in lista)}")
    return 0


if __name__ == '__main__':
    sys.exit(main())
