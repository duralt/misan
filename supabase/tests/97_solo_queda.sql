begin;
create extension if not exists pgtap with schema extensions;
select plan(52);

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
-- A. El texto
-- =====================================================================
select is(public.solo_quedan(n), t, 'solo_quedan(' || n || ')') from (values
  (0::numeric, 'Ya no quedan números'), (-1, 'Ya no quedan números'), (0.5, 'Solo queda ½ número'), (1, 'Solo queda 1 número'),
  (1.5, 'Solo quedan 1.5 números'), (2, 'Solo quedan 2 números'), (30, 'Solo quedan 30 números')) as v(n, t);
select is(public.n_numeros(n), t, 'n_numeros(' || n || ')') from (values
  (0::numeric, '0 números'), (0.5, '½ número'), (1, '1 número'), (1.5, '1.5 números'), (2, '2 números')) as v(n, t);
select is((select count(*)::int from pg_proc where pronamespace = 'public'::regnamespace and strpos(prosrc, viejo) > 0), 0,
  'Ninguna función conserva «' || viejo || '»')
  from unnest(array['Solo quedan % números', 'Sobran % números', 'lleva % números pero sus cobros', 'suma % números y tiene', 'lleva % números en el reparto']) viejo;
select is(has_function_privilege(r, f, 'execute'), false, f || ' es interna para ' || r)
  from unnest(array['anon', 'authenticated']) r, unnest(array['public.solo_quedan(numeric)', 'public.n_numeros(numeric)', 'public.validar_reparto(uuid, jsonb)']) f;
select is(has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'), true, 'Mismos permisos: ' || f)
  from unnest(array['public.invitar(uuid, text, text, numeric, boolean)', 'public.agregar_enlace(uuid, numeric, text)',
                    'public.asignar_numeros(uuid, numeric)', 'public.unirse_con_clave(text, numeric)',
                    'public.armar_san(uuid, jsonb, jsonb, numeric)']) f;

-- =====================================================================
-- B. Queda 1: de 4 números, quien organiza lleva 1 y Darío 2. Ana (invitada con 2) dijo «No voy»
-- =====================================================================
select pg_temp.crear('q', '{"cupo":4,"numeros_por_fecha":4,"mis_numeros":1}');
select set_config('t.clave', pg_temp.clave('q'), true);
select set_config('t.ana', public.invitar(pg_temp.san('q'), 'Ana', '809-555-0004', 2)::text, true);
select pg_temp.como(pg_temp.p(4));
select public.responder_invitacion(current_setting('t.ana')::uuid, false);
select pg_temp.entra(2, 'q', 2);
select set_config('t.dario', (select id::text from public.miembros where san_id = pg_temp.san('q') and persona_id = pg_temp.p(2)), true);

select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.invitar(pg_temp.san('q'), 'Pedro', '809-555-0099', 2) $$, 'P0001', 'Solo queda 1 número', 'invitar: queda 1');
select throws_ok($$ select * from public.agregar_enlace(pg_temp.san('q'), 2) $$, 'P0001', 'Solo queda 1 número', 'agregar_enlace: queda 1');
select throws_ok($$ select public.asignar_numeros(current_setting('t.ana')::uuid, 2) $$, 'P0001', 'Solo queda 1 número', 'asignar_numeros: queda 1');
select throws_ok($$ select public.asignar_numeros(current_setting('t.dario')::uuid, 4) $$, 'P0001', 'Solo quedan 3 números', 'asignar_numeros: cuenta los que ya lleva');
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ select public.unirse_con_clave(current_setting('t.clave'), 2) $$, 'P0001', 'Solo queda 1 número', 'unirse_con_clave: queda 1');
select pg_temp.como(pg_temp.p(4));
select throws_ok($$ select public.unirse_con_clave(current_setting('t.clave'), 1) $$, 'P0001', 'Solo queda 1 número', 'unirse_con_clave, quien vuelve con sus 2: queda 1');

-- =====================================================================
-- C. No queda ninguno: entra Eddy con 1
-- =====================================================================
select pg_temp.entra(5, 'q', 1);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.invitar(pg_temp.san('q'), 'Pedro', '809-555-0099', 1) $$, 'P0001', 'Ya no quedan números', 'invitar: no queda ninguno');
select throws_ok($$ select * from public.agregar_enlace(pg_temp.san('q'), 1) $$, 'P0001', 'Ya no quedan números', 'agregar_enlace: no queda ninguno');
select throws_ok($$ select public.asignar_numeros(current_setting('t.ana')::uuid, 1) $$, 'P0001', 'Ya no quedan números', 'asignar_numeros: no queda ninguno');
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.unirse_con_clave(current_setting('t.clave'), 1) $$, 'P0001', 'Ya no quedan números', 'unirse_con_clave: no queda ninguno');
select pg_temp.como(pg_temp.p(4));
select throws_ok($$ select public.unirse_con_clave(current_setting('t.clave'), 1) $$, 'P0001', 'Ya no quedan números', 'unirse_con_clave, quien vuelve: no queda ninguno');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.tomar_mas(pg_temp.san('q'), 1) $$, 'P0001', 'Ya no quedan números', 'tomar_mas: no queda ninguno');
select throws_ok($$ select public.cambiar_mis_numeros(pg_temp.san('q'), 3) $$, 'P0001', 'Ya no quedan números', 'cambiar_mis_numeros: no queda ninguno');

-- =====================================================================
-- D. Queda medio
-- =====================================================================
select pg_temp.crear('m', '{"cupo":2,"numeros_por_fecha":2,"medios":true,"mis_numeros":1}');
select pg_temp.entra(2, 'm', 0.5);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.invitar(pg_temp.san('m'), 'Pedro', '809-555-0099', 1) $$, 'P0001', 'Solo queda ½ número', 'invitar: queda ½');

-- =====================================================================
-- E. armar_san: lo que sobra y lo que lleva cada quien (cupo 4, 2 por fecha)
-- =====================================================================
create function pg_temp.armar(p_yo numeric, p_marta numeric, p_cobra numeric) returns void language sql as $$
  select public.armar_san(pg_temp.san('r'), '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"}]'::jsonb, jsonb_build_array(
    jsonb_build_object('nombre', 'Yo', 'yo', true, 'numeros', p_yo, 'cobros', jsonb_build_array(jsonb_build_object('n', 1, 'numeros', p_yo))),
    jsonb_build_object('nombre', 'Marta', 'numeros', p_marta, 'cobros', jsonb_build_array(jsonb_build_object('n', 1, 'numeros', p_cobra))),
    jsonb_build_object('nombre', 'Luis', 'numeros', 2, 'cobros', jsonb_build_array(jsonb_build_object('n', 2, 'numeros', 2))))) $$;
select pg_temp.crear('r', '{"cupo":4,"numeros_por_fecha":2,"medios":true,"orden":"a_mano","mis_numeros":1}');
select throws_ok($$ select pg_temp.armar(1, 2, 2) $$, 'P0001', 'Sobra 1 número: el cupo es 4', 'armar_san: sobra 1');
select throws_ok($$ select pg_temp.armar(0.5, 2, 2) $$, 'P0001', 'Sobra ½ número: el cupo es 4', 'armar_san: sobra ½');
select throws_ok($$ select pg_temp.armar(2, 2, 2) $$, 'P0001', 'Sobran 2 números: el cupo es 4', 'armar_san: sobran 2');
select throws_ok($$ select pg_temp.armar(1, 1, 2) $$, 'P0001', 'Marta lleva 1 número pero sus cobros suman 2', 'armar_san: lleva 1');
select throws_ok($$ select pg_temp.armar(1, 2, 1) $$, 'P0001', 'Marta lleva 2 números pero sus cobros suman 1', 'armar_san: lleva 2');

-- =====================================================================
-- F. guardar_reparto (validar_reparto): una sola fecha de 4; quien organiza lleva 3 o 1, y Darío ½ o 1
-- =====================================================================
create function pg_temp.reparto(k text, p_org numeric, p_dario numeric) returns void language sql as $$
  select public.guardar_reparto(pg_temp.san(k), jsonb_build_array(jsonb_build_object('n', 1, 'fecha', '2027-06-07', 'cobros',
    (select coalesce(jsonb_agg(jsonb_build_object('miembro', m.id, 'numeros', x.n, 'via', 'directo')), '[]'::jsonb)
       from (values (pg_temp.p(6), p_org), (pg_temp.p(2), p_dario)) x(persona, n)
       join public.miembros m on m.san_id = pg_temp.san(k) and m.persona_id = x.persona
      where x.n > 0)))) $$;
select pg_temp.crear('v', '{"cupo":4,"numeros_por_fecha":4,"medios":true,"orden":"a_mano","mis_numeros":3}');
select pg_temp.entra(2, 'v', 0.5);
select pg_temp.crear('w', '{"cupo":4,"numeros_por_fecha":4,"orden":"a_mano","mis_numeros":1}');
select pg_temp.entra(2, 'w', 1);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select pg_temp.reparto('w', 1, 0) $$, 'P0001', 'La fecha 1 suma 1 número y tiene que sumar 4', 'guardar_reparto: la fecha suma 1');
select throws_ok($$ select pg_temp.reparto('w', 1, 1) $$, 'P0001', 'La fecha 1 suma 2 números y tiene que sumar 4', 'guardar_reparto: la fecha suma 2');
select throws_ok($$ select pg_temp.reparto('w', 0, 0) $$, 'P0001', 'La fecha 1 suma 0 números y tiene que sumar 4', 'guardar_reparto: la fecha suma 0');
select throws_ok($$ select pg_temp.reparto('v', 3, 1) $$, 'P0001', 'Darío Santos lleva 1 número en el reparto y tiene 0.5', 'guardar_reparto: lleva 1');
select throws_ok($$ select pg_temp.reparto('w', 1, 3) $$, 'P0001', 'Darío Santos lleva 3 números en el reparto y tiene 1', 'guardar_reparto: lleva 3');

select * from finish();
rollback;
