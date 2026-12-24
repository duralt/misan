"""R10, R11 y R12: recargar y doble toque."""
import re

import galeria as g
import util as u
from util import tocar, hay
from aceptacion_partes.comunes import exige, varios
from aceptacion_partes.asistente import caminar, comprobar_san, r1, r2, toco, veo
from aceptacion_partes.armar_y_descargas import r4
from aceptacion_partes.pagos import r5, r6, r7


# ------------------------------------------------------------------ R10 y R12: recargar y doble toque (reutilizan los recorridos)
def r10():
        varios([("R1", lambda: r1(sfx="rl", recargar_en=("¿De cuánto es", "Así queda"))),
            ("R4", lambda: r4(sfx="rl", recargar=True))])


def r12():
    varios([("R1", lambda: r1(True, "dt")), ("R2", lambda: r2(True, "dt")), ("R4", lambda: r4(True, "dt")),
            ("R5", lambda: r5(True, "dt")), ("R6", lambda: r6(True, "dt")), ("R7", lambda: r7(True, "dt"))])


# ------------------------------------------------------------------ R11: calculadora → san
def r11():
    R = g.cuenta("r11", "Rosa", "Once", creadas=g.CREADAS)
    p = g.abrir(R)
    # 0.41.0 (teléfono): una cuenta sin sanes ve «Probar números en la calculadora» bajo las tres filas; con sanes, el botón «Calculadora» abajo
    for _ in range(6):
        if hay(p, r"^Calculadora|^Probar números en la calculadora"):
            break
        g.rodar(p, 450)
        p.wait_for_timeout(500)
    toco(p, r"^Calculadora|^Probar números en la calculadora", "«Probar números en la calculadora» (o «Calculadora») en Inicio", espera=10)
    veo(p, r"Calculadora de san", "debe abrir la calculadora")
    g.escribir_libre(p, r"¿Cuántos números\?", "8")
    g.escribir_libre(p, r"Cuota por número", "1500")
    tocar(p, r"^Semanal$")
    for _ in range(2):
        tocar(p, r"^Más$", espera=3)
        p.wait_for_timeout(200)
    p.wait_for_timeout(1200)
    calc = " | ".join(u.leidos(p))
    g.foto(p, "r11-calculadora", "R11: calculadora con 8 números × RD$1,500 semanal, comisión 2 %", "Inicio → Calculadora", abajo=False)
    # 0.44.0: con el selector de moneda la calculadora es más alta y el botón del final queda fuera de lo que la lista
    # tiene armado; se baja hasta que exista (quien usa la app también baja). El botón se sigue exigiendo.
    for _ in range(8):
        if hay(p, r"^Crear un san con estos datos$"):
            break
        g.rodar(p, 450)
        p.wait_for_timeout(400)
    toco(p, r"^Crear un san con estos datos$", "«Crear un san con estos datos»")
    p.wait_for_timeout(2500)
    p, visto, pend, resumen = caminar(p, "igual", "San R11", "r11", comision_calculadora=True)
    print("DIAG R11 calculadora: " + calc[:600].replace("\n", " · "), flush=True)
    print("DIAG R11 resumen: " + resumen[:900].replace("\n", " · "), flush=True)
    exige("1,500" in resumen or "1500" in resumen, "el resumen debe llevar la cuota de la calculadora (RD$1,500)", p, f"resumen: {resumen[:200]}")
    exige(re.search(r"\b8\b", resumen) is not None, "el resumen debe llevar los 8 números de la calculadora", p, f"resumen: {resumen[:200]}")
    comprobar_san(R, "San R11", {"nombre": "San R11", "modalidad": "igual", "frecuencia": "semanal", "cuota": 1500, "cupo": 8, "ganancia_pct": 2}, p, visto, "R11")
