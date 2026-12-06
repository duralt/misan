begin;
create extension if not exists pgtap with schema extensions;
select plan(45);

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

-- Ana (04) no tiene celular; Darío (02) tiene el suyo SIN validar; Junior (03) y Eddy (05) lo tienen validado; Marisol (06) organiza.
update public.personas_privado set telefono = null, telefono_validado_en = null where persona_id = 'a0000000-0000-4000-8000-000000000004';
update public.personas_privado set telefono_validado_en = null where persona_id = 'a0000000-0000-4000-8000-000000000002';

select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select is((select count(*)::int from public.mi_celular()), 0, 'Sin celular: cero filas');
select is(public.guardar_mi_telefono('809-555-0099'), '+18095550099', 'Guarda un número dominicano y lo devuelve en E.164');
select results_eq($$ select telefono, validado from public.mi_celular() $$, $$ values ('+18095550099'::text, false) $$, 'mi_celular lo trae sin validar');
select is(public.mi_telefono(), null, 'mi_telefono sigue devolviendo solo el validado');
select is(public.guardar_mi_telefono('+1 829 555 0098'), '+18295550098', 'Cambia de número (sin validar)');
select is((select telefono from public.mi_celular()), '+18295550098', 'y mi_celular lo refleja');
select throws_ok($$ select public.guardar_mi_telefono('abc') $$, 'P0001', 'Ese número necesita el código del país.', 'Un formato malo se niega');
select throws_ok($$ select public.guardar_mi_telefono('12') $$, 'P0001', 'Ese número necesita el código del país.', 'Uno demasiado corto también');
select throws_ok($$ select public.guardar_mi_telefono('+18095550003') $$, 'P0001', 'Ese número ya está en otra cuenta.', 'El de otra cuenta validada se niega');
select throws_ok($$ select public.guardar_mi_telefono('809 555 0002') $$, 'P0001', 'Ese número ya está en otra cuenta.', 'El de otra cuenta sin validar también');
select is((select telefono from public.mi_celular()), '+18295550098', 'Los rechazos no cambiaron nada');
select is(public.guardar_mi_telefono('+18295550098'), '+18295550098', 'Guardar el mismo número no falla');
select is(public.guardar_mi_telefono(null), null, 'Nulo borra el celular sin validar');
select is((select count(*)::int from public.mi_celular()), 0, 'y ya no hay celular');
select is(public.guardar_mi_telefono('+18095550077'), '+18095550077', 'Guarda otro');
select is(public.guardar_mi_telefono('   '), null, 'Vacío también borra');
select is((select count(*)::int from public.mi_celular()), 0, 'y no queda ninguno');

-- con el celular validado no se cambia ni se borra
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select results_eq($$ select telefono, validado from public.mi_celular() $$, $$ values ('+18095550005'::text, true) $$, 'Eddy ve su celular validado');
select throws_ok($$ select public.guardar_mi_telefono('+18095550088') $$, 'P0001', 'Tu celular ya está validado; todavía no se puede cambiar.', 'Cambiar uno validado se niega');
select throws_ok($$ select public.guardar_mi_telefono(null) $$, 'P0001', 'Tu celular ya está validado; todavía no se puede cambiar.', 'Borrar uno validado se niega');
select is(public.guardar_mi_telefono('809-555-0005'), '+18095550005', 'Mandar el mismo validado no hace nada y lo devuelve');
select is((select validado from public.mi_celular()), true, 'y sigue validado');

-- anon no ejecuta
select pg_temp.como(null);
select throws_ok($$ select public.mi_celular() $$, '42501', null, 'anon no ejecuta mi_celular');
select throws_ok($$ select public.guardar_mi_telefono('+18095550001') $$, '42501', null, 'anon no ejecuta guardar_mi_telefono');

-- un celular SIN validar no da nada
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Cerrado","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.m', public.invitar(current_setting('t.s')::uuid, 'Ana por teléfono', '+18095550077', 1)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select is(public.guardar_mi_telefono('+18095550077'), '+18095550077', 'Ana guarda el número al que la invitaron');
select is(public.mi_telefono(), null, 'sin validar, mi_telefono no lo da');
reset role;
select is(public.persona_por_telefono('+18095550077'), null, 'persona_por_telefono no la encuentra');
select is((select persona_id from public.miembros where id = current_setting('t.m')::uuid), null, 'La invitación por teléfono sigue sin dueña');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select throws_ok($$ select public.unirse_con_clave((select clave from public.sanes where id = current_setting('t.s')::uuid), 1) $$, 'P0001', null, 'No entra a un san por invitación con un número sin validar');

-- «ese es tu propio número» (validado o no)
select set_config('t.a', public.crear_san('{"nombre":"De Ana","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select public.invitar(current_setting('t.a')::uuid, 'Yo misma', '+18095550077', 1) $$, 'P0001', 'Ese número es el tuyo', 'invitar rechaza mi propio número sin validar');
select throws_ok($$ select public.invitar(current_setting('t.a')::uuid, 'Yo misma', '+18095550077', 1, true) $$, 'P0001', 'Ese número es el tuyo', 'también como persona sin la app');
select throws_ok($$ select public.armar_san(current_setting('t.a')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},{"nombre":"Zeta","telefono":"+18095550077","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]}]'::jsonb) $$,
  'P0001', 'El teléfono de Zeta es el tuyo', 'armar_san rechaza mi propio número sin validar');
select set_config('t.o', public.invitar(current_setting('t.a')::uuid, 'Otra', '+18095550066', 1)::text, true);
select throws_ok($$ select public.poner_telefono(current_setting('t.o')::uuid, '+18095550077') $$, 'P0001', 'Ese es tu propio número.', 'poner_telefono rechaza mi propio número sin validar');
select lives_ok($$ select public.poner_telefono(current_setting('t.o')::uuid, '+18095550055') $$, 'y uno ajeno sí lo acepta');

-- cuando otra persona valida ese número, a Ana se le quita y la invitación pasa a la nueva dueña
reset role;
select public.fijar_telefono_validado('a0000000-0000-4000-8000-000000000002', '+18095550077');
select is((select telefono from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000004'), null, 'Al validarlo otra cuenta, a Ana se le quita');
select is((select persona_id from public.miembros where id = current_setting('t.m')::uuid), 'a0000000-0000-4000-8000-000000000002'::uuid, 'y la invitación por teléfono es de quien lo validó');

-- armar_san con p_cupo: el cambio de cupo y el armado, en una sola transacción
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.c', public.crear_san('{"nombre":"Cupo","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select public.armar_san(current_setting('t.c')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"},{"n":3,"fecha":"2027-12-20"},{"n":4,"fecha":"2027-12-27"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},{"nombre":"P1","telefono":"+18095550041","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"P2","telefono":"+18095550041","numeros":1,"cobros":[{"n":3,"numeros":1,"pedido":true}]},{"nombre":"P3","telefono":"+18095550043","numeros":1,"cobros":[{"n":4,"numeros":1,"pedido":true}]}]'::jsonb, 4) $$,
  'P0001', 'Hay un teléfono repetido', 'Con p_cupo y un teléfono repetido el armado falla');
select is((select cupo from public.sanes where id = current_setting('t.c')::uuid), 3, 'y el cupo queda como estaba');
select throws_ok($$ select public.armar_san(current_setting('t.c')::uuid, '[]'::jsonb, '[]'::jsonb, 1) $$, 'P0001', 'El san necesita al menos 2 lugares.', 'Un p_cupo malo da el mismo error de cambiar_cupo');
select lives_ok($$ select public.armar_san(current_setting('t.c')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"},{"n":3,"fecha":"2027-12-20"},{"n":4,"fecha":"2027-12-27"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},{"nombre":"P1","telefono":"+18095550041","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"P2","telefono":"+18095550042","numeros":1,"cobros":[{"n":3,"numeros":1,"pedido":true}]},{"nombre":"P3","telefono":"+18095550043","numeros":1,"cobros":[{"n":4,"numeros":1,"pedido":true}]}]'::jsonb, 4) $$,
  'Con p_cupo mayor y un armado bueno todo pasa');
select is((select cupo from public.sanes where id = current_setting('t.c')::uuid), 4, 'el cupo cambió');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.c')::uuid), 4, 'y las cuatro personas quedaron');
select throws_ok($$ select public.armar_san(current_setting('t.c')::uuid, '[]'::jsonb, '[]'::jsonb, 3) $$, 'P0001', 'Ya hay 4 números ocupados: no puede haber menos lugares.', 'Un p_cupo menor que la gente dentro da el error de cambiar_cupo');
select throws_ok($$ select public.armar_san('00000000-0000-0000-0000-000000000000', '[]'::jsonb, '[]'::jsonb, 3) $$, 'P0001', 'Solo quien organiza puede armar el san', 'Un san ajeno con p_cupo se niega igual');
select is((select count(*)::int from pg_proc where proname = 'armar_san' and pronamespace = 'public'::regnamespace), 1, 'Queda una sola firma de armar_san');
select * from finish();
rollback;
