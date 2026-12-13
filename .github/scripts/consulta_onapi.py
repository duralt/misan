#!/usr/bin/env python3
"""Consulta el buscador público de signos de ONAPI con un navegador real.

MODO=explorar  Imprime solo la forma técnica de la página: archivos, pedidos de red,
               nombres de campos y errores. Nunca valores de los resultados.
MODO=buscar    Busca cada texto y muestra solo los signos cuyo nombre es «MI SAN» / «MISAN»
               o empieza así: nombre, tipo, clases, actividad, números, fechas y estado.
               De los demás resultados solo dice cuántos son.
El registro donde esto corre es público: aquí no se imprime ningún titular ni dato de persona.
"""
import json
import os
import re
import unicodedata

from playwright.sync_api import sync_playwright

MODO = os.environ.get("MODO", "explorar")
TEXTOS = [t.strip() for t in os.environ.get("TEXTOS", "MI SAN").split("|") if t.strip()]
ENTRADAS = [
    "https://www.onapi.gob.do/busquedas2021/signos/buscar",
    "https://www.onapi.gob.do/busquedas2021/",
]

ESQUEMA = r"""() => {
  const vis = e => { const r = e.getBoundingClientRect(); return r.width > 0 && r.height > 0; };
  const t = (s, n) => (s || '').replace(/\s+/g, ' ').trim().slice(0, n || 70);
  const out = [];
  const sel = 'input,select,textarea,button,mat-select,ng-select,a[routerlink],a[href],[role=tab],[role=button],[role=combobox]';
  document.querySelectorAll(sel).forEach(e => {
    out.push({
      tag: e.tagName.toLowerCase(), type: e.getAttribute('type'), name: e.getAttribute('name'),
      id: e.id || null, fc: e.getAttribute('formcontrolname'), ph: e.getAttribute('placeholder'),
      aria: e.getAttribute('aria-label'), href: e.getAttribute('href') || e.getAttribute('routerlink'),
      txt: t(e.innerText), vis: vis(e),
      ops: e.tagName === 'SELECT' ? [...e.options].map(o => t(o.text) + '=' + o.value).slice(0, 60) : undefined,
    });
  });
  return {
    scripts: [...document.scripts].map(s => s.src).filter(Boolean),
    elementos: out,
    texto: t(document.body.innerText, 1500),
  };
}"""


def forma(v, prof=0):
    """La forma de un JSON (nombres de campos y tipos), sin ningún valor."""
    if isinstance(v, dict):
        if prof >= 4:
            return "{…}"
        return {k: forma(x, prof + 1) for k, x in list(v.items())[:60]}
    if isinstance(v, list):
        return [f"lista de {len(v)}", forma(v[0], prof + 1)] if v else ["lista vacía"]
    return type(v).__name__


def norm(s):
    s = unicodedata.normalize("NFD", s or "")
    s = "".join(c for c in s if unicodedata.category(c) != "Mn").upper()
    return re.sub(r"[^A-Z0-9]+", " ", s).strip()


EXACTO = re.compile(r"(^| )(MI SAN|MISAN)( |$)")
CERCA = re.compile(r"(^| )(MI SAN|MISAN)")
# Lo único que sale al registro público. Nunca: titular, gestor, domicilio, imágenes.
CAMPOS = ("texto", "tipo", "subTipo", "tipoSigno", "clases", "aplicadoAProteger", "certificado",
          "expedicion", "vencimiento", "enTramite", "status")


def buscar():
    vistos = set()
    with sync_playwright() as p:
        nav = p.chromium.launch()
        page = nav.new_context(locale="es-DO", viewport={"width": 1280, "height": 900}).new_page()
        page.goto(ENTRADAS[0], wait_until="networkidle", timeout=60000)
        campo = page.locator("input[name='texto']:visible")
        campo.wait_for(timeout=30000)
        for texto in TEXTOS:
            campo.fill("")
            campo.fill(texto)
            try:
                with page.expect_response(lambda r: "/bsapi26/signos?" in r.url, timeout=45000) as info:
                    campo.press("Enter")
                resp = info.value
                datos = resp.json() if resp.status == 200 else []
                print(f"\n== «{texto}» · respuesta {resp.status} · {len(datos)} resultados ==")
            except Exception as e:  # noqa: BLE001
                print(f"\n::warning::«{texto}»: sin respuesta ({type(e).__name__})")
                continue
            exactos = [d for d in datos if EXACTO.search(norm(d.get("texto")))]
            cerca = [d for d in datos if d not in exactos and CERCA.search(norm(d.get("texto")))]
            print(f"   nombre igual: {len(exactos)} · empieza igual: {len(cerca)} · otros que no se muestran: {len(datos) - len(exactos) - len(cerca)}")
            for marca, grupo in (("IGUAL", exactos), ("PARECIDO", cerca)):
                for d in grupo:
                    llave = (d.get("serieExpediente"), d.get("numeroExpediente"), d.get("certificado"), d.get("texto"))
                    if llave in vistos:
                        continue
                    vistos.add(llave)
                    fila = {k: (str(d.get(k))[:170] if d.get(k) is not None else None) for k in CAMPOS}
                    fila["expediente"] = f"{d.get('serieExpediente')}-{d.get('numeroExpediente')}"
                    print(f"   [{marca}] " + json.dumps(fila, ensure_ascii=False))
            page.wait_for_timeout(1500)
        nav.close()


def mostrar(datos, vistos):
    exactos = [d for d in datos if EXACTO.search(norm(d.get("texto")))]
    cerca = [d for d in datos if d not in exactos and CERCA.search(norm(d.get("texto")))]
    print(f"   nombre igual: {len(exactos)} · empieza igual: {len(cerca)} · otros que no se muestran: {len(datos) - len(exactos) - len(cerca)}")
    for marca, grupo in (("IGUAL", exactos), ("PARECIDO", cerca)):
        for d in grupo:
            llave = (d.get("serieExpediente"), d.get("numeroExpediente"), d.get("certificado"), d.get("texto"))
            if llave in vistos:
                continue
            vistos.add(llave)
            fila = {k: (str(d.get(k))[:120] if d.get(k) is not None else None) for k in CAMPOS}
            fila["expediente"] = f"{d.get('serieExpediente')}-{d.get('numeroExpediente')}"
            print(f"   [{marca}] " + json.dumps(fila, ensure_ascii=False))


def ampliar():
    """Segunda pasada: tipos de búsqueda, tipos de signo y las clases de dinero y software."""
    vistos = set()
    with sync_playwright() as p:
        nav = p.chromium.launch()
        page = nav.new_context(locale="es-DO", viewport={"width": 1280, "height": 900}).new_page()
        with page.expect_response(lambda r: r.url.endswith("/bsapi26/lookups"), timeout=60000) as lk:
            page.goto(ENTRADAS[0], wait_until="networkidle", timeout=60000)
        try:
            print("== LOOKUPS ==\n", json.dumps(lk.value.json(), ensure_ascii=False)[:2500])
        except Exception as e:  # noqa: BLE001
            print("lookups: no se pudo leer", type(e).__name__)
        campo = page.locator("input[name='texto']:visible")
        campo.wait_for(timeout=30000)

        def opciones(nombre):
            page.locator(f"mat-select[name='{nombre}']").click()
            page.wait_for_timeout(700)
            ops = [o.strip() for o in page.locator("mat-option").all_inner_texts()]
            page.keyboard.press("Escape")
            page.wait_for_timeout(400)
            return ops

        tipos_busq = opciones("selTipoBusq")
        print("\n== TIPOS DE BÚSQUEDA ==", tipos_busq)
        print("== TIPOS DE SIGNO ==", opciones("selTipo"))

        def consulta(texto, nota):
            campo.fill("")
            campo.fill(texto)
            try:
                with page.expect_response(lambda r: "/bsapi26/signos" in r.url and "lookups" not in r.url, timeout=45000) as info:
                    campo.press("Enter")
                r = info.value
                datos = r.json() if r.status == 200 else []
                if not isinstance(datos, list):
                    datos = []
                print(f"\n== «{texto}» · {nota} · {r.status} · {len(datos)} resultados ==\n   {r.url}")
                mostrar(datos, vistos)
            except Exception as e:  # noqa: BLE001
                print(f"\n::warning::«{texto}» · {nota}: sin respuesta ({type(e).__name__})")
            page.wait_for_timeout(1200)

        clases = (9, 35, 36, 42)
        for c in clases:
            page.locator(f"#mat-button-toggle-{c}-button").click()
        for texto in TEXTOS:
            consulta(texto, f"clases {clases}")
        for c in clases:
            page.locator(f"#mat-button-toggle-{c}-button").click()

        def tipo(nombre):
            page.locator("mat-select[name='selTipo']").click()
            page.wait_for_timeout(600)
            page.get_by_role("option", name=nombre, exact=True).click()
            page.wait_for_timeout(800)

        tipo("Marca")
        for texto in TEXTOS:
            consulta(texto, "solo marcas, todas las clases")
        tipo("Nombre comercial")
        consulta("MISAN", "solo nombres comerciales")
        tipo("(todos)")

        # ¿Hay tope de resultados? Una palabra muy común lo dice (solo se imprime la cantidad).
        campo.fill("SAN")
        with page.expect_response(lambda r: "/bsapi26/signos?" in r.url, timeout=60000) as info:
            campo.press("Enter")
        r = info.value
        try:
            print(f"\n== tope: «SAN» devuelve {len(r.json())} resultados ==")
        except Exception:  # noqa: BLE001
            print("\n== tope: no se pudo leer ==", r.status)
        cab = {k: v for k, v in r.request.headers.items()
               if not k.startswith((":", "sec-")) and k not in ("host", "cookie", "content-length", "accept-encoding", "user-agent", "referer", "connection")}
        print("   cabeceras del pedido (solo nombres):", sorted(cab))

        # Por subtipo, para que el tope no esconda un «MISAN» exacto.
        pedir = "async ([u, h]) => { const r = await fetch(u, {headers: h}); return [r.status, await r.text()]; }"
        for t, st in (("NO", "NO"), ("NO", "RO"), ("NO", "EM"), ("LE", ""), ("MA", "")):
            for texto in TEXTOS:
                u = f"https://www.onapi.gob.do/bsapi26/signos?tipo={t}&subtipo={st}&texto={texto.replace(' ', '%20')}&clases="
                try:
                    est, cuerpo = page.evaluate(pedir, [u, cab])
                    datos = json.loads(cuerpo) if est == 200 else []
                    print(f"\n== directo tipo={t} subtipo={st or '-'} «{texto}» · {est} · {len(datos)} resultados ==")
                    if isinstance(datos, list):
                        mostrar(datos, vistos)
                except Exception as e:  # noqa: BLE001
                    print(f"\n== directo tipo={t} subtipo={st or '-'} «{texto}»: falló ({type(e).__name__}) ==")
                page.wait_for_timeout(700)
        nav.close()


def main():
    pedidos, respuestas, consola = [], [], []
    with sync_playwright() as p:
        nav = p.chromium.launch()
        ctx = nav.new_context(locale="es-DO", viewport={"width": 1280, "height": 900})
        page = ctx.new_page()

        def al_pedir(r):
            if r.resource_type in ("xhr", "fetch"):
                pedidos.append({"m": r.method, "u": r.url, "d": (r.post_data or "")[:600]})

        def al_responder(r):
            if r.request.resource_type not in ("xhr", "fetch"):
                return
            item = {"u": r.url, "s": r.status, "t": r.headers.get("content-type", "")}
            try:
                if "json" in item["t"]:
                    item["forma"] = forma(r.json())
            except Exception as e:  # noqa: BLE001
                item["forma"] = f"(no se pudo leer: {type(e).__name__})"
            respuestas.append(item)

        page.on("request", al_pedir)
        page.on("response", al_responder)
        page.on("console", lambda m: consola.append(f"{m.type}: {m.text[:200]}") if m.type in ("error", "warning") else None)
        page.on("pageerror", lambda e: consola.append(f"pageerror: {str(e)[:200]}"))

        for url in ENTRADAS:
            try:
                page.goto(url, wait_until="networkidle", timeout=60000)
            except Exception as e:  # noqa: BLE001
                print(f"::warning::No cargó {url}: {type(e).__name__}: {str(e)[:160]}")
                continue
            page.wait_for_timeout(2500)
            n = page.locator("input, select, mat-select, textarea").count()
            print(f"Entrada {url} → {page.url} · título «{page.title()}» · campos: {n}")
            if n:
                break

        esquema = page.evaluate(ESQUEMA)
        print("\n== ARCHIVOS ==")
        for s in esquema["scripts"]:
            print(" ", s)
        print("\n== TEXTO DE LA PÁGINA ANTES DE BUSCAR ==")
        print(esquema["texto"])
        print("\n== ELEMENTOS ==")
        for e in esquema["elementos"]:
            print(" ", json.dumps({k: v for k, v in e.items() if v not in (None, "", [])}, ensure_ascii=False))
        print("\n== PEDIDOS AL CARGAR ==")
        for q in pedidos:
            print(" ", q["m"], q["u"], q["d"])

        for texto in TEXTOS[:1]:
            antes_p, antes_r = len(pedidos), len(respuestas)
            campo = None
            for sel in ("input[formcontrolname*='ext' i]", "input[placeholder*='exto' i]", "input[name*='ext' i]",
                        "input[id*='ext' i]", "input[type='text']", "input[type='search']", "input:not([type])"):
                loc = page.locator(f"{sel}:visible")
                if loc.count():
                    campo = loc.last
                    print(f"\nCampo de texto: {sel} ({loc.count()} visibles)")
                    break
            if campo is None:
                print("\n::warning::No encontré el campo de texto")
                break
            campo.fill(texto)
            campo.press("Enter")
            page.wait_for_timeout(2000)
            if len(pedidos) == antes_p:
                boton = page.locator("button:visible, input[type=submit]:visible").filter(has_text=re.compile("buscar", re.I))
                print(f"Enter no pidió nada; botones «buscar»: {boton.count()}")
                if boton.count():
                    boton.first.click()
            try:
                page.wait_for_load_state("networkidle", timeout=30000)
            except Exception:  # noqa: BLE001
                pass
            page.wait_for_timeout(4000)
            print(f"\n== PEDIDOS AL BUSCAR «{texto}» ==")
            for q in pedidos[antes_p:]:
                print(" ", q["m"], q["u"], q["d"])
            print("\n== RESPUESTAS (solo la forma, sin valores) ==")
            for r in respuestas[antes_r:]:
                print(" ", r["s"], r["t"], r["u"])
                if "forma" in r:
                    print("    ", json.dumps(r["forma"], ensure_ascii=False)[:1800])
            print("\n== TABLA ==")
            print("  encabezados:", [h.strip()[:40] for h in page.locator("th:visible").all_inner_texts()][:30])
            print("  filas tbody tr:", page.locator("tbody tr").count(), "· mat-row:", page.locator("mat-row, .mat-row").count())
            avisos = page.locator("[role=alert]:visible, .alert:visible, snack-bar-container:visible, .mat-snack-bar-container:visible").all_inner_texts()
            print("  avisos:", [a.strip()[:150] for a in avisos][:5])

        print("\n== RESPUESTAS AL CARGAR (forma) ==")
        for r in respuestas[:12]:
            print(" ", r["s"], r["t"], r["u"])
        print("\n== ERRORES DE CONSOLA ==")
        for c in consola[:25]:
            print(" ", c)
        nav.close()


if __name__ == "__main__":
    {"buscar": buscar, "ampliar": ampliar}.get(MODO, main)()
