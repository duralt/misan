begin;
create extension if not exists pgtap with schema extensions;
select plan(34);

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

-- Oficina: la fecha 2 cobra Yokasta (M1_6); la fecha 1 cobra Darío (M1_9).
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is((select documento from public.cuenta_para_pagar('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000006')), '001-•••••••-0',
  'La cuenta para pagar llega con el documento tapado');

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select * from public.cuenta_para_pagar('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000006') $$,
  'P0001', 'Ese pago ya está confirmado', 'Si ya está confirmado no hace falta la cuenta');
select throws_ok($$ select * from public.cuenta_para_pagar('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000007') $$,
  'P0001', 'A esa persona no le toca cobrar en esa fecha', 'Solo se paga a quien cobra');

select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select * from public.cuenta_para_pagar('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000006') $$,
  'P0001', 'No puedes pagarte tu propia cuota', 'Nadie se paga su propia cuota');
select throws_ok($$ select * from public.cuenta_para_pagar('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000009') $$,
  'P0001', 'Todavía no puso su cuenta de cobro', 'Sin cuenta de cobro no hay a dónde pagar');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select * from public.cuenta_para_pagar('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000006') $$,
  'P0001', 'No eres miembro de este san', 'Quien no es del san no ve cuentas');
select is((select count(*)::int from public.pagos), 0, 'Quien no es del san no ve pagos');
select is((select count(*)::int from public.estado_cuotas), 0, 'Ni el estado de las cuotas');

-- Yokasta paga a Darío en la fecha 1 (debe 1000).
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.enviar_pago('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000009', 1500) $$,
  'P0001', 'El monto pasa lo que te falta por pagar (RD$1,000)', 'No se paga más de lo que se debe');
select throws_ok($$ select public.enviar_pago('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000009', 600) $$, 'P0001', 'El monto no cuadra: a Darío Santos le tocan RD$1,000 de tu parte.', 'Un monto que no es el exacto se niega (DB19)');
select lives_ok($$ select public.enviar_pago('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000009', 1000) $$, 'Y lo corrige antes de que lo revisen');
select results_eq($$ select count(*)::int, max(monto) from public.pagos
                      where fecha_id = 'd1000000-0000-4000-8000-000000000001' and de_miembro_id = 'c1000000-0000-4000-8000-000000000006' $$,
  $$ values (1, 1000) $$, 'Corregir no duplica el pago');

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select count(*)::int from public.notificaciones where tipo = 'pago_enviado'), 1,
  'Darío recibe los avisos de pago');
select throws_ok($$ select public.enviar_pago('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000006', 1000) $$,
  'P0001', 'Ese pago ya está confirmado', 'Un pago confirmado no se vuelve a enviar');

-- Junior envió a Yokasta en la fecha 2 y espera.
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select results_eq($$ select debe, enviado, confirmado, al_dia from public.estado_cuotas
                      where fecha_id = 'd1000000-0000-4000-8000-000000000002' and miembro_id = 'c1000000-0000-4000-8000-000000000007' $$,
  $$ values (1000, 1000, 0, false) $$, 'estado_cuotas: enviado pero sin confirmar');

select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.revisar_pago((select id from public.pagos where estado = 'enviado' and de_miembro_id = 'c1000000-0000-4000-8000-000000000007'), 'confirmado') $$,
  'P0001', 'Solo quien recibe el pago lo puede revisar', 'Solo quien recibe revisa');

select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.revisar_pago((select id from public.pagos where estado = 'enviado' and de_miembro_id = 'c1000000-0000-4000-8000-000000000007'), 'pendiente') $$,
  'P0001', 'Estado de pago no válido', 'Solo se confirma, rechaza o marca que no llegó');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where estado = 'enviado' and de_miembro_id = 'c1000000-0000-4000-8000-000000000007'), 'confirmado') $$,
  'Yokasta confirma el pago de Junior');
select results_eq($$ select debe, enviado, confirmado, al_dia from public.estado_cuotas
                      where fecha_id = 'd1000000-0000-4000-8000-000000000002' and miembro_id = 'c1000000-0000-4000-8000-000000000007' $$,
  $$ values (1000, 0, 1000, true) $$, 'estado_cuotas: al día');

select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is((select count(*)::int from public.notificaciones where tipo = 'pago_revisado'), 1,
  'Junior se entera de la confirmación');

-- Traspasos (San de Contabilidad: Ana Lucía cobra por la organizadora en la fecha 3).
select throws_ok($$ select public.registrar_traspaso('d2000000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000005', 100) $$,
  'P0001', 'Esa persona no cobra por quien organiza en esa fecha', 'El traspaso es solo para quien cobra por ella');
select lives_ok($$ select public.registrar_traspaso('d2000000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000004', 1500) $$, 'La organizadora registra un traspaso');
select is((select count(*)::int from public.pagos where tipo = 'traspaso'), 1, 'Quedó el traspaso');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select throws_ok($$ select public.registrar_traspaso('d2000000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000004', 100) $$,
  'P0001', 'Solo quien organiza registra traspasos', 'Una miembro no registra traspasos');

-- Cuenta enmascarada
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select terminacion from public.cuenta_enmascarada('a0000000-0000-4000-8000-000000000001')), '•••• 3456', 'cuenta_enmascarada solo enseña los últimos 4');
select is((select count(*)::int from public.cuentas_cobro), 0, 'Las cuentas de cobro no se leen directo');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select * from public.cuenta_enmascarada('a0000000-0000-4000-8000-000000000001') $$, 'P0001', 'No puedes ver esa cuenta',
  'Una desconocida no ve la cuenta');

-- Cambios de turno (oficina: Yokasta organiza y cobra la fecha 2 y Junior la 3). Solo se cambia lo que no ha llegado y no tiene pagos.
reset role;
delete from public.pagos where fecha_id = 'd1000000-0000-4000-8000-000000000002';
update public.fechas set fecha = public.hoy_rd() + 7 where id = 'd1000000-0000-4000-8000-000000000002';
update public.fechas set fecha = public.hoy_rd() + 14 where id = 'd1000000-0000-4000-8000-000000000003';
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.pedir_cambio('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000007', 'd1000000-0000-4000-8000-000000000003') $$,
  'P0001', 'Tú no cobras en esa fecha', 'Pides cambio solo de tu fecha');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select lives_ok($$ select set_config('t.cambio', public.pedir_cambio('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000007', 'd1000000-0000-4000-8000-000000000003')::text, true) $$,
  'Yokasta pide cambiar su fecha con Junior');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.resolver_cambio(current_setting('t.cambio')::uuid, true) $$,
  'P0001', 'Solo quien organiza resuelve cambios', 'Solo quien organiza resuelve');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is(public.responder_cambio(current_setting('t.cambio')::uuid, true), 'aceptado', 'Junior acepta y, como Yokasta organiza, el cambio queda hecho');
select is((select miembro_id from public.cobros where fecha_id = 'd1000000-0000-4000-8000-000000000002'), 'c1000000-0000-4000-8000-000000000007'::uuid,
  'Ahora la fecha 2 es de Junior');

-- Quien cobra solo parte de sus números: Darío (3 números) cobra 1 en una fecha de 4,000 por número.
reset role;
update public.sanes set cuota = 1000, estado = 'activo' where id = 'b0000000-0000-4000-8000-000000000002';
update public.cobros set numeros = 1 where fecha_id = 'd2000000-0000-4000-8000-000000000002'
  and miembro_id = 'c2000000-0000-4000-8000-000000000002';
select results_eq($$ select debe, al_dia from public.estado_cuotas
                      where fecha_id = 'd2000000-0000-4000-8000-000000000002'
                        and miembro_id = 'c2000000-0000-4000-8000-000000000002' $$,
  $$ values (0, true) $$, 'Quien cobra parte de sus números no debe nada (cobro por número = cupo × cuota / por fecha)');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.enviar_pago('d2000000-0000-4000-8000-000000000002', 'c2000000-0000-4000-8000-000000000003', 100) $$,
  'P0001', 'Ya no te falta nada por pagar en esa fecha', 'No se envía pago si no se debe nada');

select * from finish();
rollback;
