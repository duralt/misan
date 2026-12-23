-- 0.44.0 · San en dólares: una moneda por san (`DOP` = RD$, `USD` = US$), sin convertir ni sumar monedas.
-- Diseño: docs/superpowers/specs/2026-12-22-san-en-dolares-0440.md
-- Cada función redefinida es copia exacta de su última definición (se nombra la migración); solo cambia lo de la moneda.

-- =====================================================================
-- 1. La moneda del san y cómo se escribe el dinero
-- =====================================================================
alter table public.sanes add column moneda text not null default 'DOP' check (moneda in ('DOP', 'USD'));
alter table public.plantillas add column moneda text not null default 'DOP' check (moneda in ('DOP', 'USD'));

-- El único sitio de la base con el símbolo escrito. Entero, miles con coma: RD$1,500 · US$1,500
create function public.dinero(p_monto numeric, p_moneda text) returns text language sql immutable set search_path = '' as $$
  select case p_moneda when 'DOP' then 'RD$' when 'USD' then 'US$' else '' end || to_char(round(p_monto), 'FM999,999,999,990');
$$;

-- la moneda de un san, para las funciones que solo tienen su id (como san_nombre)
create function public.san_moneda(p_san uuid) returns text language sql stable security definer set search_path = '' as $$
  select s.moneda from public.sanes s where s.id = p_san;
$$;

-- «pesos» o «dólares», para los mensajes que nombran la moneda
create function public.moneda_palabra(p_moneda text) returns text language sql immutable set search_path = '' as $$
  select case p_moneda when 'USD' then 'dólares' else 'pesos' end;
$$;

revoke all on function public.dinero(numeric, text), public.san_moneda(uuid), public.moneda_palabra(text) from public, anon, authenticated;
grant execute on function public.dinero(numeric, text) to authenticated;

-- =====================================================================
-- 2. Apps sin actualizar: no conocen la moneda y pintarían «RD$» en un san en dólares
-- =====================================================================

-- Lo que dice ser quien llama (cabecera x-misan-app: la versión de la app, «panel», «encuesta», «robots»).
-- Nulo si no viene o si las cabeceras no se pueden leer.
create function public.cliente_declarado() returns text language plpgsql stable set search_path = '' as $$
begin
  return nullif(trim(nullif(current_setting('request.headers', true), '')::jsonb ->> 'x-misan-app'), '');
exception when others then
  return null;
end;
$$;

-- Para quien todavía no es del san: verdadero si puede verlo; si es en dólares y la app no se identifica, lo dice.
create function public.app_al_dia(p_moneda text) returns boolean language plpgsql stable set search_path = '' as $$
begin
  if p_moneda <> 'DOP' and public.cliente_declarado() is null then
    raise exception 'Actualiza MiSan: este san es en dólares y esta versión no los muestra bien.';
  end if;
  return true;
end;
$$;

-- PostgREST la llama antes de CADA petición (pgrst.db_pre_request), con el rol de la petición.
-- Caso normal: la cabecera viene y termina sin tocar ninguna tabla. Cualquier fallo inesperado deja pasar.
create function public.antes_de_peticion() returns void language plpgsql stable security definer set search_path = '' as $$
declare v_yo uuid; v_tel text; v_vieja boolean := false;
begin
  if public.cliente_declarado() is not null then return; end if;
  begin
    v_yo := auth.uid();
    -- sin sesión de una persona (también la llave de servicio), o sin cabeceras legibles: no hay nada que decidir
    if v_yo is not null and jsonb_typeof(nullif(current_setting('request.headers', true), '')::jsonb) = 'object' then
      v_vieja := exists (select 1 from public.miembros m join public.sanes s on s.id = m.san_id
                          where m.persona_id = v_yo and m.estado in ('activo', 'invitado') and s.moneda <> 'DOP')
              or exists (select 1 from public.sanes s where s.organizadora_id = v_yo and s.moneda <> 'DOP');
      if not v_vieja then
        -- a quien invitan a dividir un número todavía no es miembro, pero mis_divisiones ya le enseña los importes
        v_tel := public.mi_telefono();
        v_vieja := exists (select 1 from public.divisiones d join public.sanes s on s.id = d.san_id
                            where s.moneda <> 'DOP' and d.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver')
                              and (d.persona_id = v_yo or (d.persona_id is null and d.telefono = v_tel)));
      end if;
    end if;
  exception when others then
    v_vieja := false;
  end;
  if v_vieja then
    raise exception 'Actualiza MiSan: estás en un san en dólares y esta versión no los muestra bien.';
  end if;
end;
$$;

revoke all on function public.cliente_declarado(), public.app_al_dia(text) from public, anon, authenticated;
-- la ejecuta el rol de cada petición: si a uno le faltara el permiso, fallarían todas las suyas
revoke all on function public.antes_de_peticion() from public;
grant execute on function public.antes_de_peticion() to anon, authenticated, service_role;

-- =====================================================================
-- 3. Crear y editar
-- =====================================================================

drop function public.revisar_san(text, public.modalidad_san, public.frecuencia_san, smallint[], integer, integer, integer, numeric, boolean, public.orden_san,
  date, integer, smallint, date[], numeric, boolean);

-- copia de 20261223010000_editar_san.sql
create function public.revisar_san(p_nombre text, p_modalidad public.modalidad_san, p_frecuencia public.frecuencia_san,
  p_dias smallint[], p_cuota integer, p_cupo integer, p_npf integer, p_tope numeric, p_medios boolean, p_orden public.orden_san,
  p_primer date, p_tope_personas integer, p_pct smallint, p_fechas date[] default null, p_mis numeric default null,
  p_migrar boolean default false, p_moneda text default null) returns void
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
  -- sin moneda no pasa: quien llama la tiene que decir
  if p_moneda is null or p_moneda not in ('DOP', 'USD') then raise exception 'Esa moneda no está disponible.'; end if;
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

revoke all on function public.revisar_san(text, public.modalidad_san, public.frecuencia_san, smallint[], integer, integer, integer, numeric, boolean, public.orden_san,
  date, integer, smallint, date[], numeric, boolean, text) from public, anon, authenticated;

-- copia de 20261223010000_editar_san.sql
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
  v_moneda text;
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
    v_moneda := coalesce(p ->> 'moneda', 'DOP');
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
                             v_primer, v_tope_personas, v_pct, v_fechas, v_mis, v_migrar, v_moneda);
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
                            clave, organizadora_id, medios, ganancia_pct, entran_solos, tope_personas, migracion, pide_fecha, moneda)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo, v_medios, v_pct, v_entran, v_tope_personas,
          case when v_migrar then 'pendiente' end,
          v_pide and v_modalidad = 'por_numeros' and v_orden = 'sorteo_app', v_moneda)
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

-- copia de 20261223010000_editar_san.sql
create or replace function public.editar_san(p_san uuid, p jsonb) returns jsonb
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
               'tope_personas', 'ganancia_pct', 'pago_via', 'pide_fecha', 'moneda'] <> '{}'::jsonb then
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
    if p ? 'moneda' then n.moneda := p ->> 'moneda'; end if;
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
                             n.orden, n.primer_pago, n.tope_personas, n.ganancia_pct, p_moneda => n.moneda);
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

  update public.sanes set nombre = n.nombre, cuota = n.cuota, moneda = n.moneda, frecuencia = n.frecuencia, dias = n.dias, primer_pago = n.primer_pago,
         cupo = n.cupo, numeros_por_fecha = n.numeros_por_fecha, tope_por_persona = n.tope_por_persona,
         tope_personas = n.tope_personas, ganancia_pct = n.ganancia_pct, pago_via = n.pago_via, pide_fecha = n.pide_fecha,
         cupo_cambiado = n.cupo_cambiado
   where id = p_san;

  -- un solo aviso a cada quien, con todo lo que le importa
  if n.moneda <> s.moneda then
    v_frases := v_frases || format('ahora es en %s', public.moneda_palabra(n.moneda));
  end if;
  if n.cuota <> s.cuota or n.moneda <> s.moneda then
    v_frases := v_frases || format('la cuota pasó de %s a %s', public.dinero(s.cuota, s.moneda), public.dinero(n.cuota, n.moneda));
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

-- copia de 20261207150000_avisos_claros.sql
CREATE OR REPLACE FUNCTION public.cambiar_san(p_san uuid, p_nombre text DEFAULT NULL::text, p_cuota integer DEFAULT NULL::integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; v_nombre text; r record;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then raise exception 'Solo quien organiza cambia el san'; end if;
  if p_nombre is null and p_cuota is null then raise exception 'No hay nada que cambiar.'; end if;
  if p_nombre is not null then
    v_nombre := trim(p_nombre);
    if char_length(v_nombre) not between 1 and 60 then raise exception 'Ponle un nombre al san (hasta 60 letras)'; end if;
  end if;
  if p_cuota is not null then
    if s.estado <> 'formando' then raise exception 'El san ya empezó: ya no se cambia la cuota.'; end if;
    if p_cuota <= 0 then raise exception 'La cuota tiene que ser mayor que cero'; end if;
    if s.medios and (p_cuota % 2 <> 0 or (s.cupo * p_cuota) % s.numeros_por_fecha <> 0
                     or ((s.cupo * p_cuota) / s.numeros_por_fecha) % 2 <> 0) then
      raise exception 'Con medio número, lo que paga cada número tiene que ser par';
    end if;
  end if;
  update public.sanes set nombre = coalesce(v_nombre, nombre), cuota = coalesce(p_cuota, cuota) where id = p_san;
  if p_cuota is not null and p_cuota <> s.cuota then
    for r in select distinct m.persona_id from public.miembros m
              where m.san_id = p_san and m.persona_id is not null and m.persona_id <> auth.uid() loop
      perform public.aviso(r.persona_id, 'cuota_cambiada', format('%s cambió la cuota de %s a %s', public.quien_corto(auth.uid()), coalesce(v_nombre, s.nombre), public.dinero(p_cuota, s.moneda)), jsonb_build_object('san_id', p_san, 'cuota', p_cuota));
    end loop;
  end if;
end;
$function$;

-- =====================================================================
-- 4. Avisos, WhatsApp y mensajes con importes
-- =====================================================================

-- copia de 20261207150000_avisos_claros.sql
CREATE OR REPLACE FUNCTION public.anotar_pago_por(p_fecha uuid, p_miembro uuid, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  f public.fechas; s public.sanes; m public.miembros; e record; c record;
  v_org uuid; v_k numeric; v_parte numeric; v_resto integer; v_pago uuid; v_primero uuid := null;
  v_estado public.estado_pago; v_para_m public.miembros; v_id uuid;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  if not public.es_organizadora(f.san_id) then raise exception 'Solo quien organiza anota pagos por otra persona'; end if;
  select * into s from public.sanes where id = f.san_id for update;
  if s.estado <> 'activo' then raise exception 'El san todavía no está activo'; end if;
  select * into m from public.miembros where id = p_miembro and san_id = f.san_id and estado = 'activo';
  if m.id is null then raise exception 'Esa persona no está en este san'; end if;
  if not m.sin_app then raise exception 'Esa persona usa la app: su pago lo envía ella'; end if;
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  v_org := public.org_miembro(f.san_id);
  perform public.bloquear_miembros((select array_agg(x.id) from public.miembros x where x.san_id = f.san_id and x.estado = 'activo'));
  select * into e from public.estado_cuotas x where x.fecha_id = p_fecha and x.miembro_id = p_miembro;
  if e.debe is null or e.debe <= 0 then raise exception 'Esa persona no debe nada en esa fecha'; end if;
  if exists (select 1 from public.cubiertas u where u.fecha_id = p_fecha and u.deudor_miembro_id = p_miembro) then
    raise exception 'Esa cuota ya está cubierta';
  end if;
  if e.enviado + e.confirmado >= e.debe then raise exception 'Ya no le falta nada por pagar en esa fecha'; end if;
  if e.enviado + e.confirmado > 0 then raise exception 'Esa cuota ya tiene un pago enviado o confirmado'; end if;
  select sum(k.numeros) into v_k from public.cobros k where k.fecha_id = p_fecha;
  if v_k is null then raise exception 'Nadie cobra en esa fecha'; end if;
  for c in
    select case when k.via = 'directo' then k.miembro_id else v_org end as para, sum(k.numeros) as numeros
      from public.cobros k where k.fecha_id = p_fecha group by 1 order by 1
  loop
    v_parte := e.debe * c.numeros / v_k;
    if v_parte <> trunc(v_parte) then raise exception 'La cuenta no da % enteros.', public.moneda_palabra(s.moneda); end if;
    if c.para = p_miembro then continue; end if;
    select * into v_para_m from public.miembros where id = c.para;
    if exists (select 1 from public.salidas sx where sx.miembro_id = c.para and sx.estado in ('buscando', 'esperando_persona', 'por_devolver')) then
      raise exception '% está saliendo del san: espera a que se resuelva.', v_para_m.nombre;
    end if;
    -- quien organiza recibe el dinero (o también es una persona sin la app): queda confirmado en el acto
    v_estado := case when c.para = v_org or v_para_m.sin_app then 'confirmado' else 'enviado' end;
    select g.id into v_id from public.pagos g
     where g.fecha_id = p_fecha and g.de_miembro_id = p_miembro and g.para_miembro_id = c.para and g.tipo = 'cuota' and g.cubierta_id is null;
    if v_id is not null then
      update public.pagos set monto = v_parte::integer, estado = v_estado, enviado = now(), captura_path = coalesce(p_captura_path, captura_path),
             revisado_por = case when v_estado = 'confirmado' then auth.uid() end, revisado = case when v_estado = 'confirmado' then now() end,
             anotado_por = auth.uid()
       where id = v_id returning id into v_pago;
    else
      insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path, revisado_por, revisado, anotado_por)
      values (p_fecha, p_miembro, c.para, 'cuota', v_parte::integer, v_estado, p_captura_path,
              case when v_estado = 'confirmado' then auth.uid() end, case when v_estado = 'confirmado' then now() end, auth.uid())
      returning id into v_pago;
    end if;
    v_primero := coalesce(v_primero, v_pago);
    if v_estado = 'enviado' then
      perform public.aviso(v_para_m.persona_id, 'pago_enviado', format('%s anotó que %s te pagó %s · %s', public.nombre_corto((select nombre from public.miembros where id = v_org)), public.nombre_corto(m.nombre), public.dinero(v_parte::integer, s.moneda), public.cuota_en(f.id, 'cuota')), jsonb_build_object('pago_id', v_pago, 'san_id', f.san_id, 'fecha_id', f.id));
    end if;
  end loop;
  if v_primero is null then raise exception 'No hay a quién pagarle esa cuota'; end if;
  return v_primero;
end;
$function$;

-- copia de 20261207150000_avisos_claros.sql
CREATE OR REPLACE FUNCTION public.cubrir_cuota(p_fecha uuid, p_miembro uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  f public.fechas;
  s public.sanes;
  m public.miembros;
  v_org uuid := null;
  e record;
  c record;
  v_k numeric;
  v_parte numeric;
  v_cub uuid;
  v_primera uuid := null;
  v_pago uuid;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  if not public.es_organizadora(f.san_id) then raise exception 'Solo quien organiza cubre cuotas'; end if;
  perform public.bloquear_miembros((select array_agg(m2.id) from public.miembros m2 where m2.san_id = f.san_id and m2.estado = 'activo'));
  select * into s from public.sanes where id = f.san_id for update;
  if s.estado <> 'activo' then raise exception 'El san no está andando'; end if;
  if f.fecha > current_date then raise exception 'Esa fecha todavía no llega'; end if;
  select * into m from public.miembros where id = p_miembro and san_id = f.san_id and estado = 'activo';
  if m.id is null then raise exception 'Esa persona no está en este san'; end if;
  v_org := public.org_miembro(f.san_id);
  if m.id = v_org then raise exception 'No puedes cubrir tu propia cuota'; end if;
  select * into e from public.estado_cuotas x where x.fecha_id = p_fecha and x.miembro_id = p_miembro;
  if e.debe is null or e.debe <= 0 then raise exception 'Esa persona no debe nada en esa fecha'; end if;
  if e.enviado > 0 or e.confirmado > 0 then raise exception 'Esa cuota ya tiene un pago enviado o confirmado'; end if;
  if exists (select 1 from public.cubiertas u where u.fecha_id = p_fecha and u.deudor_miembro_id = p_miembro) then
    raise exception 'Esa cuota ya está cubierta';
  end if;
  select sum(k.numeros) into v_k from public.cobros k where k.fecha_id = p_fecha;
  if v_k is null then raise exception 'Nadie cobra en esa fecha'; end if;
  for c in
    select case when k.via = 'directo' then k.miembro_id else v_org end as para, sum(k.numeros) as numeros
      from public.cobros k where k.fecha_id = p_fecha
     group by 1 order by 1
  loop
    v_parte := e.debe * c.numeros / v_k;
    if v_parte <> trunc(v_parte) then raise exception 'La cuenta no da % enteros.', public.moneda_palabra(s.moneda); end if;
    if c.para = p_miembro then continue; end if;
    if exists (select 1 from public.salidas sx where sx.miembro_id = c.para and sx.estado in ('buscando', 'esperando_persona', 'por_devolver')) then
      raise exception '% está saliendo del san: espera a que se resuelva.', (select mm.nombre from public.miembros mm where mm.id = c.para);
    end if;
    insert into public.cubiertas (san_id, fecha_id, deudor_miembro_id, cubre_miembro_id, cobra_miembro_id, monto)
    values (f.san_id, p_fecha, p_miembro, v_org, c.para, v_parte::integer) returning id into v_cub;
    v_primera := coalesce(v_primera, v_cub);
    if c.para <> v_org then
      insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, cubierta_id)
      values (p_fecha, v_org, c.para, 'cuota', v_parte::integer, 'enviado', v_cub) returning id into v_pago;
      update public.cubiertas set pago_id = v_pago where id = v_cub;
      perform public.aviso((select persona_id from public.miembros where id = c.para), 'pago_enviado', format('%s te envió %s por la cuota de %s · %s', public.nombre_corto((select nombre from public.miembros where id = v_org)), public.dinero(v_parte::integer, s.moneda), public.nombre_corto(m.nombre), public.cuota_en(f.id, 'cuota')), jsonb_build_object('pago_id', v_pago, 'san_id', f.san_id, 'fecha_id', f.id));
    end if;
  end loop;
  if v_primera is null then raise exception 'Esa cuota no se puede cubrir'; end if;
  perform public.aviso(m.persona_id, 'cuota_cubierta', format('%s cubrió tu cuota (%s) · %s · ahora se la debes a esa persona', public.nombre_corto((select nombre from public.miembros where id = v_org)), public.dinero(v_parte::integer, s.moneda), public.cuota_en(f.id, 'cuota')), jsonb_build_object('cubierta_id', v_primera, 'san_id', f.san_id, 'fecha_id', f.id));
  return v_primera;
end;
$function$;

-- copia de 20261207150000_avisos_claros.sql
CREATE OR REPLACE FUNCTION public.devolver_cubierta(p_cubierta uuid, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u public.cubiertas; d public.miembros; v_pago uuid;
begin
  perform public.quien();
  select * into u from public.cubiertas where id = p_cubierta for update;
  if not found then raise exception 'Esa cuota cubierta no existe'; end if;
  select * into d from public.miembros where id = u.deudor_miembro_id;
  if d.persona_id is distinct from auth.uid() then raise exception 'Solo quien debía devuelve lo cubierto'; end if;
  if u.estado <> 'abierta' then raise exception 'Eso ya está saldado'; end if;
  if exists (select 1 from public.pagos g where g.cubierta_id = u.id and g.tipo = 'devolucion' and g.estado in ('pendiente', 'enviado', 'confirmado')) then
    raise exception 'Ya enviaste esa devolución';
  end if;
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path, cubierta_id)
  values (u.fecha_id, u.deudor_miembro_id, u.cubre_miembro_id, 'devolucion', u.monto, 'enviado', p_captura_path, u.id)
  returning id into v_pago;
  perform public.aviso((select persona_id from public.miembros where id = u.cubre_miembro_id), 'pago_enviado', format('%s te devolvió %s en %s', public.nombre_corto(d.nombre), public.dinero(u.monto, public.san_moneda(u.san_id)), public.san_nombre(u.san_id)), jsonb_build_object('pago_id', v_pago, 'san_id', u.san_id, 'fecha_id', u.fecha_id));
  return v_pago;
end;
$function$;

-- copia de 20261207200000_palabra_comision.sql
CREATE OR REPLACE FUNCTION public.enviar_ganancia(p_fecha uuid, p_captura_path text DEFAULT NULL::text)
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
  if m.rol = 'organizadora' then raise exception 'A quien organiza no se le descuenta comisión'; end if;
  if c.via = 'organizadora' then
    raise exception 'Cobras a través de quien organiza: no tienes comisión que enviar';
  end if;
  v_monto := floor((c.numeros * (s.cupo::numeric * s.cuota / s.numeros_por_fecha)) * s.ganancia_pct / 100)::integer;
  if v_monto <= 0 then raise exception 'En este san no hay comisión que enviar'; end if;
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
  perform public.aviso(s.organizadora_id, 'pago_enviado', format('%s te envió la comisión de %s · %s', public.nombre_corto(m.nombre), public.dinero(v_monto, s.moneda), public.cuota_en(p_fecha, 'ganancia')), jsonb_build_object('pago_id', v_pago, 'san_id', s.id, 'fecha_id', p_fecha));
  return v_pago;
end;
$function$;

-- «El monto pasa…» y «El monto no cuadra…» escriben el importe sin la coma de miles, igual que antes: por eso el replace

-- copia de 20261210100000_textos_pulido.sql
CREATE OR REPLACE FUNCTION public.enviar_pago(p_fecha uuid, p_para_miembro uuid, p_monto integer, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_yo uuid;
  v_san uuid;
  s public.sanes;
  m public.miembros;
  v_debe integer;
  v_ya integer;
  v_falta integer;
  v_pago uuid;
  v_estado public.estado_pago;
  v_para_persona uuid;
  cu public.cubiertas;
  v_nom text;
  v_propio boolean;
  fila record;
  v_cap text;
  v_forma text;
begin
  perform public.quien();
  v_yo := public.pagar_a(p_fecha, p_para_miembro);
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o
                    where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  select f.san_id into v_san from public.fechas f where f.id = p_fecha;
  select u.* into cu from public.cubiertas u where u.fecha_id = p_fecha and u.deudor_miembro_id = v_yo limit 1;
  if cu.id is not null then
    select mm.nombre into v_nom from public.miembros mm where mm.id = cu.cubre_miembro_id;
    raise exception '% cubrió esa cuota: págale a esa persona.', v_nom;
  end if;
  perform public.bloquear_miembros(array[v_yo, p_para_miembro]);
  if exists (select 1 from public.salidas sx join public.fechas ff on ff.id = p_fecha
              where sx.miembro_id = p_para_miembro and sx.estado in ('buscando', 'esperando_persona', 'por_devolver')
                and p_fecha = public.fecha_de_cobro(p_para_miembro)) then
    select mm.nombre into v_nom from public.miembros mm where mm.id = p_para_miembro;
    raise exception '% está saliendo del san: espera a que se resuelva.', v_nom;
  end if;
  select * into s from public.sanes where id = v_san;
  if s.estado <> 'activo' then raise exception 'El san todavía no está activo'; end if;
  select * into m from public.miembros where id = v_yo;
  -- quien organiza paga lo suyo a una persona sin la app que él lleva: queda confirmado en el acto, sin avisos
  v_propio := m.rol = 'organizadora' and p_para_miembro <> v_yo
              and exists (select 1 from public.miembros x where x.id = p_para_miembro and x.sin_app);
  if p_monto is null or p_monto <= 0 then raise exception 'El monto tiene que ser mayor que cero'; end if;
  -- Debe sus números por la cuota, menos lo que cobra en esa fecha (cobro por número = cupo × cuota / números por fecha).
  v_debe := public.a_pesos(greatest(
    s.cuota * m.numeros
      - coalesce((select sum(c.numeros) from public.cobros c
                   where c.fecha_id = p_fecha and c.miembro_id = v_yo), 0)
        * (s.cupo * s.cuota / s.numeros_por_fecha),
    0));
  v_ya := coalesce((
    select sum(p.monto) from public.pagos p
    where p.fecha_id = p_fecha and p.de_miembro_id = v_yo and p.tipo = 'cuota'
      and p.estado in ('pendiente', 'enviado', 'confirmado') and p.para_miembro_id <> p_para_miembro and p.cubierta_id is null
  ), 0);
  v_falta := v_debe - v_ya;
  if v_falta <= 0 then raise exception 'Ya no te falta nada por pagar en esa fecha'; end if;
  if p_monto > v_falta then
    raise exception 'El monto pasa lo que te falta por pagar (%)', replace(public.dinero(v_falta, s.moneda), ',', '');
  end if;
  -- el monto y el destino salen de la misma liquidación que mis_pagos_de_fecha: ni de más, ni de menos, ni a otra persona
  select q.* into fila from public.cuotas_por_pagar(p_fecha, v_yo) q where q.para_miembro_id = p_para_miembro;
  if fila.para_miembro_id is null then raise exception 'A esa persona no le toca cobrar en esa fecha'; end if;
  if p_monto <> fila.monto then
    raise exception 'El monto no cuadra: a % le tocan % de tu parte.', fila.para_nombre, replace(public.dinero(fila.monto, s.moneda), ',', '');
  end if;
  select p.id, p.estado, p.captura_path into v_pago, v_estado, v_cap from public.pagos p
   where p.fecha_id = p_fecha and p.de_miembro_id = v_yo and p.para_miembro_id = p_para_miembro
     and p.tipo = 'cuota' and p.cubierta_id is null;
  select pm.forma_de_cobro into v_forma from public.miembros pm where pm.id = p_para_miembro;
  if v_forma = 'transferencia' and not v_propio and coalesce(p_captura_path, v_cap) is null then
    raise exception 'Adjunta el comprobante de la transferencia';
  end if;
  if v_pago is not null then
    if v_estado = 'confirmado' then raise exception 'Ese pago ya está confirmado'; end if;
    update public.pagos
       set monto = p_monto, estado = case when v_propio then 'confirmado'::public.estado_pago else 'enviado' end, enviado = clock_timestamp(),
           captura_path = coalesce(p_captura_path, captura_path),
           revisado_por = case when v_propio then auth.uid() end, revisado = case when v_propio then now() end
     where id = v_pago;
  else
    insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path, revisado_por, revisado)
    values (p_fecha, v_yo, p_para_miembro, 'cuota', p_monto, case when v_propio then 'confirmado'::public.estado_pago else 'enviado' end, p_captura_path,
            case when v_propio then auth.uid() end, case when v_propio then now() end)
    returning id into v_pago;
  end if;
  if v_propio then
    perform public.evaluar_pagos_san(v_san);
    return v_pago;
  end if;
  select pe.persona_id into v_para_persona from public.miembros pe where pe.id = p_para_miembro;
  perform public.aviso(v_para_persona, 'pago_enviado', format('%s te envió %s · %s%s', public.nombre_corto(m.nombre), public.dinero(p_monto, s.moneda), public.cuota_en(p_fecha, 'cuota'), case when p_captura_path is null then ' · sin comprobante' else '' end), jsonb_build_object('pago_id', v_pago, 'san_id', v_san, 'fecha_id', p_fecha));
  return v_pago;
end;
$function$;

-- copia de 20261207150000_avisos_claros.sql
CREATE OR REPLACE FUNCTION public.pagar_devolucion(p_salida uuid, p_monto integer, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  x public.salidas;
  t public.miembros;
  l public.miembros;
  v_falta integer;
  v_pago uuid;
begin
  perform public.quien();
  perform public.bloquear_salida(p_salida);
  select * into x from public.salidas where id = p_salida for update;
  if not found then raise exception 'Esa salida no existe'; end if;
  if x.estado <> 'por_devolver' then raise exception 'Esa salida no está esperando una devolución'; end if;
  select * into t from public.miembros where id = x.toma_miembro_id;
  if t.persona_id is distinct from auth.uid() then raise exception 'Solo quien toma el número devuelve lo pagado'; end if;
  select * into l from public.miembros where id = x.miembro_id;
  if p_monto is null or p_monto <= 0 then raise exception 'El monto tiene que ser mayor que cero'; end if;
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  select c.falta into v_falta from public.cuenta_de_salida(p_salida) c;
  -- lo enviado y todavía sin revisar también cuenta para no pasarse
  v_falta := v_falta - coalesce((select sum(g.monto) from public.pagos g where g.salida_id = p_salida and g.estado = 'enviado'), 0)::integer;
  if v_falta <= 0 then raise exception 'Ya no falta devolver nada'; end if;
  if p_monto > v_falta then raise exception 'El monto pasa lo que falta devolver (%)', replace(public.dinero(v_falta, public.san_moneda(x.san_id)), ',', ''); end if;
  insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path, salida_id)
  values (public.fecha_de_cobro(l.id), t.id, l.id, 'devolucion', p_monto, 'enviado', p_captura_path, p_salida)
  returning id into v_pago;
  perform public.aviso(l.persona_id, 'pago_enviado', format('%s te devolvió %s en %s', public.nombre_corto(t.nombre), public.dinero(p_monto, public.san_moneda(x.san_id)), public.san_nombre(x.san_id)), jsonb_build_object('pago_id', v_pago, 'san_id', x.san_id, 'fecha_id', (select pg.fecha_id from public.pagos pg where pg.id = v_pago)));
  return v_pago;
end;
$function$;

-- copia de 20261209500000_division_lecturas.sql
CREATE OR REPLACE FUNCTION public.pagar_devolucion_division(p_division uuid, p_monto integer, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare d public.divisiones; v_falta integer; v_pago uuid;
begin
  perform public.quien();
  select * into d from public.divisiones where id = p_division;
  if found then perform public.bloquear_miembros(array_remove(array[d.miembro_id, d.nuevo_miembro_id], null)); end if;
  select * into d from public.divisiones where id = p_division for update;
  if not found then raise exception 'Esa división no existe'; end if;
  if d.estado <> 'por_devolver' then raise exception 'Esa división no está esperando un pago'; end if;
  if d.persona_id is distinct from auth.uid() then raise exception 'Solo quien entra por la división paga su parte'; end if;
  if p_monto is null or p_monto <= 0 then raise exception 'El monto tiene que ser mayor que cero'; end if;
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  select c.falta into v_falta from public.cuenta_de_division(p_division) c;
  v_falta := v_falta - coalesce((select sum(g.monto) from public.pagos g where g.division_id = p_division and g.estado = 'enviado'), 0)::integer;
  if v_falta <= 0 then raise exception 'Ya no falta pagar nada'; end if;
  if p_monto > v_falta then raise exception 'El monto pasa lo que falta pagar (%)', replace(public.dinero(v_falta, public.san_moneda(d.san_id)), ',', ''); end if;
  insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path, division_id)
  values (public.fecha_de_cobro(d.miembro_id), d.nuevo_miembro_id, d.miembro_id, 'devolucion', p_monto, 'enviado', p_captura_path, p_division)
  returning id into v_pago;
  perform public.aviso((select persona_id from public.miembros where id = d.miembro_id), 'pago_enviado', format('%s te envió %s por la división de tu número en %s', public.nombre_corto(d.nombre), public.dinero(p_monto, public.san_moneda(d.san_id)), public.san_nombre(d.san_id)), jsonb_build_object('pago_id', v_pago, 'san_id', d.san_id, 'division_id', p_division, 'fecha_id', (select pg.fecha_id from public.pagos pg where pg.id = v_pago)));
  return v_pago;
end;
$function$;

-- copia de 20261207180000_recordar_pago.sql
create or replace function public.recordar_pago(p_fecha uuid, p_de_miembro uuid) returns text
language plpgsql security definer set search_path = '' as $function$
declare f public.fechas; v_yo uuid; v_t uuid; v_org boolean; d record; v_persona uuid; v_san text;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select mi.id into v_yo from public.miembros mi where mi.san_id = f.san_id and mi.persona_id = auth.uid() and mi.estado = 'activo';
  v_org := public.es_organizadora(f.san_id);
  if v_yo is null and not v_org then raise exception 'Ese cobro no es tuyo'; end if;
  -- el cobro: el mío si cobro en esa fecha; si no, quien organiza usa al cobrador al que esa persona le paga
  select t.cobra into v_t from public.cuotas_trozos(p_fecha, p_de_miembro) t
   where t.cobra = v_yo or v_org order by (t.cobra = v_yo) desc, t.ord limit 1;
  if v_t is null or p_de_miembro = v_t then raise exception 'Ese cobro no es tuyo'; end if;
  select * into d from public.detalle_de_cobro(p_fecha, v_t) x where x.de_miembro_id = p_de_miembro;
  if not found then raise exception 'Ese cobro no es tuyo'; end if;
  if d.porque_no is not null then raise exception '%', d.porque_no; end if;
  perform public.usar_tope('recordatorios', 1);
  insert into public.recordatorios_pago (fecha_id, de_miembro_id, por_persona) values (p_fecha, p_de_miembro, auth.uid());
  select m.persona_id into v_persona from public.miembros m where m.id = p_de_miembro;
  if v_persona is null then return 'sin_app'; end if;
  select s.nombre into v_san from public.sanes s where s.id = f.san_id;
  perform public.aviso(v_persona, 'recordatorio',
    format('%s te recuerda tu cuota de %s · %s', public.quien_corto(auth.uid()), public.dinero(d.monto, public.san_moneda(f.san_id)), public.cuota_en(p_fecha, 'cuota')),
    jsonb_build_object('san_id', f.san_id, 'fecha_id', p_fecha));
  return 'aviso';
end $function$;

-- copia de 20261207150000_avisos_claros.sql
CREATE OR REPLACE FUNCTION public.revisar_pago(p_pago uuid, p_estado estado_pago, p_visto timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  g public.pagos;
  v_san uuid;
  v_para_persona uuid;
  v_de_persona uuid;
begin
  perform public.quien();
  if p_estado not in ('confirmado', 'rechazado', 'no_llego') then
    raise exception 'Estado de pago no válido';
  end if;
  select * into g from public.pagos where id = p_pago;
  if not found then raise exception 'Ese pago no existe'; end if;
  perform public.bloquear_miembros(array[g.de_miembro_id, g.para_miembro_id]);
  -- se vuelve a leer con las filas bloqueadas: si quien paga reenvía con otro comprobante, cambia `enviado`
  select * into g from public.pagos where id = p_pago;
  if p_visto is not null and date_trunc('milliseconds', g.enviado) is distinct from date_trunc('milliseconds', p_visto) then
    raise exception 'Ese pago cambió: míralo otra vez.';
  end if;
  select f.san_id into v_san from public.fechas f where f.id = g.fecha_id;
  -- Revisa quien recibe: el que cobra (directo) o la organizadora (cuando cobra por ella).
  select m.persona_id into v_para_persona from public.miembros m where m.id = g.para_miembro_id;
  if v_para_persona is distinct from auth.uid()
     and not (v_para_persona is null and public.es_organizadora(v_san)
              and exists (select 1 from public.miembros ms where ms.id = g.para_miembro_id and ms.sin_app)) then
    raise exception 'Solo quien recibe el pago lo puede revisar';
  end if;
  if g.estado = 'confirmado' then raise exception 'Ese pago ya está confirmado'; end if;
  update public.pagos
     set estado = p_estado, revisado_por = auth.uid(), revisado = now(),
         anotado_por = case when v_para_persona is null and exists (select 1 from public.miembros ms where ms.id = g.para_miembro_id and ms.sin_app) then auth.uid() else anotado_por end
   where id = p_pago;
  select m.persona_id into v_de_persona from public.miembros m where m.id = g.de_miembro_id;
  perform public.aviso(v_de_persona, 'pago_revisado', case p_estado when 'confirmado' then format('%s confirmó tu pago de %s · %s', public.quien_corto(auth.uid()), public.dinero(g.monto, public.san_moneda(v_san)), public.cuota_en(g.fecha_id, g.tipo::text)) when 'rechazado' then format('%s rechazó tu pago de %s · %s', public.quien_corto(auth.uid()), public.dinero(g.monto, public.san_moneda(v_san)), public.cuota_en(g.fecha_id, g.tipo::text)) else format('%s dice que no le llegó tu pago de %s · %s', public.quien_corto(auth.uid()), public.dinero(g.monto, public.san_moneda(v_san)), public.cuota_en(g.fecha_id, g.tipo::text)) end, jsonb_build_object('pago_id', p_pago, 'san_id', v_san, 'fecha_id', g.fecha_id, 'estado', p_estado));
  perform public.evaluar_pagos_san(v_san);
end;
$function$;

-- copia de 20261214190000_avisos_whatsapp.sql
create or replace function public.encolar_avisos_vispera(p_hoy date default (now() at time zone 'America/Santo_Domingo')::date) returns integer
language plpgsql security definer set search_path = '' as $$
declare r record; v_n integer := 0; v_manana date;
begin
  if p_hoy is null then raise exception 'dato_invalido'; end if;
  v_manana := p_hoy + 1;
  -- limpieza de lo que ya no sirve
  delete from public.wa_codigos where vence < now();
  delete from public.wa_entrantes where recibido < now() - interval '10 days';

  for r in
    select s.id as san_id, s.nombre as san, s.moneda, f.fecha, m.persona_id, (e.debe - a.pagado - b.cubierto)::integer as falta
      from public.fechas f
      join public.sanes s on s.id = f.san_id and s.estado = 'activo'
      join public.estado_cuotas e on e.fecha_id = f.id
      join public.miembros m on m.id = e.miembro_id and m.persona_id is not null and not m.sin_app
      cross join lateral (select coalesce(sum(pg.monto), 0) as pagado from public.pagos pg
                           where pg.fecha_id = f.id and pg.de_miembro_id = m.id and pg.tipo = 'cuota' and pg.cubierta_id is null
                             and pg.estado in ('enviado', 'confirmado')) a
      cross join lateral (select coalesce(sum(u.monto), 0) as cubierto from public.cubiertas u
                           where u.fecha_id = f.id and u.deudor_miembro_id = m.id
                             and (u.pago_id is null or exists (select 1 from public.pagos pu where pu.id = u.pago_id and pu.estado = 'confirmado'))) b
     where f.fecha = v_manana and e.debe > 0 and e.debe - a.pagado - b.cubierto > 0
       and coalesce((select aj.dia_antes from public.ajustes_avisos aj where aj.persona_id = m.persona_id), true)
     order by s.id, m.persona_id
  loop
    if public.wa_encolar(r.persona_id, r.san_id, 'recordatorio_pago',
         jsonb_build_object('fecha', public.dia_corto(r.fecha), 'monto', public.dinero(r.falta, r.moneda), 'san', r.san),
         'recordatorio_pago:' || r.persona_id || ':' || r.san_id || ':' || to_char(r.fecha, 'YYYY-MM-DD'), p_hoy) then
      v_n := v_n + 1;
    end if;
  end loop;

  for r in
    select s.id as san_id, s.nombre as san, s.moneda, f.fecha, m.persona_id, e.neto
      from public.fechas f
      join public.sanes s on s.id = f.san_id and s.estado = 'activo'
      join public.estado_cuotas e on e.fecha_id = f.id
      join public.miembros m on m.id = e.miembro_id and m.persona_id is not null and not m.sin_app
     where f.fecha = v_manana and e.neto > 0
       and coalesce((select aj.dia_antes from public.ajustes_avisos aj where aj.persona_id = m.persona_id), true)
     order by s.id, m.persona_id
  loop
    if public.wa_encolar(r.persona_id, r.san_id, 'te_toca_cobrar',
         jsonb_build_object('fecha', public.dia_corto(r.fecha), 'monto', public.dinero(r.neto, r.moneda), 'san', r.san),
         'te_toca_cobrar:' || r.persona_id || ':' || r.san_id || ':' || to_char(r.fecha, 'YYYY-MM-DD'), p_hoy) then
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end $$;

-- copia de 20261218060000_migrar_san.sql
create or replace function public.trg_wa_pago() returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_san uuid; v_san_nombre text; v_moneda text; v_org uuid; v_hoy date := public.hoy_rd();
  v_para uuid; v_de uuid; v_de_nombre text;
begin
  begin
    -- 0.40.0: lo pagado antes de MiSan (lo escribe migrar_san) no avisa a nadie
    if new.tipo <> 'cuota' or new.antes_de_misan then return new; end if;
    select f.san_id, s.nombre, s.moneda, s.organizadora_id into v_san, v_san_nombre, v_moneda, v_org
      from public.fechas f join public.sanes s on s.id = f.san_id where f.id = new.fecha_id;
    select m.persona_id, m.nombre into v_de, v_de_nombre from public.miembros m where m.id = new.de_miembro_id;

    if new.estado = 'enviado' and (tg_op = 'INSERT' or old.estado is distinct from 'enviado') then
      -- quien debe verificarlo: quien recibe el dinero; si es alguien que lleva quien organiza, quien organiza
      select coalesce(m.persona_id, case when m.sin_app then v_org end) into v_para from public.miembros m where m.id = new.para_miembro_id;
      if v_para is not null and v_para is distinct from v_de
         and coalesce((select aj.te_envian_cuota from public.ajustes_avisos aj where aj.persona_id = v_para), true) then
        perform public.wa_encolar(v_para, v_san, 'pago_avisado',
          jsonb_build_object('nombre', public.nombre_corto(v_de_nombre), 'monto', public.dinero(new.monto, v_moneda), 'san', v_san_nombre),
          'pago_avisado:' || v_para || ':' || new.id || ':' || floor(extract(epoch from coalesce(new.enviado, now())) * 1000000)::bigint, v_hoy);
      end if;
      -- y a quien organiza, si no es quien verifica ni quien paga (decisión: se entera quien recibe el dinero Y quien organiza)
      if v_para is not null and v_org is not null and v_org is distinct from v_para and v_org is distinct from v_de
         and coalesce((select aj.te_envian_cuota from public.ajustes_avisos aj where aj.persona_id = v_org), true) then
        perform public.wa_encolar(v_org, v_san, 'pago_avisado_org',
          jsonb_build_object('nombre', public.nombre_corto(v_de_nombre), 'monto', public.dinero(new.monto, v_moneda),
                             'recibe', public.nombre_corto((select m.nombre from public.miembros m where m.id = new.para_miembro_id)), 'san', v_san_nombre),
          'pago_avisado_org:' || v_org || ':' || new.id || ':' || floor(extract(epoch from coalesce(new.enviado, now())) * 1000000)::bigint, v_hoy);
      end if;
    elsif new.estado = 'confirmado' and (tg_op = 'INSERT' or old.estado is distinct from 'confirmado') then
      if v_de is not null and v_de is distinct from new.revisado_por
         and coalesce((select aj.confirman_pago from public.ajustes_avisos aj where aj.persona_id = v_de), true) then
        perform public.wa_encolar(v_de, v_san, 'pago_confirmado',
          jsonb_build_object('organiza', public.quien_corto(coalesce(new.revisado_por, v_org)), 'monto', public.dinero(new.monto, v_moneda), 'san', v_san_nombre),
          'pago_confirmado:' || v_de || ':' || new.id, v_hoy);
      end if;
    end if;
  exception when others then
    raise warning 'avisos_whatsapp: no se pudo encolar el aviso de un pago (%)', sqlstate;
  end;
  return new;
end $$;

-- «no da pesos enteros» → «no da dólares enteros» cuando toca

-- copia de 20261218060000_migrar_san.sql
create or replace function public.heredar_cuotas(p_de uuid, p_a uuid, p_parte numeric, p_total numeric) returns void
language plpgsql security definer set search_path = '' as $$
declare g public.pagos; v_parte numeric;
begin
  for g in select x.* from public.pagos x
            where x.de_miembro_id = p_de and x.tipo = 'cuota' and x.estado = 'confirmado' and x.cubierta_id is null
            for update loop
    if p_parte = p_total then
      update public.pagos set de_miembro_id = p_a, heredado = true, heredado_de = coalesce(g.heredado_de, g.de_miembro_id)
       where id = g.id;
    else
      v_parte := g.monto * p_parte / p_total;
      if v_parte <> trunc(v_parte) then raise exception 'La cuenta no da % enteros.', public.moneda_palabra((select public.san_moneda(f.san_id) from public.fechas f where f.id = g.fecha_id)); end if;
      update public.pagos set monto = monto - v_parte::integer where id = g.id;
      insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, enviado, revisado_por, revisado,
                                nota, heredado, heredado_de, antes_de_misan)
      values (g.fecha_id, p_a, g.para_miembro_id, 'cuota', v_parte::integer, 'confirmado', g.enviado, g.revisado_por, g.revisado,
              'Parte heredada al dividir', true, coalesce(g.heredado_de, g.de_miembro_id), g.antes_de_misan);
    end if;
  end loop;
end;
$$;

-- copia de 20261206130000_salidas_cuadre.sql
create or replace function public.partes_division(p_division uuid) returns table(pago_id uuid, parte integer)
language plpgsql stable security definer set search_path = '' as $$
declare d public.divisiones; k public.cobros; v numeric; g record;
begin
  select * into d from public.divisiones where id = p_division;
  select * into k from public.cobros where miembro_id = d.miembro_id and tomado_de is null;
  for g in select x.id, x.monto from public.pagos x
            where x.de_miembro_id = d.miembro_id and x.tipo = 'cuota' and x.estado = 'confirmado' and x.cubierta_id is null loop
    v := g.monto * d.numeros / k.numeros;
    if v <> trunc(v) then raise exception 'La cuenta no da % enteros.', public.moneda_palabra(public.san_moneda(d.san_id)); end if;
    pago_id := g.id; parte := v::integer; return next;
  end loop;
end;
$$;

-- copia de 20261210170000_varias_fechas.sql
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
    raise exception 'La mitad de la cuota no da % enteros', public.moneda_palabra(s.moneda);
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

-- =====================================================================
-- 5. Lecturas que devuelven la moneda, y las que ve quien todavía no es del san
-- =====================================================================

drop function public.ver_invitacion(text);

-- copia de 20261211110000_fechas_a_medida.sql
CREATE OR REPLACE FUNCTION public.ver_invitacion(p_clave text)
 RETURNS TABLE(nombre text, modalidad modalidad_san, frecuencia frecuencia_san, cuota integer, cupo integer, organizadora text, lugares_libres numeric, medios boolean, ganancia_pct smallint, ganancia_por_numero integer, orden orden_san, dias smallint[], primera_fecha date, numeros_por_fecha integer, tope_por_persona numeric, entran_solos boolean, para_nombre text, numeros numeric, personal boolean, por_salida boolean, sale_nombre text, estado estado_san, personas integer, tope_personas integer, mi_fecha date, mis_fechas date[], fechas date[], moneda text)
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
         per.mis_fechas,
         case when dato then (select array_agg(f.fecha order by f.n) from public.fechas f where f.san_id = s.id) end,
         case when public.app_al_dia(s.moneda) then case when dato then s.moneda end end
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
$function$
;

revoke all on function public.ver_invitacion(text) from public;
grant execute on function public.ver_invitacion(text) to anon, authenticated;

drop function public.divisiones_vista(uuid, uuid);

-- copia de 20261209600000_division_clave.sql
CREATE OR REPLACE FUNCTION public.divisiones_vista(p_san uuid, p_division uuid)
 RETURNS TABLE(id uuid, san_id uuid, san_nombre text, san_empezado boolean, estado text, de_miembro_id uuid, de_nombre text, para_nombre text, para_telefono text, numeros numeric, numeros_quedan numeric, cuota_a integer, cuota_b integer, llega_a integer, llega_b integer, fecha_cobro date, monto integer, devuelto integer, falta integer, acepta_persona boolean, acepta_organiza boolean, mi_papel text, puedo_responder boolean, puedo_aprobar boolean, puedo_cancelar boolean, puedo_pagar boolean, creada timestamp with time zone, resuelta timestamp with time zone, clave text, moneda text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  r record;
  v_tel text := public.mi_telefono();
  v_es_a boolean; v_es_o boolean; v_es_b boolean;
  v_kf uuid; v_k numeric; v_via text; v_ka numeric; v_kb numeric;
  v_unidad numeric; v_quedan numeric;
  v_cuota_a integer; v_cuota_b integer; v_llega_a integer; v_llega_b integer; v_fecha date;
  v_monto integer; v_dev integer; v_falta integer; v_env integer;
  v_abierta boolean;
begin
  perform public.quien();
  for r in
    select dv.id as did, dv.san_id as dsan, dv.estado as destado, dv.miembro_id as dmiembro, dv.nombre as dnombre, dv.telefono as dtel,
           dv.numeros as dnum, dv.acepta_persona as dap, dv.acepta_organiza as dao, dv.persona_id as dpersona,
           dv.creada as dcreada, dv.resuelta as dresuelta, dv.clave as dclave,
           s.nombre as snombre, s.estado as sestado, s.cuota as scuota, s.moneda as smoneda, s.cupo as scupo, s.numeros_por_fecha as snpf,
           s.ganancia_pct as spct, s.organizadora_id as sorg,
           ma.nombre as anombre, ma.numeros as anum, ma.persona_id as apersona
      from public.divisiones dv
      join public.sanes s on s.id = dv.san_id
      join public.miembros ma on ma.id = dv.miembro_id
     where (p_san is null or dv.san_id = p_san)
       and (p_division is null or dv.id = p_division)
       and (p_division is not null
            or (ma.persona_id = auth.uid() or s.organizadora_id = auth.uid() or dv.persona_id = auth.uid()
                or (dv.persona_id is null and v_tel is not null and dv.telefono = v_tel)))
       and (p_division is not null or dv.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver') or dv.resuelta >= now() - interval '7 days')
     order by dv.creada desc
  loop
    v_es_a := r.apersona = auth.uid();
    v_es_o := r.sorg = auth.uid();
    v_es_b := not v_es_a and not v_es_o and (p_division is not null or r.dpersona = auth.uid() or (r.dpersona is null and r.dtel = v_tel));
    v_abierta := r.destado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver');
    v_quedan := case when r.destado = 'aceptada' then r.anum else r.anum - r.dnum end;
    select c.fecha_id, c.numeros, c.via::text into v_kf, v_k, v_via
      from public.cobros c where c.miembro_id = r.dmiembro and c.tomado_de is null limit 1;
    v_cuota_a := (r.scuota::numeric * v_quedan)::integer;
    v_cuota_b := (r.scuota::numeric * r.dnum)::integer;
    v_llega_a := null; v_llega_b := null; v_fecha := null;
    if v_kf is not null then
      select f.fecha into v_fecha from public.fechas f where f.id = v_kf;
      v_ka := case when r.destado = 'aceptada' then v_k else v_k - r.dnum end;
      v_kb := r.dnum;
      v_unidad := ((r.scupo * r.scuota) / r.snpf)::numeric;  -- igual que estado_cuotas.bruto
      -- igual que estado_cuotas.neto: (bruto - cuota propia, sin bajar de 0) - comisión
      v_llega_a := (case when (v_ka * v_unidad)::integer > 0 then greatest((v_ka * v_unidad)::integer - v_cuota_a, 0) else 0 end)
                   - (case when v_via is distinct from 'directo' then 0 else floor(v_ka * ((r.scupo::numeric * r.scuota) / r.snpf) * r.spct / 100)::integer end);
      v_llega_b := (case when (v_kb * v_unidad)::integer > 0 then greatest((v_kb * v_unidad)::integer - v_cuota_b, 0) else 0 end)
                   - (case when v_via is distinct from 'directo' then 0 else floor(v_kb * ((r.scupo::numeric * r.scuota) / r.snpf) * r.spct / 100)::integer end);
    end if;
    v_monto := null; v_dev := null; v_falta := null; v_env := 0;
    if r.sestado <> 'formando' then
      select coalesce(sum(g.monto), 0)::integer into v_dev from public.pagos g where g.division_id = r.did and g.estado = 'confirmado';
      select coalesce(sum(g.monto), 0)::integer into v_env from public.pagos g where g.division_id = r.did and g.estado = 'enviado';
      if r.destado = 'aceptada' then
        v_monto := v_dev; v_falta := 0;
      elsif v_abierta then
        begin
          select coalesce(sum(p.parte), 0)::integer into v_monto from public.partes_division(r.did) p;
          v_falta := greatest(v_monto - v_dev, 0);
        exception when others then
          v_monto := null; v_dev := null; v_falta := null;   -- la cuenta no da pesos enteros: se vería al aprobar
        end;
      else
        v_dev := null;
      end if;
    end if;
    id := r.did; san_id := r.dsan; san_nombre := r.snombre; san_empezado := r.sestado <> 'formando'; estado := r.destado;
    de_miembro_id := case when v_es_b then null else r.dmiembro end;
    de_nombre := public.nombre_corto(r.anombre);
    para_nombre := case when v_es_b then null else public.nombre_corto(r.dnombre) end;
    para_telefono := case when v_es_b then null else r.dtel end;
    numeros := r.dnum;
    numeros_quedan := case when v_es_b then null else v_quedan end;
    cuota_a := case when v_es_b then null else v_cuota_a end;
    cuota_b := v_cuota_b;
    llega_a := case when v_es_b then null else v_llega_a end;
    llega_b := v_llega_b;
    fecha_cobro := v_fecha;
    monto := v_monto; devuelto := v_dev; falta := v_falta;
    acepta_persona := r.dap; acepta_organiza := r.dao;
    mi_papel := case when v_es_a then 'divido' when v_es_b then 'me_invitan' else 'organizo' end;
    puedo_responder := v_es_b and r.destado = 'esperando' and r.dap is null
                       and ((p_division is null and r.dtel is not distinct from v_tel) or (p_division is not null and (r.dpersona is null or r.dpersona = auth.uid())));
    puedo_aprobar := v_es_o and r.destado in ('esperando', 'aceptada_por_persona') and r.dao is null;
    puedo_cancelar := v_es_a and r.destado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver') and coalesce(v_dev, 0) = 0;
    puedo_pagar := v_es_b and r.destado = 'por_devolver' and r.dpersona = auth.uid() and coalesce(v_falta, 0) - v_env > 0;
    creada := r.dcreada; resuelta := r.dresuelta;
    clave := case when v_es_b then null else r.dclave end;
    moneda := r.smoneda;
    return next;
  end loop;
end;
$function$;

revoke all on function public.divisiones_vista(uuid, uuid) from public, anon, authenticated;

drop function public.mis_divisiones(uuid);

-- copia de 20261209600000_division_clave.sql
create function public.mis_divisiones(p_san uuid default null)
returns table (id uuid, san_id uuid, san_nombre text, san_empezado boolean, estado text,
  de_miembro_id uuid, de_nombre text, para_nombre text, para_telefono text,
  numeros numeric, numeros_quedan numeric, cuota_a integer, cuota_b integer, llega_a integer, llega_b integer,
  fecha_cobro date, monto integer, devuelto integer, falta integer,
  acepta_persona boolean, acepta_organiza boolean, mi_papel text,
  puedo_responder boolean, puedo_aprobar boolean, puedo_cancelar boolean, puedo_pagar boolean,
  creada timestamptz, resuelta timestamptz, clave text, moneda text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  return query select * from public.divisiones_vista(p_san, null);
end;
$$;

revoke all on function public.mis_divisiones(uuid) from public, anon;
grant execute on function public.mis_divisiones(uuid) to authenticated;

drop function public.ver_division(text);

-- copia de 20261210110000_division_clave_guiones.sql
CREATE OR REPLACE FUNCTION public.ver_division(p_clave text)
 RETURNS TABLE(id uuid, san_id uuid, san_nombre text, san_empezado boolean, estado text, de_miembro_id uuid, de_nombre text, para_nombre text, para_telefono text, numeros numeric, numeros_quedan numeric, cuota_a integer, cuota_b integer, llega_a integer, llega_b integer, fecha_cobro date, monto integer, devuelto integer, falta integer, acepta_persona boolean, acepta_organiza boolean, mi_papel text, puedo_responder boolean, puedo_aprobar boolean, puedo_cancelar boolean, puedo_pagar boolean, creada timestamp with time zone, resuelta timestamp with time zone, clave text, moneda text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid;
begin
  perform public.quien();
  select x.id into v_id from public.divisiones x where public.normalizar_clave(x.clave) = public.normalizar_clave(p_clave) and public.normalizar_clave(p_clave) <> '';
  if v_id is null then return; end if;
  perform public.app_al_dia((select public.san_moneda(x.san_id) from public.divisiones x where x.id = v_id));
  return query select * from public.divisiones_vista(null, v_id);
end;
$function$;

revoke all on function public.ver_division(text) from public, anon;
grant execute on function public.ver_division(text) to authenticated;

-- copia de 20261223020000_solo_queda.sql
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
  perform public.app_al_dia(s.moneda);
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

-- copia de 20261214180000_back_office.sql
create or replace function public.admin_sanes(p_buscar text default '', p_estado text default null, p_limite integer default 30, p_desde integer default 0) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_b text := left(lower(trim(coalesce(p_buscar, ''))), 80); v_e text := nullif(trim(coalesce(p_estado, '')), '');
        v_l int := greatest(1, least(coalesce(p_limite, 30), 200)); v_d int := greatest(0, coalesce(p_desde, 0)); v jsonb;
begin
  perform public.admin_exigir('personas', 1::smallint);
  with base as (
    select s.id, s.nombre, s.estado::text as estado, s.cuota, s.moneda, s.creado, trim(po.nombre || ' ' || po.apellido) as organiza
      from public.sanes s join public.personas po on po.id = s.organizadora_id
     where (v_b = '' or position(v_b in lower(s.nombre || ' ' || trim(po.nombre || ' ' || po.apellido))) > 0)
       and (v_e is null or s.estado::text = v_e)
  )
  select jsonb_build_object(
    'total', (select count(*) from base),
    'filas', coalesce((select jsonb_agg(jsonb_build_object(
        'id', b.id, 'nombre', b.nombre, 'estado', b.estado, 'organiza', b.organiza,
        'miembros', (select count(*) from public.miembros m where m.san_id = b.id and m.estado in ('activo', 'invitado')),
        'cuota', b.cuota::numeric,
        'moneda', b.moneda,
        'proxima_fecha', (select min(f.fecha) from public.fechas f where f.san_id = b.id and not f.entregada and f.fecha >= public.hoy_rd()),
        'plus', exists (select 1 from public.planes_plus pl where pl.san_id = b.id and pl.activo and (pl.hasta is null or pl.hasta >= public.hoy_rd()))
      ) order by b.creado desc, b.id)
      from (select * from base order by creado desc, id limit v_l offset v_d) b), '[]'::jsonb)
  ) into v;
  return v;
end $$;

-- copia de 20261219010000_panel_pulido.sql
create or replace function public.admin_san(p_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v jsonb;
begin
  perform public.admin_exigir('personas', 1::smallint);
  select jsonb_build_object(
    'id', s.id, 'nombre', s.nombre, 'estado', s.estado,
    'organiza', jsonb_build_object('id', po.id, 'nombre', nullif(trim(po.nombre || ' ' || po.apellido), '')),
    'cuota', s.cuota::numeric,
    'moneda', s.moneda,
    'miembros', coalesce((select jsonb_agg(jsonb_build_object('nombre', m.nombre, 'numeros', m.numeros, 'persona_id', m.persona_id) order by m.nombre, m.id)
                            from public.miembros m where m.san_id = s.id and m.estado in ('activo', 'invitado')), '[]'::jsonb),
    'fechas', coalesce((select jsonb_agg(jsonb_build_object('n', f.n, 'fecha', f.fecha, 'entregada', f.entregada,
                          'pagos', jsonb_build_object(
                            'confirmados', (select count(*) from public.pagos pa where pa.fecha_id = f.id and pa.estado = 'confirmado'),
                            'esperando', (select count(*) from public.pagos pa where pa.fecha_id = f.id and pa.estado = 'enviado'),
                            'pendientes', (select count(*) from public.pagos pa where pa.fecha_id = f.id and pa.estado = 'pendiente'))) order by f.n)
                          from public.fechas f where f.san_id = s.id), '[]'::jsonb),
    'plus', jsonb_build_object(
      'activo', exists (select 1 from public.planes_plus pl where pl.san_id = s.id and pl.activo and (pl.hasta is null or pl.hasta >= public.hoy_rd())),
      'hasta', (select pl.hasta from public.planes_plus pl where pl.san_id = s.id)))
    into v
    from public.sanes s join public.personas po on po.id = s.organizadora_id
   where s.id = p_id;
  if v is null then raise exception 'no_encontrado'; end if;
  perform public.admin_anotar('ver_san', 'personas', p_id::text, null);
  return v;
end $$;

-- =====================================================================
-- 6. Fuera `rd`, y a encender la función de antes de cada petición
-- =====================================================================
drop function public.rd(integer);
drop function public.rd(numeric);

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'authenticator') then
    alter role authenticator set pgrst.db_pre_request = 'public.antes_de_peticion';
  end if;
end $$;
notify pgrst, 'reload config';
