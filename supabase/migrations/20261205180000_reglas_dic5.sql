-- MiSan · reglas del 5 de diciembre: cantidades de medio o enteros, una sola fecha por persona,
-- ganancia por porcentaje, dividir un número y sorteo comprobable.

-- =====================================================================
-- D1 · Cantidades: medio o enteros (½, 1, 2, 3…)
-- =====================================================================
alter table public.miembros drop constraint miembros_numeros_check;
alter table public.miembros add constraint miembros_numeros_check
  check (numeros = 0.5 or (numeros >= 1 and numeros = trunc(numeros)));
alter table public.cobros drop constraint cobros_numeros_check;
alter table public.cobros add constraint cobros_numeros_check
  check (numeros = 0.5 or (numeros >= 1 and numeros = trunc(numeros)));
alter table public.plantilla_miembros drop constraint plantilla_miembros_numeros_check;
alter table public.plantilla_miembros add constraint plantilla_miembros_numeros_check
  check (numeros = 0.5 or (numeros >= 1 and numeros = trunc(numeros)));
alter table public.respuestas_renovacion drop constraint respuestas_renovacion_numeros_check;
alter table public.respuestas_renovacion add constraint respuestas_renovacion_numeros_check
  check (numeros is null or numeros = 0.5 or (numeros >= 1 and numeros = trunc(numeros)));

drop function public.revisar_numeros(boolean, numeric);
-- p_max: lo que se cobra en una fecha (nadie lleva más que eso).
create function public.revisar_numeros(p_medios boolean, p_numeros numeric, p_max numeric default null)
returns void language plpgsql immutable set search_path = '' as $$
begin
  if p_numeros is null or p_numeros <= 0 then
    raise exception 'Los números tienen que ser más de cero';
  end if;
  if not (p_numeros = 0.5 or (p_numeros >= 1 and p_numeros = trunc(p_numeros))) then
    raise exception 'Los números van de medio o enteros: ½, 1, 2, 3…';
  end if;
  if p_numeros = 0.5 and not p_medios then raise exception 'Este san no admite medio número'; end if;
  if p_max is not null and p_numeros > p_max then
    raise exception 'Una persona no puede llevar más números de los que se cobran en una fecha.';
  end if;
end;
$$;

-- =====================================================================
-- D2 · Una sola fecha por persona
-- =====================================================================
create unique index cobros_un_cobro_por_miembro on public.cobros (miembro_id);

-- =====================================================================
-- D3 / D5 · columnas nuevas
-- =====================================================================
alter table public.sanes add column ganancia_pct smallint not null default 0
  check (ganancia_pct between 0 and 10);
alter type public.tipo_pago add value if not exists 'ganancia';

alter table public.sorteos add column entrada jsonb;
alter table public.sorteos add column fuera jsonb;

create table public.movimientos_sorteo (
  id uuid primary key default gen_random_uuid(),
  san_id uuid not null references public.sanes (id) on delete cascade,
  miembro_id uuid not null references public.miembros (id) on delete cascade,
  de_n smallint not null,
  a_n smallint not null,
  de_fecha date,
  a_fecha date,
  por uuid references public.personas (id) on delete set null,
  cuando timestamptz not null default now()
);
create index movimientos_sorteo_san_idx on public.movimientos_sorteo (san_id);
create index movimientos_sorteo_miembro_idx on public.movimientos_sorteo (miembro_id);
create index movimientos_sorteo_por_idx on public.movimientos_sorteo (por);
alter table public.movimientos_sorteo enable row level security;
revoke all on public.movimientos_sorteo from anon, authenticated;
create policy movimientos_sorteo_ver on public.movimientos_sorteo for select to authenticated
  using (public.es_miembro(san_id));
grant select on public.movimientos_sorteo to authenticated;

-- Un sorteo guardado no se cambia; solo se puede quitar para rehacer el armado mientras el san se forma
-- (o cuando se borra el san entero).
create function public.sorteo_inmutable() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    raise exception 'Un sorteo guardado no se puede cambiar';
  end if;
  if exists (select 1 from public.sanes s where s.id = old.san_id and s.estado <> 'formando') then
    raise exception 'Un sorteo guardado no se puede borrar';
  end if;
  return old;
end;
$$;
create trigger sorteo_inmutable before update or delete on public.sorteos
  for each row execute function public.sorteo_inmutable();

create function public.mover_registrado(p_san uuid, p_antes jsonb) returns void
language plpgsql security definer set search_path = '' as $$
-- Anota quién se movió de fecha después de un sorteo. p_antes: [{miembro, n, fecha}] de antes del cambio.
begin
  if not exists (select 1 from public.sorteos o where o.san_id = p_san) then return; end if;
  insert into public.movimientos_sorteo (san_id, miembro_id, de_n, a_n, de_fecha, a_fecha, por)
  select p_san, (a ->> 'miembro')::uuid, (a ->> 'n')::smallint, f.n, (a ->> 'fecha')::date, f.fecha, auth.uid()
    from jsonb_array_elements(p_antes) a
    join public.cobros c on c.miembro_id = (a ->> 'miembro')::uuid
    join public.fechas f on f.id = c.fecha_id
   where f.n <> (a ->> 'n')::smallint;
end;
$$;

create function public.cobros_de(p_san uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('miembro', c.miembro_id, 'n', f.n, 'fecha', f.fecha)), '[]'::jsonb)
    from public.cobros c join public.fechas f on f.id = c.fecha_id where f.san_id = p_san;
$$;

-- =====================================================================
-- Funciones existentes con las reglas nuevas
-- =====================================================================
create or replace function public.invitar(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric DEFAULT 1)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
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
$function$;

create or replace function public.unirse_con_clave(p_clave text, p_numeros numeric DEFAULT 1)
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
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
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

create or replace function public.asignar_numeros(p_miembro uuid, p_numeros numeric)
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
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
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

create or replace function public.responder_renovacion(p_san uuid, p_respuesta respuesta_renovacion, p_numeros numeric DEFAULT NULL::numeric)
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
    perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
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
  perform public.revisar_numeros(s.medios, (c ->> 'numeros')::numeric, s.numeros_por_fecha)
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
  if exists (
    select 1 from jsonb_array_elements(p_fechas) e, jsonb_array_elements(e -> 'cobros') c
    group by (c ->> 'miembro') having count(*) > 1
  ) then
    raise exception 'Cada persona cobra en una sola fecha.';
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
  v_antes jsonb;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza guarda el reparto';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se cambia el reparto'; end if;
  perform public.validar_reparto(p_san, p_fechas);
  v_antes := public.cobros_de(p_san);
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
  perform public.mover_registrado(p_san, v_antes);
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
  v_pct smallint;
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
    v_pct := coalesce((p ->> 'ganancia_pct')::smallint, 0);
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
  if v_pct not between 0 and 10 then raise exception 'La ganancia va de 0 %% a 10 %%'; end if;
  perform public.revisar_numeros(v_medios, v_mis, v_npf);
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
                            clave, organizadora_id, medios, ganancia_pct)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo, v_medios, v_pct)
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

create or replace function public.armar_san(p_san uuid, p_fechas jsonb, p_gente jsonb, p_semilla text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  v_fuera jsonb := '[]'::jsonb;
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
    perform public.revisar_numeros(s.medios, v_numeros, s.numeros_por_fecha);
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
    perform public.revisar_numeros(s.medios, (k ->> 'numeros')::numeric, s.numeros_por_fecha)
      from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k;
    if exists (
      select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
      group by (k ->> 'n')::int having count(*) > 1
    ) then
      raise exception '% aparece dos veces en la misma fecha', v_nombre;
    end if;
    if jsonb_array_length(coalesce(e -> 'cobros', '[]'::jsonb)) > 1 then
      raise exception 'Cada persona cobra en una sola fecha.';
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
      else
        v_fuera := v_fuera || jsonb_build_object('miembro', v_m, 'n', (c ->> 'n')::int, 'numeros', (c ->> 'numeros')::numeric);
      end if;
    end loop;
  end loop;
  if nullif(trim(coalesce(p_semilla, '')), '') is not null then
    insert into public.sorteos (san_id, clave, semilla, hecho_por, resultado, entrada, fuera)
    values (p_san, s.clave, trim(p_semilla), auth.uid(),
            (select coalesce(jsonb_agg(x.v order by (x.v ->> 'n')::int, x.o), '[]'::jsonb)
               from jsonb_array_elements(v_res) with ordinality x(v, o)),
            (select coalesce(jsonb_agg(jsonb_build_object('miembro', x.v ->> 'miembro', 'numeros', x.v -> 'numeros')
                             order by x.o), '[]'::jsonb) from jsonb_array_elements(v_res) with ordinality x(v, o)),
            (select coalesce(jsonb_agg(jsonb_build_object('miembro', x.v ->> 'miembro', 'numeros', x.v -> 'numeros', 'n', x.v -> 'n')
                             order by x.o), '[]'::jsonb) from jsonb_array_elements(v_fuera) with ordinality x(v, o)));
  end if;
exception
  when invalid_text_representation or invalid_datetime_format or datetime_field_overflow
       or invalid_parameter_value or numeric_value_out_of_range or null_value_not_allowed then
    raise exception 'El armado no tiene el formato correcto';
end;
$function$;

create or replace function public.resolver_cambio(p_cambio uuid, p_acepta boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  x public.cambios_turno;
  v_antes jsonb;
begin
  perform public.quien();
  select * into x from public.cambios_turno where id = p_cambio for update;
  if not found then raise exception 'Ese cambio no existe'; end if;
  if not public.es_organizadora(x.san_id) then raise exception 'Solo quien organiza resuelve cambios'; end if;
  if x.estado <> 'pedido' then raise exception 'Ese cambio ya se resolvió'; end if;
  if p_acepta then
    if (select c.numeros from public.cobros c where c.fecha_id = x.fecha_de_id and c.miembro_id = x.de_miembro_id)
       is distinct from
       (select c.numeros from public.cobros c where c.fecha_id = x.fecha_con_id and c.miembro_id = x.con_miembro_id) then
      raise exception 'Solo se pueden cambiar turnos entre quienes llevan los mismos números';
    end if;
    v_antes := public.cobros_de(x.san_id);
    begin
      update public.cobros set fecha_id = x.fecha_con_id
       where fecha_id = x.fecha_de_id and miembro_id = x.de_miembro_id;
      update public.cobros set fecha_id = x.fecha_de_id
       where fecha_id = x.fecha_con_id and miembro_id = x.con_miembro_id;
    exception when unique_violation then
      raise exception 'No se puede cambiar: ya cobra en esa fecha';
    end;
    perform public.mover_registrado(x.san_id, v_antes);
  end if;
  update public.cambios_turno
     set estado = case when p_acepta then 'aceptado' else 'rechazado' end, resuelto_por = auth.uid()
   where id = p_cambio;
end;
$function$;

create or replace function public.sortear(p_san uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  v_miembros uuid[];
  v_n integer;
  v_fechas date[];
  v_fecha uuid;
  v_semilla text;
  v_res jsonb := '[]'::jsonb;
  i integer;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede sortear';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede sortear'; end if;
  if s.modalidad <> 'igual' or s.orden <> 'sorteo_app' or s.numeros_por_fecha <> 1 then
    raise exception 'Este san no se sortea en la app';
  end if;
  if exists (select 1 from public.sorteos o where o.san_id = p_san)
     or exists (select 1 from public.fechas f where f.san_id = p_san) then
    raise exception 'Este san ya se sorteó';
  end if;
  v_semilla := encode(extensions.gen_random_bytes(16), 'hex');
  select array_agg(m.id order by encode(extensions.digest(v_semilla || ':' || m.id::text, 'sha256'), 'hex'))
    into v_miembros
    from public.miembros m where m.san_id = p_san and m.estado = 'activo';
  v_n := coalesce(cardinality(v_miembros), 0);
  if v_n <> s.cupo then
    raise exception 'Faltan miembros: hay % y el cupo es %', v_n, s.cupo;
  end if;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado = 'activo' and m.numeros <> 1) then
    raise exception 'En este san cada quien lleva un solo número';
  end if;
  v_fechas := public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias, s.cupo);
  for i in 1 .. v_n loop
    insert into public.fechas (san_id, n, fecha) values (p_san, i, v_fechas[i]) returning id into v_fecha;
    insert into public.cobros (fecha_id, miembro_id, numeros, via)
    values (v_fecha, v_miembros[i], 1, s.pago_via);
    v_res := v_res || jsonb_build_object(
      'n', i,
      'miembro', v_miembros[i],
      'fecha', v_fechas[i],
      'hash', encode(extensions.digest(v_semilla || ':' || v_miembros[i]::text, 'sha256'), 'hex'));
  end loop;
  insert into public.sorteos (san_id, clave, semilla, hecho_por, resultado, entrada, fuera)
  values (p_san, s.clave, v_semilla, auth.uid(), v_res,
          (select jsonb_agg(jsonb_build_object('miembro', m.id, 'nombre', m.nombre, 'numeros', m.numeros) order by m.id)
             from public.miembros m where m.san_id = p_san and m.estado = 'activo'),
          '[]'::jsonb);
  return v_res;
end;
$function$;

-- =====================================================================
-- D3 · Ganancia de quien organiza
-- =====================================================================
drop function public.ver_invitacion(text);
create function public.ver_invitacion(p_clave text)
returns table (nombre text, modalidad public.modalidad_san, frecuencia public.frecuencia_san,
               cuota integer, cupo integer, organizadora text, lugares_libres numeric, medios boolean,
               ganancia_pct smallint, ganancia_por_numero integer)
language sql stable security definer set search_path = '' as $$
  select s.nombre, s.modalidad, s.frecuencia, s.cuota, s.cupo,
         trim(pe.nombre || ' ' || pe.apellido),
         greatest(s.cupo - public.numeros_ocupados(s.id), 0),
         s.medios,
         s.ganancia_pct,
         floor((s.cupo::numeric * s.cuota / s.numeros_por_fecha) * s.ganancia_pct / 100)::integer
  from public.sanes s
  join public.personas pe on pe.id = s.organizadora_id
  where s.clave = upper(trim(p_clave)) and s.estado = 'formando';
$$;

create function public.cambiar_ganancia(p_san uuid, p_pct integer) returns void
language plpgsql security definer set search_path = '' as $$
declare s public.sanes;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza cambia la ganancia';
  end if;
  if p_pct is null or p_pct not between 0 and 10 then raise exception 'La ganancia va de 0 %% a 10 %%'; end if;
  if s.estado <> 'formando' or exists (
    select 1 from public.miembros m where m.san_id = p_san and m.rol = 'miembro' and m.estado = 'activo'
  ) then
    raise exception 'Ya hay gente dentro: no se puede cambiar.';
  end if;
  update public.sanes set ganancia_pct = p_pct where id = p_san;
end;
$$;

-- Quien cobra le pasa su ganancia a quien organiza: un pago más, de tipo 'ganancia'.
create function public.enviar_ganancia(p_fecha uuid, p_captura_path text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  f public.fechas;
  s public.sanes;
  m public.miembros;
  c public.cobros;
  v_org uuid;
  v_monto integer;
  v_pago uuid;
  v_estado public.estado_pago;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select * into s from public.sanes where id = f.san_id;
  if s.estado <> 'activo' then raise exception 'El san todavía no está activo'; end if;
  select * into m from public.miembros x
   where x.san_id = s.id and x.persona_id = auth.uid() and x.estado = 'activo';
  if not found then raise exception 'No eres miembro de este san'; end if;
  select * into c from public.cobros k where k.fecha_id = p_fecha and k.miembro_id = m.id;
  if not found then raise exception 'Tú no cobras en esa fecha'; end if;
  if m.rol = 'organizadora' then raise exception 'A quien organiza no se le descuenta ganancia'; end if;
  if c.via = 'organizadora' then
    raise exception 'Cobras a través de quien organiza: no tienes ganancia que pasar';
  end if;
  v_monto := floor((c.numeros * (s.cupo::numeric * s.cuota / s.numeros_por_fecha)) * s.ganancia_pct / 100)::integer;
  if v_monto <= 0 then raise exception 'En este san no hay ganancia que pasar'; end if;
  select x.id into v_org from public.miembros x
   where x.san_id = s.id and x.persona_id = s.organizadora_id;
  if v_org is null then raise exception 'No hay quien organice este san'; end if;
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  select p.id, p.estado into v_pago, v_estado from public.pagos p
   where p.fecha_id = p_fecha and p.de_miembro_id = m.id and p.tipo = 'ganancia';
  if v_pago is not null then
    if v_estado = 'confirmado' then raise exception 'Ese pago ya está confirmado'; end if;
    update public.pagos
       set monto = v_monto, estado = 'enviado', enviado = now(), para_miembro_id = v_org,
           captura_path = coalesce(p_captura_path, captura_path), revisado_por = null, revisado = null
     where id = v_pago;
  else
    insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path)
    values (p_fecha, m.id, v_org, 'ganancia', v_monto, 'enviado', p_captura_path)
    returning id into v_pago;
  end if;
  perform public.aviso(s.organizadora_id, 'pago_enviado',
    format('%s te pasó la ganancia: RD$%s', m.nombre, v_monto),
    jsonb_build_object('pago_id', v_pago, 'san_id', s.id));
  return v_pago;
end;
$$;

-- Bruto, cuota propia, ganancia y neto de cada miembro en cada fecha.
create or replace view public.estado_cuotas with (security_invoker = true) as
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
  (coalesce(p.confirmado, 0) >= d.debe) as al_dia,
  d.bruto,
  d.cuota_propia,
  d.ganancia,
  (case when d.bruto > 0 then greatest(d.bruto - d.cuota_propia, 0) else 0 end - d.ganancia) as neto
from public.fechas f
join public.sanes s on s.id = f.san_id
join public.miembros m on m.san_id = f.san_id and m.estado = 'activo'
cross join lateral (
  select
    greatest(
      s.cuota * m.numeros
        - coalesce(k.numeros, 0) * (s.cupo * s.cuota / s.numeros_por_fecha),
      0)::integer as debe,
    (coalesce(k.numeros, 0) * (s.cupo * s.cuota / s.numeros_por_fecha))::integer as bruto,
    (s.cuota * m.numeros)::integer as cuota_propia,
    case when m.rol = 'organizadora' or k.via is distinct from 'directo' then 0
         else floor(coalesce(k.numeros, 0) * (s.cupo::numeric * s.cuota / s.numeros_por_fecha)
                    * s.ganancia_pct / 100)::integer end as ganancia
  from (select sum(c.numeros) as numeros, min(c.via::text) as via_t, (array_agg(c.via))[1] as via
          from public.cobros c where c.fecha_id = f.id and c.miembro_id = m.id) k
) d
left join lateral (
  select sum(pg.monto) filter (where pg.estado = 'enviado') as enviado,
         sum(pg.monto) filter (where pg.estado = 'confirmado') as confirmado
  from public.pagos pg
  where pg.fecha_id = f.id and pg.de_miembro_id = m.id and pg.tipo = 'cuota'
) p on true;

-- =====================================================================
-- D4 · Dividir mi número
-- =====================================================================
create table public.divisiones (
  id uuid primary key default gen_random_uuid(),
  san_id uuid not null references public.sanes (id) on delete cascade,
  miembro_id uuid not null references public.miembros (id) on delete cascade,
  nombre text not null check (char_length(nombre) between 1 and 60),
  telefono text not null,
  numeros numeric(6,1) not null check (numeros = 0.5 or (numeros >= 1 and numeros = trunc(numeros))),
  estado text not null default 'esperando' check (estado in
    ('esperando', 'aceptada_por_persona', 'aceptada', 'rechazada', 'no_aceptada', 'cancelada', 'pendiente_cuadre')),
  acepta_persona boolean,
  acepta_organiza boolean,
  persona_id uuid references public.personas (id) on delete set null,
  nuevo_miembro_id uuid references public.miembros (id) on delete set null,
  creada timestamptz not null default now(),
  actualizada timestamptz not null default now(),
  resuelta timestamptz
);
create index divisiones_san_idx on public.divisiones (san_id);
create index divisiones_miembro_idx on public.divisiones (miembro_id);
create index divisiones_telefono_idx on public.divisiones (telefono);
create index divisiones_persona_idx on public.divisiones (persona_id);
create index divisiones_nuevo_idx on public.divisiones (nuevo_miembro_id);
create unique index divisiones_una_abierta on public.divisiones (miembro_id)
  where estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre');
alter table public.divisiones enable row level security;
revoke all on public.divisiones from anon, authenticated;
create policy divisiones_ver on public.divisiones for select to authenticated
  using (
    public.es_organizadora(san_id)
    or exists (select 1 from public.miembros m where m.id = miembro_id and m.persona_id = auth.uid())
    or telefono = (select pp.telefono from public.personas_privado pp where pp.persona_id = auth.uid())
  );
grant select on public.divisiones to authenticated;

create function public.mi_telefono() returns text
language sql stable security definer set search_path = '' as $$
  select pp.telefono from public.personas_privado pp where pp.persona_id = auth.uid();
$$;

-- Aplica una división aceptada por las dos partes.
create function public.aplicar_division(p_division uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  d public.divisiones;
  s public.sanes;
  m public.miembros;
  k public.cobros;
  v_nuevo uuid;
  v_dividio uuid;
begin
  select * into d from public.divisiones where id = p_division for update;
  select * into s from public.sanes where id = d.san_id for update;
  select * into m from public.miembros where id = d.miembro_id;
  select persona_id into v_dividio from public.miembros where id = d.miembro_id;
  if s.estado <> 'formando' then
    update public.divisiones set estado = 'pendiente_cuadre', actualizada = now() where id = d.id;
    perform public.aviso(s.organizadora_id, 'division_pendiente',
      format('La división de %s en %s queda pendiente de cuadre', m.nombre, s.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
    perform public.aviso(v_dividio, 'division_pendiente',
      format('Tu división en %s quedó pendiente: se decide después cómo cuadrar lo ya pagado', s.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
    return;
  end if;
  if m.numeros - d.numeros <= 0 then raise exception 'Tu parte ya no alcanza para dividirla'; end if;
  if exists (select 1 from public.miembros o where o.san_id = s.id and o.persona_id = d.persona_id) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  update public.miembros set numeros = numeros - d.numeros where id = m.id;
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado, unido)
  values (s.id, d.persona_id, d.nombre, d.numeros, 'activo', now())
  returning id into v_nuevo;
  insert into public.miembros_contacto (miembro_id, telefono) values (v_nuevo, d.telefono);
  select * into k from public.cobros where miembro_id = m.id;
  if found then
    if k.numeros - d.numeros <= 0 then raise exception 'Tu parte ya no alcanza para dividirla'; end if;
    update public.cobros set numeros = numeros - d.numeros where id = k.id;
    insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido)
    values (k.fecha_id, v_nuevo, d.numeros, k.via, k.pedido);
  end if;
  update public.divisiones
     set estado = 'aceptada', nuevo_miembro_id = v_nuevo, actualizada = now(), resuelta = now()
   where id = d.id;
  perform public.aviso(v_dividio, 'division_aceptada',
    format('Listo: dividiste tu número en %s', s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(d.persona_id, 'division_aceptada',
    format('Ya estás en %s con %s número(s)', s.nombre, public.num_txt(d.numeros)),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(s.organizadora_id, 'division_aceptada',
    format('%s entró a %s al dividir un número', d.nombre, s.nombre),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
end;
$$;

create function public.pedir_division(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  m public.miembros;
  v_tel text;
  v_resto numeric;
  v_persona uuid;
  v_id uuid;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  if not found then raise exception 'Ese san no existe'; end if;
  select * into m from public.miembros x
   where x.san_id = p_san and x.persona_id = auth.uid() and x.estado = 'activo' and x.rol = 'miembro';
  if not found then
    raise exception 'Solo quien participa en el san puede dividir su número; quien organiza reparte al armar';
  end if;
  if s.estado not in ('formando', 'activo') then raise exception 'El san ya terminó'; end if;
  if p_nombre is null or trim(p_nombre) = '' then raise exception 'Ponle un nombre a quien invitas'; end if;
  if p_telefono is null or trim(p_telefono) = '' then raise exception 'Falta el teléfono'; end if;
  v_tel := public.normalizar_telefono(p_telefono);
  if v_tel is null then raise exception 'Ese teléfono no es válido'; end if;
  if exists (select 1 from public.divisiones d where d.miembro_id = m.id
             and d.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre')) then
    raise exception 'Ya tienes una división abierta';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros, null);
  v_resto := m.numeros - p_numeros;
  if v_resto <= 0 then raise exception 'Tienes que quedarte con una parte'; end if;
  perform public.revisar_numeros(s.medios, v_resto, null);
  if (p_numeros = 0.5 or v_resto = 0.5) and s.cuota % 2 <> 0 then
    raise exception 'La mitad de la cuota no da pesos enteros';
  end if;
  if v_tel = public.mi_telefono() then raise exception 'Ese número es el tuyo'; end if;
  v_persona := public.persona_por_telefono(v_tel);
  if exists (
    select 1 from public.miembros_contacto c join public.miembros o on o.id = c.miembro_id
    where o.san_id = p_san and c.telefono = v_tel and o.estado in ('invitado', 'activo')
  ) or (v_persona is not null and exists (
    select 1 from public.miembros o where o.san_id = p_san and o.persona_id = v_persona
      and o.estado in ('invitado', 'activo')
  )) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  insert into public.divisiones (san_id, miembro_id, nombre, telefono, numeros)
  values (p_san, m.id, trim(p_nombre), v_tel, p_numeros) returning id into v_id;
  perform public.aviso(v_persona, 'division_pedida',
    format('%s te invita a dividir un número en %s', m.nombre, s.nombre),
    jsonb_build_object('division_id', v_id, 'san_id', p_san));
  perform public.aviso(s.organizadora_id, 'division_pedida',
    format('%s quiere dividir su número en %s con %s', m.nombre, s.nombre, trim(p_nombre)),
    jsonb_build_object('division_id', v_id, 'san_id', p_san));
  return v_id;
end;
$$;

create function public.responder_division_persona(p_division uuid, p_acepta boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  d public.divisiones;
  s public.sanes;
  m public.miembros;
begin
  perform public.quien();
  select * into d from public.divisiones where id = p_division for update;
  if not found then raise exception 'Esa división no existe'; end if;
  select * into m from public.miembros where id = d.miembro_id;
  if m.persona_id = auth.uid() then raise exception 'No puedes responder tu propia división'; end if;
  if d.telefono is distinct from public.mi_telefono() then raise exception 'Esa división no es para ti'; end if;
  if d.estado <> 'esperando' or d.acepta_persona is not null then
    raise exception 'Esa división ya no espera tu respuesta';
  end if;
  if p_acepta is null then raise exception 'Falta tu respuesta'; end if;
  select * into s from public.sanes where id = d.san_id;
  if not p_acepta then
    update public.divisiones set estado = 'rechazada', acepta_persona = false, persona_id = auth.uid(),
           actualizada = now(), resuelta = now() where id = d.id;
    perform public.aviso(m.persona_id, 'division_rechazada',
      format('%s no aceptó dividir el número en %s', d.nombre, s.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
    return;
  end if;
  if exists (select 1 from public.miembros o where o.san_id = d.san_id and o.persona_id = auth.uid()) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  update public.divisiones set acepta_persona = true, persona_id = auth.uid(),
         estado = 'aceptada_por_persona', actualizada = now() where id = d.id;
  if d.acepta_organiza then
    perform public.aplicar_division(d.id);
  else
    perform public.aviso(s.organizadora_id, 'division_por_aprobar',
      format('%s aceptó dividir un número en %s: falta tu aprobación', d.nombre, s.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
    perform public.aviso(m.persona_id, 'division_aceptada_persona',
      format('%s aceptó. Falta que quien organiza lo apruebe', d.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
  end if;
end;
$$;

create function public.responder_division(p_division uuid, p_acepta boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  d public.divisiones;
  s public.sanes;
  m public.miembros;
  v_persona uuid;
begin
  perform public.quien();
  select * into d from public.divisiones where id = p_division for update;
  if not found then raise exception 'Esa división no existe'; end if;
  if not public.es_organizadora(d.san_id) then raise exception 'Solo quien organiza responde divisiones'; end if;
  if d.estado not in ('esperando', 'aceptada_por_persona') or d.acepta_organiza is not null then
    raise exception 'Esa división ya no espera tu respuesta';
  end if;
  if p_acepta is null then raise exception 'Falta tu respuesta'; end if;
  select * into s from public.sanes where id = d.san_id;
  select * into m from public.miembros where id = d.miembro_id;
  v_persona := coalesce(d.persona_id, public.persona_por_telefono(d.telefono));
  if not p_acepta then
    update public.divisiones set estado = 'no_aceptada', acepta_organiza = false,
           actualizada = now(), resuelta = now() where id = d.id;
    perform public.aviso(m.persona_id, 'division_no_aceptada',
      format('Quien organiza %s no aceptó la división de tu número', s.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
    perform public.aviso(v_persona, 'division_no_aceptada',
      format('Quien organiza %s no aceptó la división', s.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
    return;
  end if;
  update public.divisiones set acepta_organiza = true, actualizada = now() where id = d.id;
  if d.acepta_persona then
    perform public.aplicar_division(d.id);
  else
    perform public.aviso(m.persona_id, 'division_organiza_acepto',
      format('Quien organiza %s aprobó la división; falta que %s acepte', s.nombre, d.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
  end if;
end;
$$;

create function public.cancelar_division(p_division uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  d public.divisiones;
  s public.sanes;
  m public.miembros;
begin
  perform public.quien();
  select * into d from public.divisiones where id = p_division for update;
  if not found then raise exception 'Esa división no existe'; end if;
  select * into m from public.miembros where id = d.miembro_id;
  if m.persona_id is distinct from auth.uid() then raise exception 'Esa división no es tuya'; end if;
  if d.estado not in ('esperando', 'aceptada_por_persona') then
    raise exception 'Esa división ya no se puede cancelar';
  end if;
  select * into s from public.sanes where id = d.san_id;
  update public.divisiones set estado = 'cancelada', actualizada = now(), resuelta = now() where id = d.id;
  perform public.aviso(s.organizadora_id, 'division_cancelada',
    format('%s canceló la división de su número en %s', m.nombre, s.nombre),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(coalesce(d.persona_id, public.persona_por_telefono(d.telefono)), 'division_cancelada',
    format('%s canceló la división del número en %s', m.nombre, s.nombre),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
end;
$$;

-- =====================================================================
-- D5 · Ver el sorteo
-- =====================================================================
create function public.ver_sorteo(p_san uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare o public.sorteos;
begin
  perform public.quien();
  if not public.es_miembro(p_san) then raise exception 'No eres miembro de este san'; end if;
  select * into o from public.sorteos x where x.san_id = p_san and x.fecha_id is null
   order by x.hecho desc limit 1;
  if not found then raise exception 'Este san no se sorteó'; end if;
  return jsonb_build_object(
    'clave', o.clave, 'semilla', o.semilla, 'hecho', o.hecho,
    'entrada', coalesce(o.entrada, '[]'::jsonb), 'fuera', coalesce(o.fuera, '[]'::jsonb),
    'resultado', o.resultado,
    'movimientos', coalesce((
      select jsonb_agg(jsonb_build_object('miembro', mv.miembro_id, 'nombre', m.nombre,
               'de_n', mv.de_n, 'a_n', mv.a_n, 'de_fecha', mv.de_fecha, 'a_fecha', mv.a_fecha,
               'por', mv.por, 'cuando', mv.cuando) order by mv.cuando)
        from public.movimientos_sorteo mv join public.miembros m on m.id = mv.miembro_id
       where mv.san_id = p_san), '[]'::jsonb));
end;
$$;

-- =====================================================================
-- Permisos
-- =====================================================================
revoke execute on function
  public.revisar_numeros(boolean, numeric, numeric), public.sorteo_inmutable(),
  public.mover_registrado(uuid, jsonb), public.cobros_de(uuid), public.mi_telefono(),
  public.aplicar_division(uuid),
  public.invitar(uuid, text, text, numeric), public.unirse_con_clave(text, numeric),
  public.asignar_numeros(uuid, numeric), public.responder_renovacion(uuid, public.respuesta_renovacion, numeric),
  public.validar_reparto(uuid, jsonb), public.guardar_reparto(uuid, jsonb), public.crear_san(jsonb),
  public.armar_san(uuid, jsonb, jsonb, text), public.resolver_cambio(uuid, boolean), public.sortear(uuid),
  public.ver_invitacion(text), public.cambiar_ganancia(uuid, integer),
  public.enviar_ganancia(uuid, text), public.pedir_division(uuid, text, text, numeric),
  public.responder_division_persona(uuid, boolean), public.responder_division(uuid, boolean),
  public.cancelar_division(uuid), public.ver_sorteo(uuid)
  from public, anon, authenticated;
grant execute on function
  public.invitar(uuid, text, text, numeric), public.unirse_con_clave(text, numeric),
  public.asignar_numeros(uuid, numeric), public.responder_renovacion(uuid, public.respuesta_renovacion, numeric),
  public.guardar_reparto(uuid, jsonb), public.crear_san(jsonb),
  public.armar_san(uuid, jsonb, jsonb, text), public.resolver_cambio(uuid, boolean), public.sortear(uuid),
  public.cambiar_ganancia(uuid, integer), public.enviar_ganancia(uuid, text),
  public.pedir_division(uuid, text, text, numeric),
  public.responder_division_persona(uuid, boolean), public.responder_division(uuid, boolean),
  public.cancelar_division(uuid), public.ver_sorteo(uuid)
  to authenticated;
grant execute on function public.ver_invitacion(text) to anon, authenticated;
revoke all on public.estado_cuotas from anon, public;
grant select on public.estado_cuotas to authenticated;
