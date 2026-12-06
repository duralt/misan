begin;
create extension if not exists pgtap with schema extensions;
select plan(55);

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

-- Marisol (06) organiza. Darío 02, Junior 03, Ana 04, Yokasta 01, Eddy 05.
-- San A: cuota 900, cupo 6, 3 números por fecha. Fecha 1 cobran Marisol (2 números) y Darío (1); fecha 2 cobran Junior, Ana y Yokasta (1 cada una).
-- Un número vale 6 × 900 / 3 = 1,800.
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
select set_config('t.org', (select id::text from public.miembros where san_id = current_setting('t.a')::uuid and rol = 'organizadora'), true);

-- 1. mis_pagos_de_fecha
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select para_nombre, monto, estado, via, cubierta_por from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid) order by para_nombre $$,
  $$ values ('Darío', 300, 'pendiente', 'directo', null::text), ('Marisol Cruz', 600, 'pendiente', 'directo', null::text) $$,
  'Junior debe 900 en la fecha 1: 600 a Marisol (2 números) y 300 a Darío (1)');
select is((select sum(monto)::int from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid)),
          (select e.debe from public.estado_cuotas e join public.miembros mm on mm.id = e.miembro_id where e.fecha_id = current_setting('t.a1')::uuid and mm.persona_id = 'a0000000-0000-4000-8000-000000000003'), 'La suma es lo que estado_cuotas dice que debe');
select is((select count(*)::int from public.mis_pagos_de_fecha(current_setting('t.a2')::uuid)), 0, 'En su propia fecha, sola, Junior no le paga a nadie');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.a2')::uuid) order by para_nombre $$,
  $$ values ('Ana', 600), ('Junior', 600), ('Yokasta', 600) $$, 'Marisol debe 1,800 en la fecha 2 entre tres personas: 600 a cada una');
select is((select sum(monto)::int from public.mis_pagos_de_fecha(current_setting('t.a2')::uuid)), 1800, 'y suman 1,800');
select is((select count(*)::int from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid)), 0, 'En su fecha no paga nada');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.a2')::uuid) order by para_nombre $$,
  $$ values ('Ana', 300), ('Junior', 300), ('Yokasta', 300) $$, 'Darío debe 900 en la fecha 2: 300 a cada una de las tres');

-- estados: enviado, confirmado, no llegó
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.enviar_pago(current_setting('t.a1')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Darío'), 300);
select public.enviar_pago(current_setting('t.a1')::uuid, current_setting('t.org')::uuid, 600);
select results_eq($$ select para_nombre, estado from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid) order by para_nombre $$,
  $$ values ('Darío', 'enviado'), ('Marisol Cruz', 'enviado') $$, 'Tras enviar, los dos pagos salen enviados');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.a1')::uuid and monto = 300), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.a1')::uuid and monto = 600), 'no_llego');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select para_nombre, estado from public.mis_pagos_de_fecha(current_setting('t.a1')::uuid) order by para_nombre $$,
  $$ values ('Darío', 'confirmado'), ('Marisol Cruz', 'no_llego') $$, 'Confirmado y «no llegó» se leen tal cual');

-- 4. lo_que_te_llega
select results_eq($$ select bruto, cuota_propia, ganancia, neto, n::int, via, recibido, por_confirmar from public.lo_que_te_llega(current_setting('t.a2')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Junior')) $$,
  $$ values (1800, 900, 0, 900, 2, 'directo', 0, 0) $$, 'Junior en la fecha 2: bruto 1,800, su cuota 900, neto 900, nada recibido');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.enviar_pago(current_setting('t.a2')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Junior'), 300);
select results_eq($$ select recibido, por_confirmar from public.lo_que_te_llega(current_setting('t.a2')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Junior')) $$,
  $$ values (0, 300) $$, 'Con 300 enviados: por confirmar 300');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.a2')::uuid), 'confirmado');
select results_eq($$ select recibido, por_confirmar from public.lo_que_te_llega(current_setting('t.a2')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Junior')) $$,
  $$ values (300, 0) $$, 'Confirmados: recibido 300');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select bruto, cuota_propia, neto from public.lo_que_te_llega(current_setting('t.a1')::uuid, current_setting('t.org')::uuid) $$,
  $$ values (3600, 1800, 1800) $$, 'Marisol (2 números) en la fecha 1: bruto 3,600, cuota 1,800, neto 1,800');

-- cuenta_para_pagar: la cuenta completa solo para quien de verdad tiene que pagarle a esa persona en esa fecha
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select * from public.cuenta_para_pagar(current_setting('t.a2')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Junior')) $$,
  'Marisol, que debe en la fecha 2, recibe la cuenta de Junior');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.a2')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Junior')) $$,
  'P0001', 'No te toca pagarle a esa persona en esa fecha', 'Ana cobra esa fecha y no debe nada: no recibe la cuenta');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.a2')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Junior')) $$,
  'P0001', 'No eres miembro de este san', 'Quien no es del san, tampoco');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.a1')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Ana')) $$,
  'P0001', 'A esa persona no le toca cobrar en esa fecha', 'Ni la de alguien a quien no le toca cobrar esa fecha');
select throws_ok($$ select * from public.cuenta_para_pagar(current_setting('t.a1')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Darío')) $$,
  'P0001', 'Ese pago ya está confirmado', 'Con ese pago ya confirmado, ya no');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
-- con medios: un número vale 4 × 1000 / 2 = 2,000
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
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.b1')::uuid) order by para_nombre $$,
  $$ values ('Darío', 250), ('Junior', 250), ('Marisol Cruz', 500) $$, 'Con medios: Ana debe 1,000 y paga 500 (1 número), 250 y 250 (medio número cada uno)');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select results_eq($$ select para_nombre, monto from public.mis_pagos_de_fecha(current_setting('t.b2')::uuid) order by para_nombre $$,
  $$ values ('Ana', 250), ('Yokasta', 250) $$, 'Darío (medio número) debe 500 en la fecha 2: 250 y 250');
select is((select count(*)::int from public.mis_pagos_de_fecha(current_setting('t.b1')::uuid)), 0, 'En la fecha 1 cobra 1,000 y su cuota es 500: no paga');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.mis_pagos_de_fecha(current_setting('t.b1')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Una persona ajena al san no lee nada');
select throws_ok($$ select public.ver_salidas(current_setting('t.b')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Ni sus salidas');
select throws_ok($$ select public.lo_que_te_llega(current_setting('t.b1')::uuid, current_setting('t.org')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Ni lo que te llega');
select pg_temp.como(null);
select throws_ok($$ select public.mis_pagos_de_fecha(current_setting('t.b1')::uuid) $$, '42501', null, 'Sin sesión no hay mis_pagos_de_fecha');
select throws_ok($$ select public.ver_salidas(current_setting('t.b')::uuid) $$, '42501', null, 'ni ver_salidas');

-- una cuenta que no da pesos enteros: tres personas cobran la misma fecha y la cuota es 1,000 (333.33 cada una)
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.c', public.crear_san('{"nombre":"Lecturas C","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":6,"numeros_por_fecha":3,"tope_por_persona":2,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":2}'::jsonb)::text, true);
select public.armar_san(current_setting('t.c')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
  '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Junior","telefono":"809-555-0003","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Ana","telefono":"809-555-0004","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Yokasta","telefono":"809-555-0001","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]}]'::jsonb);
select throws_ok($$ select * from public.mis_pagos_de_fecha((select id from public.fechas where san_id = current_setting('t.c')::uuid and n = 2)) $$,
  'P0001', 'La cuenta no da pesos enteros.', 'No se redondea: error');

-- cubierta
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
select public.cubrir_cuota(current_setting('t.d1')::uuid, (select id from public.miembros where san_id = current_setting('t.d')::uuid and nombre = 'Junior'));
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select para_nombre, monto, cubierta_por from public.mis_pagos_de_fecha(current_setting('t.d1')::uuid) order by para_nombre $$,
  $$ values ('Darío', 500, 'Marisol Cruz'), ('Marisol Cruz', 500, 'Marisol Cruz') $$, 'Si Marisol cubrió la cuota de Junior, sale quién la cubrió');

-- 2. ver_salidas, en el recorrido real (san A)
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select public.enviar_pago(current_setting('t.a1')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Darío'), 300);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.a1')::uuid and monto = 300 and estado = 'enviado' and para_miembro_id = (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Darío')), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select set_config('t.s1', public.pedir_salida(current_setting('t.a')::uuid)::text, true);
select results_eq($$ select estado, sale_nombre, toma_nombre, toma_es_organiza, monto, devuelto, falta, pedida_por_organiza from public.ver_salidas(current_setting('t.a')::uuid) $$,
  $$ values ('buscando', 'Yokasta', null::text, false, 300, 0, 300, false) $$, 'Quien sale ve su salida con los montos');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is((select count(*)::int from public.ver_salidas(current_setting('t.a')::uuid)), 0, 'Otra persona del san no ve una salida que no está aplicada');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select estado, monto, devuelto, falta from public.ver_salidas(current_setting('t.a')::uuid) $$, $$ values ('buscando', 300, 0, 300) $$, 'Quien organiza la ve con montos');
select public.tomar_numero(current_setting('t.s1')::uuid, null, null);
select results_eq($$ select estado, toma_nombre, toma_es_organiza from public.ver_salidas(current_setting('t.a')::uuid) $$, $$ values ('por_devolver', 'Marisol Cruz', true) $$, '«Lo tomo yo»: toma quien organiza');
select public.pagar_devolucion(current_setting('t.s1')::uuid, 300, null);
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select public.revisar_pago((select id from public.pagos where salida_id = current_setting('t.s1')::uuid), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select results_eq($$ select estado, sale_nombre, monto, devuelto, falta from public.ver_salidas(current_setting('t.a')::uuid) $$,
  $$ values ('aplicada', 'Yokasta', null::int, null::int, null::int) $$, 'Aplicada: los demás la ven, sin montos');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select estado, monto, devuelto, falta from public.ver_salidas(current_setting('t.a')::uuid) $$, $$ values ('aplicada', 300, 300, 0) $$, 'Quien organiza ve 300, 300 y 0');
select ok((select bool_and(to_jsonb(v)::text !~ '809555') from public.ver_salidas(current_setting('t.a')::uuid) v), 'Sin teléfonos');

select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.enviar_pago(current_setting('t.a1')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Darío'), 300);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.a1')::uuid and monto = 300 and estado = 'enviado' and de_miembro_id = (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Ana')), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
-- 3. la persona propuesta y la invitación normal (Ana sale, Eddy (05) es quien podría tomar)
select set_config('t.s2', public.pedir_salida(current_setting('t.a')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Ana'))::text, true);
select public.tomar_numero(current_setting('t.s2')::uuid, 'Nueva Persona', '+18095550099');
select results_eq($$ select estado, toma_nombre, pedida_por_organiza from public.ver_salidas(current_setting('t.a')::uuid) where salida_id = current_setting('t.s2')::uuid $$,
  $$ values ('esperando_persona', 'Nueva Persona', true) $$, 'El nombre de quien toma sale aunque aún no tenga cuenta');
reset role;
select set_config('t.cod', (select codigo from public.miembros_invitacion where miembro_id = (select toma_miembro_id from public.salidas where id = current_setting('t.s2')::uuid)), true);
select pg_temp.como(null);
select results_eq($$ select personal, por_salida, sale_nombre from public.ver_invitacion(current_setting('t.cod')) $$, $$ values (true, true, 'Ana') $$,
  'ver_invitacion dice que es por una salida y de quién');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.rechazar_invitacion(current_setting('t.cod')) $$, 'Eddy rechaza por la invitación normal');
reset role;
select is((select estado from public.salidas where id = current_setting('t.s2')::uuid), 'buscando', 'Equivale a responder_salida(…, false): la salida vuelve a buscar');
select is((select count(*)::int from public.miembros where id = (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Nueva Persona')), 0, 'y la fila propuesta se descarta');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.tomar_numero(current_setting('t.s2')::uuid, 'Eddy', '809-555-0005');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Eddy'), true) $$, 'Eddy acepta con responder_invitacion');
reset role;
select is((select estado from public.salidas where id = current_setting('t.s2')::uuid), 'por_devolver', 'Equivale a responder_salida(…, true)');
select is((select estado::text from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Eddy'), 'invitado', 'y la fila sigue invitada hasta que se aplique');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Eddy'), true) $$, 'P0001', 'Ya respondiste esa invitación', 'No se responde dos veces');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.cancelar_salida(current_setting('t.s2')::uuid);
select set_config('t.s3', public.pedir_salida(current_setting('t.a')::uuid, (select id from public.miembros where san_id = current_setting('t.a')::uuid and nombre = 'Ana'))::text, true);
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

-- revisar_pago con lo que vio quien cobra: si quien paga reenvía, el pago cambió
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.enviar_pago(current_setting('t.a1')::uuid, current_setting('t.org')::uuid, 600);
select set_config('t.pg', (select id::text from public.pagos where fecha_id = current_setting('t.a1')::uuid and monto = 600), true);
select set_config('t.t1', (select enviado::text from public.pagos where id = current_setting('t.pg')::uuid), true);
select public.enviar_pago(current_setting('t.a1')::uuid, current_setting('t.org')::uuid, 600);
select isnt((select enviado::text from public.pagos where id = current_setting('t.pg')::uuid), current_setting('t.t1'), 'Al reenviar se actualiza la hora de envío');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.revisar_pago(current_setting('t.pg')::uuid, 'confirmado', current_setting('t.t1')::timestamptz) $$, 'P0001', 'Ese pago cambió: míralo otra vez.', 'Con lo que vio antes del reenvío, se niega');
select is((select estado::text from public.pagos where id = current_setting('t.pg')::uuid), 'enviado', 'y el pago sigue enviado');
select lives_ok($$ select public.revisar_pago(current_setting('t.pg')::uuid, 'confirmado', (select enviado from public.pagos where id = current_setting('t.pg')::uuid)) $$, 'Con lo que ve ahora, confirma');
select is((select estado::text from public.pagos where id = current_setting('t.pg')::uuid), 'confirmado', 'Queda confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.enviar_pago((select id from public.fechas where san_id = current_setting('t.d')::uuid and n = 1), (select id from public.miembros where san_id = current_setting('t.d')::uuid and nombre = 'Darío'), 500);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where fecha_id = (select id from public.fechas where san_id = current_setting('t.d')::uuid and n = 1) and monto = 500 and estado = 'enviado' and de_miembro_id = (select id from public.miembros where san_id = current_setting('t.d')::uuid and nombre = 'Ana')), 'confirmado') $$, 'Sin lo que vio, funciona como siempre');
select is((select count(*)::int from pg_proc where proname = 'revisar_pago' and pronamespace = 'public'::regnamespace), 1, 'Solo queda una revisar_pago');

select * from finish();
rollback;
