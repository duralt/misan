-- MiSan · armar un san: turno pedido, miembros sin teléfono, cambiar una fecha y guardar todo el armado.
-- Mismas normas de siempre: `security definer`, `set search_path = ''`, errores en español.

-- =====================================================================
-- C1 · Turno pedido
-- =====================================================================
create type public.pedido_turno as enum ('cualquiera', 'primeros', 'ultimos');

alter table public.miembros
  add column pedido public.pedido_turno not null default 'cualquiera';

-- =====================================================================
-- Ayudas internas (sin permiso para la app)
-- =====================================================================

-- La persona con cuenta que tiene ese teléfono y se deja encontrar.
create function public.persona_por_telefono(p_tel text) returns uuid
language sql stable security definer set search_path = '' as $$
  select pp.persona_id
    from public.personas_privado pp join public.personas pe on pe.id = pp.persona_id
   where p_tel is not null and pp.telefono = p_tel and pe.encontrable
   limit 1;
$$;

-- Crea un miembro invitado (con su contacto si hay teléfono y su enlace si la persona existe).
-- Las validaciones las hace quien llama.
create function public.agregar_invitado(p_san uuid, p_nombre text, p_tel text, p_numeros integer,
                                        p_pedido public.pedido_turno, p_persona uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado, pedido)
  values (p_san, p_persona, trim(p_nombre), p_numeros, 'invitado', coalesce(p_pedido, 'cualquiera'))
  returning id into v_id;
  if p_tel is not null then
    insert into public.miembros_contacto (miembro_id, telefono) values (v_id, p_tel);
  end if;
  return v_id;
end;
$$;

-- =====================================================================
-- C2 · invitar (teléfono opcional y turno pedido) y poner_telefono
-- =====================================================================
drop function public.invitar(uuid, text, text, integer);

create function public.invitar(p_san uuid, p_nombre text, p_telefono text,
                               p_numeros integer default 1,
                               p_pedido public.pedido_turno default 'cualquiera')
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
  v_persona := public.persona_por_telefono(v_tel);
  if v_persona = auth.uid() then raise exception 'Ese número es el tuyo'; end if;
  if v_persona is not null and exists (
    select 1 from public.miembros m where m.san_id = p_san and m.persona_id = v_persona
  ) then
    raise exception 'Esa persona ya está en el san';
  end if;
  v_id := public.agregar_invitado(p_san, p_nombre, v_tel, p_numeros, p_pedido, v_persona);
  if v_persona is not null then
    perform public.aviso(v_persona, 'invitacion',
      format('Te invitaron a %s', s.nombre), jsonb_build_object('san_id', p_san, 'miembro_id', v_id));
  end if;
  return v_id;
end;
$$;

create function public.poner_telefono(p_miembro uuid, p_telefono text) returns void
language plpgsql security definer set search_path = '' as $$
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
  if v_tel is null then raise exception 'Ese teléfono no es válido'; end if;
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
$$;

-- =====================================================================
-- C1 · pedir_turno
-- =====================================================================
create function public.pedir_turno(p_miembro uuid, p_pedido public.pedido_turno) returns void
language plpgsql security definer set search_path = '' as $$
declare
  m public.miembros;
  s public.sanes;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found then raise exception 'Ese miembro no existe'; end if;
  select * into s from public.sanes where id = m.san_id;
  if not public.es_organizadora(s.id) then
    raise exception 'Solo quien organiza anota los turnos pedidos';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se cambian los turnos'; end if;
  if p_pedido is null then raise exception 'Falta el turno pedido'; end if;
  update public.miembros set pedido = p_pedido where id = p_miembro;
end;
$$;

-- =====================================================================
-- C3 · cambiar_fecha
-- =====================================================================
create function public.cambiar_fecha(p_fecha uuid, p_nueva date) returns void
language plpgsql security definer set search_path = '' as $$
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
$$;

-- =====================================================================
-- C4 · armar_san: guarda fechas, gente y cobros de una vez
-- =====================================================================
create function public.armar_san(p_san uuid, p_fechas jsonb, p_gente jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_org public.miembros;
  v_n integer;
  v_orgs integer;
  v_total integer;
  v_tels text[] := '{}';
  v_sin_tel integer := 0;
  v_tel text;
  v_persona uuid;
  v_m uuid;
  v_fecha uuid;
  v_nombre text;
  v_numeros integer;
  v_pedido text;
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
    v_numeros := (e ->> 'numeros')::integer;
    v_pedido := coalesce(e ->> 'pedido', 'cualquiera');
    v_yo := coalesce((e ->> 'yo')::boolean, false);
    if v_nombre = '' then raise exception 'Falta el nombre de una persona'; end if;
    if v_numeros is null or v_numeros <= 0 then
      raise exception '% tiene que llevar más de cero números', v_nombre;
    end if;
    if s.tope_por_persona is not null and v_numeros > s.tope_por_persona then
      raise exception '% pasa el tope de % por persona', v_nombre, s.tope_por_persona;
    end if;
    if v_pedido not in ('cualquiera', 'primeros', 'ultimos') then
      raise exception 'El turno que pidió % no vale', v_nombre;
    end if;
    if jsonb_typeof(coalesce(e -> 'cobros', '[]'::jsonb)) <> 'array' then
      raise exception 'Los cobros de % no tienen el formato correcto', v_nombre;
    end if;
    if exists (
      select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
      where (k ->> 'n') is null or (k ->> 'n')::int not between 1 and v_n
         or coalesce((k ->> 'numeros')::int, 0) <= 0
    ) then
      raise exception 'Un cobro de % tiene fecha o números que no valen', v_nombre;
    end if;
    if exists (
      select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
      group by (k ->> 'n')::int having count(*) > 1
    ) then
      raise exception '% aparece dos veces en la misma fecha', v_nombre;
    end if;
    if (select coalesce(sum((k ->> 'numeros')::int), 0)
          from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k) <> v_numeros then
      raise exception '% lleva % números pero sus cobros suman %', v_nombre, v_numeros,
        (select coalesce(sum((k ->> 'numeros')::int), 0)
           from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k);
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
                              else format('Faltan %s números por repartir', s.cupo - v_total) end;
  end if;
  if v_total > s.cupo then
    raise exception 'Sobran % números: el cupo es %', v_total - s.cupo, s.cupo;
  end if;
  for r in
    select (x ->> 'n')::int as n,
           coalesce((select sum((k ->> 'numeros')::int)
                       from jsonb_array_elements(p_gente) g,
                            jsonb_array_elements(coalesce(g -> 'cobros', '[]'::jsonb)) k
                      where (k ->> 'n')::int = (x ->> 'n')::int), 0)::int as suma
    from jsonb_array_elements(p_fechas) x
    order by 1
  loop
    if r.suma <> s.numeros_por_fecha then
      raise exception 'La fecha % suma % de %', r.n, r.suma, s.numeros_por_fecha;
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
    v_numeros := (e ->> 'numeros')::integer;
    v_pedido := coalesce(e ->> 'pedido', 'cualquiera');
    if coalesce((e ->> 'yo')::boolean, false) then
      v_m := v_org.id;
      update public.miembros set numeros = v_numeros, pedido = v_pedido::public.pedido_turno where id = v_m;
    else
      v_tel := public.normalizar_telefono(nullif(trim(coalesce(e ->> 'telefono', '')), ''));
      v_m := public.agregar_invitado(p_san, e ->> 'nombre', v_tel, v_numeros,
                                     v_pedido::public.pedido_turno, public.persona_por_telefono(v_tel));
    end if;
    for c in select k from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k loop
      select f.id into v_fecha from public.fechas f where f.san_id = p_san and f.n = (c ->> 'n')::int;
      insert into public.cobros (fecha_id, miembro_id, numeros, via)
      values (v_fecha, v_m, (c ->> 'numeros')::integer, s.pago_via);
    end loop;
  end loop;
exception
  when invalid_text_representation or invalid_datetime_format or datetime_field_overflow
       or invalid_parameter_value or numeric_value_out_of_range or null_value_not_allowed then
    raise exception 'El armado no tiene el formato correcto';
end;
$$;


-- =====================================================================
-- Mensajes sin género: «quien organiza» (mismas funciones, solo cambia el texto)
-- =====================================================================
create or replace function public.asignar_numeros(p_miembro uuid, p_numeros integer) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.miembros; s public.sanes; v_otros integer;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found then raise exception 'Ese miembro no existe'; end if;
  select * into s from public.sanes where id = m.san_id;
  if not public.es_organizadora(s.id) then raise exception 'Solo quien organiza asigna números'; end if;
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

create or replace function public.guardar_reparto(p_san uuid, p_fechas jsonb) returns void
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
      insert into public.cobros (fecha_id, miembro_id, numeros, via)
      values (v_fecha, (c ->> 'miembro')::uuid, (c ->> 'numeros')::integer, (c ->> 'via')::public.via_pago);
    end loop;
  end loop;
end;
$$;

create or replace function public.sortear(p_san uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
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
  insert into public.sorteos (san_id, clave, semilla, hecho_por, resultado)
  values (p_san, s.clave, v_semilla, auth.uid(), v_res);
  return v_res;
end;
$$;

create or replace function public.rifar_entrega(p_fecha uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  f public.fechas;
  s public.sanes;
  v_gana uuid;
  v_res jsonb;
  v_id uuid;
  v_semilla text;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select * into s from public.sanes where id = f.san_id for update;
  if not public.es_organizadora(s.id) then raise exception 'Solo quien organiza puede rifar'; end if;
  if s.orden <> 'rifa_cada_entrega' then raise exception 'Este san no se rifa en cada entrega'; end if;
  if s.estado not in ('formando', 'activo') then raise exception 'El san ya terminó'; end if;
  if exists (select 1 from public.cobros c where c.fecha_id = p_fecha) then
    raise exception 'Esta entrega ya se rifó';
  end if;
  v_semilla := encode(extensions.gen_random_bytes(16), 'hex');
  select jsonb_agg(jsonb_build_object('miembro', x.id, 'hash', x.h) order by x.h),
         (array_agg(x.id order by x.h))[1]
    into v_res, v_gana
  from (
    select m.id,
           encode(extensions.digest(v_semilla || ':' || f.n::text || ':' || m.id::text, 'sha256'), 'hex') as h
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
  insert into public.sorteos (san_id, fecha_id, clave, semilla, hecho_por, resultado)
  values (s.id, p_fecha, s.clave || ':' || f.n::text, v_semilla, auth.uid(), v_res)
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.activar_san(p_san uuid) returns void
language plpgsql security definer set search_path = '' as $$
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

create or replace function public.registrar_traspaso(p_fecha uuid, p_para_miembro uuid, p_monto integer) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_san uuid;
  v_yo uuid;
  v_id uuid;
begin
  perform public.quien();
  select f.san_id into v_san from public.fechas f where f.id = p_fecha;
  if v_san is null then raise exception 'Esa fecha no existe'; end if;
  if not public.es_organizadora(v_san) then raise exception 'Solo quien organiza registra traspasos'; end if;
  if p_monto is null or p_monto <= 0 then raise exception 'El monto tiene que ser mayor que cero'; end if;
  select m.id into v_yo from public.miembros m where m.san_id = v_san and m.persona_id = auth.uid();
  if not exists (
    select 1 from public.cobros c
    where c.fecha_id = p_fecha and c.miembro_id = p_para_miembro and c.via = 'organizadora'
  ) then
    raise exception 'Esa persona no cobra por quien organiza en esa fecha';
  end if;
  if p_para_miembro = v_yo then raise exception 'No puedes pagarte tu propia cuota'; end if;
  insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
  values (p_fecha, v_yo, p_para_miembro, 'traspaso', p_monto, 'enviado')
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.resolver_cambio(p_cambio uuid, p_acepta boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  x public.cambios_turno;
begin
  perform public.quien();
  select * into x from public.cambios_turno where id = p_cambio for update;
  if not found then raise exception 'Ese cambio no existe'; end if;
  if not public.es_organizadora(x.san_id) then raise exception 'Solo quien organiza resuelve cambios'; end if;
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

create or replace function public.guardar_recordatorios(p_san uuid, p_canales public.canal[],
                                             p_opciones jsonb default '{}') returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.es_organizadora(p_san) then raise exception 'Solo quien organiza cambia los recordatorios'; end if;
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

create or replace function public.preparar_renovacion(p_san uuid, p_preguntar_el date, p_canales public.canal[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.quien();
  if not public.es_organizadora(p_san) then raise exception 'Solo quien organiza prepara el próximo san'; end if;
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

create or replace function public.pagar_a(p_fecha uuid, p_para uuid) returns uuid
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
  if p_para = v_yo then raise exception 'No puedes pagarte tu propia cuota'; end if;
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

create or replace function public.crear_san(p jsonb) returns uuid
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
$$;

-- =====================================================================
-- Permisos: solo lo que la app puede llamar
-- =====================================================================
revoke execute on function
  public.persona_por_telefono(text),
  public.agregar_invitado(uuid, text, text, integer, public.pedido_turno, uuid),
  public.invitar(uuid, text, text, integer, public.pedido_turno),
  public.poner_telefono(uuid, text),
  public.pedir_turno(uuid, public.pedido_turno),
  public.cambiar_fecha(uuid, date),
  public.armar_san(uuid, jsonb, jsonb)
  from public, anon, authenticated;
grant execute on function
  public.invitar(uuid, text, text, integer, public.pedido_turno),
  public.poner_telefono(uuid, text),
  public.pedir_turno(uuid, public.pedido_turno),
  public.cambiar_fecha(uuid, date),
  public.armar_san(uuid, jsonb, jsonb)
  to authenticated;
