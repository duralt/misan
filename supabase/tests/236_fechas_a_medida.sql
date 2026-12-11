begin;
create extension if not exists pgtap with schema extensions;
select plan(30);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
-- persona 1 = la organizadora de las pruebas (persona 6 del seed); 2..27 inventadas
create function pg_temp.u(k int) returns uuid language sql as $$
  select case when k = 1 then 'a0000000-0000-4000-8000-000000000006'::uuid else ('b0000000-0000-4000-8000-' || lpad(k::text, 12, '0'))::uuid end $$;
create function pg_temp.dia(k int) returns text language sql as $$ select (public.hoy_rd() + k)::text $$;
create function pg_temp.crear(p jsonb) returns uuid language sql as $$ select public.crear_san(p) $$;
create function pg_temp.pagina(p_nombre text, p_fechas jsonb, p_extra jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object('nombre', p_nombre, 'modalidad', 'por_numeros', 'frecuencia', 'a_medida', 'cuota', 1000, 'cupo', 4, 'numeros_por_fecha', 2,
                            'mis_numeros', 1, 'entran_solos', true, 'fechas', p_fechas) || p_extra $$;
create function pg_temp.sanes(s uuid) returns text language sql security definer as $$
  select orden::text || '|' || primer_pago::text || '|' || cardinality(dias) from public.sanes where id = s $$;
create function pg_temp.nfechas(s uuid) returns int language sql security definer as $$ select count(*)::int from public.fechas where san_id = s $$;
create function pg_temp.sin_cuadre(s uuid) returns int language sql security definer as $$ select count(*)::int from public.cuadre_calculo(s) where saldo <> 0 $$;
create function pg_temp.al_dia(s uuid, f int) returns int language sql security definer as $$
  select count(*)::int from public.estado_cuotas e where e.san_id = s and e.n = f and not e.al_dia $$;
create function pg_temp.calc(a date, f text, n int) returns date[] language sql security definer as $$ select public.calcular_fechas(a, f::public.frecuencia_san, array[extract(day from a)::int, 1]::smallint[], n) $$;
create function pg_temp.filas(s uuid) returns int language sql security definer as $$ select count(*)::int from public.estado_cuotas e where e.san_id = s $$;

-- Abril: 27 personas, 100 números, 10 fechas sueltas, 10 números por fecha, cada persona cobra todo en una fecha
create function pg_temp.abril(via text) returns uuid language plpgsql as $f$
declare
  g jsonb := '[[1,4,3,2],[4,4,2],[5,5],[4,1,1,4],[5,5],[5,5],[3,4,3],[5,5],[4,5,1],[5,5]]';
  saltos int[] := array[3, 10, 14, 30, 45, 59, 73, 90, 104, 118];
  v uuid; c text; k int := 0; i int; j int; fj jsonb := '[]'; gj jsonb := '[]'; fa jsonb := '[]'; cob jsonb; f1 uuid; r record; pid uuid; npaga int := 0;
begin
  perform pg_temp.como(pg_temp.u(1));
  for i in 1..10 loop fa := fa || to_jsonb(pg_temp.dia(saltos[i])); end loop;
  v := public.crear_san(jsonb_build_object('nombre', 'Abril ' || via, 'modalidad', 'por_numeros', 'frecuencia', 'a_medida', 'cuota', 1000, 'cupo', 100,
       'numeros_por_fecha', 10, 'mis_numeros', 1, 'entran_solos', true, 'pago_via', via, 'fechas', fa));
  select clave into c from public.sanes where id = v;
  for i in 0..9 loop
    for j in 0..jsonb_array_length(g -> i) - 1 loop
      k := k + 1;
      if k > 1 then perform pg_temp.como(pg_temp.u(k)); perform public.unirse_con_clave(c, (g -> i ->> j)::numeric); end if;
    end loop;
  end loop;
  perform pg_temp.como(pg_temp.u(1));
  k := 0;
  for i in 0..9 loop
    fj := fj || jsonb_build_object('n', i + 1, 'fecha', fa -> i);
    for j in 0..jsonb_array_length(g -> i) - 1 loop
      k := k + 1;
      cob := jsonb_build_array(jsonb_build_object('n', i + 1, 'numeros', (g -> i ->> j)::numeric));
      if k = 1 then gj := gj || jsonb_build_object('nombre', 'Yo', 'numeros', (g -> i ->> j)::numeric, 'yo', true, 'cobros', cob);
      else gj := gj || jsonb_build_object('miembro_id', (select m.id from public.miembros m where m.san_id = v and m.persona_id = pg_temp.u(k)), 'numeros', (g -> i ->> j)::numeric, 'cobros', cob);
      end if;
    end loop;
  end loop;
  perform public.armar_san(v, fj, gj);
  perform public.activar_san(v);
  -- la fecha 1 entera, pagada y confirmada
  select id into f1 from public.fechas where san_id = v and n = 1;
  for k in 1..27 loop
    perform pg_temp.como(pg_temp.u(k));
    for r in select * from public.mis_pagos_de_fecha(f1) loop
      pid := public.enviar_pago(f1, r.para_miembro_id, r.monto);
      perform pg_temp.como((select m.persona_id from public.miembros m where m.id = r.para_miembro_id));
      perform public.revisar_pago(pid, 'confirmado');
      perform pg_temp.como(pg_temp.u(k));
    end loop;
  end loop;
  perform pg_temp.como(pg_temp.u(1));
  return v;
end $f$;

reset role;
insert into auth.users (id, email, phone) select pg_temp.u(k), 'u' || k || '@misan.test', '+1809555' || lpad((1000 + k)::text, 4, '0') from generate_series(2, 27) k;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.u(1), 'sanes', 100), (pg_temp.u(1), 'personas', 1000);
select pg_temp.como(pg_temp.u(1));

-- crear: las reglas
select throws_ok(format($$ select pg_temp.crear(pg_temp.pagina('Pasado', %L::jsonb)) $$, jsonb_build_array((public.hoy_rd() - 1)::text, (public.hoy_rd() + 5)::text)),
  'P0001', 'La primera fecha ya pasó.', 'La primera fecha no puede ser pasada');
select throws_ok(format($$ select pg_temp.crear(pg_temp.pagina('Orden', %L::jsonb)) $$, jsonb_build_array((public.hoy_rd() + 9)::text, (public.hoy_rd() + 5)::text)),
  'P0001', 'Las fechas tienen que ir en orden y sin repetirse.', 'Fechas desordenadas');
select throws_ok(format($$ select pg_temp.crear(pg_temp.pagina('Repe', %L::jsonb)) $$, jsonb_build_array((public.hoy_rd() + 5)::text, (public.hoy_rd() + 5)::text)),
  'P0001', 'Las fechas tienen que ir en orden y sin repetirse.', 'Fechas repetidas');
select throws_ok(format($$ select pg_temp.crear(pg_temp.pagina('Pocas', %L::jsonb)) $$, jsonb_build_array((public.hoy_rd() + 5)::text)),
  'P0001', 'Con 4 números y 2 por fecha hacen falta 2 fechas.', 'Cantidad de fechas');
select throws_ok(format($$ select pg_temp.crear(pg_temp.pagina('SinFechas', %L::jsonb)) $$, '[]'),
  'P0001', 'Con 4 números y 2 por fecha hacen falta 2 fechas.', 'Sin fechas no se crea');
select throws_ok(format($$ select pg_temp.crear(pg_temp.pagina('Rifa', %L::jsonb, '{"orden":"rifa_cada_entrega"}')) $$, jsonb_build_array((public.hoy_rd() + 5)::text, (public.hoy_rd() + 9)::text)),
  'P0001', 'Este san tiene las fechas a la medida: se ponen a mano.', 'No admite rifa');
select set_config('t.m', pg_temp.crear(pg_temp.pagina('Medida', jsonb_build_array(pg_temp.dia(5), pg_temp.dia(9)), '{"dias":[3],"primer_pago":"2020-01-01","orden":"sorteo_app"}'))::text, true);
select is(pg_temp.nfechas(current_setting('t.m')::uuid), 2, 'crear_san guarda las fechas al nacer');
select is(pg_temp.sanes(current_setting('t.m')::uuid), 'a_mano|' || pg_temp.dia(5) || '|1', 'Orden a mano, primer_pago = primera fecha; dias y primer_pago que llegan se ignoran');
select is((select fechas from public.ver_invitacion((select clave from public.sanes where id = current_setting('t.m')::uuid))), array[(public.hoy_rd() + 5), (public.hoy_rd() + 9)],
  'ver_invitacion devuelve las fechas en orden');
select is((select frecuencia::text from public.ver_invitacion((select clave from public.sanes where id = current_setting('t.m')::uuid))), 'a_medida', 'ver_invitacion dice a_medida');

-- sorteo y orden
select throws_ok($$ select public.sortear_reparto(current_setting('t.m')::uuid) $$, 'P0001', 'Este san tiene las fechas a la medida: se ponen a mano.', 'No se sortea');
select throws_ok($$ select public.cambiar_orden(current_setting('t.m')::uuid, 'sorteo_app') $$, 'P0001', 'Este san tiene las fechas a la medida: se ponen a mano.', 'No se cambia a sorteo');
select throws_ok($$ select pg_temp.calc(current_date, 'a_medida', 3) $$, 'P0001', 'Este san tiene las fechas a la medida: se ponen a mano.', 'calcular_fechas no inventa fechas');

-- armar_san con las mismas reglas
select throws_ok($$ select public.armar_san(current_setting('t.m')::uuid, '[{"n":1,"fecha":"2099-01-01"}]'::jsonb, '[]'::jsonb) $$,
  'P0001', 'Con 4 números y 2 por fecha hacen falta 2 fechas.', 'armar_san: cantidad de fechas');
select throws_ok(format($$ select public.armar_san(current_setting('t.m')::uuid, %L::jsonb, '[]'::jsonb) $$,
  jsonb_build_array(jsonb_build_object('n', 1, 'fecha', public.hoy_rd() - 2), jsonb_build_object('n', 2, 'fecha', public.hoy_rd() + 9))),
  'P0001', 'La primera fecha ya pasó.', 'armar_san: primera fecha pasada');
select throws_ok(format($$ select public.armar_san(current_setting('t.m')::uuid, %L::jsonb, '[]'::jsonb) $$,
  jsonb_build_array(jsonb_build_object('n', 1, 'fecha', public.hoy_rd() + 9), jsonb_build_object('n', 2, 'fecha', public.hoy_rd() + 9))),
  'P0001', 'Las fechas tienen que ir en orden y sin repetirse.', 'armar_san: fechas repetidas');
select lives_ok(format($$ select public.armar_san(current_setting('t.m')::uuid, %L::jsonb, %L::jsonb) $$,
  jsonb_build_array(jsonb_build_object('n', 1, 'fecha', public.hoy_rd() + 6), jsonb_build_object('n', 2, 'fecha', public.hoy_rd() + 12)),
  jsonb_build_array(jsonb_build_object('nombre', 'Yo', 'numeros', 1, 'yo', true, 'cobros', '[{"n":1,"numeros":1}]'::jsonb),
                    jsonb_build_object('nombre', 'Otra Prueba', 'numeros', 3, 'cobros', '[{"n":1,"numeros":1},{"n":2,"numeros":2}]'::jsonb))),
  'armar_san con fechas nuevas válidas');
select is(pg_temp.sanes(current_setting('t.m')::uuid), 'a_mano|' || pg_temp.dia(6) || '|1', 'armar_san deja primer_pago en la primera fecha nueva');

-- los sanes de siempre no cambian
select set_config('t.s', public.crear_san(jsonb_build_object('nombre', 'Semanal', 'modalidad', 'igual', 'frecuencia', 'semanal', 'dias', jsonb_build_array(1), 'cuota', 1000,
  'cupo', 3, 'primer_pago', '2099-01-04', 'mis_numeros', 1))::text, true);
select is(pg_temp.nfechas(current_setting('t.s')::uuid), 0, 'Un san semanal sigue naciendo sin fechas');
select is((select fechas from public.ver_invitacion((select clave from public.sanes where id = current_setting('t.s')::uuid))), null, 'y ver_invitacion devuelve fechas nulas');
select is(pg_temp.calc('2099-01-04', 'semanal', 3), array['2099-01-04','2099-01-11','2099-01-18']::date[], 'calcular_fechas semanal igual');
select is(pg_temp.calc('2099-01-17', 'mensual', 3), array['2099-01-17','2099-02-17','2099-03-17']::date[], 'calcular_fechas mensual igual');

-- Abril completo, con pago directo y por quien organiza
select set_config('t.ad', pg_temp.abril('directo')::text, true);
select is((select estado::text from public.sanes where id = current_setting('t.ad')::uuid), 'activo', 'Abril (pago directo): activo');
select is(pg_temp.nfechas(current_setting('t.ad')::uuid), 10, 'Abril (directo): 10 fechas');
select is(pg_temp.filas(current_setting('t.ad')::uuid), 270, 'Abril (directo): 27 personas por 10 fechas');
select is(pg_temp.al_dia(current_setting('t.ad')::uuid, 1), 0, 'Abril (directo): la fecha 1 pagada y confirmada por todos');
select is(pg_temp.sin_cuadre(current_setting('t.ad')::uuid), 0, 'Abril (directo): cuadre en cero');
select set_config('t.ao', pg_temp.abril('organizadora')::text, true);
select is((select estado::text from public.sanes where id = current_setting('t.ao')::uuid), 'activo', 'Abril (por quien organiza): activo');
select is(pg_temp.al_dia(current_setting('t.ao')::uuid, 1), 0, 'Abril (por quien organiza): la fecha 1 pagada y confirmada');
select is(pg_temp.sin_cuadre(current_setting('t.ao')::uuid), 0, 'Abril (por quien organiza): cuadre en cero');

select * from finish();
rollback;
