-- DB27: guardar si un reporte u opinión es de una cuenta de prueba AL CREARLO (no buscarlo después: al borrarse la cuenta el reporte quedaba huérfano y contaba como de una persona real).
alter table public.reportes add column de_prueba boolean not null default false;
alter table public.opiniones add column de_prueba boolean not null default false;

update public.reportes set de_prueba = true where persona_id is null or public.es_cuenta_de_prueba(persona_id);
update public.opiniones set de_prueba = true where public.es_cuenta_de_prueba(persona_id);
-- los huérfanos de pruebas viejas ya no sirven
delete from public.reportes where de_prueba and persona_id is null;

-- Cuenta de prueba borrada = sus reportes y opiniones se van (antes de que el FK los deje huérfanos). Una persona real que borra su cuenta deja su reporte, sin nombre.
create function public.limpiar_de_prueba_al_borrar() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  delete from public.reportes where persona_id = old.id and de_prueba;
  delete from public.opiniones where persona_id = old.id and de_prueba;
  return old;
end $$;
revoke all on function public.limpiar_de_prueba_al_borrar() from public, anon, authenticated;
create trigger personas_limpiar_de_prueba before delete on public.personas for each row execute function public.limpiar_de_prueba_al_borrar();

CREATE OR REPLACE FUNCTION public.reportar_problema(p_texto text, p_pantalla text DEFAULT NULL::text, p_version text DEFAULT NULL::text, p_detalle text DEFAULT NULL::text, p_origen text DEFAULT 'persona'::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  insert into public.reportes (persona_id, texto, pantalla, version, detalle, origen, de_prueba)
  values (v_yo, v_t, nullif(trim(p_pantalla), ''), nullif(trim(p_version), ''), v_d, v_o, public.es_cuenta_de_prueba(v_yo)) returning id into v_id;
  return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.opinar(p_puntaje smallint, p_comentario text DEFAULT NULL::text, p_momento text DEFAULT NULL::text, p_version text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_yo uuid := public.quien(); v_id uuid; v_c text := nullif(trim(coalesce(p_comentario, '')), '');
begin
  if p_puntaje is null or p_puntaje not between 1 and 5 then raise exception 'El puntaje va de 1 a 5'; end if;
  if char_length(coalesce(v_c, '')) > 1000 then raise exception 'El comentario es muy largo (máximo 1000 letras)'; end if;
  if char_length(coalesce(p_momento, '')) > 40 then raise exception 'El momento es muy largo'; end if;
  if char_length(coalesce(p_version, '')) > 20 then raise exception 'La versión es muy larga'; end if;
  perform public.usar_tope('opiniones', 1);
  insert into public.opiniones (persona_id, puntaje, comentario, momento, version, de_prueba)
  values (v_yo, p_puntaje, v_c, nullif(trim(p_momento), ''), nullif(trim(p_version), ''), public.es_cuenta_de_prueba(v_yo)) returning id into v_id;
  return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.reportes_para_revisar(p_estado text DEFAULT 'abierto'::text, p_limite integer DEFAULT 100, p_origen text DEFAULT NULL::text, p_con_prueba boolean DEFAULT false)
 RETURNS TABLE(id uuid, creado timestamp with time zone, texto text, pantalla text, version text, estado text, de_nombre text, detalle text, origen text, de_prueba boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  if p_estado is not null and p_estado not in ('abierto', 'visto', 'resuelto') then raise exception 'Estado de reporte no válido'; end if;
  if p_origen is not null and p_origen not in ('persona', 'error') then raise exception 'Origen de reporte no válido'; end if;
  return query
    select r.id, r.creado, r.texto, r.pantalla, r.version, r.estado,
           nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), ''), r.detalle, r.origen,
           r.de_prueba
      from public.reportes r left join public.personas pe on pe.id = r.persona_id
     where (p_estado is null or r.estado = p_estado)
       and (p_origen is null or r.origen = p_origen)
       and (coalesce(p_con_prueba, false) or not r.de_prueba)
     order by r.creado desc, r.id
     limit greatest(1, least(coalesce(p_limite, 100), 500));
end $function$;

CREATE OR REPLACE FUNCTION public.opiniones_para_revisar(p_limite integer DEFAULT 200, p_con_prueba boolean DEFAULT false)
 RETURNS TABLE(creado timestamp with time zone, puntaje smallint, comentario text, momento text, version text, de_nombre text, de_prueba boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  return query
    select o.creado, o.puntaje, o.comentario, o.momento, o.version,
           nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), ''), o.de_prueba
      from public.opiniones o left join public.personas pe on pe.id = o.persona_id
     where coalesce(p_con_prueba, false) or not o.de_prueba
     order by o.creado desc, o.id
     limit greatest(1, least(coalesce(p_limite, 200), 1000));
end $function$;

CREATE OR REPLACE FUNCTION public.resumen_opiniones(p_con_prueba boolean DEFAULT false)
 RETURNS TABLE(cuantas integer, promedio numeric, con_1 integer, con_2 integer, con_3 integer, con_4 integer, con_5 integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  return query
    select count(*)::int, round(avg(o.puntaje), 2), (count(*) filter (where o.puntaje = 1))::int, (count(*) filter (where o.puntaje = 2))::int,
           (count(*) filter (where o.puntaje = 3))::int, (count(*) filter (where o.puntaje = 4))::int, (count(*) filter (where o.puntaje = 5))::int
      from public.opiniones o where coalesce(p_con_prueba, false) or not o.de_prueba;
end $function$;

CREATE OR REPLACE FUNCTION public.resumen_admin()
 RETURNS TABLE(reportes_personas integer, errores_app integer, opiniones_7_dias integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  return query
    select (select count(*)::int from public.reportes r where r.estado = 'abierto' and r.origen = 'persona' and not r.de_prueba),
           (select count(*)::int from public.reportes r where r.estado = 'abierto' and r.origen = 'error' and not r.de_prueba),
           (select count(*)::int from public.opiniones o where o.creado >= now() - interval '7 days' and not o.de_prueba);
end $function$;
