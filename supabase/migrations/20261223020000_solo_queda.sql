-- Mensajes con cantidades: el singular cuando es uno solo (o medio). Solo cambian los textos.
-- 1) «Solo queda 1 número» también al invitar, al agregar un enlace, al asignar números y al entrar con la clave
--    (antes decía «Solo quedan 1 números»), y «Ya no quedan números» cuando no queda ninguno.
-- 2) «Sobra 1 número…», «… lleva 1 número…» y «… suma 1 número…» al armar el san y al guardar el reparto.
-- Cada función es copia exacta de su definición vigente. `create or replace` conserva dueño y permisos: no se repiten.

-- «Ya no quedan números», «Solo queda ½ número», «Solo queda 1 número», «Solo quedan 3 números»
create or replace function public.solo_quedan(p_libres numeric) returns text language sql immutable set search_path = '' as $$
  select case when p_libres <= 0 then 'Ya no quedan números'
              when p_libres = 0.5 then 'Solo queda ½ número'
              when p_libres = 1 then 'Solo queda 1 número'
              else format('Solo quedan %s números', public.num_txt(p_libres)) end;
$$;

-- «½ número», «1 número», «0 números», «3 números»
create function public.n_numeros(p numeric) returns text language sql immutable set search_path = '' as $$
  select case when p = 0.5 then '½ número'
              when p = 1 then '1 número'
              else format('%s números', public.num_txt(p)) end;
$$;
revoke all on function public.n_numeros(numeric) from public, anon, authenticated;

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

-- armar_san: copiada de 20261218060000_migrar_san.sql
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
  v_env jsonb;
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
    if s.frecuencia = 'a_medida' then raise exception 'Con % números y % por fecha hacen falta % fechas.', s.cupo, s.numeros_por_fecha, v_n; end if;
    raise exception 'El san necesita % fechas y vienen %', v_n, jsonb_array_length(p_fechas);
  end if;
  if exists (select 1 from jsonb_array_elements(p_fechas) x where (x ->> 'n') is null or (x ->> 'fecha') is null) then
    raise exception 'Falta el número o la fecha de una de las entregas';
  end if;
  if s.frecuencia = 'a_medida' then
    if jsonb_array_length(p_fechas) <> v_n then
      raise exception 'Con % números y % por fecha hacen falta % fechas.', s.cupo, s.numeros_por_fecha, v_n;
    end if;
    -- DB48: la primera fecha puede haber pasado mientras la gente aceptaba: «Listo» sigue valiendo si quien organiza la mantiene
    -- 0.40.0: en un san por migrar (ya empezó fuera de la app) las fechas pasadas valen
    if s.migracion is distinct from 'pendiente'
       and (select (x ->> 'fecha')::date from jsonb_array_elements(p_fechas) x order by (x ->> 'n')::int limit 1) < public.hoy_rd()
       and (select (x ->> 'fecha')::date from jsonb_array_elements(p_fechas) x order by (x ->> 'n')::int limit 1)
           is distinct from (select f.fecha from public.fechas f where f.san_id = p_san order by f.n limit 1) then
      raise exception 'La primera fecha ya pasó.';
    end if;
    if exists (
      select 1 from (
        select (x ->> 'fecha')::date as f, lag((x ->> 'fecha')::date) over (order by (x ->> 'n')::int) as antes
          from jsonb_array_elements(p_fechas) x
      ) y where y.antes is not null and y.f <= y.antes
    ) then
      raise exception 'Las fechas tienen que ir en orden y sin repetirse.';
    end if;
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
      raise exception '% lleva % pero sus cobros suman %', v_nombre, public.n_numeros(v_numeros),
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
    raise exception '% %: el cupo es %', case when v_total - s.cupo in (0.5, 1) then 'Sobra' else 'Sobran' end, public.n_numeros(v_total - s.cupo), s.cupo;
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
  select coalesce(jsonb_object_agg(c.codigo, c.enviada_en) filter (where c.enviada_en is not null), '{}'::jsonb) into v_env
    from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id
   where m.san_id = p_san and m.rol = 'miembro' and m.estado <> 'activo' and not m.sin_app;
  select coalesce(jsonb_agg(jsonb_build_object('miembro', k.miembro_id, 'fecha', f.fecha, 'numeros', k.numeros)), '[]'::jsonb)
    into v_prev
    from public.cobros k join public.fechas f on f.id = k.fecha_id
   where f.san_id = p_san and k.pedido and k.pedido_por = 'persona';
  delete from public.fechas where san_id = p_san;
  if s.frecuencia = 'a_medida' then
    update public.sanes set primer_pago = (select min((x ->> 'fecha')::date) from jsonb_array_elements(p_fechas) x) where id = p_san;
  end if;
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
          update public.miembros_invitacion set codigo = v_cod, enviada_en = (v_env ->> v_cod)::timestamptz where miembro_id = v_m;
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

-- validar_reparto: copiada de 20261210170000_varias_fechas.sql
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
      raise exception 'La fecha % suma % y tiene que sumar %', r.n, public.n_numeros(r.suma), s.numeros_por_fecha;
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
      raise exception '% lleva % en el reparto y tiene %', r.nombre, public.n_numeros(r.total), public.num_txt(r.numeros);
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
