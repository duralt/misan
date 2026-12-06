-- DB21: quien administra MiSan puede leer los reportes. Nada de esto se imprime nunca en registros públicos.
create table public.administradores (
  persona_id uuid primary key references public.personas (id) on delete cascade,
  desde timestamptz not null default now()
);
alter table public.administradores enable row level security;
revoke all on public.administradores from public, anon, authenticated;

create function public.hacer_admin(p_persona uuid, p_si boolean default true) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_persona is null or not exists (select 1 from public.personas where id = p_persona) then raise exception 'Esa persona no existe'; end if;
  if coalesce(p_si, true) then
    insert into public.administradores (persona_id) values (p_persona) on conflict do nothing;
  else
    delete from public.administradores where persona_id = p_persona;
  end if;
end $$;
revoke all on function public.hacer_admin(uuid, boolean) from public, anon, authenticated;
grant execute on function public.hacer_admin(uuid, boolean) to service_role;

create function public.soy_admin() returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.administradores a where a.persona_id = auth.uid());
$$;
revoke all on function public.soy_admin() from public, anon;
grant execute on function public.soy_admin() to authenticated;

create function public.reportes_para_revisar(p_estado text default 'abierto', p_limite integer default 100)
returns table (id uuid, creado timestamptz, texto text, pantalla text, version text, estado text, de_nombre text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  if p_estado is not null and p_estado not in ('abierto', 'visto', 'resuelto') then raise exception 'Estado de reporte no válido'; end if;
  return query
    select r.id, r.creado, r.texto, r.pantalla, r.version, r.estado,
           nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '')
      from public.reportes r left join public.personas pe on pe.id = r.persona_id
     where p_estado is null or r.estado = p_estado
     order by r.creado desc, r.id
     limit greatest(1, least(coalesce(p_limite, 100), 500));
end $$;
revoke all on function public.reportes_para_revisar(text, integer) from public, anon;
grant execute on function public.reportes_para_revisar(text, integer) to authenticated;

create function public.marcar_reporte(p_reporte uuid, p_estado text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  if p_estado is null or p_estado not in ('abierto', 'visto', 'resuelto') then raise exception 'Estado de reporte no válido'; end if;
  update public.reportes set estado = p_estado where id = p_reporte;
  if not found then raise exception 'Ese reporte no existe'; end if;
end $$;
revoke all on function public.marcar_reporte(uuid, text) from public, anon;
grant execute on function public.marcar_reporte(uuid, text) to authenticated;

-- reportar_problema: igual que antes, y avisa a cada administrador.
create or replace function public.reportar_problema(p_texto text, p_pantalla text default null, p_version text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_id uuid; v_t text := trim(coalesce(p_texto, '')); v_nombre text; r record;
begin
  if v_t = '' then raise exception 'Cuéntanos qué pasó'; end if;
  if char_length(v_t) > 1000 then raise exception 'El reporte es muy largo (máximo 1000 letras)'; end if;
  if char_length(coalesce(p_pantalla, '')) > 80 then raise exception 'El nombre de la pantalla es muy largo'; end if;
  if char_length(coalesce(p_version, '')) > 20 then raise exception 'La versión es muy larga'; end if;
  perform public.usar_tope('reportes', 1);
  insert into public.reportes (persona_id, texto, pantalla, version)
  values (v_yo, v_t, nullif(trim(p_pantalla), ''), nullif(trim(p_version), '')) returning id into v_id;
  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'alguien') into v_nombre from public.personas pe where pe.id = v_yo;
  for r in select a.persona_id from public.administradores a loop
    perform public.aviso(r.persona_id, 'reporte', format('Reporte de %s: %s', coalesce(v_nombre, 'alguien'),
             left(v_t, 80) || case when char_length(v_t) > 80 then '…' else '' end), jsonb_build_object('reporte_id', v_id));
  end loop;
  return v_id;
end $$;
