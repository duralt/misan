begin;
create extension if not exists pgtap with schema extensions;
select plan(8);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- Armar un san de 100 números con tantas personas como se pida; k = cuántas personas son ajenas a quien organiza.
create function pg_temp.armar_cien(p_san uuid, p_otras int, p_base int) returns void language plpgsql as $f$
declare v_fechas jsonb; v_gente jsonb;
begin
  select jsonb_agg(jsonb_build_object('n', n, 'fecha', (date '2027-01-04' + (n - 1) * 7)::text) order by n) into v_fechas from generate_series(1, 10) n;
  select jsonb_agg(jsonb_build_object('nombre', 'Persona ' || i, 'telefono', case when i = 1 then null else '809-777-' || lpad((p_base + i)::text, 4, '0') end,
      'numeros', 1, 'yo', i = 1, 'cobros', jsonb_build_array(jsonb_build_object('n', ((i - 1) / 10) + 1, 'numeros', 1)))) into v_gente
    from generate_series(1, 100) i;
  perform public.armar_san(p_san, v_fechas, v_gente);
end $f$;

select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.crear_san('{"nombre":"Cien","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":100,"numeros_por_fecha":10,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$,
  'Un san de 100 números se crea');
select throws_ok($$ select public.crear_san('{"nombre":"Cien y uno","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":101,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$,
  'P0001', 'Un san puede tener de 2 a 100 números', 'Uno de 101 no');
select set_config('t.a', public.crear_san('{"nombre":"Chico","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select public.cambiar_cupo(current_setting('t.a')::uuid, 101) $$, 'P0001', 'Un san puede tener de 2 a 100 números', 'Cambiar el cupo a 101 tampoco');
select lives_ok($$ select public.cambiar_cupo(current_setting('t.a')::uuid, 100) $$, 'Y a 100 sí');
select throws_ok($$ select public.armar_san(current_setting('t.a')::uuid, '[]'::jsonb, '[]'::jsonb, 101) $$, 'P0001', 'Un san puede tener de 2 a 100 números', 'armar_san con cupo 101 tampoco');

-- Con el tope de 200 personas nuevas al día cabe un san de 100 con 99 personas más quien organiza.
select set_config('t.s1', public.crear_san('{"nombre":"Cien A","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":100,"numeros_por_fecha":10,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select lives_ok($$ select pg_temp.armar_cien(current_setting('t.s1')::uuid, 99, 0) $$, 'Armar un san de 100 con 99 personas más quien organiza, en un día');
select set_config('t.s2', public.crear_san('{"nombre":"Cien B","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":100,"numeros_por_fecha":10,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select lives_ok($$ select pg_temp.armar_cien(current_setting('t.s2')::uuid, 99, 200) $$, 'Otro más el mismo día: van 198 personas');
select set_config('t.s3', public.crear_san('{"nombre":"Cien C","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":100,"numeros_por_fecha":10,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select pg_temp.armar_cien(current_setting('t.s3')::uuid, 99, 400) $$, 'P0001', 'Llegaste al tope de hoy (200 personas nuevas). Mañana puedes seguir.', 'La persona 201 del día se rechaza');
select * from finish();
rollback;
