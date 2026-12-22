begin;
create extension if not exists pgtap with schema extensions;
select plan(69);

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

-- =====================================================================
-- 1 y 2. Columnas y crear_san
-- =====================================================================
select has_column('public', 'sanes', 'pide_fecha', 'sanes.pide_fecha');
select has_column('public', 'miembros', 'fecha_pref', 'miembros.fecha_pref');
select pg_temp.crear('c1', '{"cupo":8,"numeros_por_fecha":4,"pide_fecha":true}');
select pg_temp.crear('c2', '{"cupo":4,"modalidad":"igual","pide_fecha":true}');
select pg_temp.crear('c3', '{"cupo":8,"numeros_por_fecha":4,"orden":"a_mano","pide_fecha":true}');
reset role;
select is((select pide_fecha from public.sanes where id = pg_temp.san('c1')), true, 'Por números y con sorteo: pregunta la fecha');
select is((select pide_fecha from public.sanes where id = pg_temp.san('c2')), false, 'Cuota igual: no pregunta');
select is((select pide_fecha from public.sanes where id = pg_temp.san('c3')), false, 'A mano: no pregunta');
select is(public.dia_largo('2027-01-12'), '12 de enero', 'dia_largo');

-- =====================================================================
-- 3. cabe
-- =====================================================================
select is(public.cabe('{3,3}', '{4,4}'), true, 'Cada grupo en su fecha');
select is(public.cabe('{3,3,2}', '{4,4}'), false, 'Suman justo pero no caben enteros');
select is(public.cabe('{3,3}', '{2,4}'), false, 'No caben en 2 y 4');
select is(public.cabe('{2,3,3,3,4,5}', '{10,10}'), true, '5+3+2 y 4+3+3');
select is(public.cabe('{}', '{}'), true, 'Sin grupos, cabe');
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.cabe('{1}', '{1}') $$, '42501', null, 'cabe es interna');
select throws_ok($$ select public.cabe_en_san(pg_temp.san('c1'), 1) $$, '42501', null, 'cabe_en_san es interna');
select throws_ok($$ select public.repartir_grupos('x', '[]', '[]') $$, '42501', null, 'repartir_grupos es interna');
select throws_ok($$ select public.repartir_con_pedidos('x', '[]', '[]') $$, '42501', null, 'repartir_con_pedidos es interna');

-- =====================================================================
-- 4, 5 y 6. Entrar y las cantidades que se ofrecen
-- =====================================================================
select pg_temp.crear('k', '{"cupo":8,"numeros_por_fecha":4,"tope_por_persona":4,"mis_numeros":3}');
select pg_temp.entra(2, 'k', 3);
select pg_temp.como(null);
select is(public.fechas_para_pedir(pg_temp.clave('k')), '{"pide_fecha":false,"libres":2,"opciones":[1],"fechas":[]}'::jsonb,
  'Sin sesión: quedan 2, pero solo 1 deja cuadrar');
select is(public.fechas_para_pedir('NADA-NADA'), null, 'Una clave que no existe da null');
select throws_ok($$ select public.decir_fecha(pg_temp.san('k')) $$, '42501', null, 'Sin sesión no se dice la fecha');
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.unirse_con_clave(pg_temp.clave('k'), 2) $$, 'P0001', 'Con 2 el san ya no cuadra. Elige otra cantidad.',
  'No entra con una cantidad que descuadra');
select lives_ok($$ select public.unirse_con_clave(pg_temp.clave('k'), 1) $$, 'Con 1 sí entra');
select throws_ok($$ select public.decir_fecha(pg_temp.san('k'), 1::smallint) $$, 'P0001', 'Este san no pregunta la fecha.', 'No pregunta la fecha');
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ select public.decir_fecha(pg_temp.san('k'), 1::smallint) $$, 'P0001', 'No eres miembro de este san', 'Alguien de fuera no dice fecha');
select is(public.mi_sorteo(pg_temp.san('k')), null, 'Ni tiene resultado');

-- =====================================================================
-- 7 y 8. Fechas pedidas: 6 piden la segunda y caben 3
-- =====================================================================
select pg_temp.crear('f', '{"cupo":12,"numeros_por_fecha":3,"tope_por_persona":3,"mis_numeros":1,"pide_fecha":true}');
select pg_temp.entra(n, 'f', 1) from generate_series(1, 5) n;
select is(public.fechas_para_pedir(pg_temp.clave('f')) -> 'opciones', '[1,2,3]'::jsonb, 'Todas las cantidades caben todavía');
select pg_temp.como(pg_temp.p(6));
select public.invitar(pg_temp.san('f'), 'Rosa Inventada', null, 3, true);
select public.invitar(pg_temp.san('f'), 'Pablo Inventado', null, 3, true);
select throws_ok($$ select public.decir_fecha(pg_temp.san('f'), 5::smallint) $$, 'P0001', 'Esa fecha no es de este san.', 'Solo hay 4 fechas');
select throws_ok($$ select public.decir_fecha(pg_temp.san('f'), 0::smallint) $$, 'P0001', 'Esa fecha no es de este san.', 'La fecha 0 no existe');
select public.decir_fecha(pg_temp.san('f'), 2::smallint);
select public.decir_fecha(pg_temp.san('f'));
reset role;
select is((select fecha_pref from public.miembros where san_id = pg_temp.san('f') and persona_id = pg_temp.p(6)), null, 'Nulo borra la preferencia');
do $$
declare n int;
begin
  for n in 1 .. 6 loop
    perform pg_temp.como(pg_temp.p(n));
    perform public.decir_fecha(pg_temp.san('f'), 2::smallint);
  end loop;
end $$;
select pg_temp.como(null);
select is(public.fechas_para_pedir(pg_temp.clave('f')) -> 'fechas',
  '[{"n":1,"fecha":"2027-06-07","pedidas":0},{"n":2,"fecha":"2027-06-14","pedidas":6},{"n":3,"fecha":"2027-06-21","pedidas":0},{"n":4,"fecha":"2027-06-28","pedidas":0}]'::jsonb,
  'Las fechas con cuántas personas pidieron cada una');
select pg_temp.como(pg_temp.p(6));
select set_config('t.rf', public.sortear_reparto(pg_temp.san('f'))::text, true);
select is((current_setting('t.rf')::jsonb ->> 'ok')::boolean, true, 'Se sortea con pedidos');
select is((select count(*)::int from jsonb_array_elements(current_setting('t.rf')::jsonb -> 'resultado') x where (x ->> 'salio')::boolean), 3, 'Salen 3');
select is((select count(*)::int from jsonb_array_elements(current_setting('t.rf')::jsonb -> 'resultado') x
            where (x ->> 'pidio')::int = 2 and (x ->> 'pidieron')::int = 6 and (x ->> 'cabian')::int = 3), 6, 'A los 6 se les dice: pidieron 6, cabían 3');
select is((select count(*)::int from jsonb_array_elements(current_setting('t.rf')::jsonb -> 'resultado') x where not x ? 'pidio'), 2, 'Quien no pidió no lleva esas claves');
reset role;
select is((select array_agg(s order by n) from (select f.n, sum(c.numeros)::int s from public.fechas f join public.cobros c on c.fecha_id = f.id
            where f.san_id = pg_temp.san('f') group by f.n) z), array[3, 3, 3, 3], 'Cada fecha queda cuadrada');
select pg_temp.como(pg_temp.p(2));
select is(public.mi_sorteo(pg_temp.san('f')) - '{n,fecha,salio}'::text[], '{"numeros":1,"pidio_fecha":"2027-06-14","pidieron":6,"cabian":3}'::jsonb,
  'mi_sorteo cuenta lo que pasó con mi pedido');
select is((public.mi_sorteo(pg_temp.san('f')) ->> 'salio')::boolean, public.mi_sorteo(pg_temp.san('f')) ->> 'fecha' = '2027-06-14', 'salio coincide con mi fecha');
select is((public.repetir_sorteo(pg_temp.san('f')) ->> 'reproduce')::boolean, true, 'El sorteo con pedidos se puede rehacer');
select pg_temp.como(pg_temp.p(6));
select public.decir_fecha(pg_temp.san('f'), 3::smallint);
select throws_ok($$ select public.sortear_reparto(pg_temp.san('f')) $$, 'P0001', 'Este san ya se sorteó con esta lista.',
  'Cambiar la preferencia no permite repetir el sorteo');
select lives_ok($$ select public.activar_san(pg_temp.san('f')) $$, 'Se empieza el san');
select throws_ok($$ select public.decir_fecha(pg_temp.san('f'), 1::smallint) $$, 'P0001', 'El san ya empezó.', 'Ya empezado no se pide fecha');
select is(public.fechas_para_pedir(pg_temp.clave('f')), null, 'Ni se preguntan las fechas');

-- El reparto con pedidos: se suelta un pedido si con él los demás no caben
reset role;
select set_config('t.g', '[{"miembro":"d0000000-0000-4000-8000-000000000001","nombre":"A","numeros":2,"pide":1},
  {"miembro":"d0000000-0000-4000-8000-000000000002","nombre":"B","numeros":2,"pide":2},
  {"miembro":"d0000000-0000-4000-8000-000000000003","nombre":"C","numeros":4}]', true);
select set_config('t.rp', public.repartir_con_pedidos('semilla', current_setting('t.g')::jsonb, '[{"n":1,"cap":4},{"n":2,"cap":4}]')::text, true);
select is((current_setting('t.rp')::jsonb ->> 'ok')::boolean, true, 'Soltando un pedido sí hay reparto');
select is((select count(*)::int from jsonb_array_elements(current_setting('t.rp')::jsonb -> 'pedidos') x where (x ->> 'salio')::boolean), 1, 'Sale solo uno de los dos');
select is(public.repartir_con_pedidos('semilla', current_setting('t.g')::jsonb, '[{"n":1,"cap":4},{"n":2,"cap":4}]'),
  current_setting('t.rp')::jsonb, 'La misma semilla da lo mismo');
select is(public.repartir_con_pedidos('semilla', '[{"miembro":"d0000000-0000-4000-8000-000000000001","nombre":"A","numeros":3,"pide":1},
  {"miembro":"d0000000-0000-4000-8000-000000000002","nombre":"B","numeros":3}]', '[{"n":1,"cap":2},{"n":2,"cap":4}]') - '{libres,miembro,no_cabe}'::text[],
  '{"ok":false,"tope_de_pasos":false,"pedidos":[]}'::jsonb, 'Sin reparto posible lo dice');

-- =====================================================================
-- 9. No cuadra: el mensaje
-- =====================================================================
select pg_temp.crear('u', '{"cupo":8,"numeros_por_fecha":4,"tope_por_persona":4,"mis_numeros":2}');
select public.armar_san(pg_temp.san('u'), '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"}]',
  '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2,"pedido":true}]},
    {"nombre":"Rosa Inventada","sin_app":true,"numeros":3,"cobros":[]},
    {"nombre":"Pablo Inventado","sin_app":true,"numeros":3,"cobros":[]}]');
select set_config('t.ru', public.sortear_reparto(pg_temp.san('u'))::text, true);
select matches(current_setting('t.ru')::jsonb ->> 'mensaje',
  '^No cuadra todavía: a (Rosa Inventada|Pablo Inventado) le tocan 3 números juntos y no queda una fecha con ese espacio\. Cámbiale la cantidad a alguien o ponle la fecha a mano\.$',
  'Dice a quién y qué hacer');
select is((current_setting('t.ru')::jsonb ? 'no_cabe') and (current_setting('t.ru')::jsonb ? 'libres'), true, 'Se mantienen no_cabe y libres');

-- =====================================================================
-- 10. El aviso después de la rifa (todos con turno fijo: fechas conocidas)
-- =====================================================================
create function pg_temp.fijos(k text, p_gente jsonb) returns void language plpgsql as $f$
declare n int;
begin
  perform pg_temp.crear(k, '{"cupo":6,"numeros_por_fecha":2,"tope_por_persona":2,"mis_numeros":2}');
  perform public.armar_san(pg_temp.san(k), '[{"n":1,"fecha":"2027-01-12"},{"n":2,"fecha":"2027-01-28"},{"n":3,"fecha":"2027-03-12"}]', p_gente);
  for n in 2 .. 4 loop
    perform pg_temp.como(pg_temp.p(n));
    perform public.responder_invitacion(m.id, true) from public.miembros m where m.san_id = pg_temp.san(k) and m.persona_id = pg_temp.p(n);
  end loop;
  perform pg_temp.como(pg_temp.p(6));
  perform public.sortear_reparto(pg_temp.san(k));
end $f$;

select pg_temp.fijos('w', '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2,"pedido":true}]},
  {"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":2,"cobros":[{"n":2,"numeros":2,"pedido":true}]},
  {"nombre":"Junior Prueba","telefono":"809-555-0003","numeros":2,"cobros":[{"n":3,"numeros":2,"pedido":true}]}]');
select is(pg_temp.txt(6, 'tu_fecha', 'w'),
  'Ya se hizo la rifa de w: te toca el 12 de enero. · Puedes cambiar con Darío P. (28 de enero) o con Junior P. (12 de marzo), que llevan los mismos números que tú.',
  'Con dos candidatos');
select is(public.mi_sorteo(pg_temp.san('w')), null, 'Con turno fijo no hay resultado de sorteo');

select pg_temp.como(pg_temp.p(6));
select public.guardar_reparto(pg_temp.san('w'), jsonb_build_array(
  jsonb_build_object('n', 1, 'fecha', '2027-01-12', 'cobros', jsonb_build_array(jsonb_build_object('miembro', (select id from public.miembros where san_id = pg_temp.san('w') and rol = 'organizadora'), 'numeros', 2, 'via', 'directo', 'pedido', true))),
  jsonb_build_object('n', 2, 'fecha', '2027-01-28', 'cobros', jsonb_build_array(jsonb_build_object('miembro', pg_temp.mid('w', 'Junior Prueba'), 'numeros', 2, 'via', 'directo', 'pedido', true))),
  jsonb_build_object('n', 3, 'fecha', '2027-03-12', 'cobros', jsonb_build_array(jsonb_build_object('miembro', pg_temp.mid('w', 'Darío Prueba'), 'numeros', 2, 'via', 'directo', 'pedido', true)))));
select public.sortear_reparto(pg_temp.san('w'));
select is(pg_temp.txt(6, 'tu_fecha', 'w'),
  'Ya se hizo la rifa de w: te toca el 12 de enero. · Puedes cambiar con Junior P. (28 de enero) o con Darío P. (12 de marzo), que llevan los mismos números que tú.',
  'Al repetir la rifa queda un solo aviso, el nuevo');
reset role;
select is((select datos ->> 'fecha_id' from public.notificaciones where persona_id = pg_temp.p(6) and tipo = 'tu_fecha' and datos ->> 'san_id' = pg_temp.san('w')::text),
  (select id::text from public.fechas where san_id = pg_temp.san('w') and n = 1), 'El aviso lleva la fecha');

select pg_temp.fijos('v', '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2,"pedido":true}]},
  {"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":2,"cobros":[{"n":2,"numeros":2,"pedido":true}]},
  {"nombre":"Junior Prueba","telefono":"809-555-0003","numeros":1,"cobros":[{"n":3,"numeros":1,"pedido":true}]},
  {"nombre":"Ana Prueba","telefono":"809-555-0004","numeros":1,"cobros":[{"n":3,"numeros":1,"pedido":true}]}]');
select is(pg_temp.txt(6, 'tu_fecha', 'v'),
  'Ya se hizo la rifa de v: te toca el 12 de enero. · Puedes cambiar con Darío P. (28 de enero), que lleva los mismos números que tú.',
  'Con un solo candidato');
select is(pg_temp.txt(3, 'tu_fecha', 'v'), 'Ya se hizo la rifa de v: te toca el 12 de marzo. · Toca para ver tu fecha.', 'Sin candidatos');

-- =====================================================================
-- 12. Los números que sobran
-- =====================================================================
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.tomar_mas(pg_temp.san('w'), 1) $$, 'P0001', 'Tu fecha ya está puesta: pídeselo a quien organiza.', 'Con turno fijo no se toma más');

select pg_temp.crear('l', '{"cupo":8,"numeros_por_fecha":4,"tope_por_persona":4,"mis_numeros":3}');
select pg_temp.entra(2, 'l', 1);
select throws_ok($$ select public.ofrecer_libres(pg_temp.san('l')) $$, 'P0001', 'Solo quien organiza ofrece los números libres', 'Solo quien organiza ofrece');
select pg_temp.como(pg_temp.p(6));
select is(public.ofrecer_libres(pg_temp.san('l')), 1, 'Avisa a 1 (no a quien organiza)');
select is(public.ofrecer_libres(pg_temp.san('l')), 1, 'Se puede repetir');
select is(pg_temp.txt(2, 'numeros_libres', 'l'), 'Quedan 4 números libres en l. · ¿Los quieres? Toca para tomar más.', 'Un solo aviso');
select pg_temp.entra(3, 'l', 2);
select throws_ok($$ select public.tomar_mas(pg_temp.san('l'), 3) $$, 'P0001', 'Solo quedan 2 números', 'No más de lo que queda');
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.tomar_mas(pg_temp.san('l'), 2) $$, 'P0001', 'Pasa el tope de 4 por persona', 'Ni sobre el tope');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.tomar_mas(pg_temp.san('l'), 2) $$, 'P0001', 'Con 2 el san ya no cuadra. Elige otra cantidad.', 'Ni descuadrando');
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ select public.tomar_mas(pg_temp.san('l'), 1) $$, 'P0001', 'No eres miembro de este san', 'Alguien de fuera no');
select pg_temp.como(pg_temp.p(3));
select lives_ok($$ select public.tomar_mas(pg_temp.san('l'), 2) $$, 'Toma 2 más');
reset role;
select is((select numeros::int from public.miembros where san_id = pg_temp.san('l') and persona_id = pg_temp.p(3)), 4, 'Ahora lleva 4');
select is(pg_temp.txt(6, 'tomo_mas', 'l'), 'Junior R. tomó 2 números más en l', 'Quien organiza se entera');
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.ofrecer_libres(pg_temp.san('l')) $$, 'P0001', 'No quedan números libres.', 'Sin libres no se ofrece');

-- =====================================================================
-- 13. El san real: 100 números, 10 fechas, 27 personas, nadie más de 5
-- =====================================================================
select pg_temp.crear('g', '{"cupo":100,"numeros_por_fecha":10,"tope_por_persona":5,"mis_numeros":5}');
select public.invitar(pg_temp.san('g'), 'Persona Inventada ' || t.i, null, t.q, true)
  from unnest(array[5,5,5,5,5,5,5,5,5,5,5, 4,4,4,4, 3,3,3,3, 2,2,2,2,2, 1,1]) with ordinality as t(q, i);
select set_config('t.rg', public.sortear_reparto(pg_temp.san('g'))::text, true);
select is((current_setting('t.rg')::jsonb ->> 'ok')::boolean, true, 'El san de 27 personas se sortea');
reset role;
select is((select count(*)::int || '/' || count(distinct c.miembro_id) from public.cobros c join public.fechas f on f.id = c.fecha_id
            where f.san_id = pg_temp.san('g')), '27/27', 'Cada persona, todos sus números el mismo día');
select is((select array_agg(s order by n) from (select f.n, sum(c.numeros)::int s from public.fechas f join public.cobros c on c.fecha_id = f.id
            where f.san_id = pg_temp.san('g') group by f.n) z), array_fill(10, array[10]), 'Las 10 fechas quedan en 10');
select pg_temp.como(pg_temp.p(6));
select is((public.repetir_sorteo(pg_temp.san('g')) ->> 'reproduce')::boolean, true, 'Y se puede rehacer desde su clave');

select * from finish();
rollback;
