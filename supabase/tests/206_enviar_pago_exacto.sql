begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- Marisol (06) organiza; Darío (02) y Junior (03) entran; fechas ya pasadas.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Exacto","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"primer_pago":"2026-11-02","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.clave', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.clave'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.unirse_con_clave(current_setting('t.clave'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.sortear_reparto(current_setting('t.s')::uuid);
select public.activar_san(current_setting('t.s')::uuid);
select set_config('t.f', (select f.id::text from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
                           where f.san_id = current_setting('t.s')::uuid and m.persona_id = 'a0000000-0000-4000-8000-000000000006'), true);
select set_config('t.mm', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000006'), true);
select set_config('t.mj', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000003'), true);

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.enviar_pago(current_setting('t.f')::uuid, current_setting('t.mm')::uuid, 500) $$, 'P0001',
  'El monto no cuadra: a Marisol Cruz le tocan RD$1,000 de tu parte.', 'Menos de lo que toca se niega');
select throws_ok($$ select public.enviar_pago(current_setting('t.f')::uuid, current_setting('t.mm')::uuid, 1500) $$, 'P0001',
  'El monto pasa lo que te falta por pagar (RD$1,000)', 'Más también');
select throws_ok($$ select public.enviar_pago(current_setting('t.f')::uuid, current_setting('t.mj')::uuid, 1000) $$, 'P0001',
  'A esa persona no le toca cobrar en esa fecha', 'A otra persona, no');
select is((select count(*)::int from public.pagos where fecha_id = current_setting('t.f')::uuid), 0, 'Ninguno dejó un pago');
select lives_ok($$ select public.enviar_pago(current_setting('t.f')::uuid, current_setting('t.mm')::uuid, 1000) $$, 'El monto exacto pasa');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.f')::uuid), 'rechazado');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.enviar_pago(current_setting('t.f')::uuid, current_setting('t.mm')::uuid, 900) $$, 'P0001',
  'El monto no cuadra: a Marisol Cruz le tocan RD$1,000 de tu parte.', 'Tras un rechazo, reenviar con otro monto se niega');
select lives_ok($$ select public.enviar_pago(current_setting('t.f')::uuid, current_setting('t.mm')::uuid, 1000) $$, 'y con el exacto se reenvía');
select is((select count(*)::int from public.pagos where fecha_id = current_setting('t.f')::uuid), 1, 'sin duplicar el pago');
select is((select estado::text from public.pagos where fecha_id = current_setting('t.f')::uuid), 'enviado', 'que vuelve a quedar enviado');

-- la fila «propio» (quien organiza lleva a quien cobra) también es exacta
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.p', public.crear_san('{"nombre":"Propio","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"primer_pago":"2026-11-02","mis_numeros":1}'::jsonb)::text, true);
select public.invitar(current_setting('t.p')::uuid, 'Sin app', null, 1, true);
select public.sortear_reparto(current_setting('t.p')::uuid);
select public.activar_san(current_setting('t.p')::uuid);
select set_config('t.fp', (select f.id::text from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
                            where f.san_id = current_setting('t.p')::uuid and m.sin_app), true);
select set_config('t.ms', (select id::text from public.miembros where san_id = current_setting('t.p')::uuid and sin_app), true);
select throws_ok($$ select public.enviar_pago(current_setting('t.fp')::uuid, current_setting('t.ms')::uuid, 500) $$, 'P0001',
  'El monto no cuadra: a Sin app le tocan RD$1,000 de tu parte.', 'Su cuota propia con otro monto se niega');
select lives_ok($$ select public.enviar_pago(current_setting('t.fp')::uuid, current_setting('t.ms')::uuid, 1000) $$, 'y con el exacto queda confirmada');
select is((select estado::text from public.pagos where fecha_id = current_setting('t.fp')::uuid), 'confirmado', 'confirmada de una vez');
select * from finish();
rollback;
