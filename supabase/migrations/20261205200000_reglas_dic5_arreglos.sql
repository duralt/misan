-- MiSan · arreglos de la revisión: teléfono validado, semilla del sorteo dada por el servidor,
-- rifas con medios y divisiones, ganancia y dividir sin cabos sueltos.

-- Comprobación previa: si algo no cumple, falla diciendo qué y cuántas filas.
do $$
declare v integer;
begin
  select count(*) into v from (
    select 1 from public.pagos where tipo::text = 'ganancia' group by fecha_id, de_miembro_id having count(*) > 1
  ) x;
  if v > 0 then
    raise exception 'Hay % grupos de pagos de ganancia repetidos en la tabla pagos: revísalos antes de subir', v;
  end if;
end;
$$;

-- =====================================================================
-- 1 · Teléfono validado
-- =====================================================================
alter table public.personas_privado add column telefono_validado_en timestamptz;
update public.personas_privado pp set telefono_validado_en = now()
  from auth.users u
 where u.id = pp.persona_id and u.phone_confirmed_at is not null and pp.telefono is not null;
alter table public.personas_privado drop constraint personas_privado_telefono_key;
-- Un teléfono validado solo puede estar en una persona; los no validados no estorban a nadie.
create unique index personas_privado_telefono_validado on public.personas_privado (telefono)
  where telefono_validado_en is not null;
create index personas_privado_telefono_idx on public.personas_privado (telefono);

-- =====================================================================
-- 4 · Un solo pago de ganancia por fecha y persona
-- =====================================================================
create unique index pagos_ganancia_unico on public.pagos (fecha_id, de_miembro_id)
  where tipo = 'ganancia';

-- =====================================================================
-- 2 · Semillas del sorteo dadas por el servidor
-- =====================================================================
create table public.semillas_sorteo (
  id uuid primary key default gen_random_uuid(),
  san_id uuid not null references public.sanes (id) on delete cascade,
  huella text not null,
  semilla text not null,
  intento integer not null,
  creada timestamptz not null default now(),
  dado timestamptz not null default now(),
  unique (san_id, huella)
);
create index semillas_sorteo_san_idx on public.semillas_sorteo (san_id, dado desc);
alter table public.semillas_sorteo enable row level security;
revoke all on public.semillas_sorteo from anon, authenticated;
create policy semillas_sorteo_ver on public.semillas_sorteo for select to authenticated
  using (public.es_miembro(san_id));
grant select on public.semillas_sorteo to authenticated;

create function public.semilla_inmutable() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.semilla is distinct from old.semilla or new.huella is distinct from old.huella
     or new.intento is distinct from old.intento or new.san_id is distinct from old.san_id
     or new.creada is distinct from old.creada then
    raise exception 'Una semilla dada no se puede cambiar';
  end if;
  return new;
end;
$$;
create trigger semilla_inmutable before update on public.semillas_sorteo
  for each row execute function public.semilla_inmutable();

-- Huella de una lista (personas, números y turnos pedidos), en orden canónico.
create function public.huella_lista(p_lista jsonb) returns text
language plpgsql immutable set search_path = '' as $$
declare v_txt text;
begin
  if p_lista is null or jsonb_typeof(p_lista) <> 'array' then
    raise exception 'La lista no tiene el formato correcto';
  end if;
  select coalesce(string_agg(x.f, '|' order by x.f), '') into v_txt from (
    select lower(trim(coalesce(e ->> 'nombre', ''))) || ':' || trim_scale((e ->> 'numeros')::numeric)::text || ':' ||
           (coalesce((e ->> 'pedido')::boolean,
                     exists (select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
                              where coalesce((k ->> 'pedido')::boolean, false)),
                     false))::text as f
      from jsonb_array_elements(p_lista) e
  ) x;
  return encode(extensions.digest(v_txt, 'sha256'), 'hex');
exception when invalid_text_representation or numeric_value_out_of_range then
  raise exception 'La lista no tiene el formato correcto';
end;
$$;

create function public.pedir_semilla(p_san uuid, p_lista jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_h text;
  v_sem text;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza pide el sorteo';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede sortear'; end if;
  v_h := public.huella_lista(p_lista);
  select x.semilla into v_sem from public.semillas_sorteo x where x.san_id = p_san and x.huella = v_h;
  if v_sem is not null then
    update public.semillas_sorteo set dado = clock_timestamp() where san_id = p_san and huella = v_h;
    return v_sem;
  end if;
  v_sem := encode(extensions.gen_random_bytes(16), 'hex');
  insert into public.semillas_sorteo (san_id, huella, semilla, intento, dado)
  values (p_san, v_h, v_sem,
          (select coalesce(max(x.intento), 0) + 1 from public.semillas_sorteo x where x.san_id = p_san),
          clock_timestamp());
  return v_sem;
end;
$$;

create function public.comprobar_semilla(p_san uuid, p_semilla text, p_gente jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare x public.semillas_sorteo;
begin
  select * into x from public.semillas_sorteo where san_id = p_san order by dado desc limit 1;
  if not found or x.semilla <> p_semilla or x.huella <> public.huella_lista(p_gente) then
    raise exception 'La lista cambió: pide el sorteo otra vez.';
  end if;
end;
$$;

-- =====================================================================
-- Funciones existentes ajustadas
-- =====================================================================
-- La persona con cuenta que tiene ese teléfono validado y se deja encontrar.
create or replace function public.persona_por_telefono(p_tel text) returns uuid
language sql stable security definer set search_path = '' as $$
  select pp.persona_id
    from public.personas_privado pp join public.personas pe on pe.id = pp.persona_id
   where p_tel is not null and pp.telefono = p_tel and pp.telefono_validado_en is not null and pe.encontrable
   limit 1;
$$;

-- El teléfono validado de quien llama (nulo si no lo ha validado).
create or replace function public.mi_telefono() returns text
language sql stable security definer set search_path = '' as $$
  select pp.telefono from public.personas_privado pp
   where pp.persona_id = auth.uid() and pp.telefono_validado_en is not null;
$$;

-- Deja validado un teléfono y enlaza lo que esperaba ese número.
create function public.fijar_telefono_validado(p_persona uuid, p_tel text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_tel is null then raise exception 'Ese teléfono no es válido'; end if;
  if exists (select 1 from public.personas_privado pp
              where pp.telefono = p_tel and pp.persona_id <> p_persona and pp.telefono_validado_en is not null) then
    raise exception 'Ese teléfono ya está validado en otra cuenta';
  end if;
  update public.personas_privado set telefono = null
   where telefono = p_tel and persona_id <> p_persona and telefono_validado_en is null;
  update public.personas_privado
     set telefono = p_tel,
         telefono_validado_en = case when telefono = p_tel and telefono_validado_en is not null
                                     then telefono_validado_en else now() end
   where persona_id = p_persona;
  update public.miembros m
     set persona_id = p_persona
    from public.miembros_contacto c
   where c.miembro_id = m.id and m.persona_id is null and c.telefono = p_tel
     and not exists (select 1 from public.miembros o where o.san_id = m.san_id and o.persona_id = p_persona);
end;
$$;

-- Solo el servidor (service_role): lo llama la función que comprueba el código por WhatsApp.
create function public.validar_telefono(p_persona uuid, p_telefono text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.personas where id = p_persona) then
    raise exception 'Esa persona no existe';
  end if;
  perform public.fijar_telefono_validado(p_persona, public.normalizar_telefono(p_telefono));
end;
$$;

create or replace function public.nueva_persona()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_tel text;
begin
  v_tel := public.normalizar_telefono(new.phone);
  insert into public.personas (id, nombre, apellido)
  values (new.id, left(coalesce(new.raw_user_meta_data ->> 'nombre', ''), 60),
          left(coalesce(new.raw_user_meta_data ->> 'apellido', ''), 60));
  insert into public.personas_privado (persona_id, telefono, correo)
  values (new.id, v_tel, new.email);
  insert into public.ajustes_avisos (persona_id) values (new.id);
  -- Solo un teléfono confirmado por la cuenta cuenta como «ese número».
  if v_tel is not null and new.phone_confirmed_at is not null then
    perform public.fijar_telefono_validado(new.id, v_tel);
  end if;
  return new;
end;
$$;

create function public.telefono_confirmado() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_tel text := public.normalizar_telefono(new.phone);
begin
  if new.phone_confirmed_at is not null and v_tel is not null
     and exists (select 1 from public.personas where id = new.id) then
    perform public.fijar_telefono_validado(new.id, v_tel);
  end if;
  return new;
end;
$$;
create trigger telefono_confirmado after update of phone, phone_confirmed_at on auth.users
  for each row execute function public.telefono_confirmado();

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

create or replace function public.buscar_por_telefono(p_telefonos text[])
 RETURNS SETOF text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_n integer := coalesce(cardinality(p_telefonos), 0);
  v_hoy integer;
begin
  perform public.quien();
  if v_n > 500 then
    raise exception 'Máximo 500 teléfonos por vez';
  end if;
  select c.cantidad into v_hoy from public.consultas_telefono c
   where c.persona_id = auth.uid() and c.dia = current_date;
  if coalesce(v_hoy, 0) + v_n > 1000 then
    raise exception 'Ya buscaste muchos números hoy; prueba mañana';
  end if;
  insert into public.consultas_telefono as c (persona_id, dia, cantidad)
  values (auth.uid(), current_date, v_n)
  on conflict (persona_id, dia) do update set cantidad = c.cantidad + excluded.cantidad;
  return query
    select pp.telefono from public.personas_privado pp
    join public.personas pe on pe.id = pp.persona_id
    where pe.encontrable and pp.telefono_validado_en is not null and pp.telefono = any (p_telefonos);
end;
$function$;

create or replace function public.responder_invitacion(p_miembro uuid, p_acepta boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare m public.miembros; s public.sanes;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found or m.persona_id is distinct from auth.uid() then
    raise exception 'Esa invitación no es tuya';
  end if;
  if m.estado <> 'invitado' then raise exception 'Ya respondiste esa invitación'; end if;
  select * into s from public.sanes where id = m.san_id for update;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  update public.miembros
     set estado = case when p_acepta then 'activo'::public.estado_miembro else 'rechazo'::public.estado_miembro end,
         unido = case when p_acepta then now() else null end
   where id = p_miembro;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida',
    format('%s %s la invitación a %s', m.nombre, case when p_acepta then 'aceptó' else 'rechazó' end, s.nombre),
    jsonb_build_object('san_id', s.id, 'miembro_id', p_miembro));
end;
$function$;

create or replace function public.enviar_ganancia(p_fecha uuid, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  select * into f from public.fechas where id = p_fecha for update;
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
  v_tel := public.normalizar_telefono(p_telefono);
  if v_tel is null then raise exception 'Ese teléfono no es válido'; end if;
  if exists (select 1 from public.divisiones d where d.miembro_id = m.id
             and d.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre')) then
    raise exception 'Ya tienes una división abierta';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', s.tope_por_persona;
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

create or replace function public.responder_division(p_division uuid, p_acepta boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if d.estado = 'pendiente_cuadre' then
    if p_acepta is distinct from false then raise exception 'Esa división espera el cuadre: solo se puede rechazar'; end if;
  elsif d.estado not in ('esperando', 'aceptada_por_persona') or d.acepta_organiza is not null then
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
$function$;

create or replace function public.cancelar_division(p_division uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if d.estado not in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre') then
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
$function$;

create or replace function public.aplicar_division(p_division uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    if exists (select 1 from public.sorteos o where o.san_id = s.id) then
      insert into public.movimientos_sorteo (san_id, miembro_id, de_n, a_n, de_fecha, a_fecha, por)
      select s.id, v_nuevo, f.n, f.n, null, f.fecha, auth.uid() from public.fechas f where f.id = k.fecha_id;
    end if;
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
$function$;

create or replace function public.cambiar_fecha(p_fecha uuid, p_nueva date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  f public.fechas;
  s public.sanes;
  v_antes date;
  v_despues date;
  r record;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select * into s from public.sanes where id = f.san_id for update;
  if not public.es_organizadora(s.id) then
    raise exception 'Solo quien organiza cambia fechas';
  end if;
  if s.estado not in ('formando', 'activo') then raise exception 'Ese san ya terminó'; end if;
  if f.entregada then raise exception 'Esa fecha ya se entregó'; end if;
  if p_nueva is null then raise exception 'Falta la nueva fecha'; end if;
  select x.fecha into v_antes from public.fechas x where x.san_id = s.id and x.n = f.n - 1;
  select x.fecha into v_despues from public.fechas x where x.san_id = s.id and x.n = f.n + 1;
  if (v_antes is not null and p_nueva <= v_antes) or (v_despues is not null and p_nueva >= v_despues) then
    raise exception '%', case
      when v_antes is not null and v_despues is not null then
        format('Esa fecha tiene que quedar entre el %s y el %s',
               to_char(v_antes, 'DD/MM/YYYY'), to_char(v_despues, 'DD/MM/YYYY'))
      when v_antes is not null then
        format('Esa fecha tiene que quedar después del %s', to_char(v_antes, 'DD/MM/YYYY'))
      else
        format('Esa fecha tiene que quedar antes del %s', to_char(v_despues, 'DD/MM/YYYY'))
    end;
  end if;
  update public.fechas set fecha = p_nueva where id = p_fecha;
  if exists (select 1 from public.sorteos o where o.san_id = s.id) then
    insert into public.movimientos_sorteo (san_id, miembro_id, de_n, a_n, de_fecha, a_fecha, por)
    select s.id, c.miembro_id, f.n, f.n, f.fecha, p_nueva, auth.uid() from public.cobros c where c.fecha_id = p_fecha;
  end if;
  if s.estado = 'activo' then
    for r in
      select m.persona_id from public.miembros m
       where m.san_id = s.id and m.estado = 'activo' and m.persona_id is not null
         and m.persona_id <> auth.uid()
    loop
      perform public.aviso(r.persona_id, 'fecha_cambiada',
        format('La fecha %s de %s cambió al %s', f.n, s.nombre, to_char(p_nueva, 'DD/MM/YYYY')),
        jsonb_build_object('san_id', s.id, 'fecha_id', f.id));
    end loop;
  end if;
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

  if nullif(trim(coalesce(p_semilla, '')), '') is not null then
    perform public.comprobar_semilla(p_san, trim(p_semilla), p_gente);
  end if;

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

-- La política de divisiones usa el teléfono validado.
drop policy divisiones_ver on public.divisiones;
create policy divisiones_ver on public.divisiones for select to authenticated
  using (
    public.es_organizadora(san_id)
    or exists (select 1 from public.miembros m where m.id = miembro_id and m.persona_id = auth.uid())
    or telefono = public.mi_telefono()
  );

-- Sorteos (también los de las rifas), cuántas veces se preparó y los movimientos a mano.
create or replace function public.ver_sorteo(p_san uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  o public.sorteos;
  v_rifas jsonb;
begin
  perform public.quien();
  if not public.es_miembro(p_san) then raise exception 'No eres miembro de este san'; end if;
  select * into o from public.sorteos x where x.san_id = p_san and x.fecha_id is null
   order by x.hecho desc limit 1;
  select coalesce(jsonb_agg(jsonb_build_object('n', f.n, 'fecha', f.fecha, 'clave', r.clave,
           'semilla', r.semilla, 'hecho', r.hecho, 'resultado', r.resultado) order by f.n), '[]'::jsonb)
    into v_rifas
    from public.sorteos r join public.fechas f on f.id = r.fecha_id where r.san_id = p_san;
  if o.id is null and v_rifas = '[]'::jsonb then raise exception 'Este san no se sorteó'; end if;
  return jsonb_build_object(
    'clave', o.clave, 'semilla', o.semilla, 'hecho', o.hecho,
    'entrada', coalesce(o.entrada, '[]'::jsonb), 'fuera', coalesce(o.fuera, '[]'::jsonb),
    'resultado', o.resultado,
    'rifas', v_rifas,
    'preparaciones', jsonb_build_object(
      'intentos', (select count(*) from public.semillas_sorteo z where z.san_id = p_san),
      'detalle', coalesce((select jsonb_agg(jsonb_build_object('intento', z.intento, 'creada', z.creada) order by z.intento)
                             from public.semillas_sorteo z where z.san_id = p_san), '[]'::jsonb)),
    'movimientos', coalesce((
      select jsonb_agg(jsonb_build_object('miembro', mv.miembro_id, 'nombre', m.nombre,
               'de_n', mv.de_n, 'a_n', mv.a_n, 'de_fecha', mv.de_fecha, 'a_fecha', mv.a_fecha,
               'por', mv.por, 'cuando', mv.cuando) order by mv.cuando)
        from public.movimientos_sorteo mv join public.miembros m on m.id = mv.miembro_id
       where mv.san_id = p_san), '[]'::jsonb));
end;
$$;

-- Lo que le llega a quien cobra en una fecha: bruto, cuota propia, ganancia y neto.
create function public.lo_que_te_llega(p_fecha uuid, p_miembro uuid)
returns table (bruto integer, cuota_propia integer, ganancia integer, neto integer)
language plpgsql stable security definer set search_path = '' as $$
declare v_san uuid;
begin
  perform public.quien();
  select f.san_id into v_san from public.fechas f where f.id = p_fecha;
  if v_san is null then raise exception 'Esa fecha no existe'; end if;
  if not public.es_miembro(v_san) then raise exception 'No eres miembro de este san'; end if;
  return query
    select e.bruto, e.cuota_propia, e.ganancia, e.neto from public.estado_cuotas e
     where e.fecha_id = p_fecha and e.miembro_id = p_miembro;
end;
$$;

-- =====================================================================
-- Permisos
-- =====================================================================
revoke execute on function
  public.persona_por_telefono(text), public.mi_telefono(), public.fijar_telefono_validado(uuid, text),
  public.validar_telefono(uuid, text), public.telefono_confirmado(),
  public.semilla_inmutable(), public.huella_lista(jsonb), public.comprobar_semilla(uuid, text, jsonb),
  public.pedir_semilla(uuid, jsonb), public.ver_sorteo(uuid), public.lo_que_te_llega(uuid, uuid),
  public.unirse_con_clave(text, numeric), public.buscar_por_telefono(text[]),
  public.responder_invitacion(uuid, boolean), public.enviar_ganancia(uuid, text),
  public.crear_san(jsonb), public.pedir_division(uuid, text, text, numeric),
  public.responder_division(uuid, boolean), public.cancelar_division(uuid),
  public.aplicar_division(uuid), public.cambiar_fecha(uuid, date),
  public.armar_san(uuid, jsonb, jsonb, text)
  from public, anon, authenticated;
grant execute on function public.validar_telefono(uuid, text) to service_role;
grant execute on function public.mi_telefono() to authenticated;
grant execute on function
  public.pedir_semilla(uuid, jsonb), public.ver_sorteo(uuid), public.lo_que_te_llega(uuid, uuid),
  public.unirse_con_clave(text, numeric), public.buscar_por_telefono(text[]),
  public.responder_invitacion(uuid, boolean), public.enviar_ganancia(uuid, text),
  public.crear_san(jsonb), public.pedir_division(uuid, text, text, numeric),
  public.responder_division(uuid, boolean), public.cancelar_division(uuid),
  public.cambiar_fecha(uuid, date), public.armar_san(uuid, jsonb, jsonb, text)
  to authenticated;
