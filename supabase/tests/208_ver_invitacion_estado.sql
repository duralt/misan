begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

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

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Estado","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":500,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como(null);
select is((select estado::text from public.ver_invitacion(current_setting('t.c'))), 'formando', 'Formando: trae estado');
select is((select cuota from public.ver_invitacion(current_setting('t.c'))), 500, 'y sus datos');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.invitar(current_setting('t.s')::uuid, 'Otra', null, 1, true);
select public.sortear_reparto(current_setting('t.s')::uuid);
select public.activar_san(current_setting('t.s')::uuid);
select pg_temp.como(null);
select is((select estado::text from public.ver_invitacion(current_setting('t.c'))), 'activo', 'Ya empezó: estado activo');
select is((select nombre from public.ver_invitacion(current_setting('t.c'))), 'Estado', 'con el nombre');
select is((select organizadora from public.ver_invitacion(current_setting('t.c'))), 'Marisol C.', 'y quien organiza');
select is((select cuota is null and cupo is null and modalidad is null and lugares_libres is null from public.ver_invitacion(current_setting('t.c'))), true, 'sin más datos');
select * from finish();
rollback;
