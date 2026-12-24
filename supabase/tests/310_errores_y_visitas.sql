-- Errores de la app y visitas: permisos, recortes, identificadores, repetidos, tope, lecturas del panel e idempotencia.
-- Todo inventado. Personas del seed: 1 (dueña, se le da el acceso aquí) · 2 · 6 (cuenta normal).
begin;
create extension if not exists pgtap with schema extensions;
select plan(46);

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

insert into public.admin_accesos (persona_id, rol, puesto_por) values (pg_temp.p(1), 'dueno', pg_temp.p(1))
on conflict (persona_id) do update set rol = 'dueno';
delete from public.errores_app;
delete from public.visitas_dia;

-- ===== 1. Permisos =====
select is(has_function_privilege('anon', 'public.anotar_error_app(text,text,text,text,text)', 'execute')
      and has_function_privilege('authenticated', 'public.anotar_error_app(text,text,text,text,text)', 'execute'), true,
  'anon y authenticated anotan errores');
select is(has_function_privilege('anon', 'public.admin_errores_app(integer)', 'execute')
       or has_function_privilege('anon', 'public.admin_visitas(integer)', 'execute'), false, 'anon no lee el panel');
select is(has_function_privilege('anon', 'public.anotar_visitas(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'public.anotar_visitas(jsonb)', 'execute'), false, 'anon y authenticated no anotan visitas');
select is(has_function_privilege('service_role', 'public.anotar_visitas(jsonb)', 'execute'), true, 'service_role anota visitas');
select is((select count(*)::int from unnest(array['public.errores_app', 'public.errores_app_personas', 'public.visitas_dia']) t,
             unnest(array['anon', 'authenticated']) r, unnest(array['select', 'insert', 'update', 'delete']) pr
            where has_table_privilege(r, t, pr)), 0, 'Sin permisos directos sobre las tablas');
select is((select count(*)::int from pg_policies where schemaname = 'public'
             and tablename in ('errores_app', 'errores_app_personas', 'visitas_dia')), 0, 'Sin políticas');

-- ===== 2. anotar_error_app =====
select pg_temp.como(null);
select is(pg_temp.err($$ select public.anotar_error_app('9.9.9', 'web', '/u/K7M2QX9P?x=1', 'Fallo inventado', E'linea uno\nlinea dos') $$), 'ok', 'anon anota');
select throws_ok($$ select * from public.errores_app $$, '42501', null, 'anon no lee la tabla');
select throws_ok($$ select public.admin_errores_app() $$, '42501', null, 'anon no lee por la función');
select is(pg_temp.err($$ select public.anotar_error_app(null, null, null, null, null) $$), 'ok', 'Con nulos no falla');
select is(pg_temp.err($$ select public.anotar_error_app(repeat('v', 1048576), repeat('z', 1048576), repeat('r', 1048576), repeat('m', 1048576), repeat('p', 1048576)) $$),
  'ok', 'Con textos de 1 MB no falla');
reset role;
select is((select ruta from public.errores_app where mensaje = 'Fallo inventado'), '/u/:id', 'Ruta sin código ni consulta');
select is((select array[length(version), length(mensaje), length(pila), length(ruta)] from public.errores_app where mensaje like 'mmm%'),
  array[40, 300, 2000, 120], 'Todo se recorta');
select is((select plataforma from public.errores_app where mensaje like 'mmm%'), 'web', 'Plataforma rara: web');

select pg_temp.como(null);
select public.anotar_error_app('9.9.9', 'android', '/recordatorios/b0000000-0000-4000-8000-000000000001/p/ABC123XY',
  'En https://app.misan.do/#/u/K7M2QX9P de nadie@ejemplo.org 809-555-0000', 'at main.dart.js:12345:67 package:misan/p/pagos.dart');
reset role;
select is((select ruta from public.errores_app where plataforma = 'android'), '/recordatorios/:id/p/:id', 'uuid y /p/ quitados');
select is((select mensaje from public.errores_app where plataforma = 'android'),
  'En https://app.misan.do/#/u/:id de :correo :num', 'El mensaje no guarda código, correo ni teléfono');
select is((select pila from public.errores_app where plataforma = 'android'),
  'at main.dart.js:12345:67 package:misan/p/pagos.dart', 'La pila normal queda igual');

-- repetidos y cuentas
select pg_temp.como(pg_temp.p(2));
select public.anotar_error_app('9.9.9', 'web', '/pagos', 'Fallo inventado', E'linea uno\notra segunda');
select public.anotar_error_app('9.9.9', 'web', '/pagos', 'Fallo inventado', 'linea uno');
select pg_temp.como(pg_temp.p(6));
select public.anotar_error_app('9.9.9', 'web', '/pagos', 'Fallo inventado', 'linea uno');
reset role;
select is((select array_agg(veces) from public.errores_app where mensaje = 'Fallo inventado'), array[4], 'Se juntan en una fila con veces = 4');
select is((select count(*)::int from public.errores_app_personas p join public.errores_app e on e.id = p.error_id
            where e.mensaje = 'Fallo inventado'), 2, 'Dos cuentas distintas');

-- ===== 3. admin_errores_app =====
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.err($$ select public.admin_errores_app() $$), 'sin_acceso', 'Cuenta normal: sin_acceso (errores)');
select is(pg_temp.err($$ select public.admin_visitas() $$), 'sin_acceso', 'Cuenta normal: sin_acceso (visitas)');
select pg_temp.como(pg_temp.p(1), 'aal1');
select is(pg_temp.err($$ select public.admin_errores_app() $$), 'falta_segundo_paso', 'Sin segundo paso (errores)');
select is(pg_temp.err($$ select public.admin_visitas() $$), 'falta_segundo_paso', 'Sin segundo paso (visitas)');

reset role;
-- el mismo fallo ayer (se junta por huella) y uno viejo (fuera de 7 días)
insert into public.errores_app (dia, huella, version, plataforma, ruta, mensaje, pila, veces, primera, ultima)
select public.hoy_rd() - 1, huella, version, plataforma, ruta, mensaje, pila, 3, now() - interval '1 day', now() - interval '1 day'
  from public.errores_app where mensaje = 'Fallo inventado';
insert into public.errores_app (dia, huella, version, plataforma, ruta, mensaje, pila, primera, ultima)
values (public.hoy_rd() - 20, 'vieja', '1', 'web', '/', 'Viejo', '', now() - interval '20 days', now() - interval '20 days');
update public.errores_app set ultima = now() + interval '1 minute' where mensaje = 'Fallo inventado' and dia = public.hoy_rd();

select pg_temp.como(pg_temp.p(1));
select is(pg_temp.llaves(public.admin_errores_app()), 'filas,total', 'Forma: filas y total');
select is(pg_temp.llaves(public.admin_errores_app() -> 'filas' -> 0),
  'mensaje,personas,pila,plataforma,primera,ruta,ultima,veces,version', 'Forma de cada fila, sin decir quiénes');
select is(public.admin_errores_app() -> 'filas' -> 0 ->> 'mensaje', 'Fallo inventado', 'El más reciente primero');
select is(array[public.admin_errores_app() -> 'filas' -> 0 ->> 'veces', public.admin_errores_app() -> 'filas' -> 0 ->> 'personas'],
  array['7', '2'], 'Suma veces de dos días y cuenta cuentas distintas');
select is(array[(public.admin_errores_app() ->> 'total')::int, (public.admin_errores_app(30) ->> 'total')::int], array[4, 5], 'El periodo filtra');

-- ===== 4. Tope y limpieza =====
reset role;
delete from public.errores_app;
select pg_temp.como(null);
select count(public.anotar_error_app('1', 'web', '/', 'error ' || g, '')) from generate_series(1, 200) g;
select is(pg_temp.err($$ select public.anotar_error_app('1', 'web', '/', 'error 201', '') $$), 'ok', 'El 201 no falla');
select public.anotar_error_app('1', 'web', '/', 'error 7', '');
reset role;
select is((select count(*)::int from public.errores_app), 200, 'El error 201 del día se ignora');
select is((select veces from public.errores_app where mensaje = 'error 7'), 2, 'Pasado el tope, los repetidos se siguen contando');
update public.errores_app set dia = public.hoy_rd() - 91 where mensaje = 'error 1';
update public.errores_app set dia = public.hoy_rd() - 90 where mensaje = 'error 2';
select is(public.limpiar_errores_app(), 1, 'Se borra solo lo de más de 90 días');
select is(has_function_privilege('anon', 'public.limpiar_errores_app()', 'execute'), false, 'anon no limpia');

-- ===== 5. anotar_visitas =====
create temp table t_filas as select jsonb_build_array(
  jsonb_build_object('dia', public.hoy_rd(), 'sitio', 'portada', 'ruta', '/', 'idioma', 'es', 'origen', 'Ejemplo.org', 'visitas', 10, 'personas', 4),
  jsonb_build_object('dia', public.hoy_rd(), 'sitio', 'app', 'ruta', '/u/K7M2QX9P', 'idioma', 'es', 'origen', '', 'visitas', 3, 'personas', 2),
  jsonb_build_object('dia', public.hoy_rd(), 'sitio', 'app', 'ruta', '/u/ZZZZ9999?a=1', 'idioma', 'es', 'origen', null, 'visitas', 2, 'personas', 1),
  jsonb_build_object('dia', public.hoy_rd() - 1, 'sitio', 'portada', 'ruta', '/en', 'idioma', 'en', 'origen', 'ejemplo.org', 'visitas', 5, 'personas', 5),
  -- malas
  jsonb_build_object('dia', '2026-02-30', 'sitio', 'app', 'ruta', '/', 'idioma', 'es', 'origen', '', 'visitas', 1, 'personas', 1),
  jsonb_build_object('dia', public.hoy_rd(), 'sitio', 'otro', 'ruta', '/', 'idioma', 'es', 'origen', '', 'visitas', 1, 'personas', 1),
  jsonb_build_object('dia', public.hoy_rd(), 'sitio', 'app', 'ruta', '/', 'idioma', 'de', 'origen', '', 'visitas', 1, 'personas', 1),
  jsonb_build_object('dia', public.hoy_rd(), 'sitio', 'app', 'ruta', '/', 'idioma', 'es', 'origen', '', 'visitas', -1, 'personas', 0),
  jsonb_build_object('dia', public.hoy_rd(), 'sitio', 'app', 'ruta', '/', 'idioma', 'es', 'origen', '', 'visitas', 'muchas', 'personas', 1),
  jsonb_build_object('dia', public.hoy_rd(), 'sitio', 'app', 'ruta', '/', 'idioma', 'es', 'origen', '', 'visitas', 1, 'personas', 2),
  '7'::jsonb, 'null'::jsonb) as f;
grant select on t_filas to service_role;

set local role service_role;
select is(public.anotar_visitas((select f from t_filas)), 3, 'Guarda 3 claves y descarta las malas');
select is(public.anotar_visitas((select f from t_filas)), 3, 'Reenviar no falla');
select is(public.anotar_visitas(null) + public.anotar_visitas('{}'::jsonb) + public.anotar_visitas('[]'::jsonb), 0, 'Nada: 0');
reset role;
select is((select array[count(*), sum(visitas), sum(personas)]::int[] from public.visitas_dia), array[3, 20, 12], 'Reenviar no duplica');
select is((select visitas from public.visitas_dia where sitio = 'app' and ruta = '/u/:id'), 5, 'Los dos códigos quedan en una ruta y se suman');
select public.anotar_visitas(jsonb_build_array(jsonb_build_object('dia', public.hoy_rd(), 'sitio', 'portada', 'ruta', '/', 'idioma', 'es',
  'origen', 'ejemplo.org', 'visitas', 12, 'personas', 5)));
select is((select visitas from public.visitas_dia where ruta = '/' and sitio = 'portada'), 12, 'La misma clave se reemplaza');

-- ===== 6. admin_visitas =====
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.llaves(public.admin_visitas()), 'desde,hasta,origenes,por_dia,rutas', 'Forma');
select is(pg_temp.llaves(public.admin_visitas() -> 'por_dia' -> 0), 'dia,personas,sitio,visitas', 'Forma por día');
select is(pg_temp.llaves(public.admin_visitas() -> 'rutas' -> 0), 'personas,ruta,sitio,visitas', 'Forma de rutas');
select is(pg_temp.llaves(public.admin_visitas() -> 'origenes' -> 0), 'origen,personas,visitas', 'Forma de orígenes');
select is(array[public.admin_visitas() -> 'rutas' -> 0 ->> 'ruta', public.admin_visitas() -> 'origenes' -> 0 ->> 'origen',
                public.admin_visitas() -> 'origenes' -> 0 ->> 'visitas'], array['/', 'ejemplo.org', '17'], 'Ordenado por visitas');
select is(array[jsonb_array_length(public.admin_visitas() -> 'por_dia'), jsonb_array_length(public.admin_visitas(1) -> 'por_dia')],
  array[3, 2], 'El periodo filtra');
reset role;
insert into public.visitas_dia (dia, sitio, ruta, idioma, origen, visitas, personas)
select public.hoy_rd(), 'app', '/r' || g, 'es', 'o' || g, 1, 1 from generate_series(1, 30) g;
select pg_temp.como(pg_temp.p(1));
select is(array[jsonb_array_length(public.admin_visitas() -> 'rutas'), jsonb_array_length(public.admin_visitas() -> 'origenes')],
  array[20, 20], 'Máximo 20 rutas y 20 orígenes');

reset role;
select * from finish();
rollback;
