begin;
create extension if not exists pgtap with schema extensions;
select plan(30);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.clave(d uuid) returns text language sql security definer as $$ select clave from public.divisiones where id = d $$;
create function pg_temp.pers(d uuid) returns uuid language sql security definer as $$ select persona_id from public.divisiones where id = d $$;
create function pg_temp.nuevo(nombre text, cupo int, tope_p text default 'null') returns void language plpgsql as $f$
declare v uuid;
begin
  perform pg_temp.como(pg_temp.p(6));
  v := public.crear_san(('{"nombre":"' || nombre || '","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":' || cupo || ',"numeros_por_fecha":2,"tope_por_persona":2,"primer_pago":"2027-06-07","mis_numeros":2,"entran_solos":true}')::jsonb);
  perform set_config('t.s', v::text, true);
  perform set_config('t.c', (select clave from public.sanes where id = v), true);
  perform pg_temp.como(pg_temp.p(2));
  perform public.unirse_con_clave(current_setting('t.c'), 2);
end $f$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);
-- ningún celular está validado: así pasa hoy en producción
update public.personas_privado set telefono_validado_en = null;

-- =====================================================================
-- san en formación
-- =====================================================================
select pg_temp.nuevo('Clave F', 4);
select set_config('t.d', public.pedir_division(current_setting('t.s')::uuid, 'Berta Lora', '809-555-0777', 1)::text, true);
select is(pg_temp.clave(current_setting('t.d')::uuid) is not null, true, 'Pedir crea una clave');
select is(pg_temp.clave(current_setting('t.d')::uuid) ~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4}(-[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4}){2}$', true, 'de 12 caracteres de un alfabeto de 32');
select set_config('t.k', pg_temp.clave(current_setting('t.d')::uuid), true);
select is((select clave from public.mis_divisiones(current_setting('t.s')::uuid)), current_setting('t.k'), 'A ve la clave en mis_divisiones');
select pg_temp.como(pg_temp.p(6));
select is((select clave from public.mis_divisiones(current_setting('t.s')::uuid)), current_setting('t.k'), 'O también');
-- una cuenta cualquiera (04) con la clave
select pg_temp.como(pg_temp.p(4));
select is((select count(*)::int from public.mis_divisiones()), 0, 'Sin la clave, 04 no ve nada');
select is((select count(*)::int from public.ver_division(current_setting('t.k'))), 1, 'Con la clave ve la división');
select is((select count(*)::int from public.ver_division(lower(current_setting('t.k')))), 1, 'sin importar mayúsculas');
select is((select (para_nombre is null and para_telefono is null and de_miembro_id is null and numeros_quedan is null and cuota_a is null and llega_a is null and clave is null)::text
           || '/' || san_nombre || '/' || numeros || '/' || estado || '/' || puedo_responder || '/' || mi_papel from public.ver_division(current_setting('t.k'))),
  'true/Clave F/1.0/esperando/true/me_invitan', 'Ve lo permitido: ni teléfonos ni datos de otros');
select is((select count(*)::int from public.ver_division('AAAA-AAAA-AAAA')), 0, 'Clave mala: cero filas');
select is((select count(*)::int from public.ver_division(null)), 0, 'Nula: cero filas');
select throws_ok($$ select public.responder_division_con_clave('AAAA-AAAA-AAAA', true) $$, 'P0001', 'Esa invitación no existe', 'Responder con clave mala: error');
-- quien divide
select pg_temp.como(pg_temp.p(2));
select is((select puedo_responder::text || '/' || mi_papel from public.ver_division(current_setting('t.k'))), 'false/divido', 'Quien divide la ve, sin poder responder');
select throws_ok($$ select public.responder_division_con_clave(current_setting('t.k'), true) $$, 'P0001', 'Esa división la pediste tú', 'Quien divide no responde');
-- por teléfono sigue como antes: sin celular validado no se reconoce
select pg_temp.como(pg_temp.p(4));
select throws_ok($$ select public.responder_division_persona(current_setting('t.d')::uuid, true) $$, 'P0001', 'Esa división no es para ti', 'Por teléfono sigue igual (y sin validar no sirve)');
-- ya miembro
-- acepta 04
select pg_temp.como(pg_temp.p(4));
select is(public.responder_division_con_clave(current_setting('t.k'), true), 'aceptada_por_persona', '04 acepta con la clave');
select is(pg_temp.pers(current_setting('t.d')::uuid), pg_temp.p(4), 'queda enlazada a su cuenta') ;
select is((select mi_papel || '/' || puedo_responder from public.mis_divisiones()), 'me_invitan/false', 'Ahora la ve en mis_divisiones como B');
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ select public.responder_division_con_clave(current_setting('t.k'), true) $$, 'P0001', 'Esa invitación ya la respondió otra persona', 'Una segunda cuenta no puede');
select is((select count(*)::int from public.ver_division(current_setting('t.k')) where puedo_responder), 0, 'y ya no le sale para responder');
select pg_temp.como(pg_temp.p(4));
select throws_ok($$ select public.responder_division_con_clave(current_setting('t.k'), true) $$, 'P0001', 'Esa división ya no espera tu respuesta', 'La misma cuenta tampoco repite');
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.responder_division(current_setting('t.d')::uuid, true) $$, 'O aprueba');
select is((select estado from public.mis_divisiones() where id = current_setting('t.d')::uuid), 'aceptada', 'Con las dos aprobaciones se aplica');

-- O aprueba primero y después la persona responde con la clave: se aplica de una vez
select pg_temp.nuevo('Clave G', 4);
select set_config('t.d', public.pedir_division(current_setting('t.s')::uuid, 'Berta Lora', '809-555-0777', 1)::text, true);
select set_config('t.k', pg_temp.clave(current_setting('t.d')::uuid), true);
select pg_temp.como(pg_temp.p(6));
select public.responder_division(current_setting('t.d')::uuid, true);
select pg_temp.como(pg_temp.p(4));
select is(public.responder_division_con_clave(current_setting('t.k'), true), 'aceptada', 'Si O ya aprobó, la respuesta con clave aplica la división');
-- rechazo
select pg_temp.nuevo('Clave H', 4);
select set_config('t.d', public.pedir_division(current_setting('t.s')::uuid, 'Berta Lora', '809-555-0777', 1)::text, true);
select set_config('t.k', pg_temp.clave(current_setting('t.d')::uuid), true);
select pg_temp.como(pg_temp.p(4));
select is(public.responder_division_con_clave(current_setting('t.k'), false), 'rechazada', 'Si no acepta: rechazada');
-- ya es miembro
select pg_temp.nuevo('Clave I', 4);
select set_config('t.d', public.pedir_division(current_setting('t.s')::uuid, 'Berta Lora', '809-555-0777', 1)::text, true);
select set_config('t.k', pg_temp.clave(current_setting('t.d')::uuid), true);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.responder_division_con_clave(current_setting('t.k'), true) $$, 'P0001', 'Esa persona ya está en este san.', 'Quien ya está en el san no entra otra vez');

-- =====================================================================
-- san empezado: B entra por clave y le toca pagar
-- =====================================================================
select pg_temp.como(pg_temp.p(6));
select set_config('t.s', public.crear_san('{"nombre":"Clave J","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"primer_pago":"2027-06-07","mis_numeros":2,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como(pg_temp.p(2));
select public.unirse_con_clave(current_setting('t.c'), 2);
select pg_temp.como(pg_temp.p(6));
select public.sortear_reparto(current_setting('t.s')::uuid);
select public.activar_san(current_setting('t.s')::uuid);
reset role;
select set_config('t.m2', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = pg_temp.p(2)), true);
select set_config('t.m6', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = pg_temp.p(6)), true);
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, revisado)
  values ((select fecha_id from public.cobros where miembro_id = current_setting('t.m6')::uuid), current_setting('t.m2')::uuid, current_setting('t.m6')::uuid, 'cuota', 2000, 'confirmado', now());
select pg_temp.como(pg_temp.p(2));
select set_config('t.d', public.pedir_division(current_setting('t.s')::uuid, 'Berta Lora', '809-555-0777', 1)::text, true);
select set_config('t.k', pg_temp.clave(current_setting('t.d')::uuid), true);
select pg_temp.como(pg_temp.p(5));
select is((select san_empezado || '/' || monto || '/' || falta from public.ver_division(current_setting('t.k'))), 'true/1000/1000', 'Con el san empezado ve cuánto tendría que pagar');
select public.responder_division_con_clave(current_setting('t.k'), true);
select pg_temp.como(pg_temp.p(6));
select public.responder_division(current_setting('t.d')::uuid, true);
select pg_temp.como(pg_temp.p(5));
select is((select estado || '/' || mi_papel || '/' || puedo_pagar from public.mis_divisiones(current_setting('t.s')::uuid)), 'por_devolver/me_invitan/true', 'La persona que entró por la clave ve la división y puede pagar');
select lives_ok($$ select public.pagar_devolucion_division(current_setting('t.d')::uuid, 1000) $$, 'y paga');

-- =====================================================================
-- permisos
-- =====================================================================
reset role;
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'
            and p.proname in ('ver_division', 'responder_division_con_clave', 'mis_divisiones')
            and (has_function_privilege('anon', p.oid, 'execute') or coalesce(p.proacl::text, '') ~ '(^\{|,)=X' or not has_function_privilege('authenticated', p.oid, 'execute'))), 0, 'anon y public no ejecutan; authenticated sí');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'
            and p.proname in ('division_responder_persona', 'divisiones_vista')
            and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'))), 0, 'las internas no las ejecuta nadie de afuera');
select * from finish();
rollback;
