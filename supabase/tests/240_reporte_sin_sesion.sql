-- Reporte de fallo de quien todavía no ha entrado (reportar_fallo_sin_sesion) y detalle/origen en admin_reportes.
-- Todo inventado. Personas del seed: 1 Yokasta (dueña del back office, se le da el acceso aquí).
begin;
create extension if not exists pgtap with schema extensions;
select plan(80);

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

create function pg_temp.desde(ip text) returns void language sql as $$ select set_config('request.headers', json_build_object('x-misan-ip', ip)::text, true) $$;
create function pg_temp.limpio() returns void language sql as $$ delete from public.reportes; delete from public.reportes_ritmo $$;
select pg_temp.limpio();

-- ===== 1. Sin sesión (anon) =====
select pg_temp.desde('203.0.113.7');
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('pantalla: /entrar · error de ejemplo', '/entrar', '0.36.1'), 'recibido', 'anon reporta un fallo sin sesión y recibe recibido');
reset role;
select is(pg_temp.sin_persona(), 1, 'Queda una fila sin persona');
select is((select concat_ws('|', origen, texto, estado, detalle, pantalla, version, de_prueba::text) from public.reportes where persona_id is null),
  'error|(antes de entrar)|abierto|pantalla: /entrar · error de ejemplo|/entrar|0.36.1|false', 'La fila trae origen, texto, estado, detalle, pantalla y versión');

-- ===== 2. Con sesión (authenticated) también sirve =====
select pg_temp.desde('203.0.113.20');
select pg_temp.como(pg_temp.p(2));
select is(public.reportar_fallo_sin_sesion('otro error de ejemplo'), 'recibido', 'authenticated también puede llamarla');
reset role;
select is((select concat_ws('|', pantalla is null, version is null) from public.reportes where detalle = 'otro error de ejemplo'), 't|t', 'Pantalla y versión son opcionales');

-- ===== 3. Validaciones (se quedan igual y no dejan rastro) =====
select pg_temp.desde('203.0.113.21');
select pg_temp.como(null);
select throws_ok($$ select public.reportar_fallo_sin_sesion(null) $$, 'P0001', 'Falta el detalle del error', 'Detalle nulo');
select throws_ok($$ select public.reportar_fallo_sin_sesion('') $$, 'P0001', 'Falta el detalle del error', 'Detalle vacío');
select throws_ok($$ select public.reportar_fallo_sin_sesion('   ') $$, 'P0001', 'Falta el detalle del error', 'Detalle de solo espacios');
select throws_ok($$ select public.reportar_fallo_sin_sesion(repeat('x', 2001)) $$, 'P0001', 'El detalle es muy largo (máximo 2000 letras)', 'Detalle de 2001 letras');
select throws_ok($$ select public.reportar_fallo_sin_sesion('x', repeat('p', 81)) $$, 'P0001', 'El nombre de la pantalla es muy largo', 'Pantalla de 81 letras');
select throws_ok($$ select public.reportar_fallo_sin_sesion('x', null, repeat('v', 21)) $$, 'P0001', 'La versión es muy larga', 'Versión de 21 letras');
select is(public.reportar_fallo_sin_sesion(repeat('x', 2000), repeat('p', 80), repeat('v', 20)), 'recibido', 'Justo en los máximos sí entra');
reset role;
select is(pg_temp.sin_persona(), 3, 'Las que fallaron no dejaron fila (1 + 1 + 1 de los máximos)');
select is((select count(*)::int from public.reportes_ritmo), 3, 'Y tampoco dejaron rastro en el ritmo (solo las 3 recibidas)');

-- ===== 4. Tope por visitante: 3 en 10 minutos =====
select pg_temp.limpio();
select pg_temp.desde('203.0.113.7');
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('v1 ' || 'a'), 'recibido', 'Misma dirección: la 1.ª entra');
select is(public.reportar_fallo_sin_sesion('v1 ' || 'b'), 'recibido', 'La 2.ª entra');
select is(public.reportar_fallo_sin_sesion('v1 ' || 'c'), 'recibido', 'La 3.ª entra');
select is(public.reportar_fallo_sin_sesion('v1 ' || 'd'), 'tope', 'La 4.ª en 10 minutos devuelve tope');
reset role;
select is((select count(*)::int from public.reportes), 3, 'La frenada no se guardó en reportes');
select is((select count(*)::int from public.reportes_ritmo), 3, 'Ni en el ritmo: el intento frenado no deja rastro');
select pg_temp.desde('203.0.113.8');
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('otra dirección'), 'recibido', 'Otra dirección sí puede');
reset role;
select is((select count(distinct huella)::int from public.reportes_ritmo), 2, 'Hay dos huellas distintas');
-- Pasados los 10 minutos, vuelve a caber una.
select pg_temp.desde('203.0.113.7');
update public.reportes_ritmo set creado = now() - interval '11 minutes' where huella = public.huella_del_visitante();
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('pasados los 10 minutos'), 'recibido', 'Pasados 10 minutos la misma dirección vuelve a poder');
reset role;

-- ===== 5. Tope diario por visitante: 10 en 24 horas =====
select pg_temp.limpio();
select pg_temp.desde('203.0.113.9');
insert into public.reportes_ritmo (huella, creado)
select public.huella_del_visitante(), now() - (g * interval '1 hour') from generate_series(1, 10) g;
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('el undécimo del día'), 'tope', 'Con 10 en las últimas 24 horas devuelve tope');
reset role;
select is((select count(*)::int from public.reportes where detalle = 'el undécimo del día'), 0, 'Y no se guarda');
update public.reportes_ritmo set creado = now() - interval '25 hours' where creado = (select min(creado) from public.reportes_ritmo);
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('cabe uno del día'), 'recibido', 'Con 9 en el día vuelve a caber una');
reset role;

-- ===== 6. Sin cabecera o con cabecera mala: todos caen en la huella sin-direccion =====
select pg_temp.limpio();
select set_config('request.headers', '', true);
select is(public.huella_del_visitante(), encode(sha256(convert_to((select sal from public.reportes_sal) || '|sin-direccion', 'UTF8')), 'hex'), 'Sin cabecera la huella es la de sin-direccion');
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('sd 1'), 'recibido', 'Sin cabecera: la 1.ª entra');
select is(public.reportar_fallo_sin_sesion('sd 2'), 'recibido', 'La 2.ª entra');
select set_config('request.headers', '{"accept":"*/*"}', true);
select is(public.reportar_fallo_sin_sesion('sd 3'), 'recibido', 'Cabeceras sin x-misan-ip: la 3.ª entra');
select set_config('request.headers', 'esto { no es json', true);
select is(public.reportar_fallo_sin_sesion('sd 4'), 'tope', 'Con JSON roto no revienta y cae en la misma huella: tope');
select set_config('request.headers', '["no","es","objeto"]', true);
select is(public.reportar_fallo_sin_sesion('sd 5'), 'tope', 'JSON que no es objeto tampoco revienta: tope');
reset role;
select is((select count(distinct huella)::int from public.reportes_ritmo), 1, 'Todos usaron una sola huella');
select is((select count(*)::int from public.reportes), 3, 'Solo 3 se guardaron');

-- ===== 7. La dirección no queda en ninguna tabla =====
select pg_temp.limpio();
select pg_temp.desde('203.0.113.7');
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('con dirección'), 'recibido', 'Una más desde la dirección de prueba');
reset role;
select is((select count(*)::int from public.reportes_ritmo where huella ~ '^[0-9a-f]{64}$'), (select count(*)::int from public.reportes_ritmo), 'Toda huella mide 64 letras hexadecimales');
select is((select count(*)::int from public.reportes_ritmo t where t::text like '%203.0.113.7%'), 0, 'reportes_ritmo no contiene la dirección');
select is((select count(*)::int from public.reportes t where t::text like '%203.0.113.7%'), 0, 'reportes no contiene la dirección');
select is(public.huella_del_visitante() ~ '^[0-9a-f]{64}$', true, 'huella_del_visitante devuelve 64 hexadecimales');
select isnt(public.huella_del_visitante(), encode(sha256(convert_to('203.0.113.7', 'UTF8')), 'hex'), 'La huella no es el hash sencillo de la dirección (lleva sal)');
select is((select count(*)::int from public.reportes_sal), 1, 'reportes_sal tiene una sola fila');
select is((select char_length(sal) from public.reportes_sal), 72, 'La sal viene de dos uuid (72 letras)');

-- ===== 8. Permisos: anon y authenticated no tocan lo interno =====
select is((select relrowsecurity from pg_class where oid = 'public.reportes_sal'::regclass), true, 'reportes_sal con RLS');
select is((select relrowsecurity from pg_class where oid = 'public.reportes_ritmo'::regclass), true, 'reportes_ritmo con RLS');
select pg_temp.como(null);
select throws_ok($$ select * from public.reportes_sal $$, '42501', null, 'anon no lee reportes_sal');
select throws_ok($$ update public.reportes_sal set sal = 'x' $$, '42501', null, 'anon no escribe reportes_sal');
select throws_ok($$ select * from public.reportes_ritmo $$, '42501', null, 'anon no lee reportes_ritmo');
select throws_ok($$ insert into public.reportes_ritmo (huella) values ('x') $$, '42501', null, 'anon no escribe reportes_ritmo');
select throws_ok($$ select public.huella_del_visitante() $$, '42501', null, 'anon no ejecuta huella_del_visitante');
select throws_ok($$ select public.limpiar_reportes_ritmo() $$, '42501', null, 'anon no ejecuta limpiar_reportes_ritmo');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select * from public.reportes_sal $$, '42501', null, 'authenticated no lee reportes_sal');
select throws_ok($$ delete from public.reportes_sal $$, '42501', null, 'authenticated no borra reportes_sal');
select throws_ok($$ select * from public.reportes_ritmo $$, '42501', null, 'authenticated no lee reportes_ritmo');
select throws_ok($$ delete from public.reportes_ritmo $$, '42501', null, 'authenticated no borra reportes_ritmo');
select throws_ok($$ select public.huella_del_visitante() $$, '42501', null, 'authenticated no ejecuta huella_del_visitante');
select throws_ok($$ select public.limpiar_reportes_ritmo() $$, '42501', null, 'authenticated no ejecuta limpiar_reportes_ritmo');
reset role;
select is(has_function_privilege('public', 'public.huella_del_visitante()', 'execute'), false, 'public no ejecuta huella_del_visitante');
select is(has_function_privilege('anon', 'public.reportar_fallo_sin_sesion(text,text,text)', 'execute'), true, 'anon sí ejecuta reportar_fallo_sin_sesion');
select is(has_function_privilege('authenticated', 'public.reportar_fallo_sin_sesion(text,text,text)', 'execute'), true, 'authenticated sí ejecuta reportar_fallo_sin_sesion');

-- ===== 9. Limpieza =====
select pg_temp.limpio();
insert into public.reportes_ritmo (huella, creado) values ('vieja1', now() - interval '3 days'), ('vieja2', now() - interval '49 hours'), ('reciente1', now() - interval '47 hours'), ('reciente2', now());
select is(public.limpiar_reportes_ritmo(), 2, 'limpiar_reportes_ritmo borra las 2 de más de 2 días');
select is((select string_agg(huella, ',' order by huella) from public.reportes_ritmo), 'reciente1,reciente2', 'Y deja lo reciente');

-- ===== 10. Topes generales: 10 por minuto y 300 por día =====
select pg_temp.limpio();
insert into public.reportes (persona_id, texto, detalle, origen) select null, '(antes de entrar)', 'previo ' || g, 'error' from generate_series(1, 10) g;
select pg_temp.desde('203.0.113.30');
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('once en el minuto'), 'tope', 'Con 10 en el minuto, otra dirección recibe tope');
reset role;
select is(pg_temp.sin_persona(), 10, 'No se guarda: siguen 10');
select is((select count(*)::int from public.reportes_ritmo), 0, 'Y el tope general tampoco deja rastro en el ritmo');

select pg_temp.limpio();
insert into public.reportes (persona_id, texto, detalle, origen, creado)
select null, '(antes de entrar)', 'fallo ' || g, 'error', now() - ((g * 4 + 2) * interval '1 minute') from generate_series(0, 299) g;
insert into public.reportes (persona_id, texto, detalle, origen, creado)
values (null, '(antes de entrar)', 'de hace dos días', 'error', now() - interval '2 days');
select is(pg_temp.sin_persona(), 301, 'Preparadas 300 del último día y una de hace dos días');
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('fallo de más'), 'tope', 'Con 300 en el día devuelve tope');
reset role;
select is((select count(*)::int from public.reportes where detalle = 'fallo de más'), 0, 'Y no se guarda');
delete from public.reportes where detalle = 'fallo 299';
select pg_temp.como(null);
select is(public.reportar_fallo_sin_sesion('cabe uno'), 'recibido', 'Con 299 en el día vuelve a caber una');
reset role;
select is((select count(*)::int from public.reportes where detalle = 'cabe uno'), 1, 'Y se guarda');

-- ===== 11. anon sigue sin leer ni usar lo de siempre =====
select pg_temp.como(null);
select throws_ok($$ select count(*) from public.reportes $$, '42501', null, 'anon no lee public.reportes');
select throws_ok($$ select public.reportar_problema('hola') $$, '42501', null, 'anon no ejecuta reportar_problema');
select throws_ok($$ select public.admin_reportes() $$, '42501', null, 'anon no ejecuta admin_reportes');
reset role;
select is(has_function_privilege('public', 'public.reportar_fallo_sin_sesion(text,text,text)', 'execute'), false, 'public no tiene execute sobre la nueva función');

-- ===== 12. admin_reportes devuelve detalle y origen =====
select pg_temp.limpio();
select pg_temp.desde('203.0.113.40');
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
