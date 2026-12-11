-- DB43: una persona con varios números cobra en varias fechas (PASO 1).
-- El tope de «una fecha» vale por COBRO, no por persona. La plata ya se calcula por (fecha, persona).
-- Quedan fuera hasta el PASO 2: sortear, dividir y salir del san para quien lleva más de un turno (con mensaje).

drop index if exists public.cobros_un_cobro_por_miembro;

-- Dos chequeos distintos, cada uno con su función:
--   revisar_numeros(medios, n)     lo que puede llevar UNA PERSONA (½ o enteros; ½ solo con medios). Sin tope por fecha.
--   revisar_cobro(medios, n, npf)  lo que se cobra en UNA FECHA: lo anterior y no más de los números por fecha.
drop function public.revisar_numeros(boolean, numeric, numeric);
create function public.revisar_numeros(p_medios boolean, p_numeros numeric)
returns void language plpgsql immutable set search_path = ''
as $f$
begin
  if p_numeros is null or p_numeros <= 0 then
    raise exception 'Los números tienen que ser más de cero';
  end if;
  if not (p_numeros = 0.5 or (p_numeros >= 1 and p_numeros = trunc(p_numeros))) then
    raise exception 'Los números van de medio o enteros: ½, 1, 2, 3…';
  end if;
  if p_numeros = 0.5 and not p_medios then raise exception 'Este san no admite medio número'; end if;
end;
$f$;
create function public.revisar_cobro(p_medios boolean, p_numeros numeric, p_max numeric)
returns void language plpgsql immutable set search_path = ''
as $f$
begin
  perform public.revisar_numeros(p_medios, p_numeros);
  if p_max is not null and p_numeros > p_max then
    raise exception 'Una persona no puede llevar más números de los que se cobran en una fecha.';
  end if;
end;
$f$;
revoke all on function public.revisar_numeros(boolean, numeric) from public, anon, authenticated;
revoke all on function public.revisar_cobro(boolean, numeric, numeric) from public, anon, authenticated;
CREATE OR REPLACE FUNCTION public.agregar_enlace(p_san uuid, p_numeros numeric, p_para text DEFAULT NULL::text)
 RETURNS TABLE(miembro_id uuid, codigo text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare s public.sanes; v_para text := nullif(trim(coalesce(p_para, '')), ''); v_n integer; v_id uuid; v_cod text;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede invitar';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede invitar'; end if;
  if v_para is not null and char_length(v_para) > 60 then raise exception 'El nombre va hasta 60 letras'; end if;
  perform public.revisar_numeros(s.medios, p_numeros);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  perform public.revisar_tope_personas(p_san);
  if p_numeros > s.cupo - public.numeros_ocupados(p_san) then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(p_san));
  end if;
  perform public.usar_tope('personas');
  if v_para is null then
    select min(i) into v_n from generate_series(1, 1000) i
     where not exists (select 1 from public.miembros m where m.san_id = p_san and m.nombre = 'Invitación ' || i);
    v_para := 'Invitación ' || v_n;
  end if;
  v_id := public.agregar_invitado(p_san, v_para, null, p_numeros, null);
  select c.codigo into v_cod from public.miembros_invitacion c where c.miembro_id = v_id;
  return query select v_id, v_cod;
end;
$function$;

CREATE OR REPLACE FUNCTION public.asignar_numeros(p_miembro uuid, p_numeros numeric)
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

CREATE OR REPLACE FUNCTION public.crear_san(p jsonb)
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
  v_tope_personas integer;
  v_max_personas integer;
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
    v_tope_personas := (p ->> 'tope_personas')::integer;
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
  if v_cupo is null or v_cupo not between 2 and 100 then
    raise exception 'Un san puede tener de 2 a 100 números';
  end if;
  if v_tope_personas is not null then
    v_max_personas := least(100, case when v_medios then 2 * v_cupo else v_cupo end);
    if v_tope_personas < 2 or v_tope_personas > v_max_personas then
      raise exception 'El tope de personas va de 2 a %', v_max_personas;
    end if;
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
  if v_pct not between 0 and 10 then raise exception 'La comisión va de 0 %% a 10 %%'; end if;
  perform public.revisar_numeros(v_medios, v_mis);
  if v_medios and (v_cuota % 2 <> 0 or (v_cupo * v_cuota) % v_npf <> 0
                   or ((v_cupo * v_cuota) / v_npf) % 2 <> 0) then
    raise exception 'Con medio número, lo que paga cada número tiene que ser par';
  end if;

  loop
    v_clave := public.gen_clave();
    exit when not exists (select 1 from public.sanes where clave = v_clave);
  end loop;

  perform public.usar_tope('sanes');
  insert into public.sanes (nombre, modalidad, frecuencia, dias, cuota, cupo, numeros_por_fecha,
                            tope_por_persona, ganancia, pago_via, gracia_dias, orden, primer_pago,
                            clave, organizadora_id, medios, ganancia_pct, entran_solos, tope_personas)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo, v_medios, v_pct, v_entran, v_tope_personas)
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

CREATE OR REPLACE FUNCTION public.invitar(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric DEFAULT 1, p_sin_app boolean DEFAULT false)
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
  if nullif(trim(coalesce(p_telefono, '')), '') is null then
    v_tel := null;
  else
    v_tel := public.telefono_o_error(p_telefono);
    if exists (select 1 from public.personas_privado pp where pp.persona_id = auth.uid() and pp.telefono = v_tel) then raise exception 'Ese número es el tuyo'; end if;
  end if;
  perform public.revisar_numeros(s.medios, p_numeros);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  if v_tel is not null and exists (
    select 1 from public.miembros_contacto c join public.miembros m on m.id = c.miembro_id
    where m.san_id = p_san and c.telefono = v_tel and m.estado in ('invitado', 'activo')
  ) then
    raise exception 'Ya invitaste a ese número';
  end if;
  perform public.revisar_tope_personas(p_san);
  if p_numeros > s.cupo - public.numeros_ocupados(p_san) then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(p_san));
  end if;
  perform public.usar_tope('personas');
  if coalesce(p_sin_app, false) then
    return public.agregar_sin_app(p_san, p_nombre, v_tel, p_numeros);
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
    perform public.aviso(v_persona, 'invitacion', format('%s te invitó a %s', public.quien_corto(s.organizadora_id), s.nombre), jsonb_build_object('san_id', p_san, 'miembro_id', v_id));
  end if;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.responder_renovacion(p_san uuid, p_respuesta respuesta_renovacion, p_numeros numeric DEFAULT NULL::numeric)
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
      raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
    end if;
  end if;
  insert into public.respuestas_renovacion (renovacion_id, miembro_id, respuesta, numeros)
  values (v_ren, v_yo, p_respuesta, case when p_respuesta = 'si_otra' then p_numeros end)
  on conflict (renovacion_id, miembro_id) do update
    set respuesta = excluded.respuesta, numeros = excluded.numeros, respondida = now();
end;
$function$;

CREATE OR REPLACE FUNCTION public.unirse_con_clave(p_clave text, p_numeros numeric DEFAULT 1)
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
  -- el nombre sale de la cuenta de quien entra (se usa en el aviso a quien organiza)
  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Sin nombre') into v_nombre
    from public.personas pe where pe.id = v_yo;
  select pp.telefono into v_tel from public.personas_privado pp
   where pp.persona_id = v_yo and pp.telefono_validado_en is not null;
  select * into v_m from public.miembros m where m.san_id = s.id and m.persona_id = v_yo;
  if v_m.id is null and v_tel is not null then
    select m.* into v_m from public.miembros m
      join public.miembros_contacto c on c.miembro_id = m.id
     where m.san_id = s.id and m.persona_id is null and not m.sin_app and c.telefono = v_tel
     limit 1;
  end if;
  if v_m.id is not null then
    if v_m.estado = 'activo' then raise exception 'Ya estás en este san'; end if;
    if v_m.estado in ('rechazo', 'salio') then perform public.revisar_tope_personas(s.id); end if;
    if v_m.estado in ('rechazo', 'salio')
       and v_m.numeros > s.cupo - public.numeros_ocupados(s.id) then
      raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(s.id));
    end if;
    update public.miembros set persona_id = v_yo, estado = 'activo', unido = now() where id = v_m.id;
    if s.organizadora_id <> v_yo then
      perform public.aviso(s.organizadora_id, 'se_unio', format('%s se unió a %s', public.nombre_corto(v_nombre), s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', v_m.id));
    end if;
    return v_m.id;
  end if;
  if not s.entran_solos then
    raise exception 'Este san es por invitación: pídele tu enlace a quien organiza.';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  perform public.revisar_tope_personas(s.id);
  if p_numeros > s.cupo - public.numeros_ocupados(s.id) then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(s.id));
  end if;
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado, unido)
  values (s.id, v_yo, v_nombre, p_numeros, 'activo', now())
  returning id into v_id;
  if v_tel is not null then
    insert into public.miembros_contacto (miembro_id, telefono) values (v_id, v_tel);
  end if;
  if s.organizadora_id <> v_yo then
    perform public.aviso(s.organizadora_id, 'se_unio', format('%s se unió a %s', public.nombre_corto(v_nombre), s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', v_id));
  end if;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.pedir_division(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric)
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
  v_clave text;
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
  -- DB43 (PASO 1): partir un número de quien cobra en varias fechas todavía no está resuelto
  if (select count(*) from public.cobros k where k.miembro_id = m.id and k.tomado_de is null) > 1 then
    raise exception 'Todavía no se puede dividir si llevas más de un turno.';
  end if;
  if s.orden = 'rifa_cada_entrega' then
    raise exception 'En un san que se rifa no se puede dividir un número.';
  end if;
  if p_nombre is null or trim(p_nombre) = '' then raise exception 'Ponle un nombre a quien invitas'; end if;
  if p_telefono is null or trim(p_telefono) = '' then raise exception 'Falta el teléfono'; end if;
  v_tel := public.telefono_o_error(p_telefono);
  if exists (select 1 from public.miembros_contacto c join public.miembros o on o.id = c.miembro_id
              where o.san_id = p_san and o.sin_app and c.telefono = v_tel) then
    raise exception 'Para dividir, esa persona necesita la app.';
  end if;
  if exists (select 1 from public.divisiones d where d.miembro_id = m.id
             and d.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre')) then
    raise exception 'Ya tienes una división abierta';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  v_resto := m.numeros - p_numeros;
  if v_resto <= 0 then raise exception 'Tienes que quedarte con una parte'; end if;
  perform public.revisar_numeros(s.medios, v_resto);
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
  perform public.revisar_tope_personas(p_san);
  loop
    v_clave := public.gen_clave();
    exit when not exists (select 1 from public.divisiones x where x.clave = v_clave);
  end loop;
  insert into public.divisiones (san_id, miembro_id, nombre, telefono, numeros, clave)
  values (p_san, m.id, trim(p_nombre), v_tel, p_numeros, v_clave) returning id into v_id;
  perform public.aviso(v_persona, 'division_pedida', format('%s te invita a dividir un número en %s', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('division_id', v_id, 'san_id', p_san));
  perform public.aviso(s.organizadora_id, 'division_pedida', format('%s quiere dividir su número en %s con %s', public.nombre_corto(m.nombre), s.nombre, public.nombre_corto(trim(p_nombre))), jsonb_build_object('division_id', v_id, 'san_id', p_san));
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.armar_san(p_san uuid, p_fechas jsonb, p_gente jsonb, p_cupo numeric DEFAULT NULL::numeric)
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
  v_cods text[];
  v_usados text[] := '{}';
  v_cod text;
  v_mid uuid;
  v_keep uuid[] := '{}';
  v_prev jsonb;
  mm public.miembros;
  v_nuevos integer := 0;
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
  select * into v_org from public.miembros where san_id = p_san and rol = 'organizadora';
  -- DB16: el cambio de cupo va en la misma transacción: si el armado falla, el cupo no cambia
  if p_cupo is not null then
    perform public.cambiar_cupo(p_san, p_cupo);
    select * into s from public.sanes where id = p_san;
  end if;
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
    -- DB41: una persona que ya tiene fila (con enlace o que ya entró) viene con su miembro_id
    v_mid := null;
    if nullif(trim(coalesce(e ->> 'miembro_id', '')), '') is not null then
      v_mid := (e ->> 'miembro_id')::uuid;
      select * into mm from public.miembros x where x.id = v_mid;
      if not found or mm.san_id <> p_san or mm.rol <> 'miembro' or mm.sin_app or mm.estado not in ('invitado', 'activo')
         or v_yo or v_mid = any (v_keep) then
        raise exception 'Esa persona no es de este san';
      end if;
      v_keep := v_keep || v_mid;
      v_nombre := mm.nombre;
    end if;
    if v_yo and coalesce((e ->> 'sin_app')::boolean, false) then
      raise exception 'Quien organiza no puede ser una persona sin la app';
    end if;
    if v_nombre = '' then raise exception 'Falta el nombre de una persona'; end if;
    if v_numeros is null or v_numeros <= 0 then
      raise exception '% tiene que llevar más de cero números', v_nombre;
    end if;
    if s.tope_por_persona is not null and v_numeros > s.tope_por_persona then
      raise exception '% pasa el tope de % por persona', v_nombre, public.num_txt(s.tope_por_persona);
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
    perform public.revisar_cobro(s.medios, (k ->> 'numeros')::numeric, s.numeros_por_fecha)
      from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k;
    if exists (
      select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
      group by (k ->> 'n')::int having count(*) > 1
    ) then
      raise exception '% aparece dos veces en la misma fecha', v_nombre;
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
    if not v_yo and v_mid is null then
      if nullif(trim(coalesce(e ->> 'telefono', '')), '') is not null then
        v_tel := public.normalizar_telefono(e ->> 'telefono');
        if v_tel is null then raise exception 'El teléfono de % necesita el código del país.', v_nombre; end if;
        if v_tel = any (v_tels) then raise exception 'Hay un teléfono repetido'; end if;
        v_tels := v_tels || v_tel;
        if public.persona_por_telefono(v_tel) = auth.uid()
           or exists (select 1 from public.personas_privado pp where pp.persona_id = auth.uid() and pp.telefono = v_tel) then
          raise exception 'El teléfono de % es el tuyo', v_nombre;
        end if;
      end if;
    end if;
    v_total := v_total + v_numeros;
  end loop;

  -- DB41: quien ya entró tiene que seguir en el armado
  select m.nombre into v_nombre from public.miembros m
   where m.san_id = p_san and m.rol = 'miembro' and m.estado = 'activo' and not m.sin_app and not (m.id = any (v_keep))
   order by m.nombre limit 1;
  if found then raise exception 'Falta incluir a %: ya entró al san', v_nombre; end if;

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

  if s.tope_personas is not null
     and jsonb_array_length(p_gente) + (case when v_orgs = 0 then 1 else 0 end) > s.tope_personas then
    raise exception 'Este san es de % personas y ya están completas', s.tope_personas;
  end if;
  perform public.usar_tope('personas', (select count(*)::int from jsonb_array_elements(p_gente) x where not coalesce((x ->> 'yo')::boolean, false) and nullif(trim(coalesce(x ->> 'miembro_id', '')), '') is null));
  -- Todo cuadra: se guarda en esta misma transacción.
  -- DB39: los enlaces personales de quien aún no aceptó sobreviven al guardado
  select coalesce(array_agg(c.codigo), '{}') into v_cods
    from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id
   where m.san_id = p_san and m.rol = 'miembro' and m.estado <> 'activo' and not m.sin_app;
  select coalesce(jsonb_agg(jsonb_build_object('miembro', k.miembro_id, 'fecha', f.fecha, 'numeros', k.numeros)), '[]'::jsonb)
    into v_prev
    from public.cobros k join public.fechas f on f.id = k.fecha_id
   where f.san_id = p_san and k.pedido and k.pedido_por = 'persona';
  delete from public.fechas where san_id = p_san;
  delete from public.miembros where san_id = p_san and rol = 'miembro' and (estado <> 'activo' or sin_app) and not (id = any (v_keep));
  for e in select x from jsonb_array_elements(p_fechas) x order by (x ->> 'n')::int loop
    insert into public.fechas (san_id, n, fecha)
    values (p_san, (e ->> 'n')::smallint, (e ->> 'fecha')::date);
  end loop;
  for e in select x from jsonb_array_elements(p_gente) x loop
    v_numeros := (e ->> 'numeros')::numeric;
    if coalesce((e ->> 'yo')::boolean, false) then
      v_m := v_org.id;
      update public.miembros set numeros = v_numeros where id = v_m;
    elsif nullif(trim(coalesce(e ->> 'miembro_id', '')), '') is not null then
      v_m := (e ->> 'miembro_id')::uuid;
      update public.miembros set numeros = v_numeros where id = v_m;
    else
      v_tel := public.normalizar_telefono(nullif(trim(coalesce(e ->> 'telefono', '')), ''));
      if coalesce((e ->> 'sin_app')::boolean, false) then
        v_m := public.agregar_sin_app(p_san, e ->> 'nombre', v_tel, v_numeros);
      else
        v_m := public.agregar_invitado(p_san, e ->> 'nombre', v_tel, v_numeros,
                                       public.persona_por_telefono(v_tel));
        v_cod := nullif(trim(coalesce(e ->> 'codigo', '')), '');
        if v_cod is not null and v_cod = any (v_cods) and not (v_cod = any (v_usados)) then
          update public.miembros_invitacion set codigo = v_cod where miembro_id = v_m;
          if found then v_usados := v_usados || v_cod; end if;
        end if;
      end if;
    end if;
    for c in select k from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k loop
      select f.id into v_fecha from public.fechas f where f.san_id = p_san and f.n = (c ->> 'n')::int;
      insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido, pedido_por)
      values (v_fecha, v_m, (c ->> 'numeros')::numeric, s.pago_via, coalesce((c ->> 'pedido')::boolean, false),
              case when coalesce((c ->> 'pedido')::boolean, false) and exists (
                select 1 from jsonb_array_elements(v_prev) q
                 where q ->> 'miembro' = v_m::text and (q ->> 'fecha')::date = (select ff.fecha from public.fechas ff where ff.id = v_fecha)
                   and (q ->> 'numeros')::numeric = (c ->> 'numeros')::numeric) then 'persona' end);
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

CREATE OR REPLACE FUNCTION public.validar_reparto(p_san uuid, p_fechas jsonb)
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
  if exists (
    select 1 from jsonb_array_elements(p_fechas) e, jsonb_array_elements(e -> 'cobros') c
    where c ? 'pedido' and jsonb_typeof(c -> 'pedido') not in ('boolean', 'null')
  ) then
    raise exception 'Un cobro tiene mal indicado si el turno es fijo';
  end if;
  perform public.revisar_cobro(s.medios, (c ->> 'numeros')::numeric, s.numeros_por_fecha)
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

CREATE OR REPLACE FUNCTION public.sortear_reparto(p_san uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  v_fechas date[];
  v_ent jsonb;
  v_sem text;
  v_r jsonb;
  v_res jsonb;
  v_veces integer;
  v_tot numeric;
  v_huella text;
  v_prev public.sorteos;
  v_foto jsonb;
  v_cambios jsonb;
  a jsonb;
  v_f uuid;
  v_hay_fechas boolean;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede sortear';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede sortear'; end if;
  if s.orden <> 'sorteo_app' then raise exception 'Este san no se sortea en la app'; end if;
  perform 1 from public.miembros m where m.san_id = p_san for update;
  if (select count(*) from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo')) < 2 then
    raise exception 'El san necesita al menos 2 personas.';
  end if;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado = 'invitado'
              and not exists (select 1 from public.cobros c where c.miembro_id = m.id and c.pedido)) then
    raise exception 'Falta gente por responder la invitación';
  end if;
  select coalesce(sum(m.numeros), 0) into v_tot from public.miembros m
   where m.san_id = p_san and m.estado in ('invitado', 'activo');
  if v_tot < s.cupo then
    raise exception 'Faltan miembros: hay % y el cupo es %', public.num_txt(v_tot), public.num_txt(s.cupo);
  end if;
  -- DB43 (PASO 1): el sorteo todavía no reparte los números de una persona en fechas distintas
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo') and m.numeros > s.numeros_por_fecha) then
    raise exception 'Todavía no se puede sortear si alguien lleva más números de los que cobra una fecha. Pon las fechas a mano.';
  end if;
  v_ent := public.entrada_sorteo(p_san);
  v_hay_fechas := exists (select 1 from public.fechas f where f.san_id = p_san);
  if not v_hay_fechas then
    v_fechas := public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias, s.cupo / s.numeros_por_fecha);
    v_ent := jsonb_set(v_ent, '{fechas}', (
      select jsonb_agg(jsonb_build_object('n', t.i, 'fecha', t.d, 'cap', s.numeros_por_fecha) order by t.i)
        from unnest(v_fechas) with ordinality as t(d, i)));
  end if;
  v_huella := encode(extensions.digest((jsonb_set(v_ent, '{fijos}', coalesce((
      select jsonb_agg(f - 'pedido_por' order by o) from jsonb_array_elements(v_ent -> 'fijos') with ordinality t(f, o)), '[]'::jsonb)))::text, 'sha256'), 'hex');
  select * into v_prev from public.sorteos o where o.san_id = p_san and o.fecha_id is null order by o.hecho desc limit 1;
  if found and v_prev.huella = v_huella then
    raise exception 'Este san ya se sorteó con esta lista.';
  end if;
  v_sem := encode(extensions.gen_random_bytes(16), 'hex');
  v_r := public.repartir(v_sem, v_ent -> 'entran', v_ent -> 'fechas');
  if not (v_r ->> 'ok')::boolean then
    if (v_r ->> 'tope_de_pasos')::boolean then
      return jsonb_build_object('ok', false, 'tope_de_pasos', true,
        'mensaje', 'No se encontró un reparto a tiempo. Vuelve a intentarlo.');
    end if;
    return jsonb_build_object('ok', false, 'tope_de_pasos', false,
      'mensaje', format('A %s no le caben sus números juntos.', v_r ->> 'no_cabe'),
      'no_cabe', v_r ->> 'no_cabe', 'libres', v_r -> 'libres');
  end if;
  -- con el reparto en la mano: guarda (los triggers no anotan esto, es el sorteo mismo)
  perform set_config('misan.sin_anotar', 'on', true);
  if not v_hay_fechas then
    insert into public.fechas (san_id, n, fecha)
    select p_san, t.i::smallint, t.d from unnest(v_fechas) with ordinality as t(d, i);
  end if;
  delete from public.cobros c using public.fechas f
   where c.fecha_id = f.id and f.san_id = p_san and not c.pedido;
  v_res := '[]'::jsonb;
  for a in select x from jsonb_array_elements(v_r -> 'asignacion') x loop
    select f.id into v_f from public.fechas f where f.san_id = p_san and f.n = (a ->> 'n')::int;
    insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido)
    select v_f, m.id, m.numeros, s.pago_via, false from public.miembros m where m.id = (a ->> 'miembro')::uuid;
    v_res := v_res || jsonb_build_object('miembro', a ->> 'miembro', 'n', (a ->> 'n')::int,
      'numeros', (select m.numeros from public.miembros m where m.id = (a ->> 'miembro')::uuid));
  end loop;
  v_foto := public.foto_lista(p_san);
  -- qué cambió en la lista respecto al sorteo anterior (sin contar dónde cayó cada quien)
  v_cambios := case when v_prev.id is null or v_prev.foto is null then '[]'::jsonb else (
    select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(public.diff_fotos(v_prev.foto, v_foto)) x
     where x ->> 'tipo' <> 'fecha') end;
  insert into public.sorteos (san_id, clave, semilla, hecho_por, resultado, entrada, fuera, huella, foto, cambios)
  values (p_san, s.clave, v_sem, auth.uid(), v_res, v_ent, v_ent -> 'fijos', v_huella, v_foto, v_cambios);
  update public.sanes set foto_anotada = v_foto where id = p_san;
  perform set_config('misan.sin_anotar', '', true);
  select count(*) into v_veces from public.sorteos o where o.san_id = p_san and o.fecha_id is null;
  return jsonb_build_object('ok', true, 'clave', v_sem, 'veces', v_veces, 'resultado', v_res);
end;
$function$;

CREATE OR REPLACE FUNCTION public.pedir_salida(p_san uuid, p_miembro uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  m public.miembros;
  k record;
  v_es_org boolean;
  v_id uuid;
  v_cubre uuid;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found then raise exception 'Ese san no existe'; end if;
  v_es_org := public.es_organizadora(p_san);
  if p_miembro is null then
    select * into m from public.miembros x where x.san_id = p_san and x.persona_id = auth.uid() and x.estado in ('activo', 'salio');
  else
    select * into m from public.miembros x where x.id = p_miembro and x.san_id = p_san;
  end if;
  if m.id is null then raise exception 'No eres miembro de este san'; end if;
  perform public.bloquear_miembros(array[m.id]);
  if m.persona_id is distinct from auth.uid() and not v_es_org then
    raise exception 'Solo quien organiza saca a otra persona del san';
  end if;
  if s.estado <> 'activo' then raise exception 'El san no está andando'; end if;
  if s.orden = 'rifa_cada_entrega' then
    raise exception 'En un san que se rifa todavía no se puede salir a mitad.';
  end if;
  if m.estado <> 'activo' then raise exception 'Esa persona ya no está en el san'; end if;
  if m.rol = 'organizadora' then raise exception 'Quien organiza no puede salir del san.'; end if;
  -- DB43 (PASO 1): salir con varios turnos todavía no está resuelto
  if (select count(*) from public.cobros c where c.miembro_id = m.id and c.tomado_de is null) > 1 then
    raise exception 'Todavía no se puede salir del san si llevas más de un turno. Habla con quien organiza.';
  end if;
  select c.id, c.fecha_id, f.fecha, f.entregada into k from public.cobros c join public.fechas f on f.id = c.fecha_id
   where c.miembro_id = m.id and c.tomado_de is null;
  if k.id is null then raise exception 'Esa persona todavía no tiene fecha de cobro'; end if;
  if k.entregada or k.fecha <= current_date then
    raise exception 'Ya cobraste: no puedes salir. Sigues pagando tus cuotas.';
  end if;
  if exists (select 1 from public.estado_cuotas e
              where e.miembro_id = m.id and e.fecha <= current_date and e.debe > 0 and e.confirmado + e.enviado < e.debe) then
    raise exception 'Págala antes de salir.';
  end if;
  if exists (select 1 from public.pagos g where g.para_miembro_id = m.id and g.fecha_id = k.fecha_id
               and g.estado in ('enviado', 'confirmado') and g.tipo::text <> 'devolucion') then
    raise exception 'Ya te pagaron cuotas de tu fecha: no puedes salir.';
  end if;
  select cb.cubre_miembro_id into v_cubre from public.cubiertas cb where cb.deudor_miembro_id = m.id and cb.estado = 'abierta' limit 1;
  if v_cubre is not null then
    raise exception 'Le debes una cuota a %: págasela antes de salir.', (select mm.nombre from public.miembros mm where mm.id = v_cubre);
  end if;
  if exists (select 1 from public.divisiones d where d.miembro_id = m.id
             and d.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver')) then
    raise exception 'Primero resuelve la división abierta.';
  end if;
  begin
    insert into public.salidas (san_id, miembro_id, pedida_por) values (p_san, m.id, auth.uid()) returning id into v_id;
  exception when unique_violation then
    raise exception 'Ya hay una salida abierta para esa persona.';
  end;
  perform public.aviso(s.organizadora_id, 'salida_pedida', format('%s quiere salir de %s · hay que buscar quién tome su número', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('salida_id', v_id, 'san_id', p_san));
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.cambio_regla(p_fecha_de uuid, p_miembro_de uuid, p_fecha_con uuid, p_miembro_con uuid, p_cambio uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if exists (select 1 from public.fechas f where f.id in (p_fecha_de, p_fecha_con) and f.fecha <= public.hoy_rd()) then
    return 'Solo se cambian turnos de fechas que no han llegado';
  end if;
  if exists (select 1 from public.fechas f where f.id in (p_fecha_de, p_fecha_con) and f.entregada)
     or exists (select 1 from public.pagos p
                 where p.estado in ('enviado', 'confirmado')
                   and ((p.fecha_id = p_fecha_de and p.para_miembro_id = p_miembro_de)
                     or (p.fecha_id = p_fecha_con and p.para_miembro_id = p_miembro_con))) then
    return 'Ese turno ya tiene pagos: no se puede cambiar';
  end if;
  -- DB43: quien ya cobra en la otra fecha no puede cobrar dos veces en ella
  if exists (select 1 from public.cobros c where (c.fecha_id = p_fecha_con and c.miembro_id = p_miembro_de)
                                              or (c.fecha_id = p_fecha_de and c.miembro_id = p_miembro_con)) then
    return 'Ya cobras en esa fecha';
  end if;
  if (select c.numeros from public.cobros c where c.fecha_id = p_fecha_de and c.miembro_id = p_miembro_de)
     is distinct from
     (select c.numeros from public.cobros c where c.fecha_id = p_fecha_con and c.miembro_id = p_miembro_con) then
    return 'Solo se pueden cambiar turnos entre quienes llevan los mismos números';
  end if;
  if exists (select 1 from public.cambios_turno t
              where t.estado in ('pedido', 'por_aprobar') and t.id is distinct from p_cambio
                and ((t.fecha_de_id = p_fecha_de and t.de_miembro_id = p_miembro_de) or (t.fecha_con_id = p_fecha_de and t.con_miembro_id = p_miembro_de)
                  or (t.fecha_de_id = p_fecha_con and t.de_miembro_id = p_miembro_con) or (t.fecha_con_id = p_fecha_con and t.con_miembro_id = p_miembro_con))) then
    return 'Ya hay un cambio pendiente con ese turno';
  end if;
  return null;
end;
$function$;


-- DB43: con varios cobros, la «fecha de cobro» de una persona es la más cercana (antes: una cualquiera). Solo la usan
-- las devoluciones y el aviso de «está saliendo», que en el PASO 1 no alcanzan a quien tiene más de un turno.
create or replace function public.fecha_de_cobro(p_miembro uuid)
returns uuid language sql stable security definer set search_path = ''
as $f$
  select c.fecha_id from public.cobros c join public.fechas f on f.id = c.fecha_id
   where c.miembro_id = p_miembro and c.tomado_de is null order by f.fecha, c.id limit 1;
$f$;

create or replace function public.foto_lista(p_san uuid)
returns jsonb language sql stable security definer set search_path = ''
as $f$
  select jsonb_build_object('miembros', coalesce((
    select jsonb_agg(z.x order by z.id)
      from (
        select m.id,
               jsonb_build_object('miembro', m.id, 'nombre', m.nombre, 'numeros', m.numeros,
                 'fijo', coalesce((array_agg(c.pedido order by coalesce(c.pedido, false) desc, f.n))[1], false),
                 'n', (array_agg(f.n order by coalesce(c.pedido, false) desc, f.n))[1],
                 'fecha', (array_agg(f.fecha order by coalesce(c.pedido, false) desc, f.n))[1],
                 'pedido_por', (array_agg(c.pedido_por order by coalesce(c.pedido, false) desc, f.n))[1])
               || case when count(c.id) > 1 then jsonb_build_object('ns', jsonb_agg(f.n order by f.n)) else '{}'::jsonb end as x
          from public.miembros m
          left join public.cobros c on c.miembro_id = m.id and c.tomado_de is null
          left join public.fechas f on f.id = c.fecha_id
         where m.san_id = p_san and m.estado in ('invitado', 'activo')
           and not exists (select 1 from public.salidas sx where sx.toma_miembro_id = m.id and sx.estado in ('esperando_persona', 'por_devolver'))
           and not exists (select 1 from public.divisiones dx where dx.nuevo_miembro_id = m.id and dx.estado = 'por_devolver')
         group by m.id, m.nombre, m.numeros
      ) z), '[]'::jsonb));
$f$;

-- el historial («qué cambió en la lista») también ve el cambio de la segunda fecha de quien tiene varias
create or replace function public.diff_fotos(p_antes jsonb, p_ahora jsonb)
returns jsonb language sql immutable set search_path = ''
as $f$
  with a as (select x ->> 'miembro' as id, x from jsonb_array_elements(coalesce(p_antes -> 'miembros', '[]'::jsonb)) x),
       b as (select x ->> 'miembro' as id, x from jsonb_array_elements(coalesce(p_ahora -> 'miembros', '[]'::jsonb)) x),
       d as (
    select 'entra' as tipo, b.id, b.x ->> 'nombre' as nombre, null::jsonb as de, b.x -> 'numeros' as a,
           null::int as de_n, (b.x ->> 'n')::int as a_n, null::date as de_fecha, (b.x ->> 'fecha')::date as a_fecha
      from b where not exists (select 1 from a where a.id = b.id)
    union all
    select 'sale', a.id, a.x ->> 'nombre', a.x -> 'numeros', null,
           (a.x ->> 'n')::int, null, (a.x ->> 'fecha')::date, null
      from a where not exists (select 1 from b where b.id = a.id)
    union all
    select 'numeros', b.id, b.x ->> 'nombre', a.x -> 'numeros', b.x -> 'numeros',
           (a.x ->> 'n')::int, (b.x ->> 'n')::int, (a.x ->> 'fecha')::date, (b.x ->> 'fecha')::date
      from a join b using (id) where (a.x ->> 'numeros')::numeric <> (b.x ->> 'numeros')::numeric
    union all
    select 'turno_fijo', b.id, b.x ->> 'nombre',
           case when (a.x ->> 'fijo')::boolean then a.x -> 'n' end, case when (b.x ->> 'fijo')::boolean then b.x -> 'n' end,
           (a.x ->> 'n')::int, (b.x ->> 'n')::int, (a.x ->> 'fecha')::date, (b.x ->> 'fecha')::date
      from a join b using (id)
     where (a.x ->> 'fijo')::boolean is distinct from (b.x ->> 'fijo')::boolean
        or ((b.x ->> 'fijo')::boolean and (a.x ->> 'n') is distinct from (b.x ->> 'n'))
    union all
    select 'fecha', b.id, b.x ->> 'nombre', null, null,
           (a.x ->> 'n')::int, (b.x ->> 'n')::int, (a.x ->> 'fecha')::date, (b.x ->> 'fecha')::date
      from a join b using (id)
     where not ((a.x ->> 'fijo')::boolean is distinct from (b.x ->> 'fijo')::boolean
        or ((b.x ->> 'fijo')::boolean and (a.x ->> 'n') is distinct from (b.x ->> 'n')))
       and ((a.x ->> 'n') is distinct from (b.x ->> 'n') or (a.x ->> 'fecha') is distinct from (b.x ->> 'fecha')
            or (a.x ? 'ns' and b.x ? 'ns' and (a.x -> 'ns') is distinct from (b.x -> 'ns')))
    union all
    select 'pedido_por', b.id, b.x ->> 'nombre', a.x -> 'pedido_por', b.x -> 'pedido_por',
           (a.x ->> 'n')::int, (b.x ->> 'n')::int, (a.x ->> 'fecha')::date, (b.x ->> 'fecha')::date
      from a join b using (id)
     where a.x ? 'pedido_por' and b.x ? 'pedido_por'
       and (a.x ->> 'fijo')::boolean and (b.x ->> 'fijo')::boolean
       and (a.x ->> 'pedido_por') is distinct from (b.x ->> 'pedido_por')
  )
  select coalesce(jsonb_agg(jsonb_build_object('tipo', d.tipo, 'miembro', d.id, 'nombre', d.nombre, 'de', d.de, 'a', d.a,
           'de_n', d.de_n, 'a_n', d.a_n, 'de_fecha', d.de_fecha, 'a_fecha', d.a_fecha) order by d.nombre, d.tipo), '[]'::jsonb)
    from d;
$f$;
drop function public.ver_invitacion(text);
CREATE OR REPLACE FUNCTION public.ver_invitacion(p_clave text)
 RETURNS TABLE(nombre text, modalidad modalidad_san, frecuencia frecuencia_san, cuota integer, cupo integer, organizadora text, lugares_libres numeric, medios boolean, ganancia_pct smallint, ganancia_por_numero integer, orden orden_san, dias smallint[], primera_fecha date, numeros_por_fecha integer, tope_por_persona numeric, entran_solos boolean, para_nombre text, numeros numeric, personal boolean, por_salida boolean, sale_nombre text, estado estado_san, personas integer, tope_personas integer, mi_fecha date, mis_fechas date[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select s.nombre,
         case when dato then s.modalidad end,
         case when dato then s.frecuencia end,
         case when dato then s.cuota end,
         case when dato then s.cupo end,
         coalesce(pe.nombre || coalesce(' ' || left(nullif(trim(pe.apellido), ''), 1) || '.', ''), 'Cuenta borrada'),
         case when dato then greatest(s.cupo - public.numeros_ocupados(s.id), 0) end,
         case when dato then s.medios end,
         case when dato then s.ganancia_pct end,
         case when dato then floor((s.cupo::numeric * s.cuota / s.numeros_por_fecha) * s.ganancia_pct / 100)::integer end,
         case when dato then s.orden end,
         case when dato then s.dias end,
         case when dato then coalesce((select min(f.fecha) from public.fechas f where f.san_id = s.id), s.primer_pago) end,
         case when dato then s.numeros_por_fecha end,
         case when dato then s.tope_por_persona end,
         case when dato then s.entran_solos end,
         per.nombre, per.numeros, per.nombre is not null,
         coalesce(per.sale_nombre is not null, false), per.sale_nombre,
         s.estado,
         case when dato then public.personas_ocupadas(s.id) end,
         case when dato then s.tope_personas end,
         per.mi_fecha,
         per.mis_fechas
  from public.sanes s
  left join public.personas pe on pe.id = s.organizadora_id
  left join lateral (
    select m.nombre, m.numeros, (select ms.nombre from public.salidas x join public.miembros ms on ms.id = x.miembro_id
                                  where x.toma_miembro_id = m.id and x.estado = 'esperando_persona' limit 1) as sale_nombre,
           (select min(f.fecha) from public.cobros co join public.fechas f on f.id = co.fecha_id where co.miembro_id = m.id) as mi_fecha,
           (select array_agg(f.fecha order by f.fecha) from public.cobros co join public.fechas f on f.id = co.fecha_id where co.miembro_id = m.id) as mis_fechas
      from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id
     where c.codigo = trim(coalesce(p_clave, '')) and m.san_id = s.id
       and ((m.estado = 'invitado' and s.estado = 'formando') or m.sin_app
            or public.salida_que_espera(m.id) is not null)
  ) per on true
  cross join lateral (select (s.estado = 'formando' or per.nombre is not null) as dato) d
  -- un san que ya empezó (o terminó) con su clave: solo se dice que existe, quién organiza y en qué estado está
  where s.clave = upper(trim(coalesce(p_clave, ''))) or per.nombre is not null;
$function$;

revoke all on function public.ver_invitacion(text) from public;
grant execute on function public.ver_invitacion(text) to anon, authenticated;
