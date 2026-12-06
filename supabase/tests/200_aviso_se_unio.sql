begin;
create extension if not exists pgtap with schema extensions;
select plan(23);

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

-- Marisol (06) organiza. Eddy (05) entra con la clave; Darío (02) ya estaba invitado por teléfono; Junior (03) y Ana (04) completan.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Aviso","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"primer_pago":"2027-12-06","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.clave', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select public.invitar(current_setting('t.s')::uuid, 'Darío', '809-555-0002', 1);

-- fila nueva
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select set_config('t.m5', public.unirse_con_clave(current_setting('t.clave'), 1)::text, true);
reset role;
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000006' and tipo = 'se_unio'), 1, 'Quien organiza recibe un aviso «se_unio»');
select is((select texto from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000006' and tipo = 'se_unio'),
          (select public.nombre_corto(trim(pe.nombre || ' ' || pe.apellido)) || ' se unió a Aviso' from public.personas pe where pe.id = 'a0000000-0000-4000-8000-000000000005'), 'con el nombre y apellido de quien entró y el del san');
select results_eq($$ select datos ->> 'san_id', datos ->> 'miembro_id' from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000006' and tipo = 'se_unio' $$,
  $$ values (current_setting('t.s'), current_setting('t.m5')) $$, 'Los datos traen el san y el miembro');
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000005'), 0, 'Quien entra no recibe ninguna');

-- fila que ya existía (invitado por teléfono)
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.m2', public.unirse_con_clave(current_setting('t.clave'), 1)::text, true);
reset role;
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000006' and tipo = 'se_unio' and datos ->> 'miembro_id' = current_setting('t.m2')), 1, 'Con la fila que ya existía, también un aviso');
select is((select texto from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000006' and datos ->> 'miembro_id' = current_setting('t.m2')),
          (select public.nombre_corto(trim(pe.nombre || ' ' || pe.apellido)) || ' se unió a Aviso' from public.personas pe where pe.id = 'a0000000-0000-4000-8000-000000000002'), 'con el nombre de la cuenta, no el de la invitación');
select is((select nombre from public.miembros where id = current_setting('t.m2')::uuid), 'Darío', 'y la fila conserva el nombre con que la invitaron');
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000002' and tipo = 'se_unio'), 0, 'Darío tampoco recibe aviso');

-- intentos fallidos: sin aviso
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.unirse_con_clave(current_setting('t.clave'), 1) $$, 'P0001', 'Ya estás en este san', 'Entrar dos veces se niega');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.unirse_con_clave('XXXX-XXXX-XXXX', 1) $$, 'P0001', 'Esa clave no existe o el san ya empezó', 'Una clave mala se niega');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.lleno', public.crear_san('{"nombre":"Lleno","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"primer_pago":"2027-12-06","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.clave2', (select clave from public.sanes where id = current_setting('t.lleno')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.unirse_con_clave(current_setting('t.clave2'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.unirse_con_clave(current_setting('t.clave2'), 1) $$, 'P0001', 'Solo quedan 0 números', 'Un san lleno se niega');
reset role;
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000006' and tipo = 'se_unio'), 3, 'Los intentos fallidos no dejaron avisos (solo los 3 de entradas buenas)');

-- mis_avisos
insert into public.notificaciones (persona_id, tipo, texto, creada)
  values ('a0000000-0000-4000-8000-000000000006', 'prueba', 'La más nueva', now() + interval '1 hour'),
         ('a0000000-0000-4000-8000-000000000003', 'prueba', 'De Junior', now());
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from public.mis_avisos()), 4, 'mis_avisos trae solo los míos (4)');
select is((select texto from public.mis_avisos() limit 1), 'La más nueva', 'más nuevos primero');
select is((select count(*)::int from public.mis_avisos(1)), 1, 'Con límite 1, una fila');
select is((select count(*)::int from public.mis_avisos(0)), 1, 'Con límite 0 se acota a 1');
select is((select count(*)::int from public.mis_avisos(null)), 4, 'Con límite nulo, el normal');
select is((select bool_and(not leida) from public.mis_avisos()), true, 'Todos sin leer');
select public.marcar_leidas();
select is((select bool_and(leida) from public.mis_avisos()), true, 'Tras marcar_leidas, leída es verdadero');
select is((select count(*)::int from public.mis_avisos() where tipo = 'se_unio' and datos ? 'san_id'), 3, 'y los datos llegan');
reset role;
insert into public.notificaciones (persona_id, tipo, texto) select 'a0000000-0000-4000-8000-000000000004', 'prueba', 'n' || i from generate_series(1, 250) i;
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select is((select count(*)::int from public.mis_avisos(999)), 200, 'Con límite 999 se acota a 200');
select is((select count(*)::int from public.mis_avisos()), 50, 'Por defecto, 50');
select pg_temp.como(null);
select throws_ok($$ select * from public.mis_avisos() $$, '42501', null, 'Sin sesión no se lee');

select * from finish();
rollback;
