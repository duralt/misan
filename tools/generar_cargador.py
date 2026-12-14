#!/usr/bin/env python3
"""Regenera el nombre «MiSan» y el lema del cargador de web/index.html como contornos SVG (sin bajar fuentes).

Uso: python3 tools/generar_cargador.py   (desde la raíz del repo; necesita fontTools y, para el kerning, uharfbuzz)

Lee `lemaMiSan` de lib/tema.dart y dibuja con las mismas fuentes y medidas que el splash de Flutter
(lib/pantallas/bienvenida.dart, BloqueMarca):
  - «MiSan»: Fraunces 600, 44 px, altura de línea natural de la fuente (hhea ascent + descent), blanco.
  - lema: IBM Plex Sans 400, 18 px, altura 1.35, color sobreBandaSuave (#FBE3D6).
Las fuentes son las de assets/fonts (si faltan, bájalas de github.com/google/fonts solo para generar).
Reescribe lo que hay entre <!-- CARGADOR:INICIO --> y <!-- CARGADOR:FIN --> y el atributo data-lema.
"""
import re
import sys
from pathlib import Path

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

RAIZ = Path(__file__).resolve().parent.parent
INDEX = RAIZ / 'web' / 'index.html'


def lema():
    t = (RAIZ / 'lib' / 'tema.dart').read_text(encoding='utf-8')
    m = re.search(r"const String lemaMiSan = '([^']*)';", t)
    if not m:
        sys.exit('No encontré lemaMiSan en lib/tema.dart')
    return m.group(1)


def avances(fuente, texto):
    """[(glifo, avance_x, desplazamiento_x)] con kerning si hay uharfbuzz."""
    try:
        import uharfbuzz as hb
        blob = hb.Blob.from_file_path(str(fuente))
        f = hb.Font(hb.Face(blob))
        b = hb.Buffer()
        b.add_str(texto)
        b.guess_segment_properties()
        hb.shape(f, b, {'kern': True, 'liga': True})
        orden = TTFont(str(fuente)).getGlyphOrder()
        return [(orden[i.codepoint], p.x_advance, p.x_offset) for i, p in zip(b.glyph_infos, b.glyph_positions)]
    except ImportError:
        print('Aviso: sin uharfbuzz, sin kerning', file=sys.stderr)
        t = TTFont(str(fuente))
        cmap = t.getBestCmap()
        return [(cmap[ord(c)], t['hmtx'][cmap[ord(c)]][0], 0) for c in texto]


def contorno(fuente, texto, tam, alto_linea, color, clase):
    """Un <svg> con el texto como trazos. alto_linea=None usa ascent+descent de hhea (Flutter sin `height`)."""
    t = TTFont(str(fuente))
    upm = t['head'].unitsPerEm
    asc, desc = t['hhea'].ascent, -t['hhea'].descent
    s = tam / upm
    natural = (asc + desc) * s
    alto = alto_linea if alto_linea else natural
    base = (alto - natural) / 2 + asc * s  # Flutter reparte el exceso de altura mitad arriba, mitad abajo
    gs = t.getGlyphSet()
    x = 0.0
    partes = []
    for nombre, av, off in avances(fuente, texto):
        pen = SVGPathPen(gs, ntos=lambda v: ('%.2f' % v).rstrip('0').rstrip('.'))
        tp = TransformPen(pen, (s, 0, 0, -s, x + off * s, base))
        gs[nombre].draw(tp)
        d = pen.getCommands()
        if d:
            partes.append(d)
        x += av * s
    return (f'<svg class="{clase}" viewBox="0 0 {x:.2f} {alto:.2f}" width="{x:.2f}" height="{alto:.2f}" '
            f'aria-hidden="true" focusable="false" data-texto="{texto.replace(chr(34), "&quot;")}"><path fill="{color}" d="{" ".join(partes)}"/></svg>')


def main():
    texto = lema()
    fr = RAIZ / 'assets' / 'fonts' / 'Fraunces-SemiBold.ttf'
    px = RAIZ / 'assets' / 'fonts' / 'IBMPlexSans-Regular.ttf'
    palabra = contorno(fr, 'MiSan', 44, None, '#fff', 'palabra')
    eslogan = contorno(px, texto, 18, 18 * 1.35, '#FBE3D6', 'lema')
    bloque = ('<!-- CARGADOR:INICIO (lo escribe tools/generar_cargador.py) -->\n'
              f'    {palabra}\n    {eslogan}\n    <!-- CARGADOR:FIN -->')
    h = INDEX.read_text(encoding='utf-8')
    h, n = re.subn(r'<!-- CARGADOR:INICIO.*?<!-- CARGADOR:FIN -->', lambda m: bloque, h, flags=re.S)
    if n != 1:
        sys.exit('Faltan las marcas CARGADOR:INICIO / CARGADOR:FIN en web/index.html')
    h = re.sub(r'(<div id="cargador"[^>]*?) data-lema="[^"]*"', r'\1', h)
    h = re.sub(r'(<div id="cargador")', lambda m: m.group(1) + ' data-lema="' + texto.replace('"', '&quot;') + '"', h, count=1)
    INDEX.write_text(h, encoding='utf-8')
    print('Listo: web/index.html con «MiSan» y el lema «%s».' % texto)


if __name__ == '__main__':
    main()
