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

select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select lives_ok($$ select public.guardar_avisos(array['notificacion', 'correo']::public.canal[]) $$,
  'Los avisos por notificación y correo son gratis');
select throws_ok($$ select public.guardar_avisos(array['whatsapp']::public.canal[]) $$,
  'P0001', 'WhatsApp y SMS son de MiSan Plus', 'WhatsApp pide Plus');

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.guardar_avisos(array['sms']::public.canal[]) $$,
  'P0001', 'WhatsApp y SMS son de MiSan Plus', 'SMS pide Plus');
select throws_ok($$ select public.guardar_recordatorios('b0000000-0000-4000-8000-000000000001', array['notificacion']::public.canal[]) $$,
  'P0001', 'Solo quien organiza cambia los recordatorios', 'Solo quien organiza cambia los recordatorios');

select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.guardar_recordatorios('b0000000-0000-4000-8000-000000000002', array['sms']::public.canal[]) $$,
  'P0001', 'WhatsApp y SMS son de MiSan Plus', 'Recordatorios por SMS piden Plus');
select throws_ok($$ select public.preparar_renovacion('b0000000-0000-4000-8000-000000000002', '2027-03-01', array['whatsapp']::public.canal[]) $$,
  'P0001', 'WhatsApp y SMS son de MiSan Plus', 'La renovación por WhatsApp pide Plus');

reset role;
insert into public.planes_plus (san_id) values ('b0000000-0000-4000-8000-000000000001');

select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select lives_ok($$ select public.guardar_avisos(array['whatsapp']::public.canal[]) $$, 'Con Plus en un san que organizas, WhatsApp pasa');
select lives_ok($$ select public.guardar_recordatorios('b0000000-0000-4000-8000-000000000001', array['whatsapp']::public.canal[], '{"dos_dias_antes":true}') $$,
  'Con Plus se guardan los recordatorios por WhatsApp');
select is((select count(*)::int from public.planes_plus), 1, 'La organizadora ve su plan');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select count(*)::int from public.planes_plus), 0, 'Las demás no ven el plan');

reset role;
update public.planes_plus set hasta = current_date - 1 where san_id = 'b0000000-0000-4000-8000-000000000001';
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.guardar_avisos(array['whatsapp']::public.canal[]) $$,
  'P0001', 'WhatsApp y SMS son de MiSan Plus', 'Un Plus vencido ya no vale');

-- Renovación
select lives_ok($$ select public.preparar_renovacion('b0000000-0000-4000-8000-000000000001', '2027-03-01', array['notificacion']::public.canal[]) $$,
  'La organizadora prepara el próximo san');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.preparar_renovacion('b0000000-0000-4000-8000-000000000001', '2027-03-01', array['notificacion']::public.canal[]) $$,
  'P0001', 'Solo quien organiza prepara el próximo san', 'Solo quien organiza prepara el próximo san');
select throws_ok($$ select public.responder_renovacion('b0000000-0000-4000-8000-000000000001', 'si_otra') $$,
  'P0001', 'Di cuántos números quieres', 'Quien quiere otra vez dice cuántos números');
select throws_ok($$ select public.responder_renovacion('b0000000-0000-4000-8000-000000000001', 'si_otra', 2) $$,
  'P0001', 'Una persona no puede llevar más números de los que se cobran en una fecha.', 'La renovación no pasa lo que se cobra en una fecha');
select lives_ok($$ select public.responder_renovacion('b0000000-0000-4000-8000-000000000001', 'si') $$, 'Darío responde que sí');
select is((select count(*)::int from public.respuestas_renovacion), 1, 'Darío ve su respuesta');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.responder_renovacion('b0000000-0000-4000-8000-000000000001', 'si') $$,
  'P0001', 'No eres miembro de este san', 'Solo responden las del san');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select is((select count(*)::int from public.respuestas_renovacion), 1, 'La organizadora ve las respuestas');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is((select count(*)::int from public.respuestas_renovacion), 0, 'Junior no ve la respuesta de Darío');

-- Notificaciones y plantillas
reset role;
select public.aviso('a0000000-0000-4000-8000-000000000001', 'prueba', 'Hola');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000001'), 0, 'Las notificaciones son de cada quien');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select lives_ok($$ select public.marcar_leidas() $$, 'Yokasta marca sus avisos como leídos');
select is((select count(*)::int from public.notificaciones where not leida), 0, 'No quedan avisos sin leer');

select lives_ok($$ insert into public.plantillas (organizadora_id, nombre, modalidad, frecuencia, dias, cuota, cupo)
                   values ('a0000000-0000-4000-8000-000000000001', 'Mi plantilla', 'igual', 'semanal', '{1}', 1000, 10) $$,
  'Yokasta guarda una plantilla');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select count(*)::int from public.plantillas), 0, 'Las plantillas son privadas');

select * from finish();
rollback;
