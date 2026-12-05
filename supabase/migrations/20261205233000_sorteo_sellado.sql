-- MiSan · el sorteo sellado: un sorteo por lista, historia completa, todo cambio posterior anotado.

-- =====================================================================
-- Tablas: más datos en el sorteo y en los movimientos
-- =====================================================================
alter table public.sorteos add column huella text, add column foto jsonb, add column cambios jsonb;
alter table public.sanes add column foto_anotada jsonb;

-- Un movimiento puede ser de fecha, de números, de turno fijo, de entrada o de salida.
alter table public.movimientos_sorteo alter column miembro_id drop not null;
alter table public.movimientos_sorteo drop constraint movimientos_sorteo_miembro_id_fkey;
alter table public.movimientos_sorteo
  add constraint movimientos_sorteo_miembro_id_fkey foreign key (miembro_id) references public.miembros (id) on delete set null;
alter table public.movimientos_sorteo alter column de_n drop not null;
alter table public.movimientos_sorteo alter column a_n drop not null;
alter table public.movimientos_sorteo
  add column tipo text not null default 'fecha' check (tipo in ('fecha', 'numeros', 'turno_fijo', 'entra', 'sale')),
  add column nombre text,
  add column detalle jsonb;

-- =====================================================================
-- La foto de la lista y la diferencia entre dos fotos
-- =====================================================================
create function public.foto_lista(p_san uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('miembros', coalesce((
    select jsonb_agg(jsonb_build_object('miembro', m.id, 'nombre', m.nombre, 'numeros', m.numeros,
             'fijo', coalesce(c.pedido, false), 'n', f.n, 'fecha', f.fecha) order by m.id)
      from public.miembros m
      left join public.cobros c on c.miembro_id = m.id
      left join public.fechas f on f.id = c.fecha_id
     where m.san_id = p_san and m.estado in ('invitado', 'activo')), '[]'::jsonb));
$$;

-- [{tipo, miembro, nombre, de, a, de_n, a_n, de_fecha, a_fecha}] de la foto vieja a la nueva.
create function public.diff_fotos(p_antes jsonb, p_ahora jsonb) returns jsonb
language sql immutable set search_path = '' as $$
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
  )
  select coalesce(jsonb_agg(jsonb_build_object('tipo', d.tipo, 'miembro', d.id, 'nombre', d.nombre, 'de', d.de, 'a', d.a,
           'de_n', d.de_n, 'a_n', d.a_n, 'de_fecha', d.de_fecha, 'a_fecha', d.a_fecha) order by d.nombre, d.tipo), '[]'::jsonb)
    from d;
$$;

-- Anota en movimientos_sorteo lo que cambió desde la última foto anotada (solo mientras el san no empieza).
create function public.anotar_cambios(p_san uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_ahora jsonb;
  v_dif jsonb;
begin
  if coalesce(current_setting('misan.sin_anotar', true), '') = 'on' then return; end if;
  select * into s from public.sanes where id = p_san;
  if not found or s.foto_anotada is null or s.estado <> 'formando' then return; end if;
  v_ahora := public.foto_lista(p_san);
  v_dif := public.diff_fotos(s.foto_anotada, v_ahora);
  if jsonb_array_length(v_dif) = 0 then return; end if;
  insert into public.movimientos_sorteo (san_id, miembro_id, tipo, nombre, de_n, a_n, de_fecha, a_fecha, detalle, por)
  select p_san, case when exists (select 1 from public.miembros m where m.id = (x ->> 'miembro')::uuid) then (x ->> 'miembro')::uuid end,
         x ->> 'tipo', x ->> 'nombre', (x ->> 'de_n')::smallint, (x ->> 'a_n')::smallint,
         (x ->> 'de_fecha')::date, (x ->> 'a_fecha')::date,
         jsonb_build_object('miembro', x ->> 'miembro', 'de', x -> 'de', 'a', x -> 'a'), auth.uid()
    from jsonb_array_elements(v_dif) x;
  update public.sanes set foto_anotada = v_ahora where id = p_san;
end;
$$;

create function public.trg_anotar_miembros() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.anotar_cambios(coalesce(new.san_id, old.san_id));
  return null;
end;
$$;
create function public.trg_anotar_cobros() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_san uuid;
begin
  select f.san_id into v_san from public.fechas f where f.id = coalesce(new.fecha_id, old.fecha_id);
  if v_san is not null then perform public.anotar_cambios(v_san); end if;
  return null;
end;
$$;
create function public.trg_anotar_fechas() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.anotar_cambios(new.san_id);
  return null;
end;
$$;
create trigger anotar_miembros after insert or update or delete on public.miembros
  for each row execute function public.trg_anotar_miembros();
create trigger anotar_cobros after insert or update or delete on public.cobros
  for each row execute function public.trg_anotar_cobros();
create trigger anotar_fechas after update on public.fechas
  for each row execute function public.trg_anotar_fechas();

-- Lo que antes anotaban a mano estas funciones ahora lo hacen los triggers.
create or replace function public.mover_registrado(p_san uuid, p_antes jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.anotar_cambios(p_san);
end;
$$;

-- =====================================================================
-- Sortear: un sorteo por lista, sin tocar nada si no hay reparto
-- =====================================================================
create or replace function public.sortear_reparto(p_san uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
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
  if jsonb_array_length(v_ent -> 'entran') = 0 then raise exception 'No hay a quién sortear'; end if;
  v_huella := encode(extensions.digest(v_ent::text, 'sha256'), 'hex');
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
$$;

-- =====================================================================
-- Repetir y ver: tres estados y toda la historia
-- =====================================================================
create or replace function public.repetir_sorteo(p_san uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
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
  v_dif := public.diff_fotos(o.foto, v_ahora);
  v_lista := (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(v_dif) x where x ->> 'tipo' <> 'fecha');
  v_estado := case when jsonb_array_length(v_lista) > 0 then 'lista_cambiada'
                   when jsonb_array_length(v_dif) > 0 then 'movido' else 'igual' end;
  return jsonb_build_object(
    'estado', v_estado,
    'igual', v_estado = 'igual',
    'reproduce', v_reproduce,
    'diferencias', case when v_estado = 'lista_cambiada' then v_lista else v_dif end,
    'movimientos', coalesce((
      select jsonb_agg(jsonb_build_object('tipo', mv.tipo, 'nombre', coalesce(m.nombre, mv.nombre),
               'de_n', mv.de_n, 'a_n', mv.a_n, 'de_fecha', mv.de_fecha, 'a_fecha', mv.a_fecha,
               'por', mv.por, 'por_nombre', (select mm.nombre from public.miembros mm where mm.san_id = p_san and mm.persona_id = mv.por limit 1),
               'cuando', mv.cuando) order by mv.cuando)
        from public.movimientos_sorteo mv left join public.miembros m on m.id = mv.miembro_id
       where mv.san_id = p_san), '[]'::jsonb));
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
               'por', mv.por, 'cuando', mv.cuando) order by mv.cuando)
        from public.movimientos_sorteo mv left join public.miembros m on m.id = mv.miembro_id
       where mv.san_id = p_san), '[]'::jsonb));
end;
$$;

-- =====================================================================
-- Retirar una invitación que no responde
-- =====================================================================
create function public.retirar_invitacion(p_san uuid, p_miembro uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare s public.sanes; m public.miembros;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza retira invitaciones';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se retiran invitaciones'; end if;
  select * into m from public.miembros where id = p_miembro and san_id = p_san;
  if not found then raise exception 'Esa persona no está en este san'; end if;
  if m.estado <> 'invitado' then raise exception 'Solo se retira a quien todavía no aceptó'; end if;
  delete from public.miembros where id = p_miembro;
end;
$$;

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
  perform set_config('misan.sin_anotar', '', true);
  perform public.anotar_cambios(p_san);
exception
  when invalid_text_representation or invalid_datetime_format or datetime_field_overflow
       or invalid_parameter_value or numeric_value_out_of_range or null_value_not_allowed then
    raise exception 'El armado no tiene el formato correcto';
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
  perform set_config('misan.sin_anotar', 'on', true);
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
  perform set_config('misan.sin_anotar', '', true);
  perform public.anotar_cambios(p_san);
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
  if exists (
    select 1 from jsonb_array_elements(p_fechas) e, jsonb_array_elements(e -> 'cobros') c
    where c ? 'pedido' and jsonb_typeof(c -> 'pedido') not in ('boolean', 'null')
  ) then
    raise exception 'Un cobro tiene mal indicado si el turno es fijo';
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

-- =====================================================================
-- Permisos
-- =====================================================================
revoke execute on function
  public.foto_lista(uuid), public.diff_fotos(jsonb, jsonb), public.anotar_cambios(uuid),
  public.trg_anotar_miembros(), public.trg_anotar_cobros(), public.trg_anotar_fechas(),
  public.mover_registrado(uuid, jsonb), public.retirar_invitacion(uuid, uuid),
  public.sortear_reparto(uuid), public.repetir_sorteo(uuid), public.ver_sorteo(uuid),
  public.guardar_reparto(uuid, jsonb), public.armar_san(uuid, jsonb, jsonb), public.cambiar_fecha(uuid, date),
  public.aplicar_division(uuid), public.validar_reparto(uuid, jsonb)
  from public, anon, authenticated;
grant execute on function
  public.retirar_invitacion(uuid, uuid), public.sortear_reparto(uuid), public.repetir_sorteo(uuid), public.ver_sorteo(uuid),
  public.guardar_reparto(uuid, jsonb), public.armar_san(uuid, jsonb, jsonb), public.cambiar_fecha(uuid, date)
  to authenticated;
