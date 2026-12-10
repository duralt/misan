begin;
create extension if not exists pgtap with schema extensions;
select plan(16);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;

reset role;
delete from public.notificaciones;
insert into public.notificaciones (id, persona_id, tipo, texto) values
  ('f0000000-0000-4000-8000-000000000001', pg_temp.p(2), 'prueba', 'uno'),
  ('f0000000-0000-4000-8000-000000000002', pg_temp.p(2), 'prueba', 'dos'),
  ('f0000000-0000-4000-8000-000000000003', pg_temp.p(2), 'prueba', 'tres'),
  ('f0000000-0000-4000-8000-000000000004', pg_temp.p(3), 'prueba', 'de otra persona');

select pg_temp.como(pg_temp.p(2));
select is((select count(*)::int from public.mis_avisos(200) where not leida), 3, 'Hay 3 sin leer');
select lives_ok($$ select public.ocultar_aviso('f0000000-0000-4000-8000-000000000001') $$, 'Ocultar el propio');
select is((select count(*)::int from public.mis_avisos(200)), 2, 'ya no sale en mis_avisos');
select is((select count(*)::int from public.mis_avisos(200) where not leida), 2, 'y el contador de sin leer baja');
select lives_ok($$ select public.ocultar_aviso('f0000000-0000-4000-8000-000000000001') $$, 'Ocultarlo otra vez no da error');
select lives_ok($$ select public.ocultar_aviso('f0000000-0000-4000-8000-000000000004') $$, 'Ocultar uno ajeno no da error...');
select lives_ok($$ select public.ocultar_aviso('f0000000-0000-4000-8000-0000000000ff') $$, 'ni uno que no existe');
select pg_temp.como(pg_temp.p(3));
select is((select count(*)::int from public.mis_avisos(200)), 1, '...y el ajeno sigue visible para su dueño');
select pg_temp.como(pg_temp.p(2));
select is(public.ocultar_avisos(), 2, 'ocultar_avisos devuelve cuántos ocultó');
select is((select count(*)::int from public.mis_avisos(200)), 0, 'y mis_avisos queda vacío');
select is(public.ocultar_avisos(), 0, 'Repetir no oculta nada');
reset role;
select is((select count(*)::int from public.notificaciones where persona_id = pg_temp.p(2)), 3, 'Las filas siguen en la tabla');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'
            and p.proname in ('ocultar_aviso', 'ocultar_avisos') and (has_function_privilege('anon', p.oid, 'execute') or not has_function_privilege('authenticated', p.oid, 'execute'))), 0, 'anon no ejecuta; authenticated sí');

-- la regla de «una vez al día» del recordatorio no mira los avisos: sigue igual con el aviso oculto
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000), (pg_temp.p(6), 'recordatorios', 100);
select pg_temp.como(pg_temp.p(6));
select set_config('t.s', public.crear_san('{"nombre":"Recuerdo oculto","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"primer_pago":"2027-06-07","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como(pg_temp.p(3));
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como(pg_temp.p(6));
select public.sortear_reparto(current_setting('t.s')::uuid);
select public.activar_san(current_setting('t.s')::uuid);
reset role;
select set_config('t.f', (select c.fecha_id::text from public.cobros c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.s')::uuid and m.persona_id = pg_temp.p(6)), true);
select set_config('t.m3', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = pg_temp.p(3)), true);
update public.fechas set fecha = public.hoy_rd() - 5 where id = current_setting('t.f')::uuid;
delete from public.notificaciones where persona_id = pg_temp.p(3);
select pg_temp.como(pg_temp.p(6));
select is(public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m3')::uuid), 'aviso', 'Recordar a 03 funciona');
select pg_temp.como(pg_temp.p(3));
select ok(public.ocultar_avisos() >= 1, '03 borra sus avisos, incluido el recordatorio');
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m3')::uuid) $$, 'P0001', null, 'Con el aviso oculto, el recordatorio de hoy sigue contando: no se repite');

select * from finish();
rollback;
