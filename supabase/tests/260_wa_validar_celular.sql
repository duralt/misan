-- 0.38.1: conectar y validar el celular en un solo paso (botón de compartir número), «validar», wa_estado con
-- celular_validado y consumo de WhatsApp en el panel.
-- Personas del seed: 1 Yokasta · 2 Darío · 3 Junior · 4 Ana Lucía · 5 Eddy · 6 Marisol. Celulares +1809555000N,
-- BSUID DO.PRUEBA000N y los demás números: todo inventado.
begin;
create extension if not exists pgtap with schema extensions;
select plan(154);
grant usage on schema extensions to avisos_worker;
do $$ begin
  if not pg_has_role(current_user, 'avisos_worker', 'SET') then execute format('grant avisos_worker to %I', current_user); end if;
end $$;

create function pg_temp.como(p uuid, p_aal text default 'aal2') returns void language plpgsql as $f$
begin
  if p is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
  else
    perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', p_aal)::text, true);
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
-- Pide el código como la persona n y lo deja en t.c<n>
create function pg_temp.codigo(n int) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.como(pg_temp.p(n));
  select codigo into v from public.wa_pedir_codigo();
  perform set_config('t.c' || n, v, true);
  reset role;
  return v;
end $f$;
-- Texto que llega por WhatsApp (como el servicio)
create function pg_temp.llega(p_wa text, p_texto text, p_id text, p_usr text) returns jsonb language plpgsql as $f$
declare r jsonb;
begin
  perform pg_temp.como_worker();
  r := public.wa_recibir(p_wa, p_texto, p_id, p_usr);
  reset role;
  return r;
end $f$;
-- Número compartido con el botón (como el servicio)
create function pg_temp.comparte(p_wa text, p_usr text, p_tel text, p_id text) returns jsonb language plpgsql as $f$
declare r jsonb;
begin
  perform pg_temp.como_worker();
  r := public.wa_numero_compartido(p_wa, p_usr, p_tel, p_id);
  reset role;
  return r;
end $f$;
create function pg_temp.guarda(p_dias jsonb, p_estado jsonb) returns text language plpgsql as $f$
declare r text;
begin
  perform pg_temp.como_worker();
  r := pg_temp.err(format('select public.wa_consumo_guardar(%L::jsonb, %L::jsonb)', p_dias, p_estado));
  reset role;
  return r;
end $f$;
-- teléfono | validado | BSUID | por BSUID | permiso
create function pg_temp.fila(n int) returns text language sql security definer as $$
  select coalesce(telefono, '-') || '|' || (telefono_validado_en is not null) || '|' || coalesce(wa_usuario, '-') || '|' || wa_por_usuario || '|' || (wa_permiso_en is not null)
    from public.personas_privado where persona_id = pg_temp.p(n)
$$;
create function pg_temp.estado(n int) returns jsonb language plpgsql as $f$
declare r jsonb;
begin
  perform pg_temp.como(pg_temp.p(n));
  r := public.wa_estado();
  reset role;
  return r;
end $f$;
create function pg_temp.consumo(n int) returns jsonb language plpgsql as $f$
declare r jsonb;
begin
  perform pg_temp.como(pg_temp.p(n));
  r := public.admin_wa_consumo();
  reset role;
  return r;
end $f$;
create function pg_temp.avisos_app(n int) returns int language sql security definer as $$
  select count(*)::int from public.notificaciones where persona_id = pg_temp.p(n) and tipo = 'whatsapp_conectado'
$$;

insert into public.avisos_config (clave, valor) values ('wa_numero_publico', '+1 (809) 555-9999') on conflict (clave) do update set valor = excluded.valor;
update public.avisos_config set valor = '2099-01-01' where clave = 'wa_gratis_hasta';
-- Ana Lucía (4) con su celular sin validar; Eddy (5) y Marisol (6) sin celular
update public.personas_privado set telefono_validado_en = null where persona_id = pg_temp.p(4);
update public.personas_privado set telefono = null, telefono_validado_en = null where persona_id in (pg_temp.p(5), pg_temp.p(6));
insert into public.admin_accesos (persona_id, rol, puesto_por) values
  (pg_temp.p(1), 'dueno', pg_temp.p(1)), (pg_temp.p(3), 'soporte', pg_temp.p(1)), (pg_temp.p(4), 'vista', pg_temp.p(1));

-- ===== 1. Estructura y permisos =====
select is(pg_get_function_identity_arguments('public.wa_numero_compartido(text,text,text,text)'::regprocedure),
  'p_wa text, p_usuario text, p_telefono text, p_mensaje_id text', 'wa_numero_compartido(p_wa, p_usuario, p_telefono, p_mensaje_id)');
select is(pg_get_function_result('public.wa_numero_compartido(text,text,text,text)'::regprocedure), 'jsonb', 'wa_numero_compartido devuelve jsonb');
select is(pg_get_function_identity_arguments('public.wa_consumo_guardar(jsonb,jsonb)'::regprocedure), 'p_dias jsonb, p_estado jsonb', 'wa_consumo_guardar(p_dias, p_estado)');
select is(pg_get_function_result('public.wa_consumo_guardar(jsonb,jsonb)'::regprocedure), 'void', 'wa_consumo_guardar no devuelve nada');
select is(pg_get_function_result('public.admin_wa_consumo()'::regprocedure), 'jsonb', 'admin_wa_consumo() devuelve jsonb');
select is((select count(*)::int from pg_proc where pronamespace = 'public'::regnamespace and proname = 'wa_recibir'), 1, 'wa_recibir sigue con una sola firma');
select is(pg_get_function_identity_arguments('public.wa_recibir(text,text,text,text)'::regprocedure), 'p_wa text, p_texto text, p_mensaje_id text, p_usuario text',
  'wa_recibir mantiene sus cuatro argumentos');
select is((select count(*)::int from unnest(array['public.wa_recibir(text,text,text,text)', 'public.wa_numero_compartido(text,text,text,text)',
                                                  'public.wa_consumo_guardar(jsonb,jsonb)']) f
            where has_function_privilege('avisos_worker', f, 'execute') and has_function_privilege('service_role', f, 'execute')
              and not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute')), 3,
  'wa_recibir, wa_numero_compartido y wa_consumo_guardar: avisos_worker y service_role, y nadie más');
select is((select count(*)::int from unnest(array['public.wa_estado()', 'public.admin_wa_consumo()']) f
            where has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute')
              and not has_function_privilege('avisos_worker', f, 'execute') and not has_function_privilege('service_role', f, 'execute')), 2,
  'wa_estado y admin_wa_consumo: solo authenticated');
select is((select count(*)::int from unnest(array['public.wa_tel_remitente(text)', 'public.wa_conectada(text,text)', 'public.wa_confirmar(text,text)',
                                                  'public.wa_validar_compartido(uuid,text,text)', 'public.wa_celular_real(uuid,text)', 'public.wa_contar_recibido()']) f,
                  unnest(array['anon', 'authenticated', 'service_role', 'avisos_worker']) r
            where has_function_privilege(r, f, 'execute')), 0, 'Las piezas internas nuevas no las ejecuta nadie de fuera');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('wa_tel_remitente', 'wa_conectada', 'wa_celular_real', 'wa_confirmar', 'wa_validar_compartido', 'wa_contar_recibido',
                              'wa_numero_compartido', 'wa_consumo_guardar', 'admin_wa_consumo', 'wa_recibir', 'wa_estado')
            and (not p.prosecdef or p.proconfig is null or not ('search_path=""' = any (p.proconfig)))), 0,
  'Las funciones nuevas y cambiadas tienen search_path vacío');
select is((select count(*)::int from pg_tables where schemaname = 'public' and tablename in ('wa_consumo_dia', 'wa_consumo_estado', 'wa_recibidos_dia') and rowsecurity), 3,
  'Las tres tablas nuevas tienen RLS');
select is((select count(*)::int from pg_policies where schemaname = 'public' and tablename in ('wa_consumo_dia', 'wa_consumo_estado', 'wa_recibidos_dia')), 0,
  'Y ninguna política');
select is((select count(*)::int from unnest(array['wa_consumo_dia', 'wa_consumo_estado', 'wa_recibidos_dia']) t,
                  unnest(array['anon', 'authenticated', 'avisos_worker']) r, unnest(array['select', 'insert', 'update', 'delete', 'truncate']) pr
            where has_table_privilege(r, 'public.' || t, pr)), 0,
  'anon, authenticated y avisos_worker no tienen permisos directos sobre las tablas nuevas');
select is(pg_temp.err($$ insert into public.wa_entrantes (mensaje_id, accion) values ('chk-1', 'pedir_numero'), ('chk-2', 'ya_validado'),
                                                                                    ('chk-3', 'numero_validado'), ('chk-4', 'numero_distinto') $$), 'ok',
  'wa_entrantes acepta las acciones nuevas');
select throws_ok($$ insert into public.wa_entrantes (mensaje_id, accion) values ('chk-5', 'otra') $$, '23514', null, 'Y sigue rechazando una acción desconocida');
select pg_temp.como(pg_temp.p(6));
select ok(pg_temp.err($$ select public.wa_numero_compartido(null, 'DO.PRUEBA0006', '18095550006', 'x') $$) like 'permission denied%',
  'La app no llama wa_numero_compartido');
select ok(pg_temp.err($$ select public.wa_consumo_guardar('[]', null) $$) like 'permission denied%', 'La app no llama wa_consumo_guardar');
select ok(pg_temp.err($$ select * from public.wa_consumo_dia $$) like 'permission denied%', 'La app no lee wa_consumo_dia');
select ok(pg_temp.err($$ select * from public.wa_recibidos_dia $$) like 'permission denied%', 'La app no lee wa_recibidos_dia');
select pg_temp.como(null);
select ok(pg_temp.err($$ select public.admin_wa_consumo() $$) like 'permission denied%', 'Sin sesión no se ve el consumo');
select ok(pg_temp.err($$ select public.wa_numero_compartido(null, 'DO.A', '1', 'x') $$) like 'permission denied%', 'Sin sesión no se llama wa_numero_compartido');
select pg_temp.como_worker();
select ok(pg_temp.err($$ select public.admin_wa_consumo() $$) like 'permission denied%', 'El servicio no lee el consumo del panel');
select ok(pg_temp.err($$ select * from public.wa_consumo_dia $$) like 'permission denied%', 'El servicio no lee wa_consumo_dia directo');
reset role;

-- ===== 1b. wa_estado: el número de MiSan para abrir el chat =====
select is(pg_temp.estado(6) ->> 'numero', '18095559999', 'Con número y sin pausa: el número de MiSan en dígitos');
insert into public.avisos_config (clave, valor) values ('wa_pausado', 'si') on conflict (clave) do update set valor = excluded.valor;
select is(pg_temp.estado(6) -> 'numero', 'null'::jsonb, 'Con los avisos en pausa: numero nulo');
delete from public.avisos_config where clave = 'wa_pausado';
delete from public.avisos_config where clave = 'wa_numero_publico';
select is(pg_temp.estado(6) -> 'numero', 'null'::jsonb, 'Sin número de MiSan: numero nulo');
insert into public.avisos_config (clave, valor) values ('wa_numero_publico', '+1 (809) 555-9999');
select is(pg_temp.estado(6) ->> 'numero', '18095559999', 'Con número otra vez: vuelve');

-- ===== 2. Consumo sin datos =====
select is(pg_temp.consumo(1) - 'recibidos' - 'por_dia' - 'mes',
  '{"enviados":0,"gratis":0,"con_costo":0,"costo":0,"moneda":null,"limite":null,"calidad":null,"actualizado":null}'::jsonb,
  'Sin datos de Meta: todo en cero y sin estado');
select is(pg_temp.consumo(1) ->> 'mes', to_char(public.hoy_rd(), 'YYYY-MM'), 'El mes es el de hoy en República Dominicana');
select is(jsonb_array_length(pg_temp.consumo(1) -> 'por_dia'), extract(day from public.hoy_rd())::int, 'por_dia trae del 1 a hoy');
select is(pg_temp.consumo(1) -> 'por_dia' -> 0, jsonb_build_object('dia', to_char(date_trunc('month', public.hoy_rd()), 'YYYY-MM-DD'), 'enviados', 0),
  'El primer día es el 1 del mes, en cero');
select is(pg_temp.consumo(1) -> 'por_dia' -> -1 ->> 'dia', to_char(public.hoy_rd(), 'YYYY-MM-DD'), 'El último día es hoy');
select is((pg_temp.consumo(1) ->> 'recibidos')::int,
  (select count(*)::int from public.wa_entrantes where (recibido at time zone 'America/Santo_Domingo')::date >= date_trunc('month', public.hoy_rd())),
  'recibidos cuenta los mensajes entrantes del mes');

-- ===== 3. Admin: quién ve el consumo =====
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.err($$ select public.admin_wa_consumo() $$), 'sin_acceso', 'Una cuenta normal no ve el consumo');
select pg_temp.como(pg_temp.p(3));
select is(pg_temp.err($$ select public.admin_wa_consumo() $$), 'sin_acceso', 'Soporte (avisos 0) no ve el consumo');
select pg_temp.como(pg_temp.p(1), 'aal1');
select is(pg_temp.err($$ select public.admin_wa_consumo() $$), 'falta_segundo_paso', 'Sin segundo paso no se ve el consumo');
select pg_temp.como(pg_temp.p(4));
select is(pg_temp.err($$ select public.admin_wa_consumo() $$), 'ok', 'Vista (avisos 1) sí ve el consumo');
reset role;

-- ===== 4. Botón con conexión pendiente, por teléfono: coincide =====
select pg_temp.codigo(1);
select set_config('t.r', pg_temp.llega('18095550001', 'Mi código es ' || current_setting('t.c1'), 'v1-1', null)::text, true);
select is(current_setting('t.r')::jsonb,
  '{"accion":"por_confirmar","responder":"¿Conectar este WhatsApp con la cuenta de MiSan de Yokasta Pérez (y•••@misan.test)? Toca el botón para compartir tu número y conectar. Si no ves el botón, responde SÍ. Si tú no sacaste este código en la app, responde NO.","boton_numero":true}'::jsonb,
  'La pregunta trae el texto nuevo y boton_numero');
select is(pg_temp.estado(1) ->> 'esperando_confirmacion', 'true', 'wa_estado: espera la confirmación');
select is(pg_temp.comparte('18095550001', null, '+1 809-555-0001', 'v1-2'),
  '{"accion":"vinculado","responder":"Listo, Yokasta. Desde ahora MiSan te avisa por aquí y tu celular terminado en 0001 quedó validado. Para dejar de recibir avisos escribe BAJA."}'::jsonb,
  'Tocar el botón conecta y dice que el celular quedó validado');
select is(pg_temp.fila(1), '+18095550001|true|-|false|true', 'Conectada por teléfono, celular validado');
select is(pg_temp.q($$ select accion from public.wa_entrantes where mensaje_id = 'v1-2' $$), 'vinculado', 'El entrante queda como vinculado');
select is(pg_temp.avisos_app(1), 1, 'La dueña recibe el aviso en la app, una vez');
select is(pg_temp.q($$ select count(*) from public.wa_codigos where persona_id = 'a0000000-0000-4000-8000-000000000001' $$), '0', 'El código se gasta');
select is(pg_temp.estado(1) - 'desde', '{"disponible":true,"vinculado":true,"esperando_confirmacion":false,"termina_en":"0001","celular_validado":true,"numero":"18095559999"}'::jsonb,
  'wa_estado: conectada y con celular validado');
select is(pg_temp.comparte('18095550001', null, '+1 809-555-0001', 'v1-2'), '{"accion":"nada","responder":null}'::jsonb, 'El mismo mensaje otra vez no hace nada');
select is(pg_temp.avisos_app(1), 1, 'Ni repite el aviso');

-- ===== 5. «SÍ» sigue funcionando (respaldo) =====
select pg_temp.codigo(2);
select ok(pg_temp.llega('18095550002', 'Mi código es ' || current_setting('t.c2'), 'si-1', null) ? 'boton_numero', 'La pregunta a Darío también trae el botón');
select is(pg_temp.llega('18095550002', 'Sí', 'si-2', null),
  '{"accion":"vinculado","responder":"Listo, Darío. Desde ahora MiSan te avisa por aquí. Para dejar de recibir avisos escribe BAJA."}'::jsonb,
  'El SÍ conecta con el texto de siempre y sin botón');
select is(pg_temp.fila(2), '+18095550002|true|-|false|true', 'El SÍ por teléfono valida el celular como siempre');
select is(pg_temp.avisos_app(2), 1, 'El SÍ también deja el aviso en la app');
select is(pg_temp.llega('18095550002', 'NO', 'si-3', null), '{"accion":"nada","responder":null}'::jsonb, 'NO sin espera: nada');

-- ===== 6. Botón por BSUID: sin celular y número libre =====
select pg_temp.codigo(5);
select is(pg_temp.llega(null, 'Mi código es ' || current_setting('t.c5'), 'v5-1', 'DO.PRUEBA0005') -> 'boton_numero', 'true'::jsonb,
  'Solo con BSUID la pregunta también trae el botón');
select is(pg_temp.estado(5) ->> 'celular_validado', 'false', 'Antes: celular sin validar');
select is(pg_temp.comparte(null, 'DO.PRUEBA0005', '18095550055', 'v5-2'),
  '{"accion":"vinculado","responder":"Listo, Eddy. Desde ahora MiSan te avisa por aquí y tu celular terminado en 0055 quedó validado. Para dejar de recibir avisos escribe BAJA."}'::jsonb,
  'Sin celular y número libre: conecta, guarda y valida');
select is(pg_temp.fila(5), '+18095550055|true|DO.PRUEBA0005|true|true', 'Conectada por BSUID con el celular guardado y validado');
select is(pg_temp.q($$ select public.wa_destino('a0000000-0000-4000-8000-000000000005') $$), 'DO.PRUEBA0005', 'Los avisos siguen yendo al BSUID');
select is(pg_temp.avisos_app(5), 1, 'Aviso en la app también por este camino');
select is(pg_temp.estado(5) ->> 'celular_validado', 'true', 'wa_estado: celular validado');

-- ===== 7. Botón por BSUID: sin celular y el número lo tiene otra cuenta =====
select pg_temp.codigo(6);
select pg_temp.llega(null, 'Mi código es ' || current_setting('t.c6'), 'v6-1', 'DO.PRUEBA0006');
select is(pg_temp.comparte(null, 'DO.PRUEBA0006', '18095550003', 'v6-2'),
  '{"accion":"vinculado","responder":"Listo, Marisol. Desde ahora MiSan te avisa por aquí. Ojo: este WhatsApp es de otro número que el de tu Perfil; corrígelo en Perfil → Celular. Para dejar de recibir avisos escribe BAJA."}'::jsonb,
  'Número de otra cuenta: conecta pero avisa');
select is(pg_temp.fila(6), '-|false|DO.PRUEBA0006|true|true', 'Marisol queda conectada y sin celular');
select is(pg_temp.fila(3), '+18095550003|true|-|false|false', 'A Junior no se le toca nada');
select is(pg_temp.estado(6) - 'desde', '{"disponible":true,"vinculado":true,"esperando_confirmacion":false,"termina_en":null,"celular_validado":false,"numero":"18095559999"}'::jsonb,
  'wa_estado de Marisol: conectada, sin celular validado');

-- ===== 8. Botón por BSUID: otro número que el del Perfil =====
select pg_temp.codigo(4);
select pg_temp.llega(null, 'Mi código es ' || current_setting('t.c4'), 'v4-1', 'DO.PRUEBA0004');
select is(pg_temp.comparte(null, 'DO.PRUEBA0004', '18095550044', 'v4-2'),
  '{"accion":"vinculado","responder":"Listo, Ana Lucía. Desde ahora MiSan te avisa por aquí. Ojo: este WhatsApp es de otro número que el de tu Perfil; corrígelo en Perfil → Celular. Para dejar de recibir avisos escribe BAJA."}'::jsonb,
  'Otro número: conecta pero no toca el celular');
select is(pg_temp.fila(4), '+18095550004|false|DO.PRUEBA0004|true|true', 'Su celular sigue igual y sin validar');
select is(pg_temp.q($$ select count(*) from public.personas_privado where telefono = '+18095550044' $$), '0', 'El número compartido no se guarda en ninguna parte');

-- ===== 9. Botón por teléfono, compartiendo otro número que el del remitente =====
select pg_temp.codigo(3);
select pg_temp.llega('18095550003', 'Mi código es ' || current_setting('t.c3'), 'v3-1', null);
select is(pg_temp.comparte('18095550003', null, '18095550098', 'v3-2'),
  '{"accion":"vinculado","responder":"Listo, Junior. Desde ahora MiSan te avisa por aquí y tu celular terminado en 0003 quedó validado. Para dejar de recibir avisos escribe BAJA."}'::jsonb,
  'Con teléfono del remitente, ese teléfono manda: el número compartido no se compara');
select is(pg_temp.fila(3), '+18095550003|true|-|false|true', 'Vinculado y validado con su teléfono de remitente');
select is(pg_temp.q($$ select count(*) from public.personas_privado where telefono = '+18095550098' $$), '0', 'El otro número no se guarda');

-- ===== 10. «validar» y botón con WhatsApp ya conectado =====
select is(pg_temp.llega(null, 'Quiero validar mi celular', 'w4-1', 'DO.PRUEBA0004'),
  '{"accion":"pedir_numero","responder":"Toca el botón y comparte tu número para validar tu celular en MiSan.","boton_numero":true}'::jsonb,
  '«validar» de un WhatsApp conectado sin celular validado: se manda el botón');
select is(pg_temp.q($$ select accion from public.wa_entrantes where mensaje_id = 'w4-1' $$), 'pedir_numero', 'El entrante queda como pedir_numero');
select is(pg_temp.llega(null, '¡VALIDÁR!', 'w4-2', 'DO.PRUEBA0004') ->> 'accion', 'pedir_numero', 'Sin importar mayúsculas, tildes ni signos');
select is(pg_temp.comparte(null, 'DO.PRUEBA0004', '+1 (809) 555-0004', 'w4-3'),
  '{"accion":"numero_validado","responder":"Validado. Tu celular terminado en 0004 quedó confirmado en MiSan."}'::jsonb,
  'Ya conectada y coincide: se valida');
select is(pg_temp.fila(4), '+18095550004|true|DO.PRUEBA0004|true|true', 'Su celular queda validado y la conexión igual');
select is(pg_temp.llega(null, 'validar', 'w4-4', 'DO.PRUEBA0004'), '{"accion":"ya_validado","responder":"Tu celular ya está validado."}'::jsonb,
  '«validar» con el celular ya validado: lo dice, sin botón');
select is(pg_temp.comparte(null, 'DO.PRUEBA0004', '18095550077', 'w4-5'),
  '{"accion":"numero_distinto","responder":"Este WhatsApp es de otro número que el de tu Perfil. Corrígelo en Perfil → Celular y escribe VALIDAR."}'::jsonb,
  'Ya conectada y distinto: se avisa');
select is(pg_temp.fila(4), '+18095550004|true|DO.PRUEBA0004|true|true', 'Y no se cambia nada');
select is(pg_temp.q($$ select accion from public.wa_entrantes where mensaje_id = 'w4-5' $$), 'numero_distinto', 'El entrante queda como numero_distinto');

-- Sin celular y el número es de otra cuenta que aún no lo valida: no se le quita
update public.personas_privado set telefono_validado_en = null where persona_id = pg_temp.p(3);
select is(pg_temp.llega(null, 'validar', 'w6-1', 'DO.PRUEBA0006') ->> 'accion', 'pedir_numero', 'Marisol pide validar');
select is(pg_temp.comparte(null, 'DO.PRUEBA0006', '18095550003', 'w6-2') ->> 'accion', 'numero_distinto',
  'Sin celular, pero el número lo tiene otra cuenta (sin validar): distinto');
select is(pg_temp.fila(3), '+18095550003|false|-|false|true', 'A Junior no se le quita su número');
select is(pg_temp.fila(6), '-|false|DO.PRUEBA0006|true|true', 'Y Marisol sigue sin celular');
select is(pg_temp.comparte(null, 'DO.PRUEBA0006', 'no es un número', 'w6-3') ->> 'accion', 'numero_distinto', 'Un número que no sirve: distinto, nada cambia');
select is(pg_temp.comparte(null, 'DO.PRUEBA0006', '18095550066', 'w6-4'),
  '{"accion":"numero_validado","responder":"Validado. Tu celular terminado en 0066 quedó confirmado en MiSan."}'::jsonb,
  'Ya conectada, sin celular y número libre: se guarda y valida');
select is(pg_temp.fila(6), '+18095550066|true|DO.PRUEBA0006|true|true', 'Marisol con su celular validado');
select is(pg_temp.estado(6) ->> 'celular_validado', 'true', 'wa_estado lo refleja');
-- Conectada por teléfono
select is(pg_temp.comparte('18095550001', null, '18095550001', 'w1-1') ->> 'accion', 'numero_validado', 'Conectada por teléfono y comparte el suyo: validado');
select is(pg_temp.llega('18095550001', 'validar', 'w1-2', null) ->> 'accion', 'ya_validado', 'Y «validar» dice que ya está validado');

-- ===== 11. WhatsApp desconocido, repetido, sin espera y espera vencida =====
select is(pg_temp.comparte(null, 'DO.NADIE1', '18095550123', 'x-1'), '{"accion":"nada","responder":null}'::jsonb, 'BSUID desconocido: nada');
select is(pg_temp.comparte('18095550124', null, '18095550124', 'x-2'), '{"accion":"nada","responder":null}'::jsonb, 'Teléfono desconocido: nada');
select is(pg_temp.comparte(null, null, '18095550124', 'x-3'), '{"accion":"nada","responder":null}'::jsonb, 'Sin remitente: nada');
select is(pg_temp.comparte('no es un número', 'do.malo', '18095550124', 'x-4'), '{"accion":"nada","responder":null}'::jsonb, 'Remitente inválido: nada');
select is(pg_temp.q($$ select count(*) from public.personas_privado where telefono = '+18095550124' or telefono = '+18095550123' $$), '0',
  'Un desconocido no guarda nada');
select pg_temp.como_worker();
select throws_ok($$ select public.wa_numero_compartido(null, 'DO.PRUEBA0006', '18095550006', '  ') $$, 'P0001', 'dato_invalido', 'Sin id de mensaje: dato_invalido');
reset role;
select is(pg_temp.llega(null, 'validar', 'cruce-1', 'DO.PRUEBA0005') ->> 'accion', 'ya_validado', 'Un id usado por wa_recibir…');
select is(pg_temp.comparte(null, 'DO.PRUEBA0005', '18095550055', 'cruce-1'), '{"accion":"nada","responder":null}'::jsonb,
  '…no se vuelve a procesar en wa_numero_compartido');
select is(pg_temp.q($$ select accion from public.wa_entrantes where mensaje_id = 'cruce-1' $$), 'ya_validado', 'Y su acción no cambia');
select is(pg_temp.llega(null, 'validar', 'x-5', 'DO.NADIE1'), '{"accion":"nada","responder":null}'::jsonb, '«validar» de un desconocido: nada');
select is(pg_temp.llega(null, 'Quiero validar', 'x-6', 'DO.PRUEBA0099') ->> 'accion', 'nada', '«validar» de quien no está conectado: nada');
-- BAJA como siempre; después compartir el número ya no conecta nada
select is(pg_temp.llega(null, 'BAJA', 'b5-1', 'DO.PRUEBA0005') ->> 'accion', 'baja', 'BAJA sigue igual');
select is(pg_temp.comparte(null, 'DO.PRUEBA0005', '18095550055', 'b5-2'), '{"accion":"nada","responder":null}'::jsonb,
  'Tras la baja, compartir el número no reconecta (sin código no hay conexión)');
select is(pg_temp.fila(5), '+18095550055|true|-|false|false', 'Eddy sigue desconectado');
select is(pg_temp.llega(null, 'validar', 'b5-3', 'DO.PRUEBA0005') ->> 'accion', 'nada', '«validar» desconectado: nada');
-- Espera vencida: el botón no conecta
select pg_temp.codigo(5);
select pg_temp.llega(null, 'Mi código es ' || current_setting('t.c5'), 'b5-4', 'DO.PRUEBA0005');
update public.wa_codigos set confirma_vence = now() - interval '1 second' where persona_id = pg_temp.p(5);
select is(pg_temp.comparte(null, 'DO.PRUEBA0005', '18095550055', 'b5-5'), '{"accion":"nada","responder":null}'::jsonb, 'Con la espera vencida: nada');
select is(pg_temp.fila(5), '+18095550055|true|-|false|false', 'Y no se conecta');
-- NO sigue igual
select set_config('t.r', pg_temp.codigo(5), true);
select pg_temp.llega(null, 'Mi código es ' || current_setting('t.c5'), 'b5-6', 'DO.PRUEBA0005');
select is(pg_temp.llega(null, 'No', 'b5-7', 'DO.PRUEBA0005'), '{"accion":"cancelado","responder":"Entendido. No conectamos nada."}'::jsonb, 'NO sigue igual');
select is(pg_temp.comparte(null, 'DO.PRUEBA0005', '18095550055', 'b5-8'), '{"accion":"nada","responder":null}'::jsonb, 'Tras el NO el botón no conecta');

-- ===== 11b. Ya conectada por BSUID, celular sin validar, y escribe con teléfono: el teléfono del remitente manda =====
-- (Conectada por teléfono implica celular validado: ese estado no existe; el caso real es conectada por BSUID.)
update public.personas_privado set telefono_validado_en = null where persona_id = pg_temp.p(5);
select pg_temp.codigo(5);
select pg_temp.llega(null, 'Mi código es ' || current_setting('t.c5'), 'z5-1', 'DO.PRUEBA0005');
select is(pg_temp.llega(null, 'SÍ', 'z5-2', 'DO.PRUEBA0005') ->> 'accion', 'vinculado', 'Eddy se conecta solo con BSUID');
select is(pg_temp.fila(5), '+18095550055|false|DO.PRUEBA0005|true|true', 'Conectado por BSUID con el celular sin validar');
select is(pg_temp.comparte('18095550055', 'DO.PRUEBA0005', '+1 999 000 1111', 'z5-3'),
  '{"accion":"numero_validado","responder":"Validado. Tu celular terminado en 0055 quedó confirmado en MiSan."}'::jsonb,
  'Con teléfono del remitente se valida ese teléfono aunque el compartido traiga otro valor');
select is(pg_temp.fila(5), '+18095550055|true|DO.PRUEBA0005|true|true', 'Su celular queda validado y sigue por BSUID');

-- ===== 12. boton_numero solo cuando toca =====
select is((select count(*)::int from (values (pg_temp.llega(null, 'hola', 'k-1', 'DO.PRUEBA0004')),
                                             (pg_temp.llega(null, 'Mi código es ZZZZZZ', 'k-2', 'DO.PRUEBA0004')),
                                             (pg_temp.llega(null, 'validar', 'k-3', 'DO.PRUEBA0004')),
                                             (pg_temp.comparte(null, 'DO.PRUEBA0004', '18095550004', 'k-4')),
                                             (pg_temp.llega(null, 'baja', 'k-5', 'DO.PRUEBA0004'))) v(r)
            where r ? 'boton_numero'), 0, 'Nada, código inválido, ya validado, número compartido y baja no traen boton_numero');

-- ===== 13. Consumo: guardar y leer =====
select set_config('t.ini', to_char(date_trunc('month', public.hoy_rd()), 'YYYY-MM-DD'), true);
select set_config('t.hoy', to_char(public.hoy_rd(), 'YYYY-MM-DD'), true);
select set_config('t.antes', to_char(date_trunc('month', public.hoy_rd()) - interval '5 days', 'YYYY-MM-DD'), true);
select is(pg_temp.guarda(jsonb_build_array(
    jsonb_build_object('dia', current_setting('t.hoy'), 'tipo', 'REGULAR', 'categoria', 'UTILITY', 'cantidad', 3, 'costo', 0.02),
    jsonb_build_object('dia', current_setting('t.hoy'), 'tipo', 'REGULAR', 'categoria', 'UTILITY', 'cantidad', 1, 'costo', 0.005),
    jsonb_build_object('dia', current_setting('t.hoy'), 'tipo', 'FREE_CUSTOMER_SERVICE', 'categoria', 'SERVICE', 'cantidad', 5, 'costo', 0),
    jsonb_build_object('dia', current_setting('t.ini'), 'tipo', 'REGULAR', 'categoria', 'MARKETING', 'cantidad', 2, 'costo', 0.05),
    jsonb_build_object('dia', current_setting('t.ini'), 'tipo', 'FREE_ENTRY_POINT', 'categoria', 'UTILITY', 'cantidad', 4, 'costo', 0),
    jsonb_build_object('dia', current_setting('t.antes'), 'tipo', 'REGULAR', 'categoria', 'UTILITY', 'cantidad', 100, 'costo', 9)),
  '{"limite":"TIER_250","calidad":"GREEN","moneda":"USD"}'), 'ok', 'El servicio guarda el consumo');
select is(pg_temp.consumo(4) - 'recibidos' - 'por_dia' - 'mes' - 'actualizado',
  '{"enviados":15,"gratis":9,"con_costo":6,"costo":0.075,"moneda":"USD","limite":"TIER_250","calidad":"GREEN"}'::jsonb,
  'Totales del mes: enviados, gratis (no REGULAR), con costo (REGULAR), costo, moneda, límite y calidad');
select ok((pg_temp.consumo(4) ->> 'actualizado')::timestamptz = now(), 'actualizado es la hora en que llegó');
select is((select sum((d ->> 'enviados')::int)::int from jsonb_array_elements(pg_temp.consumo(4) -> 'por_dia') d), 15, 'por_dia suma lo del mes (sin el mes anterior)');
select is((pg_temp.consumo(4) -> 'por_dia' -> -1 ->> 'enviados')::int,
  case when current_setting('t.ini') = current_setting('t.hoy') then 15 else 9 end, 'Hoy: lo de hoy (las filas repetidas se suman)');
select is((pg_temp.consumo(4) -> 'por_dia' -> 0 ->> 'enviados')::int,
  case when current_setting('t.ini') = current_setting('t.hoy') then 15 else 6 end, 'El día 1: lo del día 1');
select is(jsonb_array_length(pg_temp.consumo(4) -> 'por_dia'), extract(day from public.hoy_rd())::int, 'por_dia sigue trayendo todos los días');
select is(pg_temp.q($$ select count(*) from public.wa_consumo_dia where dia < date_trunc('month', public.hoy_rd()) $$), '1', 'El mes anterior se guarda pero no cuenta');
-- Reemplaza por completo los días que trae
select is(pg_temp.guarda(jsonb_build_array(
    jsonb_build_object('dia', current_setting('t.hoy'), 'tipo', 'REGULAR', 'categoria', 'UTILITY', 'cantidad', 1, 'costo', 0.01)), null), 'ok',
  'Guardar otra vez solo hoy, sin estado');
select is(pg_temp.q($$ select count(*) || '|' || sum(cantidad) from public.wa_consumo_dia where dia = public.hoy_rd() $$), '1|1', 'El día que trae se reemplaza entero');
select is(pg_temp.q($$ select count(*) from public.wa_consumo_dia where dia <> public.hoy_rd() $$),
  case when current_setting('t.ini') = current_setting('t.hoy') then '1' else '3' end, 'Los días que no trae quedan como estaban');
select is(pg_temp.consumo(4) ->> 'limite', 'TIER_250', 'Sin estado: se conserva el que había');
select is(pg_temp.guarda('[]', '{"limite":null,"calidad":"YELLOW","moneda":"DOP"}'), 'ok', 'Lista vacía con estado nuevo');
select is(pg_temp.consumo(4) ->> 'calidad', 'YELLOW', 'El estado se cambia');
select is(pg_temp.consumo(4) -> 'limite', 'null'::jsonb, 'Un límite nulo queda nulo');
select is(pg_temp.consumo(4) ->> 'moneda', 'DOP', 'La moneda es la que dice Meta');
-- Formas malas: dato_invalido y no se cambia nada
select set_config('t.antes_n', pg_temp.q($$ select count(*) || '|' || sum(cantidad) from public.wa_consumo_dia $$), true);
select is(pg_temp.guarda(v.d::jsonb, null), 'dato_invalido', 'Rechaza: ' || v.n)
  from (values ('no es lista', '{"dia":"2026-12-01"}'), ('nulo', null), ('elemento no objeto', '[1]'),
               ('falta costo', '[{"dia":"2026-12-01","tipo":"REGULAR","categoria":"UTILITY","cantidad":1}]'),
               ('clave de más', '[{"dia":"2026-12-01","tipo":"REGULAR","categoria":"UTILITY","cantidad":1,"costo":0,"x":1}]'),
               ('fecha imposible', '[{"dia":"2026-13-45","tipo":"REGULAR","categoria":"UTILITY","cantidad":1,"costo":0}]'),
               ('fecha sin forma', '[{"dia":"1/12/2026","tipo":"REGULAR","categoria":"UTILITY","cantidad":1,"costo":0}]'),
               ('tipo en minúsculas', '[{"dia":"2026-12-01","tipo":"regular","categoria":"UTILITY","cantidad":1,"costo":0}]'),
               ('categoría larga', '[{"dia":"2026-12-01","tipo":"REGULAR","categoria":"' || repeat('A', 41) || '","cantidad":1,"costo":0}]'),
               ('cantidad negativa', '[{"dia":"2026-12-01","tipo":"REGULAR","categoria":"UTILITY","cantidad":-1,"costo":0}]'),
               ('cantidad con decimales', '[{"dia":"2026-12-01","tipo":"REGULAR","categoria":"UTILITY","cantidad":1.5,"costo":0}]'),
               ('cantidad en texto', '[{"dia":"2026-12-01","tipo":"REGULAR","categoria":"UTILITY","cantidad":"1","costo":0}]'),
               ('costo negativo', '[{"dia":"2026-12-01","tipo":"REGULAR","categoria":"UTILITY","cantidad":1,"costo":-0.1}]'),
               ('suma que desborda', '[{"dia":"2026-12-01","tipo":"REGULAR","categoria":"UTILITY","cantidad":999999999,"costo":0},{"dia":"2026-12-01","tipo":"REGULAR","categoria":"UTILITY","cantidad":999999999,"costo":0},{"dia":"2026-12-01","tipo":"REGULAR","categoria":"UTILITY","cantidad":999999999,"costo":0}]')) v(n, d);
select is(pg_temp.guarda((select jsonb_agg(jsonb_build_object('dia', '2026-12-01', 'tipo', 'REGULAR', 'categoria', 'C' || g, 'cantidad', 1, 'costo', 0))
                            from generate_series(1, 2001) g), null), 'dato_invalido', 'Rechaza más de 2000 filas');
select is(pg_temp.guarda('[]', v.e::jsonb), 'dato_invalido', 'Rechaza el estado: ' || v.n)
  from (values ('no objeto', '"GREEN"'), ('clave de más', '{"limite":"TIER_250","otra":"x"}'), ('moneda en minúsculas', '{"moneda":"usd"}'),
               ('calidad con espacios', '{"calidad":"MUY BIEN"}'), ('límite numérico', '{"limite":250}')) v(n, e);
select is(pg_temp.q($$ select count(*) || '|' || sum(cantidad) from public.wa_consumo_dia $$), current_setting('t.antes_n'), 'Lo rechazado no cambió nada');
select is(pg_temp.consumo(4) ->> 'calidad', 'YELLOW', 'Ni el estado');

-- ===== 14. recibidos: se cuentan al entrar y no se pierden con la limpieza de wa_entrantes =====
select set_config('t.rec', pg_temp.consumo(4) ->> 'recibidos', true);
select is(current_setting('t.rec')::int, (select count(*)::int from public.wa_entrantes), 'recibidos cuenta los mensajes entrantes (todos de hoy en esta prueba)');
select pg_temp.llega(null, 'hola', 'rc-1', 'DO.PRUEBA0004');
select pg_temp.comparte(null, 'DO.PRUEBA0004', '18095550004', 'rc-2');
select pg_temp.llega(null, 'hola', 'rc-1', 'DO.PRUEBA0004');
select is((pg_temp.consumo(4) ->> 'recibidos')::int, current_setting('t.rec')::int + 2, 'Dos mensajes nuevos suman dos (el repetido no)');
delete from public.wa_entrantes;
select is((pg_temp.consumo(4) ->> 'recibidos')::int, current_setting('t.rec')::int + 2, 'Limpiar wa_entrantes no borra la cuenta del mes');

select * from finish();
rollback;
