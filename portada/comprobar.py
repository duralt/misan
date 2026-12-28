#!/usr/bin/env python3
"""Comprueba las páginas de portada/ (español y, con traducir.py, inglés y francés). Sale con error si algo falla."""
import hashlib, html, importlib.util, json, os, re, sys

RUTA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "index.html")
html_portada = open(RUTA, encoding="utf-8").read()
fallos = []
REC = os.path.join(os.path.dirname(RUTA), "recursos")


def con_recursos(pag, donde):
    """La página más el CSS y el JS de portada/recursos/ que enlaza. Cada uno existe y la huella de su nombre es la de su contenido."""
    partes = [pag]
    for r in sorted(set(re.findall(r"recursos/([^\"'\s)]+)", pag))):
        m = re.fullmatch(r"[a-z.-]+\.([0-9a-f]{8})\.(css|js)", r)
        if not m:
            fallos.append("%s: sin huella de 8 cifras en el nombre: recursos/%s" % (donde, r))
        elif not os.path.isfile(os.path.join(REC, r)):
            fallos.append("%s nombra recursos/%s y ese archivo no existe (corre: python3 -I portada/traducir.py)" % (donde, r))
        else:
            with open(os.path.join(REC, r), "rb") as f:
                datos = f.read()
            if hashlib.sha256(datos).hexdigest()[:8] != m.group(1):
                fallos.append("la huella del nombre no es la del archivo: recursos/%s (corre: python3 -I portada/traducir.py)" % r)
            partes.append(datos.decode("utf-8"))
    for src in re.findall(r"<script\b[^>]*\ssrc=\"([^\"]*)\"", pag):
        if not re.match(r"(?:\.\./|/)?recursos/", src):
            fallos.append("%s: hay un <script src=> que no es de recursos/: %s" % (donde, src))
    return "\n".join(partes)


h = con_recursos(html_portada, "la portada")
# Parte visible: la página sin los <script> y sin etiquetas.
vis = re.sub(r"<script\b.*?</script>", "", html_portada, flags=re.S)
texto = re.sub(r"\s+", " ", re.sub(r"<[^>]+>", "", vis))


def exige(ok, msg):
    if not ok:
        fallos.append(msg)


exige(len(re.findall(r"<h1[\s>]", vis)) == 1, "debe haber exactamente un <h1>")
exige(not re.search(r"\[[A-ZÁÉÍÓÚÑ0-9 ·]{4,}\]", h), "quedan corchetes con texto en mayúsculas")
exige("{{" not in h, "queda un hueco {{")
exige("http://" not in h, "hay un http://")
for t in ("¡Chin a chin, todos llegan!", "¿Te vuelves", "Pasa tu san desde Excel."):
    exige(t in texto, "falta: " + t)
exige("https://app.misan.do/" in h, "falta: https://app.misan.do/")
for t in ("por WhatsApp.</h3>", 'id="gente"', 'id="capsulas"', 'id="contacto"', "Pruébalo aquí mismo", 'id="pruebalo"', "#pruebalo"):
    exige(t not in h, "no debe estar: " + t)
exige("Otro monto" in h, "falta: Otro monto")
exige("Detener la animación" not in h, "no debe estar: Detener la animación")
exige("pelicula" not in h and 'id="peli"' not in h, "la película se quitó en la 0.45.8: no debe quedar nada de ella")
# La animación del almanaque: corta (menos de 5 s, por eso no lleva «Pausar»), respeta «reducir movimiento» y sin JavaScript no hace falta.
exige("prefers-reduced-motion" in h and re.search(r"matchMedia\('\(prefers-reduced-motion: reduce\)'\)", h), "la animación del almanaque debe respetar «reducir movimiento»")
exige(re.search(r'<div class="vuela" data-fijo="vuela" aria-hidden="true"></div>', vis), "las hojas que caen (.vuela) van vacías en la página y ocultas a los lectores de pantalla")
exige(re.search(r'<p class="j-d" aria-hidden="true">15</p>', vis) and vis.count('class="puesto ') == 10, "sin JavaScript el almanaque debe enseñar el ejemplo: el día 15 y los 10 turnos")
exige("Mira cómo funciona" in texto, "falta: Mira cómo funciona")
# La oferta es el h1, fija desde el primer segundo, y la calculadora va arriba (decisión del 18 dic).
m1 = re.search(r"<h1[^>]*>(.*?)</h1>", vis, re.S)
exige(m1 and "cada quien ve cuánto pone, cuándo cobra y quién ya pagó" in m1.group(1), "el h1 debe ser la oferta: «Tu san claro: cada quien ve…»")
exige(0 < vis.find('id="calcula"') < vis.find('id="datos"') < vis.find('id="metas"'), "el almanaque (#calcula) va en la apertura; después, la calculadora (#datos), y luego las metas")
exige(vis.find('id="vd-video"') > vis.find('id="como-funciona"') > 0, "los vídeos van dentro de «Cómo funciona»")
exige(len(re.findall(r'<details class="faq"', vis)) == h.count('"@type":"Question"') > 20, "las preguntas van todas escritas en la página y son las del JSON-LD")
for q in re.findall(r'<summary class="faq-q"><span>([^<]+)</span>', vis):
    exige(q.startswith("¿") and q.endswith("?"), "pregunta sin ¿ o sin ?: " + q)
exige('<meta name="theme-color" content="#A8341F">' in html_portada and "--naranja:#A8341F" in h and "#BF4417" not in h, "el naranja es el exacto de la app: #A8341F")
exige("ganancia" not in texto.lower(), "la palabra es «comisión», nunca «ganancia»")
exige("https://app.misan.do/#/nuevo" in h, "falta: el botón que abre «Nuevo san» con los datos de la calculadora")
exige("https://misan.do/android/" in h, "falta: el enlace «MiSan para Android (piloto)»")
exige("fonts.googleapis.com" not in h, "las fuentes van en portada/fuentes/, no en Google Fonts")
ids = re.findall(r'\sid="([^"]+)"', vis)
repetidos = sorted(set(i for i in ids if ids.count(i) > 1))
exige(not repetidos, "ids repetidos en la página: " + ", ".join(repetidos))
for ancla in set(re.findall(r'href="#([\w-]+)"', vis)):
    exige(('id="%s"' % ancla) in vis, "enlace interno roto: #" + ancla)
exige(len(html_portada.encode("utf-8")) < 70 * 1024, "el HTML pesa 70 KB o más: lo grande va en portada/recursos/")
exige(len(h.encode("utf-8")) < 300 * 1024, "con su CSS y su JS pesa 300 KB o más")
exige('id="tpl"' not in h, "la plantilla va en recursos/portada.<huella>.js, no en la página")

# Vídeos de «Cómo funciona»: lo que la página nombra existe, lleva su huella en el nombre y en la carpeta no sobra nada.
VID = os.path.join(os.path.dirname(RUTA), "videos")
refs = set(re.findall(r"videos/([a-z0-9.-]+\.(?:mp4|jpg))", h))
disco = set(os.listdir(VID)) if os.path.isdir(VID) else set()
exige(any(r.endswith(".mp4") for r in refs), "falta: algún vídeo en «Cómo funciona»")
for r in sorted(refs - disco):
    fallos.append("la página nombra videos/%s y ese archivo no existe" % r)
for r in sorted(disco - refs - {"subtitulos"}):
    fallos.append("sobra en portada/videos: %s (la página no lo usa)" % r)
for r in sorted(refs & disco):
    exige(re.search(r"\.[0-9a-f]{8}\.(mp4|jpg)$", r), "sin huella de 8 cifras en el nombre: " + r)
    if r.endswith(".mp4"):
        exige(os.path.getsize(os.path.join(VID, r)) < 40 * 1024 * 1024, "vídeo de 40 MB o más: " + r)
exige('preload="none"' in vis, 'el reproductor debe llevar preload="none" (nada se descarga hasta tocar)')
exige("VIDEO_URL" not in h, "no debe estar: VIDEO_URL")
exige("Míralo en vídeo" in texto, "falta: Míralo en vídeo")

# Subtítulos: lo que la página nombra existe, empieza por WEBVTT, y en/fr tienen las mismas pistas y tiempos que es.
SUB = os.path.join(VID, "subtitulos")
srefs = set()
for d, _, fs in os.walk(os.path.dirname(RUTA)):
    for f in fs:
        if f == "index.html":
            with open(os.path.join(d, f), encoding="utf-8") as a:
                srefs |= set(re.findall(r"videos/subtitulos/([^\"'\s)]+)", a.read()))
sdisco = set(os.listdir(SUB)) if os.path.isdir(SUB) else set()
exige(srefs, "faltan los subtítulos de los vídeos")
for r in sorted(srefs - sdisco):
    fallos.append("la página nombra videos/subtitulos/%s y ese archivo no existe" % r)
for r in sorted(sdisco - srefs):
    fallos.append("sobra en portada/videos/subtitulos: %s (ninguna página lo usa)" % r)
tiempos = {}
for r in sorted(sdisco):
    with open(os.path.join(SUB, r), encoding="utf-8-sig") as a:
        t = a.read().replace("\r\n", "\n")
    exige(t.split("\n", 1)[0].split(" ")[0] == "WEBVTT", "no empieza por WEBVTT: videos/subtitulos/" + r)
    pistas = [c.split("\n") for c in re.split(r"\n{2,}", t.strip())[1:]]
    exige(pistas and all(len(c) > 1 and " --> " in c[0] for c in pistas), "pista sin tiempos o sin texto: videos/subtitulos/" + r)
    exige(all(len(c) <= 3 and all(len(x) <= 40 for x in c[1:]) for c in pistas), "pista de más de 2 líneas o de 40 letras: videos/subtitulos/" + r)
    m = re.fullmatch(r"([a-z0-9-]+)\.(es|en|fr)\.[0-9a-f]{8}\.vtt", r)
    exige(m, "nombre de subtítulos sin idioma o sin huella: " + r)
    if m:
        tiempos.setdefault(m.group(1), {})[m.group(2)] = [c[0].split(" --> ") for c in pistas]
for nombre, t in sorted(tiempos.items()):
    exige(set(t) == {"es", "en", "fr"}, "subtítulos de %s: faltan idiomas (hay %s)" % (nombre, ", ".join(sorted(t))))
    for i in ("en", "fr"):
        exige(t.get(i) == t.get("es"), "subtítulos de %s: el %s no tiene las mismas pistas y tiempos que el español" % (nombre, i))

# Fuentes propias: lo que la página nombra existe, lleva huella y en la carpeta no sobra nada (más las licencias).
FUE = os.path.join(os.path.dirname(RUTA), "fuentes")
LICENCIAS = {"LICENCIA-Sofia-Sans.txt", "LICENCIA-Sofia-Sans-Extra-Condensed.txt"}
frefs = set(re.findall(r"fuentes/([a-z0-9.-]+\.woff2)", h))
fdisco = set(os.listdir(FUE)) if os.path.isdir(FUE) else set()
exige(frefs, "faltan las fuentes en portada/fuentes/")
for r in sorted(frefs - fdisco):
    fallos.append("la página nombra fuentes/%s y ese archivo no existe" % r)
for r in sorted(fdisco - frefs - LICENCIAS):
    fallos.append("sobra en portada/fuentes: %s (la página no lo usa)" % r)
for r in sorted(frefs):
    exige(re.search(r"\.[0-9a-f]{8}\.woff2$", r), "sin huella de 8 cifras en el nombre: fuentes/" + r)
exige(LICENCIAS <= fdisco, "faltan las licencias de las fuentes en portada/fuentes/")

# Vista previa al compartir el enlace (WhatsApp, Facebook…): imagen con huella, que existe, ligera y de 1200×630.
# Dos imágenes permitidas: la de la portada (misan.<huella>.jpg) y la de la encuesta (encuesta.<huella>.jpg).
COMP = os.path.join(os.path.dirname(RUTA), "compartir")
ENC = os.path.join(os.path.dirname(RUTA), "encuesta", "index.html")
html_encuesta = open(ENC, encoding="utf-8").read() if os.path.isfile(ENC) else ""
he = con_recursos(html_encuesta, "encuesta") if html_encuesta else ""


def comprueba_imagen(pag, etiqueta, prefijo):
    """Comprueba el og:image de una página y devuelve los nombres de imagen que usa."""
    ims = re.findall(r'<meta property="og:image" content="https://misan\.do/compartir/([a-z0-9.-]+\.jpg)">', pag)
    exige(len(ims) == 1, "%s: debe haber exactamente un og:image en https://misan.do/compartir/" % etiqueta)
    for im in ims:
        exige(im.startswith(prefijo + "."), "%s: la imagen debe llamarse %s.<huella>.jpg" % (etiqueta, prefijo))
        exige(re.search(r"\.[0-9a-f]{8}\.jpg$", im), "sin huella de 8 cifras en el nombre: compartir/" + im)
        ruta_im = os.path.join(COMP, im)
        if not os.path.isfile(ruta_im):
            fallos.append("%s nombra compartir/%s y ese archivo no existe" % (etiqueta, im))
            continue
        datos = open(ruta_im, "rb").read()
        exige(len(datos) < 300 * 1024, "la imagen de compartir pesa 300 KB o más (WhatsApp la descarta): " + im)
        exige(re.search(r"\.([0-9a-f]{8})\.jpg$", im).group(1) == hashlib.sha256(datos).hexdigest()[:8],
              "la huella del nombre no es la del archivo (sha256): " + im)
        # Tamaño del JPEG: se lee del primer marcador SOF.
        i, tam = 2, None
        while i + 9 < len(datos) and datos[i] == 0xFF:
            m, largo = datos[i + 1], int.from_bytes(datos[i + 2:i + 4], "big")
            if 0xC0 <= m <= 0xCF and m not in (0xC4, 0xC8, 0xCC):
                tam = (int.from_bytes(datos[i + 7:i + 9], "big"), int.from_bytes(datos[i + 5:i + 7], "big"))
                break
            i += 2 + largo
        exige(tam == (1200, 630), "la imagen de compartir debe medir 1200×630 (mide %s): %s" % (tam, im))
        exige(('<meta name="twitter:image" content="https://misan.do/compartir/%s">' % im) in pag, "%s: twitter:image debe ser la misma imagen" % etiqueta)
    for t in ('<meta property="og:image:width" content="1200">', '<meta property="og:image:height" content="630">',
              '<meta name="twitter:card" content="summary_large_image">', '<meta property="og:image:type" content="image/jpeg">'):
        exige(t in pag, "%s: falta %s" % (etiqueta, t))
    og_t = re.search(r'<meta property="og:title" content="([^"]+)">', pag)
    og_d = re.search(r'<meta property="og:description" content="([^"]+)">', pag)
    exige(og_t and len(og_t.group(1)) <= 60, "%s: og:title falta o pasa de 60 letras (se corta al compartir)" % etiqueta)
    exige(og_d and len(og_d.group(1)) <= 90, "%s: og:description falta o pasa de 90 letras (se corta al compartir)" % etiqueta)
    return ims


usadas = comprueba_imagen(h, "portada", "misan")
if he:
    usadas += comprueba_imagen(he, "encuesta", "encuesta")
for idioma in ("en", "fr"):
    for rel, prefijo in (("index.html", "misan"), ("encuesta/index.html", "encuesta")):
        r = os.path.join(os.path.dirname(RUTA), idioma, *rel.split("/"))
        if os.path.isfile(r):  # si falta, lo dice traducir.py
            with open(r, encoding="utf-8") as f:
                comprueba_imagen(f.read(), idioma + "/" + rel, prefijo)
for sobra in sorted(set(os.listdir(COMP)) - set(usadas)) if os.path.isdir(COMP) else []:
    fallos.append("sobra en portada/compartir: %s (la página no lo usa)" % sobra)

# Encuesta pública (portada/encuesta/index.html): sin nada externo, sin llaves, con sus cuatro rutas y sus 12 preguntas.
if not he:
    fallos.append("falta portada/encuesta/index.html")
else:
    ve = re.sub(r"<script\b.*?</script>", "", html_encuesta, flags=re.S)
    te = re.sub(r"\s+", " ", re.sub(r"<[^>]+>", "", ve))
    exige(len(re.findall(r"<h1[\s>]", ve)) == 1, "encuesta: la parte visible debe tener un solo <h1> (cada pantalla que arma el script lleva uno)")
    exige(len(re.findall(r"<h1[\s>]", he)) >= 5, "encuesta: cada pantalla armada por el script debe llevar su <h1>")
    exige("http://" not in he, "encuesta: hay un http://")
    exige("fonts.googleapis" not in he, "encuesta: no puede usar Google Fonts")
    exige("ganancia" not in te.lower() and "ganancia" not in he.lower(), "encuesta: la palabra «ganancia» no se usa")
    exige("eyJ" not in he, "encuesta: parece haber una llave (eyJ…) dentro de la página")
    exige(not re.search(r"(?i)(apikey|api_key|secret|service_role|anon_key)", he), "encuesta: no debe nombrar llaves (apikey, secret, anon_key…)")
    exige('name="robots"' not in he, "encuesta: no debe llevar robots noindex (tiene que poder compartirse)")
    exige('lang="es"' in he and 'name="viewport"' in he and 'name="theme-color"' in he and 'rel="icon"' in he, "encuesta: faltan lang, viewport, theme-color o favicon")
    exige("<title>" in he and 'name="description"' in he, "encuesta: faltan title o description")
    for ruta in ("/encuesta/api/rest/v1/rpc/encuesta_guardar", "/encuesta/api/auth/v1/otp", "/encuesta/api/auth/v1/verify",
                 "/encuesta/api/rest/v1/rpc/encuesta_dejar_correo"):
        exige(ruta in he, "encuesta: falta la ruta " + ruta)
    for n in range(1, 13):
        exige(("{k:'p%d'" % n) in he, "encuesta: falta la pregunta p%d" % n)
    for t in ("¿Cómo es tu san?", "Gracias por tu tiempo.", "¡Chin a chin, todos llegan!", "Enviar sin correo", "/privacidad/"):
        exige(t in he, "encuesta: falta: " + t)
    # Toda pregunta (texto entre «¿» y «?») abre con ¿ y cierra con ?.
    for frase in re.findall(r"t:tr\('([^']*\?)'", he):
        exige(frase.startswith("¿") and frase.count("¿") == frase.count("?"), "encuesta: pregunta sin ¿ o sin ?: " + frase)
    # Archivos de la carpeta: solo la página y el probador (que el workflow quita del paquete).
    carp = set(os.listdir(os.path.dirname(ENC)))
    for sobra in sorted(carp - {"index.html", "probar.py"}):
        fallos.append("sobra en portada/encuesta: %s" % sobra)
    exige(set(re.findall(r"fuentes/([a-z0-9.-]+\.woff2)", he)) <= fdisco, "encuesta: nombra una fuente que no existe en portada/fuentes/")
    # Huecos: un archivo de pruebas o de generación nunca debe ir dentro de lo que se publica.
    exige(os.path.isfile(os.path.join(os.path.dirname(RUTA), "generar_encuesta_imagen.py")), "falta portada/generar_encuesta_imagen.py")

# Páginas legales (privacidad y términos): existen, están al día con el .dart y no tienen relleno.
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
for nombre in ("privacidad", "terminos"):
    ruta = os.path.join(os.path.dirname(RUTA), nombre, "index.html")
    if not os.path.isfile(ruta):
        fallos.append("falta portada/%s/index.html" % nombre)
        continue
    pagina = open(ruta, encoding="utf-8").read()
    sin_css = re.sub(r"<style>.*?</style>", "", pagina, flags=re.S)
    exige(not re.search(r"\[[^\]\n]*\]", sin_css), "%s: quedan corchetes de relleno" % nombre)
    exige("{{" not in pagina, "%s: queda un hueco {{" % nombre)
    exige("<script" not in pagina, "%s: no debe llevar JavaScript" % nombre)
    exige('href="/terminos/"' in h and 'href="/privacidad/"' in h, "la portada debe enlazar a /terminos/ y /privacidad/")
# Idiomas: las legales en español son las de tools/generar_legales.py más los bloques de idioma, y en/ y fr/ están al día.
if os.path.isfile(os.path.join(RAIZ, "tools", "generar_legales.py")):
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location("traducir", os.path.join(os.path.dirname(RUTA), "traducir.py"))
    traducir = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(traducir)
    fallos += traducir.comprobar()
    spec = importlib.util.spec_from_file_location("generar_legales", os.path.join(RAIZ, "tools", "generar_legales.py"))
    legales = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(legales)
    textos, version = legales.leer_cadenas()
    for p in legales.PAGINAS:  # lo mismo que «generar_legales.py --comprobar»
        r = os.path.join(os.path.dirname(RUTA), p["dir"], "index.html")
        if os.path.isfile(r):
            with open(r, encoding="utf-8", newline="") as f:
                exige(legales.sin_bloques(f.read()) == legales.pagina(p, textos, version),
                      "%s: desincronizada (corre: python3 -I tools/generar_legales.py y después portada/traducir.py)" % p["dir"])
else:
    fallos.append("falta tools/generar_legales.py")

# Buscadores e íconos: robots, sitemap = páginas que existen, 404, íconos con su tamaño y manifiesto.
AQUI = os.path.dirname(RUTA)


def lee(nombre, binario=False):
    r = os.path.join(AQUI, nombre)
    if not os.path.isfile(r):
        fallos.append("falta portada/" + nombre)
        return b"" if binario else ""
    with open(r, "rb") as f:
        d = f.read()
    return d if binario else d.decode("utf-8")


robots = lee("robots.txt")
exige("Sitemap: https://misan.do/sitemap.xml" in robots and "Allow: /" in robots and "Disallow" not in robots, "robots.txt debe permitir todo y apuntar al sitemap")
hay = set()
for d, _, fs in os.walk(AQUI):
    if "index.html" in fs:
        r = os.path.relpath(d, AQUI).replace(os.sep, "/")
        hay.add("https://misan.do/" + ("" if r == "." else r + "/"))
locs = re.findall(r"<loc>([^<]+)</loc>", lee("sitemap.xml"))
exige(len(locs) == len(set(locs)) and set(locs) == hay, "sitemap.xml no coincide con las páginas que existen: %s" % sorted(set(locs) ^ hay))
for nombre, lado, tipo in (("icono-192.png", 192, 6), ("icono-512.png", 512, 6), ("apple-touch-icon.png", 180, 2)):
    d = lee(nombre, True)  # tipo 2 = RGB, sin transparencia; 6 = RGBA
    exige(d[:8] == b"\x89PNG\r\n\x1a\n" and int.from_bytes(d[16:20], "big") == int.from_bytes(d[20:24], "big") == lado and d[25] == tipo,
          "%s debe ser un PNG de %d×%d%s" % (nombre, lado, lado, " sin transparencia" if tipo == 2 else ""))
ico = lee("favicon.ico", True)
exige(ico[:4] == b"\0\0\1\0" and sorted(ico[6 + 16 * k] for k in range(ico[4])) == [16, 32, 48], "favicon.ico debe traer 16, 32 y 48")
try:
    mani = json.loads(lee("site.webmanifest"))
    exige(mani["name"] == "MiSan" and mani["start_url"] == "/" and mani["theme_color"] == "#A8341F" and {x["src"] for x in mani["icons"]} == {"/icono-192.png", "/icono-512.png"}, "site.webmanifest: nombre, start_url, color o íconos")
except (ValueError, KeyError) as e:
    fallos.append("site.webmanifest no se puede leer: %r" % e)
h404 = lee("404.html")
exige('name="robots" content="noindex"' in h404 and "<script" not in h404 and "http://" not in h404, "404.html: noindex, sin JavaScript y sin http://")
exige(set(re.findall(r'<a [^>]*href="([^"]+)"', h404)) == {"/", "/en/", "/fr/"}, "404.html: solo enlaza a /, /en/ y /fr/")
exige(not re.search(r"(?:href|src)=\"(?!/|data:)|url\((?!/)", h404), "404.html: todas las rutas deben ser absolutas (se sirve desde cualquier ruta)")
exige(set(re.findall(r"/fuentes/([a-z0-9.-]+\.woff2)", h404)) <= fdisco, "404.html: nombra una fuente que no existe")
exige("traducir" not in globals() or traducir.ICONOS in h404, "404.html: los enlaces de los íconos no son los de las demás páginas")
exige("ganancia" not in h404.lower(), "404.html: la palabra «ganancia» no se usa")

# En todas las páginas: letra en rem, nada de Google Fonts y «Saltar al contenido».
con_recursos(h404, "404.html")
usados = set(re.findall(r"/recursos/([^\"'\s)]+)", h404))
for u in sorted(hay):
    rel = u[len("https://misan.do/"):] + "index.html"
    t = lee(rel)
    enlazados = set(re.findall(r"recursos/([^\"'\s)]+)", t))
    usados |= enlazados
    t = con_recursos(t, rel)
    css = "".join(re.findall(r"<style>(.*?)</style>", t, re.S))
    css += "".join(lee("recursos/" + r) for r in sorted(enlazados) if r.endswith(".css"))
    for r in re.findall(r"url\(\.\./([^)]+)\)", css):
        exige(os.path.isfile(os.path.join(AQUI, r)), "%s: su CSS nombra %s y ese archivo no existe" % (rel, r))
    for r in re.findall(r'<link rel="preload"[^>]*href="(?:\.\./|/)?([^"]+)"', t):
        exige("../" + r in css, "%s: precarga %s y su CSS no lo usa" % (rel, r))
    exige(not re.search(r"font-size:[^;}]*\dpx|font:\d+ [\d.]+px", css), rel + ": hay un tamaño de letra en px (va en rem: px ÷ 16)")
    exige("fonts.googleapis" not in t and "fonts.gstatic" not in t, rel + ": no puede usar Google Fonts")
    exige(re.search(r'<body>\s*<a class="salta" href="#(contenido|app)">', t), rel + ": «Saltar al contenido» debe ser lo primero del <body>")
for sobra in sorted(set(os.listdir(REC)) - usados):
    fallos.append("sobra en portada/recursos: %s (ninguna página lo usa)" % sobra)
exige(texto.count("© 2026 MiSan") == 1, "el pie debe decir «© 2026 MiSan» una vez")
# El molde «Frase. No tal cosa.»: como mucho una vez en la prosa de la portada. Las listas no cuentan:
# en «Lo que no es» cada punto empieza por «No» a propósito, y así se entiende mejor.
moldes = re.findall(r"[^.!?]*[.!]\s+No\s[^.!?]*[.!?]", re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", re.sub(r"<!--.*?-->|<style.*?</style>|<li\b.*?</li>", " ", vis, flags=re.S)))))
exige(len(moldes) <= 1, "el molde «X. No Y.» se repite: %s" % [m.strip()[-90:] for m in moldes])

if fallos:
    print("FALLA:")
    for f in fallos:
        print(" -", f)
    sys.exit(1)
print("Todo bien: HTML de %d KB (%d KB con su CSS y su JS) · español, inglés y francés al día" % (len(html_portada.encode("utf-8")) // 1024, len(h.encode("utf-8")) // 1024))
