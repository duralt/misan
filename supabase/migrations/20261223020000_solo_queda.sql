-- «Solo queda 1 número» también al invitar, al agregar un enlace, al asignar números y al entrar con la clave
-- (antes decía «Solo quedan 1 números»), y «Ya no quedan números» cuando no queda ninguno. Solo cambia ese mensaje.
-- Cada función es copia exacta de su definición vigente. `create or replace` conserva dueño y permisos: no se repiten.

-- «Ya no quedan números», «Solo queda ½ número», «Solo queda 1 número», «Solo quedan 3 números»
create or replace function public.solo_quedan(p_libres numeric) returns text language sql immutable set search_path = '' as $$
  select case when p_libres <= 0 then 'Ya no quedan números'
              when p_libres = 0.5 then 'Solo queda ½ número'
              when p_libres = 1 then 'Solo queda 1 número'
              else format('Solo quedan %s números', public.num_txt(p_libres)) end;
$$;

-- invitar: copiada de 20261210190000_rechazo_libera_cobros.sql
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
    raise exception '%', public.solo_quedan(s.cupo - public.numeros_ocupados(p_san));
  end if;
  perform public.usar_tope('personas');
  if coalesce(p_sin_app, false) then
    return public.agregar_sin_app(p_san, p_nombre, v_tel, p_numeros);
  end if;
  v_persona := public.persona_por_telefono(v_tel);
  if v_persona = auth.uid() then raise exception 'Ese número es el tuyo'; end if;
  -- quien dijo «No voy» se puede volver a invitar: el rastro anterior se cambia por la invitación nueva
  if v_persona is not null then
    delete from public.cobros where miembro_id in (select m.id from public.miembros m where m.san_id = p_san and m.persona_id = v_persona and m.estado = 'rechazo');
    delete from public.miembros m where m.san_id = p_san and m.persona_id = v_persona and m.estado = 'rechazo';
  end if;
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

-- agregar_enlace: copiada de 20261210170000_varias_fechas.sql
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
    raise exception '%', public.solo_quedan(s.cupo - public.numeros_ocupados(p_san));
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

-- asignar_numeros: copiada de 20261210170000_varias_fechas.sql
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
    raise exception '%', public.solo_quedan(s.cupo - v_otros);
  end if;
  update public.miembros set numeros = p_numeros where id = p_miembro;
end;
$function$;

-- unirse_con_clave: copiada de 20261222010000_san_por_numeros.sql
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
    if v_m.estado = 'activo' then return v_m.id; end if;  -- ya estás: no es error
    if v_m.estado in ('rechazo', 'salio') then perform public.revisar_tope_personas(s.id); end if;
    if v_m.estado in ('rechazo', 'salio')
       and v_m.numeros > s.cupo - public.numeros_ocupados(s.id) then
      raise exception '%', public.solo_quedan(s.cupo - public.numeros_ocupados(s.id));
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
    raise exception '%', public.solo_quedan(s.cupo - public.numeros_ocupados(s.id));
  end if;
  if not public.cabe_en_san(s.id, p_numeros) then
    raise exception 'Con % el san ya no cuadra. Elige otra cantidad.', public.num_txt(p_numeros);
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
