# Maquetas «La app en tres idiomas»: dónde se elige el idioma (Entrar, crear la cuenta, Perfil). Datos INVENTADOS.
import re, sys, pathlib
from playwright.sync_api import sync_playwright
REPO = pathlib.Path('/home/claude/misan-c'); F = (REPO/'admin/fuentes').as_uri()
js = (REPO/'admin/admin.js').read_text(encoding='utf-8')
letras = re.findall(r"\['(translate\([^']+)',\s*'([^']+)'\]", js); assert len(letras) == 5, len(letras)
def palabra(color, ancho):
    return f'<svg width="{ancho}" viewBox="0 0 70 32.1" role="img" aria-label="MiSan"><g fill="{color}">' + ''.join(f'<path transform="{t}" d="{d}"/>' for t, d in letras) + '</g></svg>'
def marca(lado, fondo='#F7F2EE', claro='#A8341F', oro='#F2B33D'):
    r = ''.join(f'<rect x="{x}" y="{y}" width="7.2" height="7.2" rx="1.6" fill="none" stroke="{claro}" stroke-width="1.8"/>' for x, y in [(47.4,28.4),(41.84,41.84),(28.4,47.4),(14.96,41.84),(9.4,28.4),(14.96,14.96)])
    return f'<svg width="{lado}" height="{lado}" viewBox="0 0 64 64" aria-hidden="true"><rect width="64" height="64" rx="15" fill="{fondo}"/><rect x="40.94" y="14.06" width="9" height="9" rx="2" fill="{claro}"/>{r}<rect x="27.5" y="8.5" width="9" height="9" rx="2" fill="{oro}"/></svg>'
def rueda(lado, color, op):
    import math
    c = ''
    for i in range(12):
        a = math.radians(i * 30 - 90); x = 50 + 40 * math.cos(a) - 4.2; y = 50 + 40 * math.sin(a) - 4.2
        c += f'<rect x="{x:.2f}" y="{y:.2f}" width="8.4" height="8.4" rx="1.9" fill="{color if i in (0, 1) else "none"}" stroke="{color}" stroke-width="1.1"/>'
    return f'<svg width="{lado}" height="{lado}" viewBox="0 0 100 100" style="opacity:{op}" aria-hidden="true">{c}</svg>'
def ic(d, s=20, w=2): return f'<svg width="{s}" height="{s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">{d}</svg>'
MUNDO = '<circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3c2.6 2.6 3.9 5.6 3.9 9s-1.3 6.4-3.9 9c-2.6-2.6-3.9-5.6-3.9-9S9.4 5.6 12 3z"/>'
ABAJO = '<path d="M6 9l6 6 6-6"/>'; OK = '<path d="M5 12.5l4.5 4.5L19 7.5"/>'; FLE = '<path d="M9 6l6 6-6 6"/>'
CASA = '<path d="M4 11l8-7 8 7v8a1 1 0 0 1-1 1h-4v-6h-6v6H5a1 1 0 0 1-1-1z"/>'
BILL = '<rect x="3" y="6" width="18" height="12" rx="2.5"/><circle cx="12" cy="12" r="2.6"/>'
GRUPO = '<circle cx="9" cy="8" r="3.2"/><path d="M3 19c0-3.3 2.7-5.5 6-5.5s6 2.2 6 5.5"/><circle cx="17" cy="9" r="2.4"/><path d="M16.5 13.6c2.6.2 4.5 2 4.5 4.6"/>'
PERS = '<circle cx="12" cy="8" r="3.6"/><path d="M5 20c1-4 4-5.5 7-5.5s6 1.5 7 5.5"/>'
CAMP = '<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20a2 2 0 0 0 4 0"/>'
LUNA = '<path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z"/>'
LIBRO = '<path d="M5 4.5h10a3 3 0 0 1 3 3V20H8a3 3 0 0 1-3-3z"/><path d="M5 17a3 3 0 0 1 3-3h10"/>'
ESTRELLA = '<path d="M12 4l2.4 5 5.4.7-4 3.8 1 5.4L12 16.300 7.200 18.900l1-5.400-4-3.800 5.400-.700z"/>'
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
.pie{{position:absolute;left:0;right:0;bottom:30px;text-align:center;font-size:12px;line-height:1.5;color:#E9C9BC}}
.lema{{font-family:Fraunces,Georgia,serif;font-weight:500}}
.idioma{{position:absolute;top:52px;right:16px;height:40px;padding:0 10px 0 12px;border-radius:20px;border:1px solid rgba(247,242,238,.45);background:rgba(247,242,238,.12);color:#F7F2EE;font-size:14.5px;font-weight:500;display:flex;align-items:center;gap:7px;z-index:6}}
.velo{{position:absolute;inset:0;background:rgba(36,22,18,.56);z-index:7}}
.hoja{{position:absolute;left:0;right:0;bottom:0;background:#FFFCFA;border-radius:28px 28px 0 0;padding:10px 18px 30px;z-index:8;box-shadow:0 -12px 40px rgba(36,22,18,.3)}}
.asa{{width:40px;height:4px;border-radius:2px;background:#EAD9CF;margin:0 auto 18px}}
.op{{display:flex;align-items:center;height:60px;padding:0 16px;border-radius:16px;font-size:17.5px;font-weight:500;margin-top:6px}}
.op.on{{background:#FBE3D6;color:#7A2416;font-weight:600}} .op i{{margin-left:auto;color:#A8341F;display:grid}}
.casilla{{width:24px;height:24px;border-radius:7px;background:#A8341F;color:#FFFCFA;display:grid;place-items:center;flex:none}}
/* Perfil */
.banda{{height:150px;background:linear-gradient(135deg,#8E2A1B,#B83A22);color:#FFFCFA;padding:62px 22px 0}}
.eti{{font-size:15.5px;font-weight:600;padding:18px 22px 8px}}
.carta{{background:#FFFCFA;border:1px solid #EAD9CF;border-radius:18px;margin:0 16px}}
.fila{{display:flex;align-items:center;gap:10px;padding:12px 12px;border-top:1px solid #EAD9CF;min-height:60px}} .fila:first-child{{border-top:0}}
.cu{{width:36px;height:36px;border-radius:11px;background:#FCEBC2;color:#B77A00;display:grid;place-items:center;flex:none}}
.fila .tx{{flex:1;min-width:0;line-height:1.3}} .fila .tx b{{display:block;font-weight:500;font-size:15px}} .fila .tx span{{font-size:12.5px;color:#6E5148;display:block}}
.val{{font-size:14px;color:#6E5148;white-space:nowrap;flex:none}} .gris{{color:#9A8176;flex:none;display:grid}}
.nueva{{box-shadow:inset 0 0 0 2px #F2B33D;border-radius:17px 17px 0 0}}
.nav{{position:absolute;left:0;right:0;bottom:0;height:74px;background:#FFFCFA;border-top:1px solid #EAD9CF;display:flex;padding:9px 18px 0}}
.nav div{{flex:1;display:flex;flex-direction:column;align-items:center;gap:3px;font-size:12px;font-weight:500;color:#9A8176}}
.nav .on{{color:#A8341F;font-weight:600}} .nav .on i{{background:#FBE3D6}} .nav i{{width:56px;height:30px;border-radius:15px;display:grid;place-items:center}}
'''
def pastilla(nombre): return f'<div class="idioma">{ic(MUNDO,18,1.8)}{nombre}{ic(ABAJO,16,2.2)}</div>'
def hoja(actual, titulo, sub, nota):
    ops = ''.join(f'<div class="op{" on" if n == actual else ""}">{n}{"<i>" + ic(OK,22,2.6) + "</i>" if n == actual else ""}</div>' for n in ('Español', 'English', 'Français'))
    return f'<div class="velo"></div><div class="hoja"><div class="asa"></div><h1 style="font-size:24px;padding:0 6px">{titulo}</h1><p style="font-size:14px;color:#6E5148;padding:4px 6px 6px">{sub}</p>{ops}<p style="font-size:13.5px;line-height:1.4;color:#6E5148;padding:16px 6px 0">{nota}</p></div>'
def entrar(idioma, tarjeta, linea, extra=''):
    return f'''<div class="p" style="background:#7A2416"><div class="hora" style="color:#F7F2EE">7:07</div>
<div style="position:absolute;inset:0;background:radial-gradient(130% 70% at 50% 0%,#B23A22 0%,#8E2B19 55%,#7A2416 100%)"></div>
<div style="position:absolute;right:-330px;top:-330px">{rueda(520,'#F7F2EE',.16)}</div>
<div style="position:absolute;left:-430px;bottom:-200px">{rueda(520,'#F7F2EE',.10)}</div>
{pastilla(idioma)}
<div class="c" style="position:absolute;left:24px;right:24px;top:112px">
  <div style="display:flex;align-items:center;gap:14px">{marca(58)}{palabra('#F7F2EE',124)}</div>
  <div class="lema" style="margin-top:18px;font-size:22px;color:#F2B33D">¡Chin a chin, todos llegan!</div>
  <div style="margin-top:28px;width:100%;background:#FFFCFA;border-radius:24px;padding:26px 22px 24px;text-align:left;box-shadow:0 18px 50px rgba(60,14,6,.45)">{tarjeta}</div>
  {f'<p style="margin-top:20px;font-size:14px;line-height:1.45;color:#F3DCD2;max-width:300px">{linea}</p>' if linea else ''}
</div>
<div class="pie">© 2026 MiSan · misan.do</div>{extra}</div>'''
def tarjeta_correo(t, d, campo, boton):
    return f'<h1 style="font-size:28px">{t}</h1><p style="margin-top:8px;font-size:16px;line-height:1.45;color:#6E5148">{d}</p><div class="campo" style="margin-top:20px">{campo}</div><div class="boton" style="margin-top:12px">{boton}</div>'
ES = tarjeta_correo('Entra con tu correo', 'Te enviaremos un código de 6 cifras para confirmar que el correo es tuyo.', 'Correo', 'Enviarme el código')
EN = tarjeta_correo('Sign in with your email', 'We’ll send you a 6-digit code to confirm the email is yours.', 'Email', 'Send me the code')
FR_DATOS = f'''<h1 style="font-size:28px">Vos informations</h1><p style="margin-top:8px;font-size:15.5px;line-height:1.45;color:#6E5148">C’est ainsi que vous verront ceux qui organisent un san avec vous.</p>
<div style="display:flex;gap:10px;margin-top:18px"><div class="campo" style="height:54px">Prénom</div><div class="campo" style="height:54px">Nom</div></div>
<div class="campo" style="height:54px;margin-top:10px">Votre portable personnel</div>
<p style="margin-top:7px;font-size:13px;line-height:1.4;color:#6E5148">Celui que vous utilisez avec WhatsApp. C’est avec lui que vous trouvent ceux qui vous invitent.</p>
<div style="display:flex;gap:10px;align-items:flex-start;margin-top:16px"><i class="casilla">{ic(OK,16,3)}</i><span style="font-size:14.5px;line-height:1.4">J’accepte les <u style="color:#A8341F">conditions d’utilisation</u> et l’<u style="color:#A8341F">avis de confidentialité</u></span></div>
<div class="boton" style="margin-top:18px">Continuer</div>'''
def fila(icono, titulo, sub=None, valor=None, nueva=False):
    s = f'<span>{sub}</span>' if sub else ''; v = f'<span class="val">{valor}</span>' if valor else ''
    return f'<div class="fila{" nueva" if nueva else ""}"><i class="cu">{ic(icono,19)}</i><div class="tx"><b>{titulo}</b>{s}</div>{v}<span class="gris">{ic(FLE,18)}</span></div>'
def perfil():
    nav = ''.join(f'<div class="{"on" if n == "Perfil" else ""}"><i>{ic(d,22)}</i>{n}</div>' for n, d in (('Inicio', CASA), ('Sanes', GRUPO), ('Pagos', BILL), ('Perfil', PERS)))
    return f'''<div class="p" style="background:#F7F2EE"><div class="hora" style="color:#FFFCFA">7:07</div>
<div class="banda"><h1 style="font-size:30px">Perfil</h1><div style="font-size:14px;color:#F3DCD2;margin-top:4px">2 sanes</div></div>
<div class="eti">Tu plan</div><div class="carta">{fila(ESTRELLA,'MiSan gratis','Avisos por WhatsApp gratis durante el piloto')}</div>
<div class="eti">Avisos</div><div class="carta">{fila(CAMP,'A ti','WhatsApp y correo')}{fila(GRUPO,'A tu gente','Cuando toca pagar y cuando cobran')}</div>
<div class="eti">La app</div><div class="carta">{fila(MUNDO,'Idioma',valor='Español',nueva=True)}{fila(LUNA,'Apariencia',valor='Claro')}{fila(LIBRO,'¿Cómo funciona un san?')}</div>
<div class="nav">{nav}</div></div>'''
PANT = (
 ('1 Entrar con el idioma arriba', entrar('Español', ES, 'Tú y tu grupo ponen el dinero; MiSan lleva las anotaciones.')),
 ('2 Elegir el idioma', entrar('Español', ES, 'Tú y tu grupo ponen el dinero; MiSan lleva las anotaciones.', hoja('Español', 'Idioma', 'Language · Langue', 'Lo puedes cambiar cuando quieras en Perfil.'))),
 ('3 Entrar en inglés', entrar('English', EN, 'You and your group put in the money; MiSan keeps the records.')),
 ('4 Crear la cuenta en francés', entrar('Français', FR_DATOS, '')),
 ('5 Perfil con Idioma', perfil()),
)
out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '/tmp/entrega/idiomas'); out.mkdir(parents=True, exist_ok=True)
html = pathlib.Path('/tmp/lienzo-html'); html.mkdir(parents=True, exist_ok=True)
with sync_playwright() as pw:
    nav = pw.chromium.launch(); pag = nav.new_page(viewport={'width': 390, 'height': 844}, device_scale_factor=2)
    for nombre, cuerpo in PANT:
        f = html / f'idiomas-{nombre[0]}.html'; f.write_text(f'<!doctype html><html lang="es"><meta charset="utf-8"><style>{CSS}</style>{cuerpo}</html>', encoding='utf-8')
        pag.goto(f.as_uri()); pag.wait_for_timeout(350)
        sale = pag.evaluate("() => [...document.querySelectorAll('.p *')].filter(e => { const r = e.getBoundingClientRect(); return r.width && e.children.length === 0 && e.textContent.trim() && (r.right > 391 || r.left < -1) && !e.closest('svg') }).map(e => e.textContent.trim().slice(0, 30))")
        pag.screenshot(path=str(out / f'{nombre}.png')); print(nombre, '· se sale:' if sale else '· bien', sale or '')
    nav.close()
