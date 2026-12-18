-- Avisos de WhatsApp para personas sin teléfono visible (BSUID): conectar, confirmar, baja, tope, teléfono + BSUID,
-- un BSUID en una sola cuenta, el celular no se toca, wa_usuario_cambio y llamadas de tres argumentos como antes.
-- Personas del seed: 1 Yokasta · 2 Darío · 3 Junior · 4 Ana Lucía · 5 Eddy · 6 Marisol. Celulares +1809555000N y BSUID
-- DO.PRUEBA000N: todo inventado.
begin;
create extension if not exists pgtap with schema extensions;
select plan(117);
grant usage on schema extensions to avisos_worker;
do $$ begin
  if not pg_has_role(current_user, 'avisos_worker', 'SET') then execute format('grant avisos_worker to %I', current_user); end if;
end $$;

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
-- Pide el código como la persona n y deja el código en t.c<n>
create function pg_temp.codigo(n int) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.como(pg_temp.p(n));
  select codigo into v from public.wa_pedir_codigo();
  perform set_config('t.c' || n, v, true);
  reset role;
  return v;
end $f$;
-- Lo que llega por WhatsApp (como el servicio), con teléfono (o nulo) y BSUID (o nulo)
create function pg_temp.llega(p_wa text, p_texto text, p_id text, p_usr text) returns jsonb language plpgsql as $f$
declare r jsonb;
begin
  perform pg_temp.como_worker();
  r := public.wa_recibir(p_wa, p_texto, p_id, p_usr);
  reset role;
  return r;
end $f$;
create function pg_temp.fila(n int) returns text language sql security definer as $$
  select coalesce(telefono, '-') || '|' || (telefono_validado_en is not null) || '|' || coalesce(wa_usuario, '-') || '|' || wa_por_usuario || '|' || (wa_permiso_en is not null)
    from public.personas_privado where persona_id = pg_temp.p(n)
$$;

insert into public.avisos_config (clave, valor) values ('wa_numero_publico', '+1 (809) 555-9999') on conflict (clave) do update set valor = excluded.valor;
update public.avisos_config set valor = '2099-01-01' where clave = 'wa_gratis_hasta';
-- Ana Lucía (4) con su celular sin validar; Eddy (5) sin celular
update public.personas_privado set telefono_validado_en = null where persona_id = pg_temp.p(4);
update public.personas_privado set telefono = null, telefono_validado_en = null where persona_id = pg_temp.p(5);

-- ===== 1. Estructura y permisos =====
select has_column('public', 'personas_privado', 'wa_usuario', 'personas_privado guarda el BSUID');
select has_column('public', 'personas_privado', 'wa_por_usuario', 'personas_privado dice si se conectó solo con el BSUID');
select has_column('public', 'wa_codigos', 'confirma_usuario', 'wa_codigos guarda el BSUID que espera su SÍ');
select throws_ok($$ update public.personas_privado set wa_usuario = 'do.minusculas' where persona_id = 'a0000000-0000-4000-8000-000000000006' $$, '23514', null,
  'Un BSUID sin la forma de Meta no se guarda');
select throws_ok($$ update public.personas_privado set wa_usuario = 'DO.' || repeat('A', 129) where persona_id = 'a0000000-0000-4000-8000-000000000006' $$, '23514', null,
  'Un BSUID de más de 128 caracteres no se guarda');
select throws_ok($$ update public.personas_privado set wa_usuario = 'DO.PRUEBA9' where persona_id in ('a0000000-0000-4000-8000-000000000005', 'a0000000-0000-4000-8000-000000000006') $$, '23505', null,
  'Un BSUID no puede estar en dos cuentas');
select is((select count(*)::int from pg_proc where pronamespace = 'public'::regnamespace and proname = 'wa_recibir'), 1, 'wa_recibir tiene una sola firma');
select is(pg_get_function_identity_arguments('public.wa_recibir(text,text,text,text)'::regprocedure), 'p_wa text, p_texto text, p_mensaje_id text, p_usuario text',
  'wa_recibir(p_wa, p_texto, p_mensaje_id, p_usuario)');
select is((select count(*)::int from unnest(array['public.wa_recibir(text,text,text,text)', 'public.wa_usuario_cambio(text,text)']) f
            where has_function_privilege('avisos_worker', f, 'execute') and has_function_privilege('service_role', f, 'execute')
              and not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute')), 2,
  'wa_recibir y wa_usuario_cambio: avisos_worker y service_role, y nadie más');
select is((select count(*)::int from unnest(array['public.wa_usuario_valido(text)', 'public.wa_usuario_libre(uuid,text)']) f,
                  unnest(array['anon', 'authenticated', 'service_role', 'avisos_worker']) r
            where has_function_privilege(r, f, 'execute')), 0, 'Las piezas internas nuevas no las ejecuta nadie de fuera');
select is(pg_get_function_result('public.wa_usuario_cambio(text,text)'::regprocedure), 'void', 'wa_usuario_cambio no devuelve nada');
select pg_temp.como(pg_temp.p(6));
select ok(pg_temp.err($$ update public.personas_privado set wa_usuario = 'DO.PRUEBA0006' where persona_id = 'a0000000-0000-4000-8000-000000000006' $$) like 'permission denied%',
  'La app no puede escribir su BSUID');
select ok(pg_temp.err($$ update public.personas_privado set wa_por_usuario = true where persona_id = 'a0000000-0000-4000-8000-000000000006' $$) like 'permission denied%',
  'La app no puede marcarse conectada por BSUID');
select ok(pg_temp.err($$ select public.wa_usuario_cambio('DO.A', 'DO.B') $$) like 'permission denied%', 'La app no llama wa_usuario_cambio');
select ok(pg_temp.err($$ select public.wa_recibir(null, 'baja', 'x', 'DO.A') $$) like 'permission denied%', 'La app no llama wa_recibir con BSUID');
reset role;

-- ===== 2. Tres argumentos: como antes =====
select pg_temp.codigo(1);
select pg_temp.como_worker();
select is(public.wa_recibir(p_wa => '18095550001', p_texto => 'Mi código es ' || current_setting('t.c1'), p_mensaje_id => 'tres-1') ->> 'accion', 'por_confirmar',
  'Tres argumentos con nombre: el código pide confirmar');
select is(public.wa_recibir('18095550001', 'Sí', 'tres-2'),
  '{"accion":"vinculado","responder":"Listo, Yokasta. Desde ahora MiSan te avisa por aquí. Para dejar de recibir avisos escribe BAJA."}'::jsonb,
  'Tres argumentos posicionales: el SÍ vincula con el texto de siempre');
select is(public.wa_recibir('18095550001', 'Sí', 'tres-2'), '{"accion":"nada","responder":null}'::jsonb, 'Tres argumentos: el mismo id otra vez no hace nada');
select is(public.wa_recibir('no es un número', 'baja', 'tres-3') ->> 'accion', 'nada', 'Tres argumentos: un remitente inválido se ignora');
reset role;
select is(pg_temp.fila(1), '+18095550001|true|-|false|true', 'Por teléfono sin BSUID: celular validado, sin BSUID');
select is(pg_temp.q($$ select count(*) || '|' || min(texto) from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000001' and tipo = 'whatsapp_conectado' $$),
  '1|Se conectó un WhatsApp a tu cuenta. Si no fuiste tú, quítalo en Perfil.', 'Al conectar por teléfono, la dueña recibe un aviso en la app');
select is(pg_temp.q($$ select public.wa_destino('a0000000-0000-4000-8000-000000000001') $$), '18095550001', 'Su destino es el teléfono en dígitos');

-- ===== 3. Conectada por teléfono que escribe con teléfono + BSUID: se completa su BSUID =====
select is(pg_temp.llega('18095550001', 'hola', 'comp-1', 'DO.PRUEBA0001'), '{"accion":"nada","responder":null}'::jsonb, 'Un saludo con teléfono y BSUID no se contesta');
select is(pg_temp.fila(1), '+18095550001|true|DO.PRUEBA0001|false|true', 'Pero se le completa el BSUID (y sigue por teléfono)');
select is(pg_temp.q($$ select public.wa_destino('a0000000-0000-4000-8000-000000000001') $$), '18095550001', 'Su destino sigue siendo el teléfono');
select is(pg_temp.llega('18095550003', 'hola', 'comp-2', 'DO.PRUEBA0003'), '{"accion":"nada","responder":null}'::jsonb, 'Quien no está conectada escribe con BSUID');
select is(pg_temp.fila(3), '+18095550003|true|-|false|false', 'A quien no está conectada no se le guarda el BSUID');

-- ===== 4. Solo BSUID: código → pregunta → SÍ =====
select pg_temp.codigo(4);
select is((pg_temp.llega(null, 'Quiero recibir los avisos de MiSan. Mi código es ' || current_setting('t.c4'), 'b4-1', 'DO.PRUEBA0004') ->> 'responder'),
  '¿Conectar este WhatsApp con la cuenta de MiSan de Ana Lucía Mejía (a•••@misan.test)? Toca el botón para compartir tu número y conectar. Si no ves el botón, responde SÍ. Si tú no sacaste este código en la app, responde NO.',
  'Solo con BSUID: el código pide confirmar con la misma pregunta');
select is(pg_temp.q($$ select confirma_usuario || '|' || (confirma_tel is null) from public.wa_codigos where persona_id = 'a0000000-0000-4000-8000-000000000004' $$), 'DO.PRUEBA0004|true',
  'La espera es para ese BSUID (sin teléfono)');
select pg_temp.como(pg_temp.p(4));
select is(public.wa_estado() ->> 'esperando_confirmacion', 'true', 'wa_estado dice que espera la confirmación');
reset role;
select is(pg_temp.llega('', 'SÍ', 'b4-2', 'DO.PRUEBA0099') ->> 'accion', 'nada', 'Un SÍ desde otro BSUID no conecta nada');
select is(pg_temp.llega('18095550004', 'SÍ', 'b4-3', null) ->> 'accion', 'nada', 'Un SÍ desde un teléfono sin BSUID no confirma la espera de un BSUID');
select is(pg_temp.llega('', 'sí', 'b4-4', 'DO.PRUEBA0004'),
  '{"accion":"vinculado","responder":"Listo, Ana Lucía. Desde ahora MiSan te avisa por aquí. Para dejar de recibir avisos escribe BAJA."}'::jsonb,
  'Con el SÍ de ese BSUID (teléfono vacío) queda conectada');
select is(pg_temp.llega('', 'sí', 'b4-4', 'DO.PRUEBA0004'), '{"accion":"nada","responder":null}'::jsonb, 'El mismo mensaje otra vez no hace nada');
select is(pg_temp.q($$ select count(*) from public.wa_entrantes where mensaje_id = 'b4-4' $$), '1', 'Y se anotó una sola vez');
select is(pg_temp.q($$ select count(*) from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000004' and tipo = 'whatsapp_conectado' $$), '1',
  'Al conectar por BSUID también recibe el aviso en la app, una sola vez');
select is(pg_temp.q($$ select count(*) from public.mensajes where persona_id = 'a0000000-0000-4000-8000-000000000004' $$), '0', 'Ese aviso no sale por WhatsApp ni por otro canal');
select pg_temp.como(pg_temp.p(4));
select is((select texto || '|' || coalesce(pendiente, false) from public.mis_avisos(50) where tipo = 'whatsapp_conectado'),
  'Se conectó un WhatsApp a tu cuenta. Si no fuiste tú, quítalo en Perfil.|false', 'La app lo lee tal cual en mis_avisos, como aviso informativo');
select ok(position('PRUEBA' in (select datos::text from public.mis_avisos(50) where tipo = 'whatsapp_conectado')) = 0, 'El aviso no lleva el BSUID');
reset role;
select is(pg_temp.fila(4), '+18095550004|false|DO.PRUEBA0004|true|true', 'Conectar por BSUID no toca el celular ni lo valida');
select is(pg_temp.q($$ select 'whatsapp' = any (canales::text[]) from public.ajustes_avisos where persona_id = 'a0000000-0000-4000-8000-000000000004' $$), 'true',
  'Conectar por BSUID añade whatsapp a sus canales');
select is(pg_temp.q($$ select public.wa_destino('a0000000-0000-4000-8000-000000000004') $$), 'DO.PRUEBA0004', 'Su destino es el BSUID');
select pg_temp.como(pg_temp.p(4));
select is(public.wa_estado() - 'desde', '{"disponible":true,"vinculado":true,"esperando_confirmacion":false,"termina_en":null,"celular_validado":false,"numero":"18095559999"}'::jsonb,
  'wa_estado: conectada, sin últimas cifras ni celular validado');
select ok(position('PRUEBA' in public.wa_estado()::text) = 0, 'wa_estado no suelta el BSUID');
reset role;

-- volver a conectar con el mismo BSUID: idempotente
select pg_temp.codigo(4);
select is(pg_temp.llega(null, current_setting('t.c4'), 'b4-5', 'DO.PRUEBA0004') ->> 'accion', 'por_confirmar', 'Conectada por BSUID pide otro código: pide confirmar');
select is(pg_temp.llega(null, 'si', 'b4-6', 'DO.PRUEBA0004') ->> 'accion', 'vinculado', 'Y se vuelve a conectar');
select is(pg_temp.fila(4), '+18095550004|false|DO.PRUEBA0004|true|true', 'Queda igual que antes');
select is(pg_temp.q($$ select count(*) from public.personas_privado where wa_usuario = 'DO.PRUEBA0004' $$), '1', 'El BSUID sigue en una sola cuenta');
select is(pg_temp.q($$ select count(*) from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000004' and tipo = 'whatsapp_conectado' $$), '1',
  'Reconectar el mismo WhatsApp no repite el aviso');

-- ===== 5. Un BSUID no entra en dos cuentas =====
select pg_temp.codigo(5);
select is(pg_temp.llega(null, 'Mi código es ' || current_setting('t.c5'), 'b5-1', 'DO.PRUEBA0004'),
  '{"accion":"codigo_invalido","responder":"Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo."}'::jsonb,
  'El BSUID de otra cuenta no se conecta (misma respuesta que un código vencido)');
select is(pg_temp.fila(5), '-|false|-|false|false', 'Eddy no queda conectado');
select is(pg_temp.fila(4), '+18095550004|false|DO.PRUEBA0004|true|true', 'Ana Lucía sigue igual');
-- la espera se puso con un BSUID libre y, antes del SÍ, otra cuenta lo tomó
select is(pg_temp.llega(null, 'Mi código es ' || current_setting('t.c5'), 'b5-2', 'DO.PRUEBA0005') ->> 'accion', 'por_confirmar', 'Con su propio BSUID sí pide confirmar');
update public.personas_privado set wa_usuario = 'DO.PRUEBA0005' where persona_id = pg_temp.p(6);
select is(pg_temp.llega(null, 'SÍ', 'b5-3', 'DO.PRUEBA0005') ->> 'accion', 'codigo_invalido', 'Si entre tanto el BSUID pasó a otra cuenta, el SÍ no conecta');
select is(pg_temp.fila(5), '-|false|-|false|false', 'Y Eddy sigue sin conectar');
update public.personas_privado set wa_usuario = null where persona_id = pg_temp.p(6);

-- teléfono de una cuenta + BSUID de otra: conflicto
select pg_temp.codigo(2);
select is(pg_temp.llega('18095550002', 'Mi código es ' || current_setting('t.c2'), 'b2-1', 'DO.PRUEBA0001') ->> 'accion', 'codigo_invalido',
  'Su teléfono con el BSUID de otra cuenta no se conecta');
select is(pg_temp.fila(2), '+18095550002|true|-|false|false', 'Darío no queda conectado ni se le guarda el BSUID ajeno');
select is(pg_temp.fila(1), '+18095550001|true|DO.PRUEBA0001|false|true', 'Yokasta conserva su BSUID');
select is(pg_temp.llega('18095550001', 'Mi código es ' || current_setting('t.c2'), 'b2-2', 'DO.PRUEBA0001') ->> 'accion', 'codigo_invalido',
  'El teléfono validado de otra cuenta tampoco');

-- ===== 6. NO cancela por BSUID =====
select is(pg_temp.llega(null, 'Mi código es ' || current_setting('t.c2'), 'b2-3', 'DO.PRUEBA0002') ->> 'accion', 'por_confirmar',
  'Darío, solo con BSUID (su celular validado es otro canal): pide confirmar');
select is(pg_temp.llega(null, ' no. ', 'b2-4', 'DO.PRUEBA0002'), '{"accion":"cancelado","responder":"Entendido. No conectamos nada."}'::jsonb, 'NO cancela por BSUID');
select is(pg_temp.llega(null, 'sí', 'b2-5', 'DO.PRUEBA0002') ->> 'accion', 'nada', 'Un SÍ después del NO no hace nada');
select is(pg_temp.llega(null, current_setting('t.c2'), 'b2-6', 'DO.PRUEBA0002') ->> 'accion', 'codigo_invalido', 'El código quedó borrado');
-- Darío se conecta por BSUID aunque su celular esté validado: los avisos van al BSUID y el celular sigue igual
select pg_temp.codigo(2);
select is(pg_temp.llega(null, current_setting('t.c2'), 'b2-7', 'DO.PRUEBA0002') ->> 'accion', 'por_confirmar', 'Darío pide otro código por BSUID');
select is(pg_temp.llega(null, 'SI', 'b2-8', 'DO.PRUEBA0002') ->> 'accion', 'vinculado', 'Y se conecta por BSUID');
select is(pg_temp.fila(2), '+18095550002|true|DO.PRUEBA0002|true|true', 'Su celular validado sigue igual');
select is(pg_temp.q($$ select public.wa_destino('a0000000-0000-4000-8000-000000000002') $$), 'DO.PRUEBA0002', 'Su destino es el BSUID, no el celular');

-- ===== 7. Teléfono y BSUID a la vez =====
select pg_temp.codigo(6);
select is(pg_temp.llega('18095550006', 'Mi código es ' || current_setting('t.c6'), 'b6-1', 'DO.PRUEBA0006') ->> 'accion', 'por_confirmar', 'Con los dos: pide confirmar');
select is(pg_temp.q($$ select confirma_tel || '|' || confirma_usuario from public.wa_codigos where persona_id = 'a0000000-0000-4000-8000-000000000006' $$), '+18095550006|DO.PRUEBA0006',
  'La espera guarda los dos');
select is(pg_temp.llega('18095550006', 'Sí', 'b6-2', 'DO.PRUEBA0006') ->> 'accion', 'vinculado', 'Con los dos: el SÍ conecta');
select is(pg_temp.fila(6), '+18095550006|true|DO.PRUEBA0006|false|true', 'Por teléfono (validado, como siempre) y con su BSUID guardado');
select pg_temp.como(pg_temp.p(6));
select is(public.wa_estado() ->> 'termina_en', '0006', 'Conectada por teléfono: wa_estado da las cuatro últimas cifras');
reset role;

-- ===== 8. Cola: destino, toma y tope por destino con BSUID =====
delete from public.mensajes;
select ok(public.wa_encolar(pg_temp.p(4), 'b0000000-0000-4000-8000-000000000002', 'recordatorio_pago', '{}'::jsonb, 'bs-1', public.hoy_rd()), 'Se encola un aviso a quien está por BSUID');
select ok(public.wa_encolar(pg_temp.p(4), 'b0000000-0000-4000-8000-000000000002', 'recordatorio_pago', '{}'::jsonb, 'bs-2', public.hoy_rd()), 'Y otro');
select ok(public.wa_encolar(pg_temp.p(4), 'b0000000-0000-4000-8000-000000000002', 'recordatorio_pago', '{}'::jsonb, 'bs-3', public.hoy_rd()), 'Y un tercero');
select ok(public.wa_encolar(pg_temp.p(6), 'b0000000-0000-4000-8000-000000000002', 'recordatorio_pago', '{}'::jsonb, 'bs-6', public.hoy_rd()), 'Y uno a quien tiene teléfono y BSUID');
select is(pg_temp.q($$ select string_agg(clave || '>' || destino, ',' order by clave) from public.mensajes $$),
  'bs-1>DO.PRUEBA0004,bs-2>DO.PRUEBA0004,bs-3>DO.PRUEBA0004,bs-6>18095550006', 'El destino es el BSUID o, si se conectó por teléfono, el teléfono en dígitos');
update public.avisos_config set valor = '2' where clave = 'wa_tope_destino';
select pg_temp.como_worker();
select is((select string_agg(destino, ',' order by id) from public.wa_tomar(10)), 'DO.PRUEBA0004,DO.PRUEBA0004,18095550006', 'wa_tomar entrega al BSUID, con el tope por destino');
reset role;
select is(pg_temp.q($$ select estado::text || ':' || error from public.mensajes where clave = 'bs-3' $$), 'omitido:tope_destino', 'El tope por destino cuenta por BSUID');
update public.avisos_config set valor = '6' where clave = 'wa_tope_destino';

-- ===== 9. Conteos: cada persona conectada una vez, por cualquiera de las dos vías =====
insert into public.admin_accesos (persona_id, rol, puesto_por) values (pg_temp.p(1), 'dueno', pg_temp.p(1));
select pg_temp.como(pg_temp.p(1));
select is((public.admin_avisos() -> 'ajustes' -> 'whatsapp' ->> 'vinculados'), '4', 'admin_avisos cuenta 4 conectadas: 1 y 6 por teléfono, 2 y 4 por BSUID');
select is(public.wa_san_resumen('b0000000-0000-4000-8000-000000000001') ->> 'vinculados', '2', 'wa_san_resumen cuenta a Yokasta (teléfono) y Darío (BSUID)');
reset role;

-- ===== 10. wa_usuario_cambio =====
insert into public.mensajes (persona_id, destino, canal, plantilla, datos, estado, clave)
values (pg_temp.p(4), 'DO.PRUEBA0004', 'whatsapp', 'recordatorio_pago', '{}', 'pendiente', 'cambio-1');
select pg_temp.como_worker();
select lives_ok($$ select public.wa_usuario_cambio('DO.PRUEBA0004', 'DO.PRUEBA0044') $$, 'wa_usuario_cambio lo puede llamar el servicio');
reset role;
select is(pg_temp.fila(4), '+18095550004|false|DO.PRUEBA0044|true|true', 'Se mueve el vínculo al BSUID nuevo');
select is(pg_temp.q($$ select public.wa_destino('a0000000-0000-4000-8000-000000000004') $$), 'DO.PRUEBA0044', 'Y los avisos van al nuevo');
select is(pg_temp.q($$ select destino from public.mensajes where clave = 'cambio-1' $$), 'DO.PRUEBA0044', 'Lo pendiente en la cola pasa al nuevo');
select pg_temp.como_worker();
select lives_ok($$ select public.wa_usuario_cambio('DO.NADIE', 'DO.OTRO') $$, 'Si nadie tiene el anterior no pasa nada');
select lives_ok($$ select public.wa_usuario_cambio('DO.PRUEBA0044', 'DO.PRUEBA0001') $$, 'Si el nuevo es de otra cuenta no falla');
select lives_ok($$ select public.wa_usuario_cambio('mal', null) $$, 'Con datos sin forma no falla');
reset role;
select is(pg_temp.q($$ select count(*) from public.personas_privado where wa_usuario in ('DO.NADIE', 'DO.OTRO') $$), '0', 'Nadie recibió un BSUID que no era de nadie');
select is(pg_temp.fila(4) || ' / ' || pg_temp.fila(1), '+18095550004|false|DO.PRUEBA0044|true|true / +18095550001|true|DO.PRUEBA0001|false|true',
  'Si el nuevo ya es de otra cuenta no se pisa a nadie');

-- ===== 11. BAJA por BSUID y quitar =====
select is(pg_temp.llega(null, 'BAJA', 'baja-1', 'DO.PRUEBA0099'), '{"accion":"nada","responder":null}'::jsonb, 'BAJA de un BSUID que nadie tiene no se contesta');
select is(pg_temp.llega(null, '  baja. ', 'baja-2', 'DO.PRUEBA0044'),
  '{"accion":"baja","responder":"Listo. MiSan ya no te escribe por aquí. Puedes volver a activarlo en la app cuando quieras."}'::jsonb, 'BAJA por BSUID da de baja');
select is(pg_temp.fila(4), '+18095550004|false|-|false|false', 'BAJA borra el permiso y suelta el BSUID');
select is(pg_temp.q($$ select estado::text || ':' || error from public.mensajes where clave = 'cambio-1' $$), 'omitido:baja', 'Y retira lo pendiente');
-- Yokasta (por teléfono) se da de baja escribiendo solo con su BSUID
select is(pg_temp.llega(null, 'stop', 'baja-3', 'DO.PRUEBA0001') ->> 'accion', 'baja', 'Quien se conectó por teléfono se da de baja con su BSUID');
select is(pg_temp.fila(1), '+18095550001|true|-|false|false', 'Su celular sigue validado; el permiso y el BSUID se van');
select pg_temp.codigo(1);
select is(pg_temp.llega('18095550001', current_setting('t.c1'), 'rec-1', null) ->> 'accion', 'por_confirmar', 'Yokasta vuelve a pedir conectar el mismo WhatsApp');
select is(pg_temp.llega('18095550001', 'sí', 'rec-2', null) ->> 'accion', 'vinculado', 'Y se conecta otra vez');
select is(pg_temp.q($$ select count(*) from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000001' and tipo = 'whatsapp_conectado' $$), '1',
  'Tras una BAJA, reconectar el mismo WhatsApp no repite el aviso');
-- quitar desde la app
select pg_temp.como(pg_temp.p(2));
select public.wa_quitar();
select is(public.wa_estado() ->> 'vinculado', 'false', 'wa_quitar desconecta a quien estaba por BSUID');
reset role;
select is(pg_temp.fila(2), '+18095550002|true|-|false|false', 'wa_quitar borra también el BSUID');

-- ===== 12. Remitentes inválidos =====
select is(pg_temp.llega(null, 'Mi código es ABCDEF', 'inv-1', 'do.prueba'), '{"accion":"nada","responder":null}'::jsonb, 'BSUID sin forma y sin teléfono: se ignora');
select is(pg_temp.llega('', 'baja', 'inv-2', ''), '{"accion":"nada","responder":null}'::jsonb, 'Sin teléfono ni BSUID: se ignora sin error');
select is(pg_temp.llega(null, 'baja', 'inv-3', 'DO.' || repeat('A', 129)), '{"accion":"nada","responder":null}'::jsonb, 'BSUID demasiado largo: se ignora');
select ok(pg_temp.err($$ select public.wa_recibir(null, 'hola', null, 'DO.PRUEBA0004') $$) like '%dato_invalido%', 'Sin id de mensaje se rechaza, como antes');
-- p_wa solo es teléfono si todo son dígitos (con «+» como mucho); un p_wa con forma de BSUID no es BSUID
select pg_temp.codigo(3);
select is(pg_temp.llega('1809 555 0003', 'Mi código es ' || current_setting('t.c3'), 'w-1', null), '{"accion":"nada","responder":null}'::jsonb,
  'Un teléfono con espacios es «sin teléfono»: sin BSUID se ignora');
select is(pg_temp.llega('DO.1234567890', 'Mi código es ' || current_setting('t.c3'), 'w-2', null), '{"accion":"nada","responder":null}'::jsonb,
  'Un p_wa con forma de BSUID no es teléfono ni BSUID: se ignora');
select is(pg_temp.llega('DO.1234567890', 'baja', 'w-2b', null), '{"accion":"nada","responder":null}'::jsonb, 'Ni para dar de baja');
select is(pg_temp.llega('DO.1234567890', 'Mi código es ' || current_setting('t.c3'), 'w-3', 'DO.PRUEBA0003') ->> 'accion', 'por_confirmar',
  'Con p_usuario, un p_wa con forma de BSUID cuenta como sin teléfono');
select is(pg_temp.q($$ select coalesce(confirma_tel, '-') || '|' || confirma_usuario from public.wa_codigos where persona_id = 'a0000000-0000-4000-8000-000000000003' $$), '-|DO.PRUEBA0003',
  'La espera es solo por el BSUID de p_usuario');
select pg_temp.codigo(3);
select is(pg_temp.llega('+18095550003', 'Mi código es ' || current_setting('t.c3'), 'w-4', null) ->> 'accion', 'por_confirmar', 'Un teléfono con «+» y dígitos sigue valiendo');
select is(pg_temp.q($$ select confirma_tel from public.wa_codigos where persona_id = 'a0000000-0000-4000-8000-000000000003' $$), '+18095550003', 'Y la espera es por ese teléfono');
select is(pg_temp.llega('18095550003', 'SÍ', 'w-5', null) ->> 'accion', 'vinculado', 'Su SÍ conecta como siempre');
select is(pg_temp.fila(3), '+18095550003|true|-|false|true', 'Junior queda conectado por teléfono');

-- ===== 13. Borrar la cuenta suelta el BSUID =====
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.borrar_mi_cuenta() $$, 'Marisol (conectada con teléfono y BSUID) borra su cuenta');
reset role;
select is(pg_temp.q($$ select count(*) from public.personas_privado where wa_usuario = 'DO.PRUEBA0006' $$), '0', 'Su BSUID ya no está');
select pg_temp.codigo(5);
select is(pg_temp.llega(null, 'Mi código es ' || current_setting('t.c5'), 'del-1', 'DO.PRUEBA0006') ->> 'accion', 'por_confirmar', 'Ese BSUID queda libre para otra cuenta');

select * from finish();
rollback;
