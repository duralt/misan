begin;
create extension if not exists pgtap with schema extensions;
select plan(89);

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
-- Medio número
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.crear_san('{"nombre":"Impar","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1001,"cupo":6,"numeros_por_fecha":2,"medios":true,"orden":"a_mano","primer_pago":"2027-02-01"}'::jsonb) $$,
  'P0001', 'Con medio número, lo que paga cada número tiene que ser par', 'Con medios, la cuota tiene que ser par');
select throws_ok($$ select public.crear_san('{"nombre":"Cuarto","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":6,"numeros_por_fecha":2,"medios":true,"orden":"a_mano","primer_pago":"2027-02-01","mis_numeros":0.25}'::jsonb) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'crear_san con medios rechaza 0.25');
select throws_ok($$ select public.crear_san('{"nombre":"Sin medios","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":6,"numeros_por_fecha":2,"orden":"a_mano","primer_pago":"2027-02-01","mis_numeros":0.5}'::jsonb) $$,
  'P0001', 'Este san no admite medio número', 'crear_san sin medios rechaza 0.5');

select set_config('t.med', public.crear_san('{"nombre":"Con medios","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":6,"numeros_por_fecha":2,"tope_por_persona":5,"medios":true,"orden":"a_mano","primer_pago":"2027-02-01","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.nomed', public.crear_san('{"nombre":"Sin medios","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":6,"numeros_por_fecha":2,"tope_por_persona":5,"orden":"a_mano","primer_pago":"2027-02-01","mis_numeros":1}'::jsonb)::text, true);
select is((select numeros from public.miembros where san_id = current_setting('t.med')::uuid and rol = 'organizadora'), 1.0,
  'Con medios, quien organiza lleva 1');
select is((select medios from public.sanes where id = current_setting('t.med')::uuid), true, 'El san guarda que admite medios');

select lives_ok($$ select public.invitar(current_setting('t.med')::uuid, 'Medio Prueba', '809-555-0301', 0.5) $$,
  'Un san con medios acepta 0.5');
select lives_ok($$ select public.invitar(current_setting('t.med')::uuid, 'Uno Prueba', '809-555-0302', 1) $$,
  'Y acepta 1');
select throws_ok($$ select public.invitar(current_setting('t.med')::uuid, 'Uno y medio', '809-555-0307', 1.5) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'Pero no 1.5');
select throws_ok($$ select public.invitar(current_setting('t.med')::uuid, 'Dos y medio', '809-555-0308', 2.5) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'Ni 2.5');
select throws_ok($$ select public.invitar(current_setting('t.med')::uuid, 'Cuarto Prueba', '809-555-0303', 0.25) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'Un san con medios rechaza 0.25');
select lives_ok($$ select public.invitar(current_setting('t.med')::uuid, 'Dos Prueba', '809-555-0304', 2) $$, 'Acepta 2');
select throws_ok($$ select public.invitar(current_setting('t.med')::uuid, 'Muchos Prueba', '809-555-0309', 2) $$,
  'P0001', 'Solo quedan 1.5 números', 'Los números que quedan salen sin ceros de más');
select throws_ok($$ select public.invitar(current_setting('t.med')::uuid, 'Tres Prueba', '809-555-0310', 3) $$,
  'P0001', 'Una persona no puede llevar más números de los que se cobran en una fecha.', 'Nadie lleva más de lo que se cobra en una fecha');
select throws_ok($$ select public.invitar(current_setting('t.nomed')::uuid, 'Medio Prueba', '809-555-0305', 0.5) $$,
  'P0001', 'Este san no admite medio número', 'Un san sin medios rechaza 0.5');
select is((select sum(numeros) from public.miembros where san_id = current_setting('t.med')::uuid), 4.5,
  'Los números suman con medios');
select lives_ok($$ select public.asignar_numeros((select id from public.miembros where san_id = current_setting('t.med')::uuid and nombre = 'Medio Prueba'), 1) $$,
  'asignar_numeros acepta enteros');
select throws_ok($$ select public.asignar_numeros((select id from public.miembros where san_id = current_setting('t.med')::uuid and nombre = 'Medio Prueba'), 1.5) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'asignar_numeros rechaza 1.5');
select throws_ok($$ select public.asignar_numeros((select id from public.miembros where san_id = current_setting('t.nomed')::uuid and rol = 'organizadora'), 0.5) $$,
  'P0001', 'Este san no admite medio número', 'asignar_numeros sin medios rechaza 0.5');
select throws_ok($$ select public.invitar(current_setting('t.med')::uuid, 'Cero Prueba', '809-555-0306', 0) $$,
  'P0001', 'Los números tienen que ser más de cero', 'Cero no vale');
select is((select medios from public.ver_invitacion((select clave from public.sanes where id = current_setting('t.med')::uuid))), true,
  'ver_invitacion dice si el san admite medios');
select is((select lugares_libres from public.ver_invitacion((select clave from public.sanes where id = current_setting('t.med')::uuid))), 1.0,
  'Y los lugares libres se cuentan bien');
select throws_ok($$ select public.guardar_reparto(current_setting('t.med')::uuid,
    '[{"n":1,"fecha":"2027-02-01","cobros":[{"miembro":"c9000000-0000-4000-8000-000000000001","numeros":1.5,"via":"directo"}]}]') $$,
  'P0001', null, 'guardar_reparto tampoco acepta 1.5 (ni nada fuera de regla)');
reset role;
select throws_ok($$ insert into public.miembros (san_id, nombre, numeros) values (current_setting('t.med')::uuid, 'Tabla', 1.5) $$,
  '23514', null, 'La tabla miembros rechaza 1.5');
select throws_ok($$ insert into public.miembros (san_id, nombre, numeros) values (current_setting('t.med')::uuid, 'Tabla', 0.25) $$,
  '23514', null, 'La tabla miembros rechaza 0.25');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');

-- armar_san con medios: 100 números, 10 por fecha, cuota 1,000; la organizadora cobra sus 5 en la fecha 1
select set_config('t.big', public.crear_san('{"nombre":"San con medios","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":100,"numeros_por_fecha":10,"tope_por_persona":5,"medios":true,"orden":"a_mano","primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.org', (select id::text from public.miembros
                             where san_id = current_setting('t.big')::uuid and rol = 'organizadora'), true);
select set_config('t.fechas', (
  select jsonb_agg(jsonb_build_object('n', n, 'fecha', f) order by n)
  from unnest(array['2027-01-04','2027-01-09','2027-01-23','2027-01-30','2027-02-06','2027-02-13',
                    '2027-02-20','2027-02-27','2027-03-06','2027-03-13']::date[]) with ordinality t(f, n))::text, true);
-- Como en el otro armado, pero la última fecha lleva 5 + 4 + 0.5 + 0.5: dos medios juntos en la fecha 10
select set_config('t.gente', (
  with g as (
    select a.d, x.k::text::numeric as k, row_number() over (order by a.d, x.o) as i
    from jsonb_array_elements('[[5,5],[4,3,3],[4,4,2],[4,3,3],[4,4,2],[4,3,3],[4,4,2],[5,5],[4,3,3],[5,4,0.5,0.5]]'::jsonb)
           with ordinality a(arr, d),
         jsonb_array_elements(a.arr) with ordinality x(k, o))
  select jsonb_agg(jsonb_build_object(
    'nombre', 'Persona de medio ' || lpad(i::text, 2, '0'),
    'telefono', case when i = 1 then null else '809-555-' || lpad((2100 + i)::text, 4, '0') end,
    'numeros', k,
    'yo', i = 1,
    'cobros', jsonb_build_array(jsonb_build_object('n', d, 'numeros', k, 'pedido', i % 6 = 0))
  ) order by i) from g)::text, true);

select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(current_setting('t.gente')::jsonb, '{28,numeros}', '0.25')) $$,
  'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'armar_san rechaza 0.25 en un san con medios');
select set_config('t.nm', public.crear_san('{"nombre":"Cien sin medios","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":100,"numeros_por_fecha":10,"tope_por_persona":5,"orden":"a_mano","primer_pago":"2027-01-04"}'::jsonb)::text, true);
select throws_ok($$ select public.armar_san(current_setting('t.nm')::uuid, current_setting('t.fechas')::jsonb, current_setting('t.gente')::jsonb) $$,
  'P0001', 'Este san no admite medio número', 'armar_san sin medios rechaza medios');

select set_config('t.sem1', public.pedir_semilla(current_setting('t.big')::uuid, current_setting('t.gente')::jsonb), true);
select lives_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb, current_setting('t.gente')::jsonb, current_setting('t.sem1')) $$,
  'armar_san con medios guarda el armado');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.big')::uuid), 29, 'Quedan 29 miembros');
select is((select sum(numeros) from public.miembros where san_id = current_setting('t.big')::uuid), 100.0,
  'Los números suman 100 con las medias');
select is((select count(*)::int from public.fechas f where f.san_id = current_setting('t.big')::uuid
            and (select sum(c.numeros) from public.cobros c where c.fecha_id = f.id) = 10), 10,
  'Todas las fechas suman 10');
select is((select count(*)::int from public.cobros c join public.miembros m on m.id = c.miembro_id
            where m.san_id = current_setting('t.big')::uuid and c.numeros = 0.5), 2,
  'Hay dos cobros de medio número, juntos en la misma fecha');
select is((select count(distinct f.n)::int from public.cobros c join public.miembros m on m.id = c.miembro_id
            join public.fechas f on f.id = c.fecha_id
            where m.san_id = current_setting('t.big')::uuid and c.numeros = 0.5), 1, 'Todos en la fecha 10');

-- Turno pedido por cobro y semilla del sorteo
select is((select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id
            where f.san_id = current_setting('t.big')::uuid and c.pedido), 4,
  'El pedido se guarda en los cobros de quienes lo pidieron');
select is((select count(*)::int from public.sorteos where san_id = current_setting('t.big')::uuid and semilla = current_setting('t.sem1')), 1,
  'Con semilla se guarda el sorteo');
select is((select jsonb_array_length(resultado) from public.sorteos where san_id = current_setting('t.big')::uuid),
  (select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id
    where f.san_id = current_setting('t.big')::uuid and not c.pedido),
  'El resultado trae solo los cobros que no pidieron turno');
select is((select sum((r ->> 'numeros')::numeric) from public.sorteos s, jsonb_array_elements(s.resultado) r
            where s.san_id = current_setting('t.big')::uuid),
  100 - (select sum(c.numeros) from public.cobros c join public.fechas f on f.id = c.fecha_id
          where f.san_id = current_setting('t.big')::uuid and c.pedido),
  'Y los números del resultado son los que no se pidieron');
select is((select (resultado -> 0 -> 'n')::int from public.sorteos where san_id = current_setting('t.big')::uuid), 1,
  'El resultado va por fecha');
select set_config('t.gente2', jsonb_set(current_setting('t.gente')::jsonb, '{6,pedido}', 'true')::text, true);
select set_config('t.sem2', public.pedir_semilla(current_setting('t.big')::uuid, current_setting('t.gente2')::jsonb), true);
select lives_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb, current_setting('t.gente2')::jsonb, current_setting('t.sem2')) $$,
  'Volver a armar con otra semilla funciona');
select is((select count(*)::int || '/' || max(semilla) from public.sorteos where san_id = current_setting('t.big')::uuid), '1/' || current_setting('t.sem2'),
  'La semilla nueva reemplaza a la anterior');
select lives_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb, current_setting('t.gente')::jsonb) $$,
  'Armar sin semilla funciona');
select is((select count(*)::int from public.sorteos where san_id = current_setting('t.big')::uuid), 0,
  'Sin semilla no queda un sorteo viejo que ya no corresponde');
select set_config('t.sem3', public.pedir_semilla(current_setting('t.big')::uuid, current_setting('t.gente')::jsonb), true);
select lives_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb, current_setting('t.gente')::jsonb, current_setting('t.sem1')) $$,
  'Y se puede volver a armar con semilla');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.big')::uuid), 29,
  'Sin duplicar miembros');

-- Dinero: quien lleva 0.5 debe 500 por fecha; en su fecha cobra 5,000 y no debe
reset role;
update public.miembros set estado = 'activo', persona_id = 'a0000000-0000-4000-8000-000000000002'
 where san_id = current_setting('t.big')::uuid and nombre = 'Persona de medio 28';
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from public.estado_cuotas
            where miembro_id = (select id from public.miembros where san_id = current_setting('t.big')::uuid and nombre = 'Persona de medio 28')
              and debe = 500), 9, 'Quien lleva 0.5 debe 500 en nueve fechas');
select is((select debe from public.estado_cuotas
            where miembro_id = (select id from public.miembros where san_id = current_setting('t.big')::uuid and nombre = 'Persona de medio 28')
              and n = 10), 0, 'Y en la fecha que le toca no debe nada');
select is((select (c.numeros * 10000)::int from public.cobros c join public.miembros m on m.id = c.miembro_id
            where m.san_id = current_setting('t.big')::uuid and m.nombre = 'Persona de medio 28'), 5000,
  'En su fecha cobra 5,000');
select is((select (cupo * cuota / numeros_por_fecha) from public.sanes where id = current_setting('t.big')::uuid), 10000,
  'Cada número cobra 10,000');

reset role;
update public.sanes set estado = 'activo' where id = current_setting('t.big')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.enviar_pago((select id from public.fechas where san_id = current_setting('t.big')::uuid and n = 1),
    current_setting('t.org')::uuid, 600) $$,
  'P0001', 'El monto pasa lo que te falta por pagar (RD$500)', 'Pagar 600 cuando debe 500 falla');
select lives_ok($$ select public.enviar_pago((select id from public.fechas where san_id = current_setting('t.big')::uuid and n = 1),
    current_setting('t.org')::uuid, 500) $$, 'Pagar 500 pasa');
select is((select monto from public.pagos where de_miembro_id = (select id from public.miembros
            where san_id = current_setting('t.big')::uuid and nombre = 'Persona de medio 28')), 500, 'El pago queda en pesos enteros');

-- =====================================================================
-- Sanes sin terminar
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select set_config('t.b1', public.guardar_borrador(null, 'San de la familia', '{"paso":2,"gente":["Uno","Dos"]}'::jsonb)::text, true);
select is((select count(*)::int from public.mis_borradores()), 1, 'Se guarda un san sin terminar');
select is((select nombre from public.mis_borradores()), 'San de la familia', 'Y se lista con su nombre');
select is((select se_borra from public.mis_borradores()), (current_date + 30), 'Se borra a los 30 días');
select is(public.leer_borrador(current_setting('t.b1')::uuid), '{"paso":2,"gente":["Uno","Dos"]}'::jsonb, 'Se lee lo guardado');
select lives_ok($$ select public.guardar_borrador(current_setting('t.b1')::uuid, 'San de los primos', '{"paso":3}'::jsonb) $$,
  'Se actualiza con su id');
select is((select nombre from public.mis_borradores()), 'San de los primos', 'El nombre cambió');
select is((select count(*)::int from public.mis_borradores()), 1, 'Y no se duplicó');

select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select is((select count(*)::int from public.mis_borradores()), 0, 'Otra persona no ve los borradores ajenos');
select throws_ok($$ select public.leer_borrador(current_setting('t.b1')::uuid) $$,
  'P0001', 'Ese san sin terminar no es tuyo', 'Otra persona no lo lee');
select throws_ok($$ select public.guardar_borrador(current_setting('t.b1')::uuid, 'Mío ahora', '{}'::jsonb) $$,
  'P0001', 'Ese san sin terminar no es tuyo', 'Ni lo cambia');
select throws_ok($$ select public.borrar_borrador(current_setting('t.b1')::uuid) $$,
  'P0001', 'Ese san sin terminar no es tuyo', 'Ni lo borra');
select throws_ok($$ select * from public.borradores $$, '42501', null, 'La tabla no se lee directo');
select throws_ok($$ select public.limpiar_borradores() $$, '42501', null, 'La limpieza no es de la app');
select throws_ok($$ select public.guardar_borrador(null, 'Enorme', jsonb_build_object('x', repeat('a', 210000))) $$,
  'P0001', 'Ese san es demasiado grande para guardarlo sin terminar', 'Un borrador de más de 200 KB no se guarda');
select lives_ok($$ select public.guardar_borrador(null, 'San ' || i, '{}'::jsonb) from generate_series(1, 20) i $$,
  'Se pueden guardar 20 sanes sin terminar');
select throws_ok($$ select public.guardar_borrador(null, 'San 21', '{}'::jsonb) $$,
  'P0001', 'Tienes muchos sanes sin terminar. Borra alguno para seguir', 'El 21 no entra');
select lives_ok($$ select public.borrar_borrador((select id from public.mis_borradores() limit 1)) $$, 'Se borra uno propio');
select is((select count(*)::int from public.mis_borradores()), 19, 'Quedan 19');
select lives_ok($$ select public.borrar_borrador(id) from public.mis_borradores() $$, 'Se borran todos');
select is((select count(*)::int from public.mis_borradores()), 0, 'No queda ninguno');

-- limpieza: avisa a los 23 y a los 29 días y borra a los 30
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select set_config('t.b2', public.guardar_borrador(null, 'San de prueba', '{"a":1}'::jsonb)::text, true);
select set_config('t.b3', public.guardar_borrador(null, '', '{"b":1}'::jsonb)::text, true);
reset role;
select is(public.limpiar_borradores(), 0, 'Recién guardados: no hay nada que limpiar');
update public.borradores set tocado = now() - interval '23 days' where id = current_setting('t.b2')::uuid;
select is(public.limpiar_borradores(), 0, 'A los 23 días se avisa pero no se borra');
select is((select texto from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000004'
            and tipo = 'borrador_vence' order by creada desc limit 1),
  'Tu san sin terminar “San de prueba” se borra en 7 días. Ábrelo para conservarlo.', 'El aviso de 7 días dice lo que debe');
select is(public.limpiar_borradores(), 0, 'Otra pasada el mismo día');
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000004'
            and tipo = 'borrador_vence' and texto like '%San de prueba%'), 1, 'El aviso de 7 días sale una sola vez');
update public.borradores set tocado = now() - interval '29 days' where id = current_setting('t.b2')::uuid;
select is(public.limpiar_borradores(), 0, 'A los 29 días se avisa otra vez');
select is((select texto from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000004'
            and tipo = 'borrador_vence' and texto like '%mañana%' and texto like '%San de prueba%'),
  'Tu san sin terminar “San de prueba” se borra mañana. Ábrelo para conservarlo.', 'El aviso de un día dice lo que debe');
select is(public.limpiar_borradores(), 0, 'Y no se repite');
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000004'
            and tipo = 'borrador_vence' and texto like '%San de prueba%'), 2, 'En total, dos avisos');
select is((select texto from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000004'
            and tipo = 'borrador_vence' and texto like '%San sin nombre%'), null,
  'Todavía no se avisó del que no tiene nombre');
update public.borradores set tocado = now() - interval '23 days' where id = current_setting('t.b3')::uuid;
select is(public.limpiar_borradores(), 0, 'El del día 23 sin nombre avisa');
select is((select texto from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000004'
            and tipo = 'borrador_vence' and texto like '%San sin nombre%'),
  'Tu san sin terminar “San sin nombre” se borra en 7 días. Ábrelo para conservarlo.', 'Sin nombre dice «San sin nombre»');
update public.borradores set tocado = now() - interval '30 days' where id = current_setting('t.b2')::uuid;
select is(public.limpiar_borradores(), 1, 'A los 30 días se borra y cuenta uno');
select is((select count(*)::int from public.borradores where id = current_setting('t.b2')::uuid), 0, 'Ya no existe');
select is((select texto from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000004'
            and tipo = 'borrador_borrado'),
  'Se borró “San de prueba” porque llevaba 30 días sin terminar.', 'Y avisa que se borró');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select lives_ok($$ select public.guardar_borrador(current_setting('t.b3')::uuid, '', '{"b":2}'::jsonb) $$, 'Guardar de nuevo');
reset role;
select is((select aviso_7 from public.borradores where id = current_setting('t.b3')::uuid), null::timestamptz,
  'Guardar de nuevo reinicia los avisos');
update public.borradores set tocado = now() - interval '23 days' where id = current_setting('t.b3')::uuid;
select is(public.limpiar_borradores(), 0, 'Cumplidos otros 23 días');
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000004'
            and tipo = 'borrador_vence' and texto like '%San sin nombre%'), 2, 'Vuelve a avisar');

select * from finish();
rollback;
