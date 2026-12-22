# Maquetas 0.43: «Tú llevas N números» en el san en formación y «Editar el san». Todo inventado.
import pathlib
_t = pathlib.Path('/home/claude/lienzo/gen_atras.py').read_text()
exec(_t.split("\ndef pantalla(")[0])
OUT = pathlib.Path('/tmp/entrega/editar'); OUT.mkdir(parents=True, exist_ok=True)
AM, AMT = '#FBE8C4', '#6B4A00'
COMP = '<svg width="26" height="26" viewBox="0 0 24 24" fill="#A8341F"><circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="M8.6 10.7l6.8-4M8.6 13.3l6.8 4" stroke="#A8341F" stroke-width="2"/></svg>'
PUNTOS = '<svg width="26" height="26" viewBox="0 0 24 24" fill="#241612"><circle cx="12" cy="5" r="2"/><circle cx="12" cy="12" r="2"/><circle cx="12" cy="19" r="2"/></svg>'
CHEV = f'<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="{c["suave"]}" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 6l6 6-6 6"/></svg>'

def chip(h): return f'<span style="display:inline-block;padding:6px 11px;border-radius:999px;background:#F0E6E0;font-size:13.5px;margin:0 6px 8px 0">{h}</span>'
def cab_san():
    return (f'<div style="height:47px;background:{c["barra"]}"></div>'
            f'<div style="display:flex;align-items:flex-start;gap:16px;padding:16px 16px 0">{ATRAS}<div class="ser" style="flex:1;font-size:24px;line-height:1.1">San Enero - Mayo 2027</div>{COMP}<span style="margin-left:14px">{PUNTOS}</span></div>'
            f'<div style="padding:12px 16px 0">{chip("<b>RD$1,000</b> el número")}{chip("<b>6</b> fechas")}{chip("<b>1 persona · 30 números</b>")}</div>')
def boton(t, lleno=True, ancho='flex:1'):
    est = f'background:{c["rojo"]};color:#fff' if lleno else f'background:{c["papel"]};color:{c["tinta"]};border:1.5px solid {c["linea"]}'
    return f'<div style="{ancho};height:48px;border-radius:14px;display:grid;place-items:center;font-weight:600;font-size:16px;{est}">{t}</div>'
def tarjeta_formando(mis, nuevo=True):
    fila = (f'<div style="display:flex;align-items:center;justify-content:space-between;margin-top:14px;padding-top:12px;border-top:1px solid {c["linea"]}">'
            f'<div><div style="font-size:16px;font-weight:600">Tú llevas {mis}</div><div style="font-size:13.5px;color:{c["suave"]};margin-top:2px">Pagas RD$1,000 cada mes · cobras RD$6,000</div></div>'
            f'<div style="font-weight:600;font-size:15.5px;color:{c["rojo"]}">Cambiar</div></div>') if nuevo else ''
    return (f'<div style="margin:6px 16px 0;padding:16px 14px;border-radius:20px;background:{c["papel"]};border:1px solid {c["linea"]}">'
            f'<div style="font-size:17.5px;font-weight:600">Para empezar faltan 29 números</div><div style="font-size:13.5px;color:{c["suave"]};margin-top:3px">Aceptaron 1 de 1</div>'
            f'<div style="height:6px;border-radius:3px;background:#B58420;margin-top:12px"></div>'
            f'<div style="display:flex;gap:8px;margin-top:12px">{boton("Invitar")}{boton("Ver quiénes faltan", False)}</div>{fila}</div>')
def pestanas():
    def p(t, on=False): return f'<div style="flex:1;height:38px;display:grid;place-items:center;font-weight:600;font-size:15.5px;{"background:"+AM+";color:"+AMT if on else ""}">{t}</div>'
    return f'<div style="margin:16px 16px 0;display:flex;border:1.5px solid #8C7468;border-radius:999px;overflow:hidden">{p("Cobros", True)}<i style="width:1.5px;background:#8C7468"></i>{p("Ahora")}<i style="width:1.5px;background:#8C7468"></i>{p("Miembros")}</div>'
def sin_fechas():
    return (f'<div style="margin:16px 16px 0;padding:14px;border-radius:16px;background:{c["papel"]};display:flex;gap:14px;align-items:center">'
            f'<div style="flex:0 0 40px;height:40px;border-radius:12px;background:{AM}"></div><div><div style="font-size:17px">Todavía no hay fechas</div>'
            f'<div style="font-size:14.5px;color:{c["suave"]};margin-top:3px;line-height:1.35">Las fechas salen con la rifa. Cuando estén todos, toca «Sortear».</div></div></div>')
def pie_san():
    return (f'<div style="position:absolute;left:0;right:0;bottom:0;background:{c["papel"]};border-top:1px solid {c["linea"]};padding:14px 16px 30px">'
            f'<div style="display:flex;gap:8px">{boton("Agregar personas", False, "flex:0 0 150px")}'
            f'<div style="flex:0 0 76px;height:48px;border-radius:14px;border:1.5px solid {c["linea"]};display:grid;place-items:center;font-weight:600;color:{c["tenue"]}">Sortear</div>'
            f'<div style="flex:1;height:48px;border-radius:14px;background:#E4DFDC;display:grid;place-items:center;font-weight:600;color:#9A948F">Empezar el san</div></div>'
            f'<div style="font-size:14px;color:{c["suave"]};margin-top:10px">Agrega al menos otra persona.</div></div>')
def menu():
    def it(t, nuevo=False, rojo=False):
        pil = f'<span style="margin-left:8px;padding:2px 8px;border-radius:999px;background:{c["rojo"]};color:#fff;font-size:11px;font-weight:600;letter-spacing:.04em">NUEVO</span>' if nuevo else ''
        return f'<div style="padding:13px 18px;font-size:16px;{"color:"+c["rojo"] if rojo else ""}">{t}{pil}</div>'
    return (f'<div style="position:absolute;right:12px;top:98px;width:262px;border-radius:14px;background:#fff;box-shadow:0 10px 30px rgba(36,22,18,.22),0 2px 6px rgba(36,22,18,.12);padding:6px 0">'
            + it('Editar el san', True) + it('Guardar como plantilla') + it('Reportar un problema') + it('Borrar este san', rojo=True) + '</div>')
def velo(): return '<div style="position:absolute;inset:0;background:rgba(36,22,18,.42)"></div>'
def cont(t, on=True):
    return f'<div style="width:52px;height:52px;border-radius:50%;display:grid;place-items:center;font-size:28px;line-height:1;{"background:"+AM+";color:"+AMT if on else "background:#E4DFDC;color:#9A948F"}">{t}</div>'
def hoja(n):
    return (f'<div style="position:absolute;left:0;right:0;bottom:0;background:{c["papel"]};border-radius:24px 24px 0 0;padding:22px 16px 30px">'
            f'<div class="ser" style="font-size:23px">¿Cuántos números llevas tú?</div>'
            f'<div style="font-size:15px;color:{c["suave"]};margin-top:6px">Puedes cambiarlo mientras no se haya hecho la rifa.</div>'
            f'<div style="display:flex;align-items:center;justify-content:space-between;margin:20px 0 0;padding:16px;border-radius:16px;border:1px solid {c["linea"]}">'
            f'{cont("−")}<div style="text-align:center"><div class="ser" style="font-size:42px;line-height:1">{n}</div><div style="font-size:14px;color:{c["suave"]}">números</div></div>{cont("+")}</div>'
            f'<div style="margin-top:14px;padding:4px 16px;border-radius:16px;background:#FBEFE9;border:1px solid #F0D5C9">'
            f'<div style="display:flex;justify-content:space-between;padding:11px 0;border-bottom:1px solid #F0D5C9"><span style="color:{c["suave"]}">Pagas cada mes</span><b>RD${n},000</b></div>'
            f'<div style="display:flex;justify-content:space-between;padding:11px 0"><span style="color:{c["suave"]}">Cobras una vez</span><b>RD${6*n},000</b></div></div>'
            f'<div style="font-size:13.5px;color:{c["suave"]};margin-top:10px">Máximo 5 por persona · quedan 29 libres.</div>'
            f'<div style="display:flex;gap:10px;margin-top:18px">{boton("Cancelar", False, "flex:0 0 120px")}{boton("Guardar")}</div></div>')
def fila(k, v, ult=False, cand=False):
    fin = f'<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="{c["tenue"]}" stroke-width="2" stroke-linecap="round"><rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 018 0v3"/></svg>' if cand else CHEV
    return (f'<div style="display:flex;align-items:center;justify-content:space-between;padding:15px 0;{"" if ult else "border-bottom:1px solid "+c["linea"]}">'
            f'<span style="font-size:14.5px;color:{c["suave"]}">{k}</span><span style="display:flex;align-items:center;gap:10px;font-size:15.5px;font-weight:600;{"color:"+c["tenue"] if cand else ""}">{v}{fin}</span></div>')
def editar(con_gente):
    aviso = ('Todavía no ha entrado nadie más: puedes cambiar lo que quieras.' if not con_gente else
             'Ya entraron 4 personas. Si cambias la cuota o las fechas, les llega un aviso y pueden salir si no están de acuerdo.')
    filas = [('Nombre', 'San Enero - Mayo 2027', False), ('Cada número', 'RD$1,000', False), ('Se paga', 'Mensual · día 30', False),
             ('Primer pago', 'sábado 30 ene 2027', False), ('Números', '30' if not con_gente else '30 · ya hay 12 tomados', False), ('Fechas', '6', False),
             ('¿Quién cobra primero?', 'Lo sortea la app', False), ('Máximo por persona', '5 números', False), ('Comisión', 'No', False)]
    cuerpo = ''.join(fila(k, v, i == len(filas) - 1, cd) for i, (k, v, cd) in enumerate(filas))
    return (f'<div style="height:47px;background:{c["barra"]}"></div>'
            f'<div style="display:flex;align-items:center;gap:22px;padding:16px 16px 0">{ATRAS}<div class="ser" style="font-size:21px">Editar el san</div></div>'
            f'<div style="margin:16px 16px 0;padding:12px 14px;border-radius:14px;background:{AM};color:{AMT};font-size:14.5px;line-height:1.4">{aviso}</div>'
            f'<div style="margin:6px 16px 0;font-size:13.5px;font-weight:500;color:{c["suave"]};padding-top:10px">Toca una línea para cambiarla.</div>'
            f'<div style="margin:8px 16px 0;padding:2px 16px;border-radius:16px;background:{c["papel"]};border:1px solid {c["linea"]}">{cuerpo}</div>'
            f'<div style="position:absolute;left:0;right:0;bottom:0;background:{c["papel"]};border-top:1px solid {c["linea"]};padding:12px 16px 30px">{boton("Listo")}</div>')

base = cab_san() + tarjeta_formando('1 número') + pestanas() + sin_fechas() + pie_san()
m1 = CSS + base
m2 = CSS + cab_san() + tarjeta_formando('1 número') + pestanas() + sin_fechas() + pie_san() + velo() + hoja(3)
m3 = CSS + base + menu()
m4 = CSS + editar(False)
m5 = CSS + editar(True)
with sync_playwright() as pw:
    br = pw.chromium.launch(); pg = br.new_page(viewport={'width': 390, 'height': 844}, device_scale_factor=2)
    for n, h in (('1-tu-llevas', m1), ('2-cuantos-llevas-tu', m2), ('3-menu-editar', m3), ('4-editar-sin-gente', m4), ('5-editar-con-gente', m5)):
        pg.set_content('<!doctype html><meta charset="utf-8">' + h); pg.evaluate('document.fonts.ready'); pg.wait_for_timeout(300); pg.screenshot(path=str(OUT / f'{n}.png'))
    br.close()
print('ok')
