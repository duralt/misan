# Maqueta «Entrar - el código»: Hoy vs. Como quedaría. Correo inventado; nada real.
import re, sys, pathlib
from playwright.sync_api import sync_playwright
REPO = pathlib.Path('/home/claude/misan-c'); F = (REPO/'admin/fuentes').as_uri()
js = (REPO/'admin/admin.js').read_text(encoding='utf-8')
letras = re.findall(r"\['(translate\([^']+)',\s*'([^']+)'\]", js)
assert len(letras) == 5, len(letras)
def palabra(color, ancho):
    return f'<svg width="{ancho}" viewBox="0 0 70 32.1" role="img" aria-label="MiSan"><g fill="{color}">' + ''.join(f'<path transform="{t}" d="{d}"/>' for t, d in letras) + '</g></svg>'
def marca(lado, fondo='#A8341F', claro='#F7F2EE', oro='#F2B33D'):
    r = ''.join(f'<rect x="{x}" y="{y}" width="7.2" height="7.2" rx="1.6" fill="none" stroke="{claro}" stroke-width="1.8"/>' for x, y in [(47.4,28.4),(41.84,41.84),(28.4,47.4),(14.96,41.84),(9.4,28.4),(14.96,14.96)])
    return f'<svg width="{lado}" height="{lado}" viewBox="0 0 64 64" aria-hidden="true"><rect width="64" height="64" rx="15" fill="{fondo}"/><rect x="40.94" y="14.06" width="9" height="9" rx="2" fill="{claro}"/>{r}<rect x="27.5" y="8.5" width="9" height="9" rx="2" fill="{oro}"/></svg>'
def rueda(lado, color, op):   # la rueda del logo, grande, como dibujo de fondo
    import math
    c = ''
    for i in range(12):
        a = math.radians(i * 30 - 90); x = 50 + 40 * math.cos(a) - 4.2; y = 50 + 40 * math.sin(a) - 4.2
        lleno = i in (0, 1)
        c += f'<rect x="{x:.2f}" y="{y:.2f}" width="8.4" height="8.4" rx="1.9" fill="{color if lleno else "none"}" stroke="{color}" stroke-width="1.1"/>'
    return f'<svg width="{lado}" height="{lado}" viewBox="0 0 100 100" style="opacity:{op}" aria-hidden="true">{c}</svg>'
RELOJ = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg>'
CSS = f'''
@font-face{{font-family:Fraunces;font-weight:500;src:url({F}/Fraunces-Medium.ttf)}}
@font-face{{font-family:Fraunces;font-weight:600;src:url({F}/Fraunces-SemiBold.ttf)}}
@font-face{{font-family:Plex;font-weight:400;src:url({F}/IBMPlexSans-Regular.ttf)}}
@font-face{{font-family:Plex;font-weight:500;src:url({F}/IBMPlexSans-Medium.ttf)}}
@font-face{{font-family:Plex;font-weight:600;src:url({F}/IBMPlexSans-SemiBold.ttf)}}
*{{box-sizing:border-box;margin:0}} body{{width:390px;height:844px;overflow:hidden;font-family:Plex,system-ui,sans-serif;color:#241612;-webkit-font-smoothing:antialiased}}
.p{{position:relative;width:390px;height:844px;overflow:hidden}}
.hora{{position:absolute;top:16px;left:34px;font-weight:600;font-size:16px;letter-spacing:.01em;z-index:5}}
.c{{display:flex;flex-direction:column;align-items:center;text-align:center}}
h1{{font-family:Fraunces,Georgia,serif;font-weight:600;letter-spacing:-.015em;line-height:1.12}}
.campo{{width:100%;height:58px;border:1.5px solid #D9C4B8;border-radius:16px;background:#FFFCFA;display:flex;align-items:center;padding:0 18px;font-size:17px;color:#8A6F64;text-align:left}}
.boton{{width:100%;height:56px;border-radius:16px;background:#A8341F;color:#FFFCFA;font-weight:600;font-size:17px;display:flex;align-items:center;justify-content:center}}
.aviso{{display:inline-flex;align-items:center;gap:8px;padding:9px 14px;border-radius:999px;background:#FCEBC2;color:#6B4A00;font-size:14.5px;font-weight:500}}
.pie{{position:absolute;left:0;right:0;bottom:30px;text-align:center;font-size:12px;line-height:1.5;color:#6E5148}}
.lema{{font-family:Fraunces,Georgia,serif;font-weight:500}}
'''

FONDO = '<div style="position:absolute;inset:0;background:radial-gradient(130% 70% at 50% 0%,#B23A22 0%,#8E2B19 55%,#7A2416 100%)"></div>'
def cabecera():
    return f"""<div style="display:flex;align-items:center;gap:14px">{marca(58,fondo='#F7F2EE',claro='#A8341F',oro='#F2B33D')}{palabra('#F7F2EE',124)}</div>
<div class="lema" style="margin-top:18px;font-size:22px;color:#F2B33D">¡Chin a chin, todos llegan!</div>"""
TARJ = 'margin-top:30px;width:100%;background:#FFFCFA;border-radius:24px;padding:26px 22px 24px;text-align:left;box-shadow:0 18px 50px rgba(60,14,6,.45)'
BAJO = '<p style="margin-top:20px;font-size:14px;line-height:1.45;color:#F3DCD2;max-width:300px">Tú y tu grupo ponen el dinero; MiSan lleva las anotaciones.</p>'
PIE = '<div class="pie" style="color:#E9C9BC">© 2026 MiSan · misan.do</div>'
BTN_OFF = 'width:100%;height:56px;border-radius:16px;background:#EADFD8;color:#A8958C;font-weight:600;font-size:17px;display:flex;align-items:center;justify-content:center'
CORREO = 'carolina.delarosa.martinez1987@gmail.com'
def corto(c, n=24):
    u, d = c.split('@')
    return c if len(c) <= n else u[:max(6, n - len(d) - 2)] + '…@' + d
CORTO = corto(CORREO)
HOY = f"""<div class="p" style="background:#7A2416"><div class="hora" style="color:#F7F2EE">7:07</div>{FONDO}
<div style="position:absolute;right:-330px;top:-330px">{rueda(520,'#F7F2EE',.16)}</div>
<div style="position:absolute;left:-18px;bottom:118px;width:34px;height:34px;border-radius:8px;border:4px solid #F7F2EE;opacity:.10"></div>
<div class="c" style="position:absolute;left:24px;right:24px;top:104px">
  {cabecera().replace('<div class="hora"','<div class="hora" style="position:fixed"',0)}
  <div style="{TARJ}">
    <h1 style="font-size:34px;overflow-wrap:anywhere">Escribe el código de 6 cifras que te mandamos a {CORREO}</h1>
    <div style="position:relative;margin-top:22px;height:58px;border:1.5px solid #D9C4B8;border-radius:16px;background:#FFFCFA;display:flex;align-items:center;padding:0 18px;font-size:17px;color:#8A6F64">Código de 6 cifras</div>
    <div style="{BTN_OFF};margin-top:16px">Entrar</div>
    <p style="margin-top:22px;font-size:14.5px;color:#6E5148">Pedir otro código en 57 s</p>
  </div>
  {BAJO}
</div>{PIE}</div>"""
DIG = ''.join(f'<span style="margin-right:.35em">{d}</span>' for d in '482')
PUNTOS = ''.join('<span style="width:9px;height:9px;border-radius:50%;background:#DCCABF;margin:0 .6em 0 0;display:inline-block"></span>' for _ in range(3)).replace('margin:0 .6em 0 0;display:inline-block"></span>','margin:0 .6em 0 0;display:inline-block"></span>',1)
NUEVO = f"""<div class="p" style="background:#7A2416"><div class="hora" style="color:#F7F2EE">7:07</div>{FONDO}
<div style="position:absolute;right:-330px;top:-330px">{rueda(520,'#F7F2EE',.16)}</div>
<div class="c" style="position:absolute;left:24px;right:24px;top:104px">
  {cabecera()}
  <div style="{TARJ}">
    <h1 style="font-size:26px">Revisa tu correo</h1>
    <p style="margin-top:10px;font-size:16px;line-height:1.45;color:#6E5148">Te enviamos un código de 6 cifras a</p>
    <div style="margin-top:4px;display:flex;align-items:baseline;justify-content:space-between;gap:12px">
      <span style="font-weight:600;font-size:17px;color:#241612;white-space:nowrap">{CORTO}</span>
      <span style="font-size:14.5px;font-weight:500;color:#A8341F;white-space:nowrap">Cambiar</span>
    </div>
    <div style="margin-top:22px;font-size:13.5px;font-weight:500;color:#6E5148">Código</div>
    <div style="margin-top:6px;height:60px;border:1.5px solid #A8341F;border-radius:16px;background:#FFFCFA;display:flex;align-items:center;justify-content:center;font-weight:600;font-size:26px;color:#241612;box-shadow:0 0 0 4px rgba(168,52,31,.10)">
      <span style="display:flex;align-items:center">{DIG}<span style="width:2px;height:30px;background:#A8341F;border-radius:1px;margin:0 .85em 0 -.1em"></span>{PUNTOS}</span>
    </div>
    <div style="{BTN_OFF};margin-top:16px">Entrar</div>
    <p style="margin-top:18px;font-size:14.5px;line-height:1.5;color:#6E5148">¿No te llegó? Mira en Spam.<br>Pedir otro código en 57 s</p>
  </div>
  {BAJO}
</div>{PIE}</div>"""
def marco(rotulo, cuerpo):
    return f'<div style="margin-bottom:48px"><div style="font:600 15px Plex;color:#4A3730;margin:0 0 10px 6px">{rotulo}</div><div style="width:390px;height:844px;border-radius:38px;overflow:hidden;box-shadow:0 0 0 1px rgba(36,22,18,.12),0 14px 40px rgba(36,22,18,.18)">{cuerpo}</div></div>'
HTML = f'<!doctype html><meta charset="utf-8"><style>{CSS} body{{width:470px;height:auto;overflow:visible;background:#ECE6E1;padding:36px 40px 0}}</style>' + marco('Hoy', HOY) + marco('Como quedaría', NUEVO)
out = pathlib.Path('/tmp/entrega'); out.mkdir(parents=True, exist_ok=True)
tmp = pathlib.Path('/tmp/codigo_maqueta.html'); tmp.write_text(HTML, encoding='utf-8')
with sync_playwright() as pw:
    nav = pw.chromium.launch(); pag = nav.new_page(viewport={'width': 470, 'height': 900}, device_scale_factor=2)
    pag.goto(tmp.as_uri()); pag.wait_for_timeout(400)
    pag.screenshot(path=str(out / 'Entrar - correo largo.png'), full_page=True); nav.close()
print('listo')
