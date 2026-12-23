#!/usr/bin/env python3
"""Compara los textos de la app y de la base con `assets/idiomas/en.json` y `fr.json`.

    python3 tools/idiomas/comprobar.py             # resumen y ejemplos
    python3 tools/idiomas/comprobar.py --estricto  # sale con 1 si falta algo o si cambian los {valores}
"""
import json
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import claves as cl  # noqa: E402
import dart_textos as dt  # noqa: E402

IDIOMAS = ('en', 'fr')
EJEMPLOS = 30


def leer_catalogo(ruta):
    """El catálogo, o vacío si todavía no existe."""
    if not ruta.exists():
        return {}
    d = json.loads(ruta.read_text(encoding='utf-8'))
    if not isinstance(d, dict) or not all(isinstance(v, str) for v in d.values()):
        raise SystemExit(f'{ruta}: tiene que ser un objeto plano «español» → «traducción»')
    return d


def comparar(lista, catalogos):
    """({idioma: faltan}, valores distintos, sobran)."""
    todas = {d['clave'] for d in lista}
    pedidas = [d['clave'] for d in lista if not d.get('neutra')]
    faltan, distintos, sobran = {}, [], []
    for i, cat in catalogos.items():
        faltan[i] = [k for k in pedidas if not cat.get(k, '').strip()]
        for k, v in cat.items():
            if k not in todas:
                sobran.append((i, k))
            elif v.strip() and cl.valores(k) != cl.valores(v):
                distintos.append((i, k, v))
    return faltan, distintos, sobran


def main(args=None):
    args = sys.argv[1:] if args is None else args
    lista = cl.reunir()
    catalogos = {i: leer_catalogo(dt.RAIZ / 'assets' / 'idiomas' / f'{i}.json') for i in IDIOMAS}
    faltan, distintos, sobran = comparar(lista, catalogos)
    print(f"IDIOMAS: {len(lista)} claves · faltan en: {len(faltan['en'])} · faltan fr: {len(faltan['fr'])} · "
          f'valores distintos: {len(distintos)} · sobran: {len(sobran)}')
    for titulo, filas in ((f'Faltan en {i}', [repr(k) for k in faltan[i]]) for i in IDIOMAS):
        _mostrar(titulo, filas)
    _mostrar('Valores distintos', [f'{i}: {k!r} → {v!r}' for i, k, v in distintos])
    _mostrar('Sobran', [f'{i}: {k!r}' for i, k in sobran])
    mal = any(faltan.values()) or distintos
    return 1 if '--estricto' in args and mal else 0


def _mostrar(titulo, filas):
    if not filas:
        return
    print(f'\n{titulo} ({len(filas)}):')
    for f in filas[:EJEMPLOS]:
        print(f'  {f}')
    if len(filas) > EJEMPLOS:
        print(f'  … y {len(filas) - EJEMPLOS} más')


if __name__ == '__main__':
    sys.exit(main())
