-- MiSan · el servidor hace el sorteo entero. Quita las semillas que mandaba la app (DB5), deja
-- `sorteos` de solo añadir, suelta la validación del teléfono al cambiarlo y cierra las rifas con números exactos.

-- =====================================================================
-- Lo que sobra de DB5
-- =====================================================================
drop function public.pedir_semilla(uuid, jsonb);
drop function public.comprobar_semilla(uuid, text, jsonb);
drop function public.huella_lista(jsonb);
drop table public.semillas_sorteo;
drop function public.semilla_inmutable();
drop function public.sortear(uuid);
drop function public.armar_san(uuid, jsonb, jsonb, text);

-- `sorteos` es de solo añadir: no se cambia ni se borra una fila (solo se va si se borra el san entero).
create or replace function public.sorteo_inmutable() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    raise exception 'Un sorteo guardado no se puede cambiar';
  end if;
  if exists (select 1 from public.sanes s where s.id = old.san_id) then
    raise exception 'Un sorteo guardado no se puede borrar';
  end if;
  return old;
end;
$$;

-- La hora de cada sorteo es la del reloj (no la de la transacción): dos sorteos seguidos se distinguen.
alter table public.sorteos alter column hecho set default clock_timestamp();
alter table public.movimientos_sorteo alter column cuando set default clock_timestamp();

-- =====================================================================
-- El reparto: algoritmo determinista con vuelta atrás acotada
-- =====================================================================
-- p_gente: [{miembro, nombre, numeros}]; p_caps: [{n, cap}] (lo que cabe en cada fecha).
-- Devuelve {ok, asignacion:[{miembro, n}]} o {ok:false, no_cabe, libres:[{n, libre}]}.
create function public.repartir(p_semilla text, p_gente jsonb, p_caps jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare
  c_tope constant integer := 200000;
  v_np integer;
  v_nf integer;
  v_ids uuid[];
  v_nom text[];
  v_num numeric[];
  v_fn integer[];
  v_cap numeric[];
  v_cand integer[] := '{}';
  v_ptr integer[];
  v_place integer[];
  i integer;
  k integer;
  d integer;
  v_steps integer := 0;
  v_max integer := 1;
  v_found boolean;
  v_asig jsonb := '[]'::jsonb;
  v_lib jsonb := '[]'::jsonb;
begin
  select array_agg((x ->> 'miembro')::uuid order by encode(extensions.digest(p_semilla || ':' || (x ->> 'miembro'), 'sha256'), 'hex'), (x ->> 'miembro')),
         array_agg(x ->> 'nombre' order by encode(extensions.digest(p_semilla || ':' || (x ->> 'miembro'), 'sha256'), 'hex'), (x ->> 'miembro')),
         array_agg((x ->> 'numeros')::numeric order by encode(extensions.digest(p_semilla || ':' || (x ->> 'miembro'), 'sha256'), 'hex'), (x ->> 'miembro'))
    into v_ids, v_nom, v_num
    from jsonb_array_elements(p_gente) x;
  select array_agg((x ->> 'n')::int order by (x ->> 'n')::int), array_agg((x ->> 'cap')::numeric order by (x ->> 'n')::int)
    into v_fn, v_cap
    from jsonb_array_elements(p_caps) x;
  v_np := coalesce(cardinality(v_ids), 0);
  v_nf := coalesce(cardinality(v_fn), 0);
  if v_np = 0 then return jsonb_build_object('ok', true, 'asignacion', '[]'::jsonb); end if;
  -- fechas candidatas de cada persona, en orden por sha256(semilla || id || fecha)
  for i in 1 .. v_np loop
    v_cand := v_cand || (
      select array_agg(g order by encode(extensions.digest(p_semilla || ':' || v_ids[i]::text || ':' || v_fn[g]::text, 'sha256'), 'hex'), g)
        from generate_series(1, v_nf) g);
  end loop;
  v_ptr := array_fill(0, array[v_np]);
  v_place := array_fill(0, array[v_np]);
  i := 1;
  while i >= 1 and i <= v_np loop
    v_steps := v_steps + 1;
    exit when v_steps > c_tope;
    if i > v_max then v_max := i; end if;
    if v_place[i] <> 0 then
      v_cap[v_place[i]] := v_cap[v_place[i]] + v_num[i];
      v_place[i] := 0;
    end if;
    v_found := false;
    while v_ptr[i] < v_nf loop
      v_ptr[i] := v_ptr[i] + 1;
      d := v_cand[(i - 1) * v_nf + v_ptr[i]];
      if v_cap[d] >= v_num[i] then
        v_cap[d] := v_cap[d] - v_num[i];
        v_place[i] := d;
        v_found := true;
        exit;
      end if;
    end loop;
    if v_found then
      i := i + 1;
    else
      v_ptr[i] := 0;
      i := i - 1;
    end if;
  end loop;
  if i = v_np + 1 then
    for k in 1 .. v_np loop
      v_asig := v_asig || jsonb_build_object('miembro', v_ids[k], 'n', v_fn[v_place[k]]);
    end loop;
    return jsonb_build_object('ok', true, 'asignacion', v_asig);
  end if;
  -- sin reparto: quién no cabe y los puestos libres por fecha (sin repartir a nadie)
  select coalesce(jsonb_agg(jsonb_build_object('n', (x ->> 'n')::int, 'libre', (x ->> 'cap')::numeric)
                            order by (x ->> 'n')::int), '[]'::jsonb) into v_lib
    from jsonb_array_elements(p_caps) x;
  return jsonb_build_object('ok', false, 'no_cabe', v_nom[v_max], 'miembro', v_ids[v_max], 'libres', v_lib,
                            'tope_de_pasos', v_steps > c_tope);
end;
$$;

-- Los cobros fijos (turnos pedidos) y los miembros que entran al sorteo, leídos de las tablas.
create function public.entrada_sorteo(p_san uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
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
      select jsonb_agg(jsonb_build_object('miembro', m.id, 'nombre', m.nombre, 'numeros', c.numeros, 'n', f.n) order by m.id)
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
$$;

create function public.sortear_reparto(p_san uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_fechas date[];
  v_ent jsonb;
  v_sem text;
  v_r jsonb;
  v_res jsonb;
  v_veces integer;
  a jsonb;
  v_f uuid;
  v_tot numeric;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede sortear';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede sortear'; end if;
  if s.orden <> 'sorteo_app' then raise exception 'Este san no se sortea en la app'; end if;
  perform 1 from public.miembros m where m.san_id = p_san for update;
  if not exists (select 1 from public.fechas f where f.san_id = p_san) then
    v_fechas := public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias, s.cupo / s.numeros_por_fecha);
    insert into public.fechas (san_id, n, fecha)
    select p_san, t.i::smallint, t.d from unnest(v_fechas) with ordinality as t(d, i);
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
  v_ent := public.entrada_sorteo(p_san);
  if jsonb_array_length(v_ent -> 'entran') = 0 then raise exception 'No hay a quién sortear'; end if;
  v_sem := encode(extensions.gen_random_bytes(16), 'hex');
  v_r := public.repartir(v_sem, v_ent -> 'entran', v_ent -> 'fechas');
  if not (v_r ->> 'ok')::boolean then
    return jsonb_build_object('ok', false,
      'mensaje', format('A %s no le caben sus números juntos.', v_r ->> 'no_cabe'),
      'no_cabe', v_r ->> 'no_cabe', 'libres', v_r -> 'libres', 'tope_de_pasos', v_r -> 'tope_de_pasos');
  end if;
  -- guarda: quita lo sorteado antes (lo fijo no se mueve) y pone el reparto nuevo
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
  insert into public.sorteos (san_id, clave, semilla, hecho_por, resultado, entrada, fuera)
  values (p_san, s.clave, v_sem, auth.uid(), v_res, v_ent, v_ent -> 'fijos');
  select count(*) into v_veces from public.sorteos o where o.san_id = p_san and o.fecha_id is null;
  return jsonb_build_object('ok', true, 'clave', v_sem, 'veces', v_veces, 'resultado', v_res);
end;
$$;

create function public.repetir_sorteo(p_san uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  o public.sorteos;
  v_r jsonb;
  v_dif jsonb;
  v_reproduce boolean;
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
  -- lo guardado en el sorteo (sorteado y fijo) contra los cobros de ahora
  select coalesce(jsonb_agg(jsonb_build_object('miembro', q.miembro, 'nombre', q.nombre,
           'sorteo_n', q.n, 'ahora_n', q.ahora) order by q.nombre), '[]'::jsonb) into v_dif
    from (
      select g ->> 'miembro' as miembro, coalesce(m.nombre, '(ya no está)') as nombre, (g ->> 'n')::int as n,
             (select f.n from public.cobros c join public.fechas f on f.id = c.fecha_id
               where c.miembro_id = (g ->> 'miembro')::uuid limit 1) as ahora
        from (select x from jsonb_array_elements(o.resultado) x
              union all select x from jsonb_array_elements(coalesce(o.entrada -> 'fijos', '[]'::jsonb)) x) t(g)
        left join public.miembros m on m.id = (g ->> 'miembro')::uuid
    ) q where q.ahora is distinct from q.n;
  return jsonb_build_object(
    'igual', jsonb_array_length(v_dif) = 0,
    'reproduce', v_reproduce,
    'diferencias', v_dif,
    'movimientos', coalesce((
      select jsonb_agg(jsonb_build_object('nombre', m.nombre, 'de_n', mv.de_n, 'a_n', mv.a_n,
               'de_fecha', mv.de_fecha, 'a_fecha', mv.a_fecha, 'por', mv.por, 'cuando', mv.cuando) order by mv.cuando)
        from public.movimientos_sorteo mv join public.miembros m on m.id = mv.miembro_id
       where mv.san_id = p_san and mv.cuando >= o.hecho), '[]'::jsonb));
end;
$$;

create or replace function public.ver_sorteo(p_san uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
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
    'veces', (select count(*) from public.sorteos z where z.san_id = p_san and z.fecha_id is null),
    'sorteos', coalesce((select jsonb_agg(z.hecho order by z.hecho) from public.sorteos z
                          where z.san_id = p_san and z.fecha_id is null), '[]'::jsonb),
    'rifas', v_rifas,
    'movimientos', coalesce((
      select jsonb_agg(jsonb_build_object('miembro', mv.miembro_id, 'nombre', m.nombre,
               'de_n', mv.de_n, 'a_n', mv.a_n, 'de_fecha', mv.de_fecha, 'a_fecha', mv.a_fecha,
               'por', mv.por, 'cuando', mv.cuando) order by mv.cuando)
        from public.movimientos_sorteo mv join public.miembros m on m.id = mv.miembro_id
       where mv.san_id = p_san and (o.hecho is null or mv.cuando >= o.hecho)), '[]'::jsonb));
end;
$$;

create function public.armar_san(p_san uuid, p_fechas jsonb, p_gente jsonb)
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
exception
  when invalid_text_representation or invalid_datetime_format or datetime_field_overflow
       or invalid_parameter_value or numeric_value_out_of_range or null_value_not_allowed then
    raise exception 'El armado no tiene el formato correcto';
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
    if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo')
                and m.numeros <> s.numeros_por_fecha) then
      raise exception 'En un san que se rifa cada quien lleva los números de una entrega (%)', public.num_txt(s.numeros_por_fecha);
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

create or replace function public.rifar_entrega(p_fecha uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if exists (select 1 from public.miembros m where m.san_id = s.id and m.estado in ('invitado', 'activo')
              and m.numeros <> s.numeros_por_fecha) then
    raise exception 'En un san que se rifa cada quien lleva los números de una entrega (%)', public.num_txt(s.numeros_por_fecha);
  end if;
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
$function$;

-- =====================================================================
-- Teléfono: al cambiar el de la cuenta se suelta la validación
-- =====================================================================
create or replace function public.telefono_confirmado() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_tel text := public.normalizar_telefono(new.phone);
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
$$;

-- =====================================================================
-- Permisos
-- =====================================================================
revoke execute on function
  public.repartir(text, jsonb, jsonb), public.entrada_sorteo(uuid), public.sorteo_inmutable(),
  public.telefono_confirmado(), public.nueva_persona(),
  public.sortear_reparto(uuid), public.repetir_sorteo(uuid), public.ver_sorteo(uuid),
  public.armar_san(uuid, jsonb, jsonb), public.activar_san(uuid), public.rifar_entrega(uuid)
  from public, anon, authenticated;
grant execute on function
  public.sortear_reparto(uuid), public.repetir_sorteo(uuid), public.ver_sorteo(uuid),
  public.armar_san(uuid, jsonb, jsonb), public.activar_san(uuid), public.rifar_entrega(uuid)
  to authenticated;
