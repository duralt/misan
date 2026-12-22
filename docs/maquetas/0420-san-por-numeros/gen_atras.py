# Maqueta: «Nuevo san», pregunta 1, con «Atrás» junto a «Seguir» y nombres de ejemplo (tema claro). Todo inventado.
import pathlib, base64
from playwright.sync_api import sync_playwright
_FD = pathlib.Path('/home/claude/misan-c/admin/fuentes')
def _f(n): return 'data:font/ttf;base64,' + base64.b64encode((_FD / n).read_bytes()).decode()
OUT = pathlib.Path('/tmp/entrega/casillas')
c = dict(fondo='#F6F1EE', papel='#FFFBF8', linea='#E6D9D0', tinta='#241612', suave='#6E564C', tenue='#9C877C', rojo='#A8341F', barra='#8E2A1C')
ATRAS = '<svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#241612" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M19 12H5M11 6l-6 6 6 6"/></svg>'
FLECHA = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M19 12H5M11 6l-6 6 6 6"/></svg>'
CSS = f'''<style>
@font-face{{font-family:Fraunces;font-weight:600;src:url({_f('Fraunces-SemiBold.ttf')})}}
@font-face{{font-family:Plex;font-weight:400;src:url({_f('IBMPlexSans-Regular.ttf')})}}
@font-face{{font-family:Plex;font-weight:500;src:url({_f('IBMPlexSans-Medium.ttf')})}}
@font-face{{font-family:Plex;font-weight:600;src:url({_f('IBMPlexSans-SemiBold.ttf')})}}
*{{box-sizing:border-box;margin:0;padding:0}}
body{{position:relative;width:390px;height:844px;overflow:hidden;background:{c['fondo']};color:{c['tinta']};font-family:Plex,sans-serif;-webkit-font-smoothing:antialiased}}
.ser{{font-family:Fraunces,serif;font-weight:600;letter-spacing:-.01em}}
.chip{{display:inline-block;padding:9px 14px;border-radius:999px;border:1.5px solid {c['linea']};background:{c['papel']};font-size:15px;margin:0 8px 10px 0}}
</style>'''
def pantalla(n, titulo, ayuda, cuerpo, con_atras, listo, nota):
    cab = (f'<div style="height:47px;background:{c["barra"]}"></div>'
           f'<div style="display:flex;align-items:center;gap:22px;padding:16px 16px 0">{ATRAS}<div><div class="ser" style="font-size:21px">Nuevo san</div>'
           f'<div style="font-size:13px;font-weight:500;color:{c["suave"]};margin-top:1px">Se guarda solo</div></div></div>'
           f'<div style="padding:22px 16px 0"><div style="font-size:13.5px;font-weight:500;color:{c["suave"]}">Pregunta {n} de 8</div>'
           f'<div class="ser" style="font-size:25px;line-height:1.15;margin-top:12px">{titulo}</div>'
           f'<div style="font-size:16px;color:{c["suave"]};margin-top:8px">{ayuda}</div></div>')
    seguir = (f'background:{c["rojo"]};color:#fff' if listo else 'background:#E4DFDC;color:#9A948F')
    atras = (f'<div style="flex:0 0 116px;height:54px;border-radius:14px;border:1.5px solid {c["linea"]};background:{c["papel"]};display:flex;align-items:center;justify-content:center;gap:8px;font-weight:600;font-size:16px;color:{c["tinta"]}">{FLECHA}Atrás</div>' if con_atras else '')
    pie = (f'<div style="position:absolute;left:0;right:0;bottom:0;background:{c["papel"]};border-top:1px solid {c["linea"]};padding:12px 16px 30px">'
           + (f'<div style="text-align:center;font-size:14.5px;color:{c["suave"]};margin-bottom:10px">{nota}</div>' if nota else '')
           + f'<div style="display:flex;gap:10px">{atras}<div style="flex:1;height:54px;border-radius:14px;display:grid;place-items:center;font-weight:600;font-size:16.5px;{seguir}">Seguir</div></div></div>')
    return CSS + cab + cuerpo + pie
def campo(rotulo, valor, activo=True):
    cur = f'<i style="display:inline-block;width:2px;height:24px;background:{c["rojo"]};vertical-align:middle;margin-left:2px"></i>' if activo else ''
    return (f'<div style="margin:18px 16px 0;position:relative;border:2px solid {c["rojo"]};border-radius:16px;background:{c["papel"]};height:58px;display:flex;align-items:center;padding:0 16px;font-size:17px">'
            f'<span style="position:absolute;left:14px;top:-10px;background:{c["fondo"]};padding:0 5px;font-size:12.5px;color:{c["suave"]}">{rotulo}</span>{valor}{cur}</div>')
p1 = pantalla(1, '¿Cómo se llama tu san?', 'Así lo verá la gente que invites.',
              campo('Nombre del san', '') +
              f'<div style="margin:20px 16px 0;font-size:14px;font-weight:500;color:{c["suave"]}">Nombres sugeridos</div>'
              f'<div style="margin:10px 16px 0"><span class="chip">San de la oficina</span><span class="chip">San de diciembre</span><span class="chip">San de la familia</span><span class="chip">San del barrio</span></div>',
              False, False, 'Falta el nombre del san.')
p2 = pantalla(3, '¿De cuánto es la cuota de cada persona?', 'Lo que se paga en cada fecha.',
              campo('Cuota en RD$', '1,000') +
              f'<div style="margin:20px 16px 0;font-size:14px;font-weight:500;color:{c["suave"]}">Montos sugeridos</div>'
              f'<div style="margin:10px 16px 0"><span class="chip">RD$500</span><span class="chip">RD$1,000</span><span class="chip">RD$2,000</span><span class="chip">RD$5,000</span></div>'
              f'<div style="margin:16px 16px 0;padding:14px 16px;border-radius:16px;background:{c["papel"]};border:1px solid {c["linea"]}">'
              f'<div style="font-size:14px;font-weight:500;color:{c["suave"]}">Lo que llevas</div>'
              f'<div style="display:flex;justify-content:space-between;margin-top:8px;font-size:15.5px"><span style="color:{c["suave"]}">Nombre</span><span style="font-weight:500">San de la oficina</span></div>'
              f'<div style="display:flex;justify-content:space-between;margin-top:8px;padding-top:8px;border-top:1px solid {c["linea"]};font-size:15.5px"><span style="color:{c["suave"]}">Todos llevan</span><span style="font-weight:500">Lo mismo</span></div></div>',
              True, True, '')

def simple(barra_titulo, cuerpo):
    return (CSS + f'<div style="height:47px;background:{c["barra"]}"></div>'
            f'<div style="display:flex;align-items:center;gap:22px;padding:18px 16px 0">{ATRAS}<div class="ser" style="font-size:21px">{barra_titulo}</div></div>' + cuerpo)
CHEV = f'<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="{c["tenue"]}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 6l6 6-6 6"/></svg>'
def fila(t, s, ultimo=False):
    b = '' if ultimo else f'border-bottom:1px solid {c["linea"]};'
    return (f'<div style="display:flex;align-items:center;justify-content:space-between;padding:15px 16px;{b}"><div><div style="font-size:16.5px;font-weight:500">{t}</div>'
            f'<div style="font-size:14.5px;color:{c["suave"]};margin-top:2px">{s}</div></div>{CHEV}</div>')
def enlace(t): return f'<div style="margin:14px 16px 0;font-size:15.5px;font-weight:600;color:{c["rojo"]}">{t}</div>'
def rotulo(t): return f'<div style="margin:30px 16px 0;font-size:14px;font-weight:500;color:{c["suave"]}">{t}</div>'
filas = [('Nombre', 'Números', 'Teléfono', 'Fecha de cobro'), ('Ana Méndez', '1', '809-555-0101', '15 ene'), ('Luis Peña', '2', '829-555-0102', '30 ene'), ('Carla Ruiz', '1', '849-555-0103', '15 feb')]
def tabla():
    h = f'<div style="margin:10px 16px 0;border:1px solid {c["linea"]};border-radius:12px;overflow:hidden;background:{c["papel"]};font-size:13px">'
    for i, f_ in enumerate(filas):
        est = f'background:#EFE6E0;font-weight:600;color:{c["suave"]}' if i == 0 else ''
        bt = '' if i == 0 else f'border-top:1px solid {c["linea"]};'
        h += f'<div style="display:grid;grid-template-columns:1.2fr .85fr 1.35fr .95fr;{bt}{est}">'
        for j, v in enumerate(f_):
            bl = '' if j == 0 else f'border-left:1px solid {c["linea"]};'
            h += f'<div style="padding:9px 8px;{bl}{"line-height:1.25;display:flex;align-items:center" if i == 0 else "white-space:nowrap"};overflow:hidden">{v}</div>'
        h += '</div>'
    return h + '</div>'
p3 = simple('Nuevo san',
    f'<div style="padding:26px 16px 0"><div class="ser" style="font-size:25px;line-height:1.15">¿Ya tienes tu lista en Excel?</div></div>'
    f'<div style="margin:18px 16px 0;border:1px solid {c["linea"]};border-radius:16px;background:{c["papel"]};overflow:hidden">'
    + fila('Sí, la subo ahora', 'Subes el archivo con tu lista') + fila('Todavía no: descargar la plantilla', 'Un archivo de ejemplo para llenar', True) + '</div>'
    + enlace('Pegar desde Excel') + rotulo('Así debe verse tu lista') + tabla()
    + f'<div style="margin:12px 16px 0;font-size:14.5px;line-height:1.45;color:{c["suave"]}">Una fila por persona. La primera fila lleva los títulos.</div>')
def paso(n, t, s, actual=False, ultimo=False):
    circ = (f'background:{c["rojo"]};color:#fff' if actual else f'background:{c["papel"]};color:{c["suave"]};border:1.5px solid {c["linea"]}')
    raya = '' if ultimo else f'<div style="position:absolute;left:14px;top:32px;bottom:-4px;width:1.5px;background:{c["linea"]}"></div>'
    return (f'<div style="position:relative;display:flex;gap:14px;padding-bottom:{0 if ultimo else 20}px">{raya}'
            f'<div style="flex:0 0 30px;height:30px;border-radius:50%;display:grid;place-items:center;font-weight:600;font-size:14.5px;{circ}">{n}</div>'
            f'<div style="padding-top:3px"><div style="font-size:16.5px;font-weight:{600 if actual else 500}">{t}</div><div style="font-size:14.5px;color:{c["suave"]};margin-top:2px">{s}</div></div></div>')
p4 = simple('Pasar tu san a MiSan',
    f'<div style="padding:22px 16px 0;font-size:16.5px;line-height:1.45;color:{c["suave"]}">Sube la lista de tu san que ya empezó. Después te pregunto lo que falte.</div>'
    f'<div style="margin:18px 16px 0;height:54px;border-radius:14px;background:{c["rojo"]};color:#fff;display:grid;place-items:center;font-weight:600;font-size:16.5px">Elegir mi archivo</div>'
    + enlace('¿Todavía no la tienes? Descargar la plantilla') + enlace('Pegar desde Excel') + rotulo('Así pasas tu san')
    + '<div style="margin:14px 16px 0">' + paso(1, 'Subes tu lista', 'En Excel o CSV. También la puedes pegar.', True)
    + paso(2, 'Marcas hasta dónde va', 'Tocas la última entrega que ya se hizo.') + paso(3, 'Dices quién quedó debiendo', 'Los demás quedan al día.', False, True) + '</div>'
    + f'<div style="margin:22px 16px 0;padding-top:14px;border-top:1px solid {c["linea"]};font-size:14.5px;line-height:1.45;color:{c["suave"]}">No le mandamos ningún mensaje a nadie por lo de antes.</div>')
with sync_playwright() as p:
    b = p.chromium.launch()
    for nombre, html in (('Nuevo san 1 Nombres sugeridos', p1), ('Nuevo san 2 Con Atras y lo que llevas', p2), ('Nuevo san 3 Lista en Excel', p3), ('Nuevo san 4 Pasar tu san', p4)):
        pg = b.new_page(viewport={'width': 390, 'height': 844}, device_scale_factor=3)
        pg.set_content('<!doctype html><meta charset="utf-8">' + html); pg.evaluate('document.fonts.ready'); pg.wait_for_timeout(300)
        pg.screenshot(path=str(OUT / f'{nombre}.png'))
    b.close()
print('listo')
