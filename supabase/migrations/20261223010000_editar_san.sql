-- 0.43.0 · «Tú llevas N números» y «Editar el san».
-- Plan: docs/superpowers/specs/2026-12-22-editar-san-0430.md (secciones A y B).
-- cambiar_mis_numeros: cada quien pone cuántos números lleva mientras el san se forma. editar_san: quien organiza cambia los
-- datos de un san en formación y a los demás les llega un solo aviso con lo que cambió.

-- =====================================================================
-- 1. Las reglas de los datos de un san: las mismas para crearlo y para editarlo
-- =====================================================================
-- Salen tal cual de crear_san (mismos mensajes y mismo orden). Al editar no se mandan p_fechas ni p_mis: las fechas a la
-- medida no se tocan ahí, y los números de cada quien se revisan contra los que ya hay.
create function public.revisar_san(p_nombre text, p_modalidad public.modalidad_san, p_frecuencia public.frecuencia_san,
  p_dias smallint[], p_cuota integer, p_cupo integer, p_npf integer, p_tope numeric, p_medios boolean, p_orden public.orden_san,
  p_primer date, p_tope_personas integer, p_pct smallint, p_fechas date[] default null, p_mis numeric default null,
  p_migrar boolean default false) returns void
language plpgsql stable set search_path = '' as $$
declare
  v_orden public.orden_san := p_orden;
  v_primer date := p_primer;
  v_dias smallint[] := p_dias;
  v_max_personas integer;
  d smallint;
begin
  if p_nombre is null or char_length(p_nombre) not between 1 and 60 then
    raise exception 'Ponle un nombre al san (hasta 60 letras)';
  end if;
  if p_modalidad is null or p_frecuencia is null then raise exception 'Revisa los datos del san'; end if;
  -- 0.40.0: un san que se migra va siempre a mano (quien organiza pone a cada quien en su fecha; nunca se rifa)
  if p_migrar and v_orden <> 'a_mano' then raise exception 'Un san que se migra lleva el orden a mano.'; end if;
  if p_cuota is null or p_cuota <= 0 then raise exception 'La cuota tiene que ser mayor que cero'; end if;
  if p_cupo is null or p_cupo not between 2 and 100 then
    raise exception 'Un san puede tener de 2 a 100 números';
  end if;
  if p_tope_personas is not null then
    v_max_personas := least(100, case when p_medios then 2 * p_cupo else p_cupo end);
    if p_tope_personas < 2 or p_tope_personas > v_max_personas then
      raise exception 'El tope de personas va de 2 a %', v_max_personas;
    end if;
  end if;
  if p_npf <= 0 or p_cupo % p_npf <> 0 then
    raise exception 'El cupo tiene que ser múltiplo de los números por fecha';
  end if;
  if p_frecuencia = 'a_medida' then
    if v_orden = 'rifa_cada_entrega' then raise exception 'Este san tiene las fechas a la medida: se ponen a mano.'; end if;
    v_orden := 'a_mano';
    if p_fechas is not null then
      if coalesce(cardinality(p_fechas), 0) <> p_cupo / p_npf then
        raise exception 'Con % números y % por fecha hacen falta % fechas.', p_cupo, p_npf, p_cupo / p_npf;
      end if;
      -- 0.40.0: un san que se migra ya empezó: su primera fecha puede haber pasado
      if p_fechas[1] < public.hoy_rd() and not p_migrar then raise exception 'La primera fecha ya pasó.'; end if;
      if exists (select 1 from generate_subscripts(p_fechas, 1) i where i > 1 and p_fechas[i] <= p_fechas[i - 1]) then
        raise exception 'Las fechas tienen que ir en orden y sin repetirse.';
      end if;
      v_primer := p_fechas[1];
    end if;
    v_dias := array[1]::smallint[];
  end if;
  if v_primer is null then raise exception 'Falta la fecha del primer pago'; end if;
  if cardinality(v_dias) < 1 then raise exception 'Faltan los días de pago'; end if;
  foreach d in array v_dias loop
    if d < 1 or d > (case when p_frecuencia = 'semanal' then 7 else 31 end) then
      raise exception 'Los días de pago no son válidos';
    end if;
  end loop;
  if p_frecuencia = 'quincenal' and cardinality(v_dias) <> 2 then
    raise exception 'Un san quincenal necesita dos días del mes';
  end if;
  if p_tope is not null and p_tope <= 0 then raise exception 'El tope tiene que ser mayor que cero'; end if;
  if p_tope is not null and not (p_tope = 0.5 or (p_tope >= 1 and p_tope = trunc(p_tope))) then
    raise exception 'El tope va de medio o enteros: ½, 1, 2, 3…';
  end if;
  if p_tope = 0.5 and not p_medios then raise exception 'El tope de medio número solo vale en un san con medios'; end if;
  if p_mis is not null and (p_mis <= 0 or p_mis > p_cupo or (p_tope is not null and p_mis > p_tope)) then
    raise exception 'Tus números no valen para este san';
  end if;
  if p_medios and v_orden = 'rifa_cada_entrega' then
    raise exception 'En un san que se rifa no se admite medio número.';
  end if;
  if p_pct not between 0 and 10 then raise exception 'La comisión va de 0 %% a 10 %%'; end if;
  if p_mis is not null then perform public.revisar_numeros(p_medios, p_mis); end if;
  if p_medios and (p_cuota % 2 <> 0 or (p_cupo * p_cuota) % p_npf <> 0
                   or ((p_cupo * p_cuota) / p_npf) % 2 <> 0) then
    raise exception 'Con medio número, lo que paga cada número tiene que ser par';
  end if;
end;
$$;

-- crear_san hace lo mismo que antes; solo cambia que las reglas viven en revisar_san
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
  v_orden public.orden_san;
  v_primer date;
  v_fechas date[];
  v_mis numeric;
  v_medios boolean;
  v_migrar boolean;
  v_pide boolean;
  v_pct smallint;
  v_clave text;
  v_id uuid;
  v_mi_nombre text;
  v_tel text;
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
    if v_frecuencia = 'a_medida' then
      v_fechas := array(select x::date from jsonb_array_elements_text(p -> 'fechas') x);
    end if;
    v_mis := coalesce((p ->> 'mis_numeros')::numeric, 1);
    v_medios := coalesce((p ->> 'medios')::boolean, false);
    v_pct := coalesce((p ->> 'ganancia_pct')::smallint, 0);
    v_migrar := coalesce((p ->> 'migrar')::boolean, false);
    v_pide := coalesce((p ->> 'pide_fecha')::boolean, false);
  exception when others then
    raise exception 'Revisa los datos del san';
  end;
  perform public.revisar_san(v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf, v_tope, v_medios, v_orden,
                             v_primer, v_tope_personas, v_pct, v_fechas, v_mis, v_migrar);
  if v_frecuencia = 'a_medida' then
    v_orden := 'a_mano';
    v_primer := v_fechas[1];
    v_dias := array[1]::smallint[];
  end if;

  loop
    v_clave := public.gen_clave();
    exit when not exists (select 1 from public.sanes where clave = v_clave);
  end loop;

  perform public.usar_tope('sanes');
  insert into public.sanes (nombre, modalidad, frecuencia, dias, cuota, cupo, numeros_por_fecha,
                            tope_por_persona, ganancia, pago_via, gracia_dias, orden, primer_pago,
                            clave, organizadora_id, medios, ganancia_pct, entran_solos, tope_personas, migracion, pide_fecha)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo, v_medios, v_pct, v_entran, v_tope_personas,
          case when v_migrar then 'pendiente' end,
          v_pide and v_modalidad = 'por_numeros' and v_orden = 'sorteo_app')
  returning id into v_id;
  if v_frecuencia = 'a_medida' then
    insert into public.fechas (san_id, n, fecha)
    select v_id, t.i::smallint, t.d from unnest(v_fechas) with ordinality as t(d, i);
  end if;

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

-- «Solo queda 1 número», «Solo queda ½ número», «Solo quedan 3 números»
create function public.solo_quedan(p_libres numeric) returns text language sql immutable set search_path = '' as $$
  select case when p_libres = 0.5 then 'Solo queda ½ número'
              when p_libres = 1 then 'Solo queda 1 número'
              else format('Solo quedan %s números', public.num_txt(p_libres)) end;
$$;

-- tomar_mas: igual que en la 0.42.0; solo cambia el mensaje de lo que queda (singular)
create or replace function public.tomar_mas(p_san uuid, p_numeros numeric) returns void
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); s public.sanes; m public.miembros; v_total numeric; v_libres numeric; v_tope numeric;
begin
  select * into s from public.sanes where id = p_san for update;
  select * into m from public.miembros x where x.san_id = p_san and x.persona_id = v_yo and x.estado = 'activo' for update;
  if not found then raise exception 'No eres miembro de este san'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó.'; end if;
  -- con turno fijo (o con fechas puestas a mano) cambiar la cantidad descuadraría la fecha
  if exists (select 1 from public.cobros c where c.miembro_id = m.id and (c.pedido or s.orden <> 'sorteo_app')) then
    raise exception 'Tu fecha ya está puesta: pídeselo a quien organiza.';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros);
  v_total := m.numeros + p_numeros;
  perform public.revisar_numeros(s.medios, v_total);
  v_libres := s.cupo - public.numeros_ocupados(p_san);
  if p_numeros > v_libres then raise exception '%', public.solo_quedan(v_libres); end if;
  v_tope := least(coalesce(s.tope_por_persona, s.numeros_por_fecha), s.numeros_por_fecha);
  if v_total > v_tope then raise exception 'Pasa el tope de % por persona', public.num_txt(v_tope); end if;
  if not public.cabe_en_san(p_san, v_total, m.id) then
    raise exception 'Con % el san ya no cuadra. Elige otra cantidad.', public.num_txt(p_numeros);
  end if;
  update public.miembros set numeros = v_total where id = m.id;
  if s.organizadora_id <> v_yo then
    perform public.aviso(s.organizadora_id, 'tomo_mas',
      format('%s tomó %s %s más en %s', public.nombre_corto(m.nombre), public.num_txt(p_numeros),
             case when p_numeros <= 1 then 'número' else 'números' end, s.nombre),
      jsonb_build_object('san_id', p_san, 'miembro_id', m.id));
  end if;
end;
$$;

-- =====================================================================
-- 2. Cambiar mis números (la cantidad final, no «cuántos más»)
-- =====================================================================
create function public.cambiar_mis_numeros(p_san uuid, p_numeros numeric) returns void
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); s public.sanes; m public.miembros; v_libres numeric; v_tope numeric;
begin
  select * into s from public.sanes where id = p_san for update;
  select * into m from public.miembros x where x.san_id = p_san and x.persona_id = v_yo and x.estado = 'activo' for update;
  if not found then raise exception 'No eres miembro de este san'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó.'; end if;
  if s.modalidad <> 'por_numeros' then raise exception 'En este san todos llevan lo mismo.'; end if;
  if p_numeros = m.numeros then return; end if;  -- ya lleva esos: no es error
  -- con la rifa hecha o la fecha puesta a mano ya no se cambia (más estricto que tomar_mas)
  if exists (select 1 from public.cobros c where c.miembro_id = m.id) then
    raise exception 'Tu fecha ya está puesta: pídeselo a quien organiza.';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros);
  v_libres := s.cupo - public.numeros_ocupados(p_san);
  if p_numeros > m.numeros and p_numeros - m.numeros > v_libres then
    raise exception '%', public.solo_quedan(v_libres);
  end if;
  v_tope := least(coalesce(s.tope_por_persona, s.numeros_por_fecha), s.numeros_por_fecha);
  if p_numeros > v_tope then raise exception 'Pasa el tope de % por persona', public.num_txt(v_tope); end if;
  if not public.cabe_en_san(p_san, p_numeros, m.id) then
    raise exception 'Con % el san ya no cuadra. Elige otra cantidad.', public.num_txt(p_numeros);
  end if;
  update public.miembros set numeros = p_numeros where id = m.id;
  if s.organizadora_id <> v_yo then
    perform public.aviso(s.organizadora_id, 'cambio_numeros',
      format('%s ahora lleva %s %s en %s', public.nombre_corto(m.nombre), public.num_txt(p_numeros),
             case when p_numeros <= 1 then 'número' else 'números' end, s.nombre),
      jsonb_build_object('san_id', p_san, 'miembro_id', m.id));
  end if;
end;
$$;

-- =====================================================================
-- 3. Editar el san
-- =====================================================================
-- p trae solo lo que cambia, con los nombres y formatos de crear_san. Devuelve {"avisados": N}.
create function public.editar_san(p_san uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_yo uuid := public.quien();
  s public.sanes;
  n public.sanes;  -- cómo queda
  v_tope numeric;  -- sin el redondeo de la columna, como en crear_san
  v_ocupados numeric;
  v_max numeric;
  v_personas integer;
  v_nums numeric[];
  v_mueve boolean;
  v_hay boolean;
  v_viejas date[];
  v_nuevas date[];
  v_frases text[] := '{}';
  v_texto text;
  v_avisados integer := 0;
  r record;
begin
  -- primero quién llama; solo entonces se bloquea la fila
  if not public.es_organizadora(p_san) then raise exception 'Solo quien organiza cambia el san'; end if;
  select * into s from public.sanes where id = p_san for update;
  if not found then raise exception 'Solo quien organiza cambia el san'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó.'; end if;
  if p is null or p in ('{}'::jsonb, 'null'::jsonb) then raise exception 'No hay nada que cambiar.'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Revisa los datos del san'; end if;
  if p - array['nombre', 'cuota', 'frecuencia', 'dias', 'primer_pago', 'cupo', 'numeros_por_fecha', 'tope_por_persona',
               'tope_personas', 'ganancia_pct', 'pago_via', 'pide_fecha'] <> '{}'::jsonb then
    raise exception 'Eso no se puede cambiar en un san ya creado.';
  end if;
  perform 1 from public.miembros m where m.san_id = p_san order by m.id for update;
  if p - 'nombre' <> '{}'::jsonb
     and exists (select 1 from public.cobros c join public.fechas f on f.id = c.fecha_id where f.san_id = p_san) then
    raise exception 'Ya se repartieron las fechas: solo puedes cambiar el nombre.';
  end if;

  n := s;
  v_tope := s.tope_por_persona;
  begin
    if p ? 'nombre' then n.nombre := trim(p ->> 'nombre'); end if;
    if p ? 'cuota' then n.cuota := (p ->> 'cuota')::integer; end if;
    if p ? 'frecuencia' then n.frecuencia := (p ->> 'frecuencia')::public.frecuencia_san; end if;
    if p ? 'dias' then n.dias := array(select x::smallint from jsonb_array_elements_text(p -> 'dias') x); end if;
    if p ? 'primer_pago' then n.primer_pago := (p ->> 'primer_pago')::date; end if;
    if p ? 'cupo' then n.cupo := (p ->> 'cupo')::integer; end if;
    if p ? 'numeros_por_fecha' then n.numeros_por_fecha := coalesce((p ->> 'numeros_por_fecha')::integer, 1); end if;
    if p ? 'tope_por_persona' then v_tope := (p ->> 'tope_por_persona')::numeric; end if;
    if p ? 'tope_personas' then n.tope_personas := (p ->> 'tope_personas')::integer; end if;
    if p ? 'ganancia_pct' then n.ganancia_pct := coalesce((p ->> 'ganancia_pct')::smallint, 0); end if;
    if p ? 'pago_via' then n.pago_via := coalesce((p ->> 'pago_via')::public.via_pago, 'directo'); end if;
    if p ? 'pide_fecha' then
      n.pide_fecha := coalesce((p ->> 'pide_fecha')::boolean, false) and s.modalidad = 'por_numeros' and s.orden = 'sorteo_app';
    end if;
  exception when others then
    raise exception 'Revisa los datos del san';
  end;

  -- solo el nombre: lo demás ni se mira (el san puede tener ya sus fechas)
  if p - 'nombre' = '{}'::jsonb then
    if n.nombre is null or char_length(n.nombre) not between 1 and 60 then
      raise exception 'Ponle un nombre al san (hasta 60 letras)';
    end if;
    update public.sanes set nombre = n.nombre where id = p_san;
    return jsonb_build_object('avisados', 0);
  end if;

  -- pasar a fechas a la medida pediría las fechas y el orden a mano: eso no se edita
  if n.frecuencia = 'a_medida' and s.frecuencia <> 'a_medida' then
    raise exception 'Eso no se puede cambiar en un san ya creado.';
  end if;
  -- los días de antes significan otra cosa con otra frecuencia (el 3 del mes no es el miércoles)
  if n.frecuencia <> s.frecuencia and not p ? 'dias' then raise exception 'Faltan los días de pago'; end if;
  if n.frecuencia = 'a_medida' and (n.dias is distinct from s.dias or n.primer_pago is distinct from s.primer_pago) then
    raise exception 'Este san tiene las fechas a la medida: se ponen a mano.';
  end if;

  perform public.revisar_san(n.nombre, n.modalidad, n.frecuencia, n.dias, n.cuota, n.cupo, n.numeros_por_fecha, v_tope, n.medios,
                             n.orden, n.primer_pago, n.tope_personas, n.ganancia_pct);
  n.tope_por_persona := v_tope;
  if n.frecuencia = 'a_medida' and n.cupo / n.numeros_por_fecha <> s.cupo / s.numeros_por_fecha then
    raise exception 'Con % números y % por fecha hacen falta % fechas.', n.cupo, n.numeros_por_fecha, n.cupo / n.numeros_por_fecha;
  end if;

  -- contra lo que ya hay en el san
  select coalesce(sum(m.numeros), 0), max(m.numeros), count(*), coalesce(array_agg(m.numeros), '{}')
    into v_ocupados, v_max, v_personas, v_nums
    from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo');
  if n.cupo <> s.cupo and v_ocupados > n.cupo then
    if s.modalidad = 'igual' then
      raise exception 'Ya son % personas: el san no puede tener menos.', public.num_txt(ceil(v_ocupados));
    end if;
    raise exception 'Ya hay % números tomados: el san no puede tener menos.', public.num_txt(v_ocupados);
  end if;
  if n.tope_por_persona is distinct from s.tope_por_persona and v_max > n.tope_por_persona then
    raise exception 'Alguien ya lleva % %: el máximo no puede ser menor.', public.num_txt(v_max),
      case when v_max <= 1 then 'número' else 'números' end;
  end if;
  if n.tope_personas is distinct from s.tope_personas and v_personas > n.tope_personas then
    raise exception 'Ya hay % personas: el tope no puede ser menor', v_personas;
  end if;
  if s.orden = 'sorteo_app' and (n.cupo <> s.cupo or n.numeros_por_fecha <> s.numeros_por_fecha)
     and not public.cabe(v_nums, array_fill(n.numeros_por_fecha::numeric, array[n.cupo / n.numeros_por_fecha])) then
    raise exception 'Con esos cambios el san ya no cuadra con los números que ya tomaron.';
  end if;

  v_mueve := n.frecuencia <> s.frecuencia or n.dias <> s.dias or n.primer_pago <> s.primer_pago
             or n.cupo <> s.cupo or n.numeros_por_fecha <> s.numeros_por_fecha;
  if v_mueve and n.frecuencia <> 'a_medida' then
    -- la preferencia se guarda como el n de la fecha: sigue al día que la persona pidió; si ese día ya no está, se borra
    if exists (select 1 from public.miembros m where m.san_id = p_san and m.fecha_pref is not null) then
      select array_agg(f.fecha order by f.n) into v_viejas from public.fechas f where f.san_id = p_san;
      if v_viejas is null and s.frecuencia <> 'a_medida' then
        v_viejas := public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias, s.cupo / s.numeros_por_fecha);
      end if;
      v_nuevas := public.calcular_fechas(n.primer_pago, n.frecuencia, n.dias, n.cupo / n.numeros_por_fecha);
      update public.miembros m
         set fecha_pref = (select t.i::smallint from unnest(v_nuevas) with ordinality as t(d, i)
                            where t.d = v_viejas[m.fecha_pref] order by t.i limit 1)
       where m.san_id = p_san and m.fecha_pref is not null;
    end if;
  end if;
  v_hay := exists (select 1 from public.fechas f where f.san_id = p_san)
        or exists (select 1 from public.sorteos o where o.san_id = p_san);
  if v_mueve and v_hay then
    -- fechas guardadas sin nadie en ellas: ya no valen y se calculan de nuevo (las de a la medida se quedan)
    if n.frecuencia <> 'a_medida' then delete from public.fechas where san_id = p_san; end if;
    -- como en cambiar_cupo: un sorteo hecho con otro cupo deja de valer y queda anotado
    if n.cupo <> s.cupo then
      insert into public.movimientos_sorteo (san_id, miembro_id, tipo, nombre, detalle, por)
      values (p_san, null, 'cupo', null, jsonb_build_object('de', s.cupo, 'a', n.cupo), v_yo);
      n.cupo_cambiado := clock_timestamp();
    end if;
  end if;

  update public.sanes set nombre = n.nombre, cuota = n.cuota, frecuencia = n.frecuencia, dias = n.dias, primer_pago = n.primer_pago,
         cupo = n.cupo, numeros_por_fecha = n.numeros_por_fecha, tope_por_persona = n.tope_por_persona,
         tope_personas = n.tope_personas, ganancia_pct = n.ganancia_pct, pago_via = n.pago_via, pide_fecha = n.pide_fecha,
         cupo_cambiado = n.cupo_cambiado
   where id = p_san;

  -- un solo aviso a cada quien, con todo lo que le importa
  if n.cuota <> s.cuota then
    v_frases := v_frases || format('la cuota pasó de %s a %s', public.rd(s.cuota), public.rd(n.cuota));
  end if;
  if n.frecuencia <> s.frecuencia then
    v_frases := v_frases || format('ahora se paga %s', n.frecuencia);
  elsif (select array_agg(x order by x) from unnest(n.dias) x) <> (select array_agg(x order by x) from unnest(s.dias) x) then
    v_frases := v_frases || 'cambió el día de pago'::text;
  end if;
  if n.primer_pago <> s.primer_pago then
    v_frases := v_frases || format('el primer pago es el %s', public.dia_largo(n.primer_pago));
  end if;
  if n.cupo <> s.cupo then
    v_frases := v_frases || format('ahora son %s %s', n.cupo, case when s.modalidad = 'igual' then 'personas' else 'números' end);
  end if;
  if n.cupo / n.numeros_por_fecha <> s.cupo / s.numeros_por_fecha then
    v_frases := v_frases || format('ahora dura %s %s', n.cupo / n.numeros_por_fecha,
                                   case when n.cupo = n.numeros_por_fecha then 'fecha' else 'fechas' end);
  end if;
  if n.ganancia_pct <> s.ganancia_pct then
    v_frases := v_frases || case when n.ganancia_pct = 0 then 'ya no hay comisión'
                                 else format('la comisión pasó a %s %%', n.ganancia_pct) end;
  end if;
  if n.pago_via <> s.pago_via then
    v_frases := v_frases || case when n.pago_via = 'organizadora' then 'ahora se le paga a quien organiza'::text
                                 else 'ahora cada quien le paga directo a quien cobra' end;
  end if;
  if cardinality(v_frases) > 0 then
    v_texto := format('%s cambió %s: %s. Si no estás de acuerdo, puedes salir del san.',
                      public.quien_corto(v_yo), n.nombre, array_to_string(v_frases, '; '));
    for r in select distinct m.persona_id from public.miembros m
              where m.san_id = p_san and m.persona_id is not null and m.persona_id <> v_yo and m.estado in ('invitado', 'activo') loop
      perform public.aviso(r.persona_id, 'san_cambiado', v_texto, jsonb_build_object('san_id', p_san));
      v_avisados := v_avisados + 1;
    end loop;
  end if;
  return jsonb_build_object('avisados', v_avisados);
end;
$$;

-- =====================================================================
-- Permisos (crear_san y tomar_mas conservan los suyos)
-- =====================================================================
revoke all on function public.revisar_san(text, public.modalidad_san, public.frecuencia_san, smallint[], integer, integer, integer,
  numeric, boolean, public.orden_san, date, integer, smallint, date[], numeric, boolean) from public, anon, authenticated;
revoke all on function public.solo_quedan(numeric) from public, anon, authenticated;
revoke all on function public.cambiar_mis_numeros(uuid, numeric), public.editar_san(uuid, jsonb) from public, anon;
grant execute on function public.cambiar_mis_numeros(uuid, numeric), public.editar_san(uuid, jsonb) to authenticated;
