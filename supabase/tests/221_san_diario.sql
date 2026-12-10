begin;
create extension if not exists pgtap with schema extensions;
select plan(25);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
-- las tres listas valen
select lives_ok($$ select public.crear_san('{"nombre":"Diario todos","modalidad":"igual","frecuencia":"diario","dias":[1,2,3,4,5,6,7],"cuota":100,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$, 'Todos los días');
select lives_ok($$ select public.crear_san('{"nombre":"Diario LS","modalidad":"igual","frecuencia":"diario","dias":[1,2,3,4,5,6],"cuota":100,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$, 'De lunes a sábado');
select lives_ok($$ select public.crear_san('{"nombre":"Diario LV","modalidad":"igual","frecuencia":"diario","dias":[1,2,3,4,5],"cuota":100,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$, 'De lunes a viernes');
select is((select gracia_dias::int from public.sanes where nombre = 'Diario LV'), 0, 'Sin días de gracia indicados, el diario queda en 0');
select lives_ok($$ select public.crear_san('{"nombre":"Diario con gracia","modalidad":"igual","frecuencia":"diario","dias":[1,2,3,4,5],"cuota":100,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1,"gracia_dias":2}'::jsonb) $$, 'Con gracia indicada');
select is((select gracia_dias::int from public.sanes where nombre = 'Diario con gracia'), 2, 'se respeta');
-- las inválidas
select throws_ok($$ select public.crear_san('{"nombre":"X","modalidad":"igual","frecuencia":"diario","dias":[1,3,5],"cuota":100,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$,
  'P0001', 'Elige qué días se cobra: todos los días, de lunes a sábado o de lunes a viernes', '[1,3,5] no');
select throws_ok($$ select public.crear_san('{"nombre":"X","modalidad":"igual","frecuencia":"diario","dias":[8],"cuota":100,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$,
  'P0001', 'Elige qué días se cobra: todos los días, de lunes a sábado o de lunes a viernes', '[8] no');
select throws_ok($$ select public.crear_san('{"nombre":"X","modalidad":"igual","frecuencia":"diario","dias":[1,2,3,4,5,5],"cuota":100,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$,
  'P0001', 'Elige qué días se cobra: todos los días, de lunes a sábado o de lunes a viernes', 'Repetida no');
select throws_ok($$ select public.crear_san('{"nombre":"X","modalidad":"igual","frecuencia":"diario","dias":[],"cuota":100,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$,
  'P0001', 'Faltan los días de pago', 'Vacía no');

-- fechas calculadas, cruzando fin de semana y de mes
reset role;
select is(public.calcular_fechas('2027-01-28', 'diario', array[1,2,3,4,5]::smallint[], 6),
  array['2027-01-28','2027-01-29','2027-02-01','2027-02-02','2027-02-03','2027-02-04']::date[], 'L-V desde un jueves salta el fin de semana y cruza el mes');
select is(public.calcular_fechas('2027-01-30', 'diario', array[1,2,3,4,5,6]::smallint[], 4),
  array['2027-01-30','2027-02-01','2027-02-02','2027-02-03']::date[], 'L-S desde un sábado salta el domingo');
select is(public.calcular_fechas('2027-01-31', 'diario', array[1,2,3,4,5,6]::smallint[], 2),
  array['2027-02-01','2027-02-02']::date[], 'Desde un domingo empieza el lunes');
select is(public.calcular_fechas('2027-01-30', 'diario', array[1,2,3,4,5]::smallint[], 3),
  array['2027-02-01','2027-02-02','2027-02-03']::date[], 'L-V desde un sábado empieza el lunes');
select is(public.calcular_fechas('2027-01-30', 'diario', array[1,2,3,4,5,6,7]::smallint[], 3),
  array['2027-01-30','2027-01-31','2027-02-01']::date[], 'Todos los días: seguidos');

-- un san diario de 3 con la app: activar y pagar funcionan igual (una cuota por fecha)
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Diario real","modalidad":"igual","frecuencia":"diario","dias":[1,2,3,4,5],"cuota":1000,"cupo":3,"primer_pago":"2027-01-07","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.sortear_reparto(current_setting('t.s')::uuid);
select public.activar_san(current_setting('t.s')::uuid);
select is((select array_agg(fecha order by n) from public.fechas where san_id = current_setting('t.s')::uuid),
  array['2027-01-07','2027-01-08','2027-01-11']::date[], 'activar_san saltó el fin de semana');
select is((select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id where f.san_id = current_setting('t.s')::uuid), 3, 'Una fecha y un cobro por cada entrega');
select set_config('t.f', (select f.id::text from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
                           where f.san_id = current_setting('t.s')::uuid and m.persona_id = 'a0000000-0000-4000-8000-000000000006'), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.enviar_pago(current_setting('t.f')::uuid, (select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000006'), 1000) $$, 'Quien paga envía su cuota del día');
select is((select count(*)::int from public.pagos where fecha_id = current_setting('t.f')::uuid and estado = 'enviado'), 1, 'y queda un pago enviado en esa fecha');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.f')::uuid and estado = 'enviado'), 'confirmado') $$, 'Quien cobra confirma');

-- recordar: sin días de gracia, un día después de la fecha ya se puede recordar a quien no pagó
reset role;
update public.fechas set fecha = public.hoy_rd() - 1 where id = current_setting('t.f')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is(public.recordar_pago(current_setting('t.f')::uuid, (select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000003')), 'aviso', 'recordar_pago funciona en un san diario');

-- armar y empezar un diario de 5 personas de lunes a viernes, con fechas que saltan el fin de semana
select set_config('t.a', public.crear_san('{"nombre":"Diario armado","modalidad":"por_numeros","frecuencia":"diario","dias":[1,2,3,4,5],"cuota":1000,"cupo":5,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-01-07","mis_numeros":1}'::jsonb)::text, true);
select lives_ok($$ select public.armar_san(current_setting('t.a')::uuid,
  '[{"n":1,"fecha":"2027-01-07"},{"n":2,"fecha":"2027-01-08"},{"n":3,"fecha":"2027-01-11"},{"n":4,"fecha":"2027-01-12"},{"n":5,"fecha":"2027-01-13"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1}]},
    {"nombre":"Ana Prueba","telefono":"809-555-0411","numeros":1,"sin_app":true,"cobros":[{"n":2,"numeros":1}]},
    {"nombre":"Beto Prueba","telefono":"809-555-0412","numeros":1,"sin_app":true,"cobros":[{"n":3,"numeros":1}]},
    {"nombre":"Cira Prueba","telefono":"809-555-0413","numeros":1,"sin_app":true,"cobros":[{"n":4,"numeros":1}]},
    {"nombre":"Dani Prueba","telefono":"809-555-0414","numeros":1,"sin_app":true,"cobros":[{"n":5,"numeros":1}]}]'::jsonb) $$, 'Se arma un diario de 5 personas con fechas que saltan el fin de semana');
select lives_ok($$ select public.activar_san(current_setting('t.a')::uuid) $$, 'y empieza');
select is((select estado::text from public.sanes where id = current_setting('t.a')::uuid), 'activo', 'Queda activo');
select is((select array_agg(fecha order by n) from public.fechas where san_id = current_setting('t.a')::uuid),
  array['2027-01-07','2027-01-08','2027-01-11','2027-01-12','2027-01-13']::date[], 'con sus cinco fechas');

select * from finish();
rollback;
