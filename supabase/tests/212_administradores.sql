begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- Eddy (05) reporta; Ana Lucía (04) es la administradora.
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select set_config('t.r1', public.reportar_problema('No carga la pantalla de pagos', 'pagos', '1.0.0')::text, true);
reset role;
select is((select count(*)::int from public.notificaciones where tipo = 'reporte'), 0, 'Sin administradores no hay aviso');
select public.hacer_admin('a0000000-0000-4000-8000-000000000004');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select set_config('t.r2', public.reportar_problema(repeat('x', 100))::text, true);
reset role;
select is((select count(*)::int from public.notificaciones where tipo = 'reporte'), 0, 'Un reporte ya no deja aviso a nadie');

-- quien no administra
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select is(public.soy_admin(), false, 'soy_admin: no');
select throws_ok($$ select * from public.reportes_para_revisar('abierto', 100, null, true) $$, 'P0001', 'Solo para quien administra MiSan', 'No lee los reportes');
select throws_ok($$ select public.marcar_reporte(current_setting('t.r1')::uuid, 'visto') $$, 'P0001', 'Solo para quien administra MiSan', 'No marca');
select throws_ok($$ select public.hacer_admin('a0000000-0000-4000-8000-000000000005') $$, '42501', null, 'No se hace administradora');
select throws_ok($$ select * from public.administradores $$, '42501', null, 'La tabla no se lee');

-- quien administra
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select is(public.soy_admin(), true, 'soy_admin: sí');
select is((select count(*)::int from public.reportes_para_revisar('abierto', 100, null, true)), 2, 'Lee los reportes abiertos');
select is((select de_nombre from public.reportes_para_revisar('abierto', 100, null, true) where id = current_setting('t.r1')::uuid), (select trim(nombre || ' ' || apellido) from public.personas where id = 'a0000000-0000-4000-8000-000000000005'), 'con el nombre de quien reportó');
select public.marcar_reporte(current_setting('t.r1')::uuid, 'resuelto');
select is((select count(*)::int from public.reportes_para_revisar('abierto', 100, null, true)) || '/' || (select count(*)::int from public.reportes_para_revisar('resuelto', 100, null, true)) || '/' || (select count(*)::int from public.reportes_para_revisar(null, 100, null, true)), '1/1/2', 'Filtra por estado (y nulo = todos)');
select throws_ok($$ select public.marcar_reporte(current_setting('t.r1')::uuid, 'raro') $$, 'P0001', 'Estado de reporte no válido', 'Un estado raro se niega');
select * from finish();
rollback;
