"""Pruebas de plantillas.json: fuente única de las 5 plantillas, frente a la base y a lo que el servicio manda a Meta.
Corren con:  python3 -I servicios/avisos/pruebas/test_plantillas.py"""
import glob
import json
import os
import re
import sys
import unittest

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(AQUI, ".."))
sys.path.insert(0, AQUI)
import avisos  # noqa: E402
import test_avisos as T  # noqa: E402

RAIZ = os.path.abspath(os.path.join(AQUI, "..", "..", ".."))
DEF = json.load(open(os.path.join(AQUI, "..", "plantillas.json"), encoding="utf-8"))["plantillas"]
TEXTOS = {
    "recordatorio_pago": "MiSan: mañana, {{fecha}}, toca pagar tu cuota de {{monto}} en el san {{san}}. Si ya pagaste, avísalo en la app.",
    "te_toca_cobrar": "MiSan: este {{fecha}} te toca cobrar {{monto}} en el san {{san}}. Entra a la app para ver cómo va.",
    "pago_confirmado": "MiSan: {{organiza}} confirmó tu pago de {{monto}} en el san {{san}}. Ya quedó anotado.",
    "pago_avisado": "MiSan: {{nombre}} avisó su pago de {{monto}} en el san {{san}}. Entra a verificarlo.",
    "pago_avisado_org": "MiSan: {{nombre}} avisó su pago de {{monto}} a {{recibe}} en el san {{san}}. Quien cobra lo confirma.",
}


def parametros(cuerpo):
    return re.findall(r"\{\{([a-z_]+)\}\}", cuerpo)


class PruebasDefinicion(unittest.TestCase):
    def test_son_las_cinco_con_los_textos_exactos(self):
        self.assertEqual({p["name"]: p["cuerpo"] for p in DEF}, TEXTOS)
        self.assertEqual(len(DEF), 5)

    def test_cada_una_es_utilidad_en_espanol_con_parametros_con_nombre(self):
        for p in DEF:
            self.assertEqual((p["language"], p["category"], p["parameter_format"]), ("es", "UTILITY", "named"), p["name"])

    def test_los_ejemplos_cubren_exactamente_los_parametros(self):
        for p in DEF:
            self.assertEqual(set(p["ejemplos"]), set(parametros(p["cuerpo"])), p["name"])
            self.assertTrue(all(isinstance(v, str) and v for v in p["ejemplos"].values()))

    def test_la_lista_cerrada_del_servicio_es_la_del_json(self):
        self.assertEqual(set(avisos.PLANTILLAS_PROPIAS), {p["name"] for p in DEF})


class PruebasContraLaBase(unittest.TestCase):
    def claves_de_la_base(self, nombre):
        encontrado = None
        for f in sorted(glob.glob(os.path.join(RAIZ, "supabase", "migrations", "*.sql"))):
            sql = open(f, encoding="utf-8").read()
            for m in re.finditer(r"'%s',\s*jsonb_build_object\(" % nombre, sql):
                i, prof = m.end(), 1
                while prof and i < len(sql):
                    prof += {"(": 1, ")": -1}.get(sql[i], 0)
                    i += 1
                encontrado = set(re.findall(r"'([a-z_]+)'\s*,", sql[m.end():i]))
        return encontrado

    def test_los_parametros_coinciden_con_las_claves_que_la_base_pone_en_datos(self):
        for p in DEF:
            claves = self.claves_de_la_base(p["name"])
            if claves is None:
                # pago_avisado_org la agrega la base en paralelo: mientras no esté, se comprueba con lo acordado
                self.assertEqual(p["name"], "pago_avisado_org")
                claves = {"nombre", "monto", "recibe", "san"}
            self.assertEqual(set(parametros(p["cuerpo"])), claves, p["name"])


class PruebasEnvio(T.Base):
    def test_el_envio_manda_a_meta_los_parametros_de_la_definicion(self):
        for i, p in enumerate(DEF, 1):
            self.base.cola = [T.fila(i, plantilla=p["name"], datos=dict(p["ejemplos"]))]
            self.srv.ciclo()
            env = self.meta.peticiones[-1]["cuerpo"]["template"]
            self.assertEqual(env["name"], p["name"])
            nombres = [x["parameter_name"] for x in env["components"][0]["parameters"]]
            self.assertEqual(sorted(nombres), sorted(parametros(p["cuerpo"])), p["name"])
            textos = {x["parameter_name"]: x["text"] for x in env["components"][0]["parameters"]}
            self.assertEqual(textos, p["ejemplos"])
        self.assertEqual(len(self.meta.peticiones), 5)

    def test_el_webhook_acepta_las_cinco_y_descarta_otras(self):
        for p in DEF:
            self.post(T.payload_plantilla(p["name"], "APPROVED"))
        self.post(T.payload_plantilla("plantilla_ajena", "APPROVED"))
        self.assertEqual([c[1] for c in self.base.de("plantilla")], [p["name"] for p in DEF])


if __name__ == "__main__":
    unittest.main()
