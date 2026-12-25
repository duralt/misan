-- Topes de subida por persona, segundo factor en las funciones de administración, correo de soporte y permisos de ayudas internas.

-- ===== 1. Subidas: topes por persona (día de Santo Domingo) y de espacio guardado =====
-- Como los demás topes: se le puede subir a una cuenta concreta en topes_personas.
insert into public.topes_limites (tipo, limite, descripcion) values
  ('archivos', 60, '60 fotos y comprobantes'),
  ('archivos_bytes', 15728640, '15 MB en fotos y comprobantes'),
  ('archivos_total', 314572800, '300 MB guardados');

create function public.topar_archivo() returns trigger language plpgsql security definer set search_path = '' as $$
declare v_carpeta text := split_part(new.name, '/', 1); v_p uuid; v_dia date := (now() at time zone 'America/Santo_Domingo')::date;
        v_tam bigint; r record; v_n bigint;
begin
  if new.bucket_id not in ('capturas', 'fotos') then return null; end if;
  if tg_op = 'UPDATE' then
    if new.bucket_id = old.bucket_id and new.metadata is not distinct from old.metadata then return null; end if;
  end if;
  if v_carpeta !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return null; end if;
  select pe.id into v_p from public.personas pe where pe.id = v_carpeta::uuid;
  if v_p is null then return null; end if;
  v_tam := coalesce((new.metadata ->> 'size')::bigint, 0);

  for r in
    select tl.tipo, coalesce(tp.limite, tl.limite) as limite, tl.descripcion
      from public.topes_limites tl left join public.topes_personas tp on tp.tipo = tl.tipo and tp.persona_id = v_p
     where tl.tipo in ('archivos', 'archivos_bytes', 'archivos_total')
     order by tl.tipo
  loop
    if r.tipo = 'archivos_total' then
      if v_tam > 0 then
        select coalesce(sum((o.metadata ->> 'size')::bigint), 0) into v_n from storage.objects o
         where o.bucket_id in ('capturas', 'fotos')
           and o.name collate "C" >= v_carpeta || '/' and o.name collate "C" < v_carpeta || '0';
        if v_n > r.limite then raise exception 'Llenaste tu espacio para fotos y comprobantes.'; end if;
      end if;
    else
      insert into public.topes_diarios as t (persona_id, dia, tipo, n)
      values (v_p, v_dia, r.tipo, case when r.tipo = 'archivos' then 1 else v_tam end)
      on conflict (persona_id, dia, tipo) do update set n = t.n + excluded.n returning t.n into v_n;
      if v_n > r.limite then
        raise exception 'Llegaste al tope de hoy (%). Mañana puedes seguir.', r.descripcion;
      end if;
    end if;
  end loop;
  return null;
end $$;
revoke all on function public.topar_archivo() from public, anon, authenticated;

-- «after»: con una subida que reemplaza, solo cuenta una vez.
create trigger misan_topes_al_subir after insert on storage.objects
  for each row execute function public.topar_archivo();
create trigger misan_topes_al_reemplazar after update of bucket_id, name, metadata on storage.objects
  for each row execute function public.topar_archivo();

-- ===== 2. El panel exige segundo factor =====
create function public.admin_exigir_segundo_paso() returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce(auth.jwt() ->> 'aal', 'aal1') <> 'aal2' then raise exception 'falta_segundo_paso'; end if;
end $$;
revoke all on function public.admin_exigir_segundo_paso() from public, anon, authenticated;

create or replace function public.marcar_reporte(p_reporte uuid, p_estado text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  perform public.admin_exigir_segundo_paso();
  if p_estado is null or p_estado not in ('abierto', 'visto', 'resuelto') then raise exception 'Estado de reporte no válido'; end if;
  update public.reportes set estado = p_estado where id = p_reporte;
  if not found then raise exception 'Ese reporte no existe'; end if;
end $$;

create or replace function public.reportes_para_revisar(p_estado text DEFAULT 'abierto'::text, p_limite integer DEFAULT 100, p_origen text DEFAULT NULL::text, p_con_prueba boolean DEFAULT false)
 RETURNS TABLE(id uuid, creado timestamp with time zone, texto text, pantalla text, version text, estado text, de_nombre text, detalle text, origen text, de_prueba boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  perform public.admin_exigir_segundo_paso();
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

create or replace function public.opiniones_para_revisar(p_limite integer DEFAULT 200, p_con_prueba boolean DEFAULT false)
 RETURNS TABLE(creado timestamp with time zone, puntaje smallint, comentario text, momento text, version text, de_nombre text, de_prueba boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  perform public.admin_exigir_segundo_paso();
  return query
    select o.creado, o.puntaje, o.comentario, o.momento, o.version,
           nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), ''), o.de_prueba
      from public.opiniones o left join public.personas pe on pe.id = o.persona_id
     where coalesce(p_con_prueba, false) or not o.de_prueba
     order by o.creado desc, o.id
     limit greatest(1, least(coalesce(p_limite, 200), 1000));
end $function$;

create or replace function public.resumen_opiniones(p_con_prueba boolean DEFAULT false)
 RETURNS TABLE(cuantas integer, promedio numeric, con_1 integer, con_2 integer, con_3 integer, con_4 integer, con_5 integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.quien();
  if not public.soy_admin() then raise exception 'Solo para quien administra MiSan'; end if;
  perform public.admin_exigir_segundo_paso();
  return query
    select count(*)::int, round(avg(o.puntaje), 2), (count(*) filter (where o.puntaje = 1))::int, (count(*) filter (where o.puntaje = 2))::int,
           (count(*) filter (where o.puntaje = 3))::int, (count(*) filter (where o.puntaje = 4))::int, (count(*) filter (where o.puntaje = 5))::int
      from public.opiniones o where coalesce(p_con_prueba, false) or not o.de_prueba;
end $function$;

-- ===== 3. El correo de la ficha es siempre el de la cuenta =====
revoke update (correo) on public.personas_privado from authenticated;
update public.personas_privado pp set correo = u.email from auth.users u
 where u.id = pp.persona_id and pp.correo is distinct from u.email;

create function public.copiar_correo() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.personas_privado set correo = new.email where persona_id = new.id;
  return new;
end $$;
revoke all on function public.copiar_correo() from public, anon, authenticated;
create trigger correo_cambiado after update of email on auth.users
  for each row when (old.email is distinct from new.email) execute function public.copiar_correo();

-- ===== 4. Ayudas internas: solo las usan otras funciones =====
revoke execute on function public.quien_corto(uuid), public.san_nombre(uuid), public.cuota_en(uuid, text) from authenticated;
