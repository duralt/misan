-- DB22: reportes con detalle técnico y origen, y opiniones de 1 a 5.
alter table public.reportes add column detalle text check (char_length(detalle) <= 2000),
  add column origen text not null default 'persona' check (origen in ('persona', 'error'));

drop function public.reportar_problema(text, text, text);
create function public.reportar_problema(p_texto text, p_pantalla text default null, p_version text default null,
                                         p_detalle text default null, p_origen text default 'persona') returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_id uuid; v_t text := trim(coalesce(p_texto, '')); v_nombre text; v_o text := coalesce(p_origen, 'persona');
        v_d text := nullif(trim(coalesce(p_detalle, '')), ''); r record;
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
  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'alguien') into v_nombre from public.personas pe where pe.id = v_yo;
  for r in select a.persona_id from public.administradores a loop
    perform public.aviso(r.persona_id, 'reporte', format('%s %s: %s', case when v_o = 'error' then 'Error que reportó' else 'Reporte de' end,
             coalesce(v_nombre, 'alguien'), left(v_t, 80) || case when char_length(v_t) > 80 then '…' else '' end), jsonb_build_object('reporte_id', v_id));
  end loop;
  return v_id;
end $$;
revoke all on function public.reportar_problema(text, text, text, text, text) from public, anon;
grant execute on function public.reportar_problema(text, text, text, text, text) to authenticated;

drop function public.reportes_para_revisar(text, integer);
create function public.reportes_para_revisar(p_estado text default 'abierto', p_limite integer default 100)
returns table (id uuid, creado timestamptz, texto text, pantalla text, version text, estado text, de_nombre text, detalle text, origen text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  if p_estado is not null and p_estado not in ('abierto', 'visto', 'resuelto') then raise exception 'Estado de reporte no válido'; end if;
  return query
    select r.id, r.creado, r.texto, r.pantalla, r.version, r.estado,
           nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), ''), r.detalle, r.origen
      from public.reportes r left join public.personas pe on pe.id = r.persona_id
     where p_estado is null or r.estado = p_estado
     order by r.creado desc, r.id
     limit greatest(1, least(coalesce(p_limite, 100), 500));
end $$;
revoke all on function public.reportes_para_revisar(text, integer) from public, anon;
grant execute on function public.reportes_para_revisar(text, integer) to authenticated;

-- Opiniones
create table public.opiniones (
  id uuid primary key default gen_random_uuid(),
  persona_id uuid not null references public.personas (id) on delete cascade,
  creado timestamptz not null default now(),
  puntaje smallint not null check (puntaje between 1 and 5),
  comentario text check (char_length(comentario) <= 1000),
  momento text check (char_length(momento) <= 40),
  version text check (char_length(version) <= 20)
);
alter table public.opiniones enable row level security;
revoke all on public.opiniones from public, anon, authenticated;
create index opiniones_persona on public.opiniones (persona_id, creado desc);

insert into public.topes_limites (tipo, limite, descripcion) values ('opiniones', 5, '5 opiniones');

create function public.opinar(p_puntaje smallint, p_comentario text default null, p_momento text default null, p_version text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_id uuid; v_c text := nullif(trim(coalesce(p_comentario, '')), '');
begin
  if p_puntaje is null or p_puntaje not between 1 and 5 then raise exception 'El puntaje va de 1 a 5'; end if;
  if char_length(coalesce(v_c, '')) > 1000 then raise exception 'El comentario es muy largo (máximo 1000 letras)'; end if;
  if char_length(coalesce(p_momento, '')) > 40 then raise exception 'El momento es muy largo'; end if;
  if char_length(coalesce(p_version, '')) > 20 then raise exception 'La versión es muy larga'; end if;
  perform public.usar_tope('opiniones', 1);
  insert into public.opiniones (persona_id, puntaje, comentario, momento, version)
  values (v_yo, p_puntaje, v_c, nullif(trim(p_momento), ''), nullif(trim(p_version), '')) returning id into v_id;
  return v_id;
end $$;
revoke all on function public.opinar(smallint, text, text, text) from public, anon;
grant execute on function public.opinar(smallint, text, text, text) to authenticated;

create function public.mi_ultima_opinion() returns timestamptz language sql stable security definer set search_path = '' as $$
  select max(o.creado) from public.opiniones o where o.persona_id = auth.uid();
$$;
revoke all on function public.mi_ultima_opinion() from public, anon;
grant execute on function public.mi_ultima_opinion() to authenticated;

create function public.opiniones_para_revisar(p_limite integer default 200)
returns table (creado timestamptz, puntaje smallint, comentario text, momento text, version text, de_nombre text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  return query
    select o.creado, o.puntaje, o.comentario, o.momento, o.version,
           nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '')
      from public.opiniones o left join public.personas pe on pe.id = o.persona_id
     order by o.creado desc, o.id
     limit greatest(1, least(coalesce(p_limite, 200), 1000));
end $$;
revoke all on function public.opiniones_para_revisar(integer) from public, anon;
grant execute on function public.opiniones_para_revisar(integer) to authenticated;

create function public.resumen_opiniones()
returns table (cuantas integer, promedio numeric, con_1 integer, con_2 integer, con_3 integer, con_4 integer, con_5 integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  return query
    select count(*)::int, round(avg(o.puntaje), 2), (count(*) filter (where o.puntaje = 1))::int, (count(*) filter (where o.puntaje = 2))::int,
           (count(*) filter (where o.puntaje = 3))::int, (count(*) filter (where o.puntaje = 4))::int, (count(*) filter (where o.puntaje = 5))::int
      from public.opiniones o;
end $$;
revoke all on function public.resumen_opiniones() from public, anon;
grant execute on function public.resumen_opiniones() to authenticated;
