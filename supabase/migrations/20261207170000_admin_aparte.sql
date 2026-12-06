-- DB25: los reportes ya no van a la campana. Administración aparte y sin el ruido de las cuentas de prueba.

-- 1. reportar_problema: igual que antes, pero ya no avisa a nadie.
create or replace function public.reportar_problema(p_texto text, p_pantalla text default null, p_version text default null,
                                                    p_detalle text default null, p_origen text default 'persona') returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_id uuid; v_t text := trim(coalesce(p_texto, '')); v_o text := coalesce(p_origen, 'persona');
        v_d text := nullif(trim(coalesce(p_detalle, '')), '');
begin
  if v_o not in ('persona', 'error') then raise exception 'Origen de reporte no válido'; end if;
  if v_o = 'error' and v_d is null then raise exception 'Falta el detalle del error'; end if;
  if v_t = '' then
    if v_o = 'error' then v_t := '(sin comentario)'; else raise exception 'Cuéntanos qué pasó'; end if;
  end if;
  if char_length(v_t) > 1000 then raise exception 'El reporte es muy largo (máximo 1000 letras)'; end if;
  if char_length(coalesce(v_d, '')) > 2000 then raise exception 'El detalle es muy largo (máximo 2000 letras)'; end if;
  if char_length(coalesce(p_pantalla, '')) > 80 then raise exception 'El nombre de la pantalla es muy largo'; end if;
  if char_length(coalesce(p_version, '')) > 20 then raise exception 'La versión es muy larga'; end if;
  perform public.usar_tope('reportes', 1);
  insert into public.reportes (persona_id, texto, pantalla, version, detalle, origen)
  values (v_yo, v_t, nullif(trim(p_pantalla), ''), nullif(trim(p_version), ''), v_d, v_o) returning id into v_id;
  return v_id;
end $$;

-- 2. Los avisos de tipo «reporte» que ya existían eran ruido de las pruebas.
delete from public.notificaciones where tipo = 'reporte';

-- 3. Cuentas de prueba (solo uso interno).
create function public.es_cuenta_de_prueba(p_persona uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select lower(u.email) like '%@misan.test' or lower(u.email) like '%.misan.test' from auth.users u where u.id = p_persona), false);
$$;
revoke all on function public.es_cuenta_de_prueba(uuid) from public, anon, authenticated;

-- 4. reportes_para_revisar con origen y cuentas de prueba.
drop function public.reportes_para_revisar(text, integer);
create function public.reportes_para_revisar(p_estado text default 'abierto', p_limite integer default 100, p_origen text default null, p_con_prueba boolean default false)
returns table (id uuid, creado timestamptz, texto text, pantalla text, version text, estado text, de_nombre text, detalle text, origen text, de_prueba boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  if p_estado is not null and p_estado not in ('abierto', 'visto', 'resuelto') then raise exception 'Estado de reporte no válido'; end if;
  if p_origen is not null and p_origen not in ('persona', 'error') then raise exception 'Origen de reporte no válido'; end if;
  return query
    select r.id, r.creado, r.texto, r.pantalla, r.version, r.estado,
           nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), ''), r.detalle, r.origen,
           public.es_cuenta_de_prueba(r.persona_id)
      from public.reportes r left join public.personas pe on pe.id = r.persona_id
     where (p_estado is null or r.estado = p_estado)
       and (p_origen is null or r.origen = p_origen)
       and (coalesce(p_con_prueba, false) or not public.es_cuenta_de_prueba(r.persona_id))
     order by r.creado desc, r.id
     limit greatest(1, least(coalesce(p_limite, 100), 500));
end $$;
revoke all on function public.reportes_para_revisar(text, integer, text, boolean) from public, anon;
grant execute on function public.reportes_para_revisar(text, integer, text, boolean) to authenticated;

-- 5. opiniones
drop function public.opiniones_para_revisar(integer);
create function public.opiniones_para_revisar(p_limite integer default 200, p_con_prueba boolean default false)
returns table (creado timestamptz, puntaje smallint, comentario text, momento text, version text, de_nombre text, de_prueba boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  return query
    select o.creado, o.puntaje, o.comentario, o.momento, o.version,
           nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), ''), public.es_cuenta_de_prueba(o.persona_id)
      from public.opiniones o left join public.personas pe on pe.id = o.persona_id
     where coalesce(p_con_prueba, false) or not public.es_cuenta_de_prueba(o.persona_id)
     order by o.creado desc, o.id
     limit greatest(1, least(coalesce(p_limite, 200), 1000));
end $$;
revoke all on function public.opiniones_para_revisar(integer, boolean) from public, anon;
grant execute on function public.opiniones_para_revisar(integer, boolean) to authenticated;

drop function public.resumen_opiniones();
create function public.resumen_opiniones(p_con_prueba boolean default false)
returns table (cuantas integer, promedio numeric, con_1 integer, con_2 integer, con_3 integer, con_4 integer, con_5 integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  return query
    select count(*)::int, round(avg(o.puntaje), 2), (count(*) filter (where o.puntaje = 1))::int, (count(*) filter (where o.puntaje = 2))::int,
           (count(*) filter (where o.puntaje = 3))::int, (count(*) filter (where o.puntaje = 4))::int, (count(*) filter (where o.puntaje = 5))::int
      from public.opiniones o where coalesce(p_con_prueba, false) or not public.es_cuenta_de_prueba(o.persona_id);
end $$;
revoke all on function public.resumen_opiniones(boolean) from public, anon;
grant execute on function public.resumen_opiniones(boolean) to authenticated;

-- 6. Resumen para la entrada de administración.
create function public.resumen_admin() returns table (reportes_personas integer, errores_app integer, opiniones_7_dias integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  return query
    select (select count(*)::int from public.reportes r where r.estado = 'abierto' and r.origen = 'persona' and not public.es_cuenta_de_prueba(r.persona_id)),
           (select count(*)::int from public.reportes r where r.estado = 'abierto' and r.origen = 'error' and not public.es_cuenta_de_prueba(r.persona_id)),
           (select count(*)::int from public.opiniones o where o.creado >= now() - interval '7 days' and not public.es_cuenta_de_prueba(o.persona_id));
end $$;
revoke all on function public.resumen_admin() from public, anon;
grant execute on function public.resumen_admin() to authenticated;
