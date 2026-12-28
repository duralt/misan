#!/usr/bin/env python3
"""Pruebas de las 12 páginas públicas (es, en, fr) con Playwright + chromium. No sale nada a internet.
Además: la página sin JavaScript y lo que se baja en la segunda página, axe, zonas táctiles de 44 px, «Saltar al contenido», letra del navegador al 150 %, 404.html, íconos y datos para buscadores.
Uso: python3 portada/probar_idiomas.py [--capturas CARPETA]
     python3 portada/probar_idiomas.py --repintar   vuelve a escribir #app en index.html desde TPL (recursos/portada.<huella>.js); después, traducir.py
NO es parte del sitio (no se publica)."""
import functools, http.server, json, pathlib, re, sys, threading
from axe_playwright_python.sync_playwright import Axe
from playwright.sync_api import sync_playwright

RAIZ = pathlib.Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(RAIZ))
import traducir  # noqa: E402


class Calla(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def copyfile(self, src, dst):
        try:
            super().copyfile(src, dst)
        except (BrokenPipeError, ConnectionResetError):
            pass  # el navegador cierra a medias la descarga de un vídeo


srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Calla, directory=str(RAIZ)))
threading.Thread(target=srv.serve_forever, daemon=True).start()
BASE = "http://127.0.0.1:%d" % srv.server_address[1]
CAP = pathlib.Path(sys.argv[2]) if sys.argv[1:2] == ["--capturas"] else None
LOC = {"es": "es-DO", "en": "en-US", "fr": "fr-FR"}
AHORA = "2026-12-24T10:00:00"
fallos, bien = [], 0


def exige(ok, msg):
    global bien
    if ok:
        bien += 1
    else:
        fallos.append(msg)


def abre(b, url, idioma="es", ancho=390, alto=844, quieto=True, pre=False):
    ctx = b.new_context(viewport={"width": ancho, "height": alto}, locale=LOC[idioma], reduced_motion="reduce" if quieto else "no-preference")
    pg = ctx.new_page()
    pg.errores = []
    pg.on("pageerror", lambda e: pg.errores.append(str(e)))
    pg.on("console", lambda m: pg.errores.append(m.text) if m.type == "error" else None)

    def pide(route):
        u = route.request.url
        if u.startswith(BASE):
            return route.continue_()
        pg.errores.append("petición externa: " + u)
        route.abort()
    pg.route("**/*", pide)
    pg.clock.set_fixed_time(AHORA)
    if pre:
        pg.add_init_script("window.__MISAN_PRE__=true")
    pg.goto(BASE + url)
    pg.wait_for_timeout(150)
    return ctx, pg


def repintar():
    """#app de la portada en español = TPL pintada con el estado inicial en modo PRE. Los bloques data-fijo quedan como están."""
    r = RAIZ / "index.html"
    with sync_playwright() as pw:
        b = pw.chromium.launch()
        ctx, pg = abre(b, "/", pre=True)
        assert not pg.errores, pg.errores
        app = pg.evaluate("document.getElementById('app').innerHTML")
        b.close()
    src = r.read_text(encoding="utf-8")
    a, z = src.index('<div id="app">') + len('<div id="app">'), src.rindex('</div>\n<script defer src="recursos/portada.')
    r.write_text(src[:a] + re.sub(r"\n{3,}", "\n\n", re.sub(r"\n\n(?=<(?:button|/div))", "\n", app)) + src[z:], encoding="utf-8")
    print("Escrito portada/index.html. Ahora corre: python3 -I portada/traducir.py")


if sys.argv[1:2] == ["--repintar"]:
    repintar()
    sys.exit(0)


def paginas(b):
    for pag in traducir.PAGINAS:
        for i in LOC:
            for ancho in (320, 390, 1280):
                ruta = traducir.ruta(i, pag)
                donde = "%s a %d px" % (ruta, ancho)
                ctx, pg = abre(b, ruta, i, ancho)
                exige(not pg.errores, "%s: %s" % (donde, pg.errores))
                d = pg.evaluate("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
                exige(d[0] == d[1], "%s: desborda (%s)" % (donde, d))
                cab = pg.evaluate("""()=>[...document.querySelectorAll('header a, header .idi a')].filter(a=>a.offsetParent)
                    .map(a=>a.getBoundingClientRect()).filter(r=>r.right>innerWidth+0.5||r.left<-0.5).length""")
                exige(cab == 0, "%s: la cabecera se sale" % donde)
                exige(pg.locator("html").get_attribute("lang")[:2] == i, donde + ": lang")
                hrefs = [a.get_attribute("href") for a in pg.locator(".idi").first.locator("a").all()]
                exige(hrefs == [traducir.ruta(x, pag) for x in LOC], "%s: selector %s" % (donde, hrefs))
                vis = [x.is_visible() for x in pg.locator(".idi").all()]
                exige(len(vis) == 2 and all(vis), "%s: el selector debe verse arriba y en el pie (%s)" % (donde, vis))
                exige(pg.locator(".idi a[aria-current]").first.get_attribute("lang") == i, donde + ": idioma marcado")
                exige(pg.locator("link[rel=canonical]").get_attribute("href") == "https://misan.do" + ruta, donde + ": canonical")
                exige(pg.locator("link[rel=alternate]").count() == 4, donde + ": hreflang")
                if CAP:
                    CAP.mkdir(parents=True, exist_ok=True)
                    n = "%s-%s-%d" % (pag.strip("/") or "portada", i, ancho)
                    pg.screenshot(path=str(CAP / (n + ".png")))
                    pg.screenshot(path=str(CAP / (n + "-entera.png")), full_page=True)
                ctx.close()


def coherencia(b):
    """#app tal como está escrito = lo que pinta la plantilla (TPL, en recursos/portada.*.js) en modo PRE. Si no, la página «salta» al primer clic."""
    for i in LOC:
        ctx, pg = abre(b, traducir.ruta(i, ""), i, pre=True)
        crudo = pg.evaluate("""async()=>{const t=await (await fetch(location.href)).text();
          const d=new DOMParser().parseFromString(t,'text/html');const lee=r=>{const o=[];const w=document.createTreeWalker(r,5);let n;
          while(n=w.nextNode()){if(n.nodeType===3){const v=n.nodeValue.trim();if(v)o.push(v)}
            else for(const a of n.attributes)if(!/^(data-h|data-hc|style|class|data-estado)$/.test(a.name))o.push(n.nodeName+' '+a.name+'='+a.value)}return o};
          const f=r=>{r.querySelectorAll('[data-fijo]').forEach(e=>e.remove());return lee(r)};
          return [f(d.getElementById('app')),f(document.getElementById('app').cloneNode(true))]}""")
        dif = [(x, y) for x, y in zip(*crudo) if x != y]
        exige(len(crudo[0]) == len(crudo[1]) and not dif, "%s: #app y la plantilla no coinciden: %s" % (i, dif[:3]))
        ctx.close()


def liviana(b):
    """Sin JavaScript se lee todo y el almanaque enseña el ejemplo; y la segunda página solo baja su HTML."""
    for i in LOC:
        for ancho in (390, 1280):
            ctx = b.new_context(viewport={"width": ancho, "height": 844}, locale=LOC[i], java_script_enabled=False)
            pg = ctx.new_page()
            pg.goto(BASE + traducir.ruta(i, ""))
            exige(pg.locator(".j-d").is_visible() and pg.locator(".j-d").inner_text() == "15" and "15" in pg.locator(".res-fecha").inner_text()
                  and pg.locator(".res-llegan").inner_text().endswith("RD$9,000") and pg.locator(".talones").first.locator("i").count() == 6,
                  "%s a %d sin JavaScript: el almanaque debe enseñar el ejemplo" % (i, ancho))
            exige([pg.locator(".puesto").count(), pg.locator(".puesto.tu .p-num").inner_text()] == [10, "7"], "%s a %d sin JavaScript: los turnos" % (i, ancho))
            exige(pg.locator("h1").is_visible() and pg.locator("#fortalezas li").count() == 6 and pg.locator("footer nav:not(.idi) a").count() == 5,
                  "%s a %d sin JavaScript: falta contenido" % (i, ancho))
            exige(all(q.is_visible() for q in pg.locator(".faq-q").all()) and pg.locator(".faq-q").count() == 22 and not pg.locator(".temas").is_visible()
                  and [x.is_visible() for x in pg.locator(".faq-g>h3").all()] == [True] * 3, "%s a %d sin JavaScript: las 22 preguntas, con el título de cada tema" % (i, ancho))
            pg.locator(".faq-q").last.click()
            exige(pg.locator(".faq-a").last.is_visible(), "%s a %d sin JavaScript: las respuestas se abren" % (i, ancho))
            pg.locator("details.idi summary").click()
            exige(pg.locator("details.idi a").nth(2).is_visible(), "%s a %d sin JavaScript: el idioma se puede cambiar" % (i, ancho))
            ctx.close()
        ctx, pg = abre(b, traducir.ruta(i, ""), i, quieto=False)
        pg.wait_for_load_state("networkidle")
        vistos = set(pg.evaluate("performance.getEntriesByType('resource').map(r=>r.name)"))
        for pag in traducir.LEGALES:
            pg.goto(BASE + traducir.ruta(i, pag), wait_until="networkidle")
            nuevos = {u for u in pg.evaluate("performance.getEntriesByType('resource').map(r=>r.name)") if not re.search(r"^data:|favicon|icono-|webmanifest", u)} - vistos
            exige(not nuevos, "%s: después de la portada, /%s baja algo más que su HTML: %s" % (i, pag, sorted(nuevos)))
        ctx.close()


def primera_vista(b):
    """Con el CSS en línea (antes de que lleguen las hojas completas) lo de arriba ya está en su sitio: ni parpadeo ni saltos."""
    CAJAS = """s=>[...document.querySelectorAll(s)].filter(e=>e.checkVisibility()).map(e=>{const r=e.getBoundingClientRect(),c=getComputedStyle(e);
      return [e.className||e.nodeName,...[r.x,r.y,r.width,r.height].map(Math.round),c.color,c.backgroundColor,c.fontSize,c.fontWeight].join(' ')})"""
    for pag, sel in (("", "header,header *:not(svg *),.hero,.hero *:not(svg *),.franja-f *"), ("encuesta/", "header,header *:not(svg *)")):
        for i in LOC:
            for ancho in (360, 390, 1280):
                visto = []
                for solo_critico in (True, False):
                    ctx = b.new_context(viewport={"width": ancho, "height": 844}, locale=LOC[i], java_script_enabled=False)
                    pg = ctx.new_page()
                    if solo_critico:
                        pg.route("**/recursos/*.css", lambda r: r.abort())
                    pg.goto(BASE + traducir.ruta(i, pag))
                    pg.wait_for_timeout(250)
                    visto.append(pg.evaluate(CAJAS, sel))
                    ctx.close()
                dif = [(x, y) for x, y in zip(*visto) if x != y]
                exige(len(visto[0]) == len(visto[1]) > 5 and not dif, "%s a %d: con el CSS crítico se ve distinto: %s" % (traducir.ruta(i, pag), ancho, dif[:3]))


ESPERA = {
    "en": {"fecha": "Wednesday, April 7", "corta": "Feb 7", "freq": "Payouts are monthly, on the 7th.", "llegan": "You get RD$20,000",
           "barra": "Turn 04 · Apr 7, 2027", "com": "With a 10% commission, RD$2,500 comes off every turn except the organizer’s: RD$2,500 × 9 = RD$22,500 over the whole san. Everyone sees it before joining."},
    "fr": {"fecha": "mercredi 7 avril", "corta": "7 févr.", "freq": "Un versement par mois, le 7.", "llegan": "Vous recevez RD$20,000",
           "barra": "Tour 04 · 7 avr. 2027", "com": "Avec 10\u00a0% de commission, RD$2,500 sont déduits de chaque tour, sauf celui de l’organisateur\u00a0: RD$2,500 × 9 = RD$22,500 sur tout le san. Tout le monde la voit avant d’entrer."},
}


def texto(pg, sel):
    return pg.locator(sel).first.inner_text().replace("\n", " ").strip()


def calculadora(b):
    for i, e in ESPERA.items():
        ctx, pg = abre(b, traducir.ruta(i, ""), i)
        vistos = set()

        def mira():
            vistos.update(pg.evaluate("""()=>{const o=[];const c=document.getElementById('app').cloneNode(true);c.querySelectorAll('.idi').forEach(e=>e.remove());const w=document.createTreeWalker(c,5);let n;
              while(n=w.nextNode()){if(n.nodeType===3)o.push(n.nodeValue);else for(const a of ['aria-label','placeholder'])if(n.hasAttribute(a))o.push(n.getAttribute(a))}return o}"""))
        pg.fill("#otro-monto", "2500")
        pg.locator(".c-freq .chip").nth(2).click()
        pg.fill("#primer-cobro", "2027-01-07")
        pg.locator(".puesto").nth(3).click()
        exige(texto(pg, ".res-llegan").endswith("RD$22,500"), "%s: sin comisión: %s" % (i, texto(pg, ".res-llegan")))
        for _ in range(10):
            pg.locator(".c-com .mas").click()
        exige(texto(pg, ".res-fecha").replace("\u00a0", " ") == e["fecha"], "%s: fecha %s" % (i, texto(pg, ".res-fecha")))
        exige(re.sub(r"RD\$\s+", "RD$", texto(pg, ".res-llegan")) == e["llegan"], "%s: llegan %s" % (i, texto(pg, ".res-llegan")))
        exige(texto(pg, ".c-freq p") == e["freq"], "%s: frecuencia %s" % (i, texto(pg, ".c-freq p")))
        exige(pg.locator(".p-fecha").nth(1).inner_text() == e["corta"], "%s: corta %s" % (i, pg.locator(".p-fecha").nth(1).inner_text()))
        exige(pg.locator(".barra-1").text_content() == e["barra"], "%s: barra %s" % (i, pg.locator(".barra-1").text_content()))
        exige(pg.locator(".notas p").nth(1).inner_text() == e["com"], "%s: comisión %s" % (i, pg.locator(".notas p").nth(1).inner_text()))
        exige(pg.locator(".j-d").inner_text() == "7" and pg.locator(".dias .tu").all_inner_texts() == ["7"], i + ": la hoja y el mes marcan tu fecha")
        exige("cuota=2500&numeros=10&frecuencia=mensual&primero=2027-01-07" in pg.locator("[data-cta]").first.get_attribute("href"), i + ": enlace a la app")
        # los códigos son los mismos en todos los idiomas y no queda español en ningún estado
        for f in range(3):
            pg.locator(".c-freq .chip").nth(f).click()
            for dia in ("2027-01-01", "2027-02-28", "2027-01-31", "2027-03-22", "2020-01-01", "2027-12-13"):
                pg.fill("#primer-cobro", dia)
                mira()
        for n in (0, 1, 2, 3, 5):
            pg.locator(".puesto").nth(n).click()
            mira()
        for n in range(pg.locator(".meta").count()):
            pg.locator(".meta").nth(n).click()
            mira()
        pg.fill("#otro-monto", "0")
        mira()
        malos = [(traducir.queda_espanol(t, i), t.strip()) for t in vistos if t.strip() not in traducir.FIJOS and traducir.queda_espanol(t, i)]
        exige(not malos, "%s: español al usar la calculadora: %s" % (i, malos[:4]))
        d = pg.evaluate("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
        exige(d[0] == d[1] and not pg.errores, "%s: tras usarla: %s %s" % (i, d, pg.errores))
        ctx.close()


def almanaque(b):
    """Tocar un turno cambia la hoja, la fecha y el monto; al abrir pasan unas hojas y se quedan en tu fecha; con «reducir movimiento», ninguna."""
    ctx, pg = abre(b, "/", "es")
    exige(pg.locator(".vuela>div").count() == 0, "con «reducir movimiento» no cae ninguna hoja")
    for n, dia, fecha, talones, quedan in ((1, "15", "viernes 15 de enero", 0, 4), (4, "28", "domingo 28 de febrero", 3, 4), (10, "30", "domingo 30 de mayo", 6, 0)):
        pg.locator(".puesto").nth(n - 1).click()
        visto = [pg.locator(".j-d").inner_text(), texto(pg, ".res-fecha").replace("\u00a0", " "), pg.locator(".taco .talones i").count(), pg.locator(".quedan i").count(),
                 pg.locator(".puesto[aria-pressed=true] .p-num").inner_text(), pg.locator(".dias .tu").inner_text()]
        exige(visto == [dia, fecha, talones, quedan, str(n), dia], "turno %d: %s" % (n, visto))
    pg.locator(".c-freq .chip").nth(2).click()  # mensual, 10 meses: se ven seis, con el tuyo, y un botón para los demás
    exige([pg.locator(".mes").count(), pg.locator(".dias .tu").count()] == [6, 1], "seis meses, con el tuyo dentro")
    pg.locator(".ver-m").click()
    exige([pg.locator(".mes").count(), pg.locator(".dias .c").count(), pg.locator(".ver-m").get_attribute("aria-expanded")] == [10, 10, "true"], "todos los meses")
    for _ in range(10):
        pg.locator(".c-num .mas").click()
    pg.locator(".puesto").nth(19).click()
    exige(texto(pg, ".res-fecha").endswith("de 2028"), "si falta casi un año, la fecha lleva el año: " + texto(pg, ".res-fecha"))
    d = pg.evaluate("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
    exige(d[0] == d[1] and not pg.errores, "20 turnos: %s %s" % (d, pg.errores))
    ctx.close()
    for ancho in (390, 1280):
        ctx, pg = abre(b, "/", "es", ancho, quieto=False)
        exige(pg.locator(".vuela>div").count() == 4 and pg.locator(".res-fecha").first.inner_text().replace("\u00a0", " ") == "jueves 15 de abril", "al abrir pasan cuatro hojas y la fecha ya se lee")
        pg.wait_for_timeout(1500)
        exige(pg.locator(".vuela>div").count() == 0, "las hojas se van solas")
        pg.locator(".puesto").nth(8).click()
        exige(pg.locator(".vuela>div").count() == 1 and pg.locator(".j-d").first.inner_text() == "15", "al tocar un turno cae la hoja de antes")
        d = pg.evaluate("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
        exige(d[0] == d[1] and not pg.errores, "a %d, con la hoja cayendo: %s %s" % (ancho, d, pg.errores))
        ctx.close()


def desplegable(b):
    """El selector de idioma de arriba: se abre, cabe en la pantalla, sus zonas miden 44 px, axe lo da por bueno y Escape lo cierra."""
    for pag in traducir.PAGINAS:
        for i in LOC:
            ctx, pg = abre(b, traducir.ruta(i, pag), i, 320)
            pg.locator("details.idi summary").click()
            r = [a.bounding_box() for a in pg.locator("details.idi a").all()]
            exige(len(r) == 3 and all(x and x["height"] >= 44 and x["x"] >= 0 and x["x"] + x["width"] <= 320 for x in r), "idiomas en %s: %s" % (traducir.ruta(i, pag), r))
            encima = pg.evaluate("()=>[...document.querySelectorAll('details.idi a')].every(a=>{const r=a.getBoundingClientRect();return a.contains(document.elementFromPoint(r.x+r.width/2,r.y+r.height/2))})")
            exige(encima, "%s: algo tapa la lista de idiomas" % traducir.ruta(i, pag))
            if i == "es":
                graves = [v["id"] for v in Axe().run(pg, options=AXE).response["violations"] if v["impact"] in ("serious", "critical")]
                exige(not graves, "axe con los idiomas abiertos en /%s: %s" % (pag, graves))
            if pag == "":
                pg.keyboard.press("Escape")
                exige(pg.locator("details.idi[open]").count() == 0, "Escape cierra los idiomas")
            ctx.close()


def subtitulos(b):
    """En /fr/ y /en/ la pista de ese idioma sale encendida; en español, apagada; sin subtítulos, ninguna pista."""
    PISTAS = "()=>[...document.getElementById('vd-video').textTracks].map(t=>[t.language,t.mode,t.cues?t.cues.length:0])"
    for i in LOC:
        ctx, pg = abre(b, traducir.ruta(i, ""), i)
        pg.locator('.vd-item[data-hv]').click()
        pg.wait_for_timeout(600)
        t = pg.evaluate(PISTAS)
        exige([x[0] for x in t] == ["es", "en", "fr"], "%s: pistas de «cómo funciona»: %s" % (i, t))
        encendidas = [x for x in t if x[1] == "showing"]
        if i == "es":
            exige(not encendidas and all(x[1] == "disabled" for x in t), "es: los subtítulos deben estar apagados: %s" % t)
        else:
            exige([x[0] for x in encendidas] == [i] and encendidas[0][2] == 96, "%s: debe salir encendida solo su pista, con 96 entradas: %s" % (i, t))
        pg.locator('.vd-item:not([data-sub-es])').first.click()
        pg.wait_for_timeout(300)
        exige(pg.evaluate(PISTAS) == [] and pg.locator("#vd-video track").count() == 0, "%s: un vídeo sin subtítulos no lleva pistas" % i)
        pg.locator('.vd-item[data-sub-es]').first.click()
        pg.wait_for_timeout(600)
        t = pg.evaluate(PISTAS)
        exige(len(t) == 3 and [x[0] for x in t if x[1] == "showing"] == ([] if i == "es" else [i]), "%s: al volver a «crear un san»: %s" % (i, t))
        ctx.close()


def aviso(b):
    for i, t in (("en", "Read this page in English"), ("fr", "Lire cette page en français")):
        for pag in ("", "encuesta/"):
            ctx, pg = abre(b, "/" + pag + "?o=x1", i)
            exige(pg.locator(".en-tu:visible").count() == 1 and pg.locator(".en-tu a:visible").inner_text() == t and pg.locator(".en-tu:visible").get_attribute("lang") == i, "aviso en /%s para %s" % (pag, i))
            exige(pg.locator(".en-tu a:visible").get_attribute("href").split(BASE)[-1] == traducir.ruta(i, pag) + "?o=x1", "enlace del aviso")
            pg.locator(".en-tu button:visible").click()
            exige((pg.locator(".en-tu:visible").count() == 0), "el aviso se cierra")
            pg.reload()
            exige((pg.locator(".en-tu:visible").count() == 0) and not ctx.cookies(), "el aviso cerrado se recuerda, sin cookies")
            ctx.close()
    ctx, pg = abre(b, "/", "es")
    exige((pg.locator(".en-tu:visible").count() == 0), "con el navegador en español no hay aviso")
    ctx.close()
    ctx, pg = abre(b, "/en/", "fr")
    exige(pg.locator(".en-tu").count() == 0, "el aviso es solo de las páginas en español")
    ctx.close()


# Zona táctil REAL de cada enlace, botón o campo: desde el centro se avanza en las cuatro direcciones mientras el toque
# le siga llegando a él (cuenta rellenos y pseudo-elementos, y descuenta lo que otro elemento le tape).
# Chromium redondea el punto a píxeles enteros: junto al borde de la pantalla, 44 px exactos se miden como 43.45.
ZONAS = """()=>{const malas=[];let n=0;
  for(const el of document.querySelectorAll('a[href],button,input,select,textarea,summary,[role=button]')){
    if(el.matches('.salta')||!el.checkVisibility({visibilityProperty:true,opacityProperty:true}))continue;
    const caja=el.closest('label')||el;
    caja.scrollIntoView({block:'center',behavior:'instant'});
    const r=[...caja.getClientRects()].sort((a,b)=>b.width*b.height-a.width*a.height)[0];
    if(!r||r.width<2)continue;
    n++;
    const x=r.left+r.width/2,y=r.top+r.height/2;
    const da=(px,py)=>{const e=document.elementFromPoint(px,py);return !!e&&(caja.contains(e)||e===caja)};
    const va=(dx,dy)=>{let k=0;for(const p of [1,.05])while(k<60&&da(x+dx*(k+p),y+dy*(k+p)))k+=p;return k};
    const an=va(-1,0)+va(1,0),al=va(0,-1)+va(0,1);
    if(an<43.4||al<43.4)malas.push((el.getAttribute('aria-label')||el.textContent.trim()||el.id).slice(0,40)+' '+an.toFixed(2)+'×'+al.toFixed(2))}
  window.scrollTo(0,0);return [n,malas]}"""
AXE = {"resultTypes": ["violations"], "rules": {"label-content-name-mismatch": {"enabled": True}}}


def accesible(b):
    for ruta, i in (("/", "es"), ("/en/", "en"), ("/fr/", "fr"), ("/encuesta/", "es"), ("/terminos/", "es"), ("/privacidad/", "es"), ("/404.html", "es"),
                    ("/", "en"), ("/encuesta/", "en")):  # las dos últimas: página en español con el aviso de idioma a la vista
        donde = "%s (navegador en %s)" % (ruta, i)
        for ancho in (320, 390, 1280) if ruta == "/404.html" else (390,):
            ctx, pg = abre(b, ruta, i, ancho)
            pg.wait_for_timeout(400)
            graves = [(v["id"], v["impact"], [n["target"] for n in v["nodes"]][:3]) for v in Axe().run(pg, options=AXE).response["violations"]
                      if v["impact"] in ("serious", "critical")]
            exige(not graves, "axe en %s: %s" % (donde, graves))
            n, malas = pg.evaluate(ZONAS)
            exige(n > 2 and (not malas or ancho == 1280), "zona táctil menor de 44 px en %s a %d: %s" % (donde, ancho, malas))
            d = pg.evaluate("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
            exige(d[0] == d[1] and not pg.errores, "%s a %d: %s %s" % (donde, ancho, d, pg.errores))
            if ruta != "/404.html":
                exige(pg.evaluate("document.querySelector('a[href],button,input,[tabindex=\"0\"]').className") == "salta", donde + ": «Saltar al contenido» no es el primero")
                if ruta == "/encuesta/":  # al abrir, la encuesta ya pone el foco en su título
                    pg.locator(".salta").focus()
                else:
                    pg.keyboard.press("Tab")
                f = pg.evaluate("()=>{const e=document.activeElement,r=e.getBoundingClientRect();return [e.className,r.top>=0&&r.left>=0&&r.height>=44]}")
                exige(f == ["salta", True], "%s: «Saltar al contenido» debe ser lo primero y verse al enfocarlo (%s)" % (donde, f))
                pg.keyboard.press("Enter")
                exige(pg.evaluate("document.activeElement.id") in ("contenido", "app"), donde + ": el salto lleva al contenido")
            if CAP and ruta == "/404.html":
                pg.screenshot(path=str(CAP / ("404-%d.png" % ancho)), full_page=True)
            ctx.close()
    # la barra de celular y la encuesta por dentro
    ctx, pg = abre(b, "/", "es")
    pg.evaluate("document.getElementById('fortalezas').scrollIntoView({behavior:'instant'})")
    pg.wait_for_timeout(500)
    caja = pg.locator(".barra .boton").bounding_box()
    exige(pg.locator("html.con-barra").count() == 1 and caja["height"] >= 44, "la barra de celular")
    nombres = [pg.locator(".puesto").nth(n).aria_snapshot() for n in (0, 6)]
    exige("Turno 1 , Elena M., 15 ene" in re.sub(r"\s+", " ", nombres[0]) and "Turno 7 , Tú, 15 abr" in re.sub(r"\s+", " ", nombres[1]), "nombre de los puestos de la ronda: %s" % nombres)
    ctx.close()
    ctx, pg = abre(b, "/encuesta/", "es")
    pg.wait_for_timeout(350)
    pg.locator("[data-empezar]").click()
    pg.wait_for_timeout(600)
    exige(not pg.evaluate(ZONAS)[1], "zona táctil en la pregunta 1 de la encuesta")
    ctx.close()


# Texto que se sale de la pantalla, de su botón o de una caja que recorta.
CORTES = """()=>{const m=[],W=document.documentElement.clientWidth;const w=document.createTreeWalker(document.body,4);let t;
  while(t=w.nextNode()){const e=t.parentElement;if(!t.nodeValue.trim()||!e.checkVisibility({visibilityProperty:true})||e.closest('.oculto,.idi-n,.sr,.salta,svg,script,style'))continue;
    const s=getComputedStyle(e),g=document.createRange();g.selectNodeContents(t);
    for(const x of g.getClientRects()){
      /* con un interlineado menor que la letra, la caja del texto es más alta que su renglón: se mide el renglón */
      const de=Math.max(0,(x.height-(parseFloat(s.lineHeight)||x.height))/2),r={left:x.left,right:x.right,top:x.top+de,bottom:x.bottom-de};let malo=r.right>W+.5||r.left<-.5;
      for(let c=e;c&&c!==document.body&&!malo;c=c.parentElement){const o=getComputedStyle(c);
        if(c.matches('button,a.boton,a.entrar,.btn,.hoja,.paso,.chip,.otro')||o.overflowX!=='visible'){const q=c.getBoundingClientRect();malo=r.right>q.right+.5||r.left<q.left-.5||r.bottom>q.bottom+4||r.top<q.top-4}}
      if(malo){m.push(t.nodeValue.trim().slice(0,40));break}}}
  for(const e of document.querySelectorAll('input:not([type=checkbox])'))if(e.offsetParent&&e.scrollWidth>e.clientWidth+1)m.push('campo '+e.id);
  return m}"""


def letra_grande(pw):
    """Con la letra del navegador al 150 % (24 px) nada se corta ni se sale; con la normal, 1rem = 16 px."""
    b = pw.chromium.launch(args=["--blink-settings=defaultFontSize=24"])
    rutas = [traducir.ruta(i, pag) for pag in traducir.PAGINAS for i in LOC] + ["/404.html"]
    for ruta in rutas:
        i = ruta[1:3] if ruta[1:3] in ("en", "fr") and ruta[3:4] == "/" else "es"
        for ancho in (390, 1280):
            ctx, pg = abre(b, ruta, i, ancho)
            donde = "letra al 150 %% en %s a %d" % (ruta, ancho)
            exige(pg.evaluate("getComputedStyle(document.documentElement).fontSize") == "24px", donde + ": el navegador no tomó la letra")
            pg.wait_for_timeout(300)
            d = pg.evaluate("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
            exige(d[0] == d[1], "%s: desborda %s" % (donde, d))
            cortes = pg.evaluate(CORTES)
            if ruta in ("/", "/en/", "/fr/") and ancho == 390:
                pg.evaluate("document.getElementById('fortalezas').scrollIntoView({behavior:'instant'})")
                pg.wait_for_timeout(500)
                cortes += pg.evaluate(CORTES)
            exige(not cortes, "%s: se corta %s" % (donde, cortes[:8]))
            if CAP:
                pg.evaluate("window.scrollTo(0,0)")
                pg.screenshot(path=str(CAP / ("letra150-%s-%d.png" % (ruta.strip("/").replace("/", "-") or "portada", ancho))), full_page=True)
            ctx.close()
    b.close()


def buscadores(b):
    for i in LOC:
        ctx, pg = abre(b, traducir.ruta(i, ""), i)
        g = {x["@type"]: x for x in json.loads(pg.locator('script[type="application/ld+json"]').text_content())["@graph"]}
        exige(sorted(g) == ["FAQPage", "Organization", "SoftwareApplication", "WebSite"], i + ": tipos del JSON-LD")
        exige(pg.locator('a[href="mailto:%s"]' % g["Organization"]["email"]).count() == 1, i + ": el correo del JSON-LD es el de la página")
        vistas = []  # cada pregunta y su respuesta, tal como se ven al tocarlas
        for t in range(pg.locator(".tema").count()):
            pg.locator(".tema").nth(t).click()
            exige([x.get_attribute("aria-pressed") for x in pg.locator(".tema").all()] == [str(x == t).lower() for x in range(3)], i + ": tema marcado")
            ve = pg.locator(".faq-g:visible .faq")
            exige([x.get_attribute("open") is not None for x in ve.all()] == [True] + [False] * (ve.count() - 1), i + ": al cambiar de tema se abre la primera")
            for q in range(ve.count()):
                if ve.nth(q).get_attribute("open") is None:
                    ve.nth(q).locator(".faq-q").click()
                exige(pg.locator(".faq-a:visible").count() == 1, i + ": una sola respuesta abierta")
                vistas.append((ve.nth(q).locator(".faq-q").text_content(), pg.locator(".faq-a:visible").text_content()))
        datos = [(x["name"], x["acceptedAnswer"]["text"]) for x in g["FAQPage"]["mainEntity"]]
        exige(len(datos) > 10 and [(x, y.replace("\u2060", "")) for x, y in vistas] == datos, i + ": las preguntas del JSON-LD no son las que se ven")
        for sel in ('link[rel="icon"]', 'link[rel="apple-touch-icon"]', 'link[rel="manifest"]'):
            for u in pg.evaluate("s=>[...document.querySelectorAll(s)].map(e=>e.href)", sel):
                exige(u.startswith("data:") or ctx.request.get(u).ok, "no abre " + u)
        ctx.close()


with sync_playwright() as pw:
    nav = pw.chromium.launch()
    paginas(nav), coherencia(nav), liviana(nav), primera_vista(nav), calculadora(nav), almanaque(nav), desplegable(nav), subtitulos(nav), aviso(nav), accesible(nav), buscadores(nav)
    nav.close()
    letra_grande(pw)
for f in fallos:
    print(" -", f)
print("FALLAN: %d" % len(fallos) if fallos else "TODO EN VERDE: %d comprobaciones en 12 páginas × 3 anchos" % bien)
sys.exit(1 if fallos else 0)
