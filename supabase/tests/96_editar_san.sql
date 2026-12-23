begin;
create extension if not exists pgtap with schema extensions;
select plan(142);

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
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.san(k text) returns uuid language sql as $$ select current_setting('t.' || k)::uuid $$;
create function pg_temp.clave(k text) returns text language sql security definer as $$
  select clave from public.sanes where id = pg_temp.san(k) $$;
create function pg_temp.txt(n int, t text, k text) returns text language sql security definer as $$
  select string_agg(texto, ' | ' order by texto) from public.notificaciones
   where persona_id = pg_temp.p(n) and tipo = t and datos ->> 'san_id' = pg_temp.san(k)::text $$;
create function pg_temp.mid(k text, q text) returns uuid language sql security definer as $$
  select id from public.miembros where san_id = pg_temp.san(k) and nombre = q $$;
-- un san por números que se sortea en la app
create function pg_temp.crear(k text, p_extra jsonb) returns void language plpgsql as $f$
begin
  perform pg_temp.como(pg_temp.p(6));
  perform set_config('t.' || k, public.crear_san(jsonb_build_object('nombre', k, 'modalidad', 'por_numeros',
    'frecuencia', 'semanal', 'dias', jsonb_build_array(1), 'cuota', 1000, 'primer_pago', '2027-06-07', 'entran_solos', true) || p_extra)::text, true);
end $f$;
create function pg_temp.entra(n int, k text, q numeric) returns void language plpgsql as $f$
declare c text := pg_temp.clave(k);
begin
  perform pg_temp.como(pg_temp.p(n));
  perform public.unirse_con_clave(c, q);
end $f$;

insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);

create function pg_temp.editar(k text, p jsonb) returns jsonb language sql as $$ select public.editar_san(pg_temp.san(k), p) $$;
create function pg_temp.col(k text, c text) returns text language plpgsql security definer as $f$
declare v text;
begin
  execute format('select %I::text from public.sanes where id = $1', c) into v using pg_temp.san(k);
  return v;
end $f$;
create function pg_temp.lleva(k text, n int) returns text language sql security definer as $$
  select trim_scale(numeros)::text from public.miembros where san_id = pg_temp.san(k) and persona_id = pg_temp.p(n) $$;
create function pg_temp.pide(k text, n int) returns int language sql security definer as $$
  select fecha_pref::int from public.miembros where san_id = pg_temp.san(k) and persona_id = pg_temp.p(n) $$;
create function pg_temp.borrar_avisos() returns void language sql security definer as $$ delete from public.notificaciones $$;
create function pg_temp.avisos(t text) returns int language sql security definer as $$
  select count(*)::int from public.notificaciones where tipo = t $$;
-- los sanes del seed: el de la oficina ya empezó; el de Contabilidad se está formando y tiene las fechas puestas a mano
select set_config('t.oficina', 'b0000000-0000-4000-8000-000000000001', true), set_config('t.conta', 'b0000000-0000-4000-8000-000000000002', true);

-- =====================================================================
-- A. cambiar_mis_numeros
-- =====================================================================
select pg_temp.crear('a', '{"cupo":12,"numeros_por_fecha":4,"tope_por_persona":3}');
select pg_temp.entra(2, 'a', 1);
select pg_temp.entra(3, 'a', 3);
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), 3) $$, 'Quien organiza sube de 1 a 3');
select is(pg_temp.lleva('a', 6), '3', 'Es la cantidad final, no cuántos más');
select is(pg_temp.avisos('cambio_numeros'), 0, 'Quien organiza no se avisa a sí misma');
select pg_temp.como(pg_temp.p(2));
select lives_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), 3) $$, 'Un miembro sube');
select is(pg_temp.txt(6, 'cambio_numeros', 'a'), 'Darío S. ahora lleva 3 números en a', 'Quien organiza se entera');
reset role;
select is((select datos from public.notificaciones where tipo = 'cambio_numeros'),
  jsonb_build_object('san_id', pg_temp.san('a'), 'miembro_id', (select id from public.miembros where san_id = pg_temp.san('a') and persona_id = pg_temp.p(2))),
  'El aviso lleva san_id y miembro_id');
select pg_temp.como(pg_temp.p(2));
select lives_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), 3) $$, 'La misma cantidad no es error');
select is(pg_temp.avisos('cambio_numeros'), 1, 'ni avisa otra vez');
select pg_temp.borrar_avisos();
select lives_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), 1) $$, 'Baja a 1');
select is(pg_temp.lleva('a', 2), '1', 'Ahora lleva 1');
select is(pg_temp.txt(6, 'cambio_numeros', 'a'), 'Darío S. ahora lleva 1 número en a', 'El aviso en singular');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), 4) $$, 'P0001', 'Pasa el tope de 3 por persona', 'No pasa del tope');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), 0) $$, 'P0001', 'Los números tienen que ser más de cero', 'Ni cero');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), null) $$, 'P0001', 'Los números tienen que ser más de cero', 'Ni nulo');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), 1.5) $$, 'P0001', 'Los números van de medio o enteros: ½, 1, 2, 3…', 'Ni uno y medio');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), 0.5) $$, 'P0001', 'Este san no admite medio número', 'Ni medio si el san no lo admite');
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), 1) $$, 'P0001', 'No eres miembro de este san', 'Alguien de fuera no');

select pg_temp.crear('b', '{"cupo":8,"numeros_por_fecha":4,"mis_numeros":3}');
select pg_temp.entra(2, 'b', 3);
select pg_temp.entra(3, 'b', 1);
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('b'), 3) $$, 'P0001', 'Solo queda 1 número', 'No más de lo que queda');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('b'), 2) $$, 'P0001', 'Con 2 el san ya no cuadra. Elige otra cantidad.', 'Ni descuadrando');
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('b'), 5) $$, 'P0001', 'Solo queda 1 número', 'Sin tope, primero lo que queda');
select lives_ok($$ select public.cambiar_mis_numeros(pg_temp.san('b'), 1) $$, 'Quien organiza baja');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('b'), 5) $$, 'P0001', 'Solo quedan 3 números', 'Quedan 3');

select pg_temp.crear('h', '{"cupo":4,"numeros_por_fecha":2,"medios":true}');
select lives_ok($$ select public.cambiar_mis_numeros(pg_temp.san('h'), 0.5) $$, 'Con medios, ½ sí');
select is(pg_temp.lleva('h', 6), '0.5', 'Lleva medio');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('h'), 3) $$, 'P0001', 'Pasa el tope de 2 por persona', 'Sin tope puesto, el tope son los números por fecha');

-- el singular, también en tomar_mas
select pg_temp.crear('t', '{"cupo":4,"numeros_por_fecha":4,"medios":true,"mis_numeros":2}');
select pg_temp.entra(2, 't', 1);
select throws_ok($$ select public.tomar_mas(pg_temp.san('t'), 2) $$, 'P0001', 'Solo queda 1 número', 'tomar_mas: queda 1');
select pg_temp.entra(3, 't', 0.5);
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.tomar_mas(pg_temp.san('t'), 1) $$, 'P0001', 'Solo queda ½ número', 'tomar_mas: queda ½');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('t'), 2) $$, 'P0001', 'Solo queda ½ número', 'cambiar_mis_numeros: queda ½');

-- después de la rifa no se cambia, ni para subir ni para bajar
select pg_temp.crear('s', '{"cupo":6,"numeros_por_fecha":3,"mis_numeros":3}');
select pg_temp.entra(2, 's', 2);
select pg_temp.entra(3, 's', 1);
select pg_temp.como(pg_temp.p(6));
select is((public.sortear_reparto(pg_temp.san('s')) ->> 'ok')::boolean, true, 'Se hace la rifa');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('s'), 1) $$, 'P0001', 'Tu fecha ya está puesta: pídeselo a quien organiza.', 'Después de la rifa quien organiza no baja');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('s'), 3) $$, 'P0001', 'Tu fecha ya está puesta: pídeselo a quien organiza.', 'Después de la rifa un miembro no sube');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('s'), 1) $$, 'P0001', 'Tu fecha ya está puesta: pídeselo a quien organiza.', 'ni baja');

select pg_temp.crear('i', '{"cupo":4,"modalidad":"igual"}');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('i'), 2) $$, 'P0001', 'En este san todos llevan lo mismo.', 'En un san igual no se cambia');
select pg_temp.como(pg_temp.p(1));
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('conta'), 4) $$, 'P0001', 'Tu fecha ya está puesta: pídeselo a quien organiza.', 'Con la fecha puesta no');
select lives_ok($$ select public.cambiar_mis_numeros(pg_temp.san('conta'), 5) $$, 'La misma cantidad, tampoco es error ahí');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('oficina'), 2) $$, 'P0001', 'El san ya empezó.', 'Ya empezado no');

-- =====================================================================
-- B. editar_san: quién, cuándo y qué
-- =====================================================================
-- 12 números, 3 por fecha: 4 fechas. Marisol 1, Darío 2, Junior 1, Ana Lucía 1 (invitada con cuenta), Rosa 1 (sin la app)
select pg_temp.crear('e', '{"nombre":"San del barrio","cupo":12,"numeros_por_fecha":3}');
select pg_temp.entra(2, 'e', 2);
select pg_temp.entra(3, 'e', 1);
select throws_ok($$ select pg_temp.editar('e', '{"cuota":1200}') $$, 'P0001', 'Solo quien organiza cambia el san', 'Un miembro no edita');
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ select pg_temp.editar('e', '{"nombre":"Intruso"}') $$, 'P0001', 'Solo quien organiza cambia el san', 'Alguien de fuera tampoco');
select pg_temp.como(pg_temp.p(1));
select throws_ok($$ select pg_temp.editar('oficina', '{"nombre":"Otro"}') $$, 'P0001', 'El san ya empezó.', 'Ya empezado no se edita');
select pg_temp.como(pg_temp.p(6));
select public.invitar(pg_temp.san('e'), 'Ana Lucía Mejía', '809-555-0004', 1);
select public.invitar(pg_temp.san('e'), 'Rosa Inventada', null, 1, true);
select pg_temp.borrar_avisos();
select throws_ok($$ select pg_temp.editar('e', '{}') $$, 'P0001', 'No hay nada que cambiar.', 'Vacío');
select throws_ok($$ select pg_temp.editar('e', null) $$, 'P0001', 'No hay nada que cambiar.', 'Nulo');
select throws_ok($$ select pg_temp.editar('e', '[1]') $$, 'P0001', 'Revisa los datos del san', 'No es un objeto');
select throws_ok(format('select pg_temp.editar(%L, %L)', 'e', jsonb_build_object('nombre', 'Otro', k, true)), 'P0001',
    'Eso no se puede cambiar en un san ya creado.', 'No se edita: ' || k)
  from unnest(array['modalidad', 'medios', 'entran_solos', 'orden', 'migrar', 'fechas', 'ganancia', 'mis_numeros', 'inventada']) k;
select throws_ok(format('select pg_temp.editar(%L, %L)', 'e', t.j), 'P0001', t.msg, t.j || ' → ' || t.msg)
  from (values
    ('{"cuota":"mucho"}', 'Revisa los datos del san'),
    ('{"nombre":"   "}', 'Ponle un nombre al san (hasta 60 letras)'),
    ('{"nombre":null}', 'Ponle un nombre al san (hasta 60 letras)'),
    ('{"nombre":"' || repeat('x', 61) || '","cuota":1100}', 'Ponle un nombre al san (hasta 60 letras)'),
    ('{"cuota":0}', 'La cuota tiene que ser mayor que cero'),
    ('{"cupo":1}', 'Un san puede tener de 2 a 100 números'),
    ('{"cupo":101}', 'Un san puede tener de 2 a 100 números'),
    ('{"cupo":10}', 'El cupo tiene que ser múltiplo de los números por fecha'),
    ('{"numeros_por_fecha":0}', 'El cupo tiene que ser múltiplo de los números por fecha'),
    ('{"primer_pago":null}', 'Falta la fecha del primer pago'),
    ('{"dias":[]}', 'Faltan los días de pago'),
    ('{"dias":[8]}', 'Los días de pago no son válidos'),
    ('{"frecuencia":"quincenal","dias":[1]}', 'Un san quincenal necesita dos días del mes'),
    ('{"frecuencia":null}', 'Revisa los datos del san'),
    ('{"frecuencia":"a_medida"}', 'Eso no se puede cambiar en un san ya creado.'),
    ('{"tope_por_persona":0}', 'El tope tiene que ser mayor que cero'),
    ('{"tope_por_persona":2.5}', 'El tope va de medio o enteros: ½, 1, 2, 3…'),
    ('{"tope_por_persona":0.5}', 'El tope de medio número solo vale en un san con medios'),
    ('{"tope_personas":1}', 'El tope de personas va de 2 a 12'),
    ('{"tope_personas":13}', 'El tope de personas va de 2 a 12'),
    ('{"ganancia_pct":11}', 'La comisión va de 0 % a 10 %'),
    ('{"cupo":3}', 'Ya hay 6 números tomados: el san no puede tener menos.'),
    ('{"tope_por_persona":1}', 'Alguien ya lleva 2 números: el máximo no puede ser menor.'),
    ('{"tope_personas":4}', 'Ya hay 5 personas: el tope no puede ser menor'),
    ('{"numeros_por_fecha":1}', 'Con esos cambios el san ya no cuadra con los números que ya tomaron.')
  ) as t(j, msg);
select is(pg_temp.avisos('san_cambiado'), 0, 'Lo que se niega no avisa');
select throws_ok($$ select pg_temp.editar('h', '{"cuota":1001}') $$, 'P0001', 'Con medio número, lo que paga cada número tiene que ser par', 'Con medios, la cuota sigue siendo par');
select throws_ok($$ select pg_temp.editar('h', '{"tope_por_persona":0.5,"cupo":1}') $$, 'P0001', 'Un san puede tener de 2 a 100 números', 'Con medios también se revisa el cupo');
select lives_ok($$ select public.cambiar_mis_numeros(pg_temp.san('h'), 1) $$, 'Vuelve a 1 en el san con medios');
select throws_ok($$ select pg_temp.editar('h', '{"tope_por_persona":0.5}') $$, 'P0001', 'Alguien ya lleva 1 número: el máximo no puede ser menor.', 'En singular');
-- 3 + 3 + 2 son 8, pero no caben enteros en dos fechas de 4
select pg_temp.crear('q', '{"cupo":12,"numeros_por_fecha":4,"mis_numeros":3}');
select pg_temp.entra(2, 'q', 3);
select pg_temp.entra(3, 'q', 2);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select pg_temp.editar('q', '{"cupo":8}') $$, 'P0001', 'Con esos cambios el san ya no cuadra con los números que ya tomaron.', 'Suman justo pero no cuadran');

-- =====================================================================
-- B. Lo que se guarda y los avisos
-- =====================================================================
select is(pg_temp.editar('e', '{"nombre":"  San de la esquina "}'), '{"avisados":0}'::jsonb, 'Solo el nombre: no avisa');
select is(pg_temp.col('e', 'nombre'), 'San de la esquina', 'Nombre guardado');
select is(pg_temp.editar('e', '{"nombre":"San del barrio","tope_por_persona":2,"tope_personas":8,"pide_fecha":true}'), '{"avisados":0}'::jsonb, 'Topes y fecha preferida: no avisa');
select is(array[pg_temp.col('e', 'tope_por_persona'), pg_temp.col('e', 'tope_personas'), pg_temp.col('e', 'pide_fecha')], array['2.0', '8', 'true'], 'y se guardan');
select is(pg_temp.editar('e', '{"tope_por_persona":null,"tope_personas":null,"pide_fecha":false}'), '{"avisados":0}'::jsonb, 'Nulo quita los topes');
select is(array[pg_temp.col('e', 'tope_por_persona'), pg_temp.col('e', 'tope_personas'), pg_temp.col('e', 'pide_fecha')], array[null, null, 'false'], 'y quedan sin tope');
select is(pg_temp.editar('e', '{"cuota":1000}'), '{"avisados":0}'::jsonb, 'Mandar lo mismo no avisa');
select is(pg_temp.avisos('san_cambiado'), 0, 'Nadie recibió nada');
select is(pg_temp.editar('e', '{"cuota":1200}'), '{"avisados":3}'::jsonb, 'La cuota avisa a los 3 con cuenta (también a la invitada)');
select is(pg_temp.txt(n, 'san_cambiado', 'e'),
  'Marisol C. cambió San del barrio: la cuota pasó de RD$1,000 a RD$1,200. Si no estás de acuerdo, puedes salir del san.', 'Aviso con un cambio, persona ' || n)
  from generate_series(2, 4) n;
select is(pg_temp.txt(6, 'san_cambiado', 'e'), null, 'Quien organiza no se avisa');
reset role;
select is((select datos from public.notificaciones where tipo = 'san_cambiado' and persona_id = pg_temp.p(2)), jsonb_build_object('san_id', pg_temp.san('e')), 'datos: san_id');
select pg_temp.borrar_avisos();
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.editar('e', '{"cuota":1000,"frecuencia":"mensual","dias":[30],"primer_pago":"2027-01-30","cupo":15,"ganancia_pct":5,"pago_via":"organizadora"}'),
  '{"avisados":3}'::jsonb, 'Varios cambios, un aviso a cada quien');
select is(pg_temp.txt(2, 'san_cambiado', 'e'),
  'Marisol C. cambió San del barrio: la cuota pasó de RD$1,200 a RD$1,000; ahora se paga mensual; el primer pago es el 30 de enero; ahora son 15 números; ahora dura 5 fechas; la comisión pasó a 5 %; ahora se le paga a quien organiza. Si no estás de acuerdo, puedes salir del san.',
  'Las frases, en orden');
select is(array[pg_temp.col('e', 'cuota'), pg_temp.col('e', 'frecuencia'), pg_temp.col('e', 'dias'), pg_temp.col('e', 'primer_pago'), pg_temp.col('e', 'cupo'), pg_temp.col('e', 'ganancia_pct'), pg_temp.col('e', 'pago_via')],
  array['1000', 'mensual', '{30}', '2027-01-30', '15', '5', 'organizadora'], 'Todo guardado');
select pg_temp.borrar_avisos();
select pg_temp.editar('e', '{"dias":[28],"ganancia_pct":0,"pago_via":"directo"}');
select is(pg_temp.txt(3, 'san_cambiado', 'e'),
  'Marisol C. cambió San del barrio: cambió el día de pago; ya no hay comisión; ahora cada quien le paga directo a quien cobra. Si no estás de acuerdo, puedes salir del san.',
  'Las otras formas de las frases');
select pg_temp.borrar_avisos();
select pg_temp.editar('e', '{"nombre":"San nuevo","numeros_por_fecha":15,"frecuencia":"quincenal","dias":[15,30]}');
select is(pg_temp.txt(3, 'san_cambiado', 'e'),
  'Marisol C. cambió San nuevo: ahora se paga quincenal; ahora dura 1 fecha. Si no estás de acuerdo, puedes salir del san.', 'Con el nombre nuevo; una sola fecha');
select pg_temp.como(pg_temp.p(2));
select lives_ok($$ select public.salir_del_san(pg_temp.san('e')) $$, 'Quien no está de acuerdo puede salir');

-- cambiar la frecuencia pide los días
select pg_temp.crear('d', '{"cupo":4,"frecuencia":"mensual","dias":[3],"primer_pago":"2027-02-03"}');
select pg_temp.entra(2, 'd', 1);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select pg_temp.editar('d', '{"frecuencia":"semanal"}') $$, 'P0001', 'Faltan los días de pago', 'De mensual a semanal sin días no');
select is(pg_temp.editar('d', '{"frecuencia":"mensual"}'), '{"avisados":0}'::jsonb, 'La misma frecuencia sin días no cambia nada');
select is(pg_temp.editar('d', '{"frecuencia":"semanal","dias":[3]}'), '{"avisados":1}'::jsonb, 'Con los días sí');
select is(pg_temp.txt(2, 'san_cambiado', 'd'),
  'Marisol C. cambió d: ahora se paga semanal. Si no estás de acuerdo, puedes salir del san.', 'y el aviso lo dice');
select throws_ok($$ select public.editar_san('b0000000-0000-4000-8000-0000000000ff', '{"cuota":1}') $$, 'P0001', 'Solo quien organiza cambia el san', 'Un san que no existe');

-- san igual para todos
select pg_temp.entra(n, 'i', 1) from generate_series(2, 3) n;
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select pg_temp.editar('i', '{"cupo":2}') $$, 'P0001', 'Ya son 3 personas: el san no puede tener menos.', 'En un san igual se habla de personas');
select is(pg_temp.editar('i', '{"cupo":5,"pide_fecha":true}'), '{"avisados":2}'::jsonb, 'Agranda el san igual');
select is(pg_temp.txt(2, 'san_cambiado', 'i'),
  'Marisol C. cambió i: ahora son 5 personas; ahora dura 5 fechas. Si no estás de acuerdo, puedes salir del san.', 'y el aviso habla de personas');
select is(pg_temp.col('i', 'pide_fecha'), 'false', 'Un san igual nunca pregunta la fecha (como al crearlo)');

-- =====================================================================
-- B. Con las fechas ya repartidas
-- =====================================================================
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select pg_temp.editar('conta', '{"cuota":600}') $$, 'P0001', 'Ya se repartieron las fechas: solo puedes cambiar el nombre.', 'Con fechas puestas a mano, la cuota no');
select throws_ok($$ select pg_temp.editar('conta', '{"nombre":"Otro","tope_personas":null}') $$, 'P0001', 'Ya se repartieron las fechas: solo puedes cambiar el nombre.', 'ni otra cosa junto al nombre');
select is(pg_temp.editar('conta', '{"nombre":"San de los números"}'), '{"avisados":0}'::jsonb, 'El nombre sí');
select is(array[pg_temp.col('conta', 'nombre'), pg_temp.col('conta', 'cuota')], array['San de los números', '500'], 'y lo demás queda igual');
select pg_temp.crear('r', '{"cupo":2}');
select pg_temp.entra(2, 'r', 1);
select pg_temp.como(pg_temp.p(6));
select public.sortear_reparto(pg_temp.san('r'));
select throws_ok($$ select pg_temp.editar('r', '{"cupo":3}') $$, 'P0001', 'Ya se repartieron las fechas: solo puedes cambiar el nombre.', 'Hecha la rifa, tampoco');
-- si se quitaron los turnos, se puede: las fechas viejas se borran y el sorteo de antes deja de valer
reset role;
delete from public.cobros c using public.fechas f where f.id = c.fecha_id and f.san_id = pg_temp.san('r');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.editar('r', '{"cupo":3}'), '{"avisados":1}'::jsonb, 'Sin turnos puestos vuelve a editarse');
reset role;
select is((select count(*)::int from public.fechas where san_id = pg_temp.san('r')), 0, 'Las fechas viejas se quitan');
select is((select detalle from public.movimientos_sorteo where san_id = pg_temp.san('r') and tipo = 'cupo'), '{"de":2,"a":3}'::jsonb, 'Queda anotado el cambio de cupo');
select isnt(pg_temp.col('r', 'cupo_cambiado'), null, 'y hay que sortear otra vez');

-- =====================================================================
-- B. La fecha preferida
-- =====================================================================
select pg_temp.crear('f', '{"cupo":12,"numeros_por_fecha":3,"pide_fecha":true}');
select public.decir_fecha(pg_temp.san('f'), 1::smallint);
select pg_temp.entra(2, 'f', 1);
select public.decir_fecha(pg_temp.san('f'), 2::smallint);
select public.cambiar_mis_numeros(pg_temp.san('f'), 2);
select is(pg_temp.pide('f', 2), 2, 'Cambiar mis números no toca la fecha preferida');
select pg_temp.entra(3, 'f', 1);
select public.decir_fecha(pg_temp.san('f'), 4::smallint);
select pg_temp.como(pg_temp.p(6));
select pg_temp.editar('f', '{"cuota":1100}');
select is(array[pg_temp.pide('f', 6), pg_temp.pide('f', 2), pg_temp.pide('f', 3)], array[1, 2, 4], 'La cuota no toca las preferencias');
select pg_temp.editar('f', '{"cupo":9}');
select is(array[pg_temp.pide('f', 6), pg_temp.pide('f', 2), pg_temp.pide('f', 3)], array[1, 2, null], 'La cuarta fecha ya no existe: se borra');
select pg_temp.editar('f', '{"primer_pago":"2027-06-14"}');
select is(array[pg_temp.pide('f', 6), pg_temp.pide('f', 2), pg_temp.pide('f', 3)], array[null, 1, null], 'El 7 de junio ya no está; el 14 ahora es la primera');

-- =====================================================================
-- B. Un san con las fechas a la medida
-- =====================================================================
select pg_temp.crear('m', '{"cupo":3,"frecuencia":"a_medida","fechas":["2027-02-01","2027-02-20","2027-04-05"]}');
select is(pg_temp.editar('m', '{"cuota":700}'), '{"avisados":0}'::jsonb, 'La cuota se cambia');
select is((select count(*)::int from public.fechas where san_id = pg_temp.san('m')), 3, 'y sus fechas se quedan');
select throws_ok($$ select pg_temp.editar('m', '{"cupo":4}') $$, 'P0001', 'Con 4 números y 1 por fecha hacen falta 4 fechas.', 'El cupo tiene que cuadrar con sus fechas');
select throws_ok($$ select pg_temp.editar('m', '{"primer_pago":"2027-03-01"}') $$, 'P0001', 'Este san tiene las fechas a la medida: se ponen a mano.', 'El primer pago sale de sus fechas');
select lives_ok($$ select pg_temp.editar('m', '{"frecuencia":"semanal","dias":[1],"primer_pago":"2027-03-01","cupo":4}') $$, 'Puede pasar a una frecuencia normal');
select is((select count(*)::int from public.fechas where san_id = pg_temp.san('m')), 0, 'y ya no guarda las de a la medida');

-- =====================================================================
-- crear_san sigue igual (mismos mensajes, en el mismo orden)
-- =====================================================================
select throws_ok(format('select pg_temp.crear(%L, %L)', 'z', t.j), 'P0001', t.msg, 'crear_san: ' || t.msg)
  from (values
    ('{"cupo":4,"mis_numeros":5,"ganancia_pct":11}', 'Tus números no valen para este san'),
    ('{"cupo":4,"ganancia_pct":11}', 'La comisión va de 0 % a 10 %'),
    ('{"cupo":4,"mis_numeros":1.5}', 'Los números van de medio o enteros: ½, 1, 2, 3…'),
    ('{"cupo":4,"migrar":true,"cuota":0}', 'Un san que se migra lleva el orden a mano.'),
    ('{"cupo":4,"frecuencia":"a_medida"}', 'Con 4 números y 1 por fecha hacen falta 4 fechas.'),
    ('{"cupo":2,"frecuencia":"a_medida","fechas":["2020-01-01","2027-01-01"]}', 'La primera fecha ya pasó.'),
    ('{"cupo":2,"frecuencia":"a_medida","fechas":["2027-01-02","2027-01-01"]}', 'Las fechas tienen que ir en orden y sin repetirse.'),
    ('{"cupo":2,"frecuencia":"a_medida","orden":"rifa_cada_entrega"}', 'Este san tiene las fechas a la medida: se ponen a mano.')
  ) as t(j, msg);

-- =====================================================================
-- Permisos
-- =====================================================================
select throws_ok($$ select public.revisar_san('x', 'igual', 'semanal', '{1}', 1, 2, 1, null, false, 'a_mano', '2027-01-01', null, 0::smallint) $$, '42501', null, 'revisar_san es interna');
select throws_ok($$ select public.solo_quedan(1) $$, '42501', null, 'solo_quedan es interna');
select pg_temp.como(null);
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('a'), 1) $$, '42501', null, 'Sin sesión no se cambian los números');
select throws_ok($$ select public.editar_san(pg_temp.san('a'), '{"cuota":1}') $$, '42501', null, 'Sin sesión no se edita');

select * from finish();
rollback;
