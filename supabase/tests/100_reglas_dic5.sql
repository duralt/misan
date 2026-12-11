begin;
create extension if not exists pgtap with schema extensions;
select plan(121);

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

-- =====================================================================
-- D1 · medio o enteros, en las tablas
-- =====================================================================
select lives_ok($$ insert into public.miembros (san_id, nombre, numeros) values ('b0000000-0000-4000-8000-000000000001', 'Tabla uno', 0.5) $$, 'miembros acepta ½');
select lives_ok($$ insert into public.miembros (san_id, nombre, numeros) values ('b0000000-0000-4000-8000-000000000001', 'Tabla dos', 1) $$, 'miembros acepta 1');
select lives_ok($$ insert into public.miembros (san_id, nombre, numeros) values ('b0000000-0000-4000-8000-000000000001', 'Tabla tres', 2) $$, 'miembros acepta 2');
select throws_ok($$ insert into public.miembros (san_id, nombre, numeros) values ('b0000000-0000-4000-8000-000000000001', 'Tabla x', 1.5) $$, '23514', null, 'miembros rechaza 1.5');
select throws_ok($$ insert into public.miembros (san_id, nombre, numeros) values ('b0000000-0000-4000-8000-000000000001', 'Tabla x', 0.25) $$, '23514', null, 'miembros rechaza 0.25');
select throws_ok($$ insert into public.cobros (fecha_id, miembro_id, numeros, via) values ('d1000000-0000-4000-8000-000000000001', (select id from public.miembros where nombre = 'Tabla uno'), 1.5, 'directo') $$, '23514', null, 'cobros rechaza 1.5');
select throws_ok($$ insert into public.cobros (fecha_id, miembro_id, numeros, via) values ('d1000000-0000-4000-8000-000000000001', (select id from public.miembros where nombre = 'Tabla uno'), 0.25, 'directo') $$, '23514', null, 'cobros rechaza 0.25');
select lives_ok($$ insert into public.cobros (fecha_id, miembro_id, numeros, via) values ('d1000000-0000-4000-8000-000000000001', (select id from public.miembros where nombre = 'Tabla uno'), 0.5, 'directo') $$, 'cobros acepta ½');
-- DB43: una persona puede tener cobros en fechas distintas; en la misma fecha no
select lives_ok($$ insert into public.cobros (fecha_id, miembro_id, numeros, via) values ('d1000000-0000-4000-8000-000000000002', (select id from public.miembros where nombre = 'Tabla uno'), 0.5, 'directo') $$, 'Una persona puede tener cobros en fechas distintas');
select throws_ok($$ insert into public.cobros (fecha_id, miembro_id, numeros, via) values ('d1000000-0000-4000-8000-000000000002', (select id from public.miembros where nombre = 'Tabla uno'), 0.5, 'directo') $$, '23505', null, 'pero no dos veces en la misma fecha');
delete from public.cobros where fecha_id = 'd1000000-0000-4000-8000-000000000002' and miembro_id = (select id from public.miembros where nombre = 'Tabla uno');
select throws_ok($$ insert into public.plantilla_miembros (plantilla_id, nombre, numeros) values (gen_random_uuid(), 'X', 1.5) $$, '23514', null, 'plantilla_miembros rechaza 1.5');

-- =====================================================================
-- D1 · medio o enteros, en las funciones
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.crear_san('{"nombre":"M","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":6,"numeros_por_fecha":3,"medios":true,"orden":"a_mano","primer_pago":"2027-02-01","mis_numeros":1.5}'::jsonb) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'crear_san rechaza 1.5');
select set_config('t.m', public.crear_san('{"nombre":"M","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":6,"numeros_por_fecha":3,"tope_por_persona":3,"medios":true,"orden":"a_mano","primer_pago":"2027-02-01","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select public.invitar(current_setting('t.m')::uuid, 'Pepa Prueba', '809-555-0401', 1.5) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'invitar rechaza 1.5');
select throws_ok($$ select public.invitar(current_setting('t.m')::uuid, 'Pepa Prueba', '809-555-0401', 0.25) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'invitar rechaza 0.25');
select lives_ok($$ select public.invitar(current_setting('t.m')::uuid, 'Pepa Prueba', '809-555-0401', 0.5) $$, 'invitar acepta ½');
select throws_ok($$ select public.asignar_numeros((select id from public.miembros where nombre = 'Pepa Prueba'), 2.5) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'asignar_numeros rechaza 2.5');
select lives_ok($$ select public.asignar_numeros((select id from public.miembros where nombre = 'Pepa Prueba'), 2) $$, 'asignar_numeros acepta 2');
select throws_ok($$ select public.armar_san(current_setting('t.m')::uuid, '[{"n":1,"fecha":"2027-02-01"},{"n":2,"fecha":"2027-02-08"}]'::jsonb,
    '[{"nombre":"A Prueba","telefono":"809-555-0402","numeros":1.5,"cobros":[{"n":1,"numeros":1.5}]}]'::jsonb) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'armar_san rechaza 1.5');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.guardar_reparto('b0000000-0000-4000-8000-000000000002',
  '[{"n":1,"fecha":"2027-01-15","cobros":[{"miembro":"c2000000-0000-4000-8000-000000000001","numeros":5,"via":"directo"}]},
    {"n":2,"fecha":"2027-01-30","cobros":[{"miembro":"c2000000-0000-4000-8000-000000000002","numeros":2.5,"via":"directo"},{"miembro":"c2000000-0000-4000-8000-000000000003","numeros":2.5,"via":"directo"}]},
    {"n":3,"fecha":"2027-02-15","cobros":[{"miembro":"c2000000-0000-4000-8000-000000000004","numeros":5,"via":"directo"}]},
    {"n":4,"fecha":"2027-02-28","cobros":[{"miembro":"c2000000-0000-4000-8000-000000000005","numeros":5,"via":"directo"}]}]'::jsonb) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'guardar_reparto rechaza 2.5');
-- D2 en guardar_reparto: Yokasta en dos fechas
select throws_ok($$ select public.guardar_reparto('b0000000-0000-4000-8000-000000000002',
  '[{"n":1,"fecha":"2027-01-15","cobros":[{"miembro":"c2000000-0000-4000-8000-000000000001","numeros":5,"via":"directo"}]},
    {"n":2,"fecha":"2027-01-30","cobros":[{"miembro":"c2000000-0000-4000-8000-000000000002","numeros":3,"via":"directo"},{"miembro":"c2000000-0000-4000-8000-000000000003","numeros":2,"via":"directo"}]},
    {"n":3,"fecha":"2027-02-15","cobros":[{"miembro":"c2000000-0000-4000-8000-000000000004","numeros":5,"via":"directo"}]},
    {"n":4,"fecha":"2027-02-28","cobros":[{"miembro":"c2000000-0000-4000-8000-000000000005","numeros":3,"via":"directo"},{"miembro":"c2000000-0000-4000-8000-000000000001","numeros":2,"via":"directo"}]}]'::jsonb) $$,
  'P0001', 'Yokasta Pérez lleva 7 números en el reparto y tiene 5', 'guardar_reparto: lo que cobra en total tiene que ser lo que lleva (ya no «una sola fecha»)');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.responder_renovacion('b0000000-0000-4000-8000-000000000001', 'si_otra', 1.5) $$,
  'P0001', null, 'responder_renovacion no acepta 1.5 (ni lo que no se puede)');

-- D2 en armar_san: una persona en dos fechas
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.d2', public.crear_san('{"nombre":"D2","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"orden":"a_mano","primer_pago":"2027-02-01","mis_numeros":2}'::jsonb)::text, true);
select throws_ok($$ select public.armar_san(current_setting('t.d2')::uuid, '[{"n":1,"fecha":"2027-02-01"},{"n":2,"fecha":"2027-02-08"}]'::jsonb,
    '[{"nombre":"A Prueba","telefono":"809-555-0402","numeros":4,"cobros":[{"n":1,"numeros":4}]}]'::jsonb) $$,
  'P0001', 'Una persona no puede llevar más números de los que se cobran en una fecha.', 'armar_san: nadie lleva más de lo que se cobra en una fecha');
select lives_ok($$ select public.armar_san(current_setting('t.d2')::uuid, '[{"n":1,"fecha":"2027-02-01"},{"n":2,"fecha":"2027-02-08"}]'::jsonb,
    '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":1},{"n":2,"numeros":1}]},
      {"nombre":"B Prueba","telefono":"809-555-0403","numeros":2,"cobros":[{"n":1,"numeros":1},{"n":2,"numeros":1}]}]'::jsonb) $$,
  'armar_san acepta a una persona con dos cobros en dos fechas (DB43)');
select lives_ok($$ select public.armar_san(current_setting('t.d2')::uuid, '[{"n":1,"fecha":"2027-02-01"},{"n":2,"fecha":"2027-02-08"}]'::jsonb,
    '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2}]},
      {"nombre":"B Prueba","telefono":"809-555-0403","numeros":2,"cobros":[{"n":2,"numeros":2}]}]'::jsonb) $$,
  'Con una sola fecha cada quien, armar_san funciona');

-- =====================================================================
-- D3 · ganancia
-- =====================================================================
select throws_ok($$ select public.crear_san('{"nombre":"G","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1001,"cupo":3,"ganancia_pct":11,"primer_pago":"2027-02-01"}'::jsonb) $$,
  'P0001', 'La comisión va de 0 % a 10 %', 'La ganancia pasa de 10 %');
select throws_ok($$ select public.crear_san('{"nombre":"G","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1001,"cupo":3,"ganancia_pct":-1,"primer_pago":"2027-02-01"}'::jsonb) $$,
  'P0001', 'La comisión va de 0 % a 10 %', 'La ganancia no es negativa');
select is((select ganancia_pct::int from public.sanes where id = current_setting('t.d2')::uuid), 0, 'Por defecto la ganancia está apagada');
select set_config('t.g', public.crear_san('{"nombre":"Con ganancia","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1001,"cupo":3,"ganancia_pct":3,"primer_pago":"2027-02-01","mis_numeros":1}'::jsonb)::text, true);
select is((select ganancia_pct::int from public.sanes where id = current_setting('t.g')::uuid), 3, 'crear_san guarda el porcentaje');
select set_config('t.gclave', (select clave from public.sanes where id = current_setting('t.g')::uuid), true);
select lives_ok($$ select public.cambiar_ganancia(current_setting('t.g')::uuid, 10) $$, 'Quien organiza cambia a 10 %');
select lives_ok($$ select public.cambiar_ganancia(current_setting('t.g')::uuid, 0) $$, 'Y a 0 %');
select throws_ok($$ select public.cambiar_ganancia(current_setting('t.g')::uuid, 11) $$, 'P0001', 'La comisión va de 0 % a 10 %', 'No pasa de 10 %');
select lives_ok($$ select public.cambiar_ganancia(current_setting('t.g')::uuid, 3) $$, 'Vuelve a 3 %');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.cambiar_ganancia(current_setting('t.g')::uuid, 5) $$, 'P0001', 'Solo quien organiza cambia la comisión', 'Otra persona no cambia la ganancia');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.armar_san(current_setting('t.g')::uuid,
    '[{"n":1,"fecha":"2027-02-01"},{"n":2,"fecha":"2027-02-08"},{"n":3,"fecha":"2027-02-15"}]'::jsonb,
    '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
      {"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
      {"nombre":"Junior Prueba","telefono":"809-555-0003","numeros":1,"cobros":[{"n":3,"numeros":1,"pedido":true}]}]'::jsonb) $$,
  'Se arma el san con ganancia');
select pg_temp.como(null);
select results_eq($$ select ganancia_pct::int, ganancia_por_numero from public.ver_invitacion(current_setting('t.gclave')) $$,
  $$ values (3, 90) $$, 'La invitación muestra el porcentaje y el monto por número (3 % de 3,003 = 90)');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.g')::uuid and persona_id = auth.uid()), true) $$, 'Darío acepta');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.g')::uuid and persona_id = auth.uid()), true) $$, 'Junior acepta');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.cambiar_ganancia(current_setting('t.g')::uuid, 5) $$, 'P0001', 'Ya hay gente dentro: no se puede cambiar.', 'Con gente dentro no se cambia');
select lives_ok($$ select public.sortear_reparto(current_setting('t.g')::uuid) $$, 'Se sortea (todos con turno fijo) y queda guardado');
select lives_ok($$ select public.activar_san(current_setting('t.g')::uuid) $$, 'Se activa el san');

select results_eq($$ select bruto, cuota_propia, ganancia, neto from public.estado_cuotas
                      where san_id = current_setting('t.g')::uuid and n = 2 and nombre = 'Darío Prueba' $$,
  $$ values (3003, 1001, 90, 1912) $$, 'estado_cuotas: bruto, cuota propia, ganancia (redondeada hacia abajo) y neto');
select results_eq($$ select ganancia, neto from public.estado_cuotas
                      where san_id = current_setting('t.g')::uuid and n = 1 and nombre = 'Marisol Cruz' $$,
  $$ values (0, 2002) $$, 'Quien organiza no paga ganancia sobre su propio cobro');
select results_eq($$ select bruto, ganancia, neto, debe from public.estado_cuotas
                      where san_id = current_setting('t.g')::uuid and n = 1 and nombre = 'Darío Prueba' $$,
  $$ values (0, 0, 0, 1001) $$, 'Quien no cobra en esa fecha no tiene ganancia y debe su cuota');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.enviar_ganancia((select id from public.fechas where san_id = current_setting('t.g')::uuid and n = 1)) $$,
  'P0001', 'Tú no cobras en esa fecha', 'Solo quien cobra pasa la ganancia');
select lives_ok($$ select set_config('t.pg', public.enviar_ganancia((select id from public.fechas where san_id = current_setting('t.g')::uuid and n = 2))::text, true) $$,
  'Darío le pasa su ganancia a quien organiza');
select results_eq($$ select tipo::text, monto, estado::text from public.pagos where id = current_setting('t.pg')::uuid $$,
  $$ values ('ganancia', 90, 'enviado') $$, 'Es un pago de tipo ganancia por 90');
select is((select debe from public.estado_cuotas where san_id = current_setting('t.g')::uuid and n = 1 and nombre = 'Darío Prueba'), 1001,
  'El pago de ganancia no cuenta como cuota');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.revisar_pago(current_setting('t.pg')::uuid, 'confirmado') $$, 'Quien organiza confirma la ganancia');
select is((select estado::text from public.pagos where id = current_setting('t.pg')::uuid), 'confirmado', 'Queda confirmada');
select throws_ok($$ select public.enviar_ganancia((select id from public.fechas where san_id = current_setting('t.g')::uuid and n = 1)) $$,
  'P0001', 'A quien organiza no se le descuenta comisión', 'Quien organiza no paga ganancia');
reset role;
update public.cobros set via = 'organizadora' where fecha_id = (select id from public.fechas where san_id = current_setting('t.g')::uuid and n = 3);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.enviar_ganancia((select id from public.fechas where san_id = current_setting('t.g')::uuid and n = 3)) $$,
  'P0001', 'Cobras a través de quien organiza: no tienes comisión que enviar', 'Si cobra a través de quien organiza, no hay pago de ganancia');
select is((select count(*)::int from public.pagos p join public.miembros m on m.id = p.de_miembro_id where p.tipo = 'ganancia' and m.persona_id = auth.uid()), 0, 'Y Junior no tiene pagos de ganancia');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.enviar_ganancia('d1000000-0000-4000-8000-000000000002') $$,
  'P0001', 'A quien organiza no se le descuenta comisión', 'Quien organiza tampoco la paga en su propia fecha');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.enviar_ganancia('d1000000-0000-4000-8000-000000000001') $$,
  'P0001', 'En este san no hay comisión que enviar', 'Con 0 % no hay ganancia');

-- =====================================================================
-- D4 · dividir mi número (san con medios: Marisol 1 · Eddy 1 · Darío 4 · Junior 3 · Ana 2 · Sin cuenta 1)
-- =====================================================================
reset role;
insert into auth.users (id, instance_id, aud, role, email, phone, phone_confirmed_at, raw_user_meta_data)
select ('a0000000-0000-4000-8000-00000000' || n)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'nuevo' || n || '@misan.test', '1809555' || n, now(), jsonb_build_object('nombre', 'Nuevo' || n, 'apellido', 'Prueba')
from (values ('0071'), ('0072'), ('0073'), ('0074')) v(n);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Dividir","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":12,"numeros_por_fecha":6,"tope_por_persona":5,"medios":true,"orden":"a_mano","primer_pago":"2027-03-01","mis_numeros":1}'::jsonb)::text, true);
select lives_ok($$ select public.armar_san(current_setting('t.s')::uuid, '[{"n":1,"fecha":"2027-03-01"},{"n":2,"fecha":"2027-03-08"}]'::jsonb,
    '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1}]},
      {"nombre":"Eddy Prueba","telefono":"809-555-0005","numeros":1,"cobros":[{"n":1,"numeros":1}]},
      {"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":4,"cobros":[{"n":1,"numeros":4}]},
      {"nombre":"Junior Prueba","telefono":"809-555-0003","numeros":3,"cobros":[{"n":2,"numeros":3}]},
      {"nombre":"Ana Prueba","telefono":"809-555-0004","numeros":2,"cobros":[{"n":2,"numeros":2}]},
      {"nombre":"Sin Cuenta","telefono":"809-555-0999","numeros":1,"cobros":[{"n":2,"numeros":1}]}]'::jsonb) $$,
  'Se arma el san para dividir');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = auth.uid()), true) $$, 'Eddy entra');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = auth.uid()), true) $$, 'Darío entra');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = auth.uid()), true) $$, 'Junior entra');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select lives_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = auth.uid()), true) $$, 'Ana entra');

-- quién puede pedir
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Nuevo', '809-555-0071', 0.5) $$,
  'P0001', 'Solo quien participa en el san puede dividir su número; quien organiza reparte al armar', 'Quien organiza no divide por aquí');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Nuevo', '809-555-0071', 0.5) $$,
  'P0001', 'Solo quien participa en el san puede dividir su número; quien organiza reparte al armar', 'Quien no está en el san no divide');
-- reglas de las partes
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Nuevo', '809-555-0073', 1.5) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'No se pasa 1½');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Nuevo', '809-555-0073', 2.5) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'No se pasa 2½');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Nuevo', '809-555-0073', 3) $$,
  'P0001', 'Tienes que quedarte con una parte', 'No se pasa todo el número');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Ana', '809-555-0004', 1) $$,
  'P0001', 'Esa persona ya está en este san.', 'La persona invitada no puede estar ya en el san');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Sin Cuenta', '809-555-0999', 1) $$,
  'P0001', 'Esa persona ya está en este san.', 'Tampoco si está por teléfono sin cuenta');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Nuevo', '809-555-0072', 0.5) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'Con 2 números, pasar ½ dejaría 1½');

-- caso 1 número (Eddy: ½ y ½)
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Nuevo uno', '809-555-0071', 1) $$,
  'P0001', 'Tienes que quedarte con una parte', 'Con 1 número no se pasa el 1');
select lives_ok($$ select set_config('t.d1', public.pedir_division(current_setting('t.s')::uuid, 'Nuevo uno', '809-555-0071', 0.5)::text, true) $$, 'Eddy pide dividir su 1 en ½ y ½');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Otro', '809-555-0072', 0.5) $$,
  'P0001', 'Ya tienes una división abierta', 'Una sola división abierta por miembro');
select throws_ok($$ select public.responder_division_persona(current_setting('t.d1')::uuid, true) $$,
  'P0001', 'No puedes responder tu propia división', 'Quien pide no acepta la suya');
select throws_ok($$ select public.responder_division(current_setting('t.d1')::uuid, true) $$,
  'P0001', 'Solo quien organiza responde divisiones', 'Quien pide no es quien organiza');
select is((select count(*)::int from public.divisiones), 1, 'Eddy ve su división');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select is((select count(*)::int from public.divisiones), 0, 'Un tercero no ve ninguna división (RLS)');
select pg_temp.como('a0000000-0000-4000-8000-000000000071');
select is((select count(*)::int from public.divisiones), 1, 'La persona invitada la ve');
select throws_ok($$ select public.responder_division(current_setting('t.d1')::uuid, true) $$,
  'P0001', 'Solo quien organiza responde divisiones', 'La persona invitada no responde por quien organiza');
select is((select count(*)::int from public.notificaciones where tipo = 'division_pedida'), 1, 'La persona invitada recibe el aviso');
select pg_temp.como('a0000000-0000-4000-8000-000000000072');
select throws_ok($$ select public.responder_division_persona(current_setting('t.d1')::uuid, true) $$,
  'P0001', 'Esa división no es para ti', 'Otra persona no responde la invitación');
select pg_temp.como('a0000000-0000-4000-8000-000000000071');
select lives_ok($$ select public.responder_division_persona(current_setting('t.d1')::uuid, true) $$, 'La persona invitada acepta');
select is((select estado from public.divisiones where id = current_setting('t.d1')::uuid), 'aceptada_por_persona', 'Queda esperando a quien organiza');
select is((select count(*)::int from public.miembros where nombre = 'Nuevo uno'), 0, 'Todavía no entra');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from public.notificaciones where tipo = 'division_por_aprobar'), 1, 'Quien organiza recibe el aviso de aprobar');
select lives_ok($$ select public.responder_division(current_setting('t.d1')::uuid, true) $$, 'Quien organiza acepta');
select is((select estado from public.divisiones where id = current_setting('t.d1')::uuid), 'aceptada', 'La división queda aceptada');
select results_eq($$ select m.nombre, m.numeros::text, c.numeros::text, f.n from public.miembros m
                      join public.cobros c on c.miembro_id = m.id join public.fechas f on f.id = c.fecha_id
                      where m.san_id = current_setting('t.s')::uuid and m.nombre in ('Eddy Prueba', 'Nuevo uno') order by m.nombre $$,
  $$ values ('Eddy Prueba', '0.5', '0.5', 1::smallint), ('Nuevo uno', '0.5', '0.5', 1::smallint) $$,
  'Eddy y la persona nueva quedan con ½ cada uno, en la misma fecha');
select is((select persona_id from public.miembros where nombre = 'Nuevo uno'), 'a0000000-0000-4000-8000-000000000071'::uuid, 'La persona nueva queda como miembro con su cuenta');
select is((select estado::text from public.miembros where nombre = 'Nuevo uno'), 'activo', 'Y activa');

-- caso 2 números (Ana: 1 y 1), con el rechazo de la persona y de quien organiza antes
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select set_config('t.dv2', public.pedir_division(current_setting('t.s')::uuid, 'Nuevo dos', '809-555-0072', 1)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000072');
select lives_ok($$ select public.responder_division_persona(current_setting('t.dv2')::uuid, false) $$, 'La persona invitada rechaza');
select is((select estado from public.divisiones where id = current_setting('t.dv2')::uuid), 'rechazada', 'Queda rechazada');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select set_config('t.dv2', public.pedir_division(current_setting('t.s')::uuid, 'Nuevo dos', '809-555-0072', 1)::text, true);
select lives_ok($$ select public.cancelar_division(current_setting('t.dv2')::uuid) $$, 'Quien pidió la cancela');
select is((select estado from public.divisiones where id = current_setting('t.dv2')::uuid), 'cancelada', 'Queda cancelada');
select set_config('t.dv2', public.pedir_division(current_setting('t.s')::uuid, 'Nuevo dos', '809-555-0072', 1)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.responder_division(current_setting('t.dv2')::uuid, false) $$, 'Quien organiza no la acepta');
select is((select estado from public.divisiones where id = current_setting('t.dv2')::uuid), 'no_aceptada', 'Queda no aceptada');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select set_config('t.dv2', public.pedir_division(current_setting('t.s')::uuid, 'Nuevo dos', '809-555-0072', 1)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.responder_division(current_setting('t.dv2')::uuid, true) $$, 'Quien organiza acepta primero');
select is((select count(*)::int from public.miembros where nombre = 'Nuevo dos'), 0, 'Sin la persona todavía no entra');
select pg_temp.como('a0000000-0000-4000-8000-000000000072');
select lives_ok($$ select public.responder_division_persona(current_setting('t.dv2')::uuid, true) $$, 'La persona acepta después');
select results_eq($$ select m.nombre, m.numeros::text from public.miembros m
                      where m.san_id = current_setting('t.s')::uuid and m.nombre in ('Ana Prueba', 'Nuevo dos') order by 1 $$,
  $$ values ('Ana Prueba', '1.0'), ('Nuevo dos', '1.0') $$, 'De 2 números: 1 y 1');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select throws_ok($$ select public.cancelar_division(current_setting('t.dv2')::uuid) $$, 'P0001', 'Esa división ya no se puede cancelar', 'Una aceptada del todo no se cancela');

-- caso 3 números (Junior: 1 y 2) y caso 4 (Darío: 2 y 2)
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select set_config('t.d3', public.pedir_division(current_setting('t.s')::uuid, 'Nuevo tres', '809-555-0073', 2)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000073');
select public.responder_division_persona(current_setting('t.d3')::uuid, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.responder_division(current_setting('t.d3')::uuid, true);
select results_eq($$ select m.nombre, m.numeros::text from public.miembros m
                      where m.san_id = current_setting('t.s')::uuid and m.nombre in ('Junior Prueba', 'Nuevo tres') order by 1 $$,
  $$ values ('Junior Prueba', '1.0'), ('Nuevo tres', '2.0') $$, 'De 3 números: 1 y 2');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.d4', public.pedir_division(current_setting('t.s')::uuid, 'Nuevo cuatro', '809-555-0074', 2)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000074');
select public.responder_division_persona(current_setting('t.d4')::uuid, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.responder_division(current_setting('t.d4')::uuid, true);
select results_eq($$ select m.nombre, m.numeros::text from public.miembros m
                      where m.san_id = current_setting('t.s')::uuid and m.nombre in ('Darío Prueba', 'Nuevo cuatro') order by 1 $$,
  $$ values ('Darío Prueba', '2.0'), ('Nuevo cuatro', '2.0') $$, 'De 4 números: 2 y 2');
select is((select sum(numeros) from public.miembros where san_id = current_setting('t.s')::uuid and estado in ('invitado', 'activo')), 12.0,
  'Los números del san siguen sumando 12');
select is((select count(*)::int from public.fechas f where f.san_id = current_setting('t.s')::uuid
            and (select sum(c.numeros) from public.cobros c where c.fecha_id = f.id) = 6), 2, 'Y cada fecha sigue sumando 6');
select is((select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id
            where f.san_id = current_setting('t.s')::uuid), 10, 'Cada miembro tiene su cobro (10 miembros)');

-- con el san ya andando: queda pendiente y no toca cuentas (Contabilidad: Yokasta 5)
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.activar_san('b0000000-0000-4000-8000-000000000002') $$, 'Se activa Contabilidad');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select set_config('t.d5', public.pedir_division('b0000000-0000-4000-8000-000000000002', 'Nuevo cinco', '809-555-0071', 2)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000071');
select public.responder_division_persona(current_setting('t.d5')::uuid, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.responder_division(current_setting('t.d5')::uuid, true) $$, 'Quien organiza acepta con el san andando');
select is((select estado from public.divisiones where id = current_setting('t.d5')::uuid), 'aceptada', 'Sin nada pagado se aplica en el acto');
select results_eq($$ select numeros::text, (select count(*)::int from public.miembros where san_id = 'b0000000-0000-4000-8000-000000000002') from public.miembros
                      where id = 'c2000000-0000-4000-8000-000000000001' $$,
  $$ values ('3.0', 6) $$, 'Sin nada pagado: Yokasta queda con 3 y entra la persona nueva');

-- =====================================================================
-- D5 · el sorteo se puede comprobar
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.so', public.crear_san('{"nombre":"Sorteo","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"primer_pago":"2027-04-05","mis_numeros":1}'::jsonb)::text, true);
select public.invitar(current_setting('t.so')::uuid, 'Darío Prueba', '809-555-0002', 1);
select public.invitar(current_setting('t.so')::uuid, 'Junior Prueba', '809-555-0003', 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.so')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.so')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.sortear_reparto(current_setting('t.so')::uuid) $$, 'Quien organiza sortea');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is(jsonb_array_length(public.ver_sorteo(current_setting('t.so')::uuid) -> 'entrada' -> 'entran'), 3, 'Un miembro lee la lista que entró (3)');
select is(jsonb_array_length(public.ver_sorteo(current_setting('t.so')::uuid) -> 'fuera'), 0, 'Y nadie quedó fuera');
select isnt(public.ver_sorteo(current_setting('t.so')::uuid) ->> 'clave', '', 'Y ve la clave del sorteo');
select is(public.ver_sorteo(current_setting('t.so')::uuid) ->> 'clave', (select semilla from public.sorteos where san_id = current_setting('t.so')::uuid), 'Y es la que quedó guardada');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.ver_sorteo(current_setting('t.so')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Alguien de fuera no lo lee');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.antes', (public.ver_sorteo(current_setting('t.so')::uuid) -> 'entrada')::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.cam', public.pedir_cambio(
  (select c.fecha_id from public.cobros c join public.miembros m on m.id = c.miembro_id where m.persona_id = auth.uid() and m.san_id = current_setting('t.so')::uuid),
  (select m.id from public.miembros m where m.persona_id = 'a0000000-0000-4000-8000-000000000003' and m.san_id = current_setting('t.so')::uuid),
  (select c.fecha_id from public.cobros c join public.miembros m on m.id = c.miembro_id where m.persona_id = 'a0000000-0000-4000-8000-000000000003' and m.san_id = current_setting('t.so')::uuid))::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.responder_cambio(current_setting('t.cam')::uuid, true) $$, 'Quien recibe el pedido acepta');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.resolver_cambio(current_setting('t.cam')::uuid, true) $$, 'Se mueve a mano un turno después del sorteo');
select is(jsonb_array_length(public.ver_sorteo(current_setting('t.so')::uuid) -> 'movimientos'), 2, 'Quedan anotados los dos movimientos (quién, de cuál a cuál, cuándo)');
select is((public.ver_sorteo(current_setting('t.so')::uuid) -> 'entrada')::text, current_setting('t.antes'), 'La lista guardada no cambia al mover gente');
select isnt((public.ver_sorteo(current_setting('t.so')::uuid) -> 'movimientos' -> 0 ->> 'cuando'), null, 'Con su momento');
reset role;
select throws_ok($$ update public.sorteos set clave = 'X' where san_id = current_setting('t.so')::uuid $$, 'P0001', 'Un sorteo guardado no se puede cambiar', 'Un sorteo guardado no se edita');
update public.sanes set estado = 'activo' where id = current_setting('t.so')::uuid;
select throws_ok($$ delete from public.sorteos where san_id = current_setting('t.so')::uuid $$, 'P0001', 'Un sorteo guardado no se puede borrar', 'Ni se borra con el san andando');

-- armar_san ya no toca los sorteos
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.nsor', (select count(*)::text from public.sorteos where san_id = current_setting('t.so')::uuid), true);
select is(current_setting('t.nsor')::int, 1, 'El sorteo del san sigue guardado una vez');

select * from finish();
rollback;
