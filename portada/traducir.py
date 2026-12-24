#!/usr/bin/env python3
"""Páginas de misan.do en inglés y francés, a partir del HTML en español. Solo biblioteca estándar.

  python3 -I portada/traducir.py              pone al día los bloques de idioma de las páginas en español y genera portada/en, portada/fr y sitemap.xml
                                              (si cambiaron los textos legales, antes: python3 -I tools/generar_legales.py)
  python3 -I portada/traducir.py --comprobar  sale con 1 si algo está viejo, falta, sobra o quedó en español
  python3 -I portada/traducir.py --faltan en  imprime en JSON las claves que le faltan a ese idioma

Catálogos: portada/idiomas/{en,fr}.json, «español → traducción». La clave es el texto tal como está en el fuente; las
etiquetas de dentro salen numeradas (<1>…</1>) y los huecos {x} y {%x%} se copian igual. Con data-ctx="algo" en el
elemento, la clave termina en «|algo» (el mismo español con otra traducción). En el JS se traduce solo tr('…').
"""
import html
import importlib.util
import json
import os
import re
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))
IDIOMAS = ("en", "fr")
PAGINAS = {"": "index.html", "encuesta/": "encuesta/index.html", "terminos/": "terminos/index.html", "privacidad/": "privacidad/index.html"}
LEGALES = ("terminos/", "privacidad/")
NOMBRE = {"es": "Español", "en": "English", "fr": "Français"}
LOCALE = {"es": "es_DO", "en": "en_US", "fr": "fr_FR"}
ETIQUETA = {"es": "Idioma", "en": "Language", "fr": "Langue"}
LEMA = "¡Chin a chin, todos llegan!"

# Lo único que puede salir igual que en español (además de lo que no tiene letras: montos, horas, huecos).
IGUALES = {
    "en": {LEMA, "MiSan. " + LEMA, "MiSan", "San · RD$1,000", "No", "iPhone", "Android", "{n} MB"},
    "fr": {LEMA, "MiSan. " + LEMA, "MiSan", "San · RD$1,000", "iPhone", "Android", "En pesos"},
}
# No se traduce y no hace falta ponerlo en los catálogos.
NOMBRES = ("Elena M.|Ramón T.|Yudelka P.|Carlos D.|Marisol R.|Luis F.|Ana G.|Pedro S.|Rosa V.|Miguel A.|Carmen L.|José B.|Patricia N.|"
           "Rafael C.|Juana E.|Manuel H.|Altagracia K.|Francisco O.|Daniela J.|Wilson Q.").split("|")
FIJOS = set(NOMBRES) | {"MiSan", LEMA, "¡Chin", "a", "chin,", "todos", "llegan!", "9+", "© 2026 MiSan"}
# Literales del JS que no son texto para la persona.
JS_FIJOS = {"use strict", "Content-Type", "IntersectionObserver", "AbortError", "Backspace", "ArrowLeft", "ArrowRight", "INPUT", "Change", "Click",
            "Bearer ", "ENCUESTA_DEMASIADAS", "ENCUESTA_LLENA", "RD$", "RD$—", "POST", "Authorization"}
# Palabras que solo pueden ser español (ni inglés ni francés).
ESPANOL = set("el los las del con para por una uno y cada quien quién cuota cuotas gente turno turnos cobra cobras cobro paga pagas pago pagos tus más está "
              "también sin gratis hoy cuando cuándo cuánto cuántas cómo qué dónde aquí nada nunca sí mes semana quincena fecha fechas ahora entrar volver "
              "correo teléfono celular vídeo dinero nombre tú ustedes todos ene abr ago dic libreta comisión ganancia piloto versión aviso".split())

# Íconos como archivos (los dibuja generar_encuesta_imagen.py --iconos). El SVG en línea de cada página va antes y es la primera opción.
ICONOS = """<link rel="icon" href="/favicon.ico" sizes="16x16 32x32 48x48">
<link rel="icon" type="image/png" sizes="192x192" href="/icono-192.png">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<link rel="manifest" href="/site.webmanifest">"""
CSS_IDIOMAS = """<style>
.idi{display:flex;align-items:center;font-size:.8125rem;font-weight:600;line-height:1}
.idi a{min-width:44px;min-height:44px;box-sizing:border-box;display:inline-flex;align-items:center;justify-content:center;color:inherit;text-underline-offset:4px;text-decoration-thickness:1px}
.idi a[aria-current]{text-decoration:none;font-weight:700}
.oscuro .idi a[aria-current],.hero .idi a[aria-current]{color:#F2B33D}
.idi i{font-style:normal;opacity:.6;margin:0 -8px}
.idi-n{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:nowrap}
.idi-pie{margin-left:-13px}
.cab-sitio,.cab{flex-wrap:wrap;row-gap:0}
.cab-sitio .idi,.cab .idi{order:-1;flex:0 0 calc(100% + 13px);justify-content:flex-end;margin:-10px -13px -4px 0}
.hero>.idi{grid-column:1/-1;justify-self:end;margin:-14px -13px -16px 0}
.col>.idi{justify-content:center;margin:-6px 0 6px;color:var(--suave)}
.hero[hidden]~.idi{display:none}
@media (max-width:359.98px){.cab-sitio nav a:not(.entrar){display:none}.hero.ini .anillo{width:104px}}
@media (min-width:640px){.cab .entrar{margin-left:auto}.cab .idi{order:0;flex:0 0 auto;margin:0 -13px 0 0}}
@media (min-width:1024px){.cab-sitio nav{margin-left:auto}.cab-sitio .idi{order:0;flex:0 0 auto;margin:0 -13px 0 4px}.pie .w>.idi{grid-column:1;grid-row:3}}
/* celular y tableta: tres zonas de 44 px que no se pisan (en escritorio, con ratón, las letras van más juntas) */
@media (max-width:1023.98px){
.idi i{width:0;margin:0;display:flex;justify-content:center;transform:translateX(3.5px);pointer-events:none}
.idi:not(.idi-pie) a{position:relative}.cab-sitio .idi a::before,.cab .idi a::before{content:"";position:absolute;inset:-4px 0 0}
.cab-sitio>a,.cab-sitio nav a,.cab>a{position:relative;z-index:1}
.idi a+i~i{transform:translateX(-3.5px)}
.idi a:first-child{padding-left:14px}.idi a:last-child{padding-right:14px}
.idi-pie{margin-left:-20px}
.cab-sitio .idi,.cab .idi{flex-basis:calc(100% + 20px);margin-right:-20px}
.hero>.idi{margin-right:-20px;position:relative;z-index:1}
.pie nav a{position:relative}.pie nav a::before{content:"";position:absolute;inset:0 -6px}
}
@media (min-width:640px) and (max-width:1023.98px){.cab .idi{flex-basis:auto}}
.chips-3 .chip:not(:lang(es)){white-space:normal;line-height:1.15}
.en-tu{display:flex;align-items:center;justify-content:center;gap:4px;padding:0 6px;background:#FCEBC2;color:#241612;font-size:.875rem;line-height:1.3}
.en-tu[hidden],.en-tu a[hidden]{display:none}
.en-tu a{min-height:44px;display:inline-flex;align-items:center;padding:0 8px;color:#7A2416;font-weight:600}
.en-tu button{width:44px;height:44px;flex:none;padding:0;border:0;background:none;color:inherit;font-size:1.25rem;line-height:1;cursor:pointer}
.nota-idi{padding:14px 16px;border-radius:14px;background:#FCEBC2}
/* «Saltar al contenido»: primer elemento enfocable; solo se ve al llegar con el teclado */
.salta{position:absolute;z-index:60;left:8px;top:-120px;min-height:44px;box-sizing:border-box;display:inline-flex;align-items:center;padding:8px 18px;border-radius:12px;background:#F2B33D;color:#241612!important;font-size:1rem;font-weight:600}
.salta:focus{top:8px}
.hoja-ej a,.lista a,.ya a,.texto a,.nota-idi a{position:relative;z-index:2;padding:14px 0} /* zona táctil: el relleno de un texto en línea no mueve nada */
[tabindex="-1"]:focus{outline:none}
</style>"""

AVISO_LEGAL = {
    "en": 'This is a translation to help you read this page. The Spanish version is the one that counts: <a href="/%s" hreflang="es">read it in Spanish</a>.',
    "fr": 'Ceci est une traduction pour vous aider. La version en espagnol est celle qui fait foi\u00a0: <a href="/%s" hreflang="es">la lire en espagnol</a>.',
}


def ruta(idioma, pagina):
    return "/" + ("" if idioma == "es" else idioma + "/") + pagina


# ---------- datos para buscadores ----------
def preguntas():
    """Las preguntas y respuestas de la portada, tal como están en el arreglo GRUPOS de su JS."""
    src = lee(PAGINAS[""])
    m = re.search(r"var GRUPOS = \[(.*?)\n    \];", src, re.S)
    return re.findall(r"\[tr\('([^'\\]*)'\), tr\('([^'\\]*)'\)\]", m.group(1)) if m else []


def datos_estructurados(idioma):
    """JSON-LD de la portada. Solo lo que la página ya dice; los textos salen de ella y de los catálogos."""
    cat = {} if idioma == "es" else catalogo(idioma)
    base, web, org = "https://misan.do", "https://misan.do" + ruta(idioma, ""), "https://misan.do/#organizacion"
    m = re.search(r'<meta name="description" content="([^"]+)">', lee(PAGINAS[""]))
    desc = cat.get(m.group(1), m.group(1))
    d = {"@context": "https://schema.org", "@graph": [
        {"@type": "Organization", "@id": org, "name": "MiSan", "url": base + "/", "logo": base + "/icono-512.png", "email": "info@misan.do"},
        {"@type": "WebSite", "@id": base + "/#sitio", "name": "MiSan", "url": base + "/", "inLanguage": list(NOMBRE), "publisher": {"@id": org}},
        {"@type": "SoftwareApplication", "@id": base + "/#app", "name": "MiSan", "description": desc, "url": "https://app.misan.do/",
         "downloadUrl": base + "/android/" + ("" if idioma == "es" else idioma + "/"), "applicationCategory": "UtilitiesApplication",
         "operatingSystem": "Web, Android", "inLanguage": list(NOMBRE), "isAccessibleForFree": True,
         "offers": {"@type": "Offer", "price": "0", "priceCurrency": "DOP"}, "publisher": {"@id": org}},
        {"@type": "FAQPage", "@id": web + "#preguntas", "url": web, "inLanguage": idioma, "mainEntity": [
            {"@type": "Question", "name": cat.get(q, q), "acceptedAnswer": {"@type": "Answer", "text": cat.get(a, a)}} for q, a in preguntas()]}]}
    return json.dumps(d, ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c")


def mapa():
    """sitemap.xml: todas las páginas en los tres idiomas, cada una con sus alternates."""
    base, r = "https://misan.do", ['<?xml version="1.0" encoding="UTF-8"?>',
                                   '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">']
    for pagina in PAGINAS:
        alt = "".join('<xhtml:link rel="alternate" hreflang="%s" href="%s"/>\n' % (h, base + ruta(i, pagina))
                      for h, i in [(i, i) for i in NOMBRE] + [("x-default", "es")])
        r += ["<url>\n<loc>%s</loc>\n%s</url>" % (base + ruta(i, pagina), alt) for i in NOMBRE]
    return "\n".join(r) + "\n</urlset>\n"


# ---------- bloques que escribe este programa (en los tres idiomas) ----------
def bloque(tipo, idioma, pagina):
    if tipo == "cabeza":
        base = "https://misan.do"
        r = ['<link rel="canonical" href="%s">' % (base + ruta(idioma, pagina))]
        r += ['<link rel="alternate" hreflang="%s" href="%s">' % (i, base + ruta(i, pagina)) for i in NOMBRE]
        r.append('<link rel="alternate" hreflang="x-default" href="%s">' % (base + ruta("es", pagina)))
        if pagina in LEGALES:
            r.append('<meta property="og:url" content="%s">' % (base + ruta(idioma, pagina)))
            r.append('<meta property="og:locale" content="%s">' % LOCALE[idioma])
        r += ['<meta property="og:locale:alternate" content="%s">' % LOCALE[i] for i in NOMBRE if i != idioma]
        r.append(ICONOS)
        if pagina == "":
            r.append('<script type="application/ld+json">%s</script>' % datos_estructurados(idioma))
        return "\n".join(r) + "\n" + CSS_IDIOMAS
    if tipo in ("arriba", "pie"):
        r = []
        for i in NOMBRE:
            r.append('<a href="%s" lang="%s" hreflang="%s"%s><span aria-hidden="true">%s</span><span class="idi-n">%s</span></a>'
                     % (ruta(i, pagina), i, i, ' aria-current="true"' if i == idioma else "", i.upper(), NOMBRE[i]))
        return '<div class="idi%s" role="navigation" aria-label="%s">%s</div>' % (
            " idi-pie" if tipo == "pie" else "", ETIQUETA[idioma] + (" · 2" if tipo == "pie" else ""), '<i aria-hidden="true">·</i>'.join(r))
    # aviso: solo en español, si el navegador prefiere inglés o francés. No redirige ni usa cookies.
    if idioma != "es":
        return ""
    return """<div class="en-tu" id="en-tu" role="region" aria-label="Idioma" hidden><a href="%s" lang="en" hreflang="en" hidden>Read this page in English</a><a href="%s" lang="fr" hreflang="fr" hidden>Lire cette page en français</a><button type="button">×</button></div>
<script>
(function(){
  var c='misan_idioma_cerrado',l=(navigator.languages&&navigator.languages.length?navigator.languages:[navigator.language||'']),i,k='';
  for(i=0;i<l.length&&!k;i++){var x=String(l[i]).slice(0,2).toLowerCase();if(x==='es'||x==='en'||x==='fr')k=x}
  if(k!=='en'&&k!=='fr')return;
  try{if(localStorage.getItem(c))return}catch(e){}
  var d=document.getElementById('en-tu'),a=d.querySelector('a[lang='+k+']'),b=d.querySelector('button');
  d.lang=k;d.setAttribute('aria-label',k==='en'?'Language':'Langue');a.hidden=false;a.href+=location.search;b.lang=k;b.setAttribute('aria-label',k==='en'?'Close':'Fermer');d.hidden=false;
  b.onclick=function(){d.hidden=true;try{localStorage.setItem(c,'1')}catch(e){}};
})();
</script>""" % (ruta("en", pagina), ruta("fr", pagina))


RE_BLOQUE = re.compile(r"<!--idiomas:(\w+)-->.*?<!--/idiomas-->", re.S)


def pon_bloques(src, idioma, pagina):
    return RE_BLOQUE.sub(lambda m: "<!--idiomas:%s-->%s<!--/idiomas-->" % (m.group(1), bloque(m.group(1), idioma, pagina)), src)


def legal_base(pagina):
    """El HTML legal recién salido de tools/generar_legales.py, con los bloques de idioma vacíos (sin escribir nada)."""
    gen = os.path.join(os.path.dirname(AQUI), "tools", "generar_legales.py")
    spec = importlib.util.spec_from_file_location("generar_legales", gen)
    m = importlib.util.module_from_spec(spec)
    guarda, sys.dont_write_bytecode = sys.dont_write_bytecode, True
    try:
        spec.loader.exec_module(m)
    finally:
        sys.dont_write_bytecode = guarda
    textos, version = m.leer_cadenas()
    p = [q for q in m.PAGINAS if q["dir"] + "/" == pagina][0]
    return m.pagina(p, textos, version)


def lee(rel):
    with open(os.path.join(AQUI, rel), encoding="utf-8", newline="") as f:
        return f.read()


def fuente_es(pagina):
    """La página en español como debe estar guardada: con sus bloques de idioma al día."""
    src = legal_base(pagina) if pagina in LEGALES else lee(PAGINAS[pagina])
    return pon_bloques(src, "es", pagina)


# ---------- lectura del HTML ----------
RE_TOK = re.compile(r"<!--idiomas:\w+-->.*?<!--/idiomas-->|<!--.*?-->|<!doctype[^>]*>|<script\b[^>]*>.*?</script>|<style\b[^>]*>.*?</style>|"
                    r"</?[a-zA-Z][\w-]*(?:\"[^\"]*\"|[^>\"])*>|[^<]+", re.S | re.I)
VACIOS = {"meta", "link", "br", "img", "input", "hr", "source"}
EN_LINEA = {"a", "em", "strong", "b", "span", "small", "br"}
ATRIBUTOS = ("alt", "title", "aria-label", "placeholder", "data-t")
METAS = ("description", "og:title", "og:description", "og:image:alt", "twitter:title", "twitter:description")
RE_TR = re.compile(r"\btr\('((?:[^'\\\n]|\\.)*)'")
RE_JS = re.compile(r"/\*.*?\*/|//[^\n]*|(?<=[(,=:!&|?{};\[])\s*/(?:[^/\\\n\[]|\\.|\[(?:[^\]\\\n]|\\.)*\])+/[gimsuy]*|"
                   r"(?P<tr>\btr\()?'(?P<s>(?:[^'\\\n]|\\.)*)'|\"(?P<d>(?:[^\"\\\n]|\\.)*)\"", re.S)


def con_letras(t):
    if re.search(r"[\d}] %", t):  # «0 %»: el espacio cambia con el idioma
        return True
    t = re.sub(r"\{%[^%]*%\}|\{\w+\}|</?\d+>|&\w+;|[\w.]+@misan\.do|RD\$|US\$", " ", t)
    return bool(re.search(r"[A-Za-zÀ-ÿ]", t))


class Nodo:
    def __init__(self, tipo, ini, fin, nombre="", abre=""):
        self.tipo, self.ini, self.fin, self.nombre, self.abre = tipo, ini, fin, nombre, abre
        self.hijos, self.dentro = [], (fin, fin)

    def en_linea(self):
        return self.tipo == "texto" or (self.tipo == "el" and self.nombre in EN_LINEA and all(h.en_linea() for h in self.hijos))

    def textos(self, src):
        if self.tipo == "texto":
            return 1 if src[self.ini:self.fin].strip() else 0
        return sum(h.textos(src) for h in self.hijos)


def arbol(src, ini, fin):
    raiz = Nodo("el", ini, fin, "#raiz")
    pila = [raiz]
    for m in RE_TOK.finditer(src, ini, fin):
        t, a, b = m.group(0), m.start(), m.end()
        bajo = t[:8].lower()
        if t.startswith("<!"):
            pila[-1].hijos.append(Nodo("nada", a, b))
        elif bajo.startswith("<script") or bajo.startswith("<style"):
            pila[-1].hijos.append(Nodo("script" if bajo.startswith("<script") else "nada", a, b))
        elif not t.startswith("<"):
            pila[-1].hijos.append(Nodo("texto", a, b))
        elif t.startswith("</"):
            n = t[2:-1].strip().lower()
            if pila[-1].nombre != n:
                raise ValueError("etiqueta mal cerrada: %s cerca de %r" % (t, src[max(0, a - 80):a]))
            x = pila.pop()
            x.dentro, x.fin = (x.dentro[0], a), b
        else:
            n = re.match(r"<([\w-]+)", t).group(1).lower()
            x = Nodo("el", a, b, n, t)
            pila[-1].hijos.append(x)
            if n not in VACIOS and not t.endswith("/>"):
                pila.append(x)
    if len(pila) != 1:
        raise ValueError("etiqueta sin cerrar: %s" % pila[-1].abre[:80])
    return raiz


class Pagina:
    """Recorre un HTML y junta los trozos traducibles: (ini, fin, clave, etiquetas, clase)."""

    def __init__(self, src):
        self.src, self.trozos, self.js = src, [], []
        self.recorre(arbol(src, 0, len(src)), "")

    def anota(self, ini, fin, clase, ctx="", tags=None):
        crudo = self.src[ini:fin]
        izq = len(crudo) - len(crudo.lstrip())
        texto = crudo.strip()
        if not texto:
            return
        ini, fin = ini + izq, ini + izq + len(texto)
        if tags is None:
            clave, etiquetas = texto, []
        else:
            clave, etiquetas = self.numera(ini, fin)
        if con_letras(clave) and clave not in FIJOS and clave.strip(", ") not in FIJOS:
            self.trozos.append((ini, fin, clave + ("|" + ctx if ctx else ""), etiquetas, clase))

    def numera(self, ini, fin):
        salida, etiquetas, pila = [], [], []
        for m in RE_TOK.finditer(self.src, ini, fin):
            t = m.group(0)
            if not t.startswith("<"):
                salida.append(t)
            elif t.startswith("</"):
                salida.append("</%d>" % pila.pop())
            else:
                etiquetas.append((t, m.start()))
                salida.append("<%d>" % len(etiquetas))
                if re.match(r"<br\b", t):
                    continue
                pila.append(len(etiquetas))
        return "".join(salida), etiquetas

    def atributos(self, n):
        if n.nombre == "meta":
            m = re.search(r'\b(?:name|property)="([^"]+)"', n.abre)
            if not m or m.group(1) not in METAS:
                return
            nombres = ("content",)
        else:
            nombres = ATRIBUTOS
        for m in re.finditer(r'\s([\w-]+)="([^"]*)"', n.abre):
            if m.group(1) in nombres:
                self.anota(n.ini + m.start(2), n.ini + m.end(2), "atributo")

    def recorre(self, n, ctx):
        if n.tipo == "script":
            m = re.match(r"<script\b([^>]*)>(.*)</script>$", self.src[n.ini:n.fin], re.S | re.I)
            a = n.ini + m.start(2)
            if 'id="tpl"' in m.group(1):
                self.recorre(arbol(self.src, a, a + len(m.group(2))), "")
            else:
                self.guion(a, a + len(m.group(2)))
            return
        if n.tipo != "el":
            return
        if n.nombre != "#raiz":
            self.atributos(n)
            m = re.search(r'\bdata-ctx="([^"]+)"', n.abre)
            ctx = m.group(1) if m else ctx
        self.corridas(n.hijos, ctx)

    def corridas(self, hijos, ctx):
        i = 0
        while i < len(hijos):
            if not hijos[i].en_linea():
                self.recorre(hijos[i], ctx)
                i += 1
                continue
            j = i
            while j < len(hijos) and hijos[j].en_linea():
                j += 1
            grupo = hijos[i:j]
            while grupo and grupo[0].tipo == "texto" and not self.src[grupo[0].ini:grupo[0].fin].strip():
                grupo = grupo[1:]
            while grupo and grupo[-1].tipo == "texto" and not self.src[grupo[-1].ini:grupo[-1].fin].strip():
                grupo = grupo[:-1]
            directo = any(h.tipo == "texto" and h.textos(self.src) for h in grupo)
            if directo and len(grupo) > 1:
                self.anota(grupo[0].ini, grupo[-1].fin, "texto", ctx, tags=True)
                for h in grupo:
                    self.solo_atributos(h)
            else:
                for h in grupo:
                    if h.tipo == "texto":
                        self.anota(h.ini, h.fin, "texto", ctx)
                    else:
                        self.recorre(h, ctx)
            i = j

    def solo_atributos(self, n):
        if n.tipo == "el":
            self.atributos(n)
            for h in n.hijos:
                self.solo_atributos(h)

    def guion(self, a, b):
        for m in RE_JS.finditer(self.src, a, b):
            s = m.group("s") if m.group("s") is not None else m.group("d")
            if s is None:
                continue
            if m.group("tr"):
                if s not in FIJOS:  # también «{d} {m}»: el orden cambia con el idioma
                    self.trozos.append((m.start("s"), m.end("s"), s, [], "js"))
                continue
            limpio = re.sub(r"<[^>]*>|^[^<>]*>|<[^<>]*$|&\w+;", " ", s) if re.search(r"[<>]", s) else s
            if s in JS_FIJOS or limpio.strip() in FIJOS or not limpio.strip():
                continue
            if re.search(r"[A-Za-zÀ-ÿ]{2,}\s+[a-zà-ÿ]{2,}|^\W*[A-ZÁÉÍÓÚ][a-zá-ÿ]+\W*$|[áéíóúñ¿¡]", limpio) and not re.match(r"^[\w.#\[\]=> :,-]*[.#\[=][\w.#\[\]=> :,-]*$", limpio) \
                    and not re.match(r"^M[\d.]", limpio) and "script" not in limpio:
                self.js.append(s)


# ---------- generar ----------
def aplica(trad, etiquetas, pagina, cambios_dentro):
    def abre(m):
        t, pos = etiquetas[int(m.group(1)) - 1]
        for ini, fin, nuevo in sorted(cambios_dentro, reverse=True):
            if pos <= ini and fin <= pos + len(t):
                t = t[:ini - pos] + nuevo + t[fin - pos:]
        return t
    trad = re.sub(r"<(\d+)>", abre, trad)
    return re.sub(r"</(\d+)>", lambda m: "</%s>" % re.match(r"<([\w-]+)", etiquetas[int(m.group(1)) - 1][0]).group(1), trad)


def huecos(t):
    return sorted(re.findall(r"\{%[^%]*%\}|\{\w+\}|</?\d+>|</?[a-z]+[^>]*>", t))


def rutas(src, idioma):
    src = re.sub(r"url\((?:\.\./)?fuentes/", "url(/fuentes/", src)
    src = re.sub(r"([\"'])(?:\.\./)?(videos|compartir)/", r"\1/\2/", src)
    src = re.sub(r"([\"'])(https://misan\.do)?/android/(?=\1)", lambda m: "%s%s/android/%s/" % (m.group(1), m.group(2) or "", idioma), src)
    return re.sub(r"([\"'])(https://misan\.do)?/((?:encuesta|terminos|privacidad)/)?(?=\1)",
                  lambda m: "%s%s/%s/%s" % (m.group(1), m.group(2) or "", idioma, m.group(3) or ""), src)


def genera(src, idioma, pagina, cat):
    p = Pagina(src)
    cambios, faltan = [], []
    for ini, fin, clave, etiquetas, clase in p.trozos:
        t = cat.get(clave)
        if t is None:
            faltan.append(clave)
            continue
        if clase != "atributo":
            t = t.replace("e-mail", "e-\u2060mail")  # que «e-mail» no se parta al final de una línea
        if clase == "js":
            t = t.replace("\\", "\\\\").replace("'", "\\'")
        elif clase == "atributo":
            t = t.replace('"', "&quot;")
        cambios.append((ini, fin, t, etiquetas))
    # los atributos que van dentro de una frase con etiquetas se aplican con ella
    dentro = {}
    for c in cambios:
        for g in cambios:
            if g[3] and g is not c and g[0] <= c[0] and c[1] <= g[1]:
                dentro.setdefault(g[:2], []).append(c[:3])
                break
    usados = {x[:2] for v in dentro.values() for x in v}
    for ini, fin, t, etiquetas in sorted(cambios, key=lambda c: c[0], reverse=True):
        if (ini, fin) in usados and not etiquetas:
            continue
        if etiquetas:
            t = aplica(t, etiquetas, p, dentro.get((ini, fin), []))
        src = src[:ini] + t + src[fin:]
    src = re.sub(r'<html lang="[^"]*"', '<html lang="%s"' % idioma, src, count=1)
    src = src.replace('<meta property="og:locale" content="es_DO">', '<meta property="og:locale" content="%s">' % LOCALE[idioma])
    src = rutas(RE_BLOQUE.sub(lambda m: "<!--idiomas:%s--><!--/idiomas-->" % m.group(1), src), idioma)
    if pagina == "":
        src = ajusta_pelicula(src)
    if pagina in LEGALES:
        src = src.replace('<article class="texto">\n', '<article class="texto">\n<p class="nota-idi">%s</p>\n' % (AVISO_LEGAL[idioma] % pagina), 1)
    src = pon_bloques(src, idioma, pagina)
    src = src.replace("<html ", "<!-- Generado por portada/traducir.py desde la página en español: no se edita a mano. -->\n<html ", 1)
    return src, faltan


def ajusta_pelicula(src):
    """Los globos de la película miden lo que mide el texto en español: el traducido se centra y no se estira."""
    src = re.sub(r' textLength="[^"]*" lengthAdjust="[^"]*"', "", src)
    return re.sub(r'(<rect x="0" y="0" width="([\d.]+)" height="(?:26|3\d|4\d)(?:\.\d+)?" [^>]*></rect><text (?:data-ctx="\w+" )?)x="1[17]"',
                  lambda m: '%sx="%g" text-anchor="middle"' % (m.group(1), float(m.group(2)) / 2), src)


def catalogo(idioma):
    def pares(ps):
        d = {}
        for k, v in ps:
            if k in d:
                raise ValueError("clave repetida en %s.json: %s" % (idioma, k))
            d[k] = v
        return d
    with open(os.path.join(AQUI, "idiomas", idioma + ".json"), encoding="utf-8") as f:
        return json.load(f, object_pairs_hook=pares)


# ---------- comprobar ----------
def queda_espanol(t, idioma):
    for fijo in sorted(FIJOS, key=len, reverse=True):
        if len(fijo) > 5:
            t = t.replace(fijo, " ")
    t = re.sub(r"\{%[^%]*%\}|\{\w+\}|</?\d+>|<[^>]*>", " ", html.unescape(t))
    m = re.search(r"[¿¡ñ]", t)
    if m:
        return m.group(0)
    for w in re.findall(r"[A-Za-zÀ-ÿ]+", t):
        if w.lower() in ESPANOL and not (idioma == "fr" and w.lower() in ("y", "mes")):
            return w
    return ""


def revisa_catalogo(idioma, cat, claves):
    mal = []
    for k in sorted(set(claves) - set(cat)):
        mal.append("%s: falta la traducción de «%s»" % (idioma, k))
    for k in sorted(set(cat) - set(claves)):
        mal.append("%s: sobra la clave «%s»" % (idioma, k))
    for k in sorted(set(claves) & set(cat)):
        es, t = re.sub(r"\|\w+$", "", k), cat[k]
        if not t.strip():
            mal.append("%s: traducción vacía de «%s»" % (idioma, k))
        if sorted(set(huecos(es))) != sorted(set(huecos(t))):
            mal.append("%s: huecos o etiquetas distintos en «%s» → «%s»" % (idioma, k, t))
        if es == t and con_letras(es) and es not in IGUALES[idioma]:
            mal.append("%s: sin traducir (igual que en español): «%s»" % (idioma, k))
        w = "" if es == t else queda_espanol(t, idioma)
        if w:
            mal.append("%s: español suelto («%s») en «%s»" % (idioma, w, t))
        if "'" in t:
            mal.append("%s: apóstrofo recto en «%s» (va ’)" % (idioma, t))
        if "ganancia" in t.lower():
            mal.append("%s: palabra prohibida en «%s»" % (idioma, t))
        if idioma == "fr":
            sin = t.replace(LEMA, "")
            if re.search(r"[^\u00a0](?:[?!:;»%])(?!%|\})", re.sub(r"\{%[^%]*%\}|\d:\d", "x", sin)) or re.search(r"«[^\u00a0]", sin):
                mal.append("fr: falta el espacio duro (U+00A0) en «%s»" % t)
    return mal


def comprobar():
    """Lista de fallos (vacía si todo está bien)."""
    mal, claves, paginas = [], set(), {}
    for pag, rel in PAGINAS.items():
        try:
            src = fuente_es(pag)
            p = Pagina(src)
        except (OSError, ValueError) as e:
            mal.append("%s: %s" % (rel, e))
            continue
        paginas[pag] = src
        if lee(rel) != src:
            mal.append("portada/%s está viejo (corre: python3 -I portada/traducir.py)" % rel)
        claves |= {t[2] for t in p.trozos}
        mal += ["%s: texto del JS sin tr('…'): %s" % (rel, s) for s in p.js]
    for idioma in IDIOMAS:
        try:
            cat = catalogo(idioma)
        except (OSError, ValueError) as e:
            mal.append("idiomas/%s.json: %s" % (idioma, e))
            continue
        mal += revisa_catalogo(idioma, cat, claves)
        for pag, src in paginas.items():
            rel = idioma + "/" + PAGINAS[pag]
            nuevo, _ = genera(src, idioma, pag, cat)
            if not os.path.isfile(os.path.join(AQUI, rel)):
                mal.append("falta portada/%s" % rel)
                continue
            hay = lee(rel)
            if hay != nuevo:
                mal.append("portada/%s está viejo (corre: python3 -I portada/traducir.py)" % rel)
            # Segunda red: se vuelve a leer el generado y se busca español en lo que se ve.
            g = Pagina(RE_BLOQUE.sub("", hay))
            for t in g.trozos:
                w = queda_espanol(t[2], idioma)
                if w:
                    mal.append("portada/%s: español suelto («%s») en «%s»" % (rel, w, t[2]))
            mal += ["portada/%s: texto del JS sin traducir: %s" % (rel, s) for s in g.js]
            if re.search(r"(?:src|href|data-(?:v|pv|hv|ph)|poster)=\"(?!/|https:|#|mailto:|data:|\{%|'\+)|url\((?![/\"'#])", hay):
                mal.append("portada/%s: queda una ruta relativa" % rel)
            if "fonts.googleapis" in hay or "http://" in hay or "<script src" in hay:
                mal.append("portada/%s: algo externo" % rel)
        de_mas = {os.path.relpath(os.path.join(d, f), os.path.join(AQUI, idioma)).replace(os.sep, "/") for d, _, fs in os.walk(os.path.join(AQUI, idioma)) for f in fs}
        mal += ["sobra portada/%s/%s" % (idioma, f) for f in sorted(de_mas - set(PAGINAS.values()))]
    try:
        if lee("sitemap.xml") != mapa():
            mal.append("portada/sitemap.xml no coincide con las páginas (corre: python3 -I portada/traducir.py)")
    except OSError:
        mal.append("falta portada/sitemap.xml")
    return mal


def main():
    args = sys.argv[1:]
    if args[:1] == ["--comprobar"]:
        mal = comprobar()
        if mal:
            print("FALLA (idiomas):")
            for m in mal:
                print(" -", m)
            return 1
        print("Idiomas al día: %d páginas × %d idiomas" % (len(PAGINAS), len(IDIOMAS)))
        return 0
    if args[:1] == ["--faltan"]:
        cat = catalogo(args[1])
        falta = {}
        for pag in PAGINAS:
            for t in Pagina(fuente_es(pag)).trozos:
                if t[2] not in cat:
                    falta[t[2]] = ""
        print(json.dumps(falta, ensure_ascii=False, indent=1))
        return 0
    if args:
        print(__doc__)
        return 2
    listo = [("sitemap.xml", mapa())]
    for pag, rel in PAGINAS.items():
        src = fuente_es(pag)
        listo.append((rel, src))
        for idioma in IDIOMAS:
            nuevo, faltan = genera(src, idioma, pag, catalogo(idioma))
            if faltan:
                print("Faltan traducciones en %s.json: %s" % (idioma, "; ".join(faltan[:5])))
                return 1
            listo.append((idioma + "/" + rel, nuevo))
    for rel, txt in listo:
        os.makedirs(os.path.dirname(os.path.join(AQUI, rel)) or AQUI, exist_ok=True)
        with open(os.path.join(AQUI, rel), "w", encoding="utf-8", newline="\n") as f:
            f.write(txt)
        print("Escrito portada/" + rel)
    return 0


if __name__ == "__main__":
    sys.exit(main())
