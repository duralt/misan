-- Back office: tablas, permisos por sección, segundo paso, bitácora de solo añadir y las 15 funciones admin_*.
-- Personas de prueba (seed): 1 Yokasta (dueña) · 2 Darío (administrador) · 3 Junior (soporte) · 4 Ana Lucía (vista)
-- · 5 Eddy (a medida) · 6 Marisol (cuenta normal). La 7 es inventada aquí para tener una persona «de verdad».
begin;
create extension if not exists pgtap with schema extensions;
select plan(272);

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
create function pg_temp.como_sin_aal(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.como_servidor() returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('role', 'service_role')::text, true);
  perform set_config('role', 'service_role', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.err(p text) returns text language plpgsql as $f$
begin execute p; return 'ok'; exception when others then return sqlerrm; end $f$;
create function pg_temp.llaves(j jsonb) returns text language sql as $$
  select string_agg(k, ',' order by k) from jsonb_object_keys(j) k $$;
create function pg_temp.n_bitacora(a text default null) returns int language sql security definer as $$
  select count(*)::int from public.bitacora_admin where a is null or accion = a $$;
-- Una llamada de cada función de la página (los argumentos no importan: el permiso se revisa antes que nada).
create function pg_temp.llamadas() returns text[] language sql as $$
  select array[
    $q$select public.admin_resumen()$q$,
    $q$select public.admin_personas()$q$,
    $q$select public.admin_persona('a0000000-0000-4000-8000-000000000002')$q$,
    $q$select public.admin_sanes()$q$,
    $q$select public.admin_san('b0000000-0000-4000-8000-000000000002')$q$,
    $q$select public.admin_san_plus('b0000000-0000-4000-8000-000000000002', true, null)$q$,
    $q$select public.admin_reportes()$q$,
    $q$select public.admin_reporte_marcar('00000000-0000-4000-8000-000000000000', 'visto', null)$q$,
    $q$select public.admin_avisos()$q$,
    $q$select public.admin_bitacora()$q$,
    $q$select public.admin_versiones()$q$,
    $q$select public.admin_accesos()$q$,
    $q$select public.admin_acceso_poner('marisol@misan.test', 'vista', null)$q$,
    $q$select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000002')$q$
  ] $$;

-- ===== Datos (como dueño de la base) =====
insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
                        created_at, updated_at, confirmation_token, recovery_token, email_change_token_new, email_change)
values ('00000000-0000-0000-0000-000000000000', 'a0000000-0000-4000-8000-000000000007', 'authenticated', 'authenticated', 'lucia@ejemplo.org',
        extensions.crypt('misan1234', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}',
        '{"nombre":"Lucía","apellido":"Ejemplo"}', now(), now(), '', '', '', '');
update public.personas_privado set telefono = '+18095550107' where persona_id = pg_temp.p(7);

insert into public.sanes (id, nombre, modalidad, frecuencia, dias, cuota, cupo, numeros_por_fecha, tope_por_persona, pago_via, orden, primer_pago, estado, clave, organizadora_id)
values ('b0000000-0000-4000-8000-000000000007', 'San de Lucía', 'igual', 'semanal', '{1}', 1000, 2, 1, 1, 'directo', 'sorteo_app',
        public.hoy_rd() + 3, 'activo', 'LUCI-0007', pg_temp.p(7));
insert into public.miembros (id, san_id, persona_id, nombre, numeros, rol, estado, unido) values
  ('c7000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000007', pg_temp.p(7), 'Lucía Ejemplo', 1, 'organizadora', 'activo', now()),
  ('c7000000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000007', null, 'Persona B', 1, 'miembro', 'activo', now());
insert into public.fechas (id, san_id, n, fecha) values
  ('d7000000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000007', 1, public.hoy_rd() + 3);
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, revisado) values
  ('d7000000-0000-4000-8000-000000000001', 'c7000000-0000-4000-8000-000000000002', 'c7000000-0000-4000-8000-000000000001', 'cuota', 1000, 'confirmado', now());
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado) values
  ('d7000000-0000-4000-8000-000000000001', 'c7000000-0000-4000-8000-000000000001', 'c7000000-0000-4000-8000-000000000002', 'traspaso', 500, 'enviado');

insert into public.reportes (id, persona_id, texto, pantalla, version, estado, de_prueba) values
  ('e7000000-0000-4000-8000-000000000001', pg_temp.p(7), '<script>alert(1)</script> <b>negrita</b> ' || repeat('x', 900), 'inicio', '1.0.0', 'abierto', false),
  ('e7000000-0000-4000-8000-000000000002', pg_temp.p(2), 'Reporte de una cuenta de prueba', 'pagos', '1.0.0', 'abierto', true),
  ('e7000000-0000-4000-8000-000000000003', pg_temp.p(7), 'Ya se arregló', 'inicio', '1.0.0', 'resuelto', false);

insert into public.mensajes (persona_id, destino, canal, plantilla, estado, error) values
  (pg_temp.p(7), '+18095550107', 'whatsapp', 'recordatorio', 'pendiente', null),
  (pg_temp.p(7), '+18095550107', 'sms', 'recordatorio', 'fallo', 'El proveedor no respondió');

insert into public.admin_accesos (persona_id, rol, puesto_por) values
  (pg_temp.p(1), 'dueno', pg_temp.p(1)), (pg_temp.p(2), 'administrador', pg_temp.p(1)), (pg_temp.p(3), 'soporte', pg_temp.p(1)),
  (pg_temp.p(4), 'vista', pg_temp.p(1)), (pg_temp.p(5), 'a_medida', pg_temp.p(1));
insert into public.admin_permisos (persona_id, seccion, nivel) values
  (pg_temp.p(5), 'resumen', 1), (pg_temp.p(5), 'personas', 0), (pg_temp.p(5), 'avisos', 0),
  (pg_temp.p(5), 'reportes', 2), (pg_temp.p(5), 'bitacora', 0), (pg_temp.p(5), 'accesos', 1);

-- ===== 1. Estructura y permisos directos =====
select has_table('public', 'admin_accesos', 'existe admin_accesos');
select has_table('public', 'admin_permisos', 'existe admin_permisos');
select has_table('public', 'bitacora_admin', 'existe bitacora_admin');
select has_table('public', 'publicaciones', 'existe publicaciones');
select has_table('public', 'salud_servidor', 'existe salud_servidor');
select has_column('public', 'reportes', 'nota_interna', 'reportes.nota_interna existe');
select is((select count(*)::int from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relrowsecurity
              and c.relname in ('admin_accesos', 'admin_permisos', 'bitacora_admin', 'publicaciones', 'salud_servidor')), 5,
  'Las cinco tablas nuevas tienen RLS activado');
select is((select count(*)::int from pg_policies where schemaname = 'public'
            and tablename in ('admin_accesos', 'admin_permisos', 'bitacora_admin', 'publicaciones', 'salud_servidor')), 0,
  'Las cinco tablas nuevas no tienen políticas');
select is((select count(*)::int from unnest(array['admin_accesos', 'admin_permisos', 'bitacora_admin', 'publicaciones', 'salud_servidor']) t,
                  unnest(array['anon', 'authenticated']) r, unnest(array['select', 'insert', 'update', 'delete', 'truncate']) pr
            where has_table_privilege(r, 'public.' || t, pr)), 0,
  'anon y authenticated no tienen ningún permiso directo sobre las tablas nuevas');
select is((select count(*)::int from unnest(array['update', 'delete', 'truncate']) pr where has_table_privilege('service_role', 'public.bitacora_admin', pr)), 0,
  'Ni el servidor puede actualizar, borrar ni vaciar la bitácora');
select is((select count(*)::int from unnest(array[
    'public.admin_yo()', 'public.admin_resumen()', 'public.admin_personas(text,integer,integer)', 'public.admin_persona(uuid)',
    'public.admin_sanes(text,text,integer,integer)', 'public.admin_san(uuid)', 'public.admin_san_plus(uuid,boolean,date)',
    'public.admin_reportes(text,integer,integer,boolean)', 'public.admin_reporte_marcar(uuid,text,text)', 'public.admin_avisos()',
    'public.admin_bitacora(integer,integer)', 'public.admin_versiones()', 'public.admin_accesos()',
    'public.admin_acceso_poner(text,text,jsonb)', 'public.admin_acceso_quitar(uuid)']) f
            where has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute')), 15,
  'Las 15 funciones de la página las ejecuta authenticated y no anon');
select is((select count(*)::int from unnest(array['public.admin_nivel(text)', 'public.admin_exigir(text,smallint)']) f
            where has_function_privilege('authenticated', f, 'execute') or has_function_privilege('anon', f, 'execute')), 0,
  'Los auxiliares admin_nivel y admin_exigir no son para la página');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and (p.proname like 'admin\_%' or p.proname in ('anotar_publicacion', 'anotar_salud'))
              and (not p.prosecdef or p.proconfig is null or not ('search_path=""' = any (p.proconfig)))), 0,
  'Todas las funciones nuevas son security definer con search_path vacío');
select ok(has_function_privilege('service_role', 'public.anotar_publicacion(text,text,text)', 'execute')
      and has_function_privilege('service_role', 'public.anotar_salud(text,jsonb)', 'execute'),
  'service_role ejecuta anotar_publicacion y anotar_salud');
select ok(not has_function_privilege('authenticated', 'public.anotar_publicacion(text,text,text)', 'execute')
      and not has_function_privilege('anon', 'public.anotar_publicacion(text,text,text)', 'execute')
      and not has_function_privilege('authenticated', 'public.anotar_salud(text,jsonb)', 'execute')
      and not has_function_privilege('anon', 'public.anotar_salud(text,jsonb)', 'execute'),
  'Ni anon ni authenticated ejecutan anotar_publicacion ni anotar_salud');

-- ===== 2. Anónimo, cuenta normal y admin sin segundo paso contra CADA función =====
select pg_temp.como(null);
select ok(pg_temp.err($$ select public.admin_yo() $$) like 'permission denied%', 'Anónimo no llama admin_yo');
select ok(pg_temp.err(f) like 'permission denied%', 'Anónimo no llama: ' || f) from unnest(pg_temp.llamadas()) f;

select pg_temp.como(pg_temp.p(6));
select is(public.admin_yo(), '{"es":false}'::jsonb, 'Una cuenta normal recibe {"es":false} en admin_yo');
select is(pg_temp.err(f), 'sin_acceso', 'Cuenta normal, sin_acceso: ' || f) from unnest(pg_temp.llamadas()) f;

select pg_temp.como(pg_temp.p(1), 'aal1');
select is((public.admin_yo()->>'es')::boolean, true, 'Admin sin segundo paso: admin_yo sabe que es admin');
select is((public.admin_yo()->>'segundo_paso')::boolean, false, 'Admin sin segundo paso: segundo_paso falso');
select is(pg_temp.err(f), 'falta_segundo_paso', 'Dueño sin segundo paso, falta_segundo_paso: ' || f) from unnest(pg_temp.llamadas()) f;
select pg_temp.como_sin_aal(pg_temp.p(1));
select is(pg_temp.err($$ select public.admin_resumen() $$), 'falta_segundo_paso', 'Sin aal en el token cuenta como sin segundo paso');

-- ===== 3. Niveles =====
select pg_temp.como(pg_temp.p(4));   -- vista: todo en 1 salvo accesos
select set_config('t.bit', pg_temp.n_bitacora()::text, true);
select is(pg_temp.err($$ select public.admin_san_plus('b0000000-0000-4000-8000-000000000007', true, null) $$), 'sin_acceso', 'Vista no cambia el Plus');
select is(pg_temp.err($$ select public.admin_reporte_marcar('e7000000-0000-4000-8000-000000000001', 'visto', 'x') $$), 'sin_acceso', 'Vista no marca reportes');
select is(pg_temp.err($$ select public.admin_acceso_poner('marisol@misan.test', 'vista', null) $$), 'sin_acceso', 'Vista no pone accesos');
select is(pg_temp.err($$ select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000002') $$), 'sin_acceso', 'Vista no quita accesos');
select is(pg_temp.err($$ select public.admin_accesos() $$), 'sin_acceso', 'Vista no ve Accesos');
select is(pg_temp.err($$ select public.admin_resumen() $$), 'ok', 'Vista ve el resumen');
select is(pg_temp.err($$ select public.admin_bitacora() $$), 'ok', 'Vista ve la bitácora');
select is(pg_temp.err($$ select public.admin_avisos() $$), 'ok', 'Vista ve los avisos');
select pg_temp.como(null);
reset role;
select is(pg_temp.n_bitacora(), current_setting('t.bit')::int, 'Los cambios negados no dejan ninguna línea en la bitácora');

select pg_temp.como(pg_temp.p(3));   -- soporte: resumen 1, personas 1, avisos 0, reportes 2, bitacora 0, accesos 0
select is(pg_temp.err($$ select public.admin_avisos() $$), 'sin_acceso', 'Soporte no ve avisos');
select is(pg_temp.err($$ select public.admin_bitacora() $$), 'sin_acceso', 'Soporte no ve la bitácora');
select is(pg_temp.err($$ select public.admin_versiones() $$), 'sin_acceso', 'Soporte no ve versiones');
select is(pg_temp.err($$ select public.admin_accesos() $$), 'sin_acceso', 'Soporte no ve accesos');
select is(pg_temp.err($$ select public.admin_san_plus('b0000000-0000-4000-8000-000000000007', true, null) $$), 'sin_acceso', 'Soporte (personas 1) no cambia el Plus');
select is(pg_temp.err($$ select public.admin_personas() $$), 'ok', 'Soporte ve personas');
select is(public.soy_admin(), false, 'soy_admin() sigue mirando solo administradores: soporte no entra por ahí');

select pg_temp.como(pg_temp.p(2));   -- administrador: bitacora 1, accesos 0
select is(pg_temp.err($$ select public.admin_accesos() $$), 'sin_acceso', 'Administrador no ve accesos');
select is(pg_temp.err($$ select public.admin_acceso_poner('marisol@misan.test', 'vista', null) $$), 'sin_acceso', 'Administrador no pone accesos');
select is(pg_temp.err($$ select public.admin_bitacora() $$), 'ok', 'Administrador ve la bitácora');
select is(pg_temp.err($$ select public.admin_versiones() $$), 'ok', 'Administrador ve versiones');

-- ===== 4. admin_yo =====
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.llaves(public.admin_yo()), 'es,nombre,permisos,rol,segundo_paso', 'admin_yo: las llaves');
select is(public.admin_yo(), '{"es":true,"nombre":"Yokasta Pérez","rol":"dueno","segundo_paso":true,
  "permisos":{"resumen":2,"personas":2,"avisos":2,"reportes":2,"bitacora":2,"accesos":2}}'::jsonb, 'admin_yo del dueño');
select pg_temp.como(pg_temp.p(2));
select is(public.admin_yo()->'permisos', '{"resumen":2,"personas":2,"avisos":2,"reportes":2,"bitacora":1,"accesos":0}'::jsonb, 'Permisos del administrador');
select pg_temp.como(pg_temp.p(3));
select is(public.admin_yo()->'permisos', '{"resumen":1,"personas":1,"avisos":0,"reportes":2,"bitacora":0,"accesos":0}'::jsonb, 'Permisos de soporte');
select pg_temp.como(pg_temp.p(4));
select is(public.admin_yo()->'permisos', '{"resumen":1,"personas":1,"avisos":1,"reportes":1,"bitacora":1,"accesos":0}'::jsonb, 'Permisos de vista');
select pg_temp.como(pg_temp.p(5));
select is(public.admin_yo()->>'rol', 'a_medida', 'Rol a medida');
select is(public.admin_yo()->'permisos', '{"resumen":1,"personas":0,"avisos":0,"reportes":2,"bitacora":0,"accesos":1}'::jsonb, 'Permisos a medida');

-- ===== 5. Resumen (no cuenta las cuentas de prueba) =====
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.llaves(public.admin_resumen()), 'avisos,pagos,personas,reportes,salud,sanes,versiones', 'admin_resumen: las llaves');
select is(public.admin_resumen()->'personas', '{"total":1,"nuevas_7d":1}'::jsonb, 'Resumen: solo cuenta a Lucía, no a las cuentas de prueba');
select is(public.admin_resumen()->'sanes', '{"activo":1}'::jsonb, 'Resumen: sanes por estado, sin los de cuentas de prueba');
select is((public.admin_resumen()->'pagos') - 'confirmados_por_dia', '{"confirmados_7d":1,"confirmados_30d":1,"esperando_revision":1}'::jsonb, 'Resumen: pagos');
select is((public.admin_resumen()->'reportes'->>'abiertos')::int, 1, 'Resumen: reportes abiertos sin los de prueba');
select is((public.admin_resumen()->'avisos') - 'pausado_desde' - 'pausado_por', '{"pendientes":1,"enviados_24h":0,"fallidos_24h":1,"pausado":false}'::jsonb, 'Resumen: avisos');
select is(public.admin_resumen()->'salud', '{"estado":null,"cuando":null}'::jsonb, 'Resumen: sin salud anotada todavía');
select is(public.admin_resumen()->'versiones', '[]'::jsonb, 'Resumen: sin versiones anotadas todavía');

-- ===== 6. Personas =====
select is(pg_temp.llaves(public.admin_personas()), 'filas,total', 'admin_personas: las llaves');
select is((public.admin_personas()->>'total')::int, 7, 'admin_personas: total (cuentas de prueba incluidas, marcadas)');
select is(pg_temp.llaves(public.admin_personas('ejemplo')->'filas'->0), 'correo,de_prueba,desde,id,nombre,organiza,sanes', 'admin_personas: llaves de cada fila');
select is(public.admin_personas('ejemplo')->'filas'->0->>'correo', 'l•••@ejemplo.org', 'El correo sale enmascarado en la lista');
select is(position('lucia@ejemplo.org' in public.admin_personas('ejemplo')::text), 0, 'El correo completo no aparece en la lista');
select is((public.admin_personas('ejemplo')->'filas'->0->>'de_prueba')::boolean, false, 'Lucía no es cuenta de prueba');
select is((public.admin_personas('yokasta')->'filas'->0->>'de_prueba')::boolean, true, 'Yokasta es cuenta de prueba');
select is(public.admin_personas('ejemplo')->'filas'->0->>'organiza', '1', 'Lucía organiza un san');
select is(public.admin_personas('%')->>'total', '0', 'El % de la búsqueda es un símbolo, no un comodín');
select is(jsonb_array_length(public.admin_personas('', 2, 0)->'filas'), 2, 'admin_personas respeta el límite');
select is((public.admin_personas('', 2, 0)->>'total')::int, 7, 'El total no depende del límite');

-- ===== 7. Ficha de una persona (completa el correo y lo anota) =====
select set_config('t.bit', pg_temp.n_bitacora('ver_persona')::text, true);
select is(pg_temp.llaves(public.admin_persona(pg_temp.p(7))), 'acceso,correo,desde,fallos,id,nombre,reportes,sanes,telefono,whatsapp', 'admin_persona: las llaves');
select is(public.admin_persona(pg_temp.p(7))->>'correo', 'lucia@ejemplo.org', 'La ficha trae el correo completo');
select is(public.admin_persona(pg_temp.p(7))->'sanes'->0->>'papel', 'organiza', 'La ficha dice que Lucía organiza');
select is(public.admin_persona(pg_temp.p(7))->'acceso', 'null'::jsonb, 'Lucía no tiene acceso al back office');
select is(public.admin_persona(pg_temp.p(2))->'acceso', '{"rol":"administrador"}'::jsonb, 'La ficha de Darío dice su rol');
select pg_temp.como(null);
reset role;
select is(pg_temp.n_bitacora('ver_persona'), current_setting('t.bit')::int + 5, 'Cada ficha vista queda en la bitácora (ver_persona)');
select is((select quien from public.bitacora_admin where accion = 'ver_persona' order by id desc limit 1), pg_temp.p(1), 'La bitácora guarda quién la vio');
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err($$ select public.admin_persona('00000000-0000-4000-8000-000000000000') $$), 'no_encontrado', 'admin_persona: persona que no existe');

-- ===== 8. Sanes =====
select is(pg_temp.llaves(public.admin_sanes()), 'filas,total', 'admin_sanes: las llaves');
select is((public.admin_sanes()->>'total')::int, 3, 'admin_sanes: los tres sanes');
select is((public.admin_sanes('', 'activo')->>'total')::int, 2, 'admin_sanes filtra por estado');
select is(pg_temp.llaves(public.admin_sanes('Lucía')->'filas'->0), 'cuota,estado,id,miembros,moneda,nombre,organiza,plus,proxima_fecha', 'admin_sanes: llaves de cada fila');
select is(public.admin_sanes('Lucía')->'filas'->0->>'organiza', 'Lucía Ejemplo', 'admin_sanes: quién organiza');
select is((public.admin_sanes('Lucía')->'filas'->0->>'miembros')::int, 2, 'admin_sanes: cuenta los miembros');
select is((public.admin_sanes('Lucía')->'filas'->0->>'plus')::boolean, false, 'admin_sanes: sin Plus');

select set_config('t.bit', pg_temp.n_bitacora('ver_san')::text, true);
select is(pg_temp.llaves(public.admin_san('b0000000-0000-4000-8000-000000000007')), 'cuota,estado,fechas,id,miembros,moneda,nombre,organiza,plus', 'admin_san: las llaves');
select is(public.admin_san('b0000000-0000-4000-8000-000000000007')->'organiza', jsonb_build_object('id', pg_temp.p(7), 'nombre', 'Lucía Ejemplo'), 'admin_san: quién organiza');
select is(jsonb_array_length(public.admin_san('b0000000-0000-4000-8000-000000000007')->'miembros'), 2, 'admin_san: los miembros');
select is(public.admin_san('b0000000-0000-4000-8000-000000000007')->'fechas'->0->'pagos', '{"confirmados":1,"esperando":1,"pendientes":0}'::jsonb, 'admin_san: pagos de la fecha');
select is(public.admin_san('b0000000-0000-4000-8000-000000000007')->'plus', '{"activo":false,"hasta":null}'::jsonb, 'admin_san: sin Plus');
select is(pg_temp.err($$ select public.admin_san('00000000-0000-4000-8000-000000000000') $$), 'no_encontrado', 'admin_san: san que no existe');
select pg_temp.como(null);
reset role;
select is(pg_temp.n_bitacora('ver_san'), current_setting('t.bit')::int + 5, 'Cada san visto queda en la bitácora (ver_san)');

-- ===== 9. Plus =====
select pg_temp.como(pg_temp.p(2));
select set_config('t.bit', pg_temp.n_bitacora('san_plus')::text, true);
select lives_ok($$ select public.admin_san_plus('b0000000-0000-4000-8000-000000000007', true, public.hoy_rd() + 30) $$, 'El administrador activa el Plus');
select is(public.admin_san('b0000000-0000-4000-8000-000000000007')->'plus', jsonb_build_object('activo', true, 'hasta', public.hoy_rd() + 30), 'El Plus queda activo hasta la fecha');
select is((public.admin_sanes('Lucía')->'filas'->0->>'plus')::boolean, true, 'La lista de sanes lo muestra');
select lives_ok($$ select public.admin_san_plus('b0000000-0000-4000-8000-000000000007', false) $$, 'El administrador lo quita');
select is((public.admin_san('b0000000-0000-4000-8000-000000000007')->'plus'->>'activo')::boolean, false, 'El Plus queda apagado');
select is(pg_temp.err($$ select public.admin_san_plus('00000000-0000-4000-8000-000000000000', true) $$), 'no_encontrado', 'Plus de un san que no existe');
select pg_temp.como(null);
reset role;
select is(pg_temp.n_bitacora('san_plus'), current_setting('t.bit')::int + 2, 'Cada cambio de Plus queda en la bitácora (san_plus)');

-- ===== 10. Reportes =====
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.llaves(public.admin_reportes()), 'filas,total', 'admin_reportes: las llaves');
select is((public.admin_reportes()->>'total')::int, 2, 'admin_reportes: por defecto, los abiertos');
select is((public.admin_reportes('resuelto')->>'total')::int, 1, 'admin_reportes: filtra por estado');
select is((public.admin_reportes(null)->>'total')::int, 3, 'admin_reportes: sin estado, todos');
select is(pg_temp.err($$ select public.admin_reportes('inventado') $$), 'dato_invalido', 'admin_reportes: estado que no existe');
select is(pg_temp.llaves(public.admin_reportes()->'filas'->0), 'creado,de_prueba,detalle,estado,id,nota_interna,origen,pantalla,persona,texto,version', 'admin_reportes: llaves de cada fila');
select is(public.admin_reportes()->'filas'->0->'persona', jsonb_build_object('id', pg_temp.p(7), 'nombre', 'Lucía Ejemplo'), 'admin_reportes: quién reportó');
select is((select r->>'texto' from jsonb_array_elements(public.admin_reportes()->'filas') r where r->>'id' = 'e7000000-0000-4000-8000-000000000001'),
  '<script>alert(1)</script> <b>negrita</b> ' || repeat('x', 900), 'El texto con HTML sale tal cual (la página lo pinta como texto)');
select is((select (r->>'de_prueba')::boolean from jsonb_array_elements(public.admin_reportes()->'filas') r where r->>'id' = 'e7000000-0000-4000-8000-000000000002'),
  true, 'El reporte de una cuenta de prueba viene marcado');

select pg_temp.como(pg_temp.p(3));   -- soporte tiene reportes 2
select set_config('t.bit', pg_temp.n_bitacora('reporte_marcar')::text, true);
select lives_ok($$ select public.admin_reporte_marcar('e7000000-0000-4000-8000-000000000001', 'visto', 'La estamos mirando') $$, 'Soporte marca un reporte con nota');
select is((select (r->>'estado') || '|' || (r->>'nota_interna') from jsonb_array_elements(public.admin_reportes('visto')->'filas') r where r->>'id' = 'e7000000-0000-4000-8000-000000000001'),
  'visto|La estamos mirando', 'El estado y la nota interna quedan guardados');
select lives_ok($$ select public.admin_reporte_marcar('e7000000-0000-4000-8000-000000000001', 'resuelto') $$, 'Marcar sin nota conserva la nota anterior');
select is((select r->>'nota_interna' from jsonb_array_elements(public.admin_reportes('resuelto')->'filas') r where r->>'id' = 'e7000000-0000-4000-8000-000000000001'),
  'La estamos mirando', 'La nota anterior sigue ahí');
select is(pg_temp.err($$ select public.admin_reporte_marcar('00000000-0000-4000-8000-000000000000', 'visto') $$), 'no_encontrado', 'Reporte que no existe');
select is(pg_temp.err($$ select public.admin_reporte_marcar('e7000000-0000-4000-8000-000000000001', 'inventado') $$), 'dato_invalido', 'Estado de reporte que no existe');
select pg_temp.como(null);
reset role;
select is(pg_temp.n_bitacora('reporte_marcar'), current_setting('t.bit')::int + 2, 'Cada reporte marcado queda en la bitácora (reporte_marcar)');

-- ===== 11. Avisos =====
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.llaves(public.admin_avisos()), 'ajustes,por_canal,ultimos_fallos', 'admin_avisos: las llaves');
select is(pg_temp.llaves(public.admin_avisos()->'por_canal'->0), 'canal,enviados_24h,fallidos_24h,pendientes', 'admin_avisos: llaves por canal');
select is((select (c->>'pendientes')::int from jsonb_array_elements(public.admin_avisos()->'por_canal') c where c->>'canal' = 'whatsapp'), 1, 'Un aviso de WhatsApp pendiente');
select is((select (c->>'fallidos_24h')::int from jsonb_array_elements(public.admin_avisos()->'por_canal') c where c->>'canal' = 'sms'), 1, 'Un SMS fallido');
select is(pg_temp.llaves(public.admin_avisos()->'ultimos_fallos'->0), 'canal,creado,error,id,persona_id,persona_nombre,plantilla', 'admin_avisos: llaves de cada fallo');
select is(pg_temp.llaves(public.admin_avisos()->'ajustes'), 'whatsapp', 'admin_avisos: ajustes trae whatsapp');

-- ===== 12. Servidor anota publicaciones y salud =====
select pg_temp.como(pg_temp.p(1));
select ok(pg_temp.err($$ select public.anotar_publicacion('app', '1.0.0', 'abc123') $$) like 'permission denied%', 'Ni el dueño anota publicaciones desde la página');
select ok(pg_temp.err($$ select public.anotar_salud('bien', '{}') $$) like 'permission denied%', 'Ni el dueño anota la salud desde la página');
select pg_temp.como(null);
select ok(pg_temp.err($$ select public.anotar_publicacion('app', '1.0.0', 'abc123') $$) like 'permission denied%', 'Anónimo no anota publicaciones');
select pg_temp.como_servidor();
select lives_ok($$ select public.anotar_publicacion('app', '1.0.0', 'aaaa111') $$, 'El servidor anota una publicación');
select lives_ok($$ select public.anotar_publicacion('app', '1.0.1', 'bbbb222') $$, 'El servidor anota otra de la misma pieza');
select lives_ok($$ select public.anotar_publicacion('admin', '0.1.0', 'cccc333') $$, 'El servidor anota la página de administración');
select throws_ok($$ select public.anotar_publicacion('inventada', '1', 'x') $$, 'P0001', 'dato_invalido', 'Pieza que no existe');
select lives_ok($$ select public.anotar_salud('bien', '{"disco":"41%"}') $$, 'El servidor anota la salud');
select lives_ok($$ select public.anotar_salud('aviso', '{"disco":"91%"}') $$, 'El servidor anota un aviso de salud');
select throws_ok($$ select public.anotar_salud('regular', '{}') $$, 'P0001', 'dato_invalido', 'Estado de salud que no existe');
select pg_temp.como(pg_temp.p(1));
select is(public.admin_resumen()->'salud'->>'estado', 'aviso', 'Resumen: la última salud');
select is(jsonb_array_length(public.admin_resumen()->'versiones'), 2, 'Resumen: una versión por pieza');
select is((select v->>'version' from jsonb_array_elements(public.admin_resumen()->'versiones') v where v->>'pieza' = 'app'), '1.0.1', 'Resumen: la última versión de cada pieza');
select is(pg_temp.llaves(public.admin_resumen()->'versiones'->0), 'cuando,pieza,sha,version', 'Resumen: llaves de cada versión');
select is(pg_temp.llaves(public.admin_versiones()), 'migraciones,publicaciones', 'admin_versiones: las llaves');
select is(jsonb_array_length(public.admin_versiones()->'publicaciones'), 3, 'admin_versiones: las publicaciones');
select is(public.admin_versiones()->'publicaciones'->0->>'version', '0.1.0', 'admin_versiones: la más nueva primero');
select is(jsonb_typeof(public.admin_versiones()->'migraciones'), 'array', 'admin_versiones: migraciones');

-- ===== 13. Bitácora =====
select is(pg_temp.llaves(public.admin_bitacora()), 'filas,total', 'admin_bitacora: las llaves');
select is(pg_temp.llaves(public.admin_bitacora()->'filas'->0), 'accion,cuando,datos,id,objetivo,objetivo_nombre,quien_nombre,seccion', 'admin_bitacora: llaves de cada fila');
select is(public.admin_bitacora(1)->'filas'->0->>'accion', 'reporte_marcar', 'admin_bitacora: la más nueva primero');
select is(jsonb_array_length(public.admin_bitacora(2)->'filas'), 2, 'admin_bitacora respeta el límite');
select is(public.admin_bitacora(1)->'filas'->0->>'quien_nombre', 'Junior Rosario', 'La bitácora guarda el nombre de quien actuó');
select is(public.admin_bitacora(1)->'filas'->0->>'seccion', 'reportes', 'La bitácora guarda la sección');
select cmp_ok((public.admin_bitacora()->>'total')::int, '>=', 10, 'admin_bitacora: total');

-- ===== 14. La bitácora solo admite añadir =====
select pg_temp.como(pg_temp.p(1));
select ok(pg_temp.err($$ update public.bitacora_admin set accion = 'otra' $$) like 'permission denied%', 'El dueño no actualiza la bitácora desde la página');
select ok(pg_temp.err($$ delete from public.bitacora_admin $$) like 'permission denied%', 'El dueño no borra la bitácora desde la página');
select ok(pg_temp.err($$ select * from public.bitacora_admin $$) like 'permission denied%', 'Ni siquiera la lee directo');
select ok(pg_temp.err($$ select public.admin_anotar('x', 'resumen', null, '{}') $$) like 'permission denied%', 'Nadie escribe líneas en la bitácora a mano desde la página');
select pg_temp.como(null);
reset role;
select throws_ok($$ update public.bitacora_admin set accion = 'otra' $$, 'P0001', null, 'Ni el dueño de la base actualiza la bitácora');
select throws_ok($$ delete from public.bitacora_admin $$, 'P0001', null, 'Ni el dueño de la base borra de la bitácora');
select throws_ok($$ truncate public.bitacora_admin $$, 'P0001', null, 'Ni el dueño de la base vacía la bitácora');

-- ===== 14b. Cierres de la revisión de seguridad =====
-- A. La nota interna no se lee por la API directa, ni siquiera quien hizo el reporte.
select pg_temp.como(pg_temp.p(7));
select ok(pg_temp.err($$ select nota_interna from public.reportes $$) like 'permission denied%', 'Quien reportó no lee nota_interna por la API directa');
select ok(pg_temp.err($$ select * from public.reportes $$) like 'permission denied%', 'Ni con select *');
select is(pg_temp.err($$ select id, texto, estado from public.reportes $$), 'ok', 'Sus columnas de siempre sí las lee');
select is((select count(*)::int from unnest(array['id', 'persona_id', 'creado', 'texto', 'pantalla', 'version', 'estado', 'detalle', 'origen', 'de_prueba']) c
            where has_column_privilege('authenticated', 'public.reportes', c, 'select')), 10, 'authenticated conserva el select de las 10 columnas de antes');
select is(has_column_privilege('authenticated', 'public.reportes', 'nota_interna', 'select'), false, 'authenticated no tiene select sobre nota_interna');
select is(has_column_privilege('anon', 'public.reportes', 'nota_interna', 'select'), false, 'anon tampoco');

-- B. La búsqueda de personas no reconstruye correos.
select pg_temp.como(pg_temp.p(1));
select set_config('t.bit', pg_temp.n_bitacora('buscar_correo')::text, true);
select is((select provolatile from pg_proc where oid = 'public.admin_personas(text,integer,integer)'::regprocedure), 'v', 'admin_personas ya no es stable (anota)');
select is((public.admin_personas('ejemplo.org')->>'total')::int, 0, 'Sin @ no se busca en el correo');
select is((public.admin_personas('lucia@ejem')->>'total')::int, 0, 'Con @ el correo debe ser exacto: un pedazo no encuentra nada');
select is((public.admin_personas('LUCIA@Ejemplo.ORG')->>'total')::int, 1, 'Con @ el correo exacto sí encuentra (sin importar mayúsculas)');
select is(public.admin_personas('lucia@ejemplo.org')->'filas'->0->>'correo', 'l•••@ejemplo.org', 'Y la fila sigue con el correo enmascarado');
select is((public.admin_personas('Lucía Ejemplo')->>'total')::int, 1, 'Por nombre sigue buscando por pedazos');
select is(pg_temp.err($$ select public.admin_personas(repeat('a', 5000)) $$), 'ok', 'Un texto larguísimo no rompe nada (se recorta a 80)');
select is((public.admin_personas('ejemplo' || repeat(' ', 200) || '@')->>'total')::int, 0, 'El recorte a 80 se aplica antes de buscar');
select pg_temp.como(null);
reset role;
select is(pg_temp.n_bitacora('buscar_correo'), current_setting('t.bit')::int + 3, 'Cada búsqueda con @ queda en la bitácora (buscar_correo)');
select is((select datos from public.bitacora_admin where accion = 'buscar_correo' and datos ->> 'correo' like 'l%' order by id desc limit 1),
  '{"correo":"l•••@ejemplo.org"}'::jsonb, 'La bitácora guarda el correo enmascarado, no el buscado');
select is((select seccion from public.bitacora_admin where accion = 'buscar_correo' order by id desc limit 1), 'personas', 'buscar_correo es de la sección personas');
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err($$ select public.admin_sanes(repeat('a', 5000)) $$), 'ok', 'admin_sanes también recorta el texto');

-- D. Ni el servidor toca la bitácora por la API.
select is((select count(*)::int from unnest(array['select', 'insert', 'update', 'delete', 'truncate']) pr where has_table_privilege('service_role', 'public.bitacora_admin', pr)), 0,
  'service_role no tiene ningún permiso directo sobre bitacora_admin');

-- E. Huecos
select is(jsonb_array_length(public.admin_personas('', -5)->'filas'), 1, 'admin_personas: límite negativo se vuelve 1');
select is(jsonb_array_length(public.admin_personas('', null)->'filas'), 7, 'admin_personas: límite null usa el de siempre');
select is(jsonb_array_length(public.admin_personas('', 2147483647)->'filas'), 7, 'admin_personas: límite enorme se topa');
select is(jsonb_array_length(public.admin_personas('', 30, -9)->'filas'), 7, 'admin_personas: desde negativo se vuelve 0');
select is(pg_temp.err($$ select public.admin_personas('', 30, 2147483647) $$), 'ok', 'admin_personas: desde enorme no rompe');
select is(jsonb_array_length(public.admin_sanes('', null, -1)->'filas'), 1, 'admin_sanes: límite negativo');
select is(jsonb_array_length(public.admin_reportes('abierto', -1)->'filas'), 1, 'admin_reportes: límite negativo');
select is(pg_temp.err($$ select public.admin_reportes('abierto', null, null) $$), 'ok', 'admin_reportes: límite y desde null');
select is(pg_temp.err($$ select public.admin_reportes('abierto', 2147483647) $$), 'ok', 'admin_reportes: límite enorme');
select is(jsonb_array_length(public.admin_bitacora(-3)->'filas'), 1, 'admin_bitacora: límite negativo');
select cmp_ok(jsonb_array_length(public.admin_bitacora(2147483647)->'filas'), '<=', 500, 'admin_bitacora: límite enorme se topa en 500');
select is(pg_temp.err($$ select public.admin_bitacora(null, null) $$), 'ok', 'admin_bitacora: null');
select throws_ok($$ select public.admin_acceso_poner(null, 'vista') $$, 'P0001', 'no_encontrado', 'admin_acceso_poner: correo null');
select throws_ok($$ select public.admin_acceso_poner('   ', 'vista') $$, 'P0001', 'no_encontrado', 'admin_acceso_poner: correo vacío');
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.admin_reporte_marcar('e7000000-0000-4000-8000-000000000001', 'visto', repeat('n', 2001)) $$, 'P0001', 'dato_invalido', 'Nota de más de 2000 letras');
select throws_ok($$ select public.admin_reporte_marcar('e7000000-0000-4000-8000-000000000001', null) $$, 'P0001', 'dato_invalido', 'Estado null al marcar un reporte');
select lives_ok($$ select public.admin_reporte_marcar('e7000000-0000-4000-8000-000000000001', 'visto', repeat('n', 2000)) $$, 'Nota de justo 2000 letras');
select pg_temp.como(pg_temp.p(2), 'aal1');
select throws_ok($$ select public.admin_san_plus('b0000000-0000-4000-8000-000000000007', true) $$, 'P0001', 'falta_segundo_paso', 'Un administrador sin segundo paso no cambia el Plus');
select throws_ok($$ select public.admin_resumen() $$, 'P0001', 'falta_segundo_paso', 'Un administrador sin segundo paso no ve el resumen');
select pg_temp.como(pg_temp.p(4), 'aal1');
select throws_ok($$ select public.admin_bitacora() $$, 'P0001', 'falta_segundo_paso', 'Vista sin segundo paso no ve la bitácora');
select pg_temp.como(null);
select is((select count(*)::int from unnest(array['public.admin_permisos_de(uuid)', 'public.admin_niveles_del_rol(text)', 'public.admin_enmascarar(text)',
    'public.admin_nivel(text)', 'public.admin_exigir(text,smallint)', 'public.admin_anotar(text,text,text,jsonb)', 'public.bitacora_admin_solo_anadir()']) f,
    unnest(array['anon', 'authenticated']) r where has_function_privilege(r, f, 'execute')), 0,
  'Ni anon ni authenticated ejecutan ningún auxiliar ni el disparador');
reset role;
select throws_ok($$ truncate public.bitacora_admin $$, 'P0001', null, 'TRUNCATE sobre la bitácora falla');

-- ===== 15. Accesos =====
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.llaves(public.admin_accesos()), 'filas', 'admin_accesos: las llaves');
select is(jsonb_array_length(public.admin_accesos()->'filas'), 5, 'admin_accesos: cinco personas con acceso');
select is(pg_temp.llaves(public.admin_accesos()->'filas'->0), 'correo,desde,nombre,permisos,persona_id,rol', 'admin_accesos: llaves de cada fila');
select is((select f->>'correo' from jsonb_array_elements(public.admin_accesos()->'filas') f where f->>'persona_id' = pg_temp.p(3)::text), 'j•••@misan.test', 'admin_accesos: correo enmascarado');
select is((select f->'permisos' from jsonb_array_elements(public.admin_accesos()->'filas') f where f->>'persona_id' = pg_temp.p(5)::text),
  '{"resumen":1,"personas":0,"avisos":0,"reportes":2,"bitacora":0,"accesos":1}'::jsonb, 'admin_accesos: permisos a medida');
select is((select f->'permisos' from jsonb_array_elements(public.admin_accesos()->'filas') f where f->>'persona_id' = pg_temp.p(3)::text),
  '{"resumen":1,"personas":1,"avisos":0,"reportes":2,"bitacora":0,"accesos":0}'::jsonb, 'admin_accesos: permisos de un rol armado');

select set_config('t.bit', pg_temp.n_bitacora('acceso_poner')::text, true);
select lives_ok($$ select public.admin_acceso_poner('marisol@misan.test', 'soporte') $$, 'El dueño da acceso de soporte por correo');
select lives_ok($$ select public.admin_acceso_poner('MARISOL@misan.test', 'vista') $$, 'Cambiar el rol no distingue mayúsculas y no duplica');
select is((select count(*)::int from jsonb_array_elements(public.admin_accesos()->'filas') f where f->>'persona_id' = pg_temp.p(6)::text), 1, 'Una sola fila por persona');
select is((select f->>'rol' from jsonb_array_elements(public.admin_accesos()->'filas') f where f->>'persona_id' = pg_temp.p(6)::text), 'vista', 'Quedó con el rol nuevo');
select throws_ok($$ select public.admin_acceso_poner('nadie@ejemplo.org', 'vista') $$, 'P0001', 'no_encontrado', 'La persona debe tener cuenta');
select throws_ok($$ select public.admin_acceso_poner('marisol@misan.test', 'jefe') $$, 'P0001', 'rol_invalido', 'Rol que no existe');
select throws_ok($$ select public.admin_acceso_poner('marisol@misan.test', 'a_medida') $$, 'P0001', 'rol_invalido', 'a_medida exige permisos');
select throws_ok($$ select public.admin_acceso_poner('marisol@misan.test', 'a_medida', '{"resumen":3}') $$, 'P0001', 'rol_invalido', 'a_medida con un nivel que no existe');
select throws_ok($$ select public.admin_acceso_poner('marisol@misan.test', 'a_medida', '{"inventada":1}') $$, 'P0001', 'rol_invalido', 'a_medida con una sección que no existe');
select throws_ok($$ select public.admin_acceso_poner('marisol@misan.test', 'a_medida', '{"resumen":1,"reportes":2,"accesos":2}') $$, 'P0001', 'rol_invalido', 'a_medida no admite accesos en 2');
select lives_ok($$ select public.admin_acceso_poner('marisol@misan.test', 'a_medida', '{"resumen":1,"reportes":2,"accesos":1}') $$, 'a_medida con permisos');
select is((select f->'permisos' from jsonb_array_elements(public.admin_accesos()->'filas') f where f->>'persona_id' = pg_temp.p(6)::text),
  '{"resumen":1,"personas":0,"avisos":0,"reportes":2,"bitacora":0,"accesos":1}'::jsonb, 'Las secciones que faltan quedan en 0');
select is((select f->>'persona_id' from jsonb_array_elements(public.admin_accesos()->'filas') f where f->>'persona_id' = pg_temp.p(6)::text), pg_temp.p(6)::text, 'Marisol ya está en la lista');
select pg_temp.como(null);
reset role;
select is(pg_temp.n_bitacora('acceso_poner'), current_setting('t.bit')::int + 3, 'Cada acceso puesto queda en la bitácora (acceso_poner)');
select is((select puesto_por from public.admin_accesos where persona_id = pg_temp.p(6)), pg_temp.p(1), 'Se guarda quién puso el acceso');

-- Datos viejos: un a medida con accesos en 2 (ya no se puede crear) tampoco escribe: solo un dueño.
select pg_temp.como(null);
reset role;
update public.admin_permisos set nivel = 2 where persona_id = pg_temp.p(5) and seccion = 'accesos';
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ select public.admin_acceso_poner('analucia@misan.test', 'vista') $$, 'P0001', 'sin_acceso', 'Un a medida con accesos en 2 (dato viejo) no pone accesos: solo un dueño');
select throws_ok($$ select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000003') $$, 'P0001', 'sin_acceso', 'Un a medida con accesos en 2 (dato viejo) no quita accesos');
select pg_temp.como(null);
reset role;
update public.admin_permisos set nivel = 1 where persona_id = pg_temp.p(5) and seccion = 'accesos';

-- Marisol (a medida con accesos 1) no puede escribir en Accesos.
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.admin_acceso_poner('analucia@misan.test', 'dueno') $$, 'P0001', 'sin_acceso', 'Un a medida con accesos 1 no nombra dueños');
select throws_ok($$ select public.admin_acceso_poner('analucia@misan.test', 'vista') $$, 'P0001', 'sin_acceso', 'Un a medida con accesos 1 no pone accesos');
select throws_ok($$ select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000001') $$, 'P0001', 'sin_acceso', 'Un a medida con accesos 1 no quita a un dueño');
select throws_ok($$ select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000005') $$, 'P0001', 'sin_acceso', 'Un a medida con accesos 1 no quita a nadie');
select pg_temp.como(pg_temp.p(1));
select lives_ok($$ select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000005') $$, 'El dueño quita a Eddy');
select throws_ok($$ select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000005') $$, 'P0001', 'no_encontrado', 'Quitar a quien no tiene acceso');
select lives_ok($$ select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000006') $$, 'El dueño quita a Marisol');
reset role;
select is((select count(*)::int from public.admin_permisos where persona_id = pg_temp.p(6)), 0, 'Quitar un acceso también quita sus permisos a medida');
select cmp_ok(pg_temp.n_bitacora('acceso_quitar'), '=', 2, 'Cada acceso quitado queda en la bitácora (acceso_quitar)');

-- ===== 16. El último dueño =====
select pg_temp.como(pg_temp.p(1));
select throws_ok($$ select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000001') $$, 'P0001', 'ultimo_dueno', 'El último dueño no se puede quitar');
select throws_ok($$ select public.admin_acceso_poner('yokasta@misan.test', 'administrador') $$, 'P0001', 'ultimo_dueno', 'El último dueño no se puede rebajar a sí mismo');
select lives_ok($$ select public.admin_acceso_poner('analucia@misan.test', 'dueno') $$, 'El dueño nombra a otro dueño');
select lives_ok($$ select public.admin_acceso_poner('yokasta@misan.test', 'vista') $$, 'Con otro dueño, el primero sí puede rebajarse');
select pg_temp.como(pg_temp.p(4));
select throws_ok($$ select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000004') $$, 'P0001', 'ultimo_dueno', 'Ahora Ana Lucía es la última dueña y no se quita');
select lives_ok($$ select public.admin_acceso_quitar('a0000000-0000-4000-8000-000000000001') $$, 'La dueña quita a quien dejó de ser dueño');

-- ===== 17. Borrar una cuenta no toca la bitácora =====
select pg_temp.como(null);
reset role;
select lives_ok($$ delete from auth.users where id = 'a0000000-0000-4000-8000-000000000006' $$, 'Borrar la cuenta de quien dejó líneas en la bitácora no falla');
select cmp_ok(pg_temp.n_bitacora(), '>=', 10, 'Y la bitácora conserva todas sus líneas');

select * from finish();
rollback;
