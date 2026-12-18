# Maqueta «Consumo de WhatsApp en el panel»: tarjeta del back office, ancho de teléfono. Todo INVENTADO.
import pathlib
from playwright.sync_api import sync_playwright
F = pathlib.Path('/home/claude/misan-c/admin/fuentes').as_uri()
INK='#241612'; CREMA='#F7F2EE'; PAPEL='#FFFCFA'; ROJO='#A8341F'; ORO='#F2B33D'; CAFE='#4A2C22'; CAFE2='#7A5040'; BORDE='#EAD9CF'; SUAVE='#6E5148'; VERDE='#1F5134'; VERDE_BG='#D7E9DF'
dias = [4,6,5,8,9,3,2,7,8,6,9,10,4,3,8,11,7,8]
assert sum(dias) == 118 and len(dias) == 18
gratis, plantilla, total = 61, 57, 118
assert gratis + plantilla == total
mx = max(dias)
def barras():
    out = []
    for i, v in enumerate(dias):
        h = round(v / mx * 70)
        out.append(f'<div class="col"><i style="height:{h}px"></i></div>')
    return ''.join(out)
css = f'''
@font-face{{font-family:Fraunces;font-weight:600;src:url({F}/Fraunces-SemiBold.ttf)}}
@font-face{{font-family:Plex;font-weight:400;src:url({F}/IBMPlexSans-Regular.ttf)}}
@font-face{{font-family:Plex;font-weight:500;src:url({F}/IBMPlexSans-Medium.ttf)}}
@font-face{{font-family:Plex;font-weight:600;src:url({F}/IBMPlexSans-SemiBold.ttf)}}
@font-face{{font-family:Plex;font-weight:700;src:url({F}/IBMPlexSans-Bold.ttf)}}
*{{box-sizing:border-box;margin:0}}
body{{width:390px;padding:16px;background:{CREMA};color:{INK};font-family:Plex,sans-serif;-webkit-font-smoothing:antialiased;font-size:14px}}
.num{{font-variant-numeric:tabular-nums}}
.tarj{{background:{PAPEL};border:1px solid {BORDE};border-radius:16px;padding:20px 20px 16px;box-shadow:0 10px 30px rgba(36,22,18,.06)}}
.fr{{font-family:Fraunces,serif;font-weight:600}}
.eti{{font-size:12px;font-weight:700;letter-spacing:.09em;text-transform:uppercase;color:{CAFE2}}}
.cab{{display:flex;align-items:baseline;justify-content:space-between;gap:10px}}
.cab h1{{font-size:19.5px;line-height:1.1;letter-spacing:-.01em;white-space:nowrap}}
.cab span{{font-size:12.5px;color:{SUAVE};white-space:nowrap}}
.cifras{{display:flex;gap:14px;margin-top:18px}}
.cifras div{{flex:1;min-width:0;border-top:1px solid {BORDE};padding-top:12px}}
.cifras p.n{{font-size:32px;line-height:1;white-space:nowrap}} .cifras p.n small{{font-size:15px;margin-right:2px;letter-spacing:0}}
.cifras p.q{{margin-top:7px;font-size:13.5px;font-weight:600}}
.sep{{height:1px;background:{BORDE};margin:20px 0 0}}
.fila{{margin-top:16px}}
.fila .t{{display:flex;justify-content:space-between;align-items:flex-start;gap:14px}}
.fila .t b{{font-weight:500;font-size:14.5px;line-height:1.3;flex:1}}
.fila .d{{text-align:right;flex:none;line-height:1.15}} .fila .d strong{{font-size:20px;font-weight:600;display:block}} .fila .d em{{font-style:normal;font-size:12.5px;font-weight:600}}
.pista{{margin-top:9px;height:6px;border-radius:3px;background:#EFE6E0}} .pista i{{display:block;height:6px;border-radius:3px}}
.graf{{display:flex;align-items:flex-end;gap:5px;height:74px;margin-top:12px;border-bottom:1px solid {CAFE2}}}
.col{{flex:1;display:flex;align-items:flex-end;height:74px}} .col i{{display:block;width:100%;background:{INK};border-radius:3px 3px 0 0}}
.eje{{display:flex;justify-content:space-between;margin-top:6px;font-size:12px;color:{SUAVE}}}
.estado{{display:flex;gap:14px;margin-top:20px;padding-top:16px;border-top:1px solid {BORDE}}}
.estado div{{flex:1;min-width:0}} .estado p{{font-size:12.5px;color:{SUAVE}}} .estado strong{{display:flex;align-items:center;gap:7px;margin-top:3px;font-size:15px;font-weight:600}}
.pie{{margin-top:16px;font-size:12.5px;color:#8A7F79}}
'''
html = f'''<div class="tarj">
<div class="cab"><h1 class="fr">Consumo de WhatsApp</h1><span>diciembre 2026</span></div>
<div class="cifras num">
 <div><p class="n fr">42</p><p class="q">Recibidos</p></div>
 <div><p class="n fr">118</p><p class="q">Enviados</p></div>
 <div><p class="n fr"><small>US$</small>1.36</p><p class="q">Costo</p></div>
</div>
<div class="sep" style="margin-top:22px"></div>
<div class="fila num"><div class="t"><b>Respuestas dentro de la conversación</b><div class="d"><strong>{gratis}</strong><em style="color:{VERDE}">gratis</em></div></div>
 <div class="pista"><i style="width:{gratis/total*100:.1f}%;background:{INK}"></i></div></div>
<div class="fila num"><div class="t"><b>Avisos con plantilla</b><div class="d"><strong>{plantilla}</strong><em style="color:{CAFE}">US$1.36</em></div></div>
 <div class="pista"><i style="width:{plantilla/total*100:.1f}%;background:{ORO}"></i></div></div>
<div style="margin-top:26px" class="eti">Enviados por día</div>
<div class="graf" role="img" aria-label="Mensajes enviados por día, del 1 al 18 de diciembre">{barras()}</div>
<div class="eje num"><span>1 dic</span><span>máximo {mx}</span><span>18 dic</span></div>
<div class="estado">
 <div><p>Límite diario</p><strong class="num">250 personas</strong></div>
 <div><p>Calidad del número</p><strong><i style="width:9px;height:9px;border-radius:50%;background:#2E8B57;display:block"></i>Buena</strong></div>
</div>
<p class="pie">Datos de Meta · actualizado hace 12 min</p>
</div>'''
d = pathlib.Path('/tmp/lienzo-html'); d.mkdir(exist_ok=True); f = d / 'consumo.html'
f.write_text(f'<!doctype html><meta charset="utf-8"><style>{css}</style>{html}', encoding='utf-8')
out = pathlib.Path('/tmp/entrega'); out.mkdir(exist_ok=True)
with sync_playwright() as pw:
    b = pw.chromium.launch(); p = b.new_page(viewport={'width': 390, 'height': 100}, device_scale_factor=3)
    p.goto(f.as_uri()); p.wait_for_timeout(400); p.screenshot(path=str(out / 'Consumo de WhatsApp en el panel.png'), full_page=True); b.close()
print('ok')
