-- MiSan · celulares de cualquier país (E.164), `por` a null y quién fijó cada turno.

-- =====================================================================
-- Teléfonos: «+» y solo dígitos, con el código del país
-- =====================================================================
create or replace function public.normalizar_telefono(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare s text; d text;
begin
  if p is null then return null; end if;
  s := btrim(p);
  if s = '' or s !~ '^[+0-9 ()./-]+$' then return null; end if;
  d := regexp_replace(s, '[^0-9]', '', 'g');
  if left(s, 1) = '+' then
    -- ya trae el código del país
    null;
  elsif left(d, 2) = '00' then
    d := substr(d, 3);
  elsif length(d) = 10 and d ~ '^(809|829|849)' then
    d := '1' || d;                                   -- compatibilidad: República Dominicana
  elsif length(d) = 11 and d ~ '^1[2-9][0-9]{2}[2-9][0-9]{6}$' then
    null;                                            -- compatibilidad: Norteamérica con el 1
  else
    return null;                                     -- ambiguo: no se adivina el país
  end if;
  if d !~ '^[1-9][0-9]{7,14}$' then return null; end if;
  return '+' || d;
end;
$$;

-- Lo que guarda Supabase en auth.users.phone: dígitos con el código del país, sin «+».
create function public.normalizar_telefono_cuenta(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare s text;
begin
  if p is null then return null; end if;
  s := btrim(p);
  if s ~ '^(809|829|849)[0-9]{7}$' then return public.normalizar_telefono(s); end if;
  if s ~ '^[1-9][0-9]{7,14}$' then return '+' || s; end if;
  return public.normalizar_telefono(s);
end;
$$;

-- Para lo que escribe una persona: o es un número entendible o se dice qué falta.
create function public.telefono_o_error(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare v text := public.normalizar_telefono(p);
begin
  if v is null then raise exception 'Ese número necesita el código del país.'; end if;
  return v;
end;
$$;

-- Código del país (largo según el plan de numeración mundial) y dos últimos dígitos.
create function public.enmascarar_telefono(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare d text; v_cc integer;
begin
  if p is null or p !~ '^\+[1-9][0-9]{7,14}$' then return null; end if;
  d := substr(p, 2);
  v_cc := case
    when d ~ '^[17]' then 1
    when d ~ '^(20|27|3[0-46]|39|4[0-19]|5[1-8]|6[0-6]|8[1246]|9[0-58])' then 2
    else 3 end;
  return '+' || left(d, v_cc) || repeat('•', greatest(length(d) - v_cc - 2, 0)) || right(d, 2);
end;
$$;

-- Lo que ya hay guardado: se convierte con las reglas de compatibilidad; si algo no se puede, se avisa.
do $$
declare v_msg text := ''; v_n integer; t text;
begin
  foreach t in array array['personas_privado', 'miembros_contacto', 'divisiones', 'plantilla_miembros'] loop
    execute format('update public.%I set telefono = public.normalizar_telefono(telefono)
                     where telefono is not null and telefono !~ %L and public.normalizar_telefono(telefono) is not null', t, '^\+[1-9][0-9]{7,14}$');
    execute format('select count(*) from public.%I where telefono is not null and telefono !~ %L', t, '^\+[1-9][0-9]{7,14}$') into v_n;
    if v_n > 0 then v_msg := v_msg || format(' %s: %s fila(s).', t, v_n); end if;
  end loop;
  if v_msg <> '' then
    raise exception 'Hay teléfonos guardados que no se pueden pasar a formato internacional:%', v_msg;
  end if;
end;
$$;
alter table public.personas_privado add constraint personas_privado_telefono_e164 check (telefono is null or telefono ~ '^\+[1-9][0-9]{7,14}$');
alter table public.miembros_contacto add constraint miembros_contacto_telefono_e164 check (telefono is null or telefono ~ '^\+[1-9][0-9]{7,14}$');
alter table public.divisiones add constraint divisiones_telefono_e164 check (telefono is null or telefono ~ '^\+[1-9][0-9]{7,14}$');
alter table public.plantilla_miembros add constraint plantilla_miembros_telefono_e164 check (telefono is null or telefono ~ '^\+[1-9][0-9]{7,14}$');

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

create or replace function public.poner_telefono(p_miembro uuid, p_telefono text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  m public.miembros;
  s public.sanes;
  v_tel text := public.normalizar_telefono(p_telefono);
  v_persona uuid;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found then raise exception 'Ese miembro no existe'; end if;
  select * into s from public.sanes where id = m.san_id;
  if not public.es_organizadora(s.id) then
    raise exception 'Solo quien organiza cambia teléfonos';
  end if;
  if v_tel is null then raise exception 'Ese número necesita el código del país.'; end if;
  if exists (
    select 1 from public.miembros_contacto c join public.miembros o on o.id = c.miembro_id
    where o.san_id = s.id and o.id <> m.id and c.telefono = v_tel and o.estado in ('invitado', 'activo')
  ) then
    raise exception 'Ese teléfono ya está en este san';
  end if;
  insert into public.miembros_contacto (miembro_id, telefono) values (m.id, v_tel)
  on conflict (miembro_id) do update set telefono = excluded.telefono;
  if m.persona_id is null then
    v_persona := public.persona_por_telefono(v_tel);
    if v_persona is not null and v_persona <> auth.uid()
       and not exists (select 1 from public.miembros o where o.san_id = s.id and o.persona_id = v_persona) then
      update public.miembros set persona_id = v_persona where id = m.id;
      if m.estado = 'invitado' then
        perform public.aviso(v_persona, 'invitacion',
          format('Te invitaron a %s', s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
      end if;
    end if;
  end if;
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

create or replace function public.telefono_confirmado()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_tel text := public.normalizar_telefono_cuenta(new.phone);
begin
  if new.phone is distinct from old.phone then
    update public.personas_privado set telefono = v_tel, telefono_validado_en = null
     where persona_id = new.id;
    -- solo vuelve con una confirmación nueva de ESE número
    if not (new.phone_confirmed_at is not null and new.phone_confirmed_at is distinct from old.phone_confirmed_at) then
      return new;
    end if;
  end if;
  if new.phone_confirmed_at is not null and v_tel is not null
     and exists (select 1 from public.personas where id = new.id) then
    perform public.fijar_telefono_validado(new.id, v_tel);
  end if;
  return new;
end;
$function$;

create or replace function public.nueva_persona()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_tel text;
begin
  v_tel := public.normalizar_telefono_cuenta(new.phone);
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
    where pe.encontrable and pp.telefono_validado_en is not null and pp.telefono = any (array(select public.normalizar_telefono(x) from unnest(p_telefonos) x));
end;
$function$;


-- =====================================================================
-- Dos cabos: `por` a null y quién fijó cada turno
-- =====================================================================
alter table public.movimientos_sorteo add column por_nombre text;

create or replace function public.movimiento_inmutable() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    -- lo único que se permite: que miembro_id o por pasen a null (se borró a esa persona); el nombre queda en la fila
    if (new.miembro_id is not distinct from old.miembro_id or new.miembro_id is null)
       and (new.por is not distinct from old.por or new.por is null)
       and (to_jsonb(new) - 'miembro_id' - 'por') = (to_jsonb(old) - 'miembro_id' - 'por') then
      return new;
    end if;
    raise exception 'Un movimiento anotado no se puede cambiar';
  end if;
  if exists (select 1 from public.sanes s where s.id = old.san_id) then
    raise exception 'Un movimiento anotado no se puede borrar';
  end if;
  return old;
end;
$$;
create or replace function public.anotar_cambios(p_san uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  v_ahora jsonb;
  v_dif jsonb;
begin
  if coalesce(current_setting('misan.sin_anotar', true), '') = 'on' then return; end if;
  select * into s from public.sanes where id = p_san for update;
  if not found or s.foto_anotada is null or s.estado not in ('formando', 'activo') then return; end if;
  v_ahora := public.foto_lista(p_san);
  v_dif := public.diff_fotos(s.foto_anotada, v_ahora);
  if jsonb_array_length(v_dif) = 0 then return; end if;
  insert into public.movimientos_sorteo (san_id, miembro_id, tipo, nombre, de_n, a_n, de_fecha, a_fecha, detalle, por, por_nombre)
  select p_san, case when exists (select 1 from public.miembros m where m.id = (x ->> 'miembro')::uuid) then (x ->> 'miembro')::uuid end,
         case when x ->> 'tipo' in ('fecha', 'turno_fijo') and nullif(current_setting('misan.tipo_mov', true), '') is not null then current_setting('misan.tipo_mov', true) else x ->> 'tipo' end, x ->> 'nombre', (x ->> 'de_n')::smallint, (x ->> 'a_n')::smallint,
         (x ->> 'de_fecha')::date, (x ->> 'a_fecha')::date,
         jsonb_build_object('miembro', x ->> 'miembro', 'de', x -> 'de', 'a', x -> 'a'), auth.uid(),
         (select coalesce((select mm.nombre from public.miembros mm where mm.san_id = p_san and mm.persona_id = auth.uid() limit 1),
                          (select trim(pe.nombre || ' ' || pe.apellido) from public.personas pe where pe.id = auth.uid())))
    from jsonb_array_elements(v_dif) x;
  update public.sanes set foto_anotada = v_ahora where id = p_san;
end;
$function$;

create or replace function public.repetir_sorteo(p_san uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  o public.sorteos;
  v_r jsonb;
  v_reproduce boolean;
  v_ahora jsonb;
  v_dif jsonb;
  v_lista jsonb;
  v_estado text;
begin
  perform public.quien();
  if not public.es_miembro(p_san) then raise exception 'No eres miembro de este san'; end if;
  select * into o from public.sorteos x where x.san_id = p_san and x.fecha_id is null order by x.hecho desc limit 1;
  if not found then raise exception 'Este san no se sorteó'; end if;
  v_r := public.repartir(o.semilla, o.entrada -> 'entran', o.entrada -> 'fechas');
  v_reproduce := (v_r ->> 'ok')::boolean and not exists (
    select 1 from jsonb_array_elements(v_r -> 'asignacion') a
     where not exists (select 1 from jsonb_array_elements(o.resultado) g
                        where g ->> 'miembro' = a ->> 'miembro' and (g ->> 'n')::int = (a ->> 'n')::int));
  v_ahora := public.foto_lista(p_san);
  v_dif := case when o.foto is null then '[]'::jsonb else public.diff_fotos(o.foto, v_ahora) end;
  v_lista := (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(v_dif) x where x ->> 'tipo' <> 'fecha');
  v_estado := case when o.foto is null then 'sin_datos' when jsonb_array_length(v_lista) > 0 then 'lista_cambiada'
                   when jsonb_array_length(v_dif) > 0 then 'movido' else 'igual' end;
  return jsonb_build_object(
    'estado', v_estado,
    'igual', v_estado = 'igual',
    'reproduce', v_reproduce,
    'diferencias', case when v_estado = 'lista_cambiada' then v_lista else v_dif end,
    'movimientos', coalesce((
      select jsonb_agg(jsonb_build_object('tipo', mv.tipo, 'nombre', coalesce(m.nombre, mv.nombre),
               'de_n', mv.de_n, 'a_n', mv.a_n, 'de_fecha', mv.de_fecha, 'a_fecha', mv.a_fecha,
               'por', mv.por, 'por_nombre', coalesce((select mm.nombre from public.miembros mm where mm.san_id = p_san and mm.persona_id = mv.por limit 1), mv.por_nombre),
               'cuando', mv.cuando) order by mv.cuando)
        from public.movimientos_sorteo mv left join public.miembros m on m.id = mv.miembro_id
       where mv.san_id = p_san), '[]'::jsonb));
end;
$function$;

create or replace function public.ver_sorteo(p_san uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  o public.sorteos;
  v_rifas jsonb;
begin
  perform public.quien();
  if not public.es_miembro(p_san) then raise exception 'No eres miembro de este san'; end if;
  select * into o from public.sorteos x where x.san_id = p_san and x.fecha_id is null order by x.hecho desc limit 1;
  select coalesce(jsonb_agg(jsonb_build_object('n', f.n, 'fecha', f.fecha, 'clave', r.semilla,
           'hecho', r.hecho, 'resultado', r.resultado) order by f.n), '[]'::jsonb)
    into v_rifas
    from public.sorteos r join public.fechas f on f.id = r.fecha_id where r.san_id = p_san;
  if o.id is null and v_rifas = '[]'::jsonb then raise exception 'Este san no se sorteó'; end if;
  return jsonb_build_object(
    'clave', o.semilla, 'hecho', o.hecho,
    'entrada', coalesce(o.entrada, '{}'::jsonb), 'fuera', coalesce(o.fuera, '[]'::jsonb),
    'resultado', o.resultado,
    'total', (select count(*) from public.sorteos z where z.san_id = p_san and z.fecha_id is null),
    'veces', (select count(*) from public.sorteos z where z.san_id = p_san and z.fecha_id is null),
    'sorteos', coalesce((
      select jsonb_agg(jsonb_build_object('hecho', z.hecho, 'clave', z.semilla,
               'por', (select mm.nombre from public.miembros mm where mm.san_id = p_san and mm.persona_id = z.hecho_por limit 1),
               'resultado', z.resultado, 'entrada', coalesce(z.entrada, '{}'::jsonb), 'fuera', coalesce(z.fuera, '[]'::jsonb),
               'cambios', coalesce(z.cambios, '[]'::jsonb)) order by z.hecho desc)
        from public.sorteos z where z.san_id = p_san and z.fecha_id is null), '[]'::jsonb),
    'rifas', v_rifas,
    'movimientos', coalesce((
      select jsonb_agg(jsonb_build_object('miembro', mv.miembro_id, 'tipo', mv.tipo, 'nombre', coalesce(m.nombre, mv.nombre),
               'de_n', mv.de_n, 'a_n', mv.a_n, 'de_fecha', mv.de_fecha, 'a_fecha', mv.a_fecha, 'detalle', mv.detalle,
               'por', mv.por, 'por_nombre', coalesce((select mm.nombre from public.miembros mm where mm.san_id = p_san and mm.persona_id = mv.por limit 1), mv.por_nombre), 'cuando', mv.cuando) order by mv.cuando)
        from public.movimientos_sorteo mv left join public.miembros m on m.id = mv.miembro_id
       where mv.san_id = p_san), '[]'::jsonb));
end;
$function$;


alter table public.cobros add column pedido_por text check (pedido_por in ('persona', 'organiza'));
update public.cobros set pedido_por = 'organiza' where pedido;
alter table public.cobros add constraint cobros_pedido_por_coherente check ((pedido and pedido_por is not null) or (not pedido and pedido_por is null));

-- Un turno fijo sin dueño de la elección lo puso quien organiza; uno que no es fijo no lleva «pedido_por».
create function public.cobro_pedido_por() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.pedido then new.pedido_por := coalesce(new.pedido_por, 'organiza'); else new.pedido_por := null; end if;
  return new;
end;
$$;
create trigger cobro_pedido_por before insert or update on public.cobros
  for each row execute function public.cobro_pedido_por();

create or replace function public.entrada_sorteo(p_san uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes;
begin
  select * into s from public.sanes where id = p_san;
  return jsonb_build_object(
    'entran', coalesce((
      select jsonb_agg(jsonb_build_object('miembro', m.id, 'nombre', m.nombre, 'numeros', m.numeros) order by m.id)
        from public.miembros m
       where m.san_id = p_san and m.estado = 'activo'
         and not exists (select 1 from public.cobros c where c.miembro_id = m.id and c.pedido)), '[]'::jsonb),
    'fijos', coalesce((
      select jsonb_agg(jsonb_build_object('miembro', m.id, 'nombre', m.nombre, 'numeros', c.numeros, 'n', f.n, 'pedido_por', c.pedido_por) order by m.id)
        from public.miembros m join public.cobros c on c.miembro_id = m.id and c.pedido
        join public.fechas f on f.id = c.fecha_id
       where m.san_id = p_san and m.estado in ('invitado', 'activo')), '[]'::jsonb),
    'fechas', coalesce((
      select jsonb_agg(jsonb_build_object('n', f.n, 'fecha', f.fecha,
               'cap', s.numeros_por_fecha - coalesce((select sum(c.numeros) from public.cobros c
                         join public.miembros m on m.id = c.miembro_id
                        where c.fecha_id = f.id and c.pedido and m.estado in ('invitado', 'activo')), 0)) order by f.n)
        from public.fechas f where f.san_id = p_san), '[]'::jsonb));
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
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza guarda el reparto';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se cambia el reparto'; end if;
  perform public.validar_reparto(p_san, p_fechas);
  if s.orden = 'sorteo_app' and exists (
    select 1 from jsonb_array_elements(p_fechas) ee, jsonb_array_elements(ee -> 'cobros') cc
     where not coalesce((cc ->> 'pedido')::boolean, false)
       and not exists (select 1 from public.cobros k join public.fechas f on f.id = k.fecha_id
                        where k.miembro_id = (cc ->> 'miembro')::uuid and not k.pedido
                          and f.san_id = p_san and f.n = (ee ->> 'n')::int)
  ) then
    raise exception 'En un san que se sortea en la app solo se colocan a mano los turnos pedidos';
  end if;
  perform set_config('misan.sin_anotar', 'on', true);
  v_antes := public.cobros_de(p_san);
  delete from public.fechas where san_id = p_san;
  for e in select * from jsonb_array_elements(p_fechas) loop
    insert into public.fechas (san_id, n, fecha)
    values (p_san, (e ->> 'n')::smallint, (e ->> 'fecha')::date)
    returning id into v_fecha;
    for c in select * from jsonb_array_elements(e -> 'cobros') loop
      insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido, pedido_por)
      values (v_fecha, (c ->> 'miembro')::uuid, (c ->> 'numeros')::numeric, (c ->> 'via')::public.via_pago,
              coalesce((c ->> 'pedido')::boolean, false), case when c ->> 'pedido_por' in ('persona', 'organiza') then c ->> 'pedido_por' end);
    end loop;
  end loop;
  perform set_config('misan.sin_anotar', '', true);
  perform public.anotar_cambios(p_san);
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
    insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido, pedido_por)
    values (k.fecha_id, v_nuevo, d.numeros, k.via, k.pedido, k.pedido_por);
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


revoke execute on function
  public.normalizar_telefono_cuenta(text), public.telefono_o_error(text), public.enmascarar_telefono(text),
  public.cobro_pedido_por(), public.movimiento_inmutable(), public.anotar_cambios(uuid), public.entrada_sorteo(uuid),
  public.aplicar_division(uuid)
  from public, anon, authenticated;
revoke execute on function public.normalizar_telefono(text), public.repetir_sorteo(uuid), public.ver_sorteo(uuid),
  public.guardar_reparto(uuid, jsonb), public.invitar(uuid, text, text, numeric), public.pedir_division(uuid, text, text, numeric),
  public.poner_telefono(uuid, text), public.armar_san(uuid, jsonb, jsonb), public.buscar_por_telefono(text[])
  from public, anon;
grant execute on function public.repetir_sorteo(uuid), public.ver_sorteo(uuid),
  public.guardar_reparto(uuid, jsonb), public.invitar(uuid, text, text, numeric), public.pedir_division(uuid, text, text, numeric),
  public.poner_telefono(uuid, text), public.armar_san(uuid, jsonb, jsonb), public.buscar_por_telefono(text[])
  to authenticated;
