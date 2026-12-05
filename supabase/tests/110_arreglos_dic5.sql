begin;
create extension if not exists pgtap with schema extensions;
select plan(56);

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

-- Cuentas nuevas: 81 y 82 con teléfono SIN confirmar; 83 sin confirmar (se confirma luego); 84 y 85 para el choque de teléfonos
insert into auth.users (id, instance_id, aud, role, email, phone, raw_user_meta_data)
select ('a0000000-0000-4000-8000-00000000' || n)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'cuenta' || n || '@misan.test', '1809555' || n, jsonb_build_object('nombre', 'Cuenta' || n, 'apellido', 'Prueba')
from (values ('0081'), ('0082'), ('0083'), ('0084')) v(n);

-- =====================================================================
-- 1 · Teléfono validado
-- =====================================================================
select is((select telefono_validado_en from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000081'), null::timestamptz,
  'Un teléfono sin confirmar no queda validado');
select is((select telefono_validado_en is not null from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000002'), true,
  'Las cuentas con teléfono confirmado nacen validadas');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.v', public.crear_san('{"nombre":"Invitar","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":4,"primer_pago":"2027-05-03","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.s', public.crear_san('{"nombre":"Validar","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"orden":"a_mano","primer_pago":"2027-05-03","mis_numeros":2}'::jsonb)::text, true);
select set_config('t.g', '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2}]},{"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":2,"cobros":[{"n":2,"numeros":2}]}]', true);
select lives_ok($$ select public.invitar(current_setting('t.v')::uuid, 'Sin validar', '809-555-0081', 1) $$, 'Se invita al teléfono de una cuenta sin validar');
select is((select persona_id from public.miembros where nombre = 'Sin validar'), null::uuid, 'La invitación no se enlaza a un teléfono sin validar');
select pg_temp.como('a0000000-0000-4000-8000-000000000081');
select throws_ok($$ select public.responder_invitacion((select id from public.miembros where nombre = 'Sin validar'), true) $$,
  'P0001', 'Esa invitación no es tuya', 'Sin validar, no acepta la invitación');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select is((select count(*)::int from public.buscar_por_telefono(array['+18095550081', '+18095550002'])), 1, 'La búsqueda solo devuelve teléfonos validados');
select throws_ok($$ select public.validar_telefono('a0000000-0000-4000-8000-000000000081', '809-555-0081') $$, '42501', null, 'authenticated no puede validar teléfonos');
select is((select has_function_privilege('anon', 'public.validar_telefono(uuid,text)', 'execute')), false, 'anon tampoco');
select is((select has_function_privilege('service_role', 'public.validar_telefono(uuid,text)', 'execute')), true, 'service_role sí');
reset role;
select lives_ok($$ select public.validar_telefono('a0000000-0000-4000-8000-000000000081', '809-555-0081') $$, 'El servidor valida el teléfono');
select is((select persona_id from public.miembros where nombre = 'Sin validar'), 'a0000000-0000-4000-8000-000000000081'::uuid, 'Al validar se enlaza la invitación');
select pg_temp.como('a0000000-0000-4000-8000-000000000081');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros where nombre = 'Sin validar'), true) $$, 'Ya validado, acepta');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select is((select count(*)::int from public.buscar_por_telefono(array['+18095550081'])), 1, 'Y ahora lo encuentran');
reset role;
select throws_ok($$ select public.validar_telefono('a0000000-0000-4000-8000-000000000083', '809-555-0081') $$,
  'P0001', 'Ese teléfono ya está validado en otra cuenta', 'Un teléfono validado no queda en dos personas');
-- la confirmación de la cuenta también valida
update auth.users set phone_confirmed_at = now() where id = 'a0000000-0000-4000-8000-000000000083';
select is((select telefono_validado_en is not null from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000083'), true,
  'Confirmar el teléfono de la cuenta lo valida');
-- quien tenía el número sin validar lo pierde cuando otra persona lo valida
select lives_ok($$ select public.validar_telefono('a0000000-0000-4000-8000-000000000082', '809-555-0090') $$, 'Se valida otro teléfono');
select is((select telefono from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000082'), '+18095550090', 'Queda guardado normalizado');

-- Divisiones: sin validar no ve ni acepta
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
-- =====================================================================
-- 2 · Semilla del sorteo dada por el servidor
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.pedir_semilla(current_setting('t.s')::uuid, current_setting('t.g')::jsonb) $$,
  'P0001', 'Solo quien organiza pide el sorteo', 'Solo quien organiza pide la semilla');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.armar_san(current_setting('t.s')::uuid, '[{"n":1,"fecha":"2027-05-03"},{"n":2,"fecha":"2027-05-10"}]'::jsonb, current_setting('t.g')::jsonb, 'inventada') $$,
  'P0001', 'La lista cambió: pide el sorteo otra vez.', 'Una semilla inventada se rechaza');
select set_config('t.sem1', public.pedir_semilla(current_setting('t.s')::uuid, current_setting('t.g')::jsonb), true);
select is(public.pedir_semilla(current_setting('t.s')::uuid, current_setting('t.g')::jsonb), current_setting('t.sem1'), 'La misma lista da la misma semilla');
select is((select count(*)::int from public.semillas_sorteo where san_id = current_setting('t.s')::uuid), 1, 'Y no cuenta otro intento');
select set_config('t.g2', jsonb_set(current_setting('t.g')::jsonb, '{1,pedido}', 'true')::text, true);
select set_config('t.sem2', public.pedir_semilla(current_setting('t.s')::uuid, current_setting('t.g2')::jsonb), true);
select isnt(current_setting('t.sem2'), current_setting('t.sem1'), 'Una lista distinta da otra semilla');
select is((select count(*)::int from public.semillas_sorteo where san_id = current_setting('t.s')::uuid), 2, 'Y cuenta un intento más');
select throws_ok($$ select public.armar_san(current_setting('t.s')::uuid, '[{"n":1,"fecha":"2027-05-03"},{"n":2,"fecha":"2027-05-10"}]'::jsonb, current_setting('t.g')::jsonb, current_setting('t.sem1')) $$,
  'P0001', 'La lista cambió: pide el sorteo otra vez.', 'Solo vale la última semilla que dio el servidor');
select throws_ok($$ select public.armar_san(current_setting('t.s')::uuid, '[{"n":1,"fecha":"2027-05-03"},{"n":2,"fecha":"2027-05-10"}]'::jsonb,
    jsonb_set(current_setting('t.g2')::jsonb, '{1,numeros}', '1'), current_setting('t.sem2')) $$,
  'P0001', null, 'Con otra lista no vale (cambió la huella o los números)');
select is(public.pedir_semilla(current_setting('t.s')::uuid, current_setting('t.g')::jsonb), current_setting('t.sem1'), 'Volver a pedir la primera lista da la primera semilla');
select lives_ok($$ select public.armar_san(current_setting('t.s')::uuid, '[{"n":1,"fecha":"2027-05-03"},{"n":2,"fecha":"2027-05-10"}]'::jsonb, current_setting('t.g')::jsonb, current_setting('t.sem1')) $$,
  'Con la última semilla y la misma lista, se arma');
select is((public.ver_sorteo(current_setting('t.s')::uuid) -> 'preparaciones' ->> 'intentos')::int, 2, 'ver_sorteo dice cuántas veces se preparó');
select is(jsonb_array_length(public.ver_sorteo(current_setting('t.s')::uuid) -> 'preparaciones' -> 'detalle'), 2, 'Y cuándo');
reset role;
select throws_ok($$ update public.semillas_sorteo set semilla = 'x' where san_id = current_setting('t.s')::uuid $$,
  'P0001', 'Una semilla dada no se puede cambiar', 'La semilla dada es inmutable');

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where nombre = 'Darío Prueba' and san_id = current_setting('t.s')::uuid), true);
select lives_ok($$ select set_config('t.dv', public.pedir_division(current_setting('t.s')::uuid, 'Cuenta Cuatro', '809-555-0084', 1)::text, true) $$, 'Darío pide dividir con una cuenta sin validar');
select pg_temp.como('a0000000-0000-4000-8000-000000000084');
select is((select count(*)::int from public.divisiones), 0, 'Sin validar no ve la división');
select throws_ok($$ select public.responder_division_persona(current_setting('t.dv')::uuid, true) $$,
  'P0001', 'Esa división no es para ti', 'Ni la acepta');
reset role;
select public.validar_telefono('a0000000-0000-4000-8000-000000000084', '809-555-0084');
select pg_temp.como('a0000000-0000-4000-8000-000000000084');
select is((select count(*)::int from public.divisiones), 1, 'Validado, la ve');
select lives_ok($$ select public.responder_division_persona(current_setting('t.dv')::uuid, true) $$, 'Y la acepta');

-- movimientos anotados: cambio de fecha y división, después del sorteo
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.cambiar_fecha((select id from public.fechas where san_id = current_setting('t.s')::uuid and n = 2), '2027-05-12') $$, 'Se cambia una fecha después del sorteo');
select is((select count(*)::int from public.movimientos_sorteo where san_id = current_setting('t.s')::uuid and a_fecha = '2027-05-12'), 1, 'Queda anotado el cambio de fecha');
select lives_ok($$ select public.responder_division(current_setting('t.dv')::uuid, true) $$, 'Quien organiza acepta la división');
select is((select count(*)::int from public.movimientos_sorteo where san_id = current_setting('t.s')::uuid and de_fecha is null), 1, 'Queda anotada la persona que entró por la división');

-- rifa: ver_sorteo incluye las rifas; con medios o divisiones, no
select throws_ok($$ select public.crear_san('{"nombre":"R","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"medios":true,"orden":"rifa_cada_entrega","primer_pago":"2027-06-07"}'::jsonb) $$,
  'P0001', 'En un san que se rifa no se admite medio número.', 'Un san que se rifa no admite medios');
select set_config('t.r', public.crear_san('{"nombre":"Rifa","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"orden":"rifa_cada_entrega","primer_pago":"2027-06-07","mis_numeros":1}'::jsonb)::text, true);
select public.invitar(current_setting('t.r')::uuid, 'Darío Prueba', '809-555-0002', 1);
select public.invitar(current_setting('t.r')::uuid, 'Junior Prueba', '809-555-0003', 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.r')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.r')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.activar_san(current_setting('t.r')::uuid);
select lives_ok($$ select public.rifar_entrega((select id from public.fechas where san_id = current_setting('t.r')::uuid and n = 1)) $$, 'Se rifa la primera entrega');
select is(jsonb_array_length(public.ver_sorteo(current_setting('t.r')::uuid) -> 'rifas'), 1, 'ver_sorteo incluye la rifa');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.pedir_division(current_setting('t.r')::uuid, 'Otra Persona', '809-555-0091', 1) $$,
  'P0001', 'En un san que se rifa no se puede dividir un número.', 'En una rifa no se divide un número');

-- =====================================================================
-- 4 · Ganancia
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.gg', public.crear_san('{"nombre":"Gan2","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1001,"cupo":3,"ganancia_pct":3,"primer_pago":"2027-07-05","mis_numeros":1}'::jsonb)::text, true);
select public.armar_san(current_setting('t.gg')::uuid, '[{"n":1,"fecha":"2027-07-05"},{"n":2,"fecha":"2027-07-12"},{"n":3,"fecha":"2027-07-19"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1}]},{"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":1,"cobros":[{"n":2,"numeros":1}]},{"nombre":"Junior Prueba","telefono":"809-555-0003","numeros":1,"cobros":[{"n":3,"numeros":1}]}]'::jsonb);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.gg')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.gg')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.activar_san(current_setting('t.gg')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.f2', (select id::text from public.fechas where san_id = current_setting('t.gg')::uuid and n = 2), true);
select set_config('t.m2', (select id::text from public.miembros where san_id = current_setting('t.gg')::uuid limit 1), true);
select public.enviar_ganancia((select id from public.fechas where san_id = current_setting('t.gg')::uuid and n = 2));
select lives_ok($$ select public.enviar_ganancia((select id from public.fechas where san_id = current_setting('t.gg')::uuid and n = 2)) $$, 'Un segundo envío seguido pasa');
select is((select count(*)::int from public.pagos where tipo = 'ganancia' and fecha_id = (select id from public.fechas where san_id = current_setting('t.gg')::uuid and n = 2)), 1, 'Y no crea dos pagos de ganancia');
select results_eq($$ select bruto, ganancia, neto from public.lo_que_te_llega((select id from public.fechas where san_id = current_setting('t.gg')::uuid and n = 2),
    (select id from public.miembros where san_id = current_setting('t.gg')::uuid and persona_id = auth.uid())) $$,
  $$ values (3003, 90, 1912) $$, 'lo_que_te_llega da el neto');
reset role;
select throws_ok($$ insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto)
  select p.fecha_id, p.de_miembro_id, p.para_miembro_id, 'ganancia', 5 from public.pagos p where p.tipo = 'ganancia' limit 1 $$,
  '23505', null, 'La base no deja dos pagos de ganancia por fecha y persona');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select * from public.lo_que_te_llega(current_setting('t.f2')::uuid, current_setting('t.m2')::uuid) $$,
  'P0001', 'No eres miembro de este san', 'Alguien de fuera no ve lo que le llega a otro');

-- =====================================================================
-- 5 · Dividir: tope y pendiente_cuadre (Contabilidad: Yokasta 5, tope 5)
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.activar_san('b0000000-0000-4000-8000-000000000002');
reset role;
update public.sanes set tope_por_persona = 1 where id = 'b0000000-0000-4000-8000-000000000002';
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.pedir_division('b0000000-0000-4000-8000-000000000002', 'Nuevo', '809-555-0092', 2) $$,
  'P0001', 'Pasa el tope de 1 por persona', 'La parte de la persona nueva respeta el tope');
reset role;
update public.sanes set tope_por_persona = 5 where id = 'b0000000-0000-4000-8000-000000000002';
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select set_config('t.p1', public.pedir_division('b0000000-0000-4000-8000-000000000002', 'Cuenta Dos', '809-555-0090', 2)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000082');
select public.responder_division_persona(current_setting('t.p1')::uuid, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.responder_division(current_setting('t.p1')::uuid, true);
select is((select estado from public.divisiones where id = current_setting('t.p1')::uuid), 'pendiente_cuadre', 'Con el san andando queda pendiente de cuadre');
select throws_ok($$ select public.responder_division(current_setting('t.p1')::uuid, true) $$,
  'P0001', 'Esa división espera el cuadre: solo se puede rechazar', 'Quien organiza no la acepta mientras espera el cuadre');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select lives_ok($$ select public.cancelar_division(current_setting('t.p1')::uuid) $$, 'Quien la pidió cancela la pendiente');
select is((select estado from public.divisiones where id = current_setting('t.p1')::uuid), 'cancelada', 'Queda cancelada y libre para otra');
select set_config('t.p2', public.pedir_division('b0000000-0000-4000-8000-000000000002', 'Cuenta Dos', '809-555-0090', 2)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000082');
select public.responder_division_persona(current_setting('t.p2')::uuid, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.responder_division(current_setting('t.p2')::uuid, true);
select lives_ok($$ select public.responder_division(current_setting('t.p2')::uuid, false) $$, 'Quien organiza rechaza la pendiente');
select is((select estado from public.divisiones where id = current_setting('t.p2')::uuid), 'no_aceptada', 'Queda no aceptada');

-- =====================================================================
-- 6 · Borrador con datos raros se guarda y se lee
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select set_config('t.b', public.guardar_borrador(null, 'Raro', '{"gente":[{"nombre":"X","numeros":1.5,"cobros":[{"n":1},{"n":2}]}]}'::jsonb)::text, true);
select lives_ok($$ select public.leer_borrador(current_setting('t.b')::uuid) $$, 'Un borrador con cantidades raras se guarda y se lee (la validación real es al armar)');

select * from finish();
rollback;
