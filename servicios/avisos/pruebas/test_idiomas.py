"""Pruebas de los idiomas: código en el envío, base vieja -> wa_tomar, y estado de plantillas por idioma.
Corren con:  python3 -I servicios/avisos/pruebas/test_idiomas.py
Meta y la base son de mentira; no tocan internet."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_avisos as T  # noqa: E402
import test_sincronizar_plantillas as S  # noqa: E402

avisos = T.avisos
PROPIAS = avisos.PLANTILLAS_PROPIAS


class ErrorSql(Exception):
    def __init__(self, sqlstate):
        super().__init__("error de sql")
        self.sqlstate = sqlstate


class ConexionFalsa:
    """Imita a psycopg lo justo para que corra el BasePg de verdad."""

    def __init__(self, pg):
        self.pg, self.closed, self.filas, self.description = pg, False, [], True

    def cursor(self):
        return self

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False

    def execute(self, sql, params):
        self.pg.sql.append((sql, params))
        nueva = "wa_tomar_idioma(" in sql
        if nueva and self.pg.falla:
            raise ErrorSql(self.pg.falla)
        fila = {"id": 1, "destino": T.TEL, "plantilla": "pago_avisado", "datos": {}, "intentos": 0}
        if nueva:
            fila["idioma"] = "fr"
        self.filas = [fila]

    def fetchall(self):
        return self.filas

    def close(self):
        self.closed = True


class BasePgFalsa(avisos.BasePg):
    def __init__(self):
        super().__init__("postgresql://x")
        self.sql, self.falla = [], None

    def _conectar(self):
        return ConexionFalsa(self)


class PruebasTomar(unittest.TestCase):
    def llamadas(self, pg):
        return [s.split("public.")[1].split("(")[0] for s, _ in pg.sql]

    def test_base_nueva_usa_wa_tomar_idioma(self):
        pg = BasePgFalsa()
        self.assertEqual(pg.tomar(20)[0]["idioma"], "fr")
        self.assertEqual(self.llamadas(pg), ["wa_tomar_idioma"])
        self.assertIn("idioma from", pg.sql[0][0])
        self.assertEqual(pg.sql[0][1], (20,))

    def test_base_vieja_usa_wa_tomar_en_espanol_y_vuelve_a_probar(self):
        pg = BasePgFalsa()
        pg.falla = "42883"
        with self.assertLogs(avisos.log, "WARNING") as reg:
            self.assertEqual(pg.tomar(20)[0]["idioma"], "es")
            self.assertEqual(pg.tomar(20)[0]["idioma"], "es")
        self.assertEqual(len(reg.records), 1)          # se anota una vez, no cada 20 s
        self.assertEqual(self.llamadas(pg), ["wa_tomar_idioma", "wa_tomar"] * 2)
        pg.falla = None                                # sube la base: sin reiniciar
        self.assertEqual(pg.tomar(20)[0]["idioma"], "fr")

    def test_otro_error_no_cae_a_la_vieja(self):
        for estado in ("42501", "P0001", "08006"):
            pg = BasePgFalsa()
            pg.falla = estado
            with self.assertRaises(avisos.ErrorBase) as cm:
                pg.tomar(20)
            self.assertEqual(cm.exception.sqlstate, estado)
            self.assertNotIn("wa_tomar", self.llamadas(pg))


class PruebasEnvio(T.Base):
    def test_el_codigo_de_idioma_sale_de_la_fila(self):
        casos = [("es", "es"), ("en", "en"), ("fr", "fr"), ("en_US", "es"), ("de", "es"), ("", "es"), (None, "es"), (["en"], "es")]
        self.base.cola = [dict(T.fila(i), idioma=c) for i, (c, _) in enumerate(casos, 1)] + [T.fila(99)]
        self.srv.ciclo()
        self.assertEqual([p["cuerpo"]["template"]["language"] for p in self.meta.peticiones],
                         [{"code": c} for _, c in casos] + [{"code": "es"}])


class PruebasEstadoWebhook(T.Base):
    def test_cada_idioma_a_su_funcion(self):
        for idioma in ("es", "en", "fr"):
            self.assertEqual(self.post(T.payload_plantilla("pago_avisado", "APPROVED", idioma))[0], 200)
        self.assertEqual(self.base.de("plantilla"), [("plantilla", "pago_avisado", "approved")])
        self.assertEqual(self.base.de("plantilla_idioma"), [("plantilla_idioma", "pago_avisado", "en", "approved"),
                                                             ("plantilla_idioma", "pago_avisado", "fr", "approved")])

    def test_otros_codigos_se_ignoran(self):
        for idioma in ("en_US", "fr_FR", "es_ES", "EN", "pt", "", 5, ["en"]):
            self.assertEqual(self.post(T.payload_plantilla("pago_avisado", "APPROVED", idioma))[0], 200, idioma)
        self.assertEqual(self.base.de("plantilla") + self.base.de("plantilla_idioma"), [])

    def test_sin_la_funcion_nueva_pide_reintento_y_anota_el_resto(self):
        def falta(*a):
            raise avisos.ErrorBase("UndefinedFunction sqlstate=42883", sqlstate="42883")
        self.base.plantilla_idioma = falta
        d = T.payload_plantilla("pago_avisado", "APPROVED", "en")
        d["entry"][0]["changes"] += T.payload_plantilla("pago_avisado", "APPROVED")["entry"][0]["changes"]
        self.assertEqual(self.post(d)[0], 503)         # como toda función aún sin subir: Meta reintenta
        self.assertEqual(self.base.de("plantilla"), [("plantilla", "pago_avisado", "approved")])


class PruebasEstadoConsulta(S.Base):
    def quince(self):
        self.meta.cuerpo = {"data": [S.elemento(n, "APPROVED", i) for i in ("en", "fr", "es") for n in PROPIAS]}

    def test_quince_plantillas_en_una_consulta(self):
        self.quince()
        self.srv.sincronizar_plantillas()
        self.assertEqual(len(self.meta.peticiones), 1)
        self.assertIn("limit=100", self.meta.peticiones[0]["ruta"])
        self.assertEqual(self.base.de("plantilla"), [("plantilla", n, "approved") for n in PROPIAS])
        self.assertEqual(self.base.de("plantilla_idioma"),
                         [("plantilla_idioma", n, i, "approved") for i in ("en", "fr") for n in PROPIAS])

    def test_sin_la_funcion_nueva_el_espanol_se_anota_igual(self):
        def falta(*a):
            raise avisos.ErrorBase("UndefinedFunction sqlstate=42883", sqlstate="42883")
        self.base.plantilla_idioma = falta
        self.quince()                                  # en y fr llegan antes que es
        self.srv.sincronizar_plantillas()
        self.assertEqual(self.base.de("plantilla"), [("plantilla", n, "approved") for n in PROPIAS])
        self.assertIn("sqlstate=42883", self.salida())


if __name__ == "__main__":
    unittest.main()
