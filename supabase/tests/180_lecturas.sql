begin;
create extension if not exists pgtap with schema extensions;
select plan(92);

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
create function pg_temp.mi(v_san uuid, v_nombre text) returns uuid language sql as $f$
  select id from public.miembros where san_id = v_san and nombre = v_nombre
$f$;

-- Marisol (06) organiza. Darío 02, Junior 03, Ana 04, Yokasta 01, Eddy 05.
-- La liquidación de cada fecha: neto = lo que cobra − su cuota; pagan los negativos a los positivos, de mayor a menor y por nombre.

-- =====================================================================
-- San A: cuota 900, cupo 6, 3 números por fecha, un número vale 6 × 900 / 3 = 1,800.
-- Fecha 1 cobran Marisol (2 números) y Darío (1); fecha 2 cobran Junior, Ana y Yokasta (1 cada una).
-- Fecha 1: netos Marisol +1,800, Darío +900; pagan Junior, Ana y Yokasta 900 cada una (por nombre: Ana, Junior, Yokasta)
--   Ana → Marisol 900; Junior → Marisol 900; Yokasta → Darío 900.
-- Fecha 2: netos Junior, Ana, Yokasta +900; pagan Marisol 1,800 y Darío 900
--   Marisol → Ana 900 y Junior 900; Darío → Yokasta 900.
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.a', public.crear_san('{"nombre":"Lecturas A","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":900,"cupo":6,"numeros_por_fecha":3,"tope_por_persona":2,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":2}'::jsonb)::text, true);
select public.armar_san(current_setting('t.a')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
  '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Junior","telefono":"809-555-0003","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Ana","telefono":"809-555-0004","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Yokasta","telefono":"809-555-0001","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]}]'::jsonb);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000002', current_setting('t.a')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000003', current_setting('t.a')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000004', current_setting('t.a')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000001', current_setting('t.a')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.activar_san(current_setting('t.a')::uuid);
select set_config('t.a1', (select id::text from public.fechas where san_id = current_setting('t.a')::uuid and n = 1), true);
select set_config('t.a2', (select id::text from public.fechas where san_id = current_setting('t.a')::uuid and n = 2), true);
select set_config('t.org', pg_temp.mi(current_setting('t.a')::uuid, 'Marisol Cruz')::text, true);

select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select para_nombre, monto, estado, via, cubierta_por from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid) $$,
  $$ values ('Marisol Cruz', 900, 'pendiente', 'directo', null::text) $$, 'Junior paga 900 de una vez a Marisol en la fecha 1');
select is((select sum(monto)::int from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid)),
          (select e.debe from public.estado_cuotas e join public.miembros mm on mm.id = e.miembro_id where e.fecha_id = current_setting('t.a1')::uuid and mm.persona_id = 'a0000000-0000-4000-8000-000000000003'),
          'La suma es lo que estado_cuotas dice que debe');
select is((select count(*)::int from public.mis_pagos_de_fecha(current_setting('t.a2')::uuid)), 0, 'En su propia fecha Junior no paga nada');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid) $$, $$ values ('Marisol Cruz', 900) $$, 'Ana, la primera por nombre, también paga 900 a Marisol');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid) $$, $$ values ('Darío', 900) $$, 'Yokasta, la tercera, paga 900 a Darío (a Marisol ya le llegaron sus 1,800)');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.a2')::uuid) order by para_nombre $$,
  $$ values ('Ana', 900), ('Junior', 900) $$, 'Marisol debe 1,800 en la fecha 2: 900 a Ana y 900 a Junior');
select is((select sum(monto)::int from public.mis_pagos_de_fecha(current_setting('t.a2')::uuid)), 1800, 'y suman 1,800');
select is((select count(*)::int from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid)), 0, 'En su fecha Marisol no paga nada');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.a2')::uuid) $$, $$ values ('Yokasta', 900) $$, 'Darío debe 900 en la fecha 2 y se los paga a Yokasta');

-- cuenta_para_pagar: la cuenta completa solo para quien de verdad tiene que pagarle a esa persona en esa fecha
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select * from public.cuenta_para_pagar(current_setting('t.a2')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Junior')) $$, 'Marisol, a quien le toca pagarle a Junior en la fecha 2, recibe su cuenta');
select is((select count(*)::int from public.cuenta_para_pagar(current_setting('t.a2')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Junior'))), 1, 'y es una sola cuenta');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.a2')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Junior')) $$,
  'P0001', 'No te toca pagarle a esa persona en esa fecha', 'Ana cobra esa fecha y no debe nada: no recibe la cuenta');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.a2')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Junior')) $$,
  'P0001', 'No eres miembro de este san', 'Quien no es del san, tampoco');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.a1')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Ana')) $$,
  'P0001', 'A esa persona no le toca cobrar en esa fecha', 'Ni la de alguien a quien no le toca cobrar esa fecha');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.a1')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Darío')) $$,
  'P0001', 'No te toca pagarle a esa persona en esa fecha', 'Darío cobra esa fecha pero a Junior no le toca pagarle: la restricción nueva la niega (pagar_a la dejaba pasar)');

-- estados: enviado, no llegó, confirmado
select public.enviar_pago(current_setting('t.a1')::uuid, current_setting('t.org')::uuid, 900);
select results_eq($$ select para_nombre, estado from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid) $$, $$ values ('Marisol Cruz', 'enviado') $$, 'Tras enviar, el pago sale enviado');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.a1')::uuid and de_miembro_id = pg_temp.mi(current_setting('t.a')::uuid, 'Junior')), 'no_llego');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select para_nombre, estado from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid) $$, $$ values ('Marisol Cruz', 'no_llego') $$, '«No llegó» se lee tal cual');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select public.enviar_pago(current_setting('t.a1')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Darío'), 900);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.a1')::uuid and de_miembro_id = pg_temp.mi(current_setting('t.a')::uuid, 'Yokasta')), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select results_eq($$ select para_nombre, estado from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid) $$, $$ values ('Darío', 'confirmado') $$, 'Y confirmado también');

-- lo_que_te_llega
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select bruto, cuota_propia, ganancia, neto, n::int, via, recibido, por_confirmar from public.lo_que_te_llega(current_setting('t.a2')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Junior')) $$,
  $$ values (1800, 900, 0, 900, 2, 'directo', 0, 0) $$, 'Junior en la fecha 2: bruto 1,800, su cuota 900, neto 900, nada recibido');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.enviar_pago(current_setting('t.a2')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Junior'), 900);
select results_eq($$ select recibido, por_confirmar from public.lo_que_te_llega(current_setting('t.a2')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Junior')) $$, $$ values (0, 900) $$, 'Con 900 enviados: por confirmar 900');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.a2')::uuid), 'confirmado');
select results_eq($$ select recibido, por_confirmar from public.lo_que_te_llega(current_setting('t.a2')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Junior')) $$, $$ values (900, 0) $$, 'Confirmados: recibido 900');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select bruto, cuota_propia, neto from public.lo_que_te_llega(current_setting('t.a1')::uuid, current_setting('t.org')::uuid) $$,
  $$ values (3600, 1800, 1800) $$, 'Marisol (2 números) en la fecha 1: bruto 3,600, cuota 1,800, neto 1,800');

-- =====================================================================
-- Con medios: un número vale 4 × 1000 / 2 = 2,000. Fecha 1: Marisol (1 número, +1,000), Darío y Junior (medio, +500 cada uno);
-- pagan Ana y Yokasta 1,000: Ana → Marisol 1,000; Yokasta → Darío 500 y Junior 500.
-- Fecha 2: Ana y Yokasta +1,000; pagan Marisol 1,000, Darío 500 y Junior 500: Marisol → Ana 1,000; Darío → Yokasta 500; Junior → Yokasta 500.
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.b', public.crear_san('{"nombre":"Lecturas B","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":1,"orden":"a_mano","medios":true,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select public.armar_san(current_setting('t.b')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":0.5,"cobros":[{"n":1,"numeros":0.5,"pedido":true}]},
    {"nombre":"Junior","telefono":"809-555-0003","numeros":0.5,"cobros":[{"n":1,"numeros":0.5,"pedido":true}]},
    {"nombre":"Ana","telefono":"809-555-0004","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Yokasta","telefono":"809-555-0001","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]}]'::jsonb);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000002', current_setting('t.b')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000003', current_setting('t.b')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000004', current_setting('t.b')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000001', current_setting('t.b')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.activar_san(current_setting('t.b')::uuid);
select set_config('t.b1', (select id::text from public.fechas where san_id = current_setting('t.b')::uuid and n = 1), true);
select set_config('t.b2', (select id::text from public.fechas where san_id = current_setting('t.b')::uuid and n = 2), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.b1')::uuid) $$, $$ values ('Marisol Cruz', 1000) $$, 'Con medios: Ana paga 1,000 a Marisol');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.b1')::uuid) order by para_nombre $$, $$ values ('Darío', 500), ('Junior', 500) $$, 'Yokasta paga 500 a Darío y 500 a Junior (medio número cada uno)');
select is((select sum(monto)::int from public.mis_pagos_de_fecha(current_setting('t.b1')::uuid)), 1000, 'y suman lo que debe');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.b2')::uuid) $$, $$ values ('Yokasta', 500) $$, 'Darío (medio número) debe 500 en la fecha 2 y se los paga a Yokasta');
select is((select count(*)::int from public.mis_pagos_de_fecha(current_setting('t.b1')::uuid)), 0, 'En la fecha 1 cobra 1,000 y su cuota es 500: no paga');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.b2')::uuid) $$, $$ values ('Yokasta', 500) $$, 'Junior (medio número) también paga 500 a Yokasta');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.b2')::uuid) $$, $$ values ('Ana', 1000) $$, 'Marisol paga 1,000 a Ana en la fecha 2');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.mis_pagos_de_fecha(current_setting('t.b1')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Una persona ajena al san no lee nada');
select throws_ok($$ select public.ver_salidas(current_setting('t.b')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Ni sus salidas');
select throws_ok($$ select public.lo_que_te_llega(current_setting('t.b1')::uuid, current_setting('t.org')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Ni lo que te llega');

-- =====================================================================
-- Personas con 1 y 2 números, cuota 1,000 (antes se partía en 333.33 y 666.67): cupo 6, 3 por fecha, un número vale 2,000.
-- Fecha 1 cobran Marisol (1) y Junior (2): netos +1,000 y +2,000; pagan Ana, Darío y Yokasta 1,000 (Ana, Darío, Yokasta)
--   Ana → Junior 1,000; Darío → Junior 1,000; Yokasta → Marisol 1,000.
-- Fecha 2 cobran Darío, Ana y Yokasta (+1,000 cada una); pagan Junior 2,000 y Marisol 1,000
--   Junior → Ana 1,000 y Darío 1,000; Marisol → Yokasta 1,000.
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.l', public.crear_san('{"nombre":"Lecturas L","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":6,"numeros_por_fecha":3,"tope_por_persona":2,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select public.armar_san(current_setting('t.l')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Junior","telefono":"809-555-0003","numeros":2,"cobros":[{"n":1,"numeros":2,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Ana","telefono":"809-555-0004","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Yokasta","telefono":"809-555-0001","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]}]'::jsonb);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000002', current_setting('t.l')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000003', current_setting('t.l')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000004', current_setting('t.l')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000001', current_setting('t.l')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.activar_san(current_setting('t.l')::uuid);
select set_config('t.l1', (select id::text from public.fechas where san_id = current_setting('t.l')::uuid and n = 1), true);
select set_config('t.l2', (select id::text from public.fechas where san_id = current_setting('t.l')::uuid and n = 2), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.l1')::uuid) $$, $$ values ('Junior', 1000) $$, 'Con 1 y 2 números: Ana paga 1,000 enteros a Junior');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.l1')::uuid) $$, $$ values ('Junior', 1000) $$, 'Darío también paga 1,000 a Junior');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.l1')::uuid) $$, $$ values ('Marisol Cruz', 1000) $$, 'Yokasta paga 1,000 a Marisol');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.l2')::uuid) order by para_nombre $$, $$ values ('Ana', 1000), ('Darío', 1000) $$, 'Con tres personas cobrando, Junior (2 números) paga 1,000 a Ana y 1,000 a Darío');
select is((select sum(monto)::int from public.mis_pagos_de_fecha(current_setting('t.l2')::uuid)),
          (select e.debe from public.estado_cuotas e join public.miembros mm on mm.id = e.miembro_id where e.fecha_id = current_setting('t.l2')::uuid and mm.persona_id = 'a0000000-0000-4000-8000-000000000003'), 'y suman lo que debe: 2,000');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.l2')::uuid) $$, $$ values ('Yokasta', 1000) $$, 'Marisol paga 1,000 a Yokasta');
select is((select sum(neto)::int from public.estado_cuotas e where e.fecha_id = current_setting('t.l1')::uuid and neto > 0), 3000, 'Lo que les toca a quienes cobran en la fecha 1 suma 3,000: sus netos');

-- =====================================================================
-- Quien cobra y además debe: Junior tiene 3 números pero su cobro en la fecha 1 es de 1 (se arregla a mano después de armar).
-- Un número vale 2,000. Fecha 1: Marisol, Darío y Ana +1,000 cada una; Junior 2,000 − 3,000 = −1,000. Paga Junior: → Ana (por nombre).
-- =====================================================================
select set_config('t.f', public.crear_san('{"nombre":"Lecturas F","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":6,"numeros_por_fecha":3,"tope_por_persona":3,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select public.armar_san(current_setting('t.f')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Junior","telefono":"809-555-0003","numeros":3,"cobros":[{"n":2,"numeros":3,"pedido":true}]},
    {"nombre":"Ana","telefono":"809-555-0004","numeros":1,"cobros":[{"n":1,"numeros":1,"pedido":true}]}]'::jsonb);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000002', current_setting('t.f')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000003', current_setting('t.f')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000004', current_setting('t.f')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.activar_san(current_setting('t.f')::uuid);
select set_config('t.f1', (select id::text from public.fechas where san_id = current_setting('t.f')::uuid and n = 1), true);
reset role;
update public.cobros set fecha_id = current_setting('t.f1')::uuid, numeros = 1 where miembro_id = pg_temp.mi(current_setting('t.f')::uuid, 'Junior');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.f1')::uuid) $$, $$ values ('Ana', 1000) $$, 'Junior cobra 1 número y además debe: paga 1,000 a Ana');
select is((select sum(monto)::int from public.mis_pagos_de_fecha(current_setting('t.f1')::uuid)),
          (select e.debe from public.estado_cuotas e join public.miembros mm on mm.id = e.miembro_id where e.fecha_id = current_setting('t.f1')::uuid and mm.persona_id = 'a0000000-0000-4000-8000-000000000003'), 'y es lo que debe: 3,000 − 2,000');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select is((select count(*)::int from public.mis_pagos_de_fecha(current_setting('t.f1')::uuid)), 0, 'Ana, que solo cobra, no paga nada');

-- =====================================================================
-- Con cobro por quien organiza (personas sin la app): fecha 2 cobran Abuela y Tío (+1,000 cada una); pagan Darío y Marisol 1,000.
-- Darío → Abuela, que va por quien organiza: una sola fila, a Marisol. Marisol → Tío: es ella misma, no sale.
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.g', public.crear_san('{"nombre":"Lecturas G","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select public.armar_san(current_setting('t.g')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Abuela","numeros":1,"sin_app":true,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Tío","numeros":1,"sin_app":true,"cobros":[{"n":2,"numeros":1,"pedido":true}]}]'::jsonb);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000002', current_setting('t.g')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.activar_san(current_setting('t.g')::uuid);
select set_config('t.g2', (select id::text from public.fechas where san_id = current_setting('t.g')::uuid and n = 2), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select results_eq($$ select para_nombre, monto, via from public.mis_pagos_de_fecha(current_setting('t.g2')::uuid) $$, $$ values ('Marisol Cruz', 1000, 'organizadora') $$,
  'Cuando cobra una persona sin la app, una sola fila a quien organiza');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select via, propio, monto from public.mis_pagos_de_fecha(current_setting('t.g2')::uuid) $$, $$ values ('organizadora'::text, true, 1000) $$,
  'Y a quien organiza le sale su cuota para la persona que lleva, marcada como propio (DB18)');
reset role;
insert into public.cuentas_cobro (persona_id, banco, tipo, numero, titular, documento)
  values ('a0000000-0000-4000-8000-000000000006', 'Banco Prueba', 'ahorro', '123456789', 'Marisol Cruz', '00100000001');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select results_eq($$ select banco, documento from public.cuenta_para_pagar(current_setting('t.g2')::uuid, pg_temp.mi(current_setting('t.g')::uuid, 'Marisol Cruz')) $$,
  $$ values ('Banco Prueba', '001-•••••••-1') $$, 'Cuando el cobro es por quien organiza, la cuenta es la de quien organiza (documento tapado)');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.g2')::uuid, pg_temp.mi(current_setting('t.g')::uuid, 'Abuela')) $$, 'P0001', 'A esa persona no le toca cobrar en esa fecha',
  'y no la de la persona sin la app');

-- =====================================================================
-- Cubierta (fechas ya llegadas): fecha 1 cobran Marisol y Darío (+1,000); pagan Ana y Junior 1,000: Ana → Darío; Junior → Marisol.
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.d', public.crear_san('{"nombre":"Lecturas D","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select public.armar_san(current_setting('t.d')::uuid, jsonb_build_array(jsonb_build_object('n', 1, 'fecha', current_date - 14), jsonb_build_object('n', 2, 'fecha', current_date - 7)),
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Junior","telefono":"809-555-0003","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Ana","telefono":"809-555-0004","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]}]'::jsonb);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000002', current_setting('t.d')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000003', current_setting('t.d')::uuid);
select pg_temp.acepta('a0000000-0000-4000-8000-000000000004', current_setting('t.d')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.activar_san(current_setting('t.d')::uuid);
select set_config('t.d1', (select id::text from public.fechas where san_id = current_setting('t.d')::uuid and n = 1), true);
-- 0.46.0: esta prueba espera la cubierta a prorrata (mitad a Marisol, mitad a Darío), que es la regla de reparto de antes
reset role;
update public.fechas set reparto = 1 where id = current_setting('t.d1')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.cubrir_cuota(current_setting('t.d1')::uuid, pg_temp.mi(current_setting('t.d')::uuid, 'Junior'));
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select para_nombre, monto, cubierta_por from public.mis_pagos_de_fecha(current_setting('t.d1')::uuid) $$,
  $$ values ('Marisol Cruz', 1000, 'Marisol Cruz') $$, 'Si Marisol cubrió la cuota de Junior, sale quién la cubrió');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.d1')::uuid, pg_temp.mi(current_setting('t.d')::uuid, 'Marisol Cruz')) $$, 'P0001', 'Marisol Cruz cubrió esa cuota: págale a esa persona.', 'Con la cuota cubierta, la cuenta no se da (restricción nueva)');

-- cuenta_para_devolver con una cubierta: quien debía ve la cuenta de quien cubrió
select set_config('t.cub', (select id::text from public.cubiertas where fecha_id = current_setting('t.d1')::uuid and deudor_miembro_id = pg_temp.mi(current_setting('t.d')::uuid, 'Junior') limit 1), true);
select is((select count(*)::int from public.cuenta_para_devolver(p_cubierta => current_setting('t.cub')::uuid)), 1, 'Junior ve la cuenta de quien cubrió (Marisol ya la tiene guardada)');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select * from public.cuenta_para_devolver(p_cubierta => current_setting('t.cub')::uuid) $$, 'P0001', 'No te toca devolver eso', 'Otra persona no la ve');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select * from public.cuenta_para_devolver() $$, 'P0001', 'Pide una sola cosa: una salida, una cubierta o una división', 'Hay que pedir una cosa');
select throws_ok($$ select * from public.cuenta_para_devolver(p_cubierta => current_setting('t.cub')::uuid, p_salida => current_setting('t.cub')::uuid) $$, 'P0001', 'Pide una sola cosa: una salida, una cubierta o una división', 'Y solo una');
reset role;
delete from public.cuentas_cobro where persona_id = 'a0000000-0000-4000-8000-000000000006';
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is((select count(*)::int from public.cuenta_para_devolver(p_cubierta => current_setting('t.cub')::uuid)), 0, 'Si quien recibe no tiene cuenta guardada, sale vacío y sin error');

-- =====================================================================
-- Salidas (san A): quien sale, quien toma y quien organiza; dentro del san los montos los ven todos los miembros
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.enviar_pago(current_setting('t.a1')::uuid, current_setting('t.org')::uuid, 900);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.a1')::uuid and de_miembro_id = pg_temp.mi(current_setting('t.a')::uuid, 'Ana')), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select set_config('t.s1', public.pedir_salida(current_setting('t.a')::uuid)::text, true);
select results_eq($$ select estado, sale_nombre, toma_nombre, toma_es_organiza, monto, devuelto, falta, pedida_por_organiza from public.ver_salidas(current_setting('t.a')::uuid) $$,
  $$ values ('buscando', 'Yokasta', null::text, false, 900, 0, 900, false) $$, 'Quien sale ve su salida con los montos');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select estado, sale_nombre, monto, devuelto, falta from public.ver_salidas(current_setting('t.a')::uuid) $$, $$ values ('buscando', 'Yokasta', 900, 0, 900) $$, 'Otra persona del san también ve la salida y sus montos: dentro del san el dinero es transparente');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.tomar_numero(current_setting('t.s1')::uuid, null, null);
select results_eq($$ select estado, toma_nombre, toma_es_organiza from public.ver_salidas(current_setting('t.a')::uuid) $$, $$ values ('por_devolver', 'Marisol Cruz', true) $$, '«Lo tomo yo»: toma quien organiza');
select is((select count(*)::int from public.cuenta_para_devolver(p_salida => current_setting('t.s1')::uuid)), 1, 'Quien toma ve la cuenta de quien sale (Yokasta la tiene guardada)');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select * from public.cuenta_para_devolver(p_salida => current_setting('t.s1')::uuid) $$, 'P0001', 'No te toca devolver eso', 'Otra persona no la ve');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.pagar_devolucion(current_setting('t.s1')::uuid, 900, null);
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select public.revisar_pago((select id from public.pagos where salida_id = current_setting('t.s1')::uuid), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select * from public.cuenta_para_devolver(p_salida => current_setting('t.s1')::uuid) $$, 'P0001', 'No te toca devolver eso', 'Con la salida aplicada ya no hay nada que devolver');
select results_eq($$ select estado, monto, devuelto, falta from public.ver_salidas(current_setting('t.a')::uuid) $$, $$ values ('aplicada', 900, 900, 0) $$, 'Aplicada: 900, 900 y 0');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select estado, monto, devuelto, falta from public.ver_salidas(current_setting('t.a')::uuid) $$, $$ values ('aplicada', 900, 900, 0) $$, 'y los demás miembros ven lo mismo');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select ok((select bool_and(to_jsonb(v)::text !~ '809555') from public.ver_salidas(current_setting('t.a')::uuid) v), 'Sin teléfonos');

-- 3. la persona propuesta y la invitación normal (Ana sale, Eddy (05) podría tomar su número)
select set_config('t.s2', public.pedir_salida(current_setting('t.a')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Ana'))::text, true);
select public.tomar_numero(current_setting('t.s2')::uuid, 'Nueva Persona', '+18095550099');
select results_eq($$ select estado, toma_nombre, pedida_por_organiza from public.ver_salidas(current_setting('t.a')::uuid) where salida_id = current_setting('t.s2')::uuid $$,
  $$ values ('esperando_persona', 'Nueva Persona', true) $$, 'El nombre de quien toma sale aunque aún no tenga cuenta');
reset role;
select set_config('t.cod', (select codigo from public.miembros_invitacion where miembro_id = (select toma_miembro_id from public.salidas where id = current_setting('t.s2')::uuid)), true);
select pg_temp.como(null);
select results_eq($$ select personal, por_salida, sale_nombre from public.ver_invitacion(current_setting('t.cod')) $$, $$ values (true, true, 'Ana') $$,
  'ver_invitacion dice que es por una salida y de quién');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Nueva Persona'), true) $$, 'P0001', 'Esa invitación no es tuya',
  'Una propuesta sin cuenta enlazada no se acepta con responder_invitacion: solo con su código');
select lives_ok($$ select public.rechazar_invitacion(current_setting('t.cod')) $$, 'Eddy rechaza por la invitación normal');
reset role;
select is((select estado from public.salidas where id = current_setting('t.s2')::uuid), 'buscando', 'Equivale a responder_salida(…, false): la salida vuelve a buscar');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Nueva Persona'), 0, 'y la fila propuesta se descarta');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.tomar_numero(current_setting('t.s2')::uuid, 'Eddy', '809-555-0005');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Eddy'), true) $$, 'Eddy acepta con responder_invitacion (su fila ya está enlazada a su cuenta)');
reset role;
select is((select estado from public.salidas where id = current_setting('t.s2')::uuid), 'por_devolver', 'Equivale a responder_salida(…, true)');
select is((select estado::text from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Eddy'), 'invitado', 'y la fila sigue invitada hasta que se aplique');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Eddy'), true) $$, 'P0001', 'Ya respondiste esa invitación', 'No se responde dos veces');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.cancelar_salida(current_setting('t.s2')::uuid);
select set_config('t.s3', public.pedir_salida(current_setting('t.a')::uuid, pg_temp.mi(current_setting('t.a')::uuid, 'Ana'))::text, true);
select public.tomar_numero(current_setting('t.s3')::uuid, 'Otra Persona', '+18095550098');
reset role;
select set_config('t.cod3', (select codigo from public.miembros_invitacion where miembro_id = (select toma_miembro_id from public.salidas where id = current_setting('t.s3')::uuid)), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.aceptar_invitacion(current_setting('t.cod3')) $$, 'Eddy acepta con el código');
reset role;
select is((select estado from public.salidas where id = current_setting('t.s3')::uuid), 'por_devolver', 'Equivale a responder_salida(…, true) también por el código');
select results_eq($$ select estado::text, persona_id from public.miembros where id = (select toma_miembro_id from public.salidas where id = current_setting('t.s3')::uuid) $$,
  $$ values ('invitado', 'a0000000-0000-4000-8000-000000000005'::uuid) $$, 'La fila sigue invitada, ya con la cuenta de Eddy');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.aceptar_invitacion(current_setting('t.cod3')) $$, 'P0001', null, 'El código no sirve dos veces');

-- =====================================================================
-- revisar_pago con lo que vio quien cobra: la app web solo guarda milisegundos
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.enviar_pago(current_setting('t.a1')::uuid, current_setting('t.org')::uuid, 900);
select set_config('t.pg', (select id::text from public.pagos where fecha_id = current_setting('t.a1')::uuid and de_miembro_id = pg_temp.mi(current_setting('t.a')::uuid, 'Junior')), true);
select set_config('t.t1', (select enviado::text from public.pagos where id = current_setting('t.pg')::uuid), true);
select pg_sleep(0.02);
select public.enviar_pago(current_setting('t.a1')::uuid, current_setting('t.org')::uuid, 900);
select isnt((select enviado::text from public.pagos where id = current_setting('t.pg')::uuid), current_setting('t.t1'), 'Al reenviar se actualiza la hora de envío');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.revisar_pago(current_setting('t.pg')::uuid, 'confirmado', current_setting('t.t1')::timestamptz) $$, 'P0001', 'Ese pago cambió: míralo otra vez.', 'Con lo que vio de otro envío, se niega');
select is((select estado::text from public.pagos where id = current_setting('t.pg')::uuid), 'enviado', 'y el pago sigue enviado');
select lives_ok($$ select public.revisar_pago(current_setting('t.pg')::uuid, 'confirmado',
    date_trunc('milliseconds', (select enviado from public.pagos where id = current_setting('t.pg')::uuid)) + interval '300 microseconds') $$,
  'Con lo que vio truncado a milisegundos (difiere solo en microsegundos), confirma');
select is((select estado::text from public.pagos where id = current_setting('t.pg')::uuid), 'confirmado', 'Queda confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.enviar_pago(current_setting('t.d1')::uuid, pg_temp.mi(current_setting('t.d')::uuid, 'Darío'), 1000);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.d1')::uuid and de_miembro_id = pg_temp.mi(current_setting('t.d')::uuid, 'Ana') and estado = 'enviado'), 'confirmado') $$, 'Sin lo que vio, funciona como siempre');
select is((select count(*)::int from pg_proc where proname = 'revisar_pago' and pronamespace = 'public'::regnamespace), 1, 'Solo queda una revisar_pago');

-- =====================================================================
-- cuenta_para_devolver con una división (san B, con medios): Ana le cede medio número a Eddy
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.enviar_pago(current_setting('t.b1')::uuid, pg_temp.mi(current_setting('t.b')::uuid, 'Marisol Cruz'), 1000);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.b1')::uuid and de_miembro_id = pg_temp.mi(current_setting('t.b')::uuid, 'Ana')), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select set_config('t.dv', public.pedir_division(current_setting('t.b')::uuid, 'Eddy', '809-555-0005', 0.5)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.responder_division_persona(current_setting('t.dv')::uuid, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.responder_division(current_setting('t.dv')::uuid, true);
reset role;
select is((select estado from public.divisiones where id = current_setting('t.dv')::uuid), 'por_devolver', 'La división queda por pagar su parte');
insert into public.cuentas_cobro (persona_id, banco, tipo, numero, titular, documento)
  values ('a0000000-0000-4000-8000-000000000004', 'Banco Ana', 'ahorro', '555000111', 'Ana Lucía', null);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select results_eq($$ select banco, titular from public.cuenta_para_devolver(p_division => current_setting('t.dv')::uuid) $$, $$ values ('Banco Ana', 'Ana Lucía') $$, 'Quien entra por la división ve la cuenta de quien le cede el número');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select * from public.cuenta_para_devolver(p_division => current_setting('t.dv')::uuid) $$, 'P0001', 'No te toca devolver eso', 'Quien organiza no la ve');

-- sin sesión
select pg_temp.como(null);
select throws_ok($$ select public.mis_pagos_de_fecha(current_setting('t.b1')::uuid) $$, '42501', null, 'Sin sesión no hay mis_pagos_de_fecha');
select throws_ok($$ select public.ver_salidas(current_setting('t.b')::uuid) $$, '42501', null, 'ni ver_salidas');
select throws_ok($$ select public.lo_que_te_llega(current_setting('t.b1')::uuid, current_setting('t.org')::uuid) $$, '42501', null, 'ni lo_que_te_llega');
select throws_ok($$ select public.revisar_pago(current_setting('t.pg')::uuid, 'confirmado') $$, '42501', null, 'ni revisar_pago');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.b1')::uuid, current_setting('t.org')::uuid) $$, '42501', null, 'ni cuenta_para_pagar');
select throws_ok($$ select * from public.cuenta_para_devolver(p_division => current_setting('t.dv')::uuid) $$, '42501', null, 'ni cuenta_para_devolver');

select * from finish();
rollback;
