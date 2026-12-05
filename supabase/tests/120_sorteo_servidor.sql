begin;
create extension if not exists pgtap with schema extensions;
select plan(58);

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
-- Lo que ya no existe y lo que no se puede llamar desde fuera
-- =====================================================================
select is(to_regprocedure('public.pedir_semilla(uuid,jsonb)'), null, 'pedir_semilla ya no existe');
select is(to_regclass('public.semillas_sorteo'), null, 'semillas_sorteo ya no existe');
select is(to_regprocedure('public.sortear(uuid)'), null, 'El sortear viejo (con la lista de la app) ya no existe');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.repartir('x', '[]'::jsonb, '[]'::jsonb) $$, '42501', null, 'La función interna del reparto no se llama desde la app');
select throws_ok($$ select public.entrada_sorteo('b0000000-0000-4000-8000-000000000002') $$, '42501', null, 'Ni la que lee la entrada');
select throws_ok($$ select public.nueva_persona() $$, '42501', null, 'Ni la función de trigger nueva_persona');

-- =====================================================================
-- La función del reparto: mismo resultado, nadie se repite, nadie pasa la capacidad
-- =====================================================================
reset role;
select set_config('t.gente', (
  select jsonb_agg(jsonb_build_object('miembro', ('d0000000-0000-4000-8000-0000000000' || lpad(i::text, 2, '0')),
                                      'nombre', 'Persona ' || i, 'numeros', 1 + (i % 3)) order by i)
    from generate_series(1, 10) i)::text, true);
select set_config('t.caps', '[{"n":1,"cap":6},{"n":2,"cap":6},{"n":3,"cap":6},{"n":4,"cap":6}]', true);
select is(public.repartir('semilla-a', current_setting('t.gente')::jsonb, current_setting('t.caps')::jsonb),
          public.repartir('semilla-a', current_setting('t.gente')::jsonb, current_setting('t.caps')::jsonb),
  'La misma semilla y la misma entrada dan el mismo reparto');
select is(jsonb_array_length(public.repartir('semilla-a', current_setting('t.gente')::jsonb, current_setting('t.caps')::jsonb) -> 'asignacion'), 10,
  'Las diez personas quedan colocadas');
select is((select count(distinct a ->> 'miembro')::int
             from jsonb_array_elements(public.repartir('semilla-a', current_setting('t.gente')::jsonb, current_setting('t.caps')::jsonb) -> 'asignacion') a), 10,
  'Nadie queda en dos fechas');
select ok((select bool_and(s <= 6) from (
    select sum((g ->> 'numeros')::int) s
      from jsonb_array_elements(public.repartir('semilla-a', current_setting('t.gente')::jsonb, current_setting('t.caps')::jsonb) -> 'asignacion') a
      join jsonb_array_elements(current_setting('t.gente')::jsonb) g on g ->> 'miembro' = a ->> 'miembro'
     group by a ->> 'n') z),
  'Ninguna fecha pasa su capacidad');
select is((public.repartir('semilla-a', '[{"miembro":"d0000000-0000-4000-8000-000000000001","nombre":"Uno","numeros":3},{"miembro":"d0000000-0000-4000-8000-000000000002","nombre":"Dos","numeros":3}]'::jsonb,
                         '[{"n":1,"cap":2},{"n":2,"cap":4}]'::jsonb) ->> 'ok')::boolean, false, 'Sin reparto posible dice que no');

-- =====================================================================
-- Sorteo completo de un san: 8 números, 4 por fecha, quien organiza lleva 2 en la fecha 1
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Sorteo servidor","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":8,"numeros_por_fecha":4,"tope_por_persona":4,"primer_pago":"2027-06-07","mis_numeros":2}'::jsonb)::text, true);
select set_config('t.gente_s', '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2,"pedido":true}]},
  {"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":2,"cobros":[]},
  {"nombre":"Junior Prueba","telefono":"809-555-0003","numeros":2,"cobros":[]},
  {"nombre":"Ana Prueba","telefono":"809-555-0004","numeros":2,"cobros":[]}]', true);
select throws_ok($$ select public.armar_san(current_setting('t.s')::uuid, '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"}]'::jsonb,
    '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2}]},{"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":2,"cobros":[{"n":2,"numeros":2}]},
      {"nombre":"Junior Prueba","telefono":"809-555-0003","numeros":2,"cobros":[{"n":2,"numeros":2}]},{"nombre":"Ana Prueba","telefono":"809-555-0004","numeros":2,"cobros":[{"n":1,"numeros":2}]}]'::jsonb) $$,
  'P0001', 'En un san que se sortea en la app solo se colocan a mano los turnos pedidos', 'En un san por sorteo, a mano solo se colocan turnos pedidos');
select lives_ok($$ select public.armar_san(current_setting('t.s')::uuid, '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"}]'::jsonb, current_setting('t.gente_s')::jsonb) $$,
  'Se arma el san con solo el turno fijo de quien organiza');
select throws_ok($$ select public.sortear_reparto(current_setting('t.s')::uuid) $$, 'P0001', 'Falta gente por responder la invitación', 'No se sortea con invitaciones sin responder');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = auth.uid()), true);
select throws_ok($$ select public.sortear_reparto(current_setting('t.s')::uuid) $$, 'P0001', 'Solo quien organiza puede sortear', 'Un miembro que no organiza no sortea');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.sortear_reparto(current_setting('t.s')::uuid) $$, 'P0001', 'Solo quien organiza puede sortear', 'Alguien de fuera no sortea');
select throws_ok($$ select public.ver_sorteo(current_setting('t.s')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Alguien de fuera no ve el sorteo');
select throws_ok($$ select public.repetir_sorteo(current_setting('t.s')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Ni lo repite');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.r1', public.sortear_reparto(current_setting('t.s')::uuid)::text, true);
select ok((current_setting('t.r1')::jsonb ->> 'ok')::boolean, 'Quien organiza sortea');
reset role;
select is((select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id where f.san_id = current_setting('t.s')::uuid), 4, 'Cada una de las cuatro personas tiene un solo cobro');
select is((select count(distinct c.miembro_id)::int from public.cobros c join public.fechas f on f.id = c.fecha_id where f.san_id = current_setting('t.s')::uuid), 4, 'Nadie quedó en dos fechas');
select is((select f.n::int from public.cobros c join public.fechas f on f.id = c.fecha_id join public.miembros m on m.id = c.miembro_id
            where f.san_id = current_setting('t.s')::uuid and m.rol = 'organizadora'), 1, 'El turno fijo de quien organiza no se movió');
select is((select count(*)::int from (select f.id from public.fechas f join public.cobros c on c.fecha_id = f.id
            where f.san_id = current_setting('t.s')::uuid group by f.id having sum(c.numeros) = 4) z), 2, 'Las dos fechas quedan completas (4 números)');
select is((select count(*)::int from public.sorteos where san_id = current_setting('t.s')::uuid), 1, 'Queda una fila de sorteo');
select is((select semilla from public.sorteos where san_id = current_setting('t.s')::uuid), current_setting('t.r1')::jsonb ->> 'clave', 'Con la clave que se devolvió');
select is((select jsonb_array_length(entrada -> 'entran') || '/' || jsonb_array_length(entrada -> 'fijos') from public.sorteos where san_id = current_setting('t.s')::uuid), '3/1',
  'La entrada guardada trae a 3 que entran y 1 con turno fijo');

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is(public.ver_sorteo(current_setting('t.s')::uuid) ->> 'clave', current_setting('t.r1')::jsonb ->> 'clave', 'Un miembro ve la clave del último sorteo');
select is((public.ver_sorteo(current_setting('t.s')::uuid) ->> 'veces')::int, 1, 'Y que se sorteó una vez');
select is((public.repetir_sorteo(current_setting('t.s')::uuid) ->> 'reproduce')::boolean, true, 'Rehacer el sorteo desde su clave da el mismo reparto');
select is((public.repetir_sorteo(current_setting('t.s')::uuid) ->> 'igual')::boolean, true, 'Y es igual a los cobros de ahora');

-- Otra vez: sube el contador, se guarda otra fila y lo fijo sigue donde estaba
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((public.sortear_reparto(current_setting('t.s')::uuid) ->> 'veces')::int, 2, 'Sortear otra vez antes de empezar sube el contador a 2');
reset role;
select is((select count(*)::int from public.sorteos where san_id = current_setting('t.s')::uuid and fecha_id is null), 2, 'Y deja las dos filas (no se borra la primera)');
select is((select f.n::int from public.cobros c join public.fechas f on f.id = c.fecha_id join public.miembros m on m.id = c.miembro_id
            where f.san_id = current_setting('t.s')::uuid and m.rol = 'organizadora'), 1, 'El turno fijo sigue en la fecha 1');

-- Mover a mano deja rastro y repetir_sorteo lo delata
select set_config('t.reparto', (
  with x as (
    select (select c.miembro_id from public.cobros c join public.fechas f on f.id = c.fecha_id where f.san_id = current_setting('t.s')::uuid and f.n = 1 and not c.pedido) as a,
           (select c.miembro_id from public.cobros c join public.fechas f on f.id = c.fecha_id where f.san_id = current_setting('t.s')::uuid and f.n = 2 limit 1) as b)
  select jsonb_agg(jsonb_build_object('n', f.n, 'fecha', f.fecha, 'cobros', (
      select jsonb_agg(jsonb_build_object('miembro', case when c.miembro_id = x.a then x.b when c.miembro_id = x.b then x.a else c.miembro_id end,
                                          'numeros', c.numeros, 'via', c.via, 'pedido', c.pedido))
        from public.cobros c where c.fecha_id = f.id)) order by f.n)
    from public.fechas f, x where f.san_id = current_setting('t.s')::uuid)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.guardar_reparto(current_setting('t.s')::uuid, current_setting('t.reparto')::jsonb) $$, 'Quien organiza mueve a mano a dos personas');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is((public.repetir_sorteo(current_setting('t.s')::uuid) ->> 'igual')::boolean, false, 'Después, repetir_sorteo dice que ya no es igual');
select is(jsonb_array_length(public.repetir_sorteo(current_setting('t.s')::uuid) -> 'movimientos'), 2, 'Y trae los dos movimientos');
select is(jsonb_array_length(public.repetir_sorteo(current_setting('t.s')::uuid) -> 'diferencias'), 2, 'Y a quiénes se movió');
select is((public.repetir_sorteo(current_setting('t.s')::uuid) ->> 'reproduce')::boolean, true, 'Aun así el sorteo guardado se sigue reproduciendo');
reset role;
select is((select count(*)::int from public.sorteos where san_id = current_setting('t.s')::uuid), 2, 'Mover a mano no tocó los sorteos guardados');

-- sorteos no se cambia ni se borra por ninguna vía
select throws_ok($$ update public.sorteos set semilla = 'x' where san_id = current_setting('t.s')::uuid $$, 'P0001', 'Un sorteo guardado no se puede cambiar', 'Un sorteo no se cambia ni siendo dueño de la base');
select throws_ok($$ delete from public.sorteos where san_id = current_setting('t.s')::uuid $$, 'P0001', 'Un sorteo guardado no se puede borrar', 'Ni se borra');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ delete from public.sorteos where san_id = current_setting('t.s')::uuid $$, '42501', null, 'Quien organiza tampoco lo borra desde la app');
select throws_ok($$ update public.sorteos set semilla = 'x' where san_id = current_setting('t.s')::uuid $$, '42501', null, 'Ni lo cambia');

-- =====================================================================
-- Sin reparto posible: no guarda nada y dice quién no cabe
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.u', public.crear_san('{"nombre":"Sin solucion","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":8,"numeros_por_fecha":4,"tope_por_persona":4,"primer_pago":"2027-07-05","mis_numeros":2}'::jsonb)::text, true);
select lives_ok($$ select public.armar_san(current_setting('t.u')::uuid, '[{"n":1,"fecha":"2027-07-05"},{"n":2,"fecha":"2027-07-12"}]'::jsonb,
    '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2,"pedido":true}]},
      {"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":3,"cobros":[]},
      {"nombre":"Junior Prueba","telefono":"809-555-0003","numeros":3,"cobros":[]}]'::jsonb) $$, 'Se arma un san donde 3 + 3 no caben en 2 + 4');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.u')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.u')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.ru', public.sortear_reparto(current_setting('t.u')::uuid)::text, true);
select is((current_setting('t.ru')::jsonb ->> 'ok')::boolean, false, 'Sin reparto posible el sorteo dice que no');
select matches(current_setting('t.ru')::jsonb ->> 'mensaje', '^A (Darío|Junior) Prueba no le caben sus números juntos\.$', 'Y dice a quién no le caben los números');
reset role;
select is((select count(*)::int from public.sorteos where san_id = current_setting('t.u')::uuid), 0, 'No guarda ninguna fila de sorteo');
select is((select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id where f.san_id = current_setting('t.u')::uuid and not c.pedido), 0, 'Ni coloca a nadie');

-- =====================================================================
-- Otros sanes: a mano, ya activo, rifa
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.m', public.crear_san('{"nombre":"A mano","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"orden":"a_mano","primer_pago":"2027-08-02","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select public.sortear_reparto(current_setting('t.m')::uuid) $$, 'P0001', 'Este san no se sortea en la app', 'Un san a mano no se sortea');
reset role;
update public.sanes set estado = 'activo' where id = current_setting('t.s')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.sortear_reparto(current_setting('t.s')::uuid) $$, 'P0001', 'El san ya empezó: no se puede sortear', 'Con el san andando no se sortea');
reset role;

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.rf', public.crear_san('{"nombre":"Rifa dos","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"orden":"rifa_cada_entrega","primer_pago":"2027-09-06","mis_numeros":2}'::jsonb)::text, true);
select set_config('t.rfc', (select clave from public.sanes where id = current_setting('t.rf')::uuid), true);
select throws_ok($$ select public.armar_san(current_setting('t.rf')::uuid, '[{"n":1,"fecha":"2027-09-06"},{"n":2,"fecha":"2027-09-13"}]'::jsonb,
    '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2,"pedido":true}]},{"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":2,"cobros":[]}]'::jsonb) $$,
  'P0001', 'En un san que se rifa no se arman turnos.', 'armar_san rechaza un san que se rifa');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.rfc'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.unirse_con_clave(current_setting('t.rfc'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.activar_san(current_setting('t.rf')::uuid) $$, 'P0001', 'En un san que se rifa cada quien lleva los números de una entrega (2)', 'Una rifa con alguien de menos números que una entrega no se activa');

-- =====================================================================
-- Teléfono: no se valida desde la app y cambiar el de la cuenta suelta la validación
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ update public.personas_privado set telefono_validado_en = null where persona_id = auth.uid() $$, '42501', null, 'authenticated no escribe telefono_validado_en');
select throws_ok($$ select public.validar_telefono(auth.uid(), '809-555-0002') $$, '42501', null, 'Ni valida teléfonos');
reset role;
select is((select telefono_validado_en is not null from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000002'), true, 'La cuenta empieza con el teléfono validado');
update auth.users set phone = '18095550777', phone_confirmed_at = null where id = 'a0000000-0000-4000-8000-000000000002';
select is((select telefono_validado_en from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000002'), null::timestamptz, 'Al cambiar el teléfono de la cuenta se suelta la validación');
select is((select telefono from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000002'), '+18095550777', 'Y queda el número nuevo, sin validar');
update auth.users set phone_confirmed_at = now() where id = 'a0000000-0000-4000-8000-000000000002';
select is((select telefono_validado_en is not null from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000002'), true, 'Con la confirmación del número nuevo vuelve a validarse');

select * from finish();
rollback;
