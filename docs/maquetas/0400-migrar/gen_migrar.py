# Maquetas «Migrar un san» (oscuro, como la app). Todo INVENTADO: nombres, fechas y montos.
import pathlib, sys
from playwright.sync_api import sync_playwright
import base64
_FD = pathlib.Path('/home/claude/misan-c/admin/fuentes')
def _f(n): return 'data:font/ttf;base64,' + base64.b64encode((_FD / n).read_bytes()).decode()
OUT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '/tmp/entrega/migrar'); OUT.mkdir(parents=True, exist_ok=True)
c = dict(fondo='#17100E', carta='#221714', alza='#2D1F1B', linea='#3A2A25', tinta='#F5ECE6', suave='#BBA79D', tenue='#8C776D',
         oro='#F2B33D', oro_f='#3A2A10', verde='#86D4A8', verde_f='#16291F', barra='#1D1411', coral='#F2A58E')
def ic(d, s=20, w=2, col='currentColor'):
    return f'<svg width="{s}" height="{s}" viewBox="0 0 24 24" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round">{d}</svg>'
ATRAS = '<path d="M19 12H5M11 6l-6 6 6 6"/>'; CHEV = '<path d="M9 6l6 6-6 6"/>'; OK = '<path d="M5 12.5l4.5 4.5L19 7.5"/>'
MAS = '<path d="M12 6v12M6 12h12"/>'; MENOS = '<path d="M6 12h12"/>'
CSS = f'''<style>
@font-face{{font-family:Fraunces;font-weight:600;src:url({_f('Fraunces-SemiBold.ttf')})}}
@font-face{{font-family:Plex;font-weight:400;src:url({_f('IBMPlexSans-Regular.ttf')})}}
@font-face{{font-family:Plex;font-weight:500;src:url({_f('IBMPlexSans-Medium.ttf')})}}
@font-face{{font-family:Plex;font-weight:600;src:url({_f('IBMPlexSans-SemiBold.ttf')})}}
*{{box-sizing:border-box;margin:0;padding:0}}
body{{position:relative;width:390px;height:844px;overflow:hidden;background:{c['fondo']};color:{c['tinta']};font-family:Plex,sans-serif;-webkit-font-smoothing:antialiased}}
.ser{{font-family:Fraunces,serif;font-weight:600;letter-spacing:-.01em}}
.carta{{background:{c['carta']};border:1px solid {c['linea']};border-radius:20px;overflow:hidden}}
.fila{{display:flex;align-items:center;gap:14px;padding:15px 18px;border-top:1px solid {c['linea']}}}
.fila:first-child{{border-top:0}}
.t{{font-size:16.5px;font-weight:500;line-height:1.25}}
.s{{font-size:14px;color:{c['suave']};line-height:1.35;margin-top:3px}}
.boton{{position:absolute;left:20px;right:20px;bottom:34px;height:56px;border-radius:16px;background:{c['oro']};color:#1D1411;font-weight:600;font-size:17px;display:grid;place-items:center}}
</style>'''
def cabeza(titulo):
    return (f'<div style="height:38px;padding:13px 26px 0;display:flex;justify-content:space-between;font-weight:600;font-size:13.5px">'
            f'<span>5:52</span><i style="width:22px;height:11px;border:1.5px solid {c["suave"]};border-radius:3px;display:block;margin-top:2px"></i></div>'
            f'<div style="display:flex;align-items:center;gap:14px;padding:10px 14px 0">'
            f'<i style="width:44px;height:44px;display:grid;place-items:center">{ic(ATRAS,24)}</i>'
            f'<span style="font-size:18px;font-weight:600">{titulo}</span></div>')
def pregunta(titulo, ayuda=None):
    a = f'<div style="font-size:16px;color:{c["suave"]};margin-top:10px;line-height:1.4">{ayuda}</div>' if ayuda else ''
    return f'<div style="padding:18px 22px 20px"><div class="ser" style="font-size:31px;line-height:1.12">{titulo}</div>{a}</div>'

def m1():
    def op(t, s, nuevo=False):
        chip = (f'<span style="font-size:11px;font-weight:600;letter-spacing:.08em;color:#1D1411;background:{c["oro"]};'
                f'border-radius:6px;padding:2px 7px;margin-left:9px;vertical-align:2px">NUEVO</span>') if nuevo else ''
        fondo = f'background:{c["oro_f"]};' if nuevo else ''
        return (f'<div class="fila" style="{fondo}"><div style="flex:1"><div class="t">{t}{chip}</div><div class="s">{s}</div></div>'
                f'<span style="color:{c["tenue"]}">{ic(CHEV,20)}</span></div>')
    return (CSS + cabeza('Nuevo san') + pregunta('¿Qué quieres hacer?') +
            f'<div class="carta" style="margin:0 16px">'
            + op('Crear un san', 'Te pregunto lo necesario, paso a paso')
            + op('Migrar un san', 'Uno que ya empezó en libreta, Excel o WhatsApp', True)
            + op('Calcular un san primero', 'Pruebas números sin crear nada')
            + op('Traerlo de Excel', 'Subes tu lista con nombres y números') + '</div>')

FECHAS = [('15 oct', 'Ramón P.'), ('30 oct', 'Carolina M.'), ('15 nov', 'Pedro R.'), ('30 nov', 'Yésica L.'), ('15 dic', 'Juan C.'),
          ('30 dic', 'Marisol T.'), ('15 ene', 'Luis A.'), ('30 ene', 'Ana B.')]
def m2():
    filas = []
    for i, (f, n) in enumerate(FECHAS[:6]):
        hecho = i <= 4; elegida = i == 4; sigue = i == 5
        d, m = f.split()
        fecha = (f'<div style="width:46px;text-align:center;line-height:1.05"><div class="ser" style="font-size:21px;color:{c["tinta"] if hecho or sigue else c["tenue"]}">{d}</div>'
                 f'<div style="font-size:12.5px;color:{c["tenue"]};margin-top:2px">{m}</div></div>')
        if hecho:
            est = f'<div class="s" style="color:{c["verde"]};display:flex;align-items:center;gap:5px">{ic(OK,15,2.4)}Ya cobró</div>'
        elif sigue:
            est = f'<div class="s" style="color:{c["oro"]}">Le toca · aquí empieza MiSan</div>'
        else:
            est = f'<div class="s" style="color:{c["tenue"]}">Le toca</div>'
        radio = (f'<i style="width:24px;height:24px;border-radius:50%;border:2px solid {c["oro"]};display:grid;place-items:center">'
                 f'<i style="width:12px;height:12px;border-radius:50%;background:{c["oro"]}"></i></i>') if elegida else \
                (f'<i style="width:24px;height:24px;border-radius:50%;border:2px solid {c["linea"] if not hecho else "#5C4A42"}"></i>')
        fondo = f'background:{c["oro_f"]};' if elegida else ''
        filas.append(f'<div class="fila" style="padding:9px 16px;{fondo}">{fecha}<div style="flex:1"><div class="t" style="color:{c["tinta"] if hecho or sigue else c["suave"]}">{n}</div>{est}</div>{radio}</div>')
    return (CSS + cabeza('Migrar un san') + pregunta('¿Hasta dónde va tu san?', 'Toca la última entrega que ya se hizo.')
            + f'<div class="carta" style="margin:0 16px">' + ''.join(filas)
            + f'<div style="padding:10px 16px 12px;font-size:13.5px;color:{c["tenue"]};border-top:1px solid {c["linea"]}">y 6 fechas más, hasta el 30 mar</div></div>'
            + f'<div style="margin:16px 22px 0;font-size:15px;line-height:1.45"><b style="font-weight:600">Van 5 de 12.</b> '
              f'<span style="color:{c["suave"]}">Lo de antes queda como pagado. Desde el 30 dic, MiSan lleva las cuentas y avisa.</span></div>'
            + '<div class="boton">Seguir</div>')

def m3():
    gente = [('Carolina M.', 0), ('Pedro R.', 1), ('Yésica L.', 0), ('Juan C.', 0), ('Marisol T.', 2)]
    def boton(d, on):
        return (f'<i style="width:36px;height:36px;border-radius:12px;display:grid;place-items:center;background:{c["alza"]};'
                f'color:{c["tinta"] if on else c["tenue"]}">{ic(d,18,2.2)}</i>')
    filas = []
    for n, k in gente:
        txt = 'Al día' if k == 0 else ('Debe 1 cuota' if k == 1 else f'Debe {k} cuotas')
        col = c['tenue'] if k == 0 else c['coral']
        filas.append(f'<div class="fila" style="padding:10px 14px 10px 18px"><div style="flex:1"><div class="t">{n}</div>'
                     f'<div class="s" style="color:{col}">{txt}</div></div>{boton(MENOS, k>0)}'
                     f'<span class="ser" style="width:30px;text-align:center;font-size:20px;color:{c["tinta"] if k else c["tenue"]}">{k}</span>{boton(MAS, True)}</div>')
    def opc(t, on):
        borde = c['oro'] if on else c['linea']
        punto = f'<i style="width:10px;height:10px;border-radius:50%;background:{c["oro"]}"></i>' if on else ''
        return (f'<div style="flex:1;display:flex;align-items:center;gap:10px;padding:13px 14px;border-radius:14px;border:1.5px solid {borde};'
                f'background:{c["oro_f"] if on else c["carta"]}"><i style="width:20px;height:20px;border-radius:50%;border:2px solid {borde};display:grid;place-items:center">{punto}</i>'
                f'<span style="font-size:15px;font-weight:500;line-height:1.2">{t}</span></div>')
    return (CSS + cabeza('Migrar un san') + pregunta('¿Alguien quedó debiendo?', 'Marca quién debe cuotas de antes. Los demás quedan al día.')
            + f'<div style="display:flex;gap:10px;margin:0 16px 14px">{opc("No, todos están al día", False)}{opc("Sí, hay quien debe", True)}</div>'
            + f'<div class="carta" style="margin:0 16px">' + ''.join(filas) + '</div>'
            + f'<div style="margin:14px 22px 0;font-size:14.5px;color:{c["suave"]};line-height:1.45">Esas cuotas quedan como atrasadas en la app.</div>'
            + '<div class="boton">Migrar san</div>')

with sync_playwright() as p:
    b = p.chromium.launch()
    for nombre, fn in (('Migrar 1 El boton', m1), ('Migrar 2 Hasta donde va', m2), ('Migrar 3 Quien debe', m3)):
        pg = b.new_page(viewport={'width': 390, 'height': 844}, device_scale_factor=3)
        pg.set_content(f'<!doctype html><meta charset="utf-8">{fn()}'); pg.evaluate('document.fonts.ready'); pg.wait_for_timeout(300)
        print(nombre, pg.evaluate("[document.fonts.check('16px Plex'), document.fonts.check('600 20px Fraunces')]"))
        pg.screenshot(path=str(OUT / f'{nombre}.png'))
    b.close()
print('listo')
