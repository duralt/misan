-- MiSan · medio número, turno pedido exacto y sanes sin terminar (borradores).
-- Convierte sin borrar datos: las cantidades de números pasan a numeric(6,1) en múltiplos de 0.5.

-- =====================================================================
-- Quitar lo que se reemplaza (vista, funciones con firma vieja, turno pedido blando)
-- =====================================================================
drop view public.estado_cuotas;
drop function public.numeros_ocupados(uuid);
drop function public.ver_invitacion(text);
drop function public.unirse_con_clave(text, integer);
drop function public.asignar_numeros(uuid, integer);
drop function public.responder_renovacion(uuid, public.respuesta_renovacion, integer);
drop function public.invitar(uuid, text, text, integer, public.pedido_turno);
drop function public.agregar_invitado(uuid, text, text, integer, public.pedido_turno, uuid);
drop function public.pedir_turno(uuid, public.pedido_turno);
drop function public.armar_san(uuid, jsonb, jsonb);
alter table public.miembros drop column pedido;
drop type public.pedido_turno;

-- =====================================================================
-- D1 · Medio número
-- =====================================================================
alter table public.sanes add column medios boolean not null default false;

alter table public.miembros drop constraint if exists miembros_numeros_check;
alter table public.miembros alter column numeros type numeric(6,1);
alter table public.miembros add constraint miembros_numeros_check
  check (numeros > 0 and numeros * 2 = trunc(numeros * 2));

alter table public.cobros drop constraint if exists cobros_numeros_check;
alter table public.cobros alter column numeros type numeric(6,1);
alter table public.cobros add constraint cobros_numeros_check
  check (numeros > 0 and numeros * 2 = trunc(numeros * 2));

alter table public.plantilla_miembros alter column numeros type numeric(6,1);
alter table public.plantilla_miembros add constraint plantilla_miembros_numeros_check
  check (numeros > 0 and numeros * 2 = trunc(numeros * 2));

alter table public.respuestas_renovacion alter column numeros type numeric(6,1);
alter table public.respuestas_renovacion add constraint respuestas_renovacion_numeros_check
  check (numeros is null or (numeros > 0 and numeros * 2 = trunc(numeros * 2)));

-- D2 · el turno pedido ahora es por cobro: «puso a esa persona en esa fecha porque la pidió»
alter table public.cobros add column pedido boolean not null default false;

-- =====================================================================
-- Ayudas internas (sin permiso para la app)
-- =====================================================================
-- Un número para mostrar en mensajes: 3.0 -> 3, 0.5 -> 0.5
create function public.num_txt(p numeric) returns text
language sql immutable set search_path = '' as $$
  select trim_scale(p)::text;
$$;

-- Reglas de los números que se piden: más de cero y enteros o, con medios, múltiplos de 0.5.
create function public.revisar_numeros(p_medios boolean, p_numeros numeric) returns void
language plpgsql immutable set search_path = '' as $$
begin
  if p_numeros is null or p_numeros <= 0 then
    raise exception 'Los números tienen que ser más de cero';
  end if;
  if p_medios then
    if p_numeros * 2 <> trunc(p_numeros * 2) then raise exception 'Lo mínimo es medio número'; end if;
  elsif p_numeros <> trunc(p_numeros) then
    raise exception 'Este san no admite medio número';
  end if;
end;
$$;

-- Pesos enteros: si no da entero es un error, no se redondea.
create function public.a_pesos(p numeric) returns integer
language plpgsql immutable set search_path = '' as $$
begin
  if p is null or p <> trunc(p) then raise exception 'Ese monto no sale en pesos enteros'; end if;
  return p::integer;
end;
$$;

create function public.numeros_ocupados(p_san uuid) returns numeric
language sql stable security definer set search_path = '' as $$
  select coalesce(sum(m.numeros), 0)::numeric from public.miembros m
  where m.san_id = p_san and m.estado in ('invitado', 'activo');
$$;

create function public.agregar_invitado(p_san uuid, p_nombre text, p_tel text, p_numeros numeric,
                                        p_persona uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado)
  values (p_san, p_persona, trim(p_nombre), p_numeros, 'invitado')
  returning id into v_id;
  if p_tel is not null then
    insert into public.miembros_contacto (miembro_id, telefono) values (v_id, p_tel);
  end if;
  return v_id;
end;
$$;

-- =====================================================================
-- Funciones que reciben o muestran números
-- =====================================================================
create or replace function public.validar_reparto(p_san uuid, p_fechas jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  v_n integer;
  r record;
  v_total numeric;
begin
  select * into s from public.sanes where id = p_san;
  v_n := s.cupo / s.numeros_por_fecha;
  if p_fechas is null or jsonb_typeof(p_fechas) <> 'array' then
    raise exception 'El reparto no tiene el formato correcto';
  end if;
  if jsonb_array_length(p_fechas) <> v_n then
    raise exception 'El reparto tiene % fechas y el san necesita %', jsonb_array_length(p_fechas), v_n;
  end if;
  if (select count(distinct (e ->> 'n')::int) from jsonb_array_elements(p_fechas) e) <> v_n
     or (select min((e ->> 'n')::int) from jsonb_array_elements(p_fechas) e) <> 1
     or (select max((e ->> 'n')::int) from jsonb_array_elements(p_fechas) e) <> v_n then
    raise exception 'Las fechas tienen que numerarse del 1 al %, sin huecos', v_n;
  end if;
  if exists (select 1 from jsonb_array_elements(p_fechas) e where (e ->> 'fecha') is null) then
    raise exception 'Falta la fecha de una de las entregas';
  end if;
  if exists (
    select 1 from (
      select (e ->> 'fecha')::date as f,
             lag((e ->> 'fecha')::date) over (order by (e ->> 'n')::int) as antes
      from jsonb_array_elements(p_fechas) e
    ) x where x.antes is not null and x.f <= x.antes
  ) then
    raise exception 'Las fechas tienen que ir de la más cercana a la más lejana';
  end if;
  for r in
    select (e ->> 'n')::int as n,
           coalesce((select sum((c ->> 'numeros')::numeric) from jsonb_array_elements(e -> 'cobros') c), 0) as suma
    from jsonb_array_elements(p_fechas) e
    order by 1
  loop
    if r.suma <> s.numeros_por_fecha then
      raise exception 'La fecha % suma % números y tiene que sumar %', r.n, public.num_txt(r.suma), s.numeros_por_fecha;
    end if;
  end loop;
  if exists (
    select 1 from jsonb_array_elements(p_fechas) e, jsonb_array_elements(e -> 'cobros') c
    where coalesce((c ->> 'numeros')::numeric, 0) <= 0
       or coalesce(c ->> 'via', '') not in ('directo', 'organizadora')
  ) then
    raise exception 'Un cobro tiene números o forma de pago que no valen';
  end if;
  perform public.revisar_numeros(s.medios, (c ->> 'numeros')::numeric)
    from jsonb_array_elements(p_fechas) e, jsonb_array_elements(e -> 'cobros') c;
  if exists (
    select 1 from jsonb_array_elements(p_fechas) e, jsonb_array_elements(e -> 'cobros') c
    where not exists (
      select 1 from public.miembros m
      where m.id = (c ->> 'miembro')::uuid and m.san_id = p_san and m.estado = 'activo'
    )
  ) then
    raise exception 'Hay alguien en el reparto que no es de este san';
  end if;
  if exists (
    select 1 from jsonb_array_elements(p_fechas) e, jsonb_array_elements(e -> 'cobros') c
    group by (e ->> 'n'), (c ->> 'miembro') having count(*) > 1
  ) then
    raise exception 'Alguien aparece dos veces en la misma fecha';
  end if;
  for r in
    select m.nombre, m.numeros,
           coalesce((select sum((c ->> 'numeros')::numeric)
                     from jsonb_array_elements(p_fechas) e, jsonb_array_elements(e -> 'cobros') c
                     where (c ->> 'miembro')::uuid = m.id), 0)::numeric as total
    from public.miembros m
    where m.san_id = p_san and m.estado = 'activo'
  loop
    if r.total <> r.numeros then
      raise exception '% lleva % números en el reparto y tiene %', r.nombre, public.num_txt(r.total), public.num_txt(r.numeros);
    end if;
  end loop;
  select coalesce(sum(m.numeros), 0) into v_total
    from public.miembros m where m.san_id = p_san and m.estado = 'activo';
  if v_total <> s.cupo then
    raise exception 'Los números de los miembros suman % y el cupo es %', public.num_txt(v_total), s.cupo;
  end if;
exception
  when invalid_text_representation or invalid_datetime_format or datetime_field_overflow
       or invalid_parameter_value or numeric_value_out_of_range then
    raise exception 'El reparto no tiene el formato correcto';
end;
$function$;

create or replace function public.reparto_guardado(p_san uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'n', f.n,
      'fecha', f.fecha,
      'cobros', coalesce((
        select jsonb_agg(jsonb_build_object('miembro', c.miembro_id, 'numeros', c.numeros, 'via', c.via, 'pedido', c.pedido))
        from public.cobros c where c.fecha_id = f.id
      ), '[]'::jsonb)
    ) order by f.n
  ), '[]'::jsonb)
  from public.fechas f where f.san_id = p_san;
$function$;

create or replace function public.guardar_reparto(p_san uuid, p_fechas jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  e jsonb;
  c jsonb;
  v_fecha uuid;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza guarda el reparto';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se cambia el reparto'; end if;
  perform public.validar_reparto(p_san, p_fechas);
  delete from public.fechas where san_id = p_san;
  for e in select * from jsonb_array_elements(p_fechas) loop
    insert into public.fechas (san_id, n, fecha)
    values (p_san, (e ->> 'n')::smallint, (e ->> 'fecha')::date)
    returning id into v_fecha;
    for c in select * from jsonb_array_elements(e -> 'cobros') loop
      insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido)
      values (v_fecha, (c ->> 'miembro')::uuid, (c ->> 'numeros')::numeric, (c ->> 'via')::public.via_pago,
              coalesce((c ->> 'pedido')::boolean, false));
    end loop;
  end loop;
end;
$function$;

create or replace function public.crear_san(p jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_yo uuid := public.quien();
  v_nombre text;
  v_modalidad public.modalidad_san;
  v_frecuencia public.frecuencia_san;
  v_dias smallint[];
  v_cuota integer;
  v_cupo integer;
  v_npf integer;
  v_tope integer;
  v_ganancia integer;
  v_via public.via_pago;
  v_gracia smallint;
  v_orden public.orden_san;
  v_primer date;
  v_mis numeric;
  v_medios boolean;
  v_clave text;
  v_id uuid;
  v_mi_nombre text;
  v_tel text;
  d smallint;
begin
  begin
    v_nombre := trim(p ->> 'nombre');
    v_modalidad := (p ->> 'modalidad')::public.modalidad_san;
    v_frecuencia := (p ->> 'frecuencia')::public.frecuencia_san;
    v_dias := array(select x::smallint from jsonb_array_elements_text(p -> 'dias') x);
    v_cuota := (p ->> 'cuota')::integer;
    v_cupo := (p ->> 'cupo')::integer;
    v_npf := coalesce((p ->> 'numeros_por_fecha')::integer, 1);
    v_tope := (p ->> 'tope_por_persona')::integer;
    v_ganancia := coalesce((p ->> 'ganancia')::integer, 0);
    v_via := coalesce((p ->> 'pago_via')::public.via_pago, 'directo');
    v_gracia := coalesce((p ->> 'gracia_dias')::smallint, 1);
    v_orden := coalesce((p ->> 'orden')::public.orden_san, 'sorteo_app');
    v_primer := (p ->> 'primer_pago')::date;
    v_mis := coalesce((p ->> 'mis_numeros')::numeric, 1);
    v_medios := coalesce((p ->> 'medios')::boolean, false);
  exception when others then
    raise exception 'Revisa los datos del san';
  end;
  if v_nombre is null or char_length(v_nombre) not between 1 and 60 then
    raise exception 'Ponle un nombre al san (hasta 60 letras)';
  end if;
  if v_modalidad is null or v_frecuencia is null then raise exception 'Revisa los datos del san'; end if;
  if v_cuota is null or v_cuota <= 0 then raise exception 'La cuota tiene que ser mayor que cero'; end if;
  if v_cupo is null or v_cupo not between 2 and 1000 then
    raise exception 'El cupo va de 2 a 1000 números';
  end if;
  if v_npf <= 0 or v_cupo % v_npf <> 0 then
    raise exception 'El cupo tiene que ser múltiplo de los números por fecha';
  end if;
  if v_primer is null then raise exception 'Falta la fecha del primer pago'; end if;
  if cardinality(v_dias) < 1 then raise exception 'Faltan los días de pago'; end if;
  foreach d in array v_dias loop
    if d < 1 or d > (case when v_frecuencia = 'semanal' then 7 else 31 end) then
      raise exception 'Los días de pago no son válidos';
    end if;
  end loop;
  if v_frecuencia = 'quincenal' and cardinality(v_dias) <> 2 then
    raise exception 'Un san quincenal necesita dos días del mes';
  end if;
  if v_tope is not null and v_tope <= 0 then raise exception 'El tope tiene que ser mayor que cero'; end if;
  if v_mis <= 0 or v_mis > v_cupo or (v_tope is not null and v_mis > v_tope) then
    raise exception 'Tus números no valen para este san';
  end if;
  perform public.revisar_numeros(v_medios, v_mis);
  if v_medios and (v_cuota % 2 <> 0 or (v_cupo * v_cuota) % v_npf <> 0
                   or ((v_cupo * v_cuota) / v_npf) % 2 <> 0) then
    raise exception 'Con medio número, lo que paga cada número tiene que ser par';
  end if;

  loop
    v_clave := public.gen_clave();
    exit when not exists (select 1 from public.sanes where clave = v_clave);
  end loop;

  insert into public.sanes (nombre, modalidad, frecuencia, dias, cuota, cupo, numeros_por_fecha,
                            tope_por_persona, ganancia, pago_via, gracia_dias, orden, primer_pago,
                            clave, organizadora_id, medios)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo, v_medios)
  returning id into v_id;

  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Quien organiza'), pp.telefono
    into v_mi_nombre, v_tel
    from public.personas pe left join public.personas_privado pp on pp.persona_id = pe.id
   where pe.id = v_yo;

  declare v_m uuid;
  begin
    insert into public.miembros (san_id, persona_id, nombre, numeros, rol, estado, unido)
    values (v_id, v_yo, v_mi_nombre, v_mis, 'organizadora', 'activo', now())
    returning id into v_m;
    if v_tel is not null then
      insert into public.miembros_contacto (miembro_id, telefono, acepta_mensajes)
      values (v_m, v_tel, true);
    end if;
  end;

  insert into public.ajustes_recordatorios (san_id) values (v_id);
  return v_id;
end;
$function$;

create function public.ver_invitacion(p_clave text)
returns table (nombre text, modalidad public.modalidad_san, frecuencia public.frecuencia_san,
               cuota integer, cupo integer, organizadora text, lugares_libres numeric, medios boolean)
language sql stable security definer set search_path = '' as $$
  select s.nombre, s.modalidad, s.frecuencia, s.cuota, s.cupo,
         trim(pe.nombre || ' ' || pe.apellido),
         greatest(s.cupo - public.numeros_ocupados(s.id), 0),
         s.medios
  from public.sanes s
  join public.personas pe on pe.id = s.organizadora_id
  where s.clave = upper(trim(p_clave)) and s.estado = 'formando';
$$;

create function public.unirse_con_clave(p_clave text, p_numeros numeric DEFAULT 1)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_yo uuid := public.quien();
  s public.sanes;
  v_tel text;
  v_m public.miembros;
  v_id uuid;
  v_nombre text;
begin
  select * into s from public.sanes where clave = upper(trim(p_clave)) and estado = 'formando' for update;
  if not found then raise exception 'Esa clave no existe o el san ya empezó'; end if;
  select pp.telefono into v_tel from public.personas_privado pp where pp.persona_id = v_yo;
  select * into v_m from public.miembros m where m.san_id = s.id and m.persona_id = v_yo;
  if v_m.id is null and v_tel is not null then
    select m.* into v_m from public.miembros m
      join public.miembros_contacto c on c.miembro_id = m.id
     where m.san_id = s.id and m.persona_id is null and c.telefono = v_tel
     limit 1;
  end if;
  if v_m.id is not null then
    if v_m.estado = 'activo' then raise exception 'Ya estás en este san'; end if;
    if v_m.estado in ('rechazo', 'salio')
       and v_m.numeros > s.cupo - public.numeros_ocupados(s.id) then
      raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(s.id));
    end if;
    update public.miembros set persona_id = v_yo, estado = 'activo', unido = now() where id = v_m.id;
    return v_m.id;
  end if;
  perform public.revisar_numeros(s.medios, p_numeros);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', s.tope_por_persona;
  end if;
  if p_numeros > s.cupo - public.numeros_ocupados(s.id) then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(s.id));
  end if;
  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Sin nombre') into v_nombre
    from public.personas pe where pe.id = v_yo;
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado, unido)
  values (s.id, v_yo, v_nombre, p_numeros, 'activo', now())
  returning id into v_id;
  if v_tel is not null then
    insert into public.miembros_contacto (miembro_id, telefono) values (v_id, v_tel);
  end if;
  return v_id;
end;
$function$;

create function public.asignar_numeros(p_miembro uuid, p_numeros numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare m public.miembros; s public.sanes; v_otros numeric;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found then raise exception 'Ese miembro no existe'; end if;
  select * into s from public.sanes where id = m.san_id;
  if not public.es_organizadora(s.id) then raise exception 'Solo quien organiza asigna números'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se cambian los números'; end if;
  perform public.revisar_numeros(s.medios, p_numeros);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', s.tope_por_persona;
  end if;
  v_otros := public.numeros_ocupados(s.id)
             - case when m.estado in ('invitado', 'activo') then m.numeros else 0 end;
  if p_numeros > s.cupo - v_otros then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - v_otros);
  end if;
  update public.miembros set numeros = p_numeros where id = p_miembro;
end;
$function$;

create or replace function public.activar_san(p_san uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede empezar el san';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado = 'invitado') then
    raise exception 'Falta gente por responder la invitación';
  end if;
  if s.orden = 'rifa_cada_entrega' then
    -- Sin reparto: cada entrega se rifa después. Solo hay que tener las fechas y el cupo lleno.
    if public.numeros_ocupados(p_san) <> s.cupo then
      raise exception 'Los números de los miembros suman % y el cupo es %',
        public.num_txt(public.numeros_ocupados(p_san)), s.cupo;
    end if;
    if not exists (select 1 from public.fechas f where f.san_id = p_san) then
      insert into public.fechas (san_id, n, fecha)
      select p_san, t.i::smallint, t.d
        from unnest(public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias,
                                           s.cupo / s.numeros_por_fecha)) with ordinality as t(d, i);
    end if;
  else
    perform public.validar_reparto(p_san, public.reparto_guardado(p_san));
  end if;
  update public.sanes set estado = 'activo' where id = p_san;
end;
$function$;

create function public.responder_renovacion(p_san uuid, p_respuesta respuesta_renovacion, p_numeros numeric DEFAULT NULL::numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_ren uuid;
  v_yo uuid;
  s public.sanes;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  select m.id into v_yo from public.miembros m
   where m.san_id = p_san and m.persona_id = auth.uid() and m.estado = 'activo';
  if v_yo is null then raise exception 'No eres miembro de este san'; end if;
  select r.id into v_ren from public.renovaciones r where r.san_id = p_san;
  if v_ren is null then raise exception 'Todavía no preguntan por el próximo san'; end if;
  if p_respuesta = 'si_otra' then
    if p_numeros is null or p_numeros <= 0 then raise exception 'Di cuántos números quieres'; end if;
    perform public.revisar_numeros(s.medios, p_numeros);
    if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
      raise exception 'Pasa el tope de % por persona', s.tope_por_persona;
    end if;
  end if;
  insert into public.respuestas_renovacion (renovacion_id, miembro_id, respuesta, numeros)
  values (v_ren, v_yo, p_respuesta, case when p_respuesta = 'si_otra' then p_numeros end)
  on conflict (renovacion_id, miembro_id) do update
    set respuesta = excluded.respuesta, numeros = excluded.numeros, respondida = now();
end;
$function$;

create or replace function public.enviar_pago(p_fecha uuid, p_para_miembro uuid, p_monto integer, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_yo uuid;
  v_san uuid;
  s public.sanes;
  m public.miembros;
  v_debe integer;
  v_ya integer;
  v_falta integer;
  v_pago uuid;
  v_estado public.estado_pago;
  v_para_persona uuid;
begin
  perform public.quien();
  v_yo := public.pagar_a(p_fecha, p_para_miembro);
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o
                    where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  select f.san_id into v_san from public.fechas f where f.id = p_fecha;
  select * into s from public.sanes where id = v_san;
  if s.estado <> 'activo' then raise exception 'El san todavía no está activo'; end if;
  select * into m from public.miembros where id = v_yo;
  if p_monto is null or p_monto <= 0 then raise exception 'El monto tiene que ser mayor que cero'; end if;
  -- Debe sus números por la cuota, menos lo que cobra en esa fecha (cobro por número = cupo × cuota / números por fecha).
  v_debe := public.a_pesos(greatest(
    s.cuota * m.numeros
      - coalesce((select sum(c.numeros) from public.cobros c
                   where c.fecha_id = p_fecha and c.miembro_id = v_yo), 0)
        * (s.cupo * s.cuota / s.numeros_por_fecha),
    0));
  v_ya := coalesce((
    select sum(p.monto) from public.pagos p
    where p.fecha_id = p_fecha and p.de_miembro_id = v_yo and p.tipo = 'cuota'
      and p.estado in ('pendiente', 'enviado', 'confirmado') and p.para_miembro_id <> p_para_miembro
  ), 0);
  v_falta := v_debe - v_ya;
  if v_falta <= 0 then raise exception 'Ya no te falta nada por pagar en esa fecha'; end if;
  if p_monto > v_falta then
    raise exception 'El monto pasa lo que te falta por pagar (RD$%)', v_falta;
  end if;
  select p.id, p.estado into v_pago, v_estado from public.pagos p
   where p.fecha_id = p_fecha and p.de_miembro_id = v_yo and p.para_miembro_id = p_para_miembro
     and p.tipo = 'cuota';
  if v_pago is not null then
    if v_estado = 'confirmado' then raise exception 'Ese pago ya está confirmado'; end if;
    update public.pagos
       set monto = p_monto, estado = 'enviado', enviado = now(),
           captura_path = coalesce(p_captura_path, captura_path),
           revisado_por = null, revisado = null
     where id = v_pago;
  else
    insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path)
    values (p_fecha, v_yo, p_para_miembro, 'cuota', p_monto, 'enviado', p_captura_path)
    returning id into v_pago;
  end if;
  select pe.persona_id into v_para_persona from public.miembros pe where pe.id = p_para_miembro;
  perform public.aviso(v_para_persona, 'pago_enviado',
    format('%s te envió RD$%s', m.nombre, p_monto),
    jsonb_build_object('pago_id', v_pago, 'san_id', v_san));
  return v_pago;
end;
$function$;

create function public.invitar(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric default 1)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_tel text;
  v_persona uuid;
  v_id uuid;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede invitar';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede invitar'; end if;
  if p_nombre is null or trim(p_nombre) = '' then raise exception 'Ponle un nombre a quien invitas'; end if;
  if p_telefono is null or trim(p_telefono) = '' then raise exception 'Falta el teléfono'; end if;
  v_tel := public.normalizar_telefono(p_telefono);
  if v_tel is null then raise exception 'Ese teléfono no es válido'; end if;
  perform public.revisar_numeros(s.medios, p_numeros);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', s.tope_por_persona;
  end if;
  if exists (
    select 1 from public.miembros_contacto c join public.miembros m on m.id = c.miembro_id
    where m.san_id = p_san and c.telefono = v_tel and m.estado in ('invitado', 'activo')
  ) then
    raise exception 'Ya invitaste a ese número';
  end if;
  if p_numeros > s.cupo - public.numeros_ocupados(p_san) then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(p_san));
  end if;
  v_persona := public.persona_por_telefono(v_tel);
  if v_persona = auth.uid() then raise exception 'Ese número es el tuyo'; end if;
  if v_persona is not null and exists (
    select 1 from public.miembros m where m.san_id = p_san and m.persona_id = v_persona
  ) then
    raise exception 'Esa persona ya está en el san';
  end if;
  v_id := public.agregar_invitado(p_san, p_nombre, v_tel, p_numeros, v_persona);
  if v_persona is not null then
    perform public.aviso(v_persona, 'invitacion',
      format('Te invitaron a %s', s.nombre), jsonb_build_object('san_id', p_san, 'miembro_id', v_id));
  end if;
  return v_id;
end;
$$;

create function public.armar_san(p_san uuid, p_fechas jsonb, p_gente jsonb, p_semilla text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_org public.miembros;
  v_n integer;
  v_orgs integer;
  v_total numeric;
  v_tels text[] := '{}';
  v_sin_tel integer := 0;
  v_tel text;
  v_persona uuid;
  v_m uuid;
  v_fecha uuid;
  v_nombre text;
  v_numeros numeric;
  v_res jsonb := '[]'::jsonb;
  v_yo boolean;
  e jsonb;
  c jsonb;
  r record;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede armar el san';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede armar'; end if;
  perform 1 from public.miembros m where m.san_id = p_san for update;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.rol = 'miembro' and m.estado = 'activo') then
    raise exception 'Ya hay gente que entró a este san: cambia los números y las fechas uno por uno';
  end if;
  select * into v_org from public.miembros where san_id = p_san and rol = 'organizadora';
  if p_fechas is null or jsonb_typeof(p_fechas) <> 'array' or p_gente is null or jsonb_typeof(p_gente) <> 'array' then
    raise exception 'El armado no tiene el formato correcto';
  end if;

  -- Fechas: de 1 a N, sin huecos y crecientes.
  v_n := s.cupo / s.numeros_por_fecha;
  if jsonb_array_length(p_fechas) <> v_n then
    raise exception 'El san necesita % fechas y vienen %', v_n, jsonb_array_length(p_fechas);
  end if;
  if exists (select 1 from jsonb_array_elements(p_fechas) x where (x ->> 'n') is null or (x ->> 'fecha') is null) then
    raise exception 'Falta el número o la fecha de una de las entregas';
  end if;
  if (select array_agg((x ->> 'n')::int order by (x ->> 'n')::int) from jsonb_array_elements(p_fechas) x)
     is distinct from (select array_agg(i) from generate_series(1, v_n) i) then
    raise exception 'Las fechas tienen que numerarse del 1 al %, sin huecos', v_n;
  end if;
  if exists (
    select 1 from (
      select (x ->> 'fecha')::date as f,
             lag((x ->> 'fecha')::date) over (order by (x ->> 'n')::int) as antes
      from jsonb_array_elements(p_fechas) x
    ) y where y.antes is not null and y.f <= y.antes
  ) then
    raise exception 'Las fechas tienen que ir de la más cercana a la más lejana';
  end if;

  -- Gente: cada persona cuadra por sí sola.
  select count(*) into v_orgs from jsonb_array_elements(p_gente) x where coalesce((x ->> 'yo')::boolean, false);
  if v_orgs > 1 then raise exception 'Solo una persona puede ser quien organiza'; end if;
  v_total := case when v_orgs = 0 then v_org.numeros else 0 end;
  for e in select x from jsonb_array_elements(p_gente) x loop
    v_nombre := trim(coalesce(e ->> 'nombre', ''));
    v_numeros := (e ->> 'numeros')::numeric;
    v_yo := coalesce((e ->> 'yo')::boolean, false);
    if v_nombre = '' then raise exception 'Falta el nombre de una persona'; end if;
    if v_numeros is null or v_numeros <= 0 then
      raise exception '% tiene que llevar más de cero números', v_nombre;
    end if;
    if s.tope_por_persona is not null and v_numeros > s.tope_por_persona then
      raise exception '% pasa el tope de % por persona', v_nombre, s.tope_por_persona;
    end if;
    perform public.revisar_numeros(s.medios, v_numeros);
    if jsonb_typeof(coalesce(e -> 'cobros', '[]'::jsonb)) <> 'array' then
      raise exception 'Los cobros de % no tienen el formato correcto', v_nombre;
    end if;
    if exists (
      select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
      where (k ->> 'n') is null or (k ->> 'n')::int not between 1 and v_n
         or coalesce((k ->> 'numeros')::numeric, 0) <= 0
    ) then
      raise exception 'Un cobro de % tiene fecha o números que no valen', v_nombre;
    end if;
    perform public.revisar_numeros(s.medios, (k ->> 'numeros')::numeric)
      from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k;
    if exists (
      select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
      group by (k ->> 'n')::int having count(*) > 1
    ) then
      raise exception '% aparece dos veces en la misma fecha', v_nombre;
    end if;
    if (select coalesce(sum((k ->> 'numeros')::numeric), 0)
          from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k) <> v_numeros then
      raise exception '% lleva % números pero sus cobros suman %', v_nombre, public.num_txt(v_numeros),
        public.num_txt((select coalesce(sum((k ->> 'numeros')::numeric), 0)
           from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k));
    end if;
    if not v_yo then
      if nullif(trim(coalesce(e ->> 'telefono', '')), '') is null then
        v_sin_tel := v_sin_tel + 1;
      else
        v_tel := public.normalizar_telefono(e ->> 'telefono');
        if v_tel is null then raise exception 'El teléfono de % no es válido', v_nombre; end if;
        if v_tel = any (v_tels) then raise exception 'Hay un teléfono repetido'; end if;
        v_tels := v_tels || v_tel;
        if public.persona_por_telefono(v_tel) = auth.uid() then
          raise exception 'El teléfono de % es el tuyo', v_nombre;
        end if;
      end if;
    end if;
    v_total := v_total + v_numeros;
  end loop;

  if v_sin_tel > 0 then
    raise exception '%', case when v_sin_tel = 1 then 'Falta 1 teléfono' else format('Faltan %s teléfonos', v_sin_tel) end;
  end if;

  -- El total y cada fecha.
  if v_total < s.cupo then
    raise exception '%', case when s.cupo - v_total = 1 then 'Falta 1 número por repartir'
                              else format('Faltan %s números por repartir', public.num_txt(s.cupo - v_total)) end;
  end if;
  if v_total > s.cupo then
    raise exception 'Sobran % números: el cupo es %', public.num_txt(v_total - s.cupo), s.cupo;
  end if;
  for r in
    select (x ->> 'n')::int as n,
           coalesce((select sum((k ->> 'numeros')::numeric)
                       from jsonb_array_elements(p_gente) g,
                            jsonb_array_elements(coalesce(g -> 'cobros', '[]'::jsonb)) k
                      where (k ->> 'n')::int = (x ->> 'n')::int), 0) as suma
    from jsonb_array_elements(p_fechas) x
    order by 1
  loop
    if r.suma <> s.numeros_por_fecha then
      raise exception 'La fecha % suma % de %', r.n, public.num_txt(r.suma), s.numeros_por_fecha;
    end if;
  end loop;

  -- Todo cuadra: se guarda en esta misma transacción.
  delete from public.fechas where san_id = p_san;
  delete from public.miembros where san_id = p_san and rol = 'miembro' and estado <> 'activo';
  delete from public.sorteos where san_id = p_san and fecha_id is null;
  for e in select x from jsonb_array_elements(p_fechas) x order by (x ->> 'n')::int loop
    insert into public.fechas (san_id, n, fecha)
    values (p_san, (e ->> 'n')::smallint, (e ->> 'fecha')::date);
  end loop;
  for e in select x from jsonb_array_elements(p_gente) x loop
    v_numeros := (e ->> 'numeros')::numeric;
    if coalesce((e ->> 'yo')::boolean, false) then
      v_m := v_org.id;
      update public.miembros set numeros = v_numeros where id = v_m;
    else
      v_tel := public.normalizar_telefono(nullif(trim(coalesce(e ->> 'telefono', '')), ''));
      v_m := public.agregar_invitado(p_san, e ->> 'nombre', v_tel, v_numeros,
                                     public.persona_por_telefono(v_tel));
    end if;
    for c in select k from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k loop
      select f.id into v_fecha from public.fechas f where f.san_id = p_san and f.n = (c ->> 'n')::int;
      insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido)
      values (v_fecha, v_m, (c ->> 'numeros')::numeric, s.pago_via, coalesce((c ->> 'pedido')::boolean, false));
      if not coalesce((c ->> 'pedido')::boolean, false) then
        v_res := v_res || jsonb_build_object('miembro', v_m, 'n', (c ->> 'n')::int, 'numeros', (c ->> 'numeros')::numeric);
      end if;
    end loop;
  end loop;
  if nullif(trim(coalesce(p_semilla, '')), '') is not null then
    insert into public.sorteos (san_id, clave, semilla, hecho_por, resultado)
    values (p_san, s.clave, trim(p_semilla), auth.uid(),
            (select coalesce(jsonb_agg(x.v order by (x.v ->> 'n')::int, x.o), '[]'::jsonb)
               from jsonb_array_elements(v_res) with ordinality x(v, o)));
  end if;
exception
  when invalid_text_representation or invalid_datetime_format or datetime_field_overflow
       or invalid_parameter_value or numeric_value_out_of_range or null_value_not_allowed then
    raise exception 'El armado no tiene el formato correcto';
end;
$$;

-- La vista se recrea con las cantidades nuevas (el dinero sigue en pesos enteros).
create view public.estado_cuotas with (security_invoker = true) as
select
  f.san_id,
  f.id as fecha_id,
  f.n,
  f.fecha,
  m.id as miembro_id,
  m.nombre,
  d.debe,
  coalesce(p.enviado, 0)::integer as enviado,
  coalesce(p.confirmado, 0)::integer as confirmado,
  (coalesce(p.confirmado, 0) >= d.debe) as al_dia
from public.fechas f
join public.sanes s on s.id = f.san_id
join public.miembros m on m.san_id = f.san_id and m.estado = 'activo'
cross join lateral (
  select greatest(
    s.cuota * m.numeros
      - coalesce((select sum(c.numeros) from public.cobros c
                   where c.fecha_id = f.id and c.miembro_id = m.id), 0)
        * (s.cupo * s.cuota / s.numeros_por_fecha),
    0)::integer as debe
) d
left join lateral (
  select sum(pg.monto) filter (where pg.estado = 'enviado') as enviado,
         sum(pg.monto) filter (where pg.estado = 'confirmado') as confirmado
  from public.pagos pg
  where pg.fecha_id = f.id and pg.de_miembro_id = m.id and pg.tipo = 'cuota'
) p on true;

-- =====================================================================
-- D3 · Sanes sin terminar (borradores)
-- =====================================================================
create table public.borradores (
  id uuid primary key default gen_random_uuid(),
  persona_id uuid not null references public.personas (id) on delete cascade,
  nombre text not null default '' check (char_length(nombre) <= 60),
  datos jsonb not null,
  creado timestamptz not null default now(),
  tocado timestamptz not null default now(),
  aviso_7 timestamptz,
  aviso_1 timestamptz
);
create index borradores_persona_idx on public.borradores (persona_id);
create index borradores_tocado_idx on public.borradores (tocado);
alter table public.borradores enable row level security;
revoke all on public.borradores from anon, authenticated;

create function public.guardar_borrador(p_id uuid, p_nombre text, p_datos jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_yo uuid := public.quien();
  v_nombre text := left(trim(coalesce(p_nombre, '')), 60);
  v_id uuid;
begin
  if p_datos is null then raise exception 'Falta lo que quieres guardar'; end if;
  if octet_length(p_datos::text) > 204800 then
    raise exception 'Ese san es demasiado grande para guardarlo sin terminar';
  end if;
  if p_id is null then
    if (select count(*) from public.borradores b where b.persona_id = v_yo) >= 20 then
      raise exception 'Tienes muchos sanes sin terminar. Borra alguno para seguir';
    end if;
    insert into public.borradores (persona_id, nombre, datos)
    values (v_yo, v_nombre, p_datos) returning id into v_id;
  else
    update public.borradores
       set nombre = v_nombre, datos = p_datos, tocado = now(), aviso_7 = null, aviso_1 = null
     where id = p_id and persona_id = v_yo
    returning id into v_id;
    if v_id is null then raise exception 'Ese san sin terminar no es tuyo'; end if;
  end if;
  return v_id;
end;
$$;

create function public.mis_borradores()
returns table (id uuid, nombre text, tocado timestamptz, se_borra date)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  return query
    select b.id, b.nombre, b.tocado, (b.tocado + interval '30 days')::date
      from public.borradores b
     where b.persona_id = auth.uid()
     order by b.tocado desc;
end;
$$;

create function public.leer_borrador(p_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_datos jsonb;
begin
  perform public.quien();
  update public.borradores
     set tocado = now(), aviso_7 = null, aviso_1 = null
   where id = p_id and persona_id = auth.uid()
  returning datos into v_datos;
  if v_datos is null then raise exception 'Ese san sin terminar no es tuyo'; end if;
  return v_datos;
end;
$$;

create function public.borrar_borrador(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.quien();
  delete from public.borradores where id = p_id and persona_id = auth.uid();
  if not found then raise exception 'Ese san sin terminar no es tuyo'; end if;
end;
$$;

-- La corre el servidor cada día: avisa a los 23 y 29 días sin tocar, y borra a los 30.
create function public.limpiar_borradores() returns integer
language plpgsql security definer set search_path = '' as $$
declare
  r record;
  v_borrados integer := 0;
begin
  for r in
    select b.id, b.persona_id, coalesce(nullif(b.nombre, ''), 'San sin nombre') as nombre
      from public.borradores b where b.tocado <= now() - interval '30 days'
  loop
    perform public.aviso(r.persona_id, 'borrador_borrado',
      format('Se borró “%s” porque llevaba 30 días sin terminar.', r.nombre), '{}');
    delete from public.borradores where id = r.id;
    v_borrados := v_borrados + 1;
  end loop;
  for r in
    select b.id, b.persona_id, coalesce(nullif(b.nombre, ''), 'San sin nombre') as nombre
      from public.borradores b
     where b.tocado <= now() - interval '29 days' and b.aviso_1 is null
  loop
    perform public.aviso(r.persona_id, 'borrador_vence',
      format('Tu san sin terminar “%s” se borra mañana. Ábrelo para conservarlo.', r.nombre),
      jsonb_build_object('borrador_id', r.id));
    update public.borradores set aviso_1 = now(), aviso_7 = coalesce(aviso_7, now()) where id = r.id;
  end loop;
  for r in
    select b.id, b.persona_id, coalesce(nullif(b.nombre, ''), 'San sin nombre') as nombre
      from public.borradores b
     where b.tocado <= now() - interval '23 days' and b.aviso_7 is null
  loop
    perform public.aviso(r.persona_id, 'borrador_vence',
      format('Tu san sin terminar “%s” se borra en 7 días. Ábrelo para conservarlo.', r.nombre),
      jsonb_build_object('borrador_id', r.id));
    update public.borradores set aviso_7 = now() where id = r.id;
  end loop;
  return v_borrados;
end;
$$;

-- Programación diaria (9 a. m. en RD = 13:00 UTC). Si pg_cron no está disponible, la migración sigue y se avisa.
do $$
begin
  create extension if not exists pg_cron;
  perform cron.schedule('limpiar-borradores', '0 13 * * *', 'select public.limpiar_borradores()');
exception when others then
  raise notice 'pg_cron no está disponible (%): programar limpiar_borradores() desde el servidor', sqlerrm;
end;
$$;

-- =====================================================================
-- Permisos: solo lo que la app puede llamar
-- =====================================================================
revoke execute on function
  public.num_txt(numeric), public.revisar_numeros(boolean, numeric), public.a_pesos(numeric),
  public.numeros_ocupados(uuid),
  public.agregar_invitado(uuid, text, text, numeric, uuid),
  public.ver_invitacion(text),
  public.unirse_con_clave(text, numeric),
  public.asignar_numeros(uuid, numeric),
  public.responder_renovacion(uuid, public.respuesta_renovacion, numeric),
  public.invitar(uuid, text, text, numeric),
  public.armar_san(uuid, jsonb, jsonb, text),
  public.guardar_borrador(uuid, text, jsonb), public.mis_borradores(),
  public.leer_borrador(uuid), public.borrar_borrador(uuid), public.limpiar_borradores()
  from public, anon, authenticated;
grant execute on function
  public.unirse_con_clave(text, numeric),
  public.asignar_numeros(uuid, numeric),
  public.responder_renovacion(uuid, public.respuesta_renovacion, numeric),
  public.invitar(uuid, text, text, numeric),
  public.armar_san(uuid, jsonb, jsonb, text),
  public.guardar_borrador(uuid, text, jsonb), public.mis_borradores(),
  public.leer_borrador(uuid), public.borrar_borrador(uuid)
  to authenticated;
grant execute on function public.ver_invitacion(text) to anon, authenticated;
revoke all on public.estado_cuotas from anon, public;
grant select on public.estado_cuotas to authenticated;
