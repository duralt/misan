begin;
create extension if not exists pgtap with schema extensions;
select plan(11);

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

select tables_are('public', array[
  'personas','personas_privado','cuentas_cobro','sanes','miembros','miembros_contacto','fechas','cobros',
  'pagos','sorteos','cambios_turno','planes_plus','ajustes_avisos','ajustes_recordatorios','notificaciones',
  'mensajes','plantillas','plantilla_miembros','renovaciones','respuestas_renovacion','consultas_telefono','borradores','movimientos_sorteo','divisiones','salidas','cubiertas','miembros_invitacion',
  'admin_accesos','admin_permisos','bitacora_admin','publicaciones','salud_servidor','topes_limites','topes_personas','topes_diarios','reportes','administradores','opiniones','recordatorios_pago',
  'avisos_config','wa_codigos','wa_entrantes','reportes_sal','reportes_ritmo',
  'wa_consumo_dia','wa_consumo_estado','wa_recibidos_dia','encuesta_respuestas',
  'errores_app','errores_app_personas','visitas_dia'
], 'Están las 51 tablas');

select is((select count(*)::int from pg_tables where schemaname = 'public' and not rowsecurity), 0,
  'Todas las tablas tienen RLS');

select is((select count(*)::int from pg_type t join pg_namespace n on n.oid = t.typnamespace
           where n.nspname = 'public' and t.typtype = 'e'), 12, 'Hay 12 enums');

select has_view('public', 'estado_cuotas', 'Existe la vista estado_cuotas');

select ok((select coalesce(reloptions @> array['security_invoker=true'], false)
           from pg_class where oid = 'public.estado_cuotas'::regclass),
  'estado_cuotas usa security_invoker');

select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.prosecdef
             and (p.proconfig is null or not p.proconfig::text like '%search_path=%')), 0,
  'Toda función security definer fija search_path');

select has_trigger('auth', 'users', 'nueva_persona', 'Al crear una cuenta nace la persona');

select is((select count(*)::int from storage.buckets
           where id in ('capturas', 'fotos') and not public and file_size_limit = 307200), 2,
  'Los buckets capturas y fotos son privados y de 300 KB');

select is((select count(*)::int from public.personas), 6, 'El seed trae 6 personas');

select pg_temp.como(null);
select throws_ok($$ select * from public.sanes $$, '42501', null, 'Sin sesión no se lee ninguna tabla');

select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select * from public.mensajes $$, '42501', null, 'Nadie lee mensajes desde la app');

select * from finish();
rollback;
