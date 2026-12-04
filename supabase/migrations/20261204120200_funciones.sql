-- MiSan · funciones del negocio. Todas `security definer` con `set search_path = ''`.
-- Los mensajes de error van en español, cortos, para mostrarlos tal cual en la app.

-- =====================================================================
-- Ayudas internas (no se les da permiso a authenticated)
-- =====================================================================

create function public.quien() returns uuid
language plpgsql stable set search_path = '' as $$
declare v uuid := auth.uid();
begin
  if v is null then raise exception 'Entra a tu cuenta primero'; end if;
  return v;
end;
$$;

create function public.normalizar_telefono(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare d text;
begin
  if p is null then return null; end if;
  d := regexp_replace(p, '[^0-9]', '', 'g');
  if length(d) = 10 then d := '1' || d; end if;
  if d !~ '^[0-9]{8,15}$' then return null; end if;
  return '+' || d;
end;
$$;

create function public.fecha_del_mes(y integer, m integer, d integer) returns date
language sql immutable set search_path = '' as $$
  select make_date(y, m, 1)
       + (least(d, extract(day from (make_date(y, m, 1) + interval '1 month - 1 day'))::int) - 1);
$$;

-- Las `p_n` fechas de un san desde `p_primer`. Si el día no existe en el mes, cae el último.
create function public.calcular_fechas(p_primer date, p_frec public.frecuencia_san,
                                       p_dias smallint[], p_n integer) returns date[]
language plpgsql immutable set search_path = '' as $$
declare
  r date[] := '{}';
  v_dias smallint[];
  v_mes date;
  v_d smallint;
  v_c date;
  i integer;
begin
  if p_frec = 'semanal' then
    for i in 0 .. p_n - 1 loop
      r := r || (p_primer + 7 * i);
    end loop;
    return r;
  end if;
  select array_agg(x order by x) into v_dias
    from unnest(case when p_frec = 'mensual' then array[p_dias[1]] else p_dias end) x;
  v_mes := date_trunc('month', p_primer)::date;
  while cardinality(r) < p_n loop
    foreach v_d in array v_dias loop
      v_c := public.fecha_del_mes(extract(year from v_mes)::int, extract(month from v_mes)::int, v_d);
      if v_c >= p_primer and cardinality(r) < p_n then
        r := r || v_c;
      end if;
    end loop;
    v_mes := (v_mes + interval '1 month')::date;
  end loop;
  return r;
end;
$$;

-- Números que ya tienen dueña o invitada en un san.
create function public.numeros_ocupados(p_san uuid) returns integer
language sql stable security definer set search_path = '' as $$
  select coalesce(sum(m.numeros), 0)::int from public.miembros m
  where m.san_id = p_san and m.estado in ('invitado', 'activo');
$$;

create function public.aviso(p_persona uuid, p_tipo text, p_texto text, p_datos jsonb default '{}')
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_persona is not null then
    insert into public.notificaciones (persona_id, tipo, texto, datos)
    values (p_persona, p_tipo, p_texto, coalesce(p_datos, '{}'));
  end if;
end;
$$;

create function public.plus_activo_en(p_san uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.planes_plus pp
    where pp.san_id = p_san and pp.activo and (pp.hasta is null or pp.hasta >= current_date)
  );
$$;

create function public.plus_organizando() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.planes_plus pp
    join public.sanes s on s.id = pp.san_id
    where s.organizadora_id = auth.uid() and pp.activo
      and (pp.hasta is null or pp.hasta >= current_date)
  );
$$;

-- WhatsApp y SMS cuestan por mensaje: solo con Plus (en [p_san], o en cualquiera que organizas).
create function public.exige_plus(p_canales public.canal[], p_san uuid default null) returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce(p_canales, '{}') && array['whatsapp', 'sms']::public.canal[] then
    if (p_san is null and not public.plus_organizando())
       or (p_san is not null and not public.plus_activo_en(p_san)) then
      raise exception 'WhatsApp y SMS son de MiSan Plus';
    end if;
  end if;
end;
$$;

-- Valida un reparto (el JSON de guardar_reparto) contra el san.
create function public.validar_reparto(p_san uuid, p_fechas jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_n integer;
  r record;
  v_total integer;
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
           coalesce((select sum((c ->> 'numeros')::int) from jsonb_array_elements(e -> 'cobros') c), 0)::int as suma
    from jsonb_array_elements(p_fechas) e
    order by 1
  loop
    if r.suma <> s.numeros_por_fecha then
      raise exception 'La fecha % suma % números y tiene que sumar %', r.n, r.suma, s.numeros_por_fecha;
    end if;
  end loop;
  if exists (
    select 1 from jsonb_array_elements(p_fechas) e, jsonb_array_elements(e -> 'cobros') c
    where coalesce((c ->> 'numeros')::int, 0) <= 0
       or coalesce(c ->> 'via', '') not in ('directo', 'organizadora')
  ) then
    raise exception 'Un cobro tiene números o forma de pago que no valen';
  end if;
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
           coalesce((select sum((c ->> 'numeros')::int)
                     from jsonb_array_elements(p_fechas) e, jsonb_array_elements(e -> 'cobros') c
                     where (c ->> 'miembro')::uuid = m.id), 0)::int as total
    from public.miembros m
    where m.san_id = p_san and m.estado = 'activo'
  loop
    if r.total <> r.numeros then
      raise exception '% lleva % números en el reparto y tiene %', r.nombre, r.total, r.numeros;
    end if;
  end loop;
  select coalesce(sum(m.numeros), 0) into v_total
    from public.miembros m where m.san_id = p_san and m.estado = 'activo';
  if v_total <> s.cupo then
    raise exception 'Los números de los miembros suman % y el cupo es %', v_total, s.cupo;
  end if;
exception
  when invalid_text_representation or invalid_datetime_format or datetime_field_overflow
       or invalid_parameter_value or numeric_value_out_of_range then
    raise exception 'El reparto no tiene el formato correcto';
end;
$$;

create function public.reparto_guardado(p_san uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'n', f.n,
      'fecha', f.fecha,
      'cobros', coalesce((
        select jsonb_agg(jsonb_build_object('miembro', c.miembro_id, 'numeros', c.numeros, 'via', c.via))
        from public.cobros c where c.fecha_id = f.id
      ), '[]'::jsonb)
    ) order by f.n
  ), '[]'::jsonb)
  from public.fechas f where f.san_id = p_san;
$$;

-- Valida a quién le puedes pagar en una fecha y devuelve tu miembro.
create function public.pagar_a(p_fecha uuid, p_para uuid) returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare
  v_san uuid;
  v_yo uuid;
  v_org_miembro uuid;
begin
  select f.san_id into v_san from public.fechas f where f.id = p_fecha;
  if v_san is null then raise exception 'Esa fecha no existe'; end if;
  select m.id into v_yo from public.miembros m
   where m.san_id = v_san and m.persona_id = auth.uid() and m.estado = 'activo';
  if v_yo is null then raise exception 'No eres miembro de este san'; end if;
  if p_para = v_yo then raise exception 'No te puedes pagar a ti misma'; end if;
  select m.id into v_org_miembro from public.miembros m
    join public.sanes s on s.id = m.san_id and s.organizadora_id = m.persona_id
   where m.san_id = v_san;
  if not exists (
    select 1 from public.cobros c
    where c.fecha_id = p_fecha
      and ((c.via = 'directo' and c.miembro_id = p_para)
           or (c.via = 'organizadora' and p_para = v_org_miembro))
  ) then
    raise exception 'A esa persona no le toca cobrar en esa fecha';
  end if;
  return v_yo;
end;
$$;

create function public.enmascarar_documento(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare d text;
begin
  if p is null then return null; end if;
  d := regexp_replace(p, '[^0-9]', '', 'g');
  if length(d) = 11 then return left(d, 3) || '-•••••••-' || right(d, 1); end if;
  if length(d) = 0 then return null; end if;
  return repeat('•', greatest(length(d) - 1, 0)) || right(d, 1);
end;
$$;

-- =====================================================================
-- RPC
-- =====================================================================

create function public.gen_clave() returns text
language plpgsql volatile set search_path = '' as $$
declare
  v_alf constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes bytea := extensions.gen_random_bytes(8);
  v_r text := '';
  i integer;
begin
  for i in 0 .. 7 loop
    v_r := v_r || substr(v_alf, (get_byte(v_bytes, i) % 32) + 1, 1);
    if i = 3 then v_r := v_r || '-'; end if;
  end loop;
  return v_r;
end;
$$;

-- 1. crear_san
create function public.crear_san(p jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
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
  v_mis integer;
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
    v_mis := coalesce((p ->> 'mis_numeros')::integer, 1);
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

  loop
    v_clave := public.gen_clave();
    exit when not exists (select 1 from public.sanes where clave = v_clave);
  end loop;

  insert into public.sanes (nombre, modalidad, frecuencia, dias, cuota, cupo, numeros_por_fecha,
                            tope_por_persona, ganancia, pago_via, gracia_dias, orden, primer_pago,
                            clave, organizadora_id)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo)
  returning id into v_id;

  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Organizadora'), pp.telefono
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
$$;

-- 2. invitar
create function public.invitar(p_san uuid, p_nombre text, p_telefono text, p_numeros integer default 1)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_tel text := public.normalizar_telefono(p_telefono);
  v_persona uuid;
  v_id uuid;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo la organizadora puede invitar';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede invitar'; end if;
  if p_nombre is null or trim(p_nombre) = '' then raise exception 'Ponle un nombre a quien invitas'; end if;
  if v_tel is null then raise exception 'Ese teléfono no es válido'; end if;
  if p_numeros is null or p_numeros <= 0 then raise exception 'Los números tienen que ser más de cero'; end if;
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
    raise exception 'Solo quedan % números', s.cupo - public.numeros_ocupados(p_san);
  end if;
  select pp.persona_id into v_persona
    from public.personas_privado pp join public.personas pe on pe.id = pp.persona_id
   where pp.telefono = v_tel and pe.encontrable;
  if v_persona = auth.uid() then raise exception 'Ese número es el tuyo'; end if;
  if v_persona is not null and exists (
    select 1 from public.miembros m where m.san_id = p_san and m.persona_id = v_persona
  ) then
    raise exception 'Esa persona ya está en el san';
  end if;
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado)
  values (p_san, v_persona, trim(p_nombre), p_numeros, 'invitado')
  returning id into v_id;
  insert into public.miembros_contacto (miembro_id, telefono) values (v_id, v_tel);
  if v_persona is not null then
    perform public.aviso(v_persona, 'invitacion',
      format('Te invitaron a %s', s.nombre), jsonb_build_object('san_id', p_san, 'miembro_id', v_id));
  end if;
  return v_id;
end;
$$;

-- 3. ver_invitacion (también para anon: la página de invitación)
create function public.ver_invitacion(p_clave text)
returns table (nombre text, modalidad public.modalidad_san, frecuencia public.frecuencia_san,
               cuota integer, cupo integer, organizadora text, lugares_libres integer)
language sql stable security definer set search_path = '' as $$
  select s.nombre, s.modalidad, s.frecuencia, s.cuota, s.cupo,
         trim(pe.nombre || ' ' || pe.apellido),
         greatest(s.cupo - public.numeros_ocupados(s.id), 0)
  from public.sanes s
  join public.personas pe on pe.id = s.organizadora_id
  where s.clave = upper(trim(p_clave)) and s.estado = 'formando';
$$;

-- 4. unirse_con_clave
create function public.unirse_con_clave(p_clave text, p_numeros integer default 1) returns uuid
language plpgsql security definer set search_path = '' as $$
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
      raise exception 'Solo quedan % números', s.cupo - public.numeros_ocupados(s.id);
    end if;
    update public.miembros set persona_id = v_yo, estado = 'activo', unido = now() where id = v_m.id;
    return v_m.id;
  end if;
  if p_numeros is null or p_numeros <= 0 then raise exception 'Los números tienen que ser más de cero'; end if;
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', s.tope_por_persona;
  end if;
  if p_numeros > s.cupo - public.numeros_ocupados(s.id) then
    raise exception 'Solo quedan % números', s.cupo - public.numeros_ocupados(s.id);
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
$$;

-- 5. responder_invitacion
create function public.responder_invitacion(p_miembro uuid, p_acepta boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.miembros; s public.sanes;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found or m.persona_id is distinct from auth.uid() then
    raise exception 'Esa invitación no es tuya';
  end if;
  if m.estado <> 'invitado' then raise exception 'Ya respondiste esa invitación'; end if;
  select * into s from public.sanes where id = m.san_id;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  update public.miembros
     set estado = case when p_acepta then 'activo'::public.estado_miembro else 'rechazo'::public.estado_miembro end,
         unido = case when p_acepta then now() else null end
   where id = p_miembro;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida',
    format('%s %s la invitación a %s', m.nombre, case when p_acepta then 'aceptó' else 'rechazó' end, s.nombre),
    jsonb_build_object('san_id', s.id, 'miembro_id', p_miembro));
end;
$$;

-- 6. asignar_numeros
create function public.asignar_numeros(p_miembro uuid, p_numeros integer) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.miembros; s public.sanes; v_otros integer;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found then raise exception 'Ese miembro no existe'; end if;
  select * into s from public.sanes where id = m.san_id;
  if not public.es_organizadora(s.id) then raise exception 'Solo la organizadora asigna números'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se cambian los números'; end if;
  if p_numeros is null or p_numeros <= 0 then raise exception 'Los números tienen que ser más de cero'; end if;
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', s.tope_por_persona;
  end if;
  v_otros := public.numeros_ocupados(s.id)
             - case when m.estado in ('invitado', 'activo') then m.numeros else 0 end;
  if p_numeros > s.cupo - v_otros then
    raise exception 'Solo quedan % números', s.cupo - v_otros;
  end if;
  update public.miembros set numeros = p_numeros where id = p_miembro;
end;
$$;

-- 7. guardar_reparto
create function public.guardar_reparto(p_san uuid, p_fechas jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  e jsonb;
  c jsonb;
  v_fecha uuid;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo la organizadora guarda el reparto';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se cambia el reparto'; end if;
  perform public.validar_reparto(p_san, p_fechas);
  delete from public.fechas where san_id = p_san;
  for e in select * from jsonb_array_elements(p_fechas) loop
    insert into public.fechas (san_id, n, fecha)
    values (p_san, (e ->> 'n')::smallint, (e ->> 'fecha')::date)
    returning id into v_fecha;
    for c in select * from jsonb_array_elements(e -> 'cobros') loop
      insert into public.cobros (fecha_id, miembro_id, numeros, via)
      values (v_fecha, (c ->> 'miembro')::uuid, (c ->> 'numeros')::integer, (c ->> 'via')::public.via_pago);
    end loop;
  end loop;
end;
$$;

-- 8. sortear
create function public.sortear(p_san uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_miembros uuid[];
  v_n integer;
  v_fechas date[];
  v_fecha uuid;
  v_res jsonb := '[]'::jsonb;
  i integer;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo la organizadora puede sortear';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede sortear'; end if;
  if s.modalidad <> 'igual' or s.orden <> 'sorteo_app' or s.numeros_por_fecha <> 1 then
    raise exception 'Este san no se sortea en la app';
  end if;
  select array_agg(m.id order by encode(extensions.digest(s.clave || ':' || m.id::text, 'sha256'), 'hex'))
    into v_miembros
    from public.miembros m where m.san_id = p_san and m.estado = 'activo';
  v_n := coalesce(cardinality(v_miembros), 0);
  if v_n <> s.cupo then
    raise exception 'Faltan miembros: hay % y el cupo es %', v_n, s.cupo;
  end if;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado = 'activo' and m.numeros <> 1) then
    raise exception 'En este san cada quien lleva un solo número';
  end if;
  delete from public.fechas where san_id = p_san;
  v_fechas := public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias, s.cupo);
  for i in 1 .. v_n loop
    insert into public.fechas (san_id, n, fecha) values (p_san, i, v_fechas[i]) returning id into v_fecha;
    insert into public.cobros (fecha_id, miembro_id, numeros, via)
    values (v_fecha, v_miembros[i], 1, s.pago_via);
    v_res := v_res || jsonb_build_object(
      'n', i,
      'miembro', v_miembros[i],
      'fecha', v_fechas[i],
      'hash', encode(extensions.digest(s.clave || ':' || v_miembros[i]::text, 'sha256'), 'hex'));
  end loop;
  insert into public.sorteos (san_id, clave, hecho_por, resultado) values (p_san, s.clave, auth.uid(), v_res);
  return v_res;
end;
$$;

-- 9. rifar_entrega
create function public.rifar_entrega(p_fecha uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  f public.fechas;
  s public.sanes;
  v_gana uuid;
  v_res jsonb;
  v_id uuid;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select * into s from public.sanes where id = f.san_id for update;
  if not public.es_organizadora(s.id) then raise exception 'Solo la organizadora puede rifar'; end if;
  if s.orden <> 'rifa_cada_entrega' then raise exception 'Este san no se rifa en cada entrega'; end if;
  if s.estado not in ('formando', 'activo') then raise exception 'El san ya terminó'; end if;
  if exists (select 1 from public.cobros c where c.fecha_id = p_fecha) then
    raise exception 'Esa fecha ya tiene quién recibe';
  end if;
  select jsonb_agg(jsonb_build_object('miembro', x.id, 'hash', x.h) order by x.h),
         (array_agg(x.id order by x.h))[1]
    into v_res, v_gana
  from (
    select m.id,
           encode(extensions.digest(s.clave || ':' || f.n::text || ':' || m.id::text, 'sha256'), 'hex') as h
    from public.miembros m
    where m.san_id = s.id and m.estado = 'activo'
      and not exists (
        select 1 from public.cobros c join public.fechas ff on ff.id = c.fecha_id
        where ff.san_id = s.id and c.miembro_id = m.id
      )
  ) x;
  if v_gana is null then raise exception 'Ya todos recibieron'; end if;
  insert into public.cobros (fecha_id, miembro_id, numeros, via)
  values (p_fecha, v_gana, s.numeros_por_fecha, s.pago_via);
  insert into public.sorteos (san_id, fecha_id, clave, hecho_por, resultado)
  values (s.id, p_fecha, s.clave || ':' || f.n::text, auth.uid(), v_res)
  returning id into v_id;
  return v_id;
end;
$$;

-- 10. activar_san
create function public.activar_san(p_san uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare s public.sanes;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo la organizadora puede empezar el san';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado = 'invitado') then
    raise exception 'Faltan invitadas por responder';
  end if;
  if s.orden = 'rifa_cada_entrega' then
    -- Sin reparto: cada entrega se rifa después. Solo hay que tener las fechas y el cupo lleno.
    if public.numeros_ocupados(p_san) <> s.cupo then
      raise exception 'Los números de los miembros suman % y el cupo es %',
        public.numeros_ocupados(p_san), s.cupo;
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
$$;

-- 11. cuenta_para_pagar
create function public.cuenta_para_pagar(p_fecha uuid, p_para_miembro uuid)
returns table (banco text, tipo text, numero text, titular text, documento text)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_yo uuid;
begin
  perform public.quien();
  v_yo := public.pagar_a(p_fecha, p_para_miembro);
  if exists (
    select 1 from public.pagos p
    where p.fecha_id = p_fecha and p.de_miembro_id = v_yo and p.para_miembro_id = p_para_miembro
      and p.tipo = 'cuota' and p.estado = 'confirmado'
  ) then
    raise exception 'Ese pago ya está confirmado';
  end if;
  return query
    select cc.banco, cc.tipo, cc.numero, cc.titular, public.enmascarar_documento(cc.documento)
    from public.miembros m
    join public.cuentas_cobro cc on cc.persona_id = m.persona_id
    where m.id = p_para_miembro;
  if not found then
    raise exception 'Todavía no puso su cuenta de cobro';
  end if;
end;
$$;

-- 12. cuenta_enmascarada
create function public.cuenta_enmascarada(p_persona uuid)
returns table (banco text, tipo text, terminacion text, titular text)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  perform public.quien();
  if p_persona <> auth.uid() and not public.comparte_san(p_persona) then
    raise exception 'No puedes ver esa cuenta';
  end if;
  return query
    select cc.banco, cc.tipo, '•••• ' || right(cc.numero, 4), cc.titular
    from public.cuentas_cobro cc where cc.persona_id = p_persona;
end;
$$;

-- 13. enviar_pago
create function public.enviar_pago(p_fecha uuid, p_para_miembro uuid, p_monto integer,
                                   p_captura_path text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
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
  select f.san_id into v_san from public.fechas f where f.id = p_fecha;
  select * into s from public.sanes where id = v_san;
  if s.estado <> 'activo' then raise exception 'El san todavía no está activo'; end if;
  select * into m from public.miembros where id = v_yo;
  if p_monto is null or p_monto <= 0 then raise exception 'El monto tiene que ser mayor que cero'; end if;
  -- Debe sus números por la cuota, menos lo que cobra en esa fecha (cobro por número = cupo × cuota / números por fecha).
  v_debe := greatest(
    s.cuota * m.numeros
      - coalesce((select sum(c.numeros) from public.cobros c
                   where c.fecha_id = p_fecha and c.miembro_id = v_yo), 0)
        * (s.cupo * s.cuota / s.numeros_por_fecha),
    0);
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
$$;

-- 14. revisar_pago
create function public.revisar_pago(p_pago uuid, p_estado public.estado_pago) returns void
language plpgsql security definer set search_path = '' as $$
declare
  g public.pagos;
  v_san uuid;
  v_para_persona uuid;
  v_de_persona uuid;
begin
  perform public.quien();
  if p_estado not in ('confirmado', 'rechazado', 'no_llego') then
    raise exception 'Estado de pago no válido';
  end if;
  select * into g from public.pagos where id = p_pago;
  if not found then raise exception 'Ese pago no existe'; end if;
  select f.san_id into v_san from public.fechas f where f.id = g.fecha_id;
  -- Revisa quien recibe: el que cobra (directo) o la organizadora (cuando cobra por ella).
  select m.persona_id into v_para_persona from public.miembros m where m.id = g.para_miembro_id;
  if v_para_persona is distinct from auth.uid() then
    raise exception 'Solo quien recibe el pago lo puede revisar';
  end if;
  if g.estado = 'confirmado' then raise exception 'Ese pago ya está confirmado'; end if;
  update public.pagos
     set estado = p_estado, revisado_por = auth.uid(), revisado = now()
   where id = p_pago;
  select m.persona_id into v_de_persona from public.miembros m where m.id = g.de_miembro_id;
  perform public.aviso(v_de_persona, 'pago_revisado',
    case p_estado
      when 'confirmado' then format('Confirmaron tu pago de RD$%s', g.monto)
      when 'rechazado' then format('Rechazaron tu pago de RD$%s', g.monto)
      else format('No les llegó tu pago de RD$%s', g.monto)
    end,
    jsonb_build_object('pago_id', p_pago, 'san_id', v_san, 'estado', p_estado));
end;
$$;

-- 15. registrar_traspaso
create function public.registrar_traspaso(p_fecha uuid, p_para_miembro uuid, p_monto integer) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_san uuid;
  v_yo uuid;
  v_id uuid;
begin
  perform public.quien();
  select f.san_id into v_san from public.fechas f where f.id = p_fecha;
  if v_san is null then raise exception 'Esa fecha no existe'; end if;
  if not public.es_organizadora(v_san) then raise exception 'Solo la organizadora registra traspasos'; end if;
  if p_monto is null or p_monto <= 0 then raise exception 'El monto tiene que ser mayor que cero'; end if;
  select m.id into v_yo from public.miembros m where m.san_id = v_san and m.persona_id = auth.uid();
  if not exists (
    select 1 from public.cobros c
    where c.fecha_id = p_fecha and c.miembro_id = p_para_miembro and c.via = 'organizadora'
  ) then
    raise exception 'Esa persona no cobra por la organizadora en esa fecha';
  end if;
  if p_para_miembro = v_yo then raise exception 'No te puedes pagar a ti misma'; end if;
  insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
  values (p_fecha, v_yo, p_para_miembro, 'traspaso', p_monto, 'enviado')
  returning id into v_id;
  return v_id;
end;
$$;

-- 16. cambios de turno
create function public.pedir_cambio(p_fecha_mia uuid, p_con_miembro uuid, p_fecha_suya uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_san uuid;
  v_san2 uuid;
  v_yo uuid;
  v_id uuid;
begin
  perform public.quien();
  select f.san_id into v_san from public.fechas f where f.id = p_fecha_mia;
  select f.san_id into v_san2 from public.fechas f where f.id = p_fecha_suya;
  if v_san is null or v_san is distinct from v_san2 then raise exception 'Las fechas tienen que ser del mismo san'; end if;
  select m.id into v_yo from public.miembros m
   where m.san_id = v_san and m.persona_id = auth.uid() and m.estado = 'activo';
  if v_yo is null then raise exception 'No eres miembro de este san'; end if;
  if not exists (select 1 from public.cobros c where c.fecha_id = p_fecha_mia and c.miembro_id = v_yo) then
    raise exception 'Tú no cobras en esa fecha';
  end if;
  if not exists (select 1 from public.cobros c where c.fecha_id = p_fecha_suya and c.miembro_id = p_con_miembro) then
    raise exception 'Esa persona no cobra en esa fecha';
  end if;
  insert into public.cambios_turno (san_id, de_miembro_id, con_miembro_id, fecha_de_id, fecha_con_id)
  values (v_san, v_yo, p_con_miembro, p_fecha_mia, p_fecha_suya)
  returning id into v_id;
  perform public.aviso((select s.organizadora_id from public.sanes s where s.id = v_san),
    'cambio_pedido', 'Hay un cambio de turno por aprobar',
    jsonb_build_object('cambio_id', v_id, 'san_id', v_san));
  return v_id;
end;
$$;

create function public.resolver_cambio(p_cambio uuid, p_acepta boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  x public.cambios_turno;
begin
  perform public.quien();
  select * into x from public.cambios_turno where id = p_cambio for update;
  if not found then raise exception 'Ese cambio no existe'; end if;
  if not public.es_organizadora(x.san_id) then raise exception 'Solo la organizadora resuelve cambios'; end if;
  if x.estado <> 'pedido' then raise exception 'Ese cambio ya se resolvió'; end if;
  if p_acepta then
    begin
      update public.cobros set miembro_id = x.con_miembro_id
       where fecha_id = x.fecha_de_id and miembro_id = x.de_miembro_id;
      update public.cobros set miembro_id = x.de_miembro_id
       where fecha_id = x.fecha_con_id and miembro_id = x.con_miembro_id;
    exception when unique_violation then
      raise exception 'No se puede cambiar: ya cobra en esa fecha';
    end;
  end if;
  update public.cambios_turno
     set estado = case when p_acepta then 'aceptado' else 'rechazado' end, resuelto_por = auth.uid()
   where id = p_cambio;
end;
$$;

-- 17. guardar_avisos
create function public.guardar_avisos(p_canales public.canal[], p_tipos jsonb default '{}') returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.quien();
  perform public.exige_plus(p_canales, null);
  insert into public.ajustes_avisos as a (persona_id, canales, confirman_pago, te_envian_cuota,
                                          alguien_se_atrasa, dia_antes)
  values (auth.uid(), coalesce(p_canales, '{}'),
          coalesce((p_tipos ->> 'confirman_pago')::boolean, true),
          coalesce((p_tipos ->> 'te_envian_cuota')::boolean, true),
          coalesce((p_tipos ->> 'alguien_se_atrasa')::boolean, true),
          coalesce((p_tipos ->> 'dia_antes')::boolean, true))
  on conflict (persona_id) do update set
    canales = excluded.canales,
    confirman_pago = coalesce((p_tipos ->> 'confirman_pago')::boolean, a.confirman_pago),
    te_envian_cuota = coalesce((p_tipos ->> 'te_envian_cuota')::boolean, a.te_envian_cuota),
    alguien_se_atrasa = coalesce((p_tipos ->> 'alguien_se_atrasa')::boolean, a.alguien_se_atrasa),
    dia_antes = coalesce((p_tipos ->> 'dia_antes')::boolean, a.dia_antes);
end;
$$;

-- 18. guardar_recordatorios
create function public.guardar_recordatorios(p_san uuid, p_canales public.canal[],
                                             p_opciones jsonb default '{}') returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.es_organizadora(p_san) then raise exception 'Solo la organizadora cambia los recordatorios'; end if;
  perform public.exige_plus(p_canales, p_san);
  insert into public.ajustes_recordatorios as a (san_id, canales, dos_dias_antes, dia_del_pago,
                                                 grupo_cuando_paga, a_quien_recibe, atrasado_dia_siguiente)
  values (p_san, coalesce(p_canales, '{}'),
          coalesce((p_opciones ->> 'dos_dias_antes')::boolean, false),
          coalesce((p_opciones ->> 'dia_del_pago')::boolean, false),
          coalesce((p_opciones ->> 'grupo_cuando_paga')::boolean, false),
          coalesce((p_opciones ->> 'a_quien_recibe')::boolean, false),
          coalesce((p_opciones ->> 'atrasado_dia_siguiente')::boolean, false))
  on conflict (san_id) do update set
    canales = excluded.canales,
    dos_dias_antes = coalesce((p_opciones ->> 'dos_dias_antes')::boolean, a.dos_dias_antes),
    dia_del_pago = coalesce((p_opciones ->> 'dia_del_pago')::boolean, a.dia_del_pago),
    grupo_cuando_paga = coalesce((p_opciones ->> 'grupo_cuando_paga')::boolean, a.grupo_cuando_paga),
    a_quien_recibe = coalesce((p_opciones ->> 'a_quien_recibe')::boolean, a.a_quien_recibe),
    atrasado_dia_siguiente = coalesce((p_opciones ->> 'atrasado_dia_siguiente')::boolean, a.atrasado_dia_siguiente);
end;
$$;

-- 19. marcar_leidas
create function public.marcar_leidas() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.quien();
  update public.notificaciones set leida = true where persona_id = auth.uid() and not leida;
end;
$$;

-- 20. buscar_por_telefono
create function public.buscar_por_telefono(p_telefonos text[]) returns setof text
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if coalesce(cardinality(p_telefonos), 0) > 500 then
    raise exception 'Máximo 500 teléfonos por vez';
  end if;
  return query
    select pp.telefono from public.personas_privado pp
    join public.personas pe on pe.id = pp.persona_id
    where pe.encontrable and pp.telefono = any (p_telefonos);
end;
$$;

-- 21. renovación
create function public.preparar_renovacion(p_san uuid, p_preguntar_el date, p_canales public.canal[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.quien();
  if not public.es_organizadora(p_san) then raise exception 'Solo la organizadora prepara el próximo san'; end if;
  if p_preguntar_el is null then raise exception 'Falta la fecha para preguntar'; end if;
  perform public.exige_plus(p_canales, p_san);
  insert into public.renovaciones as r (san_id, preguntar_el, canales)
  values (p_san, p_preguntar_el, coalesce(p_canales, '{notificacion}'))
  on conflict (san_id) do update set preguntar_el = excluded.preguntar_el, canales = excluded.canales,
                                     estado = 'programada'
  returning r.id into v_id;
  return v_id;
end;
$$;

create function public.responder_renovacion(p_san uuid, p_respuesta public.respuesta_renovacion,
                                            p_numeros integer default null) returns void
language plpgsql security definer set search_path = '' as $$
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
    if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
      raise exception 'Pasa el tope de % por persona', s.tope_por_persona;
    end if;
  end if;
  insert into public.respuestas_renovacion (renovacion_id, miembro_id, respuesta, numeros)
  values (v_ren, v_yo, p_respuesta, case when p_respuesta = 'si_otra' then p_numeros end)
  on conflict (renovacion_id, miembro_id) do update
    set respuesta = excluded.respuesta, numeros = excluded.numeros, respondida = now();
end;
$$;

-- =====================================================================
-- Vista: cuánto debe, envió y tiene confirmado cada miembro en cada fecha
-- =====================================================================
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
-- Permisos: solo lo que la app puede llamar
-- =====================================================================
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.es_organizadora(uuid), public.es_miembro(uuid), public.mi_miembro(uuid),
  public.comparte_san(uuid),
  public.gen_clave(),
  public.crear_san(jsonb),
  public.invitar(uuid, text, text, integer),
  public.unirse_con_clave(text, integer),
  public.responder_invitacion(uuid, boolean),
  public.asignar_numeros(uuid, integer),
  public.guardar_reparto(uuid, jsonb),
  public.sortear(uuid),
  public.rifar_entrega(uuid),
  public.activar_san(uuid),
  public.cuenta_para_pagar(uuid, uuid),
  public.cuenta_enmascarada(uuid),
  public.enviar_pago(uuid, uuid, integer, text),
  public.revisar_pago(uuid, public.estado_pago),
  public.registrar_traspaso(uuid, uuid, integer),
  public.pedir_cambio(uuid, uuid, uuid),
  public.resolver_cambio(uuid, boolean),
  public.guardar_avisos(public.canal[], jsonb),
  public.guardar_recordatorios(uuid, public.canal[], jsonb),
  public.marcar_leidas(),
  public.buscar_por_telefono(text[]),
  public.preparar_renovacion(uuid, date, public.canal[]),
  public.responder_renovacion(uuid, public.respuesta_renovacion, integer)
  to authenticated;
grant execute on function public.ver_invitacion(text) to anon, authenticated;
grant select on public.estado_cuotas to authenticated;
