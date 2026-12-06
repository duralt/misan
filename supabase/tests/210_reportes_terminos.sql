begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select set_config('t.r', public.reportar_problema('No me deja pagar', 'pagar', '1.2.3')::text, true);
select is((select count(*)::int from public.reportes), 1, 'Veo mi reporte');
select is((select estado from public.reportes), 'abierto', 'abierto al nacer');
select throws_ok($$ select public.reportar_problema('   ') $$, 'P0001', 'Cuéntanos qué pasó', 'Vacío se niega');
select throws_ok($$ select public.reportar_problema(repeat('x', 1001)) $$, 'P0001', 'El reporte es muy largo (máximo 1000 letras)', 'Largo se niega');
select throws_ok($$ insert into public.reportes (persona_id, texto) values ('a0000000-0000-4000-8000-000000000004', 'directo') $$, '42501', null, 'No hay insert directo');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select is((select count(*)::int from public.reportes), 0, 'Otra persona no lo ve');
select throws_ok($$ update public.reportes set estado = 'resuelto' $$, '42501', null, 'ni lo cambia');

-- tope de 20 al día
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select lives_ok($$ select public.reportar_problema('r' || g) from generate_series(1, 19) g $$, 'Hasta 20 pasan');
select throws_ok($$ select public.reportar_problema('uno más') $$, 'P0001', null, 'El 21 se niega');

-- Términos
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select is((select terminos_version from public.personas where id = 'a0000000-0000-4000-8000-000000000005'), null, 'Sin aceptar, no hay versión');
select public.aceptar_terminos('2026-12');
select is((select terminos_version from public.personas where id = 'a0000000-0000-4000-8000-000000000005'), '2026-12', 'Acepta una versión');
select throws_ok($$ update public.personas set terminos_version = 'x' where id = 'a0000000-0000-4000-8000-000000000005' $$, '42501', null, 'No se escribe a mano');
select * from finish();
rollback;
