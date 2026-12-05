-- MiSan · cierres de los celulares del mundo: pedido_por solo lo pone el servidor, huella sin etiquetas,
-- teléfonos más estrictos y sorteos que no bloquean borrar a una persona.

-- =====================================================================
-- pedido_por: lo que entra por guardar_reparto es siempre «organiza» (salvo conservar un «persona» idéntico)
-- =====================================================================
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
  v_prev jsonb;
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
  -- los turnos que la propia persona eligió, tal como estaban (para conservarlos si llegan idénticos)
  select coalesce(jsonb_agg(jsonb_build_object('miembro', k.miembro_id, 'fecha', f.fecha, 'numeros', k.numeros)), '[]'::jsonb)
    into v_prev
    from public.cobros k join public.fechas f on f.id = k.fecha_id
   where f.san_id = p_san and k.pedido and k.pedido_por = 'persona';
  delete from public.fechas where san_id = p_san;
  for e in select * from jsonb_array_elements(p_fechas) loop
    insert into public.fechas (san_id, n, fecha)
    values (p_san, (e ->> 'n')::smallint, (e ->> 'fecha')::date)
    returning id into v_fecha;
    for c in select * from jsonb_array_elements(e -> 'cobros') loop
      insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido, pedido_por)
      values (v_fecha, (c ->> 'miembro')::uuid, (c ->> 'numeros')::numeric, (c ->> 'via')::public.via_pago,
              coalesce((c ->> 'pedido')::boolean, false), case when coalesce((c ->> 'pedido')::boolean, false) and exists (
                select 1 from jsonb_array_elements(v_prev) q
                 where q ->> 'miembro' = c ->> 'miembro' and (q ->> 'fecha')::date = (e ->> 'fecha')::date
                   and (q ->> 'numeros')::numeric = (c ->> 'numeros')::numeric) then 'persona' else 'organiza' end);
    end loop;
  end loop;
  perform set_config('misan.sin_anotar', '', true);
  perform public.anotar_cambios(p_san);
end;
$function$;


-- =====================================================================
-- La huella no cuenta las etiquetas; el cambio de etiqueta queda anotado
-- =====================================================================
alter table public.movimientos_sorteo drop constraint movimientos_sorteo_tipo_check;
alter table public.movimientos_sorteo
  add constraint movimientos_sorteo_tipo_check
  check (tipo in ('fecha', 'numeros', 'turno_fijo', 'entra', 'sale', 'cambio_aprobado', 'pedido_por'));

create or replace function public.sortear_reparto(p_san uuid)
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

create or replace function public.foto_lista(p_san uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('miembros', coalesce((
    select jsonb_agg(jsonb_build_object('miembro', m.id, 'nombre', m.nombre, 'numeros', m.numeros,
             'fijo', coalesce(c.pedido, false), 'n', f.n, 'fecha', f.fecha, 'pedido_por', c.pedido_por) order by m.id)
      from public.miembros m
      left join public.cobros c on c.miembro_id = m.id
      left join public.fechas f on f.id = c.fecha_id
     where m.san_id = p_san and m.estado in ('invitado', 'activo')), '[]'::jsonb));
$function$;

create or replace function public.diff_fotos(p_antes jsonb, p_ahora jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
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
       and ((a.x ->> 'n') is distinct from (b.x ->> 'n') or (a.x ->> 'fecha') is distinct from (b.x ->> 'fecha'))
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
$function$;

create or replace function public.activar_san(p_san uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; o public.sorteos;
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
    if s.orden = 'sorteo_app' then
      select * into o from public.sorteos x where x.san_id = p_san and x.fecha_id is null order by x.hecho desc limit 1;
      if not found then raise exception 'Falta sortear el orden.'; end if;
      if o.foto is not null and exists (
        select 1 from jsonb_array_elements(public.diff_fotos(o.foto, public.foto_lista(p_san))) x where x ->> 'tipo' not in ('fecha', 'pedido_por')
      ) then
        raise exception 'Falta sortear: la lista cambió después del último sorteo.';
      end if;
    end if;
    perform public.validar_reparto(p_san, public.reparto_guardado(p_san));
  end if;
  update public.sanes set estado = 'activo' where id = p_san;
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
  v_lista := (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(v_dif) x where x ->> 'tipo' not in ('fecha', 'pedido_por'));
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


-- =====================================================================
-- Teléfonos: «+1» exige 10 cifras; un solo «+», y al principio
-- =====================================================================
create or replace function public.normalizar_telefono(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare s text; d text;
begin
  if p is null then return null; end if;
  s := btrim(p);
  if s = '' or s !~ '^[+0-9 ()./-]+$' then return null; end if;
  -- un «+» solo vale una vez y al principio
  if position('+' in s) > 0 and s !~ '^\+[^+]*$' then return null; end if;
  d := regexp_replace(s, '[^0-9]', '', 'g');
  if left(s, 1) = '+' then
    null;                                            -- ya trae el código del país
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
  if left(d, 1) = '1' and length(d) <> 11 then return null; end if;   -- +1 son siempre 10 cifras después
  return '+' || d;
end;
$$;

create or replace function public.normalizar_telefono_cuenta(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare s text;
begin
  if p is null then return null; end if;
  s := btrim(p);
  if s ~ '^(809|829|849)[0-9]{7}$' then return public.normalizar_telefono(s); end if;
  if s ~ '^[1-9][0-9]{7,14}$' then return public.normalizar_telefono('+' || s); end if;
  return public.normalizar_telefono(s);
end;
$$;

-- =====================================================================
-- sorteos.hecho_por: on delete set null, con el nombre guardado en la fila
-- =====================================================================
alter table public.sorteos add column hecho_por_nombre text;
alter table public.sorteos drop constraint sorteos_hecho_por_fkey;
alter table public.sorteos add constraint sorteos_hecho_por_fkey foreign key (hecho_por) references public.personas (id) on delete set null;

create or replace function public.sorteo_inmutable() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    -- solo se permite: guardar el nombre de quien lo hizo, o que hecho_por pase a null al borrar a esa persona
    if (new.hecho_por is not distinct from old.hecho_por or new.hecho_por is null)
       and (old.hecho_por_nombre is null or new.hecho_por_nombre is not distinct from old.hecho_por_nombre)
       and (to_jsonb(new) - 'hecho_por' - 'hecho_por_nombre') = (to_jsonb(old) - 'hecho_por' - 'hecho_por_nombre') then
      return new;
    end if;
    raise exception 'Un sorteo guardado no se puede cambiar';
  end if;
  if exists (select 1 from public.sanes s where s.id = old.san_id) then
    raise exception 'Un sorteo guardado no se puede borrar';
  end if;
  return old;
end;
$$;

create function public.sorteo_nombre_hecho_por() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.hecho_por is not null and new.hecho_por_nombre is null then
    select trim(pe.nombre || ' ' || pe.apellido) into new.hecho_por_nombre from public.personas pe where pe.id = new.hecho_por;
  end if;
  return new;
end;
$$;
create trigger sorteo_nombre_hecho_por before insert on public.sorteos
  for each row execute function public.sorteo_nombre_hecho_por();
update public.sorteos o set hecho_por_nombre = (select trim(pe.nombre || ' ' || pe.apellido) from public.personas pe where pe.id = o.hecho_por)
 where o.hecho_por is not null and o.hecho_por_nombre is null;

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
               'por', coalesce((select mm.nombre from public.miembros mm where mm.san_id = p_san and mm.persona_id = z.hecho_por limit 1), z.hecho_por_nombre),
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


revoke execute on function public.sorteo_nombre_hecho_por(), public.sorteo_inmutable() from public, anon, authenticated;
revoke execute on function public.foto_lista(uuid), public.diff_fotos(jsonb, jsonb) from public, anon, authenticated;
revoke execute on function public.normalizar_telefono_cuenta(text) from public, anon, authenticated;
revoke execute on function public.guardar_reparto(uuid, jsonb), public.sortear_reparto(uuid), public.activar_san(uuid),
  public.repetir_sorteo(uuid), public.ver_sorteo(uuid) from public, anon;
grant execute on function public.guardar_reparto(uuid, jsonb), public.sortear_reparto(uuid), public.activar_san(uuid),
  public.repetir_sorteo(uuid), public.ver_sorteo(uuid) to authenticated;
