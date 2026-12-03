"""Genera los íconos de la web dibujando la marca de MiSan desde cero (sin partir de un PNG).

Uso: python3 tools/generar_iconos.py
Crea web/icons/normal/ y web/icons/navidad/, cada uno con la marca a 1024 px y los
tamaños que usa la web. La geometría es la misma de lib/widgets/marca.dart (rejilla de 192).
"""
import math
import os
from PIL import Image, ImageDraw

FONDO = (0x17, 0x50, 0x6B, 255)
ASIENTO = (255, 255, 255, 255)
ACENTO = (0xD9, 0x77, 0x57, 255)
CONTORNO = (0xCF, 0xE3, 0xEC, 255)
CARMIN = (0xA4, 0x24, 0x3B, 255)
SOMBRA = (0x7E, 0x1B, 0x2E, 255)
BLANCO = (255, 255, 255, 255)

SUPER = 2  # sobremuestreo para bordes limpios


def bezier(p0, p1, p2, n=24):
    pts = []
    for i in range(n + 1):
        t = i / n
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        pts.append((x, y))
    return pts


def gorrito(d, k):
    """Gorrito de Santa inclinado 20 grados en la esquina superior derecha (rejilla de 192)."""
    ang = math.radians(20)
    esc = 0.74

    def tf(p):
        x, y = p[0] * esc, p[1] * esc
        xr = x * math.cos(ang) - y * math.sin(ang)
        yr = x * math.sin(ang) + y * math.cos(ang)
        return ((166 + xr) * k, (48 + yr) * k)

    cuerpo = [(-23, -6)] + bezier((-23, -6), (-21, -33), (12, -39)) + bezier((12, -39), (27, -31), (23, -6)) + [(-23, -6)]
    d.polygon([tf(p) for p in cuerpo], fill=CARMIN)
    d.polygon([tf(p) for p in [(-22.5, -9), (22.5, -9), (22.5, -5), (-22.5, -5)]], fill=SOMBRA)
    # Borde blanco: rectángulo redondeado (radio 7) girado.
    borde = []
    x0, y0, x1, y1, r = -25, -8, 25, 6, 7
    for cx, cy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for i in range(13):
            a = math.radians(a0 + 90 * i / 12)
            borde.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    d.polygon([tf(p) for p in borde], fill=BLANCO)
    cx, cy = tf((12, -41))
    rr = 7 * esc * k
    d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=BLANCO)


def marca(tam, redondo, navidad, escala=1.0):
    """Dibuja la marca en un cuadro de tam px. escala < 1 deja margen (para maskable)."""
    S = tam * SUPER
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if redondo:
        d.rounded_rectangle([0, 0, S - 1, S - 1], radius=S * 10 / 44, fill=FONDO)
    else:
        d.rectangle([0, 0, S, S], fill=FONDO)
    # El contenido (ronda y gorrito) se escala alrededor del centro.
    capa = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    dc = ImageDraw.Draw(capa)
    k = S / 192
    for i in range(10):
        a = -math.pi / 2 + i * 2 * math.pi / 10
        cx = (96 + 58 * math.cos(a)) * k
        cy = (96 + 58 * math.sin(a)) * k
        mitad = 13 * k
        caja = [cx - mitad, cy - mitad, cx + mitad, cy + mitad]
        if i < 5:
            dc.rounded_rectangle(caja, radius=6 * k, fill=ASIENTO)
        elif i == 5:
            dc.rounded_rectangle(caja, radius=6 * k, fill=ACENTO)
        else:
            ajuste = 2.5 * k
            dc.rounded_rectangle([caja[0] + ajuste, caja[1] + ajuste, caja[2] - ajuste, caja[3] - ajuste],
                                 radius=3.5 * k, outline=CONTORNO, width=round(5 * k))
    if navidad:
        gorrito(dc, k)
    if escala != 1.0:
        n = round(S * escala)
        capa = capa.resize((n, n), Image.LANCZOS)
        centro = Image.new('RGBA', (S, S), (0, 0, 0, 0))
        centro.paste(capa, ((S - n) // 2, (S - n) // 2))
        capa = centro
    im.alpha_composite(capa)
    return im.resize((tam, tam), Image.LANCZOS)


def juego(carpeta, navidad):
    os.makedirs(carpeta, exist_ok=True)
    marca(1024, True, navidad).save(os.path.join(carpeta, 'marca-1024.png'))
    marca(512, True, navidad).save(os.path.join(carpeta, 'Icon-512.png'))
    marca(192, True, navidad).save(os.path.join(carpeta, 'Icon-192.png'))
    marca(48, True, navidad).save(os.path.join(carpeta, 'favicon.png'))
    # Maskable: fondo a sangre y contenido dentro del 80 % central (margen de seguridad del 20 %).
    marca(512, False, navidad, 0.72).convert('RGB').save(os.path.join(carpeta, 'Icon-maskable-512.png'))
    marca(192, False, navidad, 0.72).convert('RGB').save(os.path.join(carpeta, 'Icon-maskable-192.png'))
    marca(180, False, navidad, 0.8).convert('RGB').save(os.path.join(carpeta, 'apple-touch-icon.png'))


if __name__ == '__main__':
    raiz = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'web')
    juego(os.path.join(raiz, 'icons', 'normal'), False)
    juego(os.path.join(raiz, 'icons', 'navidad'), True)
