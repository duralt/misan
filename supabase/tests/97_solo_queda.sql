begin;
create extension if not exists pgtap with schema extensions;
select plan(28);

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
select is((select count(*)::int from pg_proc where pronamespace = 'public'::regnamespace and prosrc like '%Solo quedan \% números%'), 0,
  'Ninguna función arma el mensaje por su cuenta');
select is(has_function_privilege(r, 'public.solo_quedan(numeric)', 'execute'), false, 'solo_quedan sigue interna para ' || r)
  from unnest(array['anon', 'authenticated']) r;
select is(has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'), true, 'Mismos permisos: ' || f)
  from unnest(array['public.invitar(uuid, text, text, numeric, boolean)', 'public.agregar_enlace(uuid, numeric, text)',
                    'public.asignar_numeros(uuid, numeric)', 'public.unirse_con_clave(text, numeric)']) f;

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

select * from finish();
rollback;
