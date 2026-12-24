#!/usr/bin/env python3
"""Pruebas de las 12 páginas públicas (es, en, fr) con Playwright + chromium. No sale nada a internet.
Uso: python3 portada/probar_idiomas.py [--capturas CARPETA]. NO es parte del sitio (no se publica)."""
import functools, http.server, pathlib, re, sys, threading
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


def paginas(b):
    for pag in traducir.PAGINAS:
        for i in LOC:
            for ancho in (320, 390, 1280):
                ruta = traducir.ruta(i, pag)
                donde = "%s a %d px" % (ruta, ancho)
                ctx, pg = abre(b, ruta, i, ancho)
                errores = [e for e in pg.errores if not (i == "es" and pag in traducir.LEGALES and ("fonts.g" in e or "ERR_FAILED" in e))]
                exige(not errores, "%s: %s" % (donde, errores))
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
    """#app tal como está escrito = lo que pinta #tpl en modo PRE. Si no, la página «salta» al primer clic."""
    for i in LOC:
        ctx, pg = abre(b, traducir.ruta(i, ""), i, pre=True)
        crudo = pg.evaluate("""async()=>{const t=await (await fetch(location.href)).text();
          const d=new DOMParser().parseFromString(t,'text/html');const lee=r=>{const o=[];const w=document.createTreeWalker(r,5);let n;
          while(n=w.nextNode()){if(n.nodeType===3){const v=n.nodeValue.trim();if(v)o.push(v)}
            else for(const a of n.attributes)if(!/^(data-h|data-hc|style|class|data-estado)$/.test(a.name))o.push(n.nodeName+' '+a.name+'='+a.value)}return o};
          const f=r=>{r.querySelectorAll('[data-fijo]').forEach(e=>e.remove());return lee(r)};
          return [f(d.getElementById('app')),f(document.getElementById('app').cloneNode(true))]}""")
        dif = [(x, y) for x, y in zip(*crudo) if x != y]
        exige(len(crudo[0]) == len(crudo[1]) and not dif, "%s: #app y #tpl no coinciden: %s" % (i, dif[:3]))
        ctx.close()


ESPERA = {
    "en": {"fecha": "April 7, 2027", "corta": "Feb 7", "freq": "Payouts are monthly, on the 7th.", "llegan": "You get RD$20,000",
           "barra": "Turn 04 · Apr 7, 2027", "com": "With a 10% commission, RD$2,500 comes off every turn except the organizer’s: RD$2,500 × 9 = RD$22,500 over the whole san. Everyone sees it before joining."},
    "fr": {"fecha": "7 avril 2027", "corta": "7 févr.", "freq": "Un versement par mois, le 7.", "llegan": "Vous recevez RD$20,000",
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
        exige(texto(pg, ".res-llegan").replace(" 22", "22").endswith("22,500"), "%s: sin comisión: %s" % (i, texto(pg, ".res-llegan")))
        for _ in range(10):
            pg.locator(".c-com .mas").click()
        exige(texto(pg, ".res-fecha") == e["fecha"], "%s: fecha %s" % (i, texto(pg, ".res-fecha")))
        exige(re.sub(r"RD\$\s+", "RD$", texto(pg, ".res-llegan")) == e["llegan"], "%s: llegan %s" % (i, texto(pg, ".res-llegan")))
        exige(texto(pg, ".c-freq p") == e["freq"], "%s: frecuencia %s" % (i, texto(pg, ".c-freq p")))
        exige(pg.locator(".p-fecha").nth(1).inner_text() == e["corta"], "%s: corta %s" % (i, pg.locator(".p-fecha").nth(1).inner_text()))
        exige(pg.locator(".barra-1").text_content() == e["barra"], "%s: barra %s" % (i, pg.locator(".barra-1").text_content()))
        exige(pg.locator(".notas p").nth(1).inner_text() == e["com"], "%s: comisión %s" % (i, pg.locator(".notas p").nth(1).inner_text()))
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
        for g in range(3):
            pg.locator(".tema").nth(g).click()
            for q in range(pg.locator(".faq-q").count()):
                if pg.locator(".faq-q").nth(q).get_attribute("aria-expanded") == "false":
                    pg.locator(".faq-q").nth(q).click()
                mira()
        malos = [(traducir.queda_espanol(t, i), t.strip()) for t in vistos if t.strip() not in traducir.FIJOS and traducir.queda_espanol(t, i)]
        exige(not malos, "%s: español al usar la calculadora: %s" % (i, malos[:4]))
        d = pg.evaluate("[document.documentElement.scrollWidth, document.documentElement.clientWidth]")
        exige(d[0] == d[1] and not pg.errores, "%s: tras usarla: %s %s" % (i, d, pg.errores))
        ctx.close()


def aviso(b):
    for i, t in (("en", "Read this page in English"), ("fr", "Lire cette page en français")):
        for pag in ("", "encuesta/"):
            ctx, pg = abre(b, "/" + pag + "?o=x1", i)
            exige(pg.locator("#en-tu").is_visible() and pg.locator("#en-tu a:visible").inner_text() == t, "aviso en /%s para %s" % (pag, i))
            exige(pg.locator("#en-tu a:visible").get_attribute("href").split(BASE)[-1] == traducir.ruta(i, pag) + "?o=x1", "enlace del aviso")
            pg.locator("#en-tu button").click()
            exige(pg.locator("#en-tu").is_hidden(), "el aviso se cierra")
            pg.reload()
            exige(pg.locator("#en-tu").is_hidden() and not ctx.cookies(), "el aviso cerrado se recuerda, sin cookies")
            ctx.close()
    ctx, pg = abre(b, "/", "es")
    exige(pg.locator("#en-tu").is_hidden(), "con el navegador en español no hay aviso")
    ctx.close()
    ctx, pg = abre(b, "/en/", "fr")
    exige(pg.locator("#en-tu").count() == 0, "el aviso es solo de las páginas en español")
    ctx.close()


with sync_playwright() as pw:
    nav = pw.chromium.launch()
    paginas(nav), coherencia(nav), calculadora(nav), aviso(nav)
    nav.close()
for f in fallos:
    print(" -", f)
print("FALLAN: %d" % len(fallos) if fallos else "TODO EN VERDE: %d comprobaciones en 12 páginas × 3 anchos" % bien)
sys.exit(1 if fallos else 0)
