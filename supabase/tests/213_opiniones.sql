begin;
create extension if not exists pgtap with schema extensions;
select plan(16);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

reset role;
select public.hacer_admin('a0000000-0000-4000-8000-000000000004');
-- reportes con detalle y origen
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select set_config('t.e', public.reportar_problema('', 'pagos', '1.0.0', 'PostgrestException 500 en enviar_pago', 'error')::text, true);
select throws_ok($$ select public.reportar_problema('hola', null, null, null, 'error') $$, 'P0001', 'Falta el detalle del error', 'Un error sin detalle se niega');
select throws_ok($$ select public.reportar_problema('', null, null, 'algo', 'persona') $$, 'P0001', 'Cuéntanos qué pasó', 'Una persona sin texto se niega');
select throws_ok($$ select public.reportar_problema('x', null, null, repeat('d', 2001)) $$, 'P0001', 'El detalle es muy largo (máximo 2000 letras)', 'Detalle largo se niega');
select throws_ok($$ select public.reportar_problema('x', null, null, 'd', 'raro') $$, 'P0001', 'Origen de reporte no válido', 'Origen raro se niega');
select lives_ok($$ select public.reportar_problema('a mano') $$, 'La llamada vieja (solo texto) sigue sirviendo');
reset role;
select matches((select texto from public.notificaciones where tipo = 'reporte' and datos ->> 'reporte_id' = current_setting('t.e')), '^Error que reportó .+: \(sin comentario\)$', 'El aviso dice «Error que reportó»');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select is((select origen || '|' || texto || '|' || detalle from public.reportes_para_revisar(null) where id = current_setting('t.e')::uuid), 'error|(sin comentario)|PostgrestException 500 en enviar_pago', 'El administrador ve origen y detalle');

-- opiniones
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select is(public.mi_ultima_opinion(), null, 'Sin opiniones, nula');
select throws_ok($$ select public.opinar(6::smallint) $$, 'P0001', 'El puntaje va de 1 a 5', 'El 6 se niega');
select public.opinar(4::smallint, 'Bien', 'despues_de_pagar', '1.0.0');
select public.opinar(2::smallint);
select ok(public.mi_ultima_opinion() is not null, 'mi_ultima_opinion devuelve la fecha');
select throws_ok($$ select * from public.opiniones_para_revisar() $$, 'P0001', 'Solo para quien administra MiSan', 'Quien no administra no lee opiniones');
select throws_ok($$ select * from public.resumen_opiniones() $$, 'P0001', 'Solo para quien administra MiSan', 'ni el resumen');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select is((select cuantas || '/' || promedio || '/' || con_2 || '/' || con_4 from public.resumen_opiniones()), '2/3.00/1/1', 'El resumen cuenta bien');
select is((select count(*)::int from public.opiniones_para_revisar() where comentario = 'Bien' and de_nombre is not null), 1, 'Las opiniones traen el nombre');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.opinar(3::smallint), public.opinar(3::smallint), public.opinar(3::smallint) $$, 'Hasta 5 al día');
select throws_ok($$ select public.opinar(5::smallint) $$, 'P0001', 'Llegaste al tope de hoy (5 opiniones). Mañana puedes seguir.', 'La sexta se niega');
select * from finish();
rollback;
