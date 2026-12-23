-- 0.45.0 · El idioma de cada persona. Personas del seed: 1 Yokasta · 2 Darío. Todo inventado.
begin;
create extension if not exists pgtap with schema extensions;
select plan(29);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  if p is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
  else
    perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
    perform set_config('role', 'authenticated', true);
  end if;
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.idioma(n int) returns text language sql security definer as $$ select idioma from public.personas where id = pg_temp.p(n) $$;

-- La columna
select col_type_is('public', 'personas', 'idioma', 'text', 'idioma es texto');
select col_not_null('public', 'personas', 'idioma', 'idioma no admite nulo');
select is((select count(*)::int from public.personas where idioma <> 'es'), 0, 'Todos empiezan en español');

-- Por defecto, guardar y leer
select pg_temp.como(pg_temp.p(1));
select is(public.mi_idioma(), 'es', 'Por defecto: es');
select lives_ok($$ select public.poner_idioma('en') $$, 'Se guarda inglés');
select is(public.mi_idioma(), 'en', 'mi_idioma devuelve en');
select lives_ok($$ select public.poner_idioma('fr') $$, 'Se guarda francés');
select is(public.mi_idioma(), 'fr', 'mi_idioma devuelve fr');

-- Lo que no vale
select throws_ok($$ select public.poner_idioma('pt') $$, 'P0001', 'Ese idioma no está disponible.', 'Otro idioma no');
select throws_ok($$ select public.poner_idioma('EN') $$, 'P0001', 'Ese idioma no está disponible.', 'En mayúsculas no');
select throws_ok($$ select public.poner_idioma('') $$, 'P0001', 'Ese idioma no está disponible.', 'Vacío no');
select throws_ok($$ select public.poner_idioma(null) $$, 'P0001', 'Ese idioma no está disponible.', 'Nulo no');
select is(public.mi_idioma(), 'fr', 'Un valor rechazado no cambia nada');
select throws_ok($$ update public.personas set idioma = 'en' where id = 'a0000000-0000-4000-8000-000000000001' $$, '42501', null,
  'La columna no se escribe directo desde la app');
select lives_ok($$ select public.poner_idioma('es') $$, 'Se puede volver al español');
select is(public.mi_idioma(), 'es', 'mi_idioma devuelve es');

-- Cada quien el suyo
select public.poner_idioma('en');
select pg_temp.como(pg_temp.p(2));
select is(public.mi_idioma(), 'es', 'Otra persona sigue en español');
select public.poner_idioma('fr');
select is(pg_temp.idioma(1), 'en', 'No cambia el idioma de otra persona');
select is(pg_temp.idioma(2), 'fr', 'Solo cambia el suyo');

-- Cuenta sin fila en personas
select pg_temp.como('a0000000-0000-4000-8000-0000000000ff');
select lives_ok($$ select public.poner_idioma('en') $$, 'Sin fila no falla');
select is(public.mi_idioma(), 'es', 'Sin fila: es');
reset role;
select is((select count(*)::int from public.personas where id = 'a0000000-0000-4000-8000-0000000000ff'), 0, 'y no crea la fila');

-- Sin sesión
select pg_temp.como(null);
select throws_ok($$ select public.mi_idioma() $$, '42501', null, 'Sin sesión no se lee');
select throws_ok($$ select public.poner_idioma('en') $$, '42501', null, 'Sin sesión no se guarda');
reset role;
select set_config('request.jwt.claims', '', true);
select throws_ok($$ select public.mi_idioma() $$, 'P0001', 'Entra a tu cuenta primero', 'Sin persona: el mensaje de siempre');

-- El check, aun escribiendo directo
select throws_ok($$ update public.personas set idioma = 'pt' where id = 'a0000000-0000-4000-8000-000000000001' $$, '23514', null,
  'El check rechaza otro idioma');

-- Permisos
select is((select count(*)::int from pg_proc where pronamespace = 'public'::regnamespace and proname in ('mi_idioma', 'poner_idioma')
            and prosecdef and 'search_path=""' = any (proconfig)), 2, 'security definer con search_path vacío');
select is(has_function_privilege('authenticated', 'public.mi_idioma()', 'execute')
      and has_function_privilege('authenticated', 'public.poner_idioma(text)', 'execute'), true, 'authenticated ejecuta');
select is(has_function_privilege('anon', 'public.mi_idioma()', 'execute')
      or has_function_privilege('anon', 'public.poner_idioma(text)', 'execute'), false, 'anon no ejecuta');

select * from finish();
rollback;
