# Maquetas «Unirme con un código»: hoy y con casillas (tema claro, como la app). Código inventado.
import pathlib, base64
from playwright.sync_api import sync_playwright
_FD = pathlib.Path('/home/claude/misan-c/admin/fuentes')
def _f(n): return 'data:font/ttf;base64,' + base64.b64encode((_FD / n).read_bytes()).decode()
OUT = pathlib.Path('/tmp/entrega/casillas')
c = dict(fondo='#F6F1EE', papel='#FFFBF8', linea='#E6D9D0', tinta='#241612', suave='#6E564C', tenue='#9C877C', rojo='#A8341F', barra='#8E2A1C', punto='#D9C9BF')
ATRAS = '<svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#241612" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M19 12H5M11 6l-6 6 6 6"/></svg>'
CSS = f'''<style>
@font-face{{font-family:Fraunces;font-weight:600;src:url({_f('Fraunces-SemiBold.ttf')})}}
@font-face{{font-family:Plex;font-weight:400;src:url({_f('IBMPlexSans-Regular.ttf')})}}
@font-face{{font-family:Plex;font-weight:500;src:url({_f('IBMPlexSans-Medium.ttf')})}}
@font-face{{font-family:Plex;font-weight:600;src:url({_f('IBMPlexSans-SemiBold.ttf')})}}
*{{box-sizing:border-box;margin:0;padding:0}}
body{{position:relative;width:390px;height:844px;overflow:hidden;background:{c['fondo']};color:{c['tinta']};font-family:Plex,sans-serif;-webkit-font-smoothing:antialiased}}
.ser{{font-family:Fraunces,serif;font-weight:600;letter-spacing:-.01em}}
.boton{{position:absolute;left:16px;right:16px;bottom:30px;height:54px;border-radius:14px;font-weight:600;font-size:16.5px;display:grid;place-items:center}}
.marca{{position:absolute;left:0;right:0;top:0;padding:8px 14px;font-size:12px;font-weight:600;letter-spacing:.06em;color:#fff;background:{c['tinta']};text-align:center}}
</style>'''
def base(rotulo, cuerpo, activo):
    boton = (f'<div class="boton" style="background:{c["rojo"]};color:#fff">Buscar invitación</div>' if activo
             else f'<div class="boton" style="background:#E4DFDC;color:#9A948F">Buscar invitación</div>')
    return (CSS + f'<div style="height:47px;background:{c["barra"]}"></div>'
            f'<div style="padding:18px 16px 0">{ATRAS}</div>'
            f'<div style="padding:18px 16px 0"><div class="ser" style="font-size:29px;line-height:1.12">Unirme con un código</div>'
            f'<div style="font-size:16px;color:{c["suave"]};margin-top:10px;line-height:1.42">{{detalle}}</div></div>'
            + cuerpo + boton +
            f'<div style="position:absolute;left:0;right:0;bottom:96px;text-align:center;font-size:12.5px;font-weight:600;letter-spacing:.08em;color:{c["tenue"]}">{rotulo}</div>')
def hoy():
    cuerpo = (f'<div style="margin:22px 16px 0;position:relative;border:2px solid {c["rojo"]};border-radius:16px;background:{c["papel"]};height:58px">'
              f'<span style="position:absolute;left:14px;top:-10px;background:{c["fondo"]};padding:0 5px;font-size:12.5px;color:{c["suave"]}">Código o enlace</span>'
              f'<i style="position:absolute;left:16px;top:16px;width:2px;height:24px;background:{c["rojo"]}"></i></div>')
    return base('COMO ESTÁ HOY', cuerpo, False).replace('{detalle}', 'Pega el código del san, tu código personal o el enlace que te mandaron.')
def casillas(escrito):
    def celda(i):
        if i < len(escrito):
            return f'<span class="ser" style="width:30px;text-align:center;font-family:Plex;font-weight:600;font-size:26px;letter-spacing:0">{escrito[i]}</span>'
        g = 10 if i == len(escrito) else 8
        col = c['rojo'] if i == len(escrito) else c['punto']
        return f'<span style="width:30px;display:grid;place-items:center"><i style="width:{g}px;height:{g}px;border-radius:50%;background:{col}"></i></span>'
    fila = ''.join(celda(i) for i in range(4)) + f'<span style="width:22px;text-align:center;color:{c["tenue"]};font-size:22px">–</span>' + ''.join(celda(i) for i in range(4, 8))
    cuerpo = (f'<div style="margin:22px 16px 0;font-size:14px;font-weight:500;color:{c["suave"]}">Código</div>'
              f'<div style="margin:6px 16px 0;border:2px solid {c["rojo"]};border-radius:16px;background:{c["papel"]};height:66px;display:flex;align-items:center;justify-content:center">{fila}</div>'
              f'<div style="margin:16px 18px 0;font-size:15.5px;font-weight:600;color:{c["rojo"]}">Pegar el código o el enlace</div>'
              f'<div style="margin:22px 18px 0;font-size:14.5px;color:{c["tenue"]};line-height:1.45">Si te mandaron un enlace, tócalo: abre tu invitación directo.</div>')
    return base('CON CASILLAS' + (' · ESCRIBIENDO' if escrito else ''), cuerpo, len(escrito) == 8).replace('{detalle}', 'Escribe el código de 8 letras y números que te mandaron, o pega el enlace.')
with sync_playwright() as p:
    b = p.chromium.launch()
    for nombre, html in (('Unirme 1 Como esta hoy', hoy()), ('Unirme 2 Con casillas', casillas('')), ('Unirme 3 Con casillas escribiendo', casillas('K7M2Q'))):
        pg = b.new_page(viewport={'width': 390, 'height': 844}, device_scale_factor=3)
        pg.set_content('<!doctype html><meta charset="utf-8">' + html); pg.evaluate('document.fonts.ready'); pg.wait_for_timeout(300)
        pg.screenshot(path=str(OUT / f'{nombre}.png'))
    b.close()
print('listo')
