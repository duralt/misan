begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- Marisol (06) organiza un san con dos personas sin la app; una pide salir y se propone un relevo SIN cuenta.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Relevo","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select public.armar_san(current_setting('t.s')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"},{"n":3,"fecha":"2027-12-20"}]'::jsonb,
 '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},{"nombre":"S1","numeros":1,"sin_app":true,"cobros":[{"n":2,"numeros":1,"pedido":true}]},{"nombre":"S2","numeros":1,"sin_app":true,"cobros":[{"n":3,"numeros":1,"pedido":true}]}]'::jsonb);
select public.activar_san(current_setting('t.s')::uuid);
select set_config('t.sal', public.pedir_salida(current_setting('t.s')::uuid, (select id from public.miembros where nombre = 'S2' and san_id = current_setting('t.s')::uuid))::text, true);
select public.tomar_numero(current_setting('t.sal')::uuid, 'Relevo', '+18095550777');
select is((select estado from public.salidas where id = current_setting('t.sal')::uuid), 'esperando_persona', 'La salida espera a un relevo que todavía no tiene cuenta');

-- cualquier otra cuenta (con su propio celular validado o sin celular) se niega
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.responder_salida(current_setting('t.sal')::uuid, true) $$, 'P0001', 'Esa salida no es para ti', 'Una cuenta ajena no acepta por el relevo');
select throws_ok($$ select public.responder_salida(current_setting('t.sal')::uuid, false) $$, 'P0001', 'Esa salida no es para ti', 'ni rechaza por él');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.responder_salida(current_setting('t.sal')::uuid, true) $$, 'P0001', 'Esa salida no es para ti', 'Ni quien organiza responde por el relevo');
reset role;
update public.personas_privado set telefono = null, telefono_validado_en = null where persona_id = 'a0000000-0000-4000-8000-000000000002';
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.responder_salida(current_setting('t.sal')::uuid, true) $$, 'P0001', 'Esa salida no es para ti', 'Una cuenta sin celular tampoco');
reset role;
select is((select persona_id from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Relevo'), null, 'El relevo sigue sin dueño');

-- quien tiene ese celular validado sí responde
select public.fijar_telefono_validado('a0000000-0000-4000-8000-000000000003', '+18095550777');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.responder_salida(current_setting('t.sal')::uuid, true) $$, 'Quien tiene ese celular sí acepta');
select * from finish();
rollback;
