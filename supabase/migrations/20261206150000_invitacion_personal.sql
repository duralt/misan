-- DB11 · invitación personal, datos de la invitación, tope con medio y «entran solos».

-- 1. Tope por persona con medio: numeric(6,1)
alter table public.sanes drop constraint sanes_tope_por_persona_check;
alter table public.sanes alter column tope_por_persona type numeric(6,1);
alter table public.sanes add constraint sanes_tope_por_persona_check
  check (tope_por_persona is null or tope_por_persona = 0.5 or (tope_por_persona >= 1 and tope_por_persona = trunc(tope_por_persona)));
alter table public.sanes add constraint sanes_tope_medio_con_medios check (tope_por_persona is distinct from 0.5 or medios);

-- 2. Solo los sanes abiertos dejan entrar con la clave
alter table public.sanes add column entran_solos boolean not null default false;

-- 4. Claves nuevas del san: 12 caracteres (60 bits); las de 8 que ya existen siguen valiendo
alter table public.sanes drop constraint sanes_clave_check;
alter table public.sanes add constraint sanes_clave_check check (clave ~ '^[A-Z0-9]{4}-[A-Z0-9]{4}(-[A-Z0-9]{4})?$');
create or replace function public.gen_clave() returns text
language plpgsql set search_path = '' as $$
declare
  v_alf constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes bytea := extensions.gen_random_bytes(12);
  v_r text := '';
  i integer;
begin
  for i in 0 .. 11 loop
    v_r := v_r || substr(v_alf, (get_byte(v_bytes, i) % 32) + 1, 1);
    if i in (3, 7) then v_r := v_r || '-'; end if;
  end loop;
  return v_r;
end;
$$;

-- 3. Un código personal, secreto, por cada invitación (sin permisos para la app)
create table public.miembros_invitacion (
  miembro_id uuid primary key references public.miembros (id) on delete cascade,
  codigo text not null unique check (char_length(codigo) = 16),
  creada timestamptz not null default now()
);
alter table public.miembros_invitacion enable row level security;
revoke all on public.miembros_invitacion from public, anon, authenticated;

create function public.gen_codigo_invitacion() returns text
language sql volatile set search_path = '' as $$
  select translate(encode(extensions.gen_random_bytes(12), 'base64'), '+/', '-_');
$$;

create function public.invitacion_codigo_trigger() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.estado = 'invitado' then
    insert into public.miembros_invitacion (miembro_id, codigo) values (new.id, public.gen_codigo_invitacion())
    on conflict (miembro_id) do nothing;
  else
    delete from public.miembros_invitacion where miembro_id = new.id;
  end if;
  return null;
end;
$$;
create trigger miembros_invitacion_codigo after insert or update of estado on public.miembros
  for each row execute function public.invitacion_codigo_trigger();

insert into public.miembros_invitacion (miembro_id, codigo)
  select m.id, public.gen_codigo_invitacion() from public.miembros m where m.estado = 'invitado';

create function public.invitaciones_del_san(p_san uuid)
returns table(miembro_id uuid, nombre text, numeros numeric, codigo text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.es_organizadora(p_san) then raise exception 'Solo quien organiza ve las invitaciones'; end if;
  return query
    select m.id, m.nombre, m.numeros, c.codigo
      from public.miembros m join public.miembros_invitacion c on c.miembro_id = m.id
     where m.san_id = p_san and m.estado = 'invitado'
       and not exists (select 1 from public.salidas x where x.toma_miembro_id = m.id)
       and not exists (select 1 from public.divisiones d where d.nuevo_miembro_id = m.id)
     order by m.nombre, m.id;
end;
$$;

create function public.aceptar_invitacion(p_codigo text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_cod text := trim(coalesce(p_codigo, '')); v_san uuid; m public.miembros; s public.sanes;
begin
  select mm.san_id into v_san from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if v_san is null then raise exception 'Esa invitación no existe o ya se usó.'; end if;
  -- Orden de bloqueos, el mismo de armar_san y sortear_reparto: primero el san, luego sus miembros.
  -- Todo se comprueba DESPUÉS de bloquear: así dos personas con el mismo código o dos códigos de la misma persona no se cruzan.
  select * into s from public.sanes where id = v_san for update;
  perform 1 from public.miembros where san_id = v_san order by id for update;
  select mm.* into m from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if not found or m.estado <> 'invitado' or (m.persona_id is not null and m.persona_id <> v_yo) then
    raise exception 'Esa invitación no existe o ya se usó.';
  end if;
  if exists (select 1 from public.miembros o where o.san_id = m.san_id and o.persona_id = v_yo and o.id <> m.id) then
    raise exception 'Ya estás en este san.';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  begin
    update public.miembros set persona_id = v_yo, estado = 'activo', unido = now() where id = m.id;
  exception when unique_violation then
    raise exception 'Ya estás en este san.';
  end;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida',
    format('%s aceptó la invitación a %s', m.nombre, s.nombre),
    jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
  return m.id;
end;
$$;

create function public.rechazar_invitacion(p_codigo text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_cod text := trim(coalesce(p_codigo, '')); v_san uuid; m public.miembros; s public.sanes;
begin
  select mm.san_id into v_san from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if v_san is null then raise exception 'Esa invitación no existe o ya se usó.'; end if;
  select * into s from public.sanes where id = v_san for update;
  perform 1 from public.miembros where san_id = v_san order by id for update;
  select mm.* into m from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if not found or m.estado <> 'invitado' or (m.persona_id is not null and m.persona_id <> v_yo) then
    raise exception 'Esa invitación no existe o ya se usó.';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  update public.miembros set estado = 'rechazo', unido = null where id = m.id;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida',
    format('%s rechazó la invitación a %s', m.nombre, s.nombre),
    jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
end;
$$;

-- ver_invitacion: la clave del san o el código personal; nunca teléfonos, correos ni apellidos completos
drop function public.ver_invitacion(text);
create function public.ver_invitacion(p_clave text)
returns table(nombre text, modalidad public.modalidad_san, frecuencia public.frecuencia_san, cuota integer, cupo integer,
              organizadora text, lugares_libres numeric, medios boolean, ganancia_pct smallint, ganancia_por_numero integer,
              orden public.orden_san, dias smallint[], primera_fecha date, numeros_por_fecha integer,
              tope_por_persona numeric, entran_solos boolean, para_nombre text, numeros numeric, personal boolean)
language sql stable security definer set search_path = '' as $$
  select s.nombre, s.modalidad, s.frecuencia, s.cuota, s.cupo,
         pe.nombre || coalesce(' ' || left(nullif(trim(pe.apellido), ''), 1) || '.', ''),
         greatest(s.cupo - public.numeros_ocupados(s.id), 0),
         s.medios, s.ganancia_pct,
         floor((s.cupo::numeric * s.cuota / s.numeros_por_fecha) * s.ganancia_pct / 100)::integer,
         s.orden, s.dias,
         coalesce((select min(f.fecha) from public.fechas f where f.san_id = s.id), s.primer_pago),
         s.numeros_por_fecha, s.tope_por_persona, s.entran_solos,
         per.nombre, per.numeros, per.nombre is not null
  from public.sanes s
  join public.personas pe on pe.id = s.organizadora_id
  left join lateral (
    select m.nombre, m.numeros from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id
     where c.codigo = trim(coalesce(p_clave, '')) and m.san_id = s.id and m.estado = 'invitado'
  ) per on true
  where s.estado = 'formando' and (s.clave = upper(trim(coalesce(p_clave, ''))) or per.nombre is not null);
$$;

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
  v_tope numeric;
  v_entran boolean;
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
    v_tope := (p ->> 'tope_por_persona')::numeric;
    v_entran := coalesce((p ->> 'entran_solos')::boolean, false);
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
  if v_tope is not null and not (v_tope = 0.5 or (v_tope >= 1 and v_tope = trunc(v_tope))) then
    raise exception 'El tope va de medio o enteros: ½, 1, 2, 3…';
  end if;
  if v_tope = 0.5 and not v_medios then raise exception 'El tope de medio número solo vale en un san con medios'; end if;
  if v_mis <= 0 or v_mis > v_cupo or (v_tope is not null and v_mis > v_tope) then
    raise exception 'Tus números no valen para este san';
  end if;
  if v_medios and v_orden = 'rifa_cada_entrega' then
    raise exception 'En un san que se rifa no se admite medio número.';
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
                            clave, organizadora_id, medios, ganancia_pct, entran_solos)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo, v_medios, v_pct, v_entran)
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
  select pp.telefono into v_tel from public.personas_privado pp
   where pp.persona_id = v_yo and pp.telefono_validado_en is not null;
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
  if not s.entran_solos then
    raise exception 'Este san es por invitación: pídele tu enlace a quien organiza.';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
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
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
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
      raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
    end if;
  end if;
  insert into public.respuestas_renovacion (renovacion_id, miembro_id, respuesta, numeros)
  values (v_ren, v_yo, p_respuesta, case when p_respuesta = 'si_otra' then p_numeros end)
  on conflict (renovacion_id, miembro_id) do update
    set respuesta = excluded.respuesta, numeros = excluded.numeros, respondida = now();
end;
$function$;

create or replace function public.pedir_division(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if s.orden = 'rifa_cada_entrega' then
    raise exception 'En un san que se rifa no se puede dividir un número.';
  end if;
  if p_nombre is null or trim(p_nombre) = '' then raise exception 'Ponle un nombre a quien invitas'; end if;
  if p_telefono is null or trim(p_telefono) = '' then raise exception 'Falta el teléfono'; end if;
  v_tel := public.telefono_o_error(p_telefono);
  if exists (select 1 from public.divisiones d where d.miembro_id = m.id
             and d.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre')) then
    raise exception 'Ya tienes una división abierta';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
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
$function$;

create or replace function public.armar_san(p_san uuid, p_fechas jsonb, p_gente jsonb)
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
  v_sorteo boolean;
  v_yo boolean;
  e jsonb;
  c jsonb;
  r record;
begin
  perform set_config('misan.sin_anotar', 'on', true);
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede armar el san';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede armar'; end if;
  if s.orden = 'rifa_cada_entrega' then raise exception 'En un san que se rifa no se arman turnos.'; end if;
  v_sorteo := s.orden = 'sorteo_app';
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
      raise exception '% pasa el tope de % por persona', v_nombre, public.num_txt(s.tope_por_persona);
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
    if v_sorteo and exists (select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
                             where not coalesce((k ->> 'pedido')::boolean, false)) then
      raise exception 'En un san que se sortea en la app solo se colocan a mano los turnos pedidos';
    end if;
    if not (v_sorteo and jsonb_array_length(coalesce(e -> 'cobros', '[]'::jsonb)) = 0)
       and (select coalesce(sum((k ->> 'numeros')::numeric), 0)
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
        if v_tel is null then raise exception 'El teléfono de % necesita el código del país.', v_nombre; end if;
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
    if (not v_sorteo and r.suma <> s.numeros_por_fecha) or (v_sorteo and r.suma > s.numeros_por_fecha) then
      raise exception 'La fecha % suma % de %', r.n, public.num_txt(r.suma), s.numeros_por_fecha;
    end if;
  end loop;

  -- Todo cuadra: se guarda en esta misma transacción.
  delete from public.fechas where san_id = p_san;
  delete from public.miembros where san_id = p_san and rol = 'miembro' and estado <> 'activo';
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
    end loop;
  end loop;
  perform set_config('misan.sin_anotar', '', true);
  perform public.anotar_cambios(p_san);
exception
  when invalid_text_representation or invalid_datetime_format or datetime_field_overflow
       or invalid_parameter_value or numeric_value_out_of_range or null_value_not_allowed then
    raise exception 'El armado no tiene el formato correcto';
end;
$function$;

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
  v_tel := public.telefono_o_error(p_telefono);
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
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


revoke execute on function public.gen_codigo_invitacion(), public.invitacion_codigo_trigger(),
  public.invitaciones_del_san(uuid), public.aceptar_invitacion(text), public.rechazar_invitacion(text), public.ver_invitacion(text)
  from public, anon, authenticated;
grant execute on function public.invitaciones_del_san(uuid), public.aceptar_invitacion(text), public.rechazar_invitacion(text) to authenticated;
grant execute on function public.ver_invitacion(text) to anon, authenticated;
