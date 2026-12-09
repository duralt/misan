begin;
create extension if not exists pgtap with schema extensions;
select plan(29);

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
create function pg_temp.acepta(p uuid, v_san uuid) returns void language plpgsql as $f$
begin
  perform pg_temp.como(p);
  perform public.responder_invitacion((select id from public.miembros where san_id = v_san and persona_id = p), true);
end $f$;

-- Marisol (06) organiza. Darío 02, Junior 03, Ana 04, Eddy 05.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.crear_san('{"nombre":"Uno","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":1,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb) $$,
  'P0001', 'Un san puede tener de 2 a 100 números', 'Hoy crear_san no admite un cupo de 1: el mínimo es 2');

-- agrandar de 2 a 4 y armar con cuatro
select set_config('t.a', public.crear_san('{"nombre":"Chico","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select lives_ok($$ select public.cambiar_cupo(current_setting('t.a')::uuid, 4) $$, 'Quien organiza agranda el san de 2 a 4 lugares');
select is((select cupo from public.sanes where id = current_setting('t.a')::uuid), 4, 'Queda con cupo 4');
select lives_ok($$ select public.armar_san(current_setting('t.a')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"},{"n":3,"fecha":"2027-12-20"},{"n":4,"fecha":"2027-12-27"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Junior","telefono":"809-555-0003","numeros":1,"cobros":[{"n":3,"numeros":1,"pedido":true}]},
    {"nombre":"Ana","telefono":"809-555-0004","numeros":1,"cobros":[{"n":4,"numeros":1,"pedido":true}]}]'::jsonb) $$, 'Se arma con cuatro personas y cuatro fechas');
select is((select count(*)::int from public.sanes s where s.id = current_setting('t.a')::uuid and s.cupo_cambiado is null), 1, 'Sin fechas ni sorteo hechos no se marca nada como no vigente (había cero fechas)');

-- las reglas
select throws_ok($$ select public.cambiar_cupo(current_setting('t.a')::uuid, 1) $$, 'P0001', 'El san necesita al menos 2 lugares.', 'Menos de 2 lugares: no');
select throws_ok($$ select public.cambiar_cupo(current_setting('t.a')::uuid, 3.5) $$, 'P0001', 'El san necesita al menos 2 lugares.', 'Un cupo con decimales: no');
select throws_ok($$ select public.cambiar_cupo(current_setting('t.a')::uuid, 3) $$, 'P0001', 'Ya hay 4 números ocupados: no puede haber menos lugares.', 'Por debajo de los números que ya tiene la gente: no');
select throws_ok($$ select public.cambiar_cupo(current_setting('t.a')::uuid, 101) $$, 'P0001', 'Un san puede tener de 2 a 100 números', 'Más de 100: no');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.cambiar_cupo(current_setting('t.a')::uuid, 6) $$, 'P0001', 'Solo quien organiza cambia cuántos lugares tiene el san.', 'Una persona ajena no puede');
select pg_temp.acepta('a0000000-0000-4000-8000-000000000002', current_setting('t.a')::uuid);
select throws_ok($$ select public.cambiar_cupo(current_setting('t.a')::uuid, 6) $$, 'P0001', 'Solo quien organiza cambia cuántos lugares tiene el san.', 'Un miembro que no organiza tampoco');

-- cupo múltiplo de los números por fecha y medios
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.m', public.crear_san('{"nombre":"Medios","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":1,"medios":true,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select public.cambiar_cupo(current_setting('t.m')::uuid, 5) $$, 'P0001', 'Los lugares tienen que cuadrar con los números por fecha.', 'Tiene que ser múltiplo de los números por fecha');
select lives_ok($$ select public.cambiar_cupo(current_setting('t.m')::uuid, 6) $$, 'Con medios, 6 lugares valen (cada número paga 3,000, par)');

-- san con sorteo y fechas: cambiar el cupo los deja sin valor
select set_config('t.q', public.crear_san('{"nombre":"Sorteado","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":1,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select public.armar_san(current_setting('t.q')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[]},
    {"nombre":"Junior","telefono":"809-555-0003","numeros":1,"cobros":[]},
    {"nombre":"Ana","telefono":"809-555-0004","numeros":1,"cobros":[]}]'::jsonb);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000002', current_setting('t.q')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000003', current_setting('t.q')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000004', current_setting('t.q')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select ok((public.sortear_reparto(current_setting('t.q')::uuid) ->> 'ok')::boolean, 'Se sortea con cuatro');
select is((public.repetir_sorteo(current_setting('t.q')::uuid) ->> 'estado'), 'igual', 'y el sorteo está vigente');
select lives_ok($$ select public.cambiar_cupo(current_setting('t.q')::uuid, 6) $$, 'Se agranda a 6 con fechas y sorteo hechos');
reset role;
select is((select count(*)::int from public.fechas where san_id = current_setting('t.q')::uuid), 0, 'Las fechas se quitan');
select is((select count(*)::int from public.cobros c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.q')::uuid), 0, 'y los cobros');
select is((select count(*)::int from public.sorteos where san_id = current_setting('t.q')::uuid), 1, 'El sorteo queda guardado');
select is((select count(*)::int from public.movimientos_sorteo where san_id = current_setting('t.q')::uuid and tipo = 'cupo'), 1, 'y se apunta el cambio de cupo en los movimientos');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((public.repetir_sorteo(current_setting('t.q')::uuid) ->> 'estado'), 'lista_cambiada', 'El sorteo ya no vale: «lista_cambiada»');
select throws_ok($$ select public.activar_san(current_setting('t.q')::uuid) $$, 'P0001', 'Falta sortear: cambió el número de lugares después del último sorteo.', 'No se activa con un sorteo de otro cupo');
select public.invitar(current_setting('t.q')::uuid, 'Vecina', null, 1, true);
select public.invitar(current_setting('t.q')::uuid, 'Primo', null, 1, true);
select ok((public.sortear_reparto(current_setting('t.q')::uuid) ->> 'ok')::boolean, 'Con seis, se sortea de nuevo');
select is((select count(*)::int from public.fechas where san_id = current_setting('t.q')::uuid), 3, 'con tres fechas');
select lives_ok($$ select public.activar_san(current_setting('t.q')::uuid) $$, 'y se activa');
select throws_ok($$ select public.cambiar_cupo(current_setting('t.q')::uuid, 8) $$, 'P0001', 'El san ya empezó: ya no se cambian los lugares.', 'Con el san activo ya no se cambia');

-- al menos dos personas para sortear y activar
select set_config('t.u', public.crear_san('{"nombre":"Solo","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"numeros_por_fecha":2,"tope_por_persona":2,"primer_pago":"2027-12-06","mis_numeros":2}'::jsonb)::text, true);
select throws_ok($$ select public.sortear_reparto(current_setting('t.u')::uuid) $$, 'P0001', 'El san necesita al menos 2 personas.', 'Una sola persona con todos los números no sortea');
select throws_ok($$ select public.activar_san(current_setting('t.u')::uuid) $$, 'P0001', 'El san necesita al menos 2 personas.', 'ni se activa');

select pg_temp.como(null);
select throws_ok($$ select public.cambiar_cupo(current_setting('t.a')::uuid, 6) $$, '42501', null, 'Sin sesión no se cambia el cupo');

select * from finish();
rollback;
