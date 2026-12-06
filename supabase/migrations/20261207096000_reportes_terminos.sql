-- DB19 punto 6: reportes de problemas y términos aceptados.
create table public.reportes (
  id uuid primary key default gen_random_uuid(),
  persona_id uuid references public.personas (id) on delete set null,
  creado timestamptz not null default now(),
  texto text not null check (char_length(texto) between 1 and 1000),
  pantalla text check (char_length(pantalla) <= 80),
  version text check (char_length(version) <= 20),
  estado text not null default 'abierto' check (estado in ('abierto', 'visto', 'resuelto'))
);
alter table public.reportes enable row level security;
revoke all on public.reportes from public, anon, authenticated;
grant select on public.reportes to authenticated;
create policy reportes_ver on public.reportes for select to authenticated using (persona_id = auth.uid());
-- Se escribe solo con reportar_problema (que aplica el tope diario); no hay insert directo.

create function public.reportar_problema(p_texto text, p_pantalla text default null, p_version text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_id uuid; v_t text := trim(coalesce(p_texto, ''));
begin
  if v_t = '' then raise exception 'Cuéntanos qué pasó'; end if;
  if char_length(v_t) > 1000 then raise exception 'El reporte es muy largo (máximo 1000 letras)'; end if;
  if char_length(coalesce(p_pantalla, '')) > 80 then raise exception 'El nombre de la pantalla es muy largo'; end if;
  if char_length(coalesce(p_version, '')) > 20 then raise exception 'La versión es muy larga'; end if;
  perform public.usar_tope('reportes', 1);
  insert into public.reportes (persona_id, texto, pantalla, version)
  values (v_yo, v_t, nullif(trim(p_pantalla), ''), nullif(trim(p_version), '')) returning id into v_id;
  return v_id;
end $$;
revoke all on function public.reportar_problema(text, text, text) from public, anon;
grant execute on function public.reportar_problema(text, text, text) to authenticated;

-- Términos: viven en personas (es lo que la app lee al entrar).
alter table public.personas add column terminos_aceptados_en timestamptz, add column terminos_version text;

create function public.aceptar_terminos(p_version text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_v text := trim(coalesce(p_version, ''));
begin
  if v_v = '' or char_length(v_v) > 20 then raise exception 'Versión de términos no válida'; end if;
  update public.personas set terminos_aceptados_en = now(), terminos_version = v_v where id = v_yo;
end $$;
revoke all on function public.aceptar_terminos(text) from public, anon;
grant execute on function public.aceptar_terminos(text) to authenticated;
