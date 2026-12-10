begin;
create extension if not exists pgtap with schema extensions;
select plan(98);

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

-- Marisol (06) organiza; Darío (02, con app) cobra en la fecha 2; Abuela y Tío van sin la app (cobran las fechas 3 y 4).
-- Cuota RD$1,000, 4 números: cada quien debe RD$1,000 por fecha salvo quien cobra.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Sin app","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select public.armar_san(current_setting('t.s')::uuid, jsonb_build_array(jsonb_build_object('n', 1, 'fecha', current_date - 21), jsonb_build_object('n', 2, 'fecha', current_date - 14), jsonb_build_object('n', 3, 'fecha', current_date - 7), jsonb_build_object('n', 4, 'fecha', current_date + 7)), '[{"nombre":"Yo","numeros":1,"yo":true,"sin_app":true}]'::jsonb) $$,
  'P0001', 'Quien organiza no puede ser una persona sin la app', 'Quien organiza no puede ser «sin la app»');
select lives_ok($$ select public.armar_san(current_setting('t.s')::uuid,
  jsonb_build_array(jsonb_build_object('n', 1, 'fecha', current_date - 21), jsonb_build_object('n', 2, 'fecha', current_date - 14),
                    jsonb_build_object('n', 3, 'fecha', current_date - 7), jsonb_build_object('n', 4, 'fecha', current_date + 7)),
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Abuela","numeros":1,"sin_app":true,"cobros":[{"n":3,"numeros":1,"pedido":true}]},
    {"nombre":"Tío","telefono":"809-555-0095","numeros":1,"sin_app":true,"cobros":[{"n":4,"numeros":1,"pedido":true}]}]'::jsonb) $$,
  'Se arma con dos personas sin la app (una sin teléfono)');
reset role;
select set_config('t.org', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and rol = 'organizadora'), true);
select set_config('t.dar', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Darío'), true);
select set_config('t.abu', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Abuela'), true);
select set_config('t.tio', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Tío'), true);
select results_eq($$ select nombre, estado::text, sin_app, persona_id is null from public.miembros where id in (current_setting('t.abu')::uuid, current_setting('t.tio')::uuid) order by nombre $$,
  $$ values ('Abuela', 'activo', true, true), ('Tío', 'activo', true, true) $$, 'Las dos quedan activas, sin cuenta y marcadas');
select is((select count(*)::int from public.miembros_invitacion where miembro_id in (current_setting('t.abu')::uuid, current_setting('t.tio')::uuid)), 0, 'Sin código personal');
select results_eq($$ select m.nombre, c.via::text from public.cobros c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.s')::uuid and m.nombre in ('Abuela', 'Tío', 'Darío') order by 1 $$,
  $$ values ('Abuela', 'organizadora'), ('Darío', 'directo'), ('Tío', 'organizadora') $$, 'Su cobro es por quien organiza; el de Darío, directo');
select throws_ok($$ update public.miembros set persona_id = 'a0000000-0000-4000-8000-000000000004' where id = current_setting('t.abu')::uuid $$, '23514', null, 'Una persona sin la app no puede tener cuenta a la vez');

-- Darío acepta y se activa: nadie más tiene que aceptar
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.activar_san(current_setting('t.s')::uuid) $$, 'Se activa con dos personas que nunca aceptaron nada');
select is((select count(*)::int from public.invitaciones_del_san(current_setting('t.s')::uuid)), 0, 'Y no hay invitaciones pendientes');
select set_config('t.f2', (select id::text from public.fechas where san_id = current_setting('t.s')::uuid and n = 2), true);
select set_config('t.f3', (select id::text from public.fechas where san_id = current_setting('t.s')::uuid and n = 3), true);

-- anotar el pago por ella
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.anotar_pago_por(current_setting('t.f2')::uuid, current_setting('t.abu')::uuid) $$, 'P0001', 'Solo quien organiza anota pagos por otra persona', 'Quien no organiza no anota');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.anotar_pago_por(current_setting('t.f2')::uuid, current_setting('t.dar')::uuid) $$, 'P0001', 'Esa persona usa la app: su pago lo envía ella', 'Tampoco por quien usa la app');
select lives_ok($$ select public.anotar_pago_por(current_setting('t.f2')::uuid, current_setting('t.abu')::uuid) $$, 'Anota el pago de Abuela a Darío (cobra con la app)');
select results_eq($$ select monto, estado::text, anotado_por is not null, para_miembro_id = current_setting('t.dar')::uuid from public.pagos where de_miembro_id = current_setting('t.abu')::uuid $$,
  $$ values (1000, 'enviado', true, true) $$, 'Queda enviado, anotado por quien organiza');
select throws_ok($$ select public.anotar_pago_por(current_setting('t.f2')::uuid, current_setting('t.abu')::uuid) $$, 'P0001', 'Ya no le falta nada por pagar en esa fecha', 'No se anota dos veces');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where de_miembro_id = current_setting('t.abu')::uuid), 'confirmado') $$, 'Darío lo confirma como siempre');
select results_eq($$ select confirmado, debe from public.estado_cuotas where fecha_id = current_setting('t.f2')::uuid and miembro_id = current_setting('t.abu')::uuid $$,
  $$ values (1000, 1000) $$, 'estado_cuotas lo refleja');
select is((select anotado_por from public.pagos where de_miembro_id = current_setting('t.abu')::uuid), (select organizadora_id from public.sanes where id = current_setting('t.s')::uuid), 'Los miembros ven quién lo anotó');
-- la fecha 3 la cobra Abuela, que va por quien organiza: el pago de Tío queda confirmado en el acto
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.anotar_pago_por(current_setting('t.f3')::uuid, current_setting('t.tio')::uuid) $$, 'Anota el pago de Tío en la fecha que cobra Abuela');
select results_eq($$ select estado::text, para_miembro_id = current_setting('t.org')::uuid, revisado_por is not null from public.pagos where de_miembro_id = current_setting('t.tio')::uuid $$,
  $$ values ('confirmado', true, true) $$, 'Cobro por quien organiza: confirmado en el acto');
-- revisar un pago cuyo receptor no usa la app
reset role;
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
  values (current_setting('t.f3')::uuid, current_setting('t.dar')::uuid, current_setting('t.abu')::uuid, 'cuota', 1, 'enviado');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.revisar_pago((select id from public.pagos where para_miembro_id = current_setting('t.abu')::uuid), 'confirmado') $$, 'P0001', 'Solo quien recibe el pago lo puede revisar', 'Quien paga no lo confirma');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where para_miembro_id = current_setting('t.abu')::uuid), 'confirmado') $$, 'Si recibe una persona sin la app, lo confirma quien organiza');
select is((select revisado_por from public.pagos where para_miembro_id = current_setting('t.abu')::uuid), (select organizadora_id from public.sanes where id = current_setting('t.s')::uuid), 'Queda quién lo revisó');
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s')::uuid)), 0, 'El cuadre suma cero con personas sin la app');
select is((select count(*)::int from public.cuadre_san(current_setting('t.s')::uuid) where nombre in ('Abuela', 'Tío')), 2, 'Y las dos salen en el cuadre');

-- dividir: negado hacia una persona sin la app
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Tío', '809-555-0095', 0.5) $$, 'P0001', 'Para dividir, esa persona necesita la app.', 'Dividir con una persona sin la app: negado');

-- pasar a la app
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.invitar_a_la_app(current_setting('t.abu')::uuid) $$, 'P0001', 'Solo quien organiza invita a una persona a la app', 'Solo quien organiza la pasa a la app');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.invitar_a_la_app(current_setting('t.dar')::uuid) $$, 'P0001', 'Esa persona ya usa la app', 'Quien ya usa la app no necesita código');
select set_config('t.cod', public.invitar_a_la_app(current_setting('t.abu')::uuid), true);
select is(char_length(current_setting('t.cod')), 16, 'Se crea un código de 16 caracteres, con el san andando');
select pg_temp.como(null);
select results_eq($$ select para_nombre, personal from public.ver_invitacion(current_setting('t.cod')) $$, $$ values ('Abuela', true) $$, 'El código se ve sin sesión');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.aceptar_invitacion(current_setting('t.cod')) $$, 'Junior acepta el código de Abuela');
reset role;
select results_eq($$ select persona_id, sin_app, estado::text from public.miembros where id = current_setting('t.abu')::uuid $$,
  $$ values ('a0000000-0000-4000-8000-000000000003'::uuid, false, 'activo') $$, 'La fila queda de Junior y deja de ser «sin app»');
select is((select count(*)::int from public.pagos where de_miembro_id = current_setting('t.abu')::uuid or para_miembro_id = current_setting('t.abu')::uuid), 2, 'Conserva sus pagos');
select is((select f.n::int from public.cobros c join public.fechas f on f.id = c.fecha_id where c.miembro_id = current_setting('t.abu')::uuid), 3, 'y su turno');
select is((select count(*)::int from public.miembros_invitacion where miembro_id = current_setting('t.abu')::uuid), 0, 'El código se gastó');
-- rechazar el código sigue dejándola sin la app
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.cod2', public.invitar_a_la_app(current_setting('t.tio')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select lives_ok($$ select public.rechazar_invitacion(current_setting('t.cod2')) $$, 'Rechazar el código');
reset role;
select results_eq($$ select sin_app, estado::text from public.miembros where id = current_setting('t.tio')::uuid $$, $$ values (true, 'activo') $$, 'Tío sigue siendo una persona que lleva quien organiza');
select is((select count(*)::int from public.miembros_invitacion where miembro_id = current_setting('t.tio')::uuid), 0, 'y el código se borra');

-- llevar_sin_app, ida y vuelta, con el san formando
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.f', public.crear_san('{"nombre":"Formando","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.ana', public.invitar(current_setting('t.f')::uuid, 'Ana', '809-555-0094', 1)::text, true);
reset role;
select is((select count(*)::int from public.miembros_invitacion where miembro_id = current_setting('t.ana')::uuid), 1, 'Ana invitada tiene código');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.llevar_sin_app(current_setting('t.ana')::uuid, true) $$, 'Quien organiza pasa a Ana a «sin app»');
select results_eq($$ select sin_app, estado::text, persona_id is null from public.miembros where id = current_setting('t.ana')::uuid $$, $$ values (true, 'activo', true) $$, 'Queda activa y sin cuenta');
reset role;
select is((select count(*)::int from public.miembros_invitacion where miembro_id = current_setting('t.ana')::uuid), 0, 'Y sin código');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.llevar_sin_app(current_setting('t.ana')::uuid, false) $$, 'Y la devuelve a invitada');
select results_eq($$ select sin_app, estado::text from public.miembros where id = current_setting('t.ana')::uuid $$, $$ values (false, 'invitado') $$, 'Vuelve a invitada');
reset role;
select is((select count(*)::int from public.miembros_invitacion where miembro_id = current_setting('t.ana')::uuid), 1, 'con código nuevo');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.llevar_sin_app(current_setting('t.ana')::uuid, true) $$, 'P0001', 'Solo quien organiza lleva a una persona sin la app', 'Solo quien organiza');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.llevar_sin_app(current_setting('t.org')::uuid, true) $$, 'P0001', null, 'Quien organiza no puede pasarse a sí misma');
select throws_ok($$ select public.llevar_sin_app(current_setting('t.dar')::uuid, true) $$, 'P0001', 'El san ya empezó', 'Con el san andando ya no se lleva a nadie «sin app» así');

-- invitar con sin_app
select lives_ok($$ select public.invitar(current_setting('t.f')::uuid, 'Vecina', null, 1, true) $$, 'Invitar sin teléfono, sin la app');
select throws_ok($$ select public.invitar(current_setting('t.f')::uuid, 'Otra', null, 1) $$, 'P0001', 'Solo quedan 0 números', 'Con la app el teléfono ya no es obligatorio: ahora falla por el cupo, no por el teléfono (DB41)');

-- borradores ligados al san
select set_config('t.b', public.guardar_borrador(null, 'Borrador', '{"x":1}'::jsonb)::text, true);
select is((select san_id from public.mis_borradores() where id = current_setting('t.b')::uuid), null::uuid, 'Un borrador sin san no trae san_id');
select public.vincular_borrador(current_setting('t.b')::uuid, current_setting('t.f')::uuid);
select is((select san_id from public.mis_borradores() where id = current_setting('t.b')::uuid), current_setting('t.f')::uuid, 'Ligado a su san, lo trae');

-- cómo se entra al san
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.g', public.crear_san('{"nombre":"Entradas","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":5,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.gc', (select clave from public.sanes where id = current_setting('t.g')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.unirse_con_clave(current_setting('t.gc'), 1) $$, 'P0001', 'Este san es por invitación: pídele tu enlace a quien organiza.', 'Apagado, la clave sola no deja entrar');
select throws_ok($$ select public.cambiar_entran_solos(current_setting('t.g')::uuid, true) $$, 'P0001', 'Solo quien organiza cambia cómo se entra al san.', 'Quien no organiza no lo cambia');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.cambiar_entran_solos(current_setting('t.g')::uuid, true) $$, 'Quien organiza lo enciende');
select is((select entran_solos from public.sanes where id = current_setting('t.g')::uuid), true, 'Queda encendido y se lee');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.unirse_con_clave(current_setting('t.gc'), 1) $$, 'Encendido, entra con la clave');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.cambiar_entran_solos(current_setting('t.g')::uuid, false) $$, 'Quien organiza lo apaga');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select throws_ok($$ select public.unirse_con_clave(current_setting('t.gc'), 1) $$, 'P0001', 'Este san es por invitación: pídele tu enlace a quien organiza.', 'Apagado otra vez, ya no entra');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.cambiar_entran_solos(current_setting('t.s')::uuid, true) $$, 'P0001', 'El san ya empezó: ya no se cambia cómo se entra.', 'Con el san activo ya no se cambia');
select pg_temp.como(null);
select throws_ok($$ select public.cambiar_entran_solos(current_setting('t.g')::uuid, true) $$, '42501', null, 'Sin sesión no se cambia');

-- =====================================================================
-- Cierres de la revisión: nadie con la app pasa a ser «sin app» por la puerta de atrás
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.invitar(current_setting('t.g')::uuid, 'Con cuenta', '809-555-0004', 1, true) $$, 'P0001',
  'Ese celular ya tiene cuenta en MiSan: invítala con la app.', 'Un celular que ya es de una cuenta no se agrega «sin app»');
select set_config('t.h', public.crear_san('{"nombre":"Armado","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select public.armar_san(current_setting('t.h')::uuid,
  '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"},{"n":3,"fecha":"2027-12-20"},{"n":4,"fecha":"2027-12-27"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Con cuenta","telefono":"809-555-0004","numeros":1,"sin_app":true,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Abuela","numeros":1,"sin_app":true,"cobros":[{"n":3,"numeros":1,"pedido":true}]},
    {"nombre":"Tío","numeros":1,"sin_app":true,"cobros":[{"n":4,"numeros":1,"pedido":true}]}]'::jsonb) $$, 'P0001',
  'Ese celular ya tiene cuenta en MiSan: invítala con la app.', 'Tampoco por armar_san');
select lives_ok($$ select public.armar_san(current_setting('t.h')::uuid,
  '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"},{"n":3,"fecha":"2027-12-20"},{"n":4,"fecha":"2027-12-27"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Abuela","numeros":1,"sin_app":true,"cobros":[{"n":3,"numeros":1,"pedido":true}]},
    {"nombre":"Tío","numeros":1,"sin_app":true,"cobros":[{"n":4,"numeros":1,"pedido":true}]}]'::jsonb) $$, 'Se arma sin la persona con cuenta');
select set_config('t.ccuenta', public.invitar(current_setting('t.g')::uuid, 'Con cuenta', '809-555-0004', 1)::text, true);
select throws_ok($$ select public.llevar_sin_app(current_setting('t.ccuenta')::uuid, true) $$, 'P0001',
  'Esa persona ya tiene cuenta en MiSan: tiene que aceptar ella.', 'Una fila ya enganchada a una cuenta no se pasa a «sin app»');
reset role;
select is((select persona_id from public.miembros where id = current_setting('t.ccuenta')::uuid), 'a0000000-0000-4000-8000-000000000004'::uuid, 'y no se le quitó la cuenta');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.anotar_pago_por((select id from public.fechas limit 1), current_setting('t.ccuenta')::uuid) $$, 'P0001', null, 'Y no se le anota ningún pago');

-- el celular se valida después: no se engancha sola, pero quien organiza recibe el aviso
select set_config('t.lej', public.invitar(current_setting('t.g')::uuid, 'Lejana', '809-555-0101', 1, true)::text, true);
reset role;
select public.validar_telefono('a0000000-0000-4000-8000-000000000001', '809-555-0101');
select results_eq($$ select sin_app, persona_id is null from public.miembros where id = current_setting('t.lej')::uuid $$, $$ values (true, true) $$, 'Sigue «sin app» y sin enganchar');
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000006' and tipo = 'sin_app_ya_tiene_app' and texto like 'Lejana ya tiene la app en % · pásale su lugar'), 1, 'Quien organiza recibe el aviso');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.llevar_sin_app(current_setting('t.lej')::uuid, false) $$, 'Volver a invitada es una invitación normal');
reset role;
select results_eq($$ select sin_app, estado::text, persona_id from public.miembros where id = current_setting('t.lej')::uuid $$,
  $$ values (false, 'invitado', 'a0000000-0000-4000-8000-000000000001'::uuid) $$, 'y se engancha por el celular validado, como siempre');
select is((select count(*)::int from public.miembros_invitacion where miembro_id = current_setting('t.lej')::uuid), 1, 'con su código');

-- aceptar un código estando ya en el san
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.sin2', public.invitar(current_setting('t.g')::uuid, 'Otra', null, 1, true)::text, true);
select set_config('t.cod5', public.invitar_a_la_app(current_setting('t.sin2')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.aceptar_invitacion(current_setting('t.cod5')) $$, 'P0001', 'Ya estás en este san.', 'Quien ya está en el san no acepta otra fila');

-- cobros al aceptar: con el san formando vuelven al camino del san
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.cod_h', public.invitar_a_la_app((select id from public.miembros where san_id = current_setting('t.h')::uuid and nombre = 'Abuela')), true);
reset role;
select is((select c.via::text from public.cobros c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.h')::uuid and m.nombre = 'Abuela'), 'organizadora', 'Antes de aceptar, su cobro es por quien organiza');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.aceptar_invitacion(current_setting('t.cod_h')) $$, 'Junior acepta con el san formando');
reset role;
select is((select c.via::text from public.cobros c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.h')::uuid and m.persona_id = 'a0000000-0000-4000-8000-000000000003'),
          (select pago_via::text from public.sanes where id = current_setting('t.h')::uuid), 'Su cobro vuelve al camino del san');
-- con el san activo no se cambia el camino del dinero (el san 1 de este archivo)
select is((select c.via::text from public.cobros c join public.miembros m on m.id = c.miembro_id where m.id = current_setting('t.abu')::uuid), 'organizadora', 'Con el san activo, su cobro sigue por quien organiza');

-- llevar_sin_app con pagos ya anotados: se niega (fila armada a mano, porque en un san formando no hay pagos)
select set_config('t.pf', (select id::text from public.fechas where san_id = current_setting('t.h')::uuid and n = 4), true);
reset role;
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
  select current_setting('t.pf')::uuid, m.id, (select id from public.miembros where san_id = m.san_id and rol = 'organizadora'), 'cuota', 1000, 'confirmado'
    from public.miembros m where m.san_id = current_setting('t.h')::uuid and m.nombre = 'Tío';
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.llevar_sin_app((select id from public.miembros where san_id = current_setting('t.h')::uuid and nombre = 'Tío'), false) $$, 'P0001',
  'Ya tiene pagos anotados: no se puede volver a invitar', 'Con pagos anotados no se vuelve a invitar');

-- borradores ajenos
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select set_config('t.x', public.crear_san('{"nombre":"Ajeno","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.vincular_borrador(current_setting('t.b')::uuid, current_setting('t.x')::uuid) $$, 'P0001', 'Ese san no es tuyo', 'No se liga un borrador a un san ajeno');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.vincular_borrador(current_setting('t.b')::uuid, current_setting('t.x')::uuid) $$, 'P0001', 'Ese san sin terminar no es tuyo', 'Ni se toca el borrador de otra persona');

-- sorteo hecho y cambio a «sin app»: queda apuntado y repetir_sorteo sigue diciendo «igual»
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.q', public.crear_san('{"nombre":"Sorteado","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":1,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select lives_ok($$ select public.armar_san(current_setting('t.q')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[]},
    {"nombre":"Abuela","numeros":1,"sin_app":true,"cobros":[]},
    {"nombre":"Tío","numeros":1,"sin_app":true,"cobros":[]}]'::jsonb) $$, 'Se arma un san que se sortea, con dos personas sin la app');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.q')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select ok((public.sortear_reparto(current_setting('t.q')::uuid) ->> 'ok')::boolean, 'Se sortea sin que las dos personas acepten nada');
select set_config('t.qa', (select id::text from public.miembros where san_id = current_setting('t.q')::uuid and nombre = 'Abuela'), true);
select lives_ok($$ select public.llevar_sin_app(current_setting('t.qa')::uuid, false) $$, 'Después del sorteo se puede devolver a invitada');
select lives_ok($$ select public.llevar_sin_app(current_setting('t.qa')::uuid, true) $$, 'y volver a llevarla');
select is((select count(*)::int from jsonb_array_elements(public.ver_sorteo(current_setting('t.q')::uuid) -> 'movimientos') x where x ->> 'tipo' = 'sin_app'), 2, 'ver_sorteo enseña los dos movimientos');
select is((select x -> 'detalle' ->> 'sin_app' from jsonb_array_elements(public.ver_sorteo(current_setting('t.q')::uuid) -> 'movimientos') x where x ->> 'tipo' = 'sin_app' order by x ->> 'cuando' limit 1), 'false', 'el primero es el cambio a invitada');
select is((public.repetir_sorteo(current_setting('t.q')::uuid) ->> 'igual')::boolean, true, 'y repetir_sorteo sigue diciendo «igual»');

-- salida de una persona sin la app y «Lo tomo yo»: el camino real
select set_config('t.u', public.crear_san('{"nombre":"Salidas","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select public.armar_san(current_setting('t.u')::uuid,
  '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"},{"n":3,"fecha":"2027-12-20"},{"n":4,"fecha":"2027-12-27"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
    {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
    {"nombre":"Abuela","numeros":1,"sin_app":true,"cobros":[{"n":3,"numeros":1,"pedido":true}]},
    {"nombre":"Tío","numeros":1,"sin_app":true,"cobros":[{"n":4,"numeros":1,"pedido":true}]}]'::jsonb);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.u')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.activar_san(current_setting('t.u')::uuid);
select set_config('t.uf2', (select id::text from public.fechas where san_id = current_setting('t.u')::uuid and n = 2), true);
select set_config('t.utio', (select id::text from public.miembros where san_id = current_setting('t.u')::uuid and nombre = 'Tío'), true);
select set_config('t.uabu', (select id::text from public.miembros where san_id = current_setting('t.u')::uuid and nombre = 'Abuela'), true);
select set_config('t.uorg', (select id::text from public.miembros where san_id = current_setting('t.u')::uuid and rol = 'organizadora'), true);
select public.anotar_pago_por(current_setting('t.uf2')::uuid, current_setting('t.utio')::uuid);
select public.anotar_pago_por(current_setting('t.uf2')::uuid, current_setting('t.uabu')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.revisar_pago(id, 'confirmado') from public.pagos where fecha_id = current_setting('t.uf2')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.sal', public.pedir_salida(current_setting('t.u')::uuid, current_setting('t.utio')::uuid)::text, true);
select lives_ok($$ select public.tomar_numero(current_setting('t.sal')::uuid, 'Yokasta', '809-555-0101') $$, 'Alguien toma el número de Tío');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select lives_ok($$ select public.responder_salida(current_setting('t.sal')::uuid, true) $$, 'Yokasta acepta');
select lives_ok($$ select public.pagar_devolucion(current_setting('t.sal')::uuid, 1000, null) $$, 'Yokasta le paga la devolución a Tío (sin la app)');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.revisar_pago((select id from public.pagos where tipo::text = 'devolucion' and para_miembro_id = current_setting('t.utio')::uuid), 'confirmado') $$, 'P0001', 'Solo quien recibe el pago lo puede revisar', 'Otra persona con app no lo confirma');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where tipo::text = 'devolucion' and para_miembro_id = current_setting('t.utio')::uuid), 'confirmado') $$, 'Quien organiza lo confirma por quien no usa la app');
select is((select anotado_por from public.pagos where tipo::text = 'devolucion' and para_miembro_id = current_setting('t.utio')::uuid), 'a0000000-0000-4000-8000-000000000006'::uuid, 'Queda anotado por quien organiza');
select is((select estado::text from public.miembros where id = current_setting('t.utio')::uuid), 'salio', 'Y la salida se aplica');
select set_config('t.sal2', public.pedir_salida(current_setting('t.u')::uuid, current_setting('t.uabu')::uuid)::text, true);
select lives_ok($$ select public.tomar_numero(current_setting('t.sal2')::uuid, null, null) $$, '«Lo tomo yo» sobre Abuela');
select lives_ok($$ select public.pagar_devolucion(current_setting('t.sal2')::uuid, 1000, null) $$, 'Quien organiza se paga la devolución');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where tipo::text = 'devolucion' and para_miembro_id = current_setting('t.uabu')::uuid), 'confirmado') $$, 'y la confirma por Abuela');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select anotado_por from public.pagos where tipo::text = 'devolucion' and para_miembro_id = current_setting('t.uabu')::uuid), 'a0000000-0000-4000-8000-000000000006'::uuid, 'Todo el san lo ve anotado por quien organiza');

-- permisos
select pg_temp.como(null);
select throws_ok($$ select public.anotar_pago_por(current_setting('t.f2')::uuid, current_setting('t.abu')::uuid) $$, '42501', null, 'Sin sesión no se anota');
select throws_ok($$ select public.invitar_a_la_app(current_setting('t.abu')::uuid) $$, '42501', null, 'Sin sesión no se invita a la app');

select * from finish();
rollback;
