begin;
create extension if not exists pgtap with schema extensions;
select plan(29);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

update public.sanes set estado = 'terminado' where estado = 'activo';
update public.pagos set estado = 'confirmado' where estado = 'enviado';
delete from public.notificaciones;
-- Marisol (06) organiza y cobra; Darío (02) y Junior (03) le pagan.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Recuerdo","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"primer_pago":"2026-11-02","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.sortear_reparto(current_setting('t.s')::uuid);
select public.activar_san(current_setting('t.s')::uuid);
select set_config('t.f', (select f.id::text from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
                           where f.san_id = current_setting('t.s')::uuid and m.persona_id = 'a0000000-0000-4000-8000-000000000006'), true);
select set_config('t.m2', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000002'), true);
select set_config('t.m3', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000003'), true);
select set_config('t.n2', public.nombre_corto((select nombre from public.miembros where id = current_setting('t.m2')::uuid)), true);
select set_config('t.n3', public.nombre_corto((select nombre from public.miembros where id = current_setting('t.m3')::uuid)), true);

-- 1. antes de la fecha
reset role;
update public.fechas set fecha = public.hoy_rd() + 5 where id = current_setting('t.f')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m2')::uuid) $$, 'P0001',
  'Todavía no le toca pagar: la fecha es el ' || public.dia_corto(public.hoy_rd() + 5) || '.', 'Antes de la fecha');
select is((select porque_no from public.detalle_de_cobro(current_setting('t.f')::uuid) where de_miembro_id = current_setting('t.m2')::uuid),
  'Todavía no le toca pagar: la fecha es el ' || public.dia_corto(public.hoy_rd() + 5) || '.', 'detalle_de_cobro dice lo mismo');
-- 2. en gracia (1 día)
reset role;
update public.fechas set fecha = public.hoy_rd() where id = current_setting('t.f')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m2')::uuid) $$, 'P0001',
  current_setting('t.n2') || ' todavía tiene 1 día de gracia (hasta el ' || public.dia_corto(public.hoy_rd() + 1) || '): aún no se le puede enviar recordatorio.', 'En gracia, 1 día');
reset role;
update public.sanes set gracia_dias = 2 where id = current_setting('t.s')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m2')::uuid) $$, 'P0001',
  current_setting('t.n2') || ' todavía tiene 2 días de gracia (hasta el ' || public.dia_corto(public.hoy_rd() + 2) || '): aún no se le puede enviar recordatorio.', 'En gracia, 2 días');
select is((select puede_recordar from public.detalle_de_cobro(current_setting('t.f')::uuid) where de_miembro_id = current_setting('t.m2')::uuid), false, 'puede_recordar es falso en gracia');
-- el último día de gracia todavía cuenta
reset role;
update public.fechas set fecha = public.hoy_rd() - 2 where id = current_setting('t.f')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m2')::uuid) $$, 'P0001',
  'Hoy es el último día de gracia de ' || current_setting('t.n2') || ': mañana ya le puedes recordar.', 'El último día de gracia dice que mañana sí');

-- gracia de 3 días: los días 0, 1, 2 y 3 no (dice cuántos quedan), el 4 sí
reset role;
update public.sanes set gracia_dias = 3 where id = current_setting('t.s')::uuid;
create function pg_temp.dia(p_d int) returns text language plpgsql as $f$
begin
  perform set_config('role', 'postgres', true);
  update public.fechas set fecha = public.hoy_rd() - p_d where id = current_setting('t.f')::uuid;
  perform pg_temp.como('a0000000-0000-4000-8000-000000000006');
  return (select porque_no from public.detalle_de_cobro(current_setting('t.f')::uuid) where de_miembro_id = current_setting('t.m2')::uuid);
end $f$;
select is(pg_temp.dia(0), current_setting('t.n2') || ' todavía tiene 3 días de gracia (hasta el ' || public.dia_corto(public.hoy_rd() + 3) || '): aún no se le puede enviar recordatorio.', 'Gracia 3, día 0: quedan 3');
select is(pg_temp.dia(1), current_setting('t.n2') || ' todavía tiene 2 días de gracia (hasta el ' || public.dia_corto(public.hoy_rd() + 2) || '): aún no se le puede enviar recordatorio.', 'día 1: quedan 2');
select is(pg_temp.dia(2), current_setting('t.n2') || ' todavía tiene 1 día de gracia (hasta el ' || public.dia_corto(public.hoy_rd() + 1) || '): aún no se le puede enviar recordatorio.', 'día 2: queda 1');
select is(pg_temp.dia(3), 'Hoy es el último día de gracia de ' || current_setting('t.n2') || ': mañana ya le puedes recordar.', 'día 3: hoy es el último');
select is(pg_temp.dia(4), null, 'día 4: ya se puede');
reset role;
-- 3. gracia 0: desde el mismo día
reset role;
update public.sanes set gracia_dias = 0 where id = current_setting('t.s')::uuid;
update public.fechas set fecha = public.hoy_rd() where id = current_setting('t.f')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select puede_recordar from public.detalle_de_cobro(current_setting('t.f')::uuid) where de_miembro_id = current_setting('t.m2')::uuid), true, 'Con gracia 0, desde el mismo día se puede');
select is(public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m2')::uuid), 'aviso', 'Devuelve «aviso» si tiene la app');
reset role;
select is((select texto from public.notificaciones where tipo = 'recordatorio' and persona_id = 'a0000000-0000-4000-8000-000000000002'),
  'Marisol C. te recuerda tu cuota de RD$1,000 · cuota del ' || public.dia_corto(public.hoy_rd()) || ' en Recuerdo', 'El aviso dice quién, monto, cuota y san');
select is((select datos from public.notificaciones where tipo = 'recordatorio'), jsonb_build_object('san_id', current_setting('t.s'), 'fecha_id', current_setting('t.f')), 'con san_id y fecha_id');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m2')::uuid) $$, 'P0001',
  'A ' || current_setting('t.n2') || ' ya le recordaste hoy: mañana puedes volver a recordarle.', 'Una vez cada 24 horas');
select ok((select ultimo_recordatorio from public.detalle_de_cobro(current_setting('t.f')::uuid) where de_miembro_id = current_setting('t.m2')::uuid) is not null, 'ultimo_recordatorio se llena');
-- pasadas 24 horas, otra vez
reset role;
update public.recordatorios_pago set creado = now() - interval '25 hours';
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is(public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m2')::uuid), 'aviso', 'Pasadas 24 horas se puede otra vez');

-- 4. quien ya envió
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.enviar_pago(current_setting('t.f')::uuid, (select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000006'), 1000);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m3')::uuid) $$, 'P0001', current_setting('t.n3') || ' ya te envió ese pago', 'Ya envió: no se recuerda');
select is((select estado || '/' || puedo_revisar || '/' || (pago_id is not null) || '/' || repetido from public.detalle_de_cobro(current_setting('t.f')::uuid) where de_miembro_id = current_setting('t.m3')::uuid), 'por_confirmar/true/true/false', 'detalle: por confirmar, se puede revisar, trae pago_id');
select is((select pago_id from public.detalle_de_cobro(current_setting('t.f')::uuid) where de_miembro_id = current_setting('t.m3')::uuid), (select id from public.pagos_por_confirmar()), 'y el pago es el mismo que da pagos_por_confirmar');

-- puedo_revisar solo cuando el pago está «enviado»
reset role;
update public.pagos set estado = 'no_llego' where fecha_id = current_setting('t.f')::uuid and de_miembro_id = current_setting('t.m3')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select puedo_revisar from public.detalle_de_cobro(current_setting('t.f')::uuid) where de_miembro_id = current_setting('t.m3')::uuid), false, 'Con «no llegó» ya no se puede revisar desde la hoja');
reset role;
update public.pagos set estado = 'enviado' where fecha_id = current_setting('t.f')::uuid and de_miembro_id = current_setting('t.m3')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');

-- 5. ajenos
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m3')::uuid) $$, 'P0001', 'Ese cobro no es tuyo', 'Otro miembro no recuerda');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m3')::uuid) $$, 'P0001', 'Ese cobro no es tuyo', 'Una persona de afuera tampoco');

-- 6. una persona sin la app
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s2', public.crear_san('{"nombre":"SinApp","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"primer_pago":"2026-11-02","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.ms', public.invitar(current_setting('t.s2')::uuid, 'Sin app', null, 1, true)::text, true);
select public.sortear_reparto(current_setting('t.s2')::uuid);
select public.activar_san(current_setting('t.s2')::uuid);
reset role;
insert into public.miembros_contacto (miembro_id, telefono) values (current_setting('t.ms')::uuid, '+18095550123') on conflict (miembro_id) do update set telefono = excluded.telefono;
select set_config('t.f2', (select f.id::text from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
                            where f.san_id = current_setting('t.s2')::uuid and m.persona_id = 'a0000000-0000-4000-8000-000000000006'), true);
update public.sanes set gracia_dias = 0 where id = current_setting('t.s2')::uuid;
update public.fechas set fecha = public.hoy_rd() where id = current_setting('t.f2')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select telefono from public.detalle_de_cobro(current_setting('t.f2')::uuid) where de_miembro_id = current_setting('t.ms')::uuid), '+18095550123', 'Quien organiza ve el teléfono de quien no tiene la app');
select is(public.recordar_pago(current_setting('t.f2')::uuid, current_setting('t.ms')::uuid), 'sin_app', 'Sin la app devuelve «sin_app»');
select is((select count(*)::int from public.detalle_de_cobro(current_setting('t.f')::uuid) where telefono is not null), 0, 'Y el teléfono sale solo para quien no tiene la app');

-- 7. tope diario
reset role;
insert into public.topes_personas (persona_id, tipo, limite) values ('a0000000-0000-4000-8000-000000000006', 'recordatorios', 1);
delete from public.topes_diarios;
update public.recordatorios_pago set creado = now() - interval '25 hours';
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is(public.recordar_pago(current_setting('t.f2')::uuid, current_setting('t.ms')::uuid), 'sin_app', 'El primero entra');
reset role;
update public.recordatorios_pago set creado = now() - interval '25 hours';
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.recordar_pago(current_setting('t.f')::uuid, current_setting('t.m2')::uuid) $$, 'P0001', 'Llegaste al tope de hoy (60 recordatorios). Mañana puedes seguir.', 'El tope diario se aplica');
select * from finish();
rollback;
