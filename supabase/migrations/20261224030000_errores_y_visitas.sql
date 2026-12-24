-- Errores de la app y visitas sin cookies ni terceros (0.45.2, fases 1 y 2).
-- Ninguna de estas tablas guarda nombres, correos, teléfonos, montos ni direcciones IP. Solo se entra por las funciones.

-- ===== 1. Tablas =====
-- Un error por huella y día.
create table public.errores_app (
  id bigint generated always as identity primary key,
  dia date not null,
  huella text not null,
  version text not null,
  plataforma text not null check (plataforma in ('web', 'android')),
  ruta text not null,
  mensaje text not null,
  pila text not null,
  veces integer not null default 1,
  primera timestamptz not null default now(),
  ultima timestamptz not null default now(),
  unique (dia, huella)
);
-- Qué cuentas lo vieron (solo para contarlas). Se van con la cuenta.
create table public.errores_app_personas (
  error_id bigint not null references public.errores_app(id) on delete cascade,
  persona_id uuid not null references public.personas(id) on delete cascade,
  primary key (error_id, persona_id)
);
create index errores_app_personas_persona on public.errores_app_personas (persona_id);

create table public.visitas_dia (
  dia date not null,
  sitio text not null check (sitio in ('portada', 'app')),
  ruta text not null,
  idioma text not null check (idioma in ('es', 'en', 'fr')),
  origen text not null default '',
  visitas integer not null check (visitas >= 1),
  personas integer not null check (personas >= 0),
  primary key (dia, sitio, ruta, idioma, origen)
);

alter table public.errores_app enable row level security;
alter table public.errores_app_personas enable row level security;
alter table public.visitas_dia enable row level security;
revoke all on public.errores_app, public.errores_app_personas, public.visitas_dia from public, anon, authenticated, service_role;

-- ===== 2. Auxiliares (internos) =====
-- La ruta sin consulta, sin identificadores (uuid y códigos de invitación) y recortada.
create function public.ruta_sin_datos(p_ruta text) returns text language sql immutable security definer set search_path = '' as $$
  select left(regexp_replace(regexp_replace(
           split_part(left(coalesce(p_ruta, ''), 2000), '?', 1),
           '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}', ':id', 'g'),
           '/(u|p|d)/[^/#]+', '/\1/:id', 'g'), 120);
$$;
-- Por si un mensaje o una pila trae un enlace o un dato: se cambia antes de guardar.
create function public.texto_sin_datos(p_texto text) returns text language sql immutable security definer set search_path = '' as $$
  select regexp_replace(regexp_replace(regexp_replace(regexp_replace(regexp_replace(
           coalesce(p_texto, ''),
           '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}', ':id', 'g'),
           '/(u|p|d)/[A-Za-z0-9_-]{6,}(?![A-Za-z0-9_.-])', '/\1/:id', 'g'),
           '(token|code|apikey|key)=[^&[:space:]]+', '\1=:id', 'g'),
           '[A-Za-z0-9._%+-]{1,64}@[A-Za-z0-9-]{1,63}(\.[A-Za-z0-9-]{1,63}){1,5}', ':correo', 'g'),
           '\+?[0-9]{3}[0-9 -]{4,}[0-9]{3}', ':num', 'g');
$$;

-- ===== 3. anotar_error_app: nunca lanza =====
create function public.anotar_error_app(p_version text, p_plataforma text, p_ruta text, p_mensaje text, p_pila text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_version text; v_plataforma text; v_ruta text; v_mensaje text; v_pila text; v_huella text; v_id bigint;
  v_dia date := public.hoy_rd();
begin
  v_version := left(coalesce(p_version, ''), 40);
  v_plataforma := case when p_plataforma = 'android' then 'android' else 'web' end;
  v_ruta := public.ruta_sin_datos(p_ruta);
  -- se recorta antes de buscar patrones para que un texto enorme no cueste nada
  v_mensaje := left(public.texto_sin_datos(left(coalesce(p_mensaje, ''), 600)), 300);
  v_pila := left(public.texto_sin_datos(left(coalesce(p_pila, ''), 4000)), 2000);
  v_huella := md5(v_version || E'\n' || v_plataforma || E'\n' || v_mensaje || E'\n' || split_part(v_pila, E'\n', 1));

  update public.errores_app e set veces = e.veces + 1, ultima = now()
   where e.dia = v_dia and e.huella = v_huella returning e.id into v_id;
  if v_id is null then
    -- de uno en uno: el tope de 200 no se pasa aunque lleguen juntos
    perform pg_advisory_xact_lock(hashtext('errores_app'));
    if (select count(*) from public.errores_app e where e.dia = v_dia) >= 200
       and not exists (select 1 from public.errores_app e where e.dia = v_dia and e.huella = v_huella) then
      return;
    end if;
    insert into public.errores_app as e (dia, huella, version, plataforma, ruta, mensaje, pila)
    values (v_dia, v_huella, v_version, v_plataforma, v_ruta, v_mensaje, v_pila)
    on conflict (dia, huella) do update set veces = e.veces + 1, ultima = now()
    returning e.id into v_id;
  end if;

  insert into public.errores_app_personas (error_id, persona_id)
  select v_id, pe.id from public.personas pe where pe.id = auth.uid()
  on conflict do nothing;
exception when others then
  null;  -- anotar un error no puede causar otro
end $$;

-- ===== 4. anotar_visitas: solo el servidor =====
create function public.anotar_visitas(p_filas jsonb) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  f jsonb; v_buenas jsonb := '[]'::jsonb; v_dia date; v_v numeric; v_p numeric; v_ruta text; v_origen text; v_n integer;
begin
  if p_filas is null or jsonb_typeof(p_filas) <> 'array' then return 0; end if;
  for f in select x.value from jsonb_array_elements(p_filas) x loop
    begin
      if jsonb_typeof(f) <> 'object'
         or coalesce(f ->> 'dia', '') !~ '^\d{4}-\d{2}-\d{2}$'
         or coalesce(f ->> 'sitio', '') not in ('portada', 'app')
         or coalesce(f ->> 'idioma', '') not in ('es', 'en', 'fr')
         or coalesce(jsonb_typeof(f -> 'ruta'), '') <> 'string'
         or coalesce(jsonb_typeof(f -> 'origen'), 'null') not in ('string', 'null')
         or coalesce(jsonb_typeof(f -> 'visitas'), '') <> 'number'
         or coalesce(jsonb_typeof(f -> 'personas'), '') <> 'number' then
        continue;
      end if;
      v_dia := (f ->> 'dia')::date;
      v_v := (f ->> 'visitas')::numeric;
      v_p := (f ->> 'personas')::numeric;
      v_ruta := public.ruta_sin_datos(f ->> 'ruta');
      v_origen := lower(trim(split_part(left(coalesce(f ->> 'origen', ''), 500), '?', 1)));
      if position('@' in v_origen) > 0 then v_origen := ''; end if;
      if v_dia > public.hoy_rd() + 1 or left(v_ruta, 1) <> '/'
         or v_v <> trunc(v_v) or v_p <> trunc(v_p) or v_v < 1 or v_v > 100000000 or v_p < 0 or v_p > v_v then
        continue;
      end if;
      v_buenas := v_buenas || jsonb_build_object('dia', v_dia, 'sitio', f ->> 'sitio', 'ruta', v_ruta,
        'idioma', f ->> 'idioma', 'origen', left(v_origen, 100), 'visitas', v_v::integer, 'personas', v_p::integer);
    exception when others then
      continue;  -- fila mala (p. ej. 30 de febrero): se descarta
    end;
  end loop;

  -- Dos filas del mismo envío con la misma clave (p. ej. dos códigos que quedan «:id») se suman;
  -- lo que ya estaba guardado con esa clave se reemplaza, así reenviar un día no duplica.
  insert into public.visitas_dia (dia, sitio, ruta, idioma, origen, visitas, personas)
  select r.dia, r.sitio, r.ruta, r.idioma, r.origen, sum(r.visitas)::integer, sum(r.personas)::integer
    from jsonb_to_recordset(v_buenas) r(dia date, sitio text, ruta text, idioma text, origen text, visitas integer, personas integer)
   group by 1, 2, 3, 4, 5
  on conflict (dia, sitio, ruta, idioma, origen) do update set visitas = excluded.visitas, personas = excluded.personas;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- ===== 5. Lecturas del panel =====
create function public.admin_errores_app(p_dias integer default 7) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_desde date := public.hoy_rd() - (greatest(1, least(coalesce(p_dias, 7), 90)) - 1); v jsonb;
begin
  perform public.admin_exigir('reportes', 1::smallint);
  with grupo as (
    select e.huella, sum(e.veces) as veces, min(e.primera) as primera, max(e.ultima) as ultima,
           (array_agg(e.id order by e.ultima desc, e.id desc))[1] as id,
           array_agg(e.id) as ids
      from public.errores_app e where e.dia >= v_desde group by e.huella
  )
  select jsonb_build_object(
    'total', (select count(*) from grupo),
    'filas', coalesce((select jsonb_agg(jsonb_build_object(
        'mensaje', e.mensaje, 'pila', e.pila, 'version', e.version, 'plataforma', e.plataforma, 'ruta', e.ruta,
        'veces', g.veces,
        'personas', (select count(distinct p.persona_id) from public.errores_app_personas p where p.error_id = any (g.ids)),
        'primera', g.primera, 'ultima', g.ultima) order by g.ultima desc, g.id desc)
      from (select * from grupo order by ultima desc, id desc limit 200) g
      join public.errores_app e on e.id = g.id), '[]'::jsonb)
  ) into v;
  return v;
end $$;

create function public.admin_visitas(p_dias integer default 30) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_hasta date := public.hoy_rd(); v_desde date; v jsonb;
begin
  perform public.admin_exigir('resumen', 1::smallint);
  v_desde := v_hasta - (greatest(1, least(coalesce(p_dias, 30), 400)) - 1);
  with base as (select * from public.visitas_dia d where d.dia between v_desde and v_hasta)
  select jsonb_build_object(
    'desde', v_desde,
    'hasta', v_hasta,
    'por_dia', coalesce((select jsonb_agg(jsonb_build_object('dia', x.dia, 'sitio', x.sitio, 'visitas', x.visitas, 'personas', x.personas)
                                          order by x.dia, x.sitio)
                  from (select dia, sitio, sum(visitas) as visitas, sum(personas) as personas from base group by dia, sitio) x), '[]'::jsonb),
    'rutas', coalesce((select jsonb_agg(jsonb_build_object('sitio', x.sitio, 'ruta', x.ruta, 'visitas', x.visitas, 'personas', x.personas)
                                        order by x.visitas desc, x.sitio, x.ruta)
                  from (select sitio, ruta, sum(visitas) as visitas, sum(personas) as personas from base
                         group by sitio, ruta order by 3 desc, sitio, ruta limit 20) x), '[]'::jsonb),
    'origenes', coalesce((select jsonb_agg(jsonb_build_object('origen', x.origen, 'visitas', x.visitas, 'personas', x.personas)
                                           order by x.visitas desc, x.origen)
                  from (select origen, sum(visitas) as visitas, sum(personas) as personas from base
                         group by origen order by 2 desc, origen limit 20) x), '[]'::jsonb)
  ) into v;
  return v;
end $$;

-- ===== 6. Limpieza: los errores duran 90 días =====
create function public.limpiar_errores_app() returns integer
language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  delete from public.errores_app where dia < public.hoy_rd() - 90;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Programación diaria (3:10 a. m. en RD). Si pg_cron no está disponible, la migración sigue y se avisa.
do $$
begin
  create extension if not exists pg_cron;
  perform cron.schedule('limpiar-errores-app', '10 7 * * *', 'select public.limpiar_errores_app()');
exception when others then
  raise notice 'pg_cron no está disponible (%): programar limpiar_errores_app() desde el servidor', sqlerrm;
end;
$$;

-- ===== 7. Permisos =====
revoke all on function public.ruta_sin_datos(text), public.texto_sin_datos(text), public.limpiar_errores_app()
  from public, anon, authenticated;
revoke all on function public.anotar_error_app(text, text, text, text, text) from public;
grant execute on function public.anotar_error_app(text, text, text, text, text) to anon, authenticated;
revoke all on function public.anotar_visitas(jsonb) from public, anon, authenticated;
grant execute on function public.anotar_visitas(jsonb) to service_role;
revoke all on function public.admin_errores_app(integer), public.admin_visitas(integer) from public, anon;
grant execute on function public.admin_errores_app(integer), public.admin_visitas(integer) to authenticated;
