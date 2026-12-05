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

select set_config('t.rep', public.reparto_guardado('b0000000-0000-4000-8000-000000000002')::text, true);

select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.asignar_numeros('c2000000-0000-4000-8000-000000000002', 7) $$,
  'P0001', 'Una persona no puede llevar más números de los que se cobran en una fecha.', 'asignar_numeros no pasa lo que se cobra en una fecha');
select throws_ok($$ select public.asignar_numeros('c2000000-0000-4000-8000-000000000002', 4) $$,
  'P0001', 'Solo quedan 3 números', 'asignar_numeros respeta el cupo');
select lives_ok($$ select public.asignar_numeros('c2000000-0000-4000-8000-000000000002', 3) $$, 'Reasignar los mismos números está bien');

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.asignar_numeros('c2000000-0000-4000-8000-000000000002', 3) $$,
  'P0001', 'Solo quien organiza asigna números', 'Una miembro no asigna números');

select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.guardar_reparto('b0000000-0000-4000-8000-000000000002', '[]'::jsonb) $$,
  'P0001', 'El reparto tiene 0 fechas y el san necesita 4', 'Un reparto vacío no vale');
select throws_ok($$ select public.guardar_reparto('b0000000-0000-4000-8000-000000000002',
    jsonb_set(current_setting('t.rep')::jsonb, '{0,cobros}',
      '[{"miembro":"c2000000-0000-4000-8000-000000000001","numeros":2,"via":"directo"}]'::jsonb)) $$,
  'P0001', 'La fecha 1 suma 2 números y tiene que sumar 5', 'Cada fecha suma los números por fecha');
select throws_ok($$ select public.guardar_reparto('b0000000-0000-4000-8000-000000000002',
    jsonb_set(current_setting('t.rep')::jsonb, '{0,cobros}',
      '[{"miembro":"c2000000-0000-4000-8000-000000000001","numeros":3,"via":"directo"},{"miembro":"c2000000-0000-4000-8000-000000000003","numeros":2,"via":"directo"}]'::jsonb)) $$,
  'P0001', null, 'Cada quien aparece con todos sus números');
select lives_ok($$ select public.guardar_reparto('b0000000-0000-4000-8000-000000000002', current_setting('t.rep')::jsonb) $$,
  'Un reparto válido se guarda');
select is((select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id
           where f.san_id = 'b0000000-0000-4000-8000-000000000002'), 5, 'Quedaron los 5 cobros del reparto');

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.activar_san('b0000000-0000-4000-8000-000000000002') $$,
  'P0001', 'Solo quien organiza puede empezar el san', 'Una miembro no activa el san');

select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.activar_san('b0000000-0000-4000-8000-000000000002') $$, 'La organizadora activa el san');
select is((select estado::text from public.sanes where id = 'b0000000-0000-4000-8000-000000000002'), 'activo', 'El san quedó activo');
select throws_ok($$ select public.activar_san('b0000000-0000-4000-8000-000000000002') $$, 'P0001', 'El san ya empezó', 'No se activa dos veces');
select throws_ok($$ select public.guardar_reparto('b0000000-0000-4000-8000-000000000002', current_setting('t.rep')::jsonb) $$,
  'P0001', 'El san ya empezó: no se cambia el reparto', 'Con el san activo el reparto no cambia');
select throws_ok($$ select public.asignar_numeros('c2000000-0000-4000-8000-000000000002', 3) $$,
  'P0001', 'El san ya empezó: no se cambian los números', 'Con el san activo los números no cambian');

select * from finish();
rollback;
