begin;
create extension if not exists pgtap with schema extensions;
select plan(36);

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

-- =====================================================================
-- Normalizar: E.164 de cualquier país
-- =====================================================================
select is(public.normalizar_telefono('+34612345678'), '+34612345678', 'España ya en E.164');
select is(public.normalizar_telefono('+52 (55) 1234-5678'), '+525512345678', 'México con espacios, paréntesis y guión');
select is(public.normalizar_telefono('+1 809 555 0002'), '+18095550002', '+1 809');
select is(public.normalizar_telefono('+1 787 555 1234'), '+17875551234', '+1 787 (Puerto Rico)');
select is(public.normalizar_telefono('0034 612 345 678'), '+34612345678', 'Con 00 delante');
select is(public.normalizar_telefono('809-555-0002'), '+18095550002', '10 dígitos dominicanos');
select is(public.normalizar_telefono('(829) 555-0100'), '+18295550100', 'Con 829');
select is(public.normalizar_telefono('1-787-555-1234'), '+17875551234', '11 dígitos con 1 y un área de Norteamérica');
select is(public.normalizar_telefono('612345678'), null, 'Uno ambiguo (sin código del país) se rechaza');
select is(public.normalizar_telefono('+1234567'), null, 'Demasiado corto');
select is(public.normalizar_telefono('+1234567890123456'), null, 'Demasiado largo');
select is(public.normalizar_telefono('+0123456789'), null, 'Sin cero después del +');
select is(public.normalizar_telefono('+34 6123 abc'), null, 'Con letras no vale');
select is(public.normalizar_telefono_cuenta('34612345678'), '+34612345678', 'Lo que guarda la cuenta (sin +) también');
select throws_ok($$ select public.telefono_o_error('612345678') $$, 'P0001', 'Ese número necesita el código del país.', 'El error dice que falta el código del país');

-- La máscara
select is(public.enmascarar_telefono('+34612345678'), '+34' || repeat('•', 7) || '78', 'Máscara de España: código y dos últimos dígitos');
select is(public.enmascarar_telefono('+18095550002'), '+1' || repeat('•', 8) || '02', 'Máscara de +1');
select is(public.enmascarar_telefono('+525512345678'), '+52' || repeat('•', 8) || '78', 'Máscara de México');

-- La restricción
select throws_ok($$ update public.personas_privado set telefono = '5551234567' where persona_id = 'a0000000-0000-4000-8000-000000000002' $$,
  '23514', null, 'La base rechaza un teléfono sin +');
select throws_ok($$ update public.personas_privado set telefono = '+0123456789' where persona_id = 'a0000000-0000-4000-8000-000000000002' $$,
  '23514', null, 'Ni con cero después del +');

-- =====================================================================
-- Invitar y aceptar con España; dividir con México; buscar
-- =====================================================================
insert into auth.users (id, instance_id, aud, role, email, phone, phone_confirmed_at, raw_user_meta_data)
values ('a0000000-0000-4000-8000-000000000101', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ana@misan.test', '34612345678', now(), '{"nombre":"Ana","apellido":"Prueba"}'),
       ('a0000000-0000-4000-8000-000000000102', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'luis@misan.test', '525512345678', now(), '{"nombre":"Luis","apellido":"Prueba"}');
select is((select telefono from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000101'), '+34612345678', 'La cuenta de España nace con su número en E.164');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Mundo","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"primer_pago":"2027-12-06","mis_numeros":2}'::jsonb)::text, true);
select lives_ok($$ select public.invitar(current_setting('t.s')::uuid, 'Ana Prueba', '+34 612 345 678', 2) $$, 'Se invita con un número de España');
select is((select c.telefono from public.miembros_contacto c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.s')::uuid and m.nombre = 'Ana Prueba'), '+34612345678', 'Queda en E.164');
select throws_ok($$ select public.invitar(current_setting('t.s')::uuid, 'Otra', '0034612345678', 1) $$, 'P0001', null, 'El mismo número escrito con 00 es el mismo: ya está en este san');
select pg_temp.como('a0000000-0000-4000-8000-000000000101');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = auth.uid()), true) $$, 'Ana, desde España, acepta (se enlazó por el E.164)');
select lives_ok($$ select set_config('t.dv', public.pedir_division(current_setting('t.s')::uuid, 'Luis Prueba', '+52 55 1234 5678', 1)::text, true) $$, 'Ana divide con un número de México');
select is((select telefono from public.divisiones where id = current_setting('t.dv')::uuid), '+525512345678', 'La división guarda el E.164');
select pg_temp.como('a0000000-0000-4000-8000-000000000102');
select lives_ok($$ select public.responder_division_persona(current_setting('t.dv')::uuid, true) $$, 'Luis, desde México, la acepta');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select count(*)::int from public.buscar_por_telefono(array['+34612345678', '0034 612 345 678', '+19999999999'])), 1, 'buscar_por_telefono entiende E.164 y el 00');

-- =====================================================================
-- por a null y pedido_por
-- =====================================================================
reset role;
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data)
values ('a0000000-0000-4000-8000-000000000103', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'borrar@misan.test', '{"nombre":"Borrar","apellido":"Prueba"}');
insert into public.movimientos_sorteo (san_id, tipo, nombre, por, por_nombre) values (current_setting('t.s')::uuid, 'sale', 'X', 'a0000000-0000-4000-8000-000000000103', 'Borrar Prueba');
select lives_ok($$ delete from public.personas where id = 'a0000000-0000-4000-8000-000000000103' $$, 'Se borra a una persona que aparece en un movimiento');
select is((select por from public.movimientos_sorteo where nombre = 'X' and san_id = current_setting('t.s')::uuid), null::uuid, 'El movimiento queda con por en null');
select is((select por_nombre from public.movimientos_sorteo where nombre = 'X' and san_id = current_setting('t.s')::uuid), 'Borrar Prueba', 'Y conserva el nombre');
select throws_ok($$ update public.movimientos_sorteo set nombre = 'Y' where nombre = 'X' and san_id = current_setting('t.s')::uuid $$, 'P0001', 'Un movimiento anotado no se puede cambiar', 'Lo demás sigue sin poder cambiarse');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.f', public.crear_san('{"nombre":"Fijos de quién","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"primer_pago":"2027-12-06","mis_numeros":2}'::jsonb)::text, true);
select public.armar_san(current_setting('t.f')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
    '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2,"pedido":true}]},{"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":2,"cobros":[{"n":2,"numeros":2,"pedido":true}]}]'::jsonb);
select public.sortear_reparto(current_setting('t.f')::uuid);
select is(public.ver_sorteo(current_setting('t.f')::uuid) -> 'entrada' -> 'fijos' -> 0 ->> 'pedido_por', 'organiza', 'ver_sorteo dice que el turno fijo lo puso quien organiza');
reset role;
select is((select count(*)::int from public.cobros c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.f')::uuid and c.pedido_por = 'organiza'), 2, 'Los dos cobros fijos quedan como «organiza»');
update public.cobros set pedido_por = 'persona' where miembro_id = (select id from public.miembros where san_id = current_setting('t.f')::uuid and nombre = 'Darío Prueba');
select is((select pedido_por from public.cobros c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.f')::uuid and m.nombre = 'Darío Prueba'), 'persona', 'Una elección de la propia persona se conserva');

select * from finish();
rollback;
