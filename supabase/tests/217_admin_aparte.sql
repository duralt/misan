begin;
create extension if not exists pgtap with schema extensions;
select plan(16);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- Eddy (05) es una persona real; Ana Lucía (04) y Darío (02) son cuentas de prueba (@misan.test); Marisol (06) administra.
update auth.users set email = 'eddy@gmail.com' where id = 'a0000000-0000-4000-8000-000000000005';
update auth.users set email = 'mundo@mundo.misan.test' where id = 'a0000000-0000-4000-8000-000000000002';
select public.hacer_admin('a0000000-0000-4000-8000-000000000006');
select is(public.es_cuenta_de_prueba('a0000000-0000-4000-8000-000000000005'), false, 'es_cuenta_de_prueba: una cuenta real no');
select is(public.es_cuenta_de_prueba('a0000000-0000-4000-8000-000000000004'), true, '@misan.test sí');
select is(public.es_cuenta_de_prueba('a0000000-0000-4000-8000-000000000002'), true, '@mundo.misan.test también');
select is(public.es_cuenta_de_prueba('00000000-0000-0000-0000-000000000000'), false, 'una persona que no existe, no');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.es_cuenta_de_prueba('a0000000-0000-4000-8000-000000000004') $$, '42501', null, 'No se llama desde fuera');

-- reportes de una persona real, de una cuenta de prueba y un error de la app (real)
select public.reportar_problema('No me deja pagar', 'pagos', '1.0');
select public.reportar_problema('', 'pagos', '1.0', 'Excepción 500', 'error');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.reportar_problema('Prueba de la nube');
select public.reportar_problema('r2');
reset role;
select is((select count(*)::int from public.notificaciones where tipo = 'reporte'), 0, 'Ningún reporte deja aviso a nadie');
-- la limpieza solo quita los de tipo reporte
insert into public.notificaciones (persona_id, tipo, texto) values ('a0000000-0000-4000-8000-000000000006', 'reporte', 'viejo'), ('a0000000-0000-4000-8000-000000000006', 'pago_enviado', 'otro');
delete from public.notificaciones where tipo = 'reporte';
select is((select string_agg(tipo, ',') from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000006'), 'pago_enviado', 'La limpieza quita los reporte y no toca los demás');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from public.reportes_para_revisar()), 2, 'Por defecto no salen los de cuentas de prueba');
select is((select count(*)::int from public.reportes_para_revisar('abierto', 100, null, true)), 4, 'Con p_con_prueba salen todos');
select is((select count(*)::int from public.reportes_para_revisar('abierto', 100, 'error', false)), 1, 'Filtra por origen error');
select is((select count(*)::int from public.reportes_para_revisar('abierto', 100, 'persona', true)), 3, 'y por origen persona');
select is((select de_prueba from public.reportes_para_revisar('abierto', 100, null, true) where texto = 'r2'), true, 'de_prueba marca las de prueba');
select throws_ok($$ select * from public.reportes_para_revisar('abierto', 100, 'raro') $$, 'P0001', 'Origen de reporte no válido', 'Un origen raro se niega');

-- opiniones y resumen
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.opinar(5::smallint, 'real');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.opinar(1::smallint, 'de prueba');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from public.opiniones_para_revisar()) || '/' || (select count(*)::int from public.opiniones_para_revisar(200, true)) || '/' || (select cuantas from public.resumen_opiniones()) || '/' || (select cuantas from public.resumen_opiniones(true)), '1/2/1/2', 'Las opiniones de prueba no salen por defecto');
select is((select reportes_personas || '/' || errores_app || '/' || opiniones_7_dias from public.resumen_admin()), '1/1/1', 'resumen_admin cuenta sin cuentas de prueba');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select * from public.resumen_admin() $$, 'P0001', 'Solo para quien administra MiSan', 'resumen_admin solo para quien administra');
select * from finish();
rollback;
