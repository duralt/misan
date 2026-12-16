begin;
create extension if not exists pgtap with schema extensions;
select plan(25);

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

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select set_config('t.san', public.crear_san('{"entran_solos":true,"nombre":"Prueba","modalidad":"igual","frecuencia":"quincenal","dias":[15,30],"cuota":1000,"cupo":4,"numeros_por_fecha":4,"tope_por_persona":3,"primer_pago":"2027-01-15","mis_numeros":1}'::jsonb)::text, true) $$,
  'Marisol crea un san');
select is((select rol::text from public.miembros where san_id = current_setting('t.san')::uuid), 'organizadora',
  'Quien crea el san queda como organizadora');
select matches((select clave from public.sanes where id = current_setting('t.san')::uuid),
  '^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$', 'El san trae una clave con formato');
select set_config('t.clave', (select clave from public.sanes where id = current_setting('t.san')::uuid), true);

select throws_ok($$ select public.crear_san('{"nombre":"","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":100,"cupo":4,"primer_pago":"2027-01-04"}'::jsonb) $$,
  'P0001', 'Ponle un nombre al san (hasta 60 letras)', 'Un san sin nombre no se crea');
select throws_ok($$ select public.crear_san('{"nombre":"X","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":0,"cupo":4,"primer_pago":"2027-01-04"}'::jsonb) $$,
  'P0001', 'La cuota tiene que ser mayor que cero', 'La cuota no puede ser cero');
select throws_ok($$ select public.crear_san('{"nombre":"X","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":100,"cupo":5,"numeros_por_fecha":2,"primer_pago":"2027-01-04"}'::jsonb) $$,
  'P0001', 'El cupo tiene que ser múltiplo de los números por fecha', 'El cupo debe ser múltiplo');

select lives_ok($$ select public.invitar(current_setting('t.san')::uuid, 'Ana Lucía', '809-555-0004', 2) $$,
  'La organizadora invita a Ana Lucía con 2 números');
select throws_ok($$ select public.invitar(current_setting('t.san')::uuid, 'Pedro', '809-555-0099', 4) $$,
  'P0001', 'Pasa el tope de 3 por persona', 'No se pasa el tope por persona');
select throws_ok($$ select public.invitar(current_setting('t.san')::uuid, 'Pedro', '809-555-0099', 2) $$,
  'P0001', 'Solo quedan 1 números', 'No se pasa el cupo');
select throws_ok($$ select public.invitar(current_setting('t.san')::uuid, 'Ana', '+18095550004', 1) $$,
  'P0001', 'Ya invitaste a ese número', 'No se invita dos veces al mismo número');

select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select throws_ok($$ select public.invitar(current_setting('t.san')::uuid, 'Pedro', '809-555-0099', 1) $$,
  'P0001', 'Solo quien organiza puede invitar', 'Solo quien organiza invita');
select is((select count(*)::int from public.notificaciones where tipo = 'invitacion'), 1,
  'Ana Lucía recibe el aviso de invitación');

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select count(*)::int from public.sanes where id = current_setting('t.san')::uuid), 0,
  'Quien no es del san no lo ve');

select pg_temp.como(null);
select is((select lugares_libres::int from public.ver_invitacion(current_setting('t.clave'))), 1,
  'ver_invitacion sin sesión cuenta los lugares libres');
select is((select count(*)::int from public.ver_invitacion('no-existe')), 0, 'Una clave inventada no devuelve nada');
select throws_ok($$ select public.invitar(current_setting('t.san')::uuid, 'Pedro', '809-555-0099', 1) $$,
  '42501', null, 'Sin sesión no se invita');

select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros
    where san_id = current_setting('t.san')::uuid and persona_id = auth.uid()), true) $$,
  'Ana Lucía acepta la invitación');
select is((select estado::text from public.miembros where san_id = current_setting('t.san')::uuid and persona_id = auth.uid()),
  'activo', 'Quedó activa');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from public.notificaciones where tipo = 'invitacion_respondida'), 1,
  'La organizadora se entera de la respuesta');

select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.unirse_con_clave(current_setting('t.clave'), 1) $$, 'Eddy se une con la clave');
select is(public.unirse_con_clave(current_setting('t.clave'), 1),
  (select id from public.miembros where san_id = (select id from public.sanes where clave = current_setting('t.clave')) and persona_id = auth.uid()),
  'Entrar otra vez no es error: devuelve su misma fila');
select is((select count(*)::int from public.miembros where san_id = (select id from public.sanes where clave = current_setting('t.clave')) and persona_id = auth.uid()),
  1, 'y no se une dos veces');
select throws_ok($$ select public.unirse_con_clave('ZZZZ-9999', 1) $$,
  'P0001', 'Esa clave no existe o el san ya empezó', 'Clave que no existe');

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.unirse_con_clave(current_setting('t.clave'), 1) $$,
  'P0001', 'Solo quedan 0 números', 'Con el cupo lleno nadie más entra');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from public.buscar_por_telefono(array['+18095550001', '+18095550099'])), 1,
  'buscar_por_telefono devuelve solo los teléfonos con cuenta');

select * from finish();
rollback;
