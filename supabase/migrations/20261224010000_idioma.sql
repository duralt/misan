-- 0.45.0 · La app en tres idiomas: el idioma de cada persona (`es`, `en` o `fr`; por defecto `es`).
-- Diseño: docs/superpowers/specs/2026-12-23-app-en-tres-idiomas-0450.md

-- Se lee como el resto de `personas` (política personas_ver); solo se escribe con poner_idioma:
-- el update directo de authenticated es por columnas y esta no está en la lista.
alter table public.personas add column idioma text not null default 'es' check (idioma in ('es', 'en', 'fr'));

-- Sin fila todavía → 'es'. Sin sesión, como las demás: quien() lo dice.
create function public.mi_idioma() returns text
language plpgsql stable security definer set search_path = '' as $$
declare v_yo uuid := public.quien();
begin
  return coalesce((select pe.idioma from public.personas pe where pe.id = v_yo), 'es');
end;
$$;

-- Sin fila todavía (cuenta recién creada) no hace nada.
create function public.poner_idioma(p_idioma text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien();
begin
  if p_idioma is null or p_idioma not in ('es', 'en', 'fr') then
    raise exception 'Ese idioma no está disponible.';
  end if;
  update public.personas set idioma = p_idioma where id = v_yo;
end;
$$;

revoke all on function public.mi_idioma(), public.poner_idioma(text) from public, anon;
grant execute on function public.mi_idioma(), public.poner_idioma(text) to authenticated;
