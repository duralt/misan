-- Reporte de fallo de quien todavía no ha entrado (pide su código por correo): reportar_problema exige sesión y a anon se le niega.
-- Esta función es una puerta abierta a cualquiera: solo guarda errores técnicos (origen 'error') sin persona, con tope por visitante (huella) y topes generales.
-- Los topes cuentan solo los reportes sin persona; el tope por persona (usar_tope) no aplica porque no hay persona.
-- Las filas quedan con de_prueba = false (no hay cuenta que mirar) y cuentan en errores_app del resumen; reportes_para_revisar y admin_reportes ya aceptan persona nula.
-- Protección contra envíos en masa: cada visitante se identifica solo por una huella (hash con sal secreta de su dirección).
-- La dirección real llega en la cabecera X-Misan-Ip (la pone Caddy; el cliente no la puede falsificar) y NUNCA se guarda.
create table public.reportes_sal (sal text not null);
insert into public.reportes_sal (sal) select gen_random_uuid()::text || gen_random_uuid()::text where not exists (select 1 from public.reportes_sal);
alter table public.reportes_sal enable row level security;
revoke all on public.reportes_sal from public, anon, authenticated;

create table public.reportes_ritmo (huella text not null, creado timestamptz not null default now());
create index reportes_ritmo_huella_creado_idx on public.reportes_ritmo (huella, creado);
alter table public.reportes_ritmo enable row level security;
revoke all on public.reportes_ritmo from public, anon, authenticated;

-- Para que contar los topes generales sea barato.
create index reportes_sin_persona_creado_idx on public.reportes (creado) where persona_id is null;

create function public.huella_del_visitante() returns text
language plpgsql stable security definer set search_path = '' as $$
declare v_dir text; v_sal text;
begin
  begin
    v_dir := nullif(trim(coalesce((nullif(current_setting('request.headers', true), '')::jsonb) ->> 'x-misan-ip', '')), '');
  exception when others then
    v_dir := null;
  end;
  v_dir := coalesce(v_dir, 'sin-direccion');
  select s.sal into v_sal from public.reportes_sal s limit 1;
  return encode(sha256(convert_to(coalesce(v_sal, '') || '|' || v_dir, 'UTF8')), 'hex');
end $$;
revoke all on function public.huella_del_visitante() from public, anon, authenticated;

create function public.limpiar_reportes_ritmo() returns integer
language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  delete from public.reportes_ritmo where creado < now() - interval '2 days';
  get diagnostics v_n = row_count;
  return v_n;
end $$;
revoke all on function public.limpiar_reportes_ritmo() from public, anon, authenticated;

-- Programación diaria (3 a. m. en RD = 07:00 UTC). Si pg_cron no está disponible, la migración sigue y se avisa.
do $$
begin
  create extension if not exists pg_cron;
  perform cron.schedule('limpiar-reportes-ritmo', '0 7 * * *', 'select public.limpiar_reportes_ritmo()');
exception when others then
  raise notice 'pg_cron no está disponible (%): programar limpiar_reportes_ritmo() desde el servidor', sqlerrm;
end;
$$;

-- Devuelve 'recibido' o 'tope' (frenado: no se guarda nada, ni siquiera el intento).
create function public.reportar_fallo_sin_sesion(p_detalle text, p_pantalla text default null, p_version text default null) returns text
language plpgsql security definer set search_path = '' as $$
declare v_d text := nullif(trim(coalesce(p_detalle, '')), ''); v_h text;
begin
  if v_d is null then raise exception 'Falta el detalle del error'; end if;
  if char_length(v_d) > 2000 then raise exception 'El detalle es muy largo (máximo 2000 letras)'; end if;
  if char_length(coalesce(p_pantalla, '')) > 80 then raise exception 'El nombre de la pantalla es muy largo'; end if;
  if char_length(coalesce(p_version, '')) > 20 then raise exception 'La versión es muy larga'; end if;
  -- Tope por visitante (huella): 3 en 10 minutos y 10 en 24 horas.
  v_h := public.huella_del_visitante();
  if (select count(*) from public.reportes_ritmo t where t.huella = v_h and t.creado > now() - interval '10 minutes') >= 3 then return 'tope'; end if;
  if (select count(*) from public.reportes_ritmo t where t.huella = v_h and t.creado > now() - interval '24 hours') >= 10 then return 'tope'; end if;
  -- Topes generales, por si llegan desde muchas direcciones: 10 por minuto y 300 por día.
  if (select count(*) from public.reportes r where r.persona_id is null and r.origen = 'error' and r.creado > now() - interval '1 minute') >= 10 then return 'tope'; end if;
  if (select count(*) from public.reportes r where r.persona_id is null and r.origen = 'error' and r.creado > now() - interval '1 day') >= 300 then return 'tope'; end if;
  insert into public.reportes_ritmo (huella) values (v_h);
  insert into public.reportes (persona_id, texto, pantalla, version, detalle, origen)
  values (null, '(antes de entrar)', nullif(trim(p_pantalla), ''), nullif(trim(p_version), ''), v_d, 'error');
  return 'recibido';
end $$;
revoke all on function public.reportar_fallo_sin_sesion(text, text, text) from public;
grant execute on function public.reportar_fallo_sin_sesion(text, text, text) to anon, authenticated;

-- admin_reportes: la definición vigente (20261214180000_back_office.sql) más 'detalle' y 'origen' en cada fila.
create or replace function public.admin_reportes(p_estado text default 'abierto', p_limite integer default 50, p_desde integer default 0) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_e text := nullif(trim(coalesce(p_estado, '')), ''); v_l int := greatest(1, least(coalesce(p_limite, 50), 200)); v_d int := greatest(0, coalesce(p_desde, 0)); v jsonb;
begin
  perform public.admin_exigir('reportes', 1::smallint);
  if p_estado is not null and (v_e is null or v_e not in ('abierto', 'visto', 'resuelto')) then raise exception 'dato_invalido'; end if;
  select jsonb_build_object(
    'total', (select count(*) from public.reportes r where v_e is null or r.estado = v_e),
    'filas', coalesce((select jsonb_agg(jsonb_build_object(
        'id', x.id, 'creado', x.creado, 'texto', x.texto, 'pantalla', x.pantalla, 'version', x.version, 'estado', x.estado,
        'nota_interna', x.nota_interna, 'persona', jsonb_build_object('id', x.persona_id, 'nombre', x.nombre), 'de_prueba', x.de_prueba,
        'detalle', x.detalle, 'origen', x.origen)
        order by x.creado desc, x.id)
      from (select r.id, r.creado, r.texto, r.pantalla, r.version, r.estado, r.nota_interna, r.persona_id, r.de_prueba, r.detalle, r.origen,
                   nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '') as nombre
              from public.reportes r left join public.personas pe on pe.id = r.persona_id
             where v_e is null or r.estado = v_e
             order by r.creado desc, r.id limit v_l offset v_d) x), '[]'::jsonb)) into v;
  return v;
end $$;
