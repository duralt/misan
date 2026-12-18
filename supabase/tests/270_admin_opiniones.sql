-- admin_opiniones: permisos, forma exacta, orden, paginación, filtro de cuentas de prueba, totales y últimos 7 días.
-- Todo inventado. Personas del seed: 1 Yokasta (dueña, se le da el acceso aquí) · 2 Darío · 6 Marisol (cuenta normal).
begin;
create extension if not exists pgtap with schema extensions;
select plan(48);

create function pg_temp.como(p uuid, aal text default 'aal2') returns void language plpgsql as $f$
begin
  if p is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
  else
    perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', aal)::text, true);
    perform set_config('role', 'authenticated', true);
  end if;
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.err(p text) returns text language plpgsql as $f$
begin execute p; return 'ok'; exception when others then return sqlerrm; end $f$;
create function pg_temp.llaves(j jsonb) returns text language sql as $$
  select string_agg(k, ',' order by k) from jsonb_object_keys(j) k $$;
create function pg_temp.ids(j jsonb) returns text language sql as $$
  select coalesce(string_agg(right(r->>'id', 2), ',' order by ord), '') from jsonb_array_elements(j->'filas') with ordinality t(r, ord) $$;

-- Personas: 7 y 8 normales; 9 de prueba (correo @misan.test).
insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
                        created_at, updated_at, confirmation_token, recovery_token, email_change_token_new, email_change)
select '00000000-0000-0000-0000-000000000000', pg_temp.p(n), 'authenticated', 'authenticated', c, extensions.crypt('misan1234', extensions.gen_salt('bf')),
       now(), '{"provider":"email","providers":["email"]}', ('{"nombre":"' || nom || '","apellido":"' || ape || '"}')::jsonb, now(), now(), '', '', '', ''
  from (values (7, 'lucia@ejemplo.org', 'Lucía', 'Ejemplo'), (8, 'pedro@ejemplo.org', 'Pedro', 'Inventado'), (9, 'prueba@misan.test', 'Cuenta', 'De Prueba')) v(n, c, nom, ape);

insert into public.admin_accesos (persona_id, rol, puesto_por) values (pg_temp.p(1), 'dueno', pg_temp.p(1));
delete from public.opiniones;

-- ===== 1. Permisos de ejecución =====
select is(has_function_privilege('anon', 'public.admin_opiniones(integer,integer,boolean)', 'execute'), false, 'anon no ejecuta');
select is(has_function_privilege('public', 'public.admin_opiniones(integer,integer,boolean)', 'execute'), false, 'public no ejecuta');
select is(has_function_privilege('authenticated', 'public.admin_opiniones(integer,integer,boolean)', 'execute'), true, 'authenticated ejecuta');
select pg_temp.como(null);
select throws_ok($$ select public.admin_opiniones() $$, '42501', null, 'Sin sesión: permiso denegado');

-- ===== 2. No administrador y administrador sin segundo paso =====
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.err($$ select public.admin_opiniones() $$), 'sin_acceso', 'Cuenta normal: sin_acceso');
select pg_temp.como(pg_temp.p(1), 'aal1');
select is(pg_temp.err($$ select public.admin_opiniones() $$), 'falta_segundo_paso', 'Administrador sin segundo paso: falta_segundo_paso');
select is(pg_temp.err($$ select public.admin_opiniones(10, 0, true) $$), 'falta_segundo_paso', 'Con argumentos también: falta_segundo_paso');

-- ===== 3. Sin opiniones =====
select pg_temp.como(pg_temp.p(1));
select is(public.admin_opiniones(),
  '{"total":0,"promedio":null,"por_puntaje":{"1":0,"2":0,"3":0,"4":0,"5":0},"ultimos_7_dias":0,"filas":[]}'::jsonb, 'Sin opiniones: ceros, promedio nulo y filas vacías');
select is(jsonb_typeof(public.admin_opiniones()->'promedio'), 'null', 'El promedio es null de JSON');

-- ===== 4. Datos =====
reset role;
-- Normales: 7 (puntaje 5, hace 1 h), 8 (puntaje 4, hace 2 días), 7 (puntaje 2, hace 10 días, sin comentario ni momento ni versión),
-- 8 (puntaje 4, hace 3 días, mismo instante que otra para probar el desempate por id).
-- De prueba: 9 (puntaje 1, hace 5 minutos) y 9 (puntaje 3, hace 20 días).
insert into public.opiniones (id, persona_id, creado, puntaje, comentario, momento, version) values
  ('f2700000-0000-4000-8000-000000000001', pg_temp.p(7), now() - interval '1 hour', 5, 'Muy buena, gracias', 'tras_pago', '0.39.0'),
  ('f2700000-0000-4000-8000-000000000002', pg_temp.p(8), now() - interval '2 days', 4, 'Falta poco', 'inicio', '0.38.2'),
  ('f2700000-0000-4000-8000-000000000003', pg_temp.p(7), now() - interval '10 days', 2, null, null, null),
  ('f2700000-0000-4000-8000-000000000004', pg_temp.p(9), now() - interval '5 minutes', 1, 'Opinión de prueba', 'inicio', '0.39.0'),
  ('f2700000-0000-4000-8000-000000000005', pg_temp.p(9), now() - interval '20 days', 3, null, null, '0.30.0');
insert into public.opiniones (id, persona_id, creado, puntaje, comentario)
select 'f2700000-0000-4000-8000-000000000006', pg_temp.p(8), creado, 4, 'Empate A' from public.opiniones where id = 'f2700000-0000-4000-8000-000000000002';
insert into public.opiniones (id, persona_id, creado, puntaje, comentario)
select 'f2700000-0000-4000-8000-000000000007', pg_temp.p(8), creado, 3, 'Empate B' from public.opiniones where id = 'f2700000-0000-4000-8000-000000000002';
-- Ahora hay 5 normales (01, 02, 03, 06, 07) y 2 de prueba (04, 05). 06 y 07 comparten instante con 02.

select pg_temp.como(pg_temp.p(1));

-- ===== 5. Forma exacta =====
select is(pg_temp.llaves(public.admin_opiniones()), 'filas,por_puntaje,promedio,total,ultimos_7_dias', 'Llaves de primer nivel');
select is(pg_temp.llaves(public.admin_opiniones()->'por_puntaje'), '1,2,3,4,5', 'por_puntaje trae las cinco llaves');
select is(pg_temp.llaves(public.admin_opiniones()->'filas'->0), 'comentario,creado,de_prueba,id,momento,persona,puntaje,version', 'Llaves de cada fila');
select is(pg_temp.llaves(public.admin_opiniones()->'filas'->0->'persona'), 'id,nombre', 'Llaves de persona');
select is(public.admin_opiniones()->'filas'->0->'persona', jsonb_build_object('id', pg_temp.p(7), 'nombre', 'Lucía Ejemplo'), 'persona: id y nombre con apellido');
select is(public.admin_opiniones()->'filas'->0->>'comentario', 'Muy buena, gracias', 'Comentario de la primera fila');
select is(public.admin_opiniones()->'filas'->0->>'momento' || '|' || (public.admin_opiniones()->'filas'->0->>'version'), 'tras_pago|0.39.0', 'Momento y versión de la primera fila');
select is((public.admin_opiniones()->'filas'->0->>'puntaje')::int, 5, 'Puntaje numérico');
select is(public.admin_opiniones()->'filas'->0->'de_prueba', 'false'::jsonb, 'de_prueba es booleano falso en cuenta normal');
select is((select r from jsonb_array_elements(public.admin_opiniones()->'filas') r where r->>'id' = 'f2700000-0000-4000-8000-000000000003')
  - 'id' - 'creado', '{"puntaje":2,"comentario":null,"momento":null,"version":null,"persona":{"id":"a0000000-0000-4000-8000-000000000007","nombre":"Lucía Ejemplo"},"de_prueba":false}'::jsonb,
  'Comentario, momento y versión vienen null cuando faltan');
select is(jsonb_typeof(public.admin_opiniones()->'total') || jsonb_typeof(public.admin_opiniones()->'ultimos_7_dias') || jsonb_typeof(public.admin_opiniones()->'promedio'),
  'numbernumbernumber', 'total, últimos 7 días y promedio son números');

-- ===== 6. Orden: más nuevas primero, desempate por id =====
select is(pg_temp.ids(public.admin_opiniones()), '01,02,06,07,03', 'Orden: creado desc, id (sin pruebas)');
select is(pg_temp.ids(public.admin_opiniones(50, 0, true)), '04,01,02,06,07,03,05', 'Orden con cuentas de prueba');

-- ===== 7. Paginación =====
select is(pg_temp.ids(public.admin_opiniones(2, 0)), '01,02', 'Límite 2, desde 0');
select is(pg_temp.ids(public.admin_opiniones(2, 2)), '06,07', 'Límite 2, desde 2');
select is(pg_temp.ids(public.admin_opiniones(2, 4)), '03', 'Última página corta');
select is(pg_temp.ids(public.admin_opiniones(2, 50)), '', 'Desde más allá del final: sin filas');
select is((public.admin_opiniones(2, 50)->>'total')::int, 5, 'Y el total sigue completo');
select is(pg_temp.ids(public.admin_opiniones(0)), '01', 'Límite 0 se sube a 1');
select is(pg_temp.ids(public.admin_opiniones(-5)), '01', 'Límite negativo se sube a 1');
select is(pg_temp.ids(public.admin_opiniones(null)), '01,02,06,07,03', 'Límite nulo: por defecto 50');
select is(pg_temp.ids(public.admin_opiniones(2, -3)), '01,02', 'Desde negativo se sube a 0');
select is(pg_temp.ids(public.admin_opiniones(2, null)), '01,02', 'Desde nulo: 0');
reset role;
insert into public.opiniones (persona_id, creado, puntaje) select pg_temp.p(7), now() - interval '100 days' - (g || ' minutes')::interval, 5 from generate_series(1, 210) g;
select pg_temp.como(pg_temp.p(1));
select is(jsonb_array_length(public.admin_opiniones(1000)->'filas'), 200, 'Límite 1000 se baja a 200');
select is(jsonb_array_length(public.admin_opiniones()->'filas'), 50, 'Por defecto trae 50');
select is((public.admin_opiniones(1000)->>'total')::int, 215, 'El total no depende del límite');
reset role;
delete from public.opiniones where creado < now() - interval '90 days';
select pg_temp.como(pg_temp.p(1));

-- ===== 8. Filtro de cuentas de prueba, en filas y en totales =====
select is((public.admin_opiniones()->>'total')::int, 5, 'Sin pruebas: total 5');
select is((public.admin_opiniones(50, 0, true)->>'total')::int, 7, 'Con pruebas: total 7');
select is((public.admin_opiniones(50, 0, false)->>'total')::int, 5, 'p_con_prueba falso explícito: total 5');
select is((public.admin_opiniones(50, 0, null)->>'total')::int, 5, 'p_con_prueba nulo cuenta como falso');
select is((select count(*)::int from jsonb_array_elements(public.admin_opiniones()->'filas') r where (r->>'de_prueba')::boolean), 0, 'Sin pruebas: ninguna fila de prueba');
select is((select count(*)::int from jsonb_array_elements(public.admin_opiniones(50, 0, true)->'filas') r where (r->>'de_prueba')::boolean), 2, 'Con pruebas: dos filas de prueba, marcadas');
select is(public.admin_opiniones()->'por_puntaje', '{"1":0,"2":1,"3":1,"4":2,"5":1}'::jsonb, 'por_puntaje sin pruebas');
select is(public.admin_opiniones(50, 0, true)->'por_puntaje', '{"1":1,"2":1,"3":2,"4":2,"5":1}'::jsonb, 'por_puntaje con pruebas');
select is((public.admin_opiniones()->>'promedio')::numeric, 3.60, 'Promedio sin pruebas: 18/5 = 3.60');
select is((public.admin_opiniones(50, 0, true)->>'promedio')::numeric, 3.14, 'Promedio con pruebas: 22/7 redondeado a 2 decimales');
select is((public.admin_opiniones()->>'ultimos_7_dias')::int, 4, 'Últimos 7 días sin pruebas: 01, 02, 06, 07 (la de hace 10 días no)');
select is((public.admin_opiniones(50, 0, true)->>'ultimos_7_dias')::int, 5, 'Últimos 7 días con pruebas: suma la de hace 5 minutos');
select is((public.admin_opiniones(2, 0)->>'ultimos_7_dias')::int, 4, 'Los totales no dependen de la paginación');

select * from finish();
rollback;
