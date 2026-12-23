"""Mensajes de la base y comparación con los catálogos."""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import comprobar  # noqa: E402
import servidor as s  # noqa: E402


def f(nombre, cuerpo, args=''):
    return f'create or replace function public.{nombre}({args}) returns void language plpgsql as $$ begin {cuerpo} end; $$;\n'


def claves(*sql):
    vivas = s.funciones(sql)
    return [k for _, c in sorted(vivas.items()) for k in s.mensajes(c)[0]]


class Servidor(unittest.TestCase):
    def test_raise_y_valores(self):
        self.assertEqual(claves(f('a', "raise exception 'Solo quedan % de %, al 5 %% d''Ana', x, y;")), ["Solo quedan {0} de {1}, al 5 % d'Ana"])

    def test_using_message(self):
        self.assertEqual(claves(f('a', "raise exception using message = 'No se puede ahora', errcode = 'P0001';")), ['No se puede ahora'])

    def test_format(self):
        self.assertEqual(claves(f('a', "perform x(format('%s te envió %2$s y %L', a, b, c));")), ['{0} te envió {1} y {1}'])
        self.assertEqual(claves(f('a', "execute format('alter table public.%I enable row level security', t);")), [])

    def test_ultima_definicion(self):
        self.assertEqual(claves(f('a', "raise exception 'Texto viejo';"), f('a', "raise exception 'Texto nuevo';")), ['Texto nuevo'])

    def test_otra_firma_es_otra_funcion_y_drop_la_quita(self):
        a, b = f('a', "raise exception 'Con número';", 'p integer'), f('a', "raise exception 'Con letras';", 'p text default null')
        self.assertEqual(sorted(claves(a, b)), ['Con letras', 'Con número'])
        self.assertEqual(claves(a, b, 'drop function public.a(int);'), ['Con letras'])
        self.assertEqual(claves(a, b, 'drop function if exists public.a;'), [])
        self.assertEqual(claves(a, '-- drop function public.a(int);\n'), ['Con número'])

    def test_comentarios(self):
        self.assertEqual(claves(f('a', "-- raise exception 'Esto no';\n raise exception 'Esto sí va';")), ['Esto sí va'])

    def test_dinamico_y_pedazos(self):
        cuerpo = "raise exception '%', case when n = 1 then 'Falta 1 teléfono' else format('Faltan %s teléfonos', n) end; v := 'Invitación ' || n || ' lista';"
        k, avisos = s.mensajes(cuerpo)
        self.assertEqual(sorted(k), ['Falta 1 teléfono', 'Faltan {0} teléfonos', 'Invitación {0} lista'])
        self.assertEqual(sorted(t for t, _ in avisos), ['a pedazos', 'dinámico'])

    def test_codigos_no(self):
        self.assertEqual(claves(f('a', "raise exception 'sin_acceso'; if x ~ '^[0-9]+$' then y := to_char(d, 'DD/MM/YYYY'); end if;")), [])


class Comprobar(unittest.TestCase):
    lista = [{'clave': 'Hola {a}'}, {'clave': 'Chao'}, {'clave': '{a} · {b}', 'neutra': True}]

    def test_todo_bien(self):
        self.assertEqual(comprobar.comparar(self.lista, {'en': {'Hola {a}': 'Hi {a}', 'Chao': 'Bye'}}), ({'en': []}, [], []))

    def test_problemas(self):
        faltan, distintos, sobran = comprobar.comparar(self.lista, {'en': {'Hola {a}': 'Hi {b}', 'Chao': ' ', 'Otra': 'Other'}})
        self.assertEqual(faltan, {'en': ['Chao']})
        self.assertEqual(distintos, [('en', 'Hola {a}', 'Hi {b}')])
        self.assertEqual(sobran, [('en', 'Otra')])

    def test_novedades_largas(self):
        justa, larga = 'a' * 120, 'a' * 121
        self.assertEqual(comprobar.novedades_largas([justa, larga, '  corta   con   espacios  ']), [larga])
        self.assertEqual(comprobar.novedades_largas(['a ' * 60]), [])  # 119 letras al quitar el espacio final


if __name__ == '__main__':
    unittest.main()
