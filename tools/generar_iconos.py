"""Genera los íconos de la web dibujando la marca de MiSan desde cero (sin partir de un PNG).

Uso: python3 tools/generar_iconos.py
Crea web/icons/normal/ y web/icons/navidad/, cada uno con la marca a 1024 px y los
tamaños que usa la web. La geometría es la misma de lib/widgets/marca.dart (rejilla de 192).
"""
import math
import os
from PIL import Image, ImageDraw

# Flamboyán, la marca (ver DESIGN.md): cuadro #7A2416; el fondo a sangre es el degradado de la banda.
FONDO = (0x7A, 0x24, 0x16, 255)
BANDA_DE = (0x8E, 0x2A, 0x1B)
BANDA_A = (0xB8, 0x3A, 0x22)
ASIENTO = (255, 255, 255, 255)
ACENTO = (0xF2, 0xB3, 0x3D, 255)
CONTORNO = (0xF3, 0xB9, 0xA6, 255)
CARMIN = (0xE5, 0x48, 0x3A, 255)
SOMBRA = (0xBE, 0x27, 0x19, 255)
BLANCO = (255, 255, 255, 255)

SUPER = 2  # sobremuestreo para bordes limpios


def bezier3(p0, p1, p2, p3, n=24):
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        pts.append((u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0],
                    u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1]))
    return pts


def bezier2(p0, p1, p2, n=24):
    return [((1 - i / n) ** 2 * p0[0] + 2 * (1 - i / n) * (i / n) * p1[0] + (i / n) ** 2 * p2[0],
             (1 - i / n) ** 2 * p0[1] + 2 * (1 - i / n) * (i / n) * p1[1] + (i / n) ** 2 * p2[1]) for i in range(n + 1)]


def gorrito(d, k, ox=0.0, oy=0.0, esc=1.0):
    """Gorrito de Santa sobre la esquina superior derecha del cuadro (rejilla de 192).

    Geometria en fracciones del lado s: ala blanca de 0.46s x 0.11s centrada en (0.86s, 0.12s) y girada
    22 grados con el reloj; copa carmin que sube y se dobla a la derecha; pliegue #7E1B2E; pompon r 0.06s.
    (ox, oy, esc) mueven y escalan el cuadro dentro del lienzo, en px de la rejilla.
    """
    s = 192.0

    def P(fx, fy):
        return ((ox + fx * s * esc) * k, (oy + fy * s * esc) * k)

    copa = ([P(.72, .03)] + bezier3(P(.72, .03), P(.72, -.20), P(.85, -.26), P(.97, -.19))
            + bezier2(P(.97, -.19), P(1.03, -.14), P(1.02, -.06))
            + bezier2(P(1.02, -.06), P(1.04, .03), P(1.035, .125)))
    d.polygon(copa, fill=CARMIN)
    # Borde blanco: rojo sobre rojo se pierde, el borde separa el gorro del fondo.
    d.line(copa + [copa[0]], fill=BLANCO, width=max(1, round(0.012 * s * esc * k)), joint='curve')
    ang = math.radians(22)

    def rot(x, y):  # x, y en fracciones de s, relativos al centro del ala
        return P(.86 + x * math.cos(ang) - y * math.sin(ang), .12 + x * math.sin(ang) + y * math.cos(ang))

    d.polygon([rot(-.17, -.085), rot(.17, -.085), rot(.17, -.05), rot(-.17, -.05)], fill=SOMBRA)
    w, h, r = .23, .055, .055
    borde = []
    for cx, cy, a0 in ((w - r, -h + r, -90), (w - r, h - r, 0), (-w + r, h - r, 90), (-w + r, -h + r, 180)):
        for i in range(13):
            a = math.radians(a0 + 90 * i / 12)
            borde.append(rot(cx + r * math.cos(a), cy + r * math.sin(a)))
    d.polygon(borde, fill=BLANCO)
    cx, cy = P(1.02, -.06)
    rr = .06 * s * esc * k
    d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=BLANCO)


def ronda(dc, k, ox, oy, esc):
    for i in range(10):
        a = -math.pi / 2 + i * 2 * math.pi / 10
        cx = (ox + (96 + 58 * math.cos(a)) * esc) * k
        cy = (oy + (96 + 58 * math.sin(a)) * esc) * k
        mitad = 13 * k * esc
        caja = [cx - mitad, cy - mitad, cx + mitad, cy + mitad]
        if i < 5:
            dc.rounded_rectangle(caja, radius=6 * k * esc, fill=ASIENTO)
        elif i == 5:
            dc.rounded_rectangle(caja, radius=6 * k * esc, fill=ACENTO)
        else:
            aj = 2.5 * k * esc
            dc.rounded_rectangle([caja[0] + aj, caja[1] + aj, caja[2] - aj, caja[3] - aj],
                                 radius=3.5 * k * esc, outline=CONTORNO, width=max(1, round(5 * k * esc)))


def degradado(S):
    """Diagonal de arriba a la izquierda (#8E2A1B) a abajo a la derecha (#B83A22)."""
    im = Image.new('RGBA', (S, S))
    px = im.load()
    for y in range(S):
        for x in range(S):
            t = (x + y) / (2 * (S - 1))
            px[x, y] = tuple(round(BANDA_DE[i] + (BANDA_A[i] - BANDA_DE[i]) * t) for i in range(3)) + (255,)
    return im


def marca(tam, redondo, navidad, escala=1.0):
    """Dibuja la marca en un lienzo de tam px.

    redondo: el cuadro redondeado visible (ícono normal). Si no, el fondo va a sangre (maskable) y
    todo el contenido queda dentro del 80 % central.
    En navidad el gorrito sale del cuadro: el cuadro se achica para que cuadro + gorrito
    entren completos en el lienzo (y, en maskable, en el área segura).
    """
    S = tam * SUPER
    k = S / 192
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    if not redondo:
        im = degradado(S)
    d = ImageDraw.Draw(im)
    if navidad:
        # Extensión de cuadro + gorrito, en fracciones del lado: x de 0 a 1.09, y de -0.27 a 1.
        ancho, alto, x0, y0 = 1.09, 1.27, 0.0, -0.27
    else:
        ancho, alto, x0, y0 = 1.0, 1.0, 0.0, 0.0
    # Cajon disponible: todo el lienzo (margen 3 %) o el 80 % central (maskable) por 'escala'.
    caja = 192 * ((0.96 if navidad else 1.0) if redondo else 0.80)
    esc = caja / (192 * max(ancho, alto))
    ox = (S / k - ancho * 192 * esc) / 2 - x0 * 192 * esc
    oy = (S / k - alto * 192 * esc) / 2 - y0 * 192 * esc
    if redondo:
        d.rounded_rectangle([ox * k, oy * k, (ox + 192 * esc) * k, (oy + 192 * esc) * k],
                            radius=192 * esc * k * 10 / 44, fill=FONDO)
    ronda(d, k, ox, oy, esc)
    if navidad:
        gorrito(d, k, ox, oy, esc)
    return im.resize((tam, tam), Image.LANCZOS)


def juego(carpeta, navidad):
    os.makedirs(carpeta, exist_ok=True)
    marca(1024, True, navidad).save(os.path.join(carpeta, 'marca-1024.png'))
    marca(512, True, navidad).save(os.path.join(carpeta, 'Icon-512.png'))
    marca(192, True, navidad).save(os.path.join(carpeta, 'Icon-192.png'))
    marca(48, True, navidad).save(os.path.join(carpeta, 'favicon.png'))
    # Maskable: fondo a sangre y contenido dentro del 80 % central (margen de seguridad del 20 %).
    marca(512, False, navidad).convert('RGB').save(os.path.join(carpeta, 'Icon-maskable-512.png'))
    marca(192, False, navidad).convert('RGB').save(os.path.join(carpeta, 'Icon-maskable-192.png'))
    marca(180, False, navidad).convert('RGB').save(os.path.join(carpeta, 'apple-touch-icon.png'))


if __name__ == '__main__':
    raiz = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'web')
    juego(os.path.join(raiz, 'icons', 'normal'), False)
    juego(os.path.join(raiz, 'icons', 'navidad'), True)
