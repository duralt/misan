# Maquetas «criterio D» para las demás pantallas vacías (datos inventados).
import pathlib, math
src = pathlib.Path('/home/claude/lienzo/gen_atras.py').read_text()
ns = {}; exec(src.split("with sync_playwright() as p:")[0], ns)
c, CSS, ATRAS, fila, enlace = ns['c'], ns['CSS'], ns['ATRAS'], ns['fila'], ns['enlace']
from playwright.sync_api import sync_playwright
def barra(t=''): return (CSS + f'<div style="height:47px;background:{c["barra"]}"></div>'
    f'<div style="display:flex;align-items:center;gap:22px;padding:18px 16px 0">{ATRAS}<div class="ser" style="font-size:21px">{t}</div></div>')
def titulo(t, px=32): return f'<div class="ser" style="padding:28px 16px 0;font-size:{px}px;line-height:1.12">{t}</div>'
def tarjeta(*f, m=22): return f'<div style="margin:{m}px 16px 0;border:1px solid {c["linea"]};border-radius:16px;background:{c["papel"]};overflow:hidden">' + ''.join(f) + '</div>'
def ronda(n=8, llenos=4, R=34, r=6.5, proxima=False):
    cx = cy = R + r + 2; S = 2 * cx; pts = [(cx + R * math.sin(2 * math.pi * i / n), cy - R * math.cos(2 * math.pi * i / n)) for i in range(n)]
    svg = f'<svg width="{S}" height="{S}" viewBox="0 0 {S} {S}" style="flex:none"><circle cx="{cx}" cy="{cy}" r="{R}" fill="none" stroke="{c["linea"]}" stroke-width="1.5"/>'
    if llenos > 1:
        a0, a1 = pts[0], pts[llenos - 1]
        svg += f'<path d="M{a0[0]:.1f} {a0[1]:.1f} A{R} {R} 0 {1 if llenos > n/2+1 else 0} 1 {a1[0]:.1f} {a1[1]:.1f}" fill="none" stroke="{c["tinta"]}" stroke-width="1.5"/>'
    for i, (x, y) in enumerate(pts):
        svg += (f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{c["tinta"]}"/>' if i < llenos else f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{c["fondo"]}" stroke="{c["tenue"]}" stroke-width="1.5"/>')
    return svg + '</svg>'
def con_ronda(a, b, llenos=4, n=8, m=34):
    return (f'<div style="margin:{m}px 16px 0;display:flex;align-items:center;gap:18px">{ronda(n, llenos)}<div style="font-size:16px;line-height:1.4;color:{c["suave"]}">'
            f'<span style="color:{c["tinta"]};font-weight:500">{a}</span><br>{b}</div></div>')
def boton(t, abajo=False):
    pos = 'position:absolute;left:16px;right:16px;bottom:30px' if abajo else 'margin:22px 16px 0'
    return f'<div style="{pos};height:56px;border-radius:14px;background:{c["rojo"]};color:#fff;display:grid;place-items:center;font-weight:600;font-size:16.5px">{t}</div>'
def suave(t, m=10): return f'<div style="padding:{m}px 16px 0;font-size:16px;line-height:1.45;color:{c["suave"]}">{t}</div>'
def rot(t, m=30): return f'<div style="margin:{m}px 16px 0;font-size:14px;font-weight:500;color:{c["suave"]}">{t}</div>'
# 1 Inicio sin sanes
p1 = (CSS + f'<div style="height:47px;background:{c["barra"]}"></div>'
      f'<div style="padding:18px 16px 0"><div style="font-size:14px;color:{c["suave"]}">Hola,</div><div class="ser" style="font-size:28px;margin-top:2px">Ana</div></div>'
      + titulo('Empieza tu<br>primer san', 32).replace('padding:28px', 'padding:26px')
      + tarjeta(fila('Empezar un san nuevo', 'Te pregunto lo necesario, paso a paso'), fila('Pasar un san que ya empezó', 'Libreta, Excel o WhatsApp'), fila('Unirme con un código', 'Si te mandaron una invitación', True))
      + enlace('Probar números en la calculadora')
      + con_ronda('Chin a chin, todos llegan.', 'Aquí verás cuánto pones y cuándo cobras.', llenos=0)
      + f'<div style="position:absolute;left:0;right:0;bottom:0;height:78px;background:{c["papel"]};border-top:1px solid {c["linea"]};display:flex;justify-content:space-around;align-items:center;font-size:12.5px;color:{c["suave"]}"><b style="color:{c["tinta"]}">Inicio</b><span>Sanes</span><span>Pagos</span><span>Perfil</span></div>')
# 2 Listo
def linea(t, fuerte=False): return f'<div style="padding:13px 16px;border-top:1px solid {c["linea"]};font-size:16px;{"font-weight:600" if fuerte else "color:"+c["suave"]}">{t}</div>'
p2 = (barra('Pasar tu san a MiSan') + titulo('Listo: tu san ya<br>está en MiSan')
      + f'<div style="margin:26px 16px 0;border:1px solid {c["linea"]};border-radius:16px;background:{c["papel"]};overflow:hidden">'
      f'<div style="display:flex;align-items:center;gap:18px;padding:18px 16px">{ronda(6, 3)}<div><div style="font-size:17px;font-weight:600">Ya cobraron 3 de 6</div><div style="font-size:15px;color:{c["suave"]};margin-top:3px">Lo de antes quedó anotado.</div></div></div>'
      + linea('Tú debes 1 cuota') + linea('Próxima: viernes 25 dic, cobra Esteban R.') + '</div>'
      + boton('Ver el san', abajo=True))
# 3 Avisos por WhatsApp
p3 = (barra('Avisos por WhatsApp')
      + f'<div style="margin:24px 16px 0;border:1px solid {c["linea"]};border-radius:16px;background:{c["papel"]};padding:16px"><div style="font-size:16px;line-height:1.45">Tu WhatsApp +1 (809) 555-0460 ya está validado. ¿Te mandamos los avisos ahí? Puedes quitarlos cuando quieras.</div>'
      f'<div style="margin-top:14px;display:inline-grid;place-items:center;height:46px;padding:0 22px;border-radius:12px;background:{c["rojo"]};color:#fff;font-weight:600;font-size:15.5px">Sí, mándamelos</div></div>'
      + rot('Así te llega un aviso')
      + f'<div style="margin:10px 56px 0 16px;background:#fff;border:1px solid {c["linea"]};border-radius:4px 16px 16px 16px;padding:12px 14px 9px">'
      f'<div style="font-size:15px;line-height:1.42">MiSan: mañana, viernes 25 dic, toca pagar tu cuota de RD$1,000 en el san San de la oficina. Si ya pagaste, avísalo en la app.</div>'
      f'<div style="text-align:right;font-size:12px;color:{c["tenue"]};margin-top:4px">9:00 a. m.</div></div>'
      + suave('Solo avisos de tu san: cuándo pagas y cuándo cobras.', 16).replace('font-size:16px', 'font-size:14.5px'))
# 4 Unirme
def casillas():
    h = f'<div style="margin:22px 16px 0;height:64px;border:2px solid {c["rojo"]};border-radius:16px;background:{c["papel"]};display:flex;align-items:center;justify-content:center;gap:17px">'
    for i in range(8):
        if i == 4: h += f'<span style="color:{c["tenue"]}">–</span>'
        h += f'<i style="width:{10 if i==0 else 7}px;height:{10 if i==0 else 7}px;border-radius:50%;background:{c["rojo"] if i==0 else c["tenue"]}"></i>'
    return h + '</div>'
p4 = (barra('') + titulo('Unirme con<br>un código') + suave('Escribe el código de 8 letras y números que te mandaron, o pega el enlace.')
      + casillas() + enlace('Pegar el código o el enlace')
      + con_ronda('Primero ves, después aceptas.', 'Te muestro el san y quién te invita.', llenos=3)
      + boton('Buscar invitación', abajo=True))
with sync_playwright() as p:
    b = p.chromium.launch()
    for nombre, html in (('Vacias 1 Inicio sin sanes', p1), ('Vacias 2 Listo', p2), ('Vacias 3 Avisos por WhatsApp', p3), ('Vacias 4 Unirme', p4)):
        pg = b.new_page(viewport={'width': 390, 'height': 844}, device_scale_factor=2)
        pg.set_content('<!doctype html><meta charset="utf-8">' + html); pg.evaluate('document.fonts.ready'); pg.wait_for_timeout(300)
        pg.screenshot(path=f'/tmp/entrega/vacias/{nombre}.png')
    b.close()
from PIL import Image
fs = ['Vacias 1 Inicio sin sanes', 'Vacias 2 Listo', 'Vacias 3 Avisos por WhatsApp', 'Vacias 4 Unirme']
im = Image.new('RGB', (20 + 4 * 410, 884), '#fff')
for i, f in enumerate(fs): im.paste(Image.open(f'/tmp/entrega/vacias/{f}.png').convert('RGB').resize((390, 844), Image.LANCZOS), (20 + i * 410, 20))
im.save('/tmp/entrega/vacias/_hoja.jpg', quality=88)
