"""Utilidades comunes: resultados, Falla, leído/exige, el ejecutor de cada recorrido."""
import os
import re

import galeria as g
import util as u


# Ruta del punto de entrada (robots/aceptacion.py): las capturas, las listas de Excel y los idiomas se buscan desde él.
ARCHIVO = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "aceptacion.py")

RESULTADOS = []   # (nombre, ok)


class Falla(Exception):
    def __init__(self, paso, se_lee="", base=""):
        super().__init__(paso)
        self.paso, self.se_lee, self.base = paso, se_lee, base


def leido(p, n=260):
    try:
        return " | ".join(x.replace("\n", " · ")[:60] for x in u.leidos(p))[:n]
    except Exception:
        return "(no se pudo leer la pantalla)"


def exige(cond, paso, p=None, base=""):
    if not cond:
        raise Falla(paso, leido(p) if p is not None else "", base)


def recorrido(nombre, fn):
    try:
        fn()
        linea = f"ACEPTACION {nombre} PASA"
        RESULTADOS.append((nombre, True))
    except Falla as f:
        linea = f"ACEPTACION {nombre} FALLA — paso «{f.paso}» — se lee «{f.se_lee}» — base: {f.base or '-'}"
        RESULTADOS.append((nombre, False))
    except Exception as ex:
        linea = f"ACEPTACION {nombre} FALLA — paso «excepción del robot» — se lee «{type(ex).__name__} {u.limpio(ex)[:160]}» — base: -"
        RESULTADOS.append((nombre, False))
    print(linea, flush=True)
    g.nota(linea)


def varios(partes):
    """Corre (nombre, función) y junta TODAS las fallas en una sola."""
    fallas = []
    for nombre, fn in partes:
        try:
            fn()
        except Falla as f:
            fallas.append((nombre, f))
        except Exception as ex:
            fallas.append((nombre, Falla("excepción del robot", f"{type(ex).__name__} {u.limpio(ex)[:140]}", "")))
    if fallas:
        raise Falla("; ".join(f"[{n}] {f.paso}" for n, f in fallas), "; ".join(f"[{n}] {f.se_lee}" for n, f in fallas)[:360],
                    "; ".join(f"[{n}] {f.base}" for n, f in fallas if f.base)[:300])


def pant(p, n=700):
    t = re.sub(r"\s+", " ", " | ".join(u.leidos(p)))
    return re.sub(r"\+?1?[ -]?\(?\d{3}\)?[ -]?\d{3}[ -]?\d{4}", "[celular]", t)[:n]
