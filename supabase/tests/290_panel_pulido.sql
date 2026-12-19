-- Pulido del panel: salud vencida, reportes descartados y por lote, sin cuentas de prueba, fecha pasada, buscar por teléfono, nombres en la bitácora.
-- Todo inventado. Personas del seed: 1 Yokasta (dueña del back office, se le da el acceso aquí) · 6 Marisol.
begin;
create extension if not exists pgtap with schema extensions;
select plan(21);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  if p is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
  else
    perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);
  end if;
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.err(q text) returns text language plpgsql as $f$
begin execute q; return 'ok'; exception when others then return sqlerrm; end $f$;

insert into public.admin_accesos (persona_id, rol, puesto_por) values (pg_temp.p(1), 'dueno', pg_temp.p(1));
delete from public.reportes;
delete from public.salud_servidor;
insert into public.reportes (id, persona_id, texto, estado, de_prueba, creado) values
  ('c0000000-0000-4000-8000-000000000001', pg_temp.p(6), 'uno', 'abierto', false, now() - interval '4 days'),
  ('c0000000-0000-4000-8000-000000000002', pg_temp.p(6), 'dos', 'abierto', false, now() - interval '1 day'),
  ('c0000000-0000-4000-8000-000000000003', pg_temp.p(6), 'tres de prueba', 'abierto', true, now() - interval '10 days');

-- ===== 1. Permisos =====
select is(has_function_privilege('anon', 'public.admin_reportes_marcar_varios(uuid[],text)', 'execute'), false, 'anon no marca por lote');
select is(has_function_privilege('authenticated', 'public.admin_reportes_marcar_varios(uuid[],text)', 'execute'), true, 'authenticated ejecuta marcar por lote');

-- ===== 2. Resumen =====
select pg_temp.como(pg_temp.p(1));
select is(public.admin_resumen()->'salud', '{"estado":null,"cuando":null}'::jsonb, 'Sin revisiones: salud sin dato');
select is((public.admin_resumen()->'reportes'->>'abiertos')::int, 2, 'Resumen: abiertos sin los de prueba');
select ok((public.admin_resumen()->'reportes'->>'mas_viejo')::timestamptz < now() - interval '3 days', 'Resumen: el más viejo es el de hace 4 días');
select is(jsonb_typeof(public.admin_resumen()->'pagos'->'confirmados_por_dia'), 'array', 'Resumen: pagos por día');
select is((public.admin_resumen()->'avisos'->>'pausado')::boolean, false, 'Resumen: avisos trae si está en pausa');
reset role;
insert into public.salud_servidor (cuando, estado) values (now() - interval '3 hours', 'bien');
select pg_temp.como(pg_temp.p(1));
select is((public.admin_resumen()->'salud'->>'vencida')::boolean, true, 'Salud de hace 3 horas: vencida');
reset role;
insert into public.salud_servidor (cuando, estado) values (now() - interval '10 minutes', 'bien');
select pg_temp.como(pg_temp.p(1));
select is((public.admin_resumen()->'salud'->>'vencida')::boolean, false, 'Salud reciente: no vencida');

-- ===== 3. Reportes =====
select is((public.admin_reportes('abierto', 50, 0, true)->>'total')::int, 2, 'p_sin_prueba oculta los de prueba');
select is((public.admin_reportes('abierto', 50, 0)->>'total')::int, 3, 'Sin p_sin_prueba, todo como antes');
select lives_ok($$ select public.admin_reporte_marcar('c0000000-0000-4000-8000-000000000001', 'descartado', 'nota') $$, 'Se puede descartar');
select is((public.admin_reportes('descartado', 50, 0)->>'total')::int, 1, 'Hay un descartado');
select lives_ok($$ select public.admin_reporte_marcar('c0000000-0000-4000-8000-000000000001', 'descartado', '') $$, 'Nota vacía borra la nota');
reset role;
select is((select nota_interna from public.reportes where id = 'c0000000-0000-4000-8000-000000000001'), null, 'La nota quedó vacía');
select pg_temp.como(pg_temp.p(1));
select is(public.admin_reportes_marcar_varios(array['c0000000-0000-4000-8000-000000000002','c0000000-0000-4000-8000-000000000003']::uuid[], 'visto'), 2, 'Marcar por lote devuelve cuántos');
reset role;
select is((select count(*)::int from public.bitacora_admin where accion = 'reporte_marcar_varios'), 1, 'El lote queda en la bitácora');
select pg_temp.como(pg_temp.p(1));
select throws_ok($$ select public.admin_reportes_marcar_varios(array[]::uuid[], 'visto') $$, null, null, 'Lote vacío no vale');

-- ===== 4. Fecha pasada y bitácora con nombres =====
select throws_ok($$ select public.admin_avisos_guardar('wa_gratis_hasta', (public.hoy_rd() - 1)::text) $$, null, null, 'Una fecha pasada no se acepta');
select lives_ok($$ select public.admin_avisos_guardar('wa_gratis_hasta', (public.hoy_rd() + 5)::text) $$, 'Una fecha futura sí');
select ok(jsonb_array_length(public.admin_bitacora(10, 0)->'filas') >= 1 and (public.admin_bitacora(10, 0)->'filas'->0) ? 'objetivo_nombre', 'La bitácora trae objetivo_nombre');

select * from finish();
rollback;
