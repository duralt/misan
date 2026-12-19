-- Panel de avisos: pausa general, vencimiento de pendientes, guardar_avisos sin tocar whatsapp, admin_avisos con ajustes,
-- admin_avisos_guardar y wa_san_resumen. Personas del seed: 1 Yokasta (dueña del back office, organiza «San de la oficina»)
-- · 2 Darío · 3 Junior (soporte) · 4 Ana Lucía (vista) · 6 Marisol (sin acceso).
begin;
create extension if not exists pgtap with schema extensions;
select plan(108);
grant usage on schema extensions to avisos_worker;
do $$ begin
  if not pg_has_role(current_user, 'avisos_worker', 'SET') then execute format('grant avisos_worker to %I', current_user); end if;
end $$;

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
create function pg_temp.como_worker() returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'avisos_worker', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.err(p text) returns text language plpgsql as $f$
begin execute p; return 'ok'; exception when others then return sqlerrm; end $f$;
create function pg_temp.q(p text) returns text language plpgsql security definer as $f$
declare r text;
begin execute p into r; return r; end $f$;

insert into public.admin_accesos (persona_id, rol, puesto_por) values
  (pg_temp.p(1), 'dueno', pg_temp.p(1)), (pg_temp.p(3), 'soporte', pg_temp.p(1)), (pg_temp.p(4), 'vista', pg_temp.p(1));
insert into public.avisos_config (clave, valor) values ('wa_numero_publico', '+1 (809) 555-9999') on conflict (clave) do update set valor = excluded.valor;
-- Yokasta (1) y Darío (2) con WhatsApp conectado (sin pasar por el código: eso ya lo prueba la 160)
update public.personas_privado set wa_permiso_en = now() where persona_id in (pg_temp.p(1), pg_temp.p(2));
update public.ajustes_avisos set canales = canales || 'whatsapp'::public.canal where persona_id in (pg_temp.p(1), pg_temp.p(2));

-- ===== Permisos de lo nuevo =====
select is((select count(*)::int from unnest(array['public.admin_avisos_guardar(text,text)', 'public.wa_san_resumen(uuid)']) f
            where has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute')
              and not has_function_privilege('service_role', f, 'execute') and not has_function_privilege('avisos_worker', f, 'execute')), 2,
  'admin_avisos_guardar y wa_san_resumen: solo authenticated');
select ok(has_function_privilege('avisos_worker', 'public.wa_tomar(integer)', 'execute') and has_function_privilege('service_role', 'public.wa_tomar(integer)', 'execute')
      and not has_function_privilege('authenticated', 'public.wa_tomar(integer)', 'execute'), 'wa_tomar sigue siendo del servicio');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('admin_avisos_guardar', 'wa_san_resumen', 'admin_avisos', 'wa_tomar', 'guardar_avisos')
              and (not p.prosecdef or p.proconfig is null or not ('search_path=""' = any (p.proconfig)))), 0, 'Todas son security definer con search_path vacío');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('admin_avisos_guardar', 'wa_san_resumen', 'admin_avisos')), 3, 'Una sola firma de cada una');

-- ===== A. Pausa general =====
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, clave)
values (pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', 'pa-1');
update public.avisos_config set valor = '1000' where clave = 'wa_tope_destino';
insert into public.avisos_config (clave, valor) values ('wa_pausado', 'si') on conflict (clave) do update set valor = excluded.valor;
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(20)), 0, 'En pausa wa_tomar no entrega nada');
reset role;
select is(pg_temp.q($$ select estado::text || '/' || intentos || '/' || (tomado_en is null)::text || '/' || coalesce(error, '-') from public.mensajes where clave = 'pa-1' $$), 'pendiente/0/true/-',
  'En pausa nada queda tomado, omitido ni contado');
select is(public.encolar_avisos_vispera('2026-12-20'), 2, 'La víspera sigue encolando en pausa (2 avisos)');
select is(pg_temp.q($$ select count(*) from public.mensajes where clave like '%:2026-12-21' and estado = 'pendiente' $$), '2', 'Y quedan pendientes');
update public.avisos_config set valor = 'no' where clave = 'wa_pausado';
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(20)), 3, 'Al reanudar sale todo lo pendiente');
reset role;
delete from public.avisos_config where clave = 'wa_pausado';

-- ===== B. Vencimiento (18 horas) =====
delete from public.mensajes;
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, creado, clave) values
  (pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', now() - interval '19 hours', 'v-1'),
  (pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', now() - interval '17 hours', 'v-2'),
  (pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', now() - interval '19 hours', 'v-3');
update public.mensajes set tomado_en = now() - interval '1 minute', intentos = 1 where clave = 'v-3';
update public.avisos_config set valor = 'si' where clave = 'wa_pausado' ;
insert into public.avisos_config (clave, valor) values ('wa_pausado', 'si') on conflict (clave) do update set valor = 'si';
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(20)), 0, 'En pausa no sale nada');
reset role;
select is(pg_temp.q($$ select string_agg(clave || ':' || estado::text || ':' || coalesce(error, '-'), ',' order by clave) from public.mensajes $$),
  'v-1:omitido:vencido,v-2:pendiente:-,v-3:pendiente:-', 'En pausa, el de 19 horas queda vencido; el de 17 y el que está en manos del servicio no');
update public.avisos_config set valor = 'no' where clave = 'wa_pausado';
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, creado, clave)
values (pg_temp.p(1), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', now() - interval '19 hours', 'v-4');
select pg_temp.como_worker();
select is((select count(*)::int from public.wa_tomar(20)), 1, 'Sin pausa sale el de 17 horas');
reset role;
select is(pg_temp.q($$ select estado::text || ':' || coalesce(error, '-') from public.mensajes where clave = 'v-4' $$), 'omitido:vencido', 'Sin pausa, el de 19 horas también queda vencido');

-- ===== C. guardar_avisos no administra whatsapp =====
select pg_temp.como(pg_temp.p(1));
select lives_ok($$ select public.guardar_avisos('{notificacion}'::public.canal[], '{"confirman_pago": false}') $$, 'Guardar sin whatsapp en el input no falla');
reset role;
select is(pg_temp.q($$ select ('whatsapp' = any (canales::text[]))::text || '/' || confirman_pago::text from public.ajustes_avisos where persona_id = 'a0000000-0000-4000-8000-000000000001' $$),
  'true/false', 'Quien lo tiene conectado lo conserva aunque el input no lo traiga (y el resto sí se guarda)');
select pg_temp.como(pg_temp.p(1));
select lives_ok($$ select public.guardar_avisos('{notificacion,whatsapp}'::public.canal[], '{}') $$, 'Con whatsapp en el input, sin Plus, no pide Plus');
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.guardar_avisos('{notificacion,whatsapp}'::public.canal[], '{}') $$, 'Marisol (sin Plus) tampoco');
reset role;
select is(pg_temp.q($$ select ('whatsapp' = any (canales::text[]))::text from public.ajustes_avisos where persona_id = 'a0000000-0000-4000-8000-000000000006' $$), 'false',
  'Quien no lo tiene conectado no lo gana con el input');
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.guardar_avisos('{sms}'::public.canal[], '{}') $$, 'P0001', 'WhatsApp y SMS son de MiSan Plus', 'SMS sigue pidiendo Plus');
select lives_ok($$ select public.guardar_avisos('{notificacion,correo}'::public.canal[], '{"dia_antes": false}') $$, 'Lo demás sigue igual');
reset role;
select is(pg_temp.q($$ select array_to_string(canales, ',') || '/' || dia_antes::text from public.ajustes_avisos where persona_id = 'a0000000-0000-4000-8000-000000000006' $$), 'notificacion,correo/false', 'Se guardó lo demás');

-- ===== D. admin_avisos: ajustes.whatsapp =====
delete from public.mensajes;
update auth.users set email = 'normal6@ejemplo.org' where id = pg_temp.p(6);  -- las cuentas @misan.test no cuentan en las últimas 24 horas
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, creado, clave) values
  (pg_temp.p(6), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'enviado', now(), 'h-1'),
  (pg_temp.p(6), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', now(), 'h-2'),
  (pg_temp.p(6), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', now(), 'h-3'),
  (pg_temp.p(6), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'omitido', now(), 'h-4'),
  (pg_temp.p(6), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'fallo', now(), 'h-5'),
  (pg_temp.p(6), '18095550001', 'whatsapp', 'recordatorio_pago', '{}', 'enviado', now() - interval '3 days', 'h-6'),
  (pg_temp.p(6), 'x@ejemplo.org', 'correo', 'recordatorio_pago', '{}', 'enviado', now(), 'h-7');
update public.avisos_config set valor = '150' where clave = 'wa_tope_diario';
update public.avisos_config set valor = '6' where clave = 'wa_tope_destino';
delete from public.avisos_config where clave = 'wa_pausado';
insert into public.avisos_config (clave, valor) values ('wa_plantilla_recordatorio_pago', 'approved') on conflict (clave) do update set valor = excluded.valor;
select pg_temp.como(pg_temp.p(1));
select is((public.admin_avisos() -> 'ajustes' -> 'whatsapp') - 'ultimas_24h' - 'omitidos_motivos' - 'san_mayor' - 'sanes_sin_plus' - 'pausado_desde' - 'pausado_por', '{"whatsapp":{"pausado":false,"numero_publico":"18095559999","tope_diario":150,"tope_destino":6,"gratis_hasta":"2027-06-14",
  "plantillas":[{"nombre":"recordatorio_pago","estado":"approved"},{"nombre":"te_toca_cobrar","estado":null},{"nombre":"pago_confirmado","estado":null},{"nombre":"pago_avisado","estado":null},{"nombre":"pago_avisado_org","estado":null}],
  "vinculados":2}}'::jsonb -> 'whatsapp', 'ajustes.whatsapp tiene la forma acordada (sin lo que se prueba aparte)');
select is(public.admin_avisos() -> 'ajustes' -> 'whatsapp' -> 'ultimas_24h', '{"enviados":1,"pendientes":2,"omitidos":1,"fallidos":1}'::jsonb, 'ajustes.whatsapp: últimas 24 horas');
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(public.admin_avisos()) k), 'ajustes,por_canal,ultimos_fallos', 'admin_avisos conserva sus claves');
reset role;
insert into public.avisos_config (clave, valor) values ('wa_pausado', 'si') on conflict (clave) do update set valor = 'si';
delete from public.avisos_config where clave in ('wa_numero_publico', 'wa_gratis_hasta');
select pg_temp.como(pg_temp.p(1));
select is(public.admin_avisos() #> '{ajustes,whatsapp}' ->> 'pausado', 'true', 'Con pausa dice pausado');
select ok((public.admin_avisos() #> '{ajustes,whatsapp}') @> '{"numero_publico":null,"gratis_hasta":null}'::jsonb, 'Sin número ni fecha salen nulos');
select is(pg_temp.err($$ select public.admin_avisos() $$), 'ok', 'La dueña la ve');
select pg_temp.como(pg_temp.p(3));
select is(pg_temp.err($$ select public.admin_avisos() $$), 'sin_acceso', 'Soporte no');
reset role;
delete from public.avisos_config where clave = 'wa_pausado';
insert into public.avisos_config (clave, valor) values ('wa_numero_publico', '18095559999'), ('wa_gratis_hasta', '2027-06-14');

-- ===== E. admin_avisos_guardar =====
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_pausado', 'si') $$), 'ok', 'wa_pausado = si');
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_pausado', 'no') $$), 'ok', 'wa_pausado = no');
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_numero_publico', '18095550123') $$), 'ok', 'wa_numero_publico bueno');
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_tope_diario', '300') $$), 'ok', 'wa_tope_diario bueno');
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_tope_destino', '7') $$), 'ok', 'wa_tope_destino bueno');
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_gratis_hasta', '2027-12-31') $$), 'ok', 'wa_gratis_hasta bueno');
reset role;
select is(pg_temp.q($$ select string_agg(clave || '=' || valor, ',' order by clave) from public.avisos_config where clave in ('wa_pausado', 'wa_numero_publico', 'wa_tope_diario', 'wa_tope_destino', 'wa_gratis_hasta') $$),
  'wa_gratis_hasta=2027-12-31,wa_numero_publico=18095550123,wa_pausado=no,wa_tope_destino=7,wa_tope_diario=300', 'Los valores quedaron guardados');
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_numero_publico', '') $$), 'ok', 'Cadena vacía quita el número');
reset role;
select is(pg_temp.q($$ select count(*) from public.avisos_config where clave = 'wa_numero_publico' $$), '0', 'Y ya no hay número');
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err(format($$ select public.admin_avisos_guardar(%L, %L) $$, c, v)), 'dato_invalido', 'Inválido: ' || c || ' = ' || coalesce(v, 'nulo'))
  from (values ('wa_pausado', 'quizá'), ('wa_pausado', ''), ('wa_numero_publico', '0809555123'), ('wa_numero_publico', '1809555'), ('wa_numero_publico', '+18095550123'),
               ('wa_numero_publico', '1809555012345678'), ('wa_numero_publico', 'abcdefghij'), ('wa_tope_diario', '0'), ('wa_tope_diario', '2001'), ('wa_tope_diario', 'abc'),
               ('wa_tope_diario', '1.5'), ('wa_tope_destino', '0'), ('wa_gratis_hasta', '2027-13-45'), ('wa_gratis_hasta', 'mañana'),
               ('wa_gratis_hasta', ''), ('wa_plantilla_pago_avisado', 'approved'), ('otra_clave', 'x'), (null, 'x')) as t(c, v);
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_pausado', null) $$), 'dato_invalido', 'Valor nulo: inválido');
select pg_temp.como(pg_temp.p(1), 'aal1');
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_pausado', 'si') $$), 'falta_segundo_paso', 'Sin segundo paso no guarda');
select pg_temp.como(pg_temp.p(4));
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_pausado', 'si') $$), 'sin_acceso', 'Vista (nivel 1) no guarda');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_pausado', 'si') $$), 'sin_acceso', 'Sin acceso al back office no guarda');
select pg_temp.como(null);
select ok(pg_temp.err($$ select public.admin_avisos_guardar('wa_pausado', 'si') $$) like 'permission denied%', 'Anónimo no llama');
reset role;
select is(pg_temp.q($$ select valor from public.avisos_config where clave = 'wa_pausado' $$), 'no', 'Lo rechazado no cambió nada');
select is(pg_temp.q($$ select count(*) from public.bitacora_admin where accion = 'avisos_guardar' $$), '7', 'Quedó en la bitácora cada cambio bueno (7)');
select is(pg_temp.q($$ select datos::text from public.bitacora_admin where accion = 'avisos_guardar' and objetivo = 'wa_tope_diario' $$), '{"antes": "150", "despues": "300"}', 'La bitácora guarda antes y después');
select is(pg_temp.q($$ select seccion from public.bitacora_admin where accion = 'avisos_guardar' and objetivo = 'wa_pausado' limit 1 $$), 'avisos', 'En la sección avisos');

-- ===== E2. Tope por destino hasta 100 y admin_avisos_guardar_varios =====
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_tope_destino', '21') $$), 'ok', 'wa_tope_destino = 21 ya se guarda');
select is(pg_temp.err($$ select public.admin_avisos_guardar('wa_tope_destino', '100') $$), 'ok', 'wa_tope_destino = 100 se guarda (el máximo)');
reset role;
select is(pg_temp.q($$ select valor from public.avisos_config where clave = 'wa_tope_destino' $$), '100', 'Y queda en 100');
select is(pg_temp.q($$ select public.wa_tope_destino()::text $$), '100', 'wa_tope_destino() lo lee sin recortar');
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err(format($$ select public.admin_avisos_guardar('wa_tope_destino', %L) $$, v)), 'dato_invalido', 'wa_tope_destino inválido: ' || v)
  from (values ('101'), ('0'), ('1000'), ('abc')) as t(v);
reset role;
select is(pg_temp.q($$ select valor from public.avisos_config where clave = 'wa_tope_destino' $$), '100', 'Lo inválido no movió el tope');

-- varios: todo o nada
create temp table ref_antes as select
  (select string_agg(clave || '=' || valor, ',' order by clave) from public.avisos_config) as config,
  (select count(*)::int from public.bitacora_admin where accion = 'avisos_guardar') as bitacora;
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err($$ select public.admin_avisos_guardar_varios('{"wa_tope_diario":"300","wa_tope_destino":"40","wa_numero_publico":"18095550100"}') $$), 'ok', 'varios: guarda tres ajustes juntos');
reset role;
select is(pg_temp.q($$ select string_agg(clave || '=' || valor, ',' order by clave) from public.avisos_config where clave in ('wa_tope_diario', 'wa_tope_destino', 'wa_numero_publico') $$),
  'wa_numero_publico=18095550100,wa_tope_destino=40,wa_tope_diario=300', 'varios: los tres quedaron guardados');
select is(pg_temp.q($$ select (select count(*) from public.bitacora_admin where accion = 'avisos_guardar') - (select bitacora from ref_antes) $$), '3', 'varios: tres filas nuevas en la bitácora');
select is(pg_temp.q($$ select string_agg(objetivo, ',' order by objetivo) from (select objetivo from public.bitacora_admin where accion = 'avisos_guardar' order by id desc limit 3) x $$),
  'wa_numero_publico,wa_tope_destino,wa_tope_diario', 'varios: cada cambio anotado por separado');
drop table ref_antes;
create temp table ref_antes as select
  (select string_agg(clave || '=' || valor, ',' order by clave) from public.avisos_config) as config,
  (select count(*)::int from public.bitacora_admin where accion = 'avisos_guardar') as bitacora;
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err($$ select public.admin_avisos_guardar_varios('{"wa_pausado":"si","wa_tope_diario":"500","wa_tope_destino":"101"}') $$), 'dato_invalido', 'varios: con un valor inválido entre válidos, falla');
reset role;
select is(pg_temp.q($$ select string_agg(clave || '=' || valor, ',' order by clave) from public.avisos_config $$), (select config from ref_antes), 'varios: no cambió ningún ajuste');
select is(pg_temp.q($$ select count(*) from public.bitacora_admin where accion = 'avisos_guardar' $$), (select bitacora::text from ref_antes), 'varios: ni anotó nada en la bitácora');
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err(format($$ select public.admin_avisos_guardar_varios(%L::jsonb) $$, v)), 'dato_invalido', 'varios inválido: ' || v)
  from (values ('{}'), ('null'), ('[{"wa_tope_diario":"300"}]'), ('{"wa_tope_diario":300}'), ('{"wa_pausado":true}'), ('{"wa_tope_diario":null}'), ('{"otra_clave":"x"}'),
               ('{"wa_pausado":"si","otra_clave":"x"}'), ('"wa_pausado"'),
               ('{"a":"1","b":"1","c":"1","d":"1","e":"1","f":"1","g":"1","h":"1","i":"1"}')) as t(v);
select is(pg_temp.err($$ select public.admin_avisos_guardar_varios(null) $$), 'dato_invalido', 'varios inválido: nulo de SQL');
select pg_temp.como(pg_temp.p(1), 'aal1');
select is(pg_temp.err($$ select public.admin_avisos_guardar_varios('{"wa_pausado":"si"}') $$), 'falta_segundo_paso', 'varios: sin segundo paso no guarda');
select pg_temp.como(pg_temp.p(4));
select is(pg_temp.err($$ select public.admin_avisos_guardar_varios('{"wa_pausado":"si"}') $$), 'sin_acceso', 'varios: vista (nivel 1) no guarda');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.err($$ select public.admin_avisos_guardar_varios('{"wa_pausado":"si"}') $$), 'sin_acceso', 'varios: sin acceso al back office no guarda');
select pg_temp.como(null);
select ok(pg_temp.err($$ select public.admin_avisos_guardar_varios('{"wa_pausado":"si"}') $$) like 'permission denied%', 'varios: anónimo no la llama');
reset role;
select is(pg_temp.q($$ select string_agg(clave || '=' || valor, ',' order by clave) from public.avisos_config $$), (select config from ref_antes), 'varios: lo rechazado no cambió nada');
select ok(has_function_privilege('authenticated', 'public.admin_avisos_guardar_varios(jsonb)', 'execute') and not has_function_privilege('anon', 'public.admin_avisos_guardar_varios(jsonb)', 'execute')
      and not has_function_privilege('service_role', 'public.admin_avisos_guardar_varios(jsonb)', 'execute') and not has_function_privilege('avisos_worker', 'public.admin_avisos_guardar_varios(jsonb)', 'execute'),
  'varios: solo authenticated');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'admin_avisos_guardar_varios' and p.prosecdef and 'search_path=""' = any (p.proconfig)), 1,
  'varios: una sola firma, security definer con search_path vacío');
drop table ref_antes;

-- ===== F. wa_san_resumen =====
update public.avisos_config set valor = '18095559999' where clave = 'wa_numero_publico';
insert into public.avisos_config (clave, valor) values ('wa_numero_publico', '18095559999') on conflict (clave) do update set valor = excluded.valor;
update public.avisos_config set valor = '2099-01-01' where clave = 'wa_gratis_hasta';
delete from public.avisos_config where clave = 'wa_pausado';
select pg_temp.como(pg_temp.p(1));
select is(public.wa_san_resumen('b0000000-0000-4000-8000-000000000001'), '{"activo":true,"vinculados":2,"con_app":3}'::jsonb, 'Resumen para quien organiza');
select pg_temp.como(pg_temp.p(2));
select is(pg_temp.err($$ select public.wa_san_resumen('b0000000-0000-4000-8000-000000000001') $$), 'sin_acceso', 'Un miembro que no organiza no lo ve');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.err($$ select public.wa_san_resumen('b0000000-0000-4000-8000-000000000001') $$), 'sin_acceso', 'Alguien de fuera tampoco');
select is(pg_temp.err($$ select public.wa_san_resumen('00000000-0000-4000-8000-000000000000') $$), 'sin_acceso', 'Un san que no existe da lo mismo');
select pg_temp.como(null);
select ok(pg_temp.err($$ select public.wa_san_resumen('b0000000-0000-4000-8000-000000000001') $$) like 'permission denied%', 'Sin sesión no se llama');
reset role;
insert into public.avisos_config (clave, valor) values ('wa_pausado', 'si') on conflict (clave) do update set valor = excluded.valor;
select pg_temp.como(pg_temp.p(1));
select is(public.wa_san_resumen('b0000000-0000-4000-8000-000000000001') ->> 'activo', 'false', 'En pausa no está activo');
reset role;
delete from public.avisos_config where clave = 'wa_pausado';
update public.avisos_config set valor = '2000-01-01' where clave = 'wa_gratis_hasta';
select pg_temp.como(pg_temp.p(1));
select is(public.wa_san_resumen('b0000000-0000-4000-8000-000000000001') ->> 'activo', 'false', 'Pasado el piloto y sin Plus no está activo');
reset role;
insert into public.planes_plus (san_id, activo, desde) values ('b0000000-0000-4000-8000-000000000001', true, '2026-01-01');
select pg_temp.como(pg_temp.p(1));
select is(public.wa_san_resumen('b0000000-0000-4000-8000-000000000001') ->> 'activo', 'true', 'Con Plus sí');
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(public.wa_san_resumen('b0000000-0000-4000-8000-000000000001')) k), 'activo,con_app,vinculados', 'Solo cifras: sin nombres ni teléfonos');
reset role;
delete from public.avisos_config where clave = 'wa_numero_publico';
select pg_temp.como(pg_temp.p(1));
select is(public.wa_san_resumen('b0000000-0000-4000-8000-000000000001') ->> 'activo', 'false', 'Sin número público no está activo');

select * from finish();
rollback;
