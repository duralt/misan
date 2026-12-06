begin;
create extension if not exists pgtap with schema extensions;
select plan(17);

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

select is(public.calcular_fechas('2027-01-15', 'quincenal', '{15,30}', 4),
  array['2027-01-15', '2027-01-30', '2027-02-15', '2027-02-28']::date[],
  'Quincenal alterna los dos días y febrero cae el 28');
select is(public.calcular_fechas('2027-01-31', 'mensual', '{31}', 3),
  array['2027-01-31', '2027-02-28', '2027-03-31']::date[],
  'Mensual cae el último día si el mes no tiene ese día');

select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.sortear_reparto('b0000000-0000-4000-8000-000000000002') $$, 'P0001', 'Este san no se sortea en la app',
  'Un san por números no se sortea en la app');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.san', public.crear_san('{"entran_solos":true,"nombre":"Sorteo","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":500,"cupo":3,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.clave', (select clave from public.sanes where id = current_setting('t.san')::uuid), true);

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.clave'), 1);
select throws_ok($$ select public.sortear_reparto(current_setting('t.san')::uuid) $$, 'P0001', 'Solo quien organiza puede sortear',
  'Solo quien organiza sortea');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.sortear_reparto(current_setting('t.san')::uuid) $$, 'P0001', 'Faltan miembros: hay 2 y el cupo es 3',
  'No se sortea con el cupo incompleto');

select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.unirse_con_clave(current_setting('t.clave'), 1);

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.r1', public.sortear_reparto(current_setting('t.san')::uuid)::text, true);
select ok((current_setting('t.r1')::jsonb ->> 'ok')::boolean, 'La organizadora sortea');

reset role;
select is((select count(*)::int from public.fechas where san_id = current_setting('t.san')::uuid), 3, 'Hay 3 fechas');
select is((select array_agg(fecha order by n) from public.fechas where san_id = current_setting('t.san')::uuid),
  array['2027-01-04', '2027-01-11', '2027-01-18']::date[], 'Semanal: una fecha cada 7 días');
select is((select count(distinct c.fecha_id)::int from public.cobros c join public.fechas f on f.id = c.fecha_id
            where f.san_id = current_setting('t.san')::uuid), 3, 'Cada persona queda en una fecha distinta');
select is((select count(*)::int from public.sorteos where san_id = current_setting('t.san')::uuid), 1, 'Queda el registro del sorteo');
select is((select semilla from public.sorteos where san_id = current_setting('t.san')::uuid), current_setting('t.r1')::jsonb ->> 'clave',
  'La clave que se devuelve es la guardada');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.sortear_reparto(current_setting('t.san')::uuid) $$, 'P0001', 'Este san ya se sorteó con esta lista.',
  'Con la misma lista no se sortea otra vez');

-- rifa en cada entrega
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.rifa', public.crear_san('{"entran_solos":true,"nombre":"Rifa","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":500,"cupo":2,"orden":"rifa_cada_entrega","primer_pago":"2027-02-01","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.clave2', (select clave from public.sanes where id = current_setting('t.rifa')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.clave2'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.activar_san(current_setting('t.rifa')::uuid) $$, 'Un san de rifa se activa sin reparto');
select lives_ok($$ select public.rifar_entrega((select id from public.fechas where san_id = current_setting('t.rifa')::uuid and n = 1)) $$,
  'Se rifa la primera entrega');
select throws_ok($$ select public.rifar_entrega((select id from public.fechas where san_id = current_setting('t.rifa')::uuid and n = 1)) $$,
  'P0001', 'Esta entrega ya se rifó', 'Una entrega no se rifa dos veces');
select lives_ok($$ select public.rifar_entrega((select id from public.fechas where san_id = current_setting('t.rifa')::uuid and n = 2)) $$,
  'Se rifa la segunda entrega');
select is((select count(distinct c.miembro_id)::int from public.cobros c join public.fechas f on f.id = c.fecha_id
           where f.san_id = current_setting('t.rifa')::uuid), 2, 'Cada quien recibe una sola vez');

select * from finish();
rollback;
