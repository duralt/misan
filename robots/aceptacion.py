#!/usr/bin/env python3
"""Suite FIJA de aceptación de MiSan (ver /home/claude/RECORRIDOS_ACEPTACION.md).

Cada recorrido (R1, R2, ...) termina en un ESTADO FINAL que se comprueba en pantalla Y en la base. Imprime UNA línea:
    ACEPTACION R1 PASA
    ACEPTACION R1 FALLA — paso «…» — se lee «…» — base: …
y al final `ACEPTACION RESUMEN: n pasan, m fallan`.

Se ejecuta con su flujo (.github/workflows/aceptacion.yml) o en local:
    APP_URL=https://…/ NAVEGADOR=webkit ACEPTACION_SOLO='R4|R9' python3 robots/aceptacion.py
ACEPTACION_SOLO: expresión con los recorridos a correr (vacío = todos los R…; los G… (galerías de capturas, p. ej. `^G1$` o `^G2$`) solo corren si se nombran).
La dirección base sale de la variable de entorno APP_URL (por defecto la beta). Cada recorrido usa sus propias cuentas robot
(hay tope de 10 sanes nuevos al día por cuenta). Reutiliza las funciones de galeria.py.
"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import galeria as g  # noqa: E402
import util as u  # noqa: E402

# Todos los nombres se reexportan: otros guiones (capturas7.py, capturas8.py) los piden a `aceptacion`.
# Las listas compartidas (RESULTADOS, R26_FOTOS, R26_TAG) se modifican en su sitio, nunca se reasignan.
from aceptacion_partes.comunes import RESULTADOS, Falla, leido, exige, recorrido, varios, pant  # noqa: F401
from aceptacion_partes.asistente import (  # noqa: F401
    TITULOS, ORDEN, veo, toco, abrir_nuevo_san, toco_nuevo_san, iniciar_nuevo, pregunta_actual, posicion,
    ida_y_vuelta_del_nombre, sigue_en_orden, sortear_y_seguir, marcar_sorteo_con_fecha, responder, caminar,
    crear_por_pasos, comprobar_san, r1, r2, miembros_de, cifras_para_empezar, falta_bloque_para_empezar, codigos_de,
    ver_inv, hoja_agregar, ir_a_armar,)
from aceptacion_partes.armar_y_descargas import r4, es_xlsx, bajar, r9  # noqa: F401
from aceptacion_partes.ayudas_de_pagos import (  # noqa: F401
    MESES_LARGOS, MESES, mis_avisos, armar_textos, texto_de_wa, comprobante, san_de_pagos,)
from aceptacion_partes.pagos import r5, r6, r7, r8  # noqa: F401
from aceptacion_partes.repetidos import r10, r12, r11  # noqa: F401
from aceptacion_partes.excel import (  # noqa: F401
    espera_resumen, exige_enlace_por_persona, soltar_celulares_de_la_lista, flujo_excel, r3,)
from aceptacion_partes.ayudas_de_capturas import (  # noqa: F401
    fecha_en, entrar_con_enlace, volcar_png, captura_t37, captura_pagos_te_enviaron,)
from aceptacion_partes.invitaciones import r13  # noqa: F401
from aceptacion_partes.miembros_y_armar import estado_miembros, tarjeta_en_armar, r16, INIT_FRASES_R14, r14, r15
from aceptacion_partes.san_abril import r17, r17b, _corta_cap, _razon_de_no_crear, _enmascara, _r17x  # noqa: F401
from aceptacion_partes.salidas_y_turnos import r18, r19  # noqa: F401
from aceptacion_partes.back_office import (  # noqa: F401
    ADMIN_URL, TITULOS_ADMIN, _hotp, totp, totp_vigente, aal_de, estado_admin, _ui, ve, entorno_admin,
    codigo_correo, entrar_admin, confirmar_alta, token_de, rpc_con, ok_paso, r21, config_poner, config_leer,)
from aceptacion_partes.whatsapp import (  # noqa: F401
    wa_entra, wa_entra_usuario, wa_fila, RE_FALTA_UN_PASO, pregunta_conexion_ok, desvalidar_celular, bsuid_nuevo,
    solo_digitos, otro_numero, contacto_entra, entrante_accion, ir_perfil, conecta_wa_en_app, pide_codigo_en_app,
    msgs_destino, msgs_wa, esperar_msg, ir_avisos, r20, ok_paso20,)
from aceptacion_partes.escritorio import (  # noqa: F401
    CAPTURAS_ESCRITORIO, DESTINOS_NAV, _cajas_destino, forma_de_navegacion, esperar_navegacion, tocar_en_riel, r22,
    _cajas_destino_boton,)
from aceptacion_partes.sesion_y_alarma import (  # noqa: F401
    R23_FRANJA, R23_ENTRAR, _r23_jwt_con_exp, _r23_sesion_vencida, _r23_mirar, r23, _r24_borrar_restos, r24,)
from aceptacion_partes.migrar import _r25_texto, _r25_todo_el_texto, _r25_san, r25  # noqa: F401
from aceptacion_partes.por_numeros import (  # noqa: F401
    CAPTURAS_0420, R26_FOTOS, R26_TAG, R26_OBLIGADAS, _r26_diag, _r26_foto, _r26_texto, _r26_ver, _r26_nota,
    _r26_bajar_hasta, _r26_sale, _r26_icono, _r26_dia, _r26_miembros, _r26_crear, _r26_cobra_cuadra, _r26_entrar,
    r26,)
from aceptacion_partes.tu_llevas_y_dolares import (  # noqa: F401
    R27_OBLIGADAS, R27_HOJA, _r27_al_crear, _r27_apagado, _r27_exige_apagado, _r27_abrir_hoja, _r27_esperar,
    _r27_san, _r27_numeros, _r27_menu, _r27_abrir_editar, _r27_cambiar_cuota, _r27_avisos, _r27, r27, R28_OBLIGADAS,
    R28_LINEA, R28_VIEJA, _r28_escribir_cuota, _r28_elegir_dolares, _r28_crear, _r28_entrar, _r28_tarjeta,
    _r28_en_marcha, _r28, r28,)
from aceptacion_partes.idiomas import (  # noqa: F401
    CAPTURAS_0450, IDIOMAS_DIR, R29_PANTALLAS, R29_SIN_TRADUCIR, R29_PREGUNTAS, R29_PROPIAS, _r29_Idioma,
    _r29_norma, _r29_foto, _r29_capturar, _r29_pastilla, _r29_marcar_casilla, _r29_hay_boton,
    _r29_elegir_en_pastilla, _r29_entrar, _r29_pestanas, _r29_pregunta, _r29_crear, _r29_datos, _r29_idioma_en_base,
    _r29_perfil, R29_LOCALES, _r29_invitacion, _idioma_recorrido, _r29_con_tag, r29, r30,)
from aceptacion_partes.reparto import r31  # noqa: F401
from aceptacion_partes.galerias import g1, G2_CAPTURAS, g2  # noqa: F401


# ------------------------------------------------------------------ la suite
RECORRIDOS = [("R1", r1), ("R2", r2), ("R3", r3), ("R4", r4), ("R5", r5), ("R6", r6), ("R7", r7), ("R8", r8), ("R9", r9),
              ("R10", r10), ("R11", r11), ("R12", r12), ("R13", r13), ("R14", r14), ("R15", r15), ("R16", r16), ("R17", r17), ("R17b", r17b), ("R18", r18), ("R19", r19), ("R20", r20), ("R21", r21), ("R22", r22), ("R23", r23), ("R24", r24), ("R25", r25), ("R26", r26), ("R27", r27), ("R28", r28), ("R29", r29), ("R30", r30), ("R31", r31), ("G1", g1), ("G2", g2)]
PENDIENTES = {}


def correr(G=None):
    solo = os.environ.get("ACEPTACION_SOLO", "").strip()
    quedan = []
    for nombre, fn in RECORRIDOS:
        if solo and not re.fullmatch(rf"(?:{solo})", nombre):
            continue
        if nombre.startswith("G") and not solo:   # las galerías (G…) no son de aceptación: solo corren si `ACEPTACION_SOLO` las nombra
            continue
        if nombre in PENDIENTES and os.environ.get("ACEPTACION_R3") != "1":
            print(f"ACEPTACION {nombre} PENDIENTE — {PENDIENTES[nombre]}", flush=True)
            quedan.append(nombre)
            continue
        recorrido(nombre, fn)
    n_ok = sum(1 for _, ok in RESULTADOS if ok)
    linea = f"ACEPTACION RESUMEN: {n_ok} pasan, {len(RESULTADOS) - n_ok} fallan" + (f", {len(quedan)} pendientes ({', '.join(quedan)})" if quedan else "")
    print(linea, flush=True)
    g.nota(linea)


def main():
    import time
    if not (u.URL and u.ANON and u.SERVICIO):
        print("MAL   faltan variables de entorno")
        print("ACEPTACION RESUMEN: sin resultado (faltan variables de entorno)")
        return 1
    from playwright.sync_api import sync_playwright
    try:
        import urllib.request
        with urllib.request.urlopen(u.APP_URL + "ahora.json", timeout=20) as r:
            print(f"aceptación {u.CORRIDA} navegador {u.NAVEGADOR} versión {json.loads(r.read().decode()).get('version', '?')} en {u.APP_URL}", flush=True)
    except Exception as ex:
        print(f"aceptación {u.CORRIDA} navegador {u.NAVEGADOR} en {u.APP_URL} (versión: {u.limpio(ex)[:60]})", flush=True)
    try:
        with sync_playwright() as pw:
            g.GLOBAL["nav"] = u.lanzar(pw)
            try:
                correr()
            finally:
                for r in g.CREADAS:
                    u.cerrar_contexto(r)
                g.GLOBAL["nav"].close()
    except Exception as ex:
        print(f"MAL   aceptación: {type(ex).__name__} {u.limpio(ex)[:200]}", flush=True)
    finally:
        u.limpiar(g.CREADAS)
    return 0


if __name__ == "__main__":
    sys.exit(main())
