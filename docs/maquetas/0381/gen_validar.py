# Maquetas «Validar celular»: 1 · El chat, 2 · El perfil (Hoy / Como quedaría). Todo INVENTADO.
import pathlib
from playwright.sync_api import sync_playwright
F = pathlib.Path('/home/claude/misan-c/admin/fuentes').as_uri()
ICONO = pathlib.Path('/home/claude/misan-c/web/icons/Icon-maskable-512.png').as_uri()
OUT = pathlib.Path('/tmp/entrega'); HTML = pathlib.Path('/tmp/lienzo-html'); OUT.mkdir(exist_ok=True, parents=True); HTML.mkdir(exist_ok=True, parents=True)
C = dict(fondo='#F7F2EE', carta='#FFFCFA', alza='#F3E9E2', linea='#EAD9CF', tinta='#241612', suave='#6E5148', tenue='#9A8176', oro='#B77A00', oro_f='#FCEBC2',
         rojo='#A8341F', rosa_f='#FBE3D6', verde='#1F5134', verde_f='#D7E9DF', barra='#FFFCFA')
def ic(d, s=20, w=2): return f'<svg width="{s}" height="{s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">{d}</svg>'
CASA = '<path d="M4 11l8-7 8 7v8a1 1 0 0 1-1 1h-4v-6h-6v6H5a1 1 0 0 1-1-1z"/>'
BILL = '<rect x="3" y="6" width="18" height="12" rx="2.5"/><circle cx="12" cy="12" r="2.6"/>'
GRUPO = '<circle cx="9" cy="8" r="3.2"/><path d="M3 19c0-3.3 2.7-5.5 6-5.5s6 2.2 6 5.5"/><circle cx="17" cy="9" r="2.4"/><path d="M16.5 13.6c2.6.2 4.5 2 4.5 4.6"/>'
PERS = '<circle cx="12" cy="8" r="3.6"/><path d="M5 20c1-4 4-5.5 7-5.5s6 1.5 7 5.5"/>'
CORREO = '<rect x="3.5" y="5.5" width="17" height="13" rx="2.5"/><path d="M4 8l8 5.5L20 8"/>'
CEL = '<rect x="7" y="3.5" width="10" height="17" rx="2.4"/><path d="M10.5 17.5h3"/>'
CUENTA = '<rect x="3" y="6" width="18" height="12" rx="2.5"/><path d="M3 10.5h18M7 15h3"/>'
CAMP = '<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20a2 2 0 0 0 4 0"/>'
FLE = '<path d="M9 6l6 6-6 6"/>'
ATR = '<path d="M15 6l-6 6 6 6"/>'
OK = '<path d="M5 12.5l4.5 4.5L19 7.5"/>'
FONTS = f'''
@font-face{{font-family:Fraunces;font-weight:600;src:url({F}/Fraunces-SemiBold.ttf)}}
@font-face{{font-family:Fraunces;font-weight:500;src:url({F}/Fraunces-Medium.ttf)}}
@font-face{{font-family:Plex;font-weight:400;src:url({F}/IBMPlexSans-Regular.ttf)}}
@font-face{{font-family:Plex;font-weight:500;src:url({F}/IBMPlexSans-Medium.ttf)}}
@font-face{{font-family:Plex;font-weight:600;src:url({F}/IBMPlexSans-SemiBold.ttf)}}
*{{box-sizing:border-box;margin:0}}
body{{font-family:Plex,sans-serif;-webkit-font-smoothing:antialiased;font-size:14px}}
'''

# ---------------- Maqueta 1 · el chat ----------------
def chat():
    css = FONTS + '''
body{width:390px;background:#F7F2EE;color:#241612}
.tel{background:#14100E;color:#EDE4DE;height:720px;display:flex;flex-direction:column;position:relative;overflow:hidden}
.hora{height:34px;padding:12px 24px 0;font-weight:600;font-size:13px;color:#EDE4DE;flex:none}
.cab{flex:none;display:flex;align-items:center;gap:10px;padding:8px 14px 10px 8px;background:#1E1815;border-bottom:1px solid #2E2520}
.cab img{width:40px;height:40px;border-radius:50%;display:block}
.cab b{display:block;font-size:16.5px;font-weight:600;color:#F5ECE6;line-height:1.2}
.cab span{font-size:12px;color:#9C8B82}
.hilo{flex:1;padding:14px 12px 0;display:flex;flex-direction:column;gap:7px;
  background:#14100E}
.dia{align-self:center;font-size:12px;color:#9C8B82;background:#241D1A;border-radius:8px;padding:4px 11px;margin:2px 0 6px}
.b{max-width:82%;border-radius:16px;padding:8px 11px 6px;font-size:14.5px;line-height:1.38;position:relative}
.b .h{display:block;text-align:right;font-size:11px;margin:2px -2px 0 0;opacity:.62}
.m{align-self:flex-start;background:#2B2522;color:#EDE4DE;border-top-left-radius:4px}
.p{align-self:flex-end;background:#1D4A37;color:#E9F4EE;border-top-right-radius:4px}
.nuevo{padding-bottom:0;overflow:hidden}
.btn{margin:8px -11px 0;border-top:1px solid rgba(255,255,255,.14);height:44px;display:flex;align-items:center;justify-content:center;color:#8DBBE8;font-weight:500;font-size:15px}
.tarj{display:flex;align-items:center;gap:10px;padding:2px 2px 0 0;min-width:218px}
.tarj .av{width:38px;height:38px;border-radius:50%;background:#2F6A50;display:grid;place-items:center;font-weight:600;font-size:13px;color:#E9F4EE;flex:none}
.tarj b{display:block;font-weight:600;font-size:14.5px;line-height:1.25}
.tarj span{font-size:12.5px;color:#A9D3BE}
.comp{position:absolute;left:0;right:0;bottom:0;height:68px;background:#1E1815;border-top:1px solid #2E2520;padding:10px 12px 14px;display:flex;gap:8px;align-items:center}
.comp .in{flex:1;height:42px;border-radius:21px;background:#2B2522;color:#8C7B72;padding:0 16px;display:flex;align-items:center;font-size:14.5px}
.comp .bt{width:42px;height:42px;border-radius:50%;background:#2B2522;display:grid;place-items:center;color:#8C7B72}
.nota{padding:14px 28px 22px;text-align:center;font-size:12.5px;line-height:1.4;color:#8A7F79}
'''
    cuerpo = f'''<div class="tel">
<div class="hora">10:24</div>
<div class="cab"><span style="color:#EDE4DE;display:grid;place-items:center;width:28px">{ic(ATR,24,2)}</span><img src="{ICONO}" alt=""><div><b>MiSan</b><span>Cuenta de negocio</span></div></div>
<div class="hilo">
<div class="dia">Hoy</div>
<div class="b p">Quiero recibir los avisos de MiSan. Mi código es K7M2QP<span class="h">10:21</span></div>
<div class="b m nuevo">¿Conectar este WhatsApp con la cuenta de MiSan de Carolina Peña (c•••@ejemplo.do)? Toca el botón para compartir tu número y conectar. Si tú no sacaste este código en la app, responde NO.<span class="h">10:21</span><div class="btn">Compartir mi número</div></div>
<div class="b p"><div class="tarj"><i class="av" style="font-style:normal">CP</i><div><b>Carolina Peña</b><span>número compartido</span></div></div><span class="h">10:21</span></div>
<div class="b m">Listo, Carolina. Desde ahora MiSan te avisa por aquí y tu celular terminado en 0142 quedó validado. Para dejar de recibir avisos escribe BAJA.<span class="h">10:21</span></div>
</div>
<div class="comp"><div class="in">Mensaje</div><div class="bt">{ic(MAS,20)}</div></div>
</div>
<div class="nota">El texto del botón lo pone WhatsApp; puede variar.</div>'''.replace('{MAS}', '')
    return css, cuerpo
MAS = '<path d="M12 5v14M5 12h14"/>'

# ---------------- Maqueta 2 · el perfil ----------------
def telefono(rotulo, validado):
    c = C
    def fila(icono, titulo, sub=None, valor=None, flecha=False, sub_html=None):
        s = sub_html if sub_html else (f'<span>{sub}</span>' if sub else '')
        v = f'<span class="val num">{valor}</span>' if valor else ''
        f = f'<span class="gris">{ic(FLE,18)}</span>' if flecha else ''
        return f'<div class="fila"><i class="cu">{ic(icono,18)}</i><div class="tx"><b>{titulo}</b>{s}</div>{v}{f}</div>'
    if validado:
        sub_cel = f'<span class="ver">{ic(OK,14,2.6)}Validado por WhatsApp</span>'
        sub_av = '<span>Conectado · te avisamos por WhatsApp</span>'
    else:
        sub_cel = '<span class="sin">Sin validar todavía</span>'
        sub_av = '<span>Recibe en WhatsApp los avisos de tu san</span>'
    nav = ''.join(f'<div class="{"on" if n=="Perfil" else ""}"><i>{ic(d,21)}</i>{n}</div>' for n, d in (('Inicio', CASA), ('Sanes', GRUPO), ('Pagos', BILL), ('Perfil', PERS)))
    return f'''<section class="bloque"><div class="rot">{rotulo}</div>
<div class="tel"><div class="hora">10:18</div>
<div style="padding:8px 20px 0"><div class="ser" style="font-size:27px;line-height:1.1">Perfil</div><div style="font-size:13.5px;color:{c['suave']};margin-top:3px">1 san</div></div>
<div style="display:flex;align-items:center;gap:14px;padding:16px 20px 4px"><i class="ini">CP</i><div><div class="ser" style="font-size:20px;line-height:1.15">Carolina Peña</div><div style="font-size:13.5px;color:{c['suave']};margin-top:2px">carolina@ejemplo.do</div></div></div>
<div class="eti" style="padding:16px 22px 8px">Tu cuenta</div>
<div class="carta" style="margin:0 16px">{fila(PERS,'Nombre',valor='Carolina Peña',flecha=True)}{fila(CORREO,'Correo',valor='carolina@ejemplo.do')}{fila(CEL,'Celular',sub_html=sub_cel,valor='+1 (809) •••-0142')}{fila(CUENTA,'Cuenta de cobro','Donde te pagan cuando cobras',flecha=True)}</div>
<div class="eti" style="padding:18px 22px 8px">Avisos</div>
<div class="carta" style="margin:0 16px">{fila(CAMP,'Avisos por WhatsApp',sub_html=sub_av,flecha=True)}</div>
<div class="nav">{nav}</div></div></section>'''
def perfil():
    c = C
    css = FONTS + f'''
body{{width:420px;background:#EADDD4;color:{c['tinta']};padding:26px 0 30px;display:flex;flex-direction:column;align-items:center;gap:34px}}
.rot{{font-family:Fraunces,serif;font-weight:600;font-size:22px;letter-spacing:-.01em;margin:0 0 12px 6px;display:flex;align-items:center;gap:10px}}
.bloque{{width:380px}}
.tel{{position:relative;width:380px;height:620px;overflow:hidden;background:{c['fondo']};border-radius:30px;border:1px solid #D9C4B8;box-shadow:0 14px 34px rgba(36,22,18,.12)}}
.hora{{height:34px;padding:10px 24px 0;font-weight:600;font-size:13px}}
.ser{{font-family:Fraunces,serif;font-weight:600;letter-spacing:-.01em}}
.eti{{font-size:15.5px;color:{c['tinta'] if 'tinta' in c else '#241612'};font-weight:600}}
.carta{{background:{c['carta']};border:1px solid {c['linea']};border-radius:18px}}
.num{{font-variant-numeric:tabular-nums}}
.ini{{width:64px;height:64px;border-radius:50%;background:{c['rosa_f']};color:#8C1D18;display:grid;place-items:center;font-style:normal;font-family:Fraunces,serif;font-weight:600;font-size:22px;flex:none}}
.fila{{display:flex;align-items:center;gap:10px;padding:11px 12px;border-top:1px solid {c['linea']}}} .fila:first-child{{border-top:0}}
.cu{{width:34px;height:34px;border-radius:11px;background:{c['oro_f']};color:{c['oro']};display:grid;place-items:center;flex:none}}
.fila .tx{{flex:1;min-width:0;line-height:1.3}} .fila .tx b{{display:block;font-weight:500;font-size:14.5px}} .fila .tx span{{font-size:12px;color:{c['suave']};display:block}}
.fila .tx span.sin{{color:{c['oro']};font-weight:500}}
.fila .tx span.ver{{color:{c['verde']};font-weight:500;display:flex;align-items:center;gap:4px;white-space:nowrap}}
.val{{font-size:12.5px;color:{c['suave']};white-space:nowrap;flex:none}}
.gris{{color:{c['tenue']};flex:none;display:grid}}
.nav{{position:absolute;left:0;right:0;bottom:0;height:66px;background:{c['barra']};border-top:1px solid {c['linea']};display:flex;padding:8px 18px 0}}
.nav div{{flex:1;display:flex;flex-direction:column;align-items:center;gap:3px;font-size:11.5px;font-weight:500;color:{c['tenue']}}}
.nav .on{{color:{c['rojo']};font-weight:600}} .nav .on i{{background:{c['rosa_f']}}} .nav i{{width:52px;height:28px;border-radius:14px;display:grid;place-items:center}}
'''
    return css, telefono('Hoy', False) + telefono('Como quedaría', True)

def pagina(nombre, css, cuerpo):
    f = HTML / f'{nombre}.html'
    f.write_text(f'<!doctype html><meta charset="utf-8"><style>{css}</style>{cuerpo}', encoding='utf-8'); return f

with sync_playwright() as pw:
    b = pw.chromium.launch(); pag = b.new_page(viewport={'width': 390, 'height': 100}, device_scale_factor=3)
    for nombre, (css, cuerpo), ancho in (('validar1', chat(), 390), ('validar2', perfil(), 420)):
        f = pagina(nombre, css, cuerpo); pag.set_viewport_size({'width': ancho, 'height': 100})
        pag.goto(f.as_uri()); pag.wait_for_timeout(400)
        destino = OUT / ('Validar celular 1 El chat.png' if nombre == 'validar1' else 'Validar celular 2 El perfil.png')
        pag.screenshot(path=str(destino), full_page=True); print(destino)
    b.close()
