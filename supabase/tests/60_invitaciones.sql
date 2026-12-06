begin;
create extension if not exists pgtap with schema extensions;
select plan(15);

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

-- Una invitación a un número sin cuenta se engancha cuando esa persona se registra.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.san', public.crear_san('{"nombre":"Invitadas","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":500,"cupo":4,"numeros_por_fecha":4,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.clave', (select clave from public.sanes where id = current_setting('t.san')::uuid), true);
select set_config('t.inv', public.invitar(current_setting('t.san')::uuid, 'Nueva', '809-555-0077', 1)::text, true);
select is((select persona_id from public.miembros where id = current_setting('t.inv')::uuid), null::uuid,
  'Sin cuenta, la invitación queda sin persona');

reset role;
insert into auth.users (id, instance_id, aud, role, email, phone, raw_user_meta_data)
values ('a0000000-0000-4000-8000-000000000077', '00000000-0000-0000-0000-000000000000',
        'authenticated', 'authenticated', 'nueva@misan.test', '18095550077',
        '{"nombre":"Nueva","apellido":"Persona"}');
update auth.users set phone_confirmed_at = now() where id = 'a0000000-0000-4000-8000-000000000077';
select is((select nombre from public.personas where id = 'a0000000-0000-4000-8000-000000000077'), 'Nueva',
  'Al registrarse nace la persona con su nombre');
select is((select telefono from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000077'),
  '+18095550077', 'El teléfono queda guardado con el formato +1809...');
select is((select count(*)::int from public.ajustes_avisos where persona_id = 'a0000000-0000-4000-8000-000000000077'), 1,
  'Y sus ajustes de avisos');
select is((select persona_id from public.miembros where id = current_setting('t.inv')::uuid),
  'a0000000-0000-4000-8000-000000000077'::uuid, 'La invitación pendiente pasó a ser suya');

select pg_temp.como('a0000000-0000-4000-8000-000000000077');
select lives_ok($$ select public.responder_invitacion(current_setting('t.inv')::uuid, true) $$, 'Nueva acepta');
select is((select estado::text from public.miembros where id = current_setting('t.inv')::uuid), 'activo', 'Quedó activa');

-- Alguien con cuenta pero que no se deja encontrar entra por la clave y toma lo que se le invitó.
reset role;
update public.personas set encontrable = false where id = 'a0000000-0000-4000-8000-000000000004';
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.inv2', public.invitar(current_setting('t.san')::uuid, 'Ana', '809-555-0004', 2)::text, true);
select is((select persona_id from public.miembros where id = current_setting('t.inv2')::uuid), null::uuid,
  'Quien no es encontrable queda sin persona hasta que acepte');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.unirse_con_clave(current_setting('t.clave')) $$, 'P0001', 'Este san es por invitación: pídele tu enlace a quien organiza.', 'Sin fila invitada, la clave sola no deja entrar a un san por invitación');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select lives_ok($$ select public.unirse_con_clave(current_setting('t.clave')) $$, 'Ana reclama con la clave la fila que ya tenía por teléfono');
select results_eq($$ select count(*)::int, max(numeros)::int, max(estado::text) from public.miembros
                      where san_id = current_setting('t.san')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000004' $$,
  $$ values (1, 2, 'activo') $$, 'Entra con los números que le invitaron, sin duplicarse');

-- Página de invitación (sin sesión)
select pg_temp.como(null);
select is((select nombre from public.ver_invitacion(lower(current_setting('t.clave')))), 'Invitadas',
  'La página de invitación encuentra el san aunque escriban la clave en minúsculas');
select is((select lugares_libres::int from public.ver_invitacion(current_setting('t.clave'))), 0,
  'Cuenta los números ocupados: 1 de ella, 1 de Nueva y 2 de Ana');
select is((select count(*)::int from public.ver_invitacion('OFIC-0001') where estado = 'activo' and cuota is null and modalidad is null and cupo is null), 1,
  'Un san que ya empezó solo dice que existe: nombre, quién organiza y estado (DB19)');
select throws_ok($$ select public.unirse_con_clave('OFIC-0001') $$, '42501', null, 'Sin sesión no se une a nada');

select * from finish();
rollback;
