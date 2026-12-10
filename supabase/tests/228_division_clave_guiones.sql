begin;
create extension if not exists pgtap with schema extensions;
select plan(9);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.clave(d uuid) returns text language sql security definer as $$ select clave from public.divisiones where id = d $$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);
select pg_temp.como(pg_temp.p(6));
select set_config('t.s', public.crear_san('{"nombre":"Guiones","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"primer_pago":"2027-06-07","mis_numeros":2,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como(pg_temp.p(2));
select public.unirse_con_clave(current_setting('t.c'), 2);
select set_config('t.d', public.pedir_division(current_setting('t.s')::uuid, 'Berta Lora', '809-555-0777', 1)::text, true);
select set_config('t.k', pg_temp.clave(current_setting('t.d')::uuid), true);
select set_config('t.sin', replace(current_setting('t.k'), '-', ''), true);

select pg_temp.como(pg_temp.p(4));
select is((select count(*)::int from public.ver_division(current_setting('t.k'))), 1, 'Con guiones: una fila');
select is((select count(*)::int from public.ver_division(current_setting('t.sin'))), 1, 'Sin guiones: una fila (como manda la app)');
select is((select count(*)::int from public.ver_division(lower(current_setting('t.sin')))), 1, 'En minúsculas y sin guiones');
select is((select count(*)::int from public.ver_division('  ' || lower(current_setting('t.sin')) || '  ')), 1, 'Con espacios alrededor');
select is((select count(*)::int from public.ver_division(replace(current_setting('t.k'), '-', ' '))), 1, 'Con espacios en vez de guiones');
select is((select count(*)::int from public.ver_division('AAAAAAAAAAAA')), 0, 'Clave mala sin guiones: cero filas');
select throws_ok($$ select public.responder_division_con_clave('AAAAAAAAAAAA', true) $$, 'P0001', 'Esa invitación no existe', 'Responder con clave mala: error');
select is(public.responder_division_con_clave('  ' || lower(current_setting('t.sin')) || ' ', true), 'aceptada_por_persona', 'Responder con la clave sin guiones, en minúsculas y con espacios');
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ select public.responder_division_con_clave(current_setting('t.sin'), true) $$, 'P0001', 'Esa invitación ya la respondió otra persona', 'y la segunda cuenta sigue topándose con su error');

select * from finish();
rollback;
