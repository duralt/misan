begin;
create extension if not exists pgtap with schema extensions;
select plan(16);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- ayudas de texto
select is(public.nombre_corto('Ana Rodríguez'), 'Ana R.', 'nombre_corto: nombre y apellido');
select is(public.nombre_corto('  beto  '), 'beto', 'nombre_corto: una palabra');
select is(public.nombre_corto(null), 'Alguien', 'nombre_corto: nulo');
select is(public.dinero(1000, 'DOP'), 'RD$1,000', 'dinero: miles con coma');
select is(public.dinero(1234567, 'DOP'), 'RD$1,234,567', 'dinero: millones');
select is(public.dinero(0, 'DOP'), 'RD$0', 'dinero: cero');
select is(public.dia_corto('2026-12-06'), '6 dic', 'dia_corto');

update public.sanes set estado = 'terminado' where estado = 'activo';
update public.pagos set estado = 'confirmado' where estado = 'enviado';
delete from public.notificaciones;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Claro","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"primer_pago":"2026-11-02","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.sortear_reparto(current_setting('t.s')::uuid);
select public.activar_san(current_setting('t.s')::uuid);
select set_config('t.f', (select f.id::text from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
                           where f.san_id = current_setting('t.s')::uuid and m.persona_id = 'a0000000-0000-4000-8000-000000000006'), true);
select set_config('t.m', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000006'), true);
select set_config('t.dia', public.dia_corto((select fecha from public.fechas where id = current_setting('t.f')::uuid)), true);

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.p', public.enviar_pago(current_setting('t.f')::uuid, current_setting('t.m')::uuid, 1000)::text, true);
reset role;
select is((select texto from public.notificaciones where tipo = 'pago_enviado'),
  'Darío S. te envió RD$1,000 · cuota del ' || current_setting('t.dia') || ' en Claro · sin comprobante', 'Pago enviado: quién, monto con coma, cuota, san y sin comprobante');
select is((select datos from public.notificaciones where tipo = 'pago_enviado'),
  jsonb_build_object('pago_id', current_setting('t.p'), 'san_id', current_setting('t.s'), 'fecha_id', current_setting('t.f')), 'y trae pago_id, san_id y fecha_id');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.revisar_pago(current_setting('t.p')::uuid, 'confirmado');
reset role;
select is((select texto from public.notificaciones where tipo = 'pago_revisado' order by creada desc limit 1),
  'Marisol C. confirmó tu pago de RD$1,000 · cuota del ' || current_setting('t.dia') || ' en Claro', 'Confirmado: quién, monto, cuota y san');
select is((select datos from public.notificaciones where tipo = 'pago_revisado' order by creada desc limit 1),
  jsonb_build_object('pago_id', current_setting('t.p'), 'san_id', current_setting('t.s'), 'fecha_id', current_setting('t.f'), 'estado', 'confirmado'), 'con sus tres ids');

-- rechazado y «no llegó» sobre pagos nuevos
update public.pagos set estado = 'enviado', revisado_por = null, revisado = null where id = current_setting('t.p')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.revisar_pago(current_setting('t.p')::uuid, 'rechazado');
reset role;
select is((select count(*)::int from public.notificaciones where tipo = 'pago_revisado' and texto = 'Marisol C. rechazó tu pago de RD$1,000 · cuota del ' || current_setting('t.dia') || ' en Claro'), 1, 'Rechazado');
update public.pagos set estado = 'enviado', revisado_por = null, revisado = null where id = current_setting('t.p')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.revisar_pago(current_setting('t.p')::uuid, 'no_llego');
reset role;
select is((select count(*)::int from public.notificaciones where tipo = 'pago_revisado' and texto = 'Marisol C. dice que no le llegó tu pago de RD$1,000 · cuota del ' || current_setting('t.dia') || ' en Claro'), 1, 'No llegó');
select is((select count(*)::int from public.notificaciones where texto ~ 'RD\$[0-9]{4,}'), 0, 'Ningún aviso lleva un monto sin coma');
select is((select count(*)::int from public.notificaciones where texto ~ '\.$'), 0, 'Ningún aviso termina en punto');
-- avisos que no son de dinero
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.cambiar_fecha(current_setting('t.f')::uuid, (select fecha + 1 from public.fechas where id = current_setting('t.f')::uuid));
reset role;
select matches((select texto from public.notificaciones where tipo = 'fecha_cambiada' limit 1), '^Marisol C\. cambió la fecha \d+ de Claro al \d+ [a-z]{3}$', 'Fecha cambiada: quién, san y fecha corta');
select * from finish();
rollback;
