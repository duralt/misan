# Maquetas 0.44: san en dólares (selector en la cuota, invitación, inicio con dos monedas, «Actualiza MiSan»). Todo inventado.
import pathlib
_t = pathlib.Path('/home/claude/lienzo/gen_atras.py').read_text()
exec(_t.split("\ndef pantalla(")[0])
OUT = pathlib.Path('/tmp/entrega/dolares'); OUT.mkdir(parents=True, exist_ok=True)
AM, AMT = '#FBE8C4', '#6B4A00'
CHEV = f'<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="{c["suave"]}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 6l6 6-6 6"/></svg>'
def ic(d): return f'<div style="flex:0 0 42px;height:42px;border-radius:12px;background:{AM};display:grid;place-items:center"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="{AMT}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">{d}</svg></div>'
BILLETE = '<rect x="3" y="6" width="18" height="12" rx="2"/><circle cx="12" cy="12" r="2.4"/><path d="M6.5 9.5v5M17.5 9.5v5"/>'
RONDA = '<circle cx="12" cy="5" r="1.6"/><circle cx="18" cy="9" r="1.6"/><circle cx="16" cy="17" r="1.6"/><circle cx="8" cy="17" r="1.6"/><circle cx="6" cy="9" r="1.6"/>'
GENTE = '<circle cx="9" cy="9" r="3"/><path d="M3 19c0-3 2.7-5 6-5s6 2 6 5"/><circle cx="17" cy="8" r="2.3"/><path d="M16 14c3 0 5 1.6 5 4"/>'
RECIBO = '<path d="M7 3h10v18l-2.5-1.6L12 21l-2.5-1.6L7 21z"/><path d="M10 9l1.5 1.5L14.5 7.5"/>'
COBRA = '<rect x="4" y="5" width="13" height="15" rx="2"/><path d="M13 13h7v5h-7z"/><circle cx="16.5" cy="15.5" r=".8"/>'

# ---------- 1 y 2: la pregunta de la cuota, en pesos y en dólares ----------
def campo(rotulo, valor):
    cur = f'<i style="display:inline-block;width:2px;height:24px;background:{c["rojo"]};vertical-align:middle;margin-left:2px"></i>'
    return (f'<div style="margin:18px 16px 0;position:relative;border:2px solid {c["rojo"]};border-radius:16px;background:{c["papel"]};height:58px;display:flex;align-items:center;padding:0 16px;font-size:17px">'
            f'<span style="position:absolute;left:14px;top:-10px;background:{c["fondo"]};padding:0 5px;font-size:12.5px;color:{c["suave"]}">{rotulo}</span>{valor}{cur}</div>')
def barra_progreso(hechas, total):
    seg = ''.join(f'<i style="flex:1;height:4px;border-radius:2px;background:{c["rojo"] if i < hechas else "#EADBD2"}"></i>' for i in range(total))
    return f'<div style="display:flex;gap:5px;margin:22px 16px 0">{seg}</div>'
def selector(sel):
    def op(t, s, on):
        est = f'background:{c["tinta"]};color:#fff' if on else f'color:{c["tinta"]}'
        return (f'<div style="flex:1;height:50px;border-radius:12px;display:flex;flex-direction:column;align-items:center;justify-content:center;{est}">'
                f'<div style="font-weight:600;font-size:16px;line-height:1.1">{t}</div><div style="font-size:12px;opacity:.75">{s}</div></div>')
    return (f'<div style="margin:16px 16px 0;padding:4px;border-radius:16px;border:1.5px solid {c["linea"]};background:{c["papel"]};display:flex;gap:4px">'
            + op('RD$', 'Pesos', sel == 'p') + op('US$', 'Dólares', sel == 'd') + '</div>')
def lo_que_llevas():
    def f(k, v, borde): return f'<div style="display:flex;justify-content:space-between;padding:11px 0;{"border-top:1px solid "+c["linea"]+";" if borde else ""}font-size:15px"><span style="color:{c["suave"]}">{k}</span><span style="font-weight:500">{v}</span></div>'
    return (f'<div style="margin:14px 16px 0;padding:12px 16px 4px;border-radius:18px;background:{c["papel"]};border:1px solid {c["linea"]}">'
            f'<div style="font-size:15px;font-weight:600;padding-bottom:4px">Lo que llevas</div>' + f('Nombre', 'San de la familia', False) + f('Todos llevan', 'Lo mismo', True) + '</div>')
def cuota(sel):
    sim = 'RD$' if sel == 'p' else 'US$'
    montos = ['RD$500', 'RD$1,000', 'RD$2,000', 'RD$5,000'] if sel == 'p' else ['US$50', 'US$100', 'US$200', 'US$500']
    nota = '' if sel == 'p' else (f'<div style="margin:10px 18px 0;font-size:14px;line-height:1.4;color:{c["suave"]}">'
                                  f'Todos pagan y cobran en dólares. MiSan no convierte monedas.</div>')
    cab = (f'<div style="height:47px;background:{c["barra"]}"></div>'
           f'<div style="display:flex;align-items:center;gap:22px;padding:16px 16px 0">{ATRAS}<div><div class="ser" style="font-size:21px">Nuevo san</div>'
           f'<div style="font-size:13px;font-weight:500;color:{c["suave"]};margin-top:1px">Se guarda solo</div></div></div>' + barra_progreso(3, 9) +
           f'<div style="padding:10px 16px 0"><div style="font-size:13.5px;font-weight:500;color:{c["suave"]}">Pregunta 3 de 9</div>'
           f'<div class="ser" style="font-size:24px;line-height:1.15;margin-top:14px">¿De cuánto es la cuota de cada persona?</div>'
           f'<div style="font-size:16px;color:{c["suave"]};margin-top:8px">Lo que se paga en cada fecha.</div></div>')
    pie = (f'<div style="position:absolute;left:0;right:0;bottom:0;background:{c["papel"]};border-top:1px solid {c["linea"]};padding:12px 16px 30px"><div style="display:flex;gap:10px">'
           f'<div style="flex:0 0 116px;height:54px;border-radius:14px;border:1.5px solid {c["linea"]};display:flex;align-items:center;justify-content:center;gap:8px;font-weight:600;font-size:16px">{FLECHA}Atrás</div>'
           f'<div style="flex:1;height:54px;border-radius:14px;display:grid;place-items:center;font-weight:600;font-size:16.5px;background:{c["rojo"]};color:#fff">Seguir</div></div></div>')
    return (CSS + cab + selector(sel) + nota + campo(f'Cuota en {sim}', '1,000' if sel == 'p' else '100')
            + f'<div style="margin:18px 16px 0;font-size:14px;font-weight:500;color:{c["suave"]}">Montos sugeridos</div>'
            + '<div style="margin:10px 16px 0">' + ''.join(f'<span class="chip">{m}</span>' for m in montos) + '</div>' + lo_que_llevas() + pie)

# ---------- 3: la invitación de un san en dólares ----------
def fila_inv(icono, t, s='', ult=False):
    b = '' if ult else f'border-bottom:1px solid {c["linea"]};'
    sub = f'<div style="font-size:14.5px;color:{c["suave"]};margin-top:3px;line-height:1.35">{s}</div>' if s else ''
    return f'<div style="display:flex;gap:14px;align-items:center;padding:14px 0;{b}">{ic(icono)}<div><div style="font-size:16.5px">{t}</div>{sub}</div></div>'
def invitacion():
    return (CSS + f'<div style="height:47px;background:{c["barra"]}"></div>'
            f'<div style="display:flex;align-items:center;gap:22px;padding:18px 16px 0">{ATRAS}<div class="ser" style="font-size:21px">Invitación</div></div>'
            f'<div style="padding:22px 16px 0"><div style="font-size:16px;color:{c["suave"]}">Carmen D. te invita a su san</div>'
            f'<div style="display:flex;align-items:center;gap:10px;margin-top:6px"><div class="ser" style="font-size:28px;line-height:1.1">San de la familia</div></div>'
            f'<div style="display:inline-block;margin-top:10px;padding:5px 11px;border-radius:999px;background:{c["tinta"]};color:#fff;font-size:13px;font-weight:600">En dólares · US$</div></div>'
            f'<div style="margin:14px 16px 0;padding:2px 16px;border-radius:18px;background:{c["papel"]}">'
            + fila_inv(BILLETE, 'US$100 por persona', 'Se paga cada mes, el día 30 · la primera cuota es el miércoles 30 dic 2026')
            + fila_inv(GENTE, '6 personas', 'Quedan 4 lugares')
            + fila_inv(COBRA, 'Cobras US$600 una vez', '6 × US$100')
            + fila_inv(RONDA, 'Orden: sorteo en la app · Comisión: ninguna', '', True) + '</div>'
            f'<div style="position:absolute;left:0;right:0;bottom:0;padding:14px 16px 30px;display:flex;gap:10px">'
            f'<div style="flex:1;height:52px;border-radius:14px;background:{c["rojo"]};color:#fff;display:grid;place-items:center;font-weight:600;font-size:16px">Aceptar invitación</div>'
            f'<div style="flex:1;height:52px;border-radius:14px;border:1.5px solid #8C7468;color:{c["rojo"]};display:grid;place-items:center;font-weight:600;font-size:16px">Ahora no</div></div>')

# ---------- 4: el inicio con un san en pesos y otro en dólares ----------
def fila_ini(icono, t, s='', ult=False):
    b = '' if ult else f'border-bottom:1px solid {c["linea"]};'
    sub = f'<div style="font-size:14.5px;color:{c["suave"]};margin-top:2px">{s}</div>' if s else ''
    return f'<div style="display:flex;gap:14px;align-items:center;padding:13px 0;{b}">{ic(icono)}<div style="flex:1"><div style="font-size:16.5px">{t}</div>{sub}</div>{CHEV}</div>'
def tarjeta_san(nombre, rol, l1, l2):
    return (f'<div style="margin:12px 16px 0;padding:16px;border-radius:18px;background:{c["papel"]}"><div style="display:flex;justify-content:space-between;align-items:flex-start">'
            f'<div><div style="font-size:17px;font-weight:600">{nombre}</div><div style="font-size:14.5px;color:{c["suave"]};margin-top:2px">{rol}</div></div>{CHEV}</div>'
            f'<div style="font-size:15px;margin-top:12px;line-height:1.45">{l1}<br>{l2}</div></div>')
def inicio():
    cab = (f'<div style="height:96px;background:linear-gradient(100deg,{c["barra"]},#B23A22);padding:44px 16px 0;color:#fff"><div class="ser" style="font-size:26px;line-height:1">Inicio</div>'
           f'<div style="font-size:14px;opacity:.9;margin-top:4px">Miércoles 13 de enero</div></div>')
    barra = (f'<div style="position:absolute;left:0;right:0;bottom:0;height:78px;background:{c["papel"]};border-top:1px solid {c["linea"]};display:flex;justify-content:space-around;padding-top:14px;font-size:12.5px;font-weight:500;color:{c["suave"]}">'
             + ''.join(f'<div style="text-align:center"><div style="width:58px;height:30px;border-radius:15px;margin:0 auto 4px;display:grid;place-items:center;{"background:"+AM if i == 0 else ""}"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="{c["barra"] if i == 0 else c["suave"]}" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">{g}</svg></div>{t}</div>' for i, (t, g) in enumerate([('Inicio', '<path d="M4 11l8-7 8 7v8a1 1 0 0 1-1 1h-4v-6h-6v6H5a1 1 0 0 1-1-1z"/>'), ('Sanes', GENTE), ('Pagos', '<path d="M7 3h10v18l-2.5-1.6L12 21l-2.5-1.6L7 21z"/><path d="M10 8h4M10 12h4"/>'), ('Perfil', '<circle cx="12" cy="8" r="3.4"/><path d="M5 20c0-3.6 3.1-6 7-6s7 2.4 7 6"/>')])) + '</div>')
    return (CSS + cab + f'<div class="ser" style="font-size:21px;padding:20px 16px 0">Hola, Carmen Luisa</div>'
            f'<div style="padding:18px 16px 0;font-size:15.5px;font-weight:600">Te toca</div>'
            f'<div style="margin:10px 16px 0;padding:2px 16px;border-radius:18px;background:{c["papel"]}">'
            + fila_ini(BILLETE, '3 cuotas por pagar', '<b style="font-weight:600;color:' + c["tinta"] + '">RD$3,500 y US$100</b>')
            + fila_ini(RECIBO, '2 pagos por confirmar', '', True) + '</div>'
            f'<div style="padding:22px 16px 0;font-size:15.5px;font-weight:600">Tus sanes</div>'
            + tarjeta_san('San de la oficina', 'Administras · en marcha', '6 personas', 'RD$1,500 por persona · próxima fecha vie 15 ene')
            + tarjeta_san('San de la familia', 'Participas · en marcha', '6 personas', '<b style="font-weight:600">US$100</b> por persona · próxima fecha sáb 30 ene') + barra)

# ---------- 5: una app SIN actualizar intenta abrir un san en dólares: solo ve el mensaje del servidor ----------
def actualiza():
    return (CSS + f'<div style="height:47px;background:{c["barra"]}"></div>'
            f'<div style="display:flex;align-items:center;gap:22px;padding:18px 16px 0">{ATRAS}<div class="ser" style="font-size:21px">Invitación</div></div>'
            f'<div style="margin:120px 28px 0;text-align:center">'
            f'<div style="width:64px;height:64px;border-radius:20px;background:{AM};display:grid;place-items:center;margin:0 auto"><svg width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="{AMT}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4v11M7 10l5 5 5-5M5 20h14"/></svg></div>'
            f'<div style="font-size:17px;line-height:1.45;margin-top:22px">Actualiza MiSan: este san es en dólares y esta versión no los muestra bien.</div>'
            f'<div style="font-size:14.5px;line-height:1.45;color:{c["suave"]};margin-top:14px">(Así lo ve quien todavía no ha actualizado. Con la versión nueva entra normal.)</div></div>')

with sync_playwright() as pw:
    br = pw.chromium.launch(); pg = br.new_page(viewport={'width': 390, 'height': 844}, device_scale_factor=2)
    for n, h in (('1-cuota-en-pesos', cuota('p')), ('2-cuota-en-dolares', cuota('d')), ('3-invitacion-en-dolares', invitacion()), ('4-inicio-dos-monedas', inicio()), ('5-actualiza-misan', actualiza())):
        pg.set_content('<!doctype html><meta charset="utf-8">' + h); pg.evaluate('document.fonts.ready'); pg.wait_for_timeout(300); pg.screenshot(path=str(OUT / f'{n}.png'))
    br.close()
print(sorted(x.name for x in OUT.iterdir()))
