-- Avisos automáticos por WhatsApp · Tarea 1 (base): vincular con código, cola `mensajes`, víspera, disparadores de pago,
-- toma por el servicio con tope diario y reintentos, estados de entrega y seguridad.
-- Personas del seed: 1 Yokasta · 2 Darío · 3 Junior · 4 Ana Lucía · 5 Eddy · 6 Marisol. Celulares +1809555000N (todos inventados).
-- San 1 «San de la oficina» (activo): fecha 21 dic cobra Junior (3 pagan 1,000). San 2 «San de Contabilidad»: se activa aquí y su
-- primera fecha pasa al 21 dic (cobra Yokasta 7,500 netos; Junior debe 1,000, Darío 1,500, Ana y Eddy 2,500).
begin;
create extension if not exists pgtap with schema extensions;
select plan(176);
-- Solo para que pgTAP pueda correr con el rol del servicio dentro de esta prueba (el rollback lo deshace).
grant usage on schema extensions to avisos_worker;
-- Quien corre la prueba tiene que poder ponerse ese rol. En Supabase «postgres» no es superusuario: como creó el rol
-- lo administra, pero no es miembro hasta dárselo (el rollback también deshace esto).
do $$ begin
  if not pg_has_role(current_user, 'avisos_worker', 'SET') then execute format('grant avisos_worker to %I', current_user); end if;
end $$;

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
create function pg_temp.como_worker() returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'avisos_worker', true);
end $f$;
create function pg_temp.como_servidor() returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('role', 'service_role')::text, true);
  perform set_config('role', 'service_role', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.tel(n int) returns text language sql as $$ select '1809555000' || n $$;
create function pg_temp.err(p text) returns text language plpgsql as $f$
begin execute p; return 'ok'; exception when others then return sqlerrm; end $f$;
-- Una consulta de una sola celda, con permisos del dueño de la base (para mirar tablas que nadie más puede leer).
create function pg_temp.q(p text) returns text language plpgsql security definer as $f$
declare r text;
begin execute p into r; return r; end $f$;
-- Pide el código como la persona n y lo manda por «WhatsApp» desde su propio celular; devuelve lo que contesta wa_recibir.
create function pg_temp.vincular(n int, p_msg text) returns jsonb language plpgsql as $f$
declare v_cod text; v_r jsonb;
begin
  perform pg_temp.como(pg_temp.p(n));
  select codigo into v_cod from public.wa_pedir_codigo();
  perform pg_temp.como_worker();
  v_r := public.wa_recibir(pg_temp.tel(n), 'Quiero recibir los avisos de MiSan. Mi código es ' || v_cod, p_msg);
  v_r := public.wa_recibir(pg_temp.tel(n), 'Sí', p_msg || '-si');
  reset role;
  return v_r;
end $f$;

-- ===== 1. Estructura y permisos =====
select has_table('public', 'avisos_config', 'Existe avisos_config');
select has_table('public', 'wa_codigos', 'Existe wa_codigos');
select has_table('public', 'wa_entrantes', 'Existe wa_entrantes');
select is((select count(*)::int from pg_tables where schemaname = 'public' and tablename in ('avisos_config', 'wa_codigos', 'wa_entrantes') and rowsecurity), 3,
  'Las tres tablas nuevas tienen RLS');
select is((select count(*)::int from unnest(array['avisos_config', 'wa_codigos', 'wa_entrantes', 'mensajes']) t,
                  unnest(array['anon', 'authenticated']) r, unnest(array['select', 'insert', 'update', 'delete', 'truncate']) pr
            where has_table_privilege(r, 'public.' || t, pr)), 0,
  'anon y authenticated no tienen ningún permiso directo sobre esas tablas ni sobre mensajes');
select is((select count(*)::int from pg_roles where rolname = 'avisos_worker' and not rolsuper and not rolbypassrls and not rolcreatedb and not rolcreaterole), 1,
  'Existe el rol avisos_worker, sin privilegios de más');
select is((select count(*)::int from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind in ('r', 'v', 'm', 'p', 'S')
              and (has_table_privilege('avisos_worker', c.oid, 'select, insert, update, delete, truncate, references, trigger')
                   or (c.relkind = 'S' and has_sequence_privilege('avisos_worker', c.oid, 'usage, select, update')))), 0,
  'avisos_worker no tiene permisos sobre ninguna tabla ni secuencia');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and has_function_privilege('avisos_worker', p.oid, 'execute')
              and p.proname not in ('wa_recibir', 'wa_tomar', 'wa_resultado', 'wa_entrega', 'wa_plantilla', 'wa_usuario_cambio',
                                 'wa_numero_compartido', 'wa_consumo_guardar', 'wa_tomar_idioma', 'wa_plantilla_idioma')), 0,
  'avisos_worker no ejecuta ninguna función de public fuera de las wa_ del servicio');
select is((select count(*)::int from unnest(array['public.wa_recibir(text,text,text,text)', 'public.wa_tomar(integer)', 'public.wa_resultado(bigint,boolean,text,text)',
    'public.wa_entrega(text,text,text)', 'public.wa_plantilla(text,text)']) f
            where has_function_privilege('avisos_worker', f, 'execute') and has_function_privilege('service_role', f, 'execute')
              and not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute')), 5,
  'Las cinco wa_ del servicio las ejecutan avisos_worker y service_role, y nadie más');
select is((select count(*)::int from unnest(array['public.wa_pedir_codigo()', 'public.wa_estado()', 'public.wa_quitar()']) f
            where has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute')
              and not has_function_privilege('avisos_worker', f, 'execute')), 3,
  'Las tres wa_ de la app las ejecuta authenticated, y ni anon ni el servicio');
select ok(not has_function_privilege('authenticated', 'public.encolar_avisos_vispera(date)', 'execute')
      and not has_function_privilege('anon', 'public.encolar_avisos_vispera(date)', 'execute')
      and not has_function_privilege('avisos_worker', 'public.encolar_avisos_vispera(date)', 'execute')
      and not has_function_privilege('service_role', 'public.encolar_avisos_vispera(date)', 'execute'),
  'encolar_avisos_vispera es solo de la programación de la base');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
              and (p.proname like 'wa\_%' or p.proname like 'encolar\_%' or p.proname like 'trg\_wa\_%')
              and (not p.prosecdef or p.proconfig is null or not ('search_path=""' = any (p.proconfig)))), 0,
  'Todas las funciones nuevas son security definer con search_path vacío');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
              and (p.proname like 'wa\_%' or p.proname like 'encolar\_%' or p.proname like 'trg\_wa\_%')
              and has_function_privilege('anon', p.oid, 'execute')), 0,
  'Ninguna función nueva la ejecuta anon');
select is((select count(*)::int from information_schema.columns where table_schema = 'public' and table_name = 'mensajes'
            and column_name in ('clave', 'tomado_en', 'wa_mensaje_id', 'entrega', 'entrega_en')), 5,
  'mensajes tiene las columnas nuevas');
select ok(exists (select 1 from pg_indexes where schemaname = 'public' and tablename = 'mensajes' and indexdef ilike '%unique%(clave)%'),
  'mensajes tiene la clave única de no duplicado');
select has_column('public', 'personas_privado', 'wa_permiso_en', 'personas_privado guarda la fecha del permiso');
select is((select count(*)::int from public.topes_limites where tipo = 'codigos_wa'), 1, 'Hay un tope diario de códigos');
select is((select valor from public.avisos_config where clave = 'wa_tope_diario'), '150', 'El tope diario de avisos es 150');
select ok((select valor::date from public.avisos_config where clave = 'wa_gratis_hasta') > date '2026-12-14', 'Hay una fecha de gratis para el piloto');

-- ===== 2. Sin número configurado nada está disponible =====
select pg_temp.como(pg_temp.p(1));
select is(public.wa_estado(), '{"disponible":false,"vinculado":false,"esperando_confirmacion":false,"termina_en":null,"desde":null,"celular_validado":true,"numero":null}'::jsonb, 'Sin número público: no disponible');
select throws_ok($$ select * from public.wa_pedir_codigo() $$, 'P0001', 'avisos_no_disponibles', 'Sin número público: avisos_no_disponibles');
select pg_temp.como(null);
select ok(pg_temp.err($$ select * from public.wa_pedir_codigo() $$) like 'permission denied%', 'Sin sesión no se pide código');
select ok(pg_temp.err($$ select public.wa_estado() $$) like 'permission denied%', 'Sin sesión no se pregunta el estado');
select pg_temp.como(pg_temp.p(1));
select ok(pg_temp.err($$ select * from public.avisos_config $$) like 'permission denied%', 'La app no lee avisos_config');
select ok(pg_temp.err($$ select * from public.wa_codigos $$) like 'permission denied%', 'La app no lee wa_codigos');
select ok(pg_temp.err($$ select public.wa_recibir('18095550001', 'baja', 'x') $$) like 'permission denied%', 'La app no llama wa_recibir');
select ok(pg_temp.err($$ select * from public.wa_tomar(5) $$) like 'permission denied%', 'La app no llama wa_tomar');

reset role;
insert into public.avisos_config (clave, valor) values ('wa_numero_publico', '+1 (809) 555-9999') on conflict (clave) do update set valor = excluded.valor;
update public.avisos_config set valor = '2099-01-01' where clave = 'wa_gratis_hasta';

-- ===== 3. Pedir código =====
select pg_temp.como(pg_temp.p(1));
select is(public.wa_estado(), '{"disponible":true,"vinculado":false,"esperando_confirmacion":false,"termina_en":null,"desde":null,"celular_validado":true,"numero":"18095559999"}'::jsonb, 'Con número público: disponible y sin vincular');
select set_config('t.c1', (select codigo from public.wa_pedir_codigo()), true);
select ok(current_setting('t.c1') ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$', 'El código son 6 caracteres sin letras confusas');
select is((select numero from public.wa_pedir_codigo()), '18095559999', 'El número público sale solo con dígitos');
select ok((select vence from public.wa_pedir_codigo()) between now() + interval '29 minutes' and now() + interval '31 minutes', 'El código vale 30 minutos');
reset role;
select is(pg_temp.q($$ select count(*) from public.wa_codigos where persona_id = 'a0000000-0000-4000-8000-000000000001' $$), '1', 'Solo hay un código vigente por persona');
select is(pg_temp.q($$ select count(*) from public.wa_codigos where codigo_hash = '$$ || current_setting('t.c1') || $$' $$), '0', 'El código no se guarda tal cual (solo su huella)');
select pg_temp.como(pg_temp.p(1));
select set_config('t.c1', (select codigo from public.wa_pedir_codigo()), true);
select pg_temp.como_worker();
select is(public.wa_recibir('18095550001', 'Quiero recibir los avisos de MiSan. Mi código es ' || current_setting('t.c1'), 'm-vieja') ->> 'accion', 'por_confirmar',
  'El último código pedido sirve, pero pide confirmar');
select is(public.wa_recibir('18095550001', 'SÍ', 'm-vieja-si') ->> 'accion', 'vinculado', 'Con el SÍ queda vinculada');

-- ===== 4. Vincular =====
select pg_temp.como(pg_temp.p(1));
select is(public.wa_estado() ->> 'vinculado', 'true', 'Tras vincular: vinculado');
select is(public.wa_estado() ->> 'termina_en', '0001', 'Solo muestra las cuatro últimas cifras');
select ok((public.wa_estado() ->> 'desde') is not null, 'Dice desde cuándo');
select ok(position('1809555000' in public.wa_estado()::text) = 0, 'wa_estado no suelta el teléfono completo');
reset role;
select is(pg_temp.q($$ select 'whatsapp' = any (canales::text[]) from public.ajustes_avisos where persona_id = 'a0000000-0000-4000-8000-000000000001' $$), 'true',
  'Vincular añade whatsapp a sus canales');
select is(pg_temp.q($$ select (wa_permiso_en is not null and telefono = '+18095550001' and telefono_validado_en is not null) from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000001' $$), 'true',
  'Vincular anota el permiso y deja el celular validado');
select is(pg_temp.q($$ select count(*) from public.wa_codigos where persona_id = 'a0000000-0000-4000-8000-000000000001' $$), '0', 'El código se gasta al usarlo');

-- respuesta exacta al vincular (persona 2)
select is((select pg_temp.vincular(2, 'm-2')), '{"accion":"vinculado","responder":"Listo, Darío. Desde ahora MiSan te avisa por aquí. Para dejar de recibir avisos escribe BAJA."}'::jsonb,
  'Al vincular responde con el texto acordado');
select pg_temp.como_worker();
select is(public.wa_recibir('18095550002', 'Quiero recibir los avisos de MiSan. Mi código es XXXXXX', 'm-2'), '{"accion":"nada","responder":null}'::jsonb,
  'El mismo webhook repetido no vincula ni responde otra vez');
select is(pg_temp.q($$ select count(*) from public.wa_entrantes where mensaje_id = 'm-2' $$), '1', 'El mensaje repetido se anotó una sola vez');
select pg_temp.como(pg_temp.p(2));
select set_config('t.c2', (select codigo from public.wa_pedir_codigo()), true);
select pg_temp.como_worker();
select is(public.wa_recibir('18095550002', 'mi codigo es ' || current_setting('t.c2'), 'm-2b') ->> 'accion', 'por_confirmar', 'Un código vigente pide confirmación');
select is(public.wa_recibir('18095550002', 'si', 'm-2s') ->> 'accion', 'vinculado', 'El SÍ (en minúsculas y sin acento) conecta');
select is(public.wa_recibir('18095550002', 'mi codigo es ' || current_setting('t.c2'), 'm-2c') ->> 'accion', 'codigo_invalido', 'Un código ya usado no sirve otra vez');

-- código vencido
select pg_temp.como(pg_temp.p(3));
select set_config('t.c3', (select codigo from public.wa_pedir_codigo()), true);
reset role;
update public.wa_codigos set vence = now() - interval '1 minute' where persona_id = pg_temp.p(3);
select pg_temp.como_worker();
select is(public.wa_recibir('18095550003', 'Mi código es ' || current_setting('t.c3'), 'm-3'),
  '{"accion":"codigo_invalido","responder":"Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo."}'::jsonb, 'Un código vencido no vincula y avisa con el texto acordado');
reset role;
select is(pg_temp.q($$ select wa_permiso_en is null from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000003' $$), 'true', 'Con el código vencido no queda vinculada');

-- código ajeno: Junior pide uno y Ana Lucía lo manda desde SU celular
select pg_temp.como(pg_temp.p(3));
select set_config('t.c3', (select codigo from public.wa_pedir_codigo()), true);
select pg_temp.como_worker();
select is(public.wa_recibir('18095550004', 'Mi código es ' || current_setting('t.c3'), 'm-4a'),
  '{"accion":"codigo_invalido","responder":"Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo."}'::jsonb,
  'Un código ajeno da la misma respuesta que uno vencido (no dice de quién era)');
reset role;
select is(pg_temp.q($$ select count(*) from public.personas_privado where wa_permiso_en is not null and persona_id in ('a0000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000004') $$), '0',
  'Con un código ajeno no se vincula ni a quien lo pidió ni a quien lo mandó');
select pg_temp.como_worker();
select is(public.wa_recibir('18095550003', 'Mi código es ' || current_setting('t.c3'), 'm-3b') ->> 'accion', 'por_confirmar', 'El código ajeno no se quemó: su dueña aún lo puede usar');
select is(public.wa_recibir('18095550003', 'Sí.', 'm-3b-si') ->> 'accion', 'vinculado', 'Y con su SÍ se vincula');

-- código desconocido, texto suelto y entradas raras
select is(public.wa_recibir('18095550004', 'mi código es ZZZZZZ', 'm-4b') ->> 'accion', 'codigo_invalido', 'Un código desconocido no sirve');
select is(public.wa_recibir('18095550004', 'hola, buenas tardes', 'm-4c'), '{"accion":"nada","responder":null}'::jsonb, 'Un saludo cualquiera no se contesta');
select is(public.wa_recibir('18095550004', repeat('ñandú ', 3000), 'm-4d') ->> 'accion', 'nada', 'Un texto enorme no rompe nada');
select is(public.wa_recibir('no es un número', 'baja', 'm-4e') ->> 'accion', 'nada', 'Un remitente que no es un teléfono se ignora');
select ok(pg_temp.err($$ select public.wa_recibir('18095550004', 'hola', null) $$) like '%dato_invalido%', 'Sin id de mensaje no hay idempotencia: se rechaza');
reset role;
select is(pg_temp.q($$ select string_agg(column_name, ',' order by ordinal_position) from information_schema.columns where table_name = 'wa_entrantes' and table_schema = 'public' $$),
  'mensaje_id,recibido,accion', 'Del texto que llega no se guarda nada: solo el id, la hora y la acción');

-- el permiso solo lo ve su dueña y la app no lo puede escribir
select pg_temp.como(pg_temp.p(2));
select is((select count(*)::int from public.personas_privado where persona_id = pg_temp.p(1)), 0, 'Nadie ve el permiso de WhatsApp de otra persona');
select is((select count(*)::int from public.personas_privado where persona_id = pg_temp.p(2) and wa_permiso_en is not null), 1, 'Cada quien ve el suyo');
select ok(pg_temp.err($$ update public.personas_privado set wa_permiso_en = now() where persona_id = 'a0000000-0000-4000-8000-000000000002' $$) like 'permission denied%',
  'La app no puede escribir el permiso: solo wa_recibir lo pone');
reset role;

-- ===== 5. BAJA y quitar =====
select pg_temp.como_worker();
select is(public.wa_recibir('18095550005', 'BAJA', 'm-5a'), '{"accion":"nada","responder":null}'::jsonb, 'BAJA de quien no vinculó no se contesta');
reset role;
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, clave)
values (pg_temp.p(2), '18095550002', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', 'baja-1'),
       (pg_temp.p(2), '18095550002', 'whatsapp', 'recordatorio_pago', '{}', 'enviado', 'baja-2');
select pg_temp.como_worker();
select is(public.wa_recibir('18095550002', '  baja. ', 'm-2d'),
  '{"accion":"baja","responder":"Listo. MiSan ya no te escribe por aquí. Puedes volver a activarlo en la app cuando quieras."}'::jsonb, 'BAJA (con mayúsculas, espacios y punto) da de baja y confirma');
reset role;
select is(pg_temp.q($$ select ('whatsapp' = any (a.canales::text[]))::text || '/' || (pp.wa_permiso_en is null)::text from public.ajustes_avisos a join public.personas_privado pp using (persona_id) where persona_id = 'a0000000-0000-4000-8000-000000000002' $$),
  'false/true', 'BAJA saca whatsapp de sus canales y borra el permiso');
select is(pg_temp.q($$ select string_agg(clave || ':' || estado::text || ':' || coalesce(error, ''), ',' order by clave) from public.mensajes where clave like 'baja-%' $$),
  'baja-1:omitido:baja,baja-2:enviado:', 'BAJA retira lo pendiente y no toca lo ya enviado');
select pg_temp.como(pg_temp.p(2));
select is(public.wa_estado() ->> 'vinculado', 'false', 'Tras BAJA la app ve «no vinculado»');
select pg_temp.como_worker();
select is(public.wa_recibir('18095550002', 'baja', 'm-2e'), '{"accion":"nada","responder":null}'::jsonb, 'Una segunda BAJA ya no tiene a quien dar de baja');
-- quitar desde la app
select pg_temp.como(pg_temp.p(3));
select public.wa_quitar();
select is(public.wa_estado() ->> 'vinculado', 'false', 'wa_quitar desvincula');
select lives_ok($$ select public.wa_quitar() $$, 'Quitar sin estar vinculada no falla');
reset role;
select is(pg_temp.q($$ select 'whatsapp' = any (canales::text[]) from public.ajustes_avisos where persona_id = 'a0000000-0000-4000-8000-000000000003' $$), 'false', 'wa_quitar saca whatsapp de los canales');
-- Darío (2) y Junior (3) vuelven a vincularse; Ana Lucía (4) y Eddy (5) no
select is((select pg_temp.vincular(2, 'm-2f') ->> 'accion'), 'vinculado', 'Se puede volver a vincular después de BAJA');
select is((select pg_temp.vincular(3, 'm-3c') ->> 'accion'), 'vinculado', 'Y después de quitar');
select is(pg_temp.q($$ select count(*) from public.personas_privado where wa_permiso_en is not null $$), '3', 'Quedan vinculadas Yokasta, Darío y Junior');

-- ===== 6. Víspera =====
update public.sanes set estado = 'activo' where id = 'b0000000-0000-4000-8000-000000000002';
update public.fechas set fecha = '2026-12-21' where id = 'd2000000-0000-4000-8000-000000000001';
delete from public.mensajes;
select is(public.encolar_avisos_vispera('2026-12-20'), 6, 'La víspera encola 6 avisos: 4 recordatorios y 2 «te toca cobrar»');
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla = 'recordatorio_pago' and persona_id = 'a0000000-0000-4000-8000-000000000002' $$), '2',
  'Dos sanes mañana: Darío recibe un recordatorio por cada san, no uno solo ni uno repetido');
select is(pg_temp.q($$ select string_agg(datos::text, ' | ' order by (datos ->> 'monto')) from public.mensajes where plantilla = 'recordatorio_pago' and persona_id = 'a0000000-0000-4000-8000-000000000002' $$),
  '{"san": "San de la oficina", "fecha": "21 dic", "monto": "RD$1,000"} | {"san": "San de Contabilidad", "fecha": "21 dic", "monto": "RD$1,500"}',
  'Los datos del recordatorio son exactamente los parámetros de la plantilla, ya formateados');
select is(pg_temp.q($$ select datos::text from public.mensajes where plantilla = 'te_toca_cobrar' and persona_id = 'a0000000-0000-4000-8000-000000000003' $$),
  '{"san": "San de la oficina", "fecha": "21 dic", "monto": "RD$2,000"}', 'te_toca_cobrar de Junior: lo que le llega, tal como lo muestra la app');
select is(pg_temp.q($$ select datos::text from public.mensajes where plantilla = 'te_toca_cobrar' and persona_id = 'a0000000-0000-4000-8000-000000000001' $$),
  '{"san": "San de Contabilidad", "fecha": "21 dic", "monto": "RD$7,500"}', 'te_toca_cobrar de Yokasta en el otro san');
select is(pg_temp.q($$ select count(*) from public.mensajes where canal = 'whatsapp' and estado = 'pendiente' and destino = '1809555000' || right(destino, 1) and san_id is not null and persona_id is not null and intentos = 0 and tomado_en is null $$),
  '6', 'Todo queda pendiente, por whatsapp, con el teléfono en dígitos, su persona y su san');
select is(public.encolar_avisos_vispera('2026-12-20'), 0, 'Correrla otra vez no duplica nada');
select is(pg_temp.q($$ select count(*) from public.mensajes $$), '6', 'Siguen 6 filas');
select is(pg_temp.q($$ select count(*) from public.mensajes where persona_id in ('a0000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000005') $$), '0',
  'Quien no vinculó su WhatsApp no recibe nada');
select is(public.encolar_avisos_vispera('2026-12-19'), 0, 'Si mañana no cae ninguna fecha, no se encola nada');

-- interruptor dia_antes apagado
delete from public.mensajes;
update public.ajustes_avisos set dia_antes = false where persona_id = pg_temp.p(2);
select is(public.encolar_avisos_vispera('2026-12-20'), 4, 'Con dia_antes apagado en Darío se encolan 4 de los 6');
select is(pg_temp.q($$ select count(*) from public.mensajes where persona_id = 'a0000000-0000-4000-8000-000000000002' $$), '0', 'Darío no recibe nada de la víspera');
update public.ajustes_avisos set dia_antes = true where persona_id = pg_temp.p(2);

-- san sin avisos activos
delete from public.mensajes;
update public.avisos_config set valor = '2000-01-01' where clave = 'wa_gratis_hasta';
select is(public.encolar_avisos_vispera('2026-12-20'), 0, 'Pasada la fecha del piloto gratis, un san sin Plus no tiene avisos');
insert into public.planes_plus (san_id, activo, desde, hasta) values ('b0000000-0000-4000-8000-000000000001', true, '2026-01-01', null);
select is(public.encolar_avisos_vispera('2026-12-20'), 3, 'Con Plus solo avisa el san que lo tiene');
select is(pg_temp.q($$ select count(distinct san_id) from public.mensajes $$), '1', 'Y es solo ese san');
delete from public.planes_plus where san_id = 'b0000000-0000-4000-8000-000000000001';
update public.avisos_config set valor = '2099-01-01' where clave = 'wa_gratis_hasta';

-- san que no está activo
delete from public.mensajes;
update public.sanes set estado = 'formando' where id = 'b0000000-0000-4000-8000-000000000002';
select is(public.encolar_avisos_vispera('2026-12-20'), 3, 'Un san que aún se está formando no avisa');
update public.sanes set estado = 'activo' where id = 'b0000000-0000-4000-8000-000000000002';

-- quien ya avisó su pago no recibe recordatorio de esa cuota (Darío en el san de la oficina)
delete from public.mensajes;
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('d1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000009', 'c1000000-0000-4000-8000-000000000007', 'cuota', 1000, 'enviado');
delete from public.mensajes where plantilla <> 'recordatorio_pago' and plantilla <> 'te_toca_cobrar';
select is(public.encolar_avisos_vispera('2026-12-20'), 5, 'Quien ya avisó su pago no recibe recordatorio de esa cuota');
select is(pg_temp.q($$ select string_agg(datos ->> 'san', ',') from public.mensajes where plantilla = 'recordatorio_pago' and persona_id = 'a0000000-0000-4000-8000-000000000002' $$),
  'San de Contabilidad', 'Darío solo recibe el del san donde aún debe');
-- cuota cubierta por otra persona: tampoco
delete from public.mensajes;
insert into public.cubiertas (id, san_id, fecha_id, deudor_miembro_id, cubre_miembro_id, cobra_miembro_id, monto)
values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000002', 'd2000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000002',
        'c2000000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 1500);
delete from public.pagos where fecha_id = 'd1000000-0000-4000-8000-000000000003';
select is(public.encolar_avisos_vispera('2026-12-20'), 5, 'Una cuota cubierta por otra persona no se recuerda');
delete from public.cubiertas;
select lives_ok($$ select public.encolar_avisos_vispera() $$, 'Sin argumentos usa el día de hoy en Santo Domingo');

-- ===== 7. Disparadores de pago =====
delete from public.mensajes;
insert into public.pagos (id, fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('e0000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000009', 'c1000000-0000-4000-8000-000000000007', 'cuota', 1000, 'enviado');
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla = 'pago_avisado' and persona_id = 'a0000000-0000-4000-8000-000000000003' and destino = '18095550003' $$), '1',
  'Al avisar un pago, quien lo debe verificar recibe pago_avisado');
select is(pg_temp.q($$ select datos::text from public.mensajes where plantilla = 'pago_avisado' $$), '{"san": "San de la oficina", "monto": "RD$1,000", "nombre": "Darío S."}',
  'pago_avisado lleva exactamente nombre, monto y san');
update public.ajustes_avisos set te_envian_cuota = false where persona_id = pg_temp.p(3);
insert into public.pagos (id, fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('e0000000-0000-4000-8000-000000000002', 'd1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000006', 'c1000000-0000-4000-8000-000000000007', 'cuota', 1000, 'enviado');
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla = 'pago_avisado' $$), '1', 'Con te_envian_cuota apagado no se avisa el pago');
update public.ajustes_avisos set te_envian_cuota = true where persona_id = pg_temp.p(3);
-- confirmar
update public.pagos set estado = 'confirmado', revisado_por = pg_temp.p(3), revisado = now() where id = 'e0000000-0000-4000-8000-000000000001';
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla = 'pago_confirmado' and persona_id = 'a0000000-0000-4000-8000-000000000002' and destino = '18095550002' $$), '1',
  'Al confirmar, quien pagó recibe pago_confirmado');
select is(pg_temp.q($$ select datos::text from public.mensajes where plantilla = 'pago_confirmado' $$), '{"san": "San de la oficina", "monto": "RD$1,000", "organiza": "Junior R."}',
  'pago_confirmado lleva exactamente organiza, monto y san');
update public.pagos set nota = 'otra vez' where id = 'e0000000-0000-4000-8000-000000000001';
update public.pagos set estado = 'confirmado' where id = 'e0000000-0000-4000-8000-000000000001';
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla in ('pago_avisado', 'pago_confirmado') $$), '2',
  'Tocar el pago sin cambiar su estado no repite el aviso');
update public.ajustes_avisos set confirman_pago = false where persona_id = pg_temp.p(1);
update public.pagos set estado = 'confirmado', revisado_por = pg_temp.p(3), revisado = now() where id = 'e0000000-0000-4000-8000-000000000002';
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla = 'pago_confirmado' $$), '1', 'Con confirman_pago apagado no se avisa la confirmación');
update public.ajustes_avisos set confirman_pago = true where persona_id = pg_temp.p(1);
-- quien se confirma a sí misma, y pagos que no son cuotas
insert into public.pagos (id, fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, revisado_por, revisado)
values ('e0000000-0000-4000-8000-000000000003', 'd1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000006', 'c1000000-0000-4000-8000-000000000009', 'cuota', 1000, 'confirmado', pg_temp.p(1), now());
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla = 'pago_confirmado' $$), '1', 'Quien se confirma su propio pago no se avisa a sí misma');
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('d1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000009', 'c1000000-0000-4000-8000-000000000007', 'traspaso', 500, 'enviado');
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla = 'pago_avisado' $$), '1', 'Un traspaso no es una cuota: no genera aviso');
-- quien no vinculó
update public.personas_privado set wa_permiso_en = null where persona_id = pg_temp.p(3);
delete from public.mensajes;
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('d1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000009', 'c1000000-0000-4000-8000-000000000007', 'cuota', 700, 'enviado');
select is(pg_temp.q($$ select count(*) from public.mensajes where persona_id = 'a0000000-0000-4000-8000-000000000003' $$), '0', 'Sin permiso de WhatsApp vigente no se encola nada');
update public.personas_privado set wa_permiso_en = now() where persona_id = pg_temp.p(3);
-- un fallo al encolar nunca frena el pago
alter table public.mensajes add constraint t_rompe check (plantilla <> 'pago_avisado');
select lives_ok($$ insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
  values ('d1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000006', 'c1000000-0000-4000-8000-000000000007', 'cuota', 800, 'enviado') $$,
  'Si encolar falla, el pago se guarda igual');
alter table public.mensajes drop constraint t_rompe;
select is(pg_temp.q($$ select count(*) from public.pagos where monto = 800 $$), '1', 'Y el pago quedó guardado');

-- ===== 8. Toma por el servicio =====
-- (aquí se manda todo al mismo teléfono: se sube el tope por destino para probar el resto; la sección 12 lo prueba con su 6)
update public.avisos_config set valor = '1000' where clave = 'wa_tope_destino';
delete from public.mensajes;
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, san_id, estado, clave)
select pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{"fecha":"21 dic","monto":"RD$1,000","san":"San de la oficina"}', 'b0000000-0000-4000-8000-000000000001', 'pendiente', 't-' || g
  from generate_series(1, 30) g;
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, clave)
values (pg_temp.p(1), 'x@ejemplo.org', 'correo', 'recordatorio_pago', '{}', 'pendiente', 't-correo');
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(8)), 8, 'wa_tomar entrega hasta lo que se le pide');
select is((select count(*)::int from public.wa_tomar(200)), 22, 'Pidiendo de más entrega lo que quede (solo whatsapp, y sin repetir lo ya tomado)');
select is((select count(*)::int from public.wa_tomar()), 0, 'Ya no queda nada por tomar');
reset role;
select is(pg_temp.q($$ select count(*) from public.mensajes where canal = 'whatsapp' and tomado_en is not null and intentos = 1 $$), '30', 'Lo tomado queda marcado con su hora y un intento');
select is(pg_temp.q($$ select count(*) from public.mensajes where canal = 'correo' and tomado_en is null $$), '1', 'El correo no se toca');
-- entrega los campos acordados
delete from public.mensajes where canal = 'whatsapp' and clave <> 't-1';
update public.mensajes set tomado_en = null, intentos = 0 where clave = 't-1';
select pg_temp.como_worker();
select is((select to_jsonb(t) - 'id' from public.wa_tomar(1) t),
  '{"destino":"18095550001","plantilla":"recordatorio_pago","datos":{"fecha":"21 dic","monto":"RD$1,000","san":"San de la oficina"},"intentos":1}'::jsonb,
  'wa_tomar devuelve id, destino, plantilla, datos e intentos');
-- el servicio se cae a media entrega: vuelve a salir una vez
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(5)), 0, 'Recién tomado hace un momento no se vuelve a entregar');
reset role;
update public.mensajes set tomado_en = now() - interval '6 minutes' where clave = 't-1';
select pg_temp.como_worker();
select is((select intentos::int from public.wa_tomar(5)), 2, 'Si el servicio se cayó, tras 5 minutos el mensaje vuelve a salir (segundo intento)');
reset role;
update public.mensajes set tomado_en = now() - interval '6 minutes' where clave = 't-1';
select pg_temp.como_worker();
select is((select intentos::int from public.wa_tomar(5)), 3, 'Y una tercera vez');
reset role;
update public.mensajes set tomado_en = now() - interval '6 minutes' where clave = 't-1';
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(5)), 0, 'Agotados los tres intentos no vuelve a salir');
reset role;
select is(pg_temp.q($$ select estado::text from public.mensajes where clave = 't-1' $$), 'fallo', 'Quedó en fallo, no «tomado» para siempre');

-- resultado bueno e idempotente
delete from public.mensajes;
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, san_id, estado, clave)
values (pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'b0000000-0000-4000-8000-000000000001', 'pendiente', 'r-1');
select set_config('t.id', (select id::text from public.mensajes where clave = 'r-1'), true);
select pg_temp.como_worker();
select count(*) from public.wa_tomar(5);
select public.wa_resultado(current_setting('t.id')::bigint, true, 'wamid.ABC', null);
select public.wa_resultado(current_setting('t.id')::bigint, false, null, 'llegó tarde');
reset role;
select is(pg_temp.q($$ select estado::text || '/' || wa_mensaje_id || '/' || (enviado is not null)::text || '/' || coalesce(error, '-') from public.mensajes where clave = 'r-1' $$),
  'enviado/wamid.ABC/true/-', 'wa_resultado bueno marca enviado con el id de Meta, y un resultado tardío no lo deshace');

-- tres fallos seguidos
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, clave)
values (pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', 'r-2');
select set_config('t.id', (select id::text from public.mensajes where clave = 'r-2'), true);
select pg_temp.como_worker();
select count(*) from public.wa_tomar(5);
select public.wa_resultado(current_setting('t.id')::bigint, false, null, 'Meta dijo 500 para +18095550001');
reset role;
select is(pg_temp.q($$ select estado::text || '/' || intentos from public.mensajes where clave = 'r-2' $$), 'pendiente/1', 'Un fallo con intentos de sobra lo deja pendiente');
select is(pg_temp.q($$ select error from public.mensajes where clave = 'r-2' $$), 'Meta dijo 500 para •••0001', 'El error guarda el teléfono enmascarado');
update public.mensajes set tomado_en = now() - interval '6 minutes' where clave = 'r-2';
select pg_temp.como_worker();
select count(*) from public.wa_tomar(5);
select public.wa_resultado(current_setting('t.id')::bigint, false, null, 'otra vez');
reset role;
update public.mensajes set tomado_en = now() - interval '6 minutes' where clave = 'r-2';
select pg_temp.como_worker();
select count(*) from public.wa_tomar(5);
select public.wa_resultado(current_setting('t.id')::bigint, false, null, repeat('x', 1000));
reset role;
select is(pg_temp.q($$ select estado::text || '/' || intentos || '/' || char_length(error) from public.mensajes where clave = 'r-2' $$), 'fallo/3/300',
  'Al tercer fallo queda en fallo, con el error recortado a 300');
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(5)), 0, 'Un mensaje en fallo no se vuelve a entregar');

-- ===== 9. Tope diario =====
reset role;
delete from public.mensajes;
update public.avisos_config set valor = '5' where clave = 'wa_tope_diario';
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, enviado, clave)
select pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'enviado', now(), 'hoy-' || g from generate_series(1, 3) g;
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, enviado, clave)
values (pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'enviado', now() - interval '2 days', 'antes-1');
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, clave)
select pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', 'p-' || g from generate_series(1, 10) g;
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(20)), 2, 'Con 3 de 5 enviados hoy solo salen 2 más (lo de hace dos días no cuenta)');
reset role;
select is(pg_temp.q($$ select count(*) from public.mensajes where estado = 'omitido' and error = 'tope_diario' $$), '8', 'Lo que sobra queda omitido, con su motivo');
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(20)), 0, 'Al tope ya no sale nada');
reset role;
update public.avisos_config set valor = '150' where clave = 'wa_tope_diario';
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(20)), 0, 'Lo omitido por el tope no se intenta después como si fuera nuevo');
reset role;
select is(pg_temp.q($$ select count(*) from public.mensajes where estado = 'omitido' $$), '8', 'Sigue omitido');
-- lo mismo con avisos de la víspera de verdad: lo que sobra del tope no vuelve a encolarse
delete from public.mensajes;
update public.avisos_config set valor = '2' where clave = 'wa_tope_diario';
-- (Darío y Yokasta ya pagaron en el san de la oficina, así que hoy son 4 avisos)
select is(public.encolar_avisos_vispera('2026-12-20'), 4, 'La víspera deja sus 4 avisos pendientes');
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(20)), 2, 'Con tope de 2 salen solo 2');
reset role;
select is(pg_temp.q($$ select count(*) from public.mensajes where estado = 'omitido' and error = 'tope_diario' and clave like '%:2026-12-21' $$), '2', 'Los otros 2 quedan omitidos por el tope');
update public.avisos_config set valor = '150' where clave = 'wa_tope_diario';
select is(public.encolar_avisos_vispera('2026-12-20'), 0, 'Volver a correr la víspera no los encola de nuevo (siguen sus claves)');
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(20)), 0, 'Y el servicio no los intenta aunque ya haya cupo');
reset role;

-- persona que ya no tiene el permiso
delete from public.mensajes;
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, clave)
values (pg_temp.p(4), '18095550004', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', 'sin-permiso'),
       (pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', 'con-permiso');
select pg_temp.como_worker();
select is((select destino from public.wa_tomar(20)), '18095550001', 'wa_tomar solo entrega a quien tiene el permiso vigente');
reset role;
select is(pg_temp.q($$ select estado::text || ':' || error from public.mensajes where clave = 'sin-permiso' $$), 'omitido:sin_permiso', 'Lo de quien no lo tiene queda omitido con su motivo');

-- ===== 10. Entrega y plantillas =====
delete from public.mensajes;
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, enviado, wa_mensaje_id, clave)
values (pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'enviado', now(), 'wamid.E1', 'e-1');
select pg_temp.como_worker();
select public.wa_entrega('wamid.E1', 'delivered', null);
reset role;
select is(pg_temp.q($$ select entrega from public.mensajes where clave = 'e-1' $$), 'delivered', 'wa_entrega anota delivered');
select pg_temp.como_worker();
select public.wa_entrega('wamid.E1', 'read', null);
select public.wa_entrega('wamid.E1', 'delivered', null);
reset role;
select is(pg_temp.q($$ select entrega from public.mensajes where clave = 'e-1' $$), 'read', 'Un delivered tardío no le quita el read');
select pg_temp.como_worker();
select public.wa_entrega('wamid.E1', 'failed', 'Falló para +18095550001');
reset role;
select is(pg_temp.q($$ select estado::text || '/' || entrega || '/' || error from public.mensajes where clave = 'e-1' $$), 'fallo/failed/Falló para •••0001', 'failed lo marca fallo, con el teléfono enmascarado');
select pg_temp.como_worker();
select lives_ok($$ select public.wa_entrega('wamid.NOEXISTE', 'delivered', null) $$, 'Un id desconocido se ignora sin error');
select lives_ok($$ select public.wa_entrega('wamid.E1', 'inventado', null) $$, 'Un estado desconocido se ignora sin error');
select public.wa_plantilla('recordatorio_pago', 'APPROVED');
select public.wa_plantilla('recordatorio_pago', 'paused');
reset role;
select is(pg_temp.q($$ select valor from public.avisos_config where clave = 'wa_plantilla_recordatorio_pago' $$), 'paused', 'wa_plantilla guarda el estado (y lo cambia)');
select pg_temp.como_worker();
select lives_ok($$ select public.wa_plantilla('hello_world', 'approved') $$, 'Una plantilla ajena (hello_world) se ignora sin error');
select lives_ok($$ select public.wa_plantilla('pago_avisado', 'x; drop table y') $$, 'Un estado raro en una plantilla nuestra se ignora sin error');
reset role;
select is(pg_temp.q($$ select count(*) from public.avisos_config where clave in ('wa_plantilla_hello_world', 'wa_plantilla_pago_avisado') $$), '0', 'Y no guarda nada');
select pg_temp.como_worker();
select pg_temp.como_servidor();
select lives_ok($$ select public.wa_entrega('wamid.E1', 'read', null) $$, 'service_role también puede');

-- ===== 12. Tope por destino =====
reset role;
update public.avisos_config set valor = '6' where clave = 'wa_tope_destino';
select pg_temp.vincular(1, 'td-1');
delete from public.mensajes;
update public.avisos_config set valor = '150' where clave = 'wa_tope_diario';
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, enviado, clave)
select pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'enviado', now(), 'dh-' || g from generate_series(1, 3) g;
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, clave)
select pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', 'dp-' || g from generate_series(1, 4) g;
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, clave)
values (pg_temp.p(2), '18095550002', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', 'dp-otro');
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(20)), 4, 'Con 3 enviados hoy al mismo destino salen 3 más, y el de otro destino también');
reset role;
select is(pg_temp.q($$ select count(*) from public.mensajes where estado = 'omitido' and error = 'tope_destino' and destino = '18095550001' $$), '1', 'El séptimo del día al mismo destino queda omitido por tope_destino');
select is(pg_temp.q($$ select estado::text from public.mensajes where clave = 'dp-otro' $$), 'pendiente', 'El de otro destino salió (queda tomado, pendiente de resultado)');
select is(pg_temp.q($$ select valor from public.avisos_config where clave = 'wa_tope_destino' $$), '6', 'El tope por destino está en avisos_config (6)');

-- ===== 13. Palabras de baja =====
create function pg_temp.baja_de(p_w text) returns text language plpgsql as $f$
declare r jsonb;
begin
  perform pg_temp.vincular(6, 'bj-' || p_w);
  perform pg_temp.como_worker();
  r := public.wa_recibir('18095550006', p_w, 'bj-' || p_w || '-baja');
  reset role;
  return r ->> 'accion';
end $f$;
select is((select pg_temp.baja_de(w)), 'baja', 'Palabra de baja: ' || w) from unnest(array['STOP', 'parar', 'Alto!', 'CANCELAR', ' salir ', 'no más', 'No mas.']) w;
select pg_temp.como_worker();
select is(public.wa_recibir('18095550006', 'NO', 'no-sin-espera') ->> 'accion', 'nada', 'NO solo, sin nada que confirmar, no es baja ni hace nada');
reset role;

-- ===== 14. Confirmación en dos pasos =====
-- Ana Lucía (4) pide su código y lo manda desde su celular.
select pg_temp.como(pg_temp.p(4));
select set_config('t.c4', (select codigo from public.wa_pedir_codigo()), true);
select pg_temp.como_worker();
select set_config('t.r4', public.wa_recibir('18095550004', 'Mi código es ' || current_setting('t.c4'), 'cf-1')::text, true);
reset role;
select is(current_setting('t.r4')::jsonb ->> 'accion', 'por_confirmar', 'Un código válido no vincula: pide confirmar');
select is(current_setting('t.r4')::jsonb ->> 'responder',
  '¿Conectar este WhatsApp con la cuenta de MiSan de Ana Lucía Mejía (a•••@misan.test)? Toca el botón para compartir tu número y conectar. Si no ves el botón, responde SÍ. Si tú no sacaste este código en la app, responde NO.',
  'El texto trae nombre y correo enmascarado');
select ok(position('analucia@misan.test' in current_setting('t.r4')) = 0, 'Y no trae el correo completo');
select is(pg_temp.q($$ select (wa_permiso_en is null)::text from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000004' $$), 'true', 'Hasta el SÍ no hay permiso');
select is(pg_temp.q($$ select ('whatsapp' = any (canales::text[]))::text from public.ajustes_avisos where persona_id = 'a0000000-0000-4000-8000-000000000004' $$), 'false', 'Ni canal');
select pg_temp.como(pg_temp.p(4));
select is(public.wa_estado() ->> 'esperando_confirmacion', 'true', 'wa_estado dice que espera la confirmación');
select pg_temp.como_worker();
select is(public.wa_recibir('18095550005', 'SÍ', 'cf-2') ->> 'accion', 'nada', 'Un SÍ desde otro teléfono no conecta nada');
reset role;
select is(pg_temp.q($$ select (wa_permiso_en is null)::text from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000004' $$), 'true', 'Sigue sin vincular');
-- espera vencida
update public.wa_codigos set confirma_vence = now() - interval '1 second' where persona_id = pg_temp.p(4);
select pg_temp.como_worker();
select is(public.wa_recibir('18095550004', 'sí', 'cf-3') ->> 'accion', 'nada', 'Con la espera vencida el SÍ no conecta');
reset role;
select is(pg_temp.q($$ select (wa_permiso_en is null)::text from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000004' $$), 'true', 'Y no queda vinculada');
-- NO borra el código
select pg_temp.como(pg_temp.p(4));
select set_config('t.c4', (select codigo from public.wa_pedir_codigo()), true);
select pg_temp.como_worker();
select public.wa_recibir('18095550004', current_setting('t.c4'), 'cf-4');
select is(public.wa_recibir('18095550004', ' no. ', 'cf-5'), '{"accion":"cancelado","responder":"Entendido. No conectamos nada."}'::jsonb, 'NO cancela con su texto');
select is(public.wa_recibir('18095550004', 'sí', 'cf-6') ->> 'accion', 'nada', 'Un SÍ después del NO no hace nada');
select is(public.wa_recibir('18095550004', current_setting('t.c4'), 'cf-7') ->> 'accion', 'codigo_invalido', 'El código quedó borrado');
reset role;
select is(pg_temp.q($$ select count(*) from public.personas_privado where wa_permiso_en is not null and persona_id = 'a0000000-0000-4000-8000-000000000004' $$), '0', 'Ana Lucía sigue sin vincular');
-- dos cuentas esperando el mismo teléfono: ninguna se vincula
select pg_temp.como(pg_temp.p(4));
select set_config('t.c4', (select codigo from public.wa_pedir_codigo()), true);
select pg_temp.como(pg_temp.p(5));
select set_config('t.c5', (select codigo from public.wa_pedir_codigo()), true);
reset role;
update public.wa_codigos set confirma_tel = '+18095550004', confirma_vence = now() + interval '5 minutes' where persona_id in (pg_temp.p(4), pg_temp.p(5));
select pg_temp.como_worker();
select is(public.wa_recibir('18095550004', 'SI', 'cf-8'),
  '{"accion":"codigo_invalido","responder":"Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo."}'::jsonb, 'Dos esperas para el mismo teléfono: código inválido');
reset role;
select is(pg_temp.q($$ select count(*) from public.personas_privado where wa_permiso_en is not null and persona_id in ('a0000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000005') $$), '0', 'Ninguna se vinculó');
select is(pg_temp.q($$ select count(*) from public.wa_codigos where persona_id in ('a0000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000005') and confirma_tel is null $$), '2', 'Las esperas se borraron pero los códigos siguen');
select is(pg_temp.q($$ select string_agg(accion, ',' order by mensaje_id) from public.wa_entrantes where mensaje_id in ('cf-1', 'cf-5') $$), 'por_confirmar,cancelado', 'wa_entrantes acepta las acciones nuevas');

-- ===== 11. Programación =====
reset role;
create function pg_temp.hay_cron() returns boolean language plpgsql as $f$
declare r boolean;
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then return true; end if;
  execute $q$ select exists (select 1 from cron.job where jobname = 'avisos-vispera' and schedule = '0 13 * * *' and command like '%encolar_avisos_vispera%') $q$ into r;
  return r;
end $f$;
select ok(pg_temp.hay_cron(), 'Si hay pg_cron, la víspera corre a las 13:00 UTC (9:00 a. m. en RD)');

select * from finish();
rollback;
