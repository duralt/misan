# Maqueta: «En cada fecha, ¿cuántos números cobran?» con la opción «Que la app lo cuadre». Todo inventado.
import pathlib
_t = pathlib.Path('/home/claude/lienzo/gen_atras.py').read_text()
exec(_t.split("\np1 = ")[0])
OUT = pathlib.Path('/tmp/entrega/porfecha'); OUT.mkdir(parents=True, exist_ok=True)
def op(t, s, on=False, rec=False, ult=False):
    marca = f'<i style="flex:0 0 26px;height:26px;border-radius:50%;background:{c["rojo"]};color:#fff;display:grid;place-items:center;font-style:normal;font-size:15px">✓</i>' if on else ''
    pil = f'<span style="display:inline-block;margin-left:8px;padding:2px 8px;border-radius:999px;background:{c["tinta"]};color:#F3C46B;font-size:11.5px;font-weight:600;vertical-align:2px">Recomendado</span>' if rec else ''
    return (f'<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:14px 16px;{"" if ult else "border-bottom:1px solid "+c["linea"]}">'
            f'<div><div style="font-size:17px;font-weight:500">{t}{pil}</div><div style="font-size:14.5px;color:{c["suave"]};margin-top:3px">{s}</div></div>{marca}</div>')
def grupo(h): return f'<div style="margin:14px 16px 0;border-radius:16px;background:{c["papel"]};border:1px solid {c["linea"]};overflow:hidden">{h}</div>'
def dato(k, v, ult=False): return f'<div style="display:flex;justify-content:space-between;padding:10px 0;{"" if ult else "border-bottom:1px solid "+c["linea"]};font-size:15.5px"><span style="color:{c["suave"]}">{k}</span><span style="font-weight:600">{v}</span></div>'
def paso_a_paso(v):
    def b(t, on=True): return f'<div style="width:60px;height:60px;border-radius:16px;display:grid;place-items:center;font-size:30px;font-weight:500;background:{c["tinta"] if on else c["papel"]};color:{"#fff" if on else c["tenue"]};border:1px solid {c["linea"]}">{t}</div>'
    return (f'<div style="margin:18px 16px 0;padding:18px 16px;border-radius:16px;background:{c["papel"]};border:1px solid {c["linea"]};display:flex;align-items:center;justify-content:space-between">'
            + b('−') + f'<div style="text-align:center"><div class="ser" style="font-size:44px;line-height:1">{v}</div><div style="font-size:14.5px;color:{c["suave"]};margin-top:4px">fechas</div></div>' + b('+') + '</div>')
def res(tit, filas, nota):
    h = f'<div style="margin:14px 16px 0;padding:6px 16px;border-radius:16px;background:#FBEFE9;border:1px solid #F0D5C9"><div style="padding:10px 0 6px;font-size:14px;font-weight:600">{tit}</div>'
    for i, (k, v) in enumerate(filas): h += dato(k, v, i == len(filas) - 1)
    return h + '</div>' + f'<div style="margin:10px 20px 0;font-size:13.5px;line-height:1.4;color:{c["suave"]}">{nota}</div>'
a = pantalla(7, '¿Cuántas fechas dura el san?', 'La app te propone una. Cámbiala si quieres.',
             paso_a_paso(10) + res('Tu san de 100 números de RD$1,000', [('En cada fecha se reúnen', 'RD$100,000'), ('Cobran en cada fecha', '10 números'), ('Cada número cobra', 'RD$10,000'), ('Termina', '26 de mayo de 2027')],
             'Con 100 números puede durar 4, 5, 10, 20 o 25 fechas: son las que reparten parejo.'), True, True, '')
b = pantalla(7, '¿Cuántas fechas dura el san?', 'La app te propone una. Cámbiala si quieres.',
             paso_a_paso(20) + res('Tu san de 100 números de RD$1,000', [('En cada fecha se reúnen', 'RD$100,000'), ('Cobran en cada fecha', '5 números'), ('Cada número cobra', 'RD$20,000'), ('Termina', '26 de octubre de 2027')],
             'Con 100 números puede durar 4, 5, 10, 20 o 25 fechas: son las que reparten parejo.'), True, True, '')
with sync_playwright() as pw:
    br = pw.chromium.launch(); pg = br.new_page(viewport={'width': 390, 'height': 844}, device_scale_factor=2)
    for n, h in (('3-cuantas-fechas-dura', a), ('4-al-tocar-mas', b)):
        pg.set_content('<!doctype html><meta charset="utf-8">' + h); pg.evaluate('document.fonts.ready'); pg.wait_for_timeout(300); pg.screenshot(path=str(OUT / f'{n}.png'))
    br.close()
print('ok')
