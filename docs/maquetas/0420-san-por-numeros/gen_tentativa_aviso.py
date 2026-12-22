# Maquetas: fecha tentativa al tomar números y aviso tras la rifa. Todo inventado.
import pathlib
_t = pathlib.Path('/home/claude/misan/docs/maquetas/0420-san-por-numeros/gen_atras.py').read_text()
_t = _t.replace('/home/claude/misan-c/admin/fuentes', '/home/claude/misan/admin/fuentes')
exec(_t.split("\np1 = ")[0])
OUT = pathlib.Path('/tmp/entrega/tentativa')
S, L, R, T, P = c['suave'], c['linea'], c['rojo'], c['tinta'], c['papel']
OK = f'<i style="flex:0 0 26px;height:26px;border-radius:50%;background:{R};color:#fff;display:grid;place-items:center;font-style:normal;font-size:15px">✓</i>'

def cab(barra, paso, titulo, ayuda):
    return (CSS + f'<div style="height:47px;background:{c["barra"]}"></div>'
        f'<div style="display:flex;align-items:center;gap:22px;padding:16px 16px 0">{ATRAS}<div><div class="ser" style="font-size:21px">{barra}</div>'
        f'<div style="font-size:13px;font-weight:500;color:{S};margin-top:1px">San de la oficina</div></div></div>'
        f'<div style="padding:18px 16px 0">' + (f'<div style="font-size:13.5px;font-weight:500;color:{S}">{paso}</div>' if paso else '') +
        f'<div class="ser" style="font-size:25px;line-height:1.15;margin-top:10px">{titulo}</div>'
        f'<div style="font-size:15.5px;line-height:1.4;color:{S};margin-top:8px">{ayuda}</div></div>')
def pie(boton, nota=''):
    return (f'<div style="position:absolute;left:0;right:0;bottom:0;background:{P};border-top:1px solid {L};padding:12px 16px 30px">'
        + (f'<div style="text-align:center;font-size:14px;color:{S};margin-bottom:10px">{nota}</div>' if nota else '')
        + f'<div style="display:flex;gap:10px"><div style="flex:0 0 116px;height:54px;border-radius:14px;border:1.5px solid {L};background:{P};display:flex;align-items:center;justify-content:center;gap:8px;font-weight:600;font-size:16px">{FLECHA}Atrás</div>'
        f'<div style="flex:1;height:54px;border-radius:14px;display:grid;place-items:center;font-weight:600;font-size:16.5px;background:{R};color:#fff">{boton}</div></div></div>')

FECHAS = [('12 de enero', 2), ('28 de enero', 0), ('12 de febrero', 1), ('28 de febrero', 0), ('12 de marzo', 5),
          ('28 de marzo', 1), ('12 de abril', 0), ('28 de abril', 3), ('12 de mayo', 1), ('28 de mayo', 4)]
def tentativa(sel):
    igual = sel is None
    h = (f'<div style="margin:14px 16px 0;padding:11px 14px;border-radius:14px;background:#FBEFE9;border:1px solid #F0D5C9;display:flex;justify-content:space-between;align-items:center;font-size:15px">'
         f'<span>Llevas <b>3 números</b> · cobras <b>RD$30,000</b></span><span style="font-weight:600;color:{R}">Cambiar</span></div>')
    h += (f'<div style="margin:12px 16px 0;padding:13px 16px;border-radius:16px;background:{P};border:{"2px solid "+R if igual else "1px solid "+L};display:flex;justify-content:space-between;align-items:center">'
          f'<div><div style="font-size:17px;font-weight:600">Me da igual</div><div style="font-size:14.5px;color:{S};margin-top:2px">La rifa decide mi fecha.</div></div>{OK if igual else ""}</div>')
    h += f'<div style="margin:16px 16px 0;font-size:14px;font-weight:500;color:{S}">O dinos cuál prefieres</div>'
    h += '<div style="margin:8px 16px 0;display:grid;grid-template-columns:1fr 1fr;gap:8px">'
    for f, n in FECHAS:
        on = f == sel
        pid = 'Nadie la ha pedido' if n == 0 else (f'La pidió 1' if n == 1 else f'La pidieron {n}')
        if on: pid = f'La pidieron {n + 1}, contigo'
        h += (f'<div style="padding:8px 12px;border-radius:13px;background:{P};border:{"2px solid "+R if on else "1px solid "+L};display:flex;justify-content:space-between;align-items:center">'
              f'<div><div style="font-size:15.5px;font-weight:{600 if on else 500}">{f}</div><div style="font-size:12.5px;color:{R if n >= 3 or on else c["tenue"]};margin-top:1px">{pid}</div></div>'
              + (OK.replace('26px', '22px').replace('15px', '13px') if on else '') + '</div>')
    return h + '</div>'
AY = 'Si varios piden la misma fecha, se sortea entre ellos. No es seguro: se hará lo posible.'
p1 = cab('Invitación', 'Paso 2 de 2', '¿Cuándo prefieres cobrar?', AY) + tentativa(None) + pie('Aceptar invitación')
p2 = cab('Invitación', 'Paso 2 de 2', '¿Cuándo prefieres cobrar?', AY) + tentativa('12 de marzo') + pie('Aceptar invitación')

def persona(ini, nombre, fecha, ult=False):
    return (f'<div style="display:flex;align-items:center;gap:12px;padding:12px 14px;{"" if ult else "border-bottom:1px solid "+L}">'
            f'<div style="flex:0 0 40px;height:40px;border-radius:50%;background:#EFE6E0;display:grid;place-items:center;font-weight:600;font-size:14.5px;color:{S}">{ini}</div>'
            f'<div style="flex:1"><div style="font-size:16px;font-weight:500">{nombre}</div><div style="font-size:14.5px;color:{S};margin-top:1px">Cobra el <b style="color:{T}">{fecha}</b></div></div>'
            f'<div style="padding:8px 12px;border-radius:999px;border:1.5px solid {R};color:{R};font-weight:600;font-size:14px">Pedir cambio</div></div>')
def aviso():
    h = (CSS + f'<div style="height:47px;background:{c["barra"]}"></div>'
         f'<div style="display:flex;align-items:center;gap:22px;padding:16px 16px 0">{ATRAS}<div><div class="ser" style="font-size:21px">Tu fecha de cobro</div>'
         f'<div style="font-size:13px;font-weight:500;color:{S};margin-top:1px">San de la oficina</div></div></div>')
    h += (f'<div style="margin:18px 16px 0;padding:18px 18px 16px;border-radius:18px;background:{c["barra"]};color:#fff">'
          f'<div style="font-size:13.5px;font-weight:500;opacity:.85">Ya se hizo la rifa</div>'
          f'<div class="ser" style="font-size:29px;line-height:1.1;margin-top:6px">Te toca el 12 de enero</div>'
          f'<div style="font-size:15px;margin-top:8px;opacity:.92">Ese día cobras RD$30,000 por tus 3 números.</div></div>')
    h += (f'<div style="margin:10px 16px 0;padding:12px 14px;border-radius:14px;background:#FBEFE9;border:1px solid #F0D5C9;font-size:14.5px;line-height:1.4">'
          f'Pediste el <b>12 de marzo</b>. La pidieron 6 personas y cabían 3: se sorteó y no saliste.</div>')
    h += (f'<div style="margin:22px 16px 0"><div class="ser" style="font-size:21px">¿Prefieres otra fecha?</div>'
          f'<div style="font-size:15px;line-height:1.4;color:{S};margin-top:6px">Puedes cambiar con quienes llevan 3 números, igual que tú.</div></div>')
    h += (f'<div style="margin:12px 16px 0;border:1px solid {L};border-radius:16px;background:{P};overflow:hidden">'
          + persona('MR', 'Marta Reyes', '28 de enero') + persona('JS', 'Julio Santana', '12 de marzo') + persona('RP', 'Rosa Peña', '28 de abril', True) + '</div>')
    h += f'<div style="margin:12px 20px 0;font-size:13.5px;line-height:1.4;color:{S}">La otra persona tiene que aceptar y después lo aprueba quien organiza. Puedes pedirlo más tarde en «Cambiar mi turno».</div>'
    return h
PIE1 = (f'<div style="position:absolute;left:0;right:0;bottom:0;background:{P};border-top:1px solid {L};padding:12px 16px 30px">'
        f'<div style="height:54px;border-radius:14px;display:grid;place-items:center;font-weight:600;font-size:16.5px;background:{R};color:#fff">Me quedo con el 12 de enero</div></div>')
p3 = aviso() + PIE1
def lado(quien, hoy, nueva):
    return (f'<div style="flex:1;padding:12px 14px;border-radius:14px;background:{c["fondo"]};border:1px solid {L}"><div style="font-size:13.5px;font-weight:500;color:{S}">{quien}</div>'
            f'<div style="font-size:14px;color:{c["tenue"]};text-decoration:line-through;margin-top:6px">{hoy}</div><div class="ser" style="font-size:19px;margin-top:2px">{nueva}</div></div>')
hoja = (f'<div style="position:absolute;inset:0;background:rgba(36,22,18,.5)"></div>'
        f'<div style="position:absolute;left:0;right:0;bottom:0;background:{P};border-radius:24px 24px 0 0;padding:10px 16px 30px">'
        f'<div style="width:44px;height:5px;border-radius:3px;background:{L};margin:0 auto 18px"></div>'
        f'<div class="ser" style="font-size:23px;line-height:1.15">¿Pedirle el cambio a Marta Reyes?</div>'
        f'<div style="display:flex;gap:10px;margin-top:16px">' + lado('Tú cobrarías el', '12 de enero', '28 de enero') + lado('Marta cobraría el', '28 de enero', '12 de enero') + '</div>'
        f'<div style="margin-top:12px;font-size:14.5px;line-height:1.4;color:{S}">Los dos llevan 3 números y cobran RD$30,000: las dos fechas siguen cuadradas.</div>'
        f'<div style="margin-top:8px;font-size:14.5px;line-height:1.4;color:{S}">Le pediremos a Marta que acepte. Después lo aprueba quien organiza (Carmen Díaz).</div>'
        f'<div style="margin-top:18px;height:54px;border-radius:14px;display:grid;place-items:center;font-weight:600;font-size:16.5px;background:{R};color:#fff">Pedir el cambio</div>'
        f'<div style="margin-top:8px;height:48px;display:grid;place-items:center;font-weight:600;font-size:16px;color:{S}">Ahora no</div></div>')
p4 = aviso() + PIE1 + hoja
with sync_playwright() as pw:
    br = pw.chromium.launch(); pg = br.new_page(viewport={'width': 390, 'height': 844}, device_scale_factor=2)
    for n, h in (('5-fecha-tentativa-me-da-igual', p1), ('6-fecha-tentativa-pide-una', p2), ('7-aviso-tras-la-rifa', p3), ('8-pedir-el-cambio', p4)):
        pg.set_content('<!doctype html><meta charset="utf-8">' + h); pg.evaluate('document.fonts.ready'); pg.wait_for_timeout(300); pg.screenshot(path=str(OUT / f'{n}.png'))
    br.close()
print('ok')
