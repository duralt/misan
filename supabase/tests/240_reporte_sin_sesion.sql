-- Reporte de fallo de quien todavía no ha entrado (reportar_fallo_sin_sesion) y detalle/origen en admin_reportes.
-- Todo inventado. Personas del seed: 1 Yokasta (dueña del back office, se le da el acceso aquí).
begin;
create extension if not exists pgtap with schema extensions;
select plan(32);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  if p is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
  else
    perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);
  end if;
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.sin_persona() returns int language sql as $$ select count(*)::int from public.reportes where persona_id is null $$;

insert into public.admin_accesos (persona_id, rol, puesto_por) values (pg_temp.p(1), 'dueno', pg_temp.p(1));
select public.hacer_admin(pg_temp.p(6));
delete from public.reportes;

-- ===== 1. Sin sesión (anon) =====
select pg_temp.como(null);
select lives_ok($$ select public.reportar_fallo_sin_sesion('pantalla: /entrar · error de ejemplo', '/entrar', '0.36.1') $$, 'anon reporta un fallo sin sesión');
reset role;
select is(pg_temp.sin_persona(), 1, 'Queda una fila sin persona');
select is((select concat_ws('|', origen, texto, estado, detalle, pantalla, version, de_prueba::text) from public.reportes where persona_id is null),
  'error|(antes de entrar)|abierto|pantalla: /entrar · error de ejemplo|/entrar|0.36.1|false', 'La fila trae origen, texto, estado, detalle, pantalla y versión');

-- ===== 2. Con sesión (authenticated) también sirve =====
select pg_temp.como(pg_temp.p(2));
select lives_ok($$ select public.reportar_fallo_sin_sesion('otro error de ejemplo') $$, 'authenticated también puede llamarla');
reset role;
select is((select concat_ws('|', pantalla is null, version is null) from public.reportes where detalle = 'otro error de ejemplo'), 't|t', 'Pantalla y versión son opcionales');

-- ===== 3. Validaciones =====
select pg_temp.como(null);
select throws_ok($$ select public.reportar_fallo_sin_sesion(null) $$, 'P0001', 'Falta el detalle del error', 'Detalle nulo');
select throws_ok($$ select public.reportar_fallo_sin_sesion('') $$, 'P0001', 'Falta el detalle del error', 'Detalle vacío');
select throws_ok($$ select public.reportar_fallo_sin_sesion('   ') $$, 'P0001', 'Falta el detalle del error', 'Detalle de solo espacios');
select throws_ok($$ select public.reportar_fallo_sin_sesion(repeat('x', 2001)) $$, 'P0001', 'El detalle es muy largo (máximo 2000 letras)', 'Detalle de 2001 letras');
select throws_ok($$ select public.reportar_fallo_sin_sesion('x', repeat('p', 81)) $$, 'P0001', 'El nombre de la pantalla es muy largo', 'Pantalla de 81 letras');
select throws_ok($$ select public.reportar_fallo_sin_sesion('x', null, repeat('v', 21)) $$, 'P0001', 'La versión es muy larga', 'Versión de 21 letras');
select lives_ok($$ select public.reportar_fallo_sin_sesion(repeat('x', 2000), repeat('p', 80), repeat('v', 20)) $$, 'Justo en los máximos sí entra');
reset role;
select is(pg_temp.sin_persona(), 3, 'Las que fallaron no dejaron fila (1 + 1 + 1 de los máximos)');

-- ===== 4. Tope por minuto: 10 y la siguiente no se guarda ni avisa =====
delete from public.reportes;
select pg_temp.como(null);
select lives_ok($$ select public.reportar_fallo_sin_sesion('fallo ' || g) from generate_series(1, 10) g $$, 'Diez en un minuto entran');
select lives_ok($$ select public.reportar_fallo_sin_sesion('fallo once') $$, 'La once no lanza error');
reset role;
select is(pg_temp.sin_persona(), 10, 'Pero no se guarda: siguen 10');

-- ===== 5. Tope diario: 300 en el último día =====
delete from public.reportes;
insert into public.reportes (persona_id, texto, detalle, origen, creado)
select null, '(antes de entrar)', 'fallo ' || g, 'error', now() - ((g * 4 + 2) * interval '1 minute') from generate_series(0, 299) g;
insert into public.reportes (persona_id, texto, detalle, origen, creado)
values (null, '(antes de entrar)', 'de hace dos días', 'error', now() - interval '2 days');
select is(pg_temp.sin_persona(), 301, 'Preparadas 300 del último día y una de hace dos días');
select pg_temp.como(null);
select lives_ok($$ select public.reportar_fallo_sin_sesion('fallo de más') $$, 'La siguiente no lanza error');
reset role;
select is((select count(*)::int from public.reportes where detalle = 'fallo de más'), 0, 'Pero no se guarda con 300 en el día');
delete from public.reportes where detalle = 'fallo 299';
select pg_temp.como(null);
select lives_ok($$ select public.reportar_fallo_sin_sesion('cabe uno') $$, 'Con 299 en el día vuelve a caber una');
reset role;
select is((select count(*)::int from public.reportes where detalle = 'cabe uno'), 1, 'Y se guarda');

-- ===== 6. anon sigue sin leer ni usar lo de siempre =====
select pg_temp.como(null);
select throws_ok($$ select count(*) from public.reportes $$, '42501', null, 'anon no lee public.reportes');
select throws_ok($$ select public.reportar_problema('hola') $$, '42501', null, 'anon no ejecuta reportar_problema');
select throws_ok($$ select public.admin_reportes() $$, '42501', null, 'anon no ejecuta admin_reportes');
reset role;
select is(has_function_privilege('public', 'public.reportar_fallo_sin_sesion(text,text,text)', 'execute'), false, 'public no tiene execute sobre la nueva función');

-- ===== 7. admin_reportes devuelve detalle y origen =====
delete from public.reportes;
select pg_temp.como(null);
select public.reportar_fallo_sin_sesion('pantalla: /entrar · fallo del código', '/entrar', '0.36.1');
reset role;
insert into public.reportes (id, persona_id, texto, pantalla, version, estado)
values ('e2400000-0000-4000-8000-000000000001', pg_temp.p(3), 'Reporte de una persona', 'inicio', '0.36.1', 'abierto');
select pg_temp.como(pg_temp.p(1));
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(public.admin_reportes()->'filas'->0) k),
  'creado,de_prueba,detalle,estado,id,nota_interna,origen,pantalla,persona,texto,version', 'admin_reportes: llaves de cada fila');
select is((select r->>'origen' || '|' || (r->>'detalle') from jsonb_array_elements(public.admin_reportes()->'filas') r where r->>'texto' = '(antes de entrar)'),
  'error|pantalla: /entrar · fallo del código', 'La fila sin sesión trae origen y detalle');
select is((select r->'persona' from jsonb_array_elements(public.admin_reportes()->'filas') r where r->>'texto' = '(antes de entrar)'),
  '{"id":null,"nombre":null}'::jsonb, 'Y su persona viene con id y nombre nulos');
select is((select (r->>'origen') || '|' || coalesce(r->>'detalle', 'nulo') from jsonb_array_elements(public.admin_reportes()->'filas') r where r->>'texto' = 'Reporte de una persona'),
  'persona|nulo', 'La de una persona: origen persona y sin detalle');
select is((public.admin_reportes()->>'total')::int, 2, 'admin_reportes: el total cuenta las dos');
select pg_temp.como(pg_temp.p(6));
select is((select count(*)::int from public.reportes_para_revisar()), 2, 'reportes_para_revisar también las muestra');
select is((select errores_app from public.resumen_admin()), 1, 'resumen_admin cuenta el fallo sin sesión como error de la app');

select * from finish();
rollback;
