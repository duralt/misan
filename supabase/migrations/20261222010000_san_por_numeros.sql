-- 0.42.0 · San por números, como se hace de verdad.
-- Plan: docs/superpowers/specs/2026-12-22-san-por-numeros-0420.md («Contrato del servidor»).
-- Cada persona cobra todos sus números el mismo día; se puede pedir una fecha (sin garantía); después de la rifa se avisa
-- a cada quien su día y con quién puede cambiar; los números que sobran se ofrecen a quienes ya están.

-- =====================================================================
-- 1. Columnas
-- =====================================================================
alter table public.sanes add column pide_fecha boolean not null default false;
-- el n de la fecha que la persona prefiere (nulo: le da igual)
alter table public.miembros add column fecha_pref smallint;

create function public.dia_largo(p_fecha date) returns text language sql immutable set search_path = '' as $$
  select extract(day from p_fecha)::int || ' de ' || (array['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
    'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'])[extract(month from p_fecha)::int];
$$;

-- =====================================================================
-- 2. crear_san: "pide_fecha" (solo por números y con sorteo en la app)
-- =====================================================================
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
  if v_nombre is null or char_length(v_nombre) not between 1 and 60 then
    raise exception 'Ponle un nombre al san (hasta 60 letras)';
  end if;
  if v_modalidad is null or v_frecuencia is null then raise exception 'Revisa los datos del san'; end if;
  -- 0.40.0: un san que se migra va siempre a mano (quien organiza pone a cada quien en su fecha; nunca se rifa)
  if v_migrar and v_orden <> 'a_mano' then raise exception 'Un san que se migra lleva el orden a mano.'; end if;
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
  if v_frecuencia = 'a_medida' then
    if v_orden = 'rifa_cada_entrega' then raise exception 'Este san tiene las fechas a la medida: se ponen a mano.'; end if;
    v_orden := 'a_mano';
    if coalesce(cardinality(v_fechas), 0) <> v_cupo / v_npf then
      raise exception 'Con % números y % por fecha hacen falta % fechas.', v_cupo, v_npf, v_cupo / v_npf;
    end if;
    -- 0.40.0: un san que se migra ya empezó: su primera fecha puede haber pasado
    if v_fechas[1] < public.hoy_rd() and not v_migrar then raise exception 'La primera fecha ya pasó.'; end if;
    if exists (select 1 from generate_subscripts(v_fechas, 1) i where i > 1 and v_fechas[i] <= v_fechas[i - 1]) then
      raise exception 'Las fechas tienen que ir en orden y sin repetirse.';
    end if;
    v_primer := v_fechas[1];
    v_dias := array[1]::smallint[];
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

-- =====================================================================
-- 3 y 4. ¿Caben los grupos?
-- =====================================================================
-- ¿Caben esos grupos enteros en esas capacidades? Vuelta atrás exacta, de mayor a menor. Si pasa de 20000 pasos dice que sí
-- (no bloquea).
create function public.cabe(p_nums numeric[], p_caps numeric[]) returns boolean
language plpgsql immutable set search_path = '' as $$
declare
  v_it numeric[];
  v_cap numeric[] := coalesce(p_caps, '{}');
  v_en integer[];
  v_n integer;
  v_m integer;
  i integer := 1;
  j integer;
  d integer;
  v_pasos integer := 0;
  v_puesto boolean;
begin
  select array_agg(x order by x desc) into v_it from unnest(p_nums) x where x > 0;
  v_n := coalesce(cardinality(v_it), 0);
  v_m := cardinality(v_cap);
  if v_n = 0 then return true; end if;
  -- ni sumando cabe (contando solo las fechas donde entra al menos el grupo más chico)
  if (select sum(x) from unnest(v_it) x) > (select coalesce(sum(x), 0) from unnest(v_cap) x where x >= v_it[v_n]) then
    return false;
  end if;
  v_en := array_fill(0, array[v_n]);
  while i >= 1 and i <= v_n loop
    v_pasos := v_pasos + 1;
    if v_pasos > 20000 then return true; end if;
    d := v_en[i];
    if d <> 0 then v_cap[d] := v_cap[d] + v_it[i]; end if;
    v_puesto := false;
    for j in d + 1 .. v_m loop
      -- dos fechas con el mismo espacio libre son lo mismo: solo se prueba la primera
      if v_cap[j] >= v_it[i] and not coalesce(v_cap[j] = any (v_cap[1:j - 1]), false) then
        v_cap[j] := v_cap[j] - v_it[i];
        v_en[i] := j;
        v_puesto := true;
        exit;
      end if;
    end loop;
    if v_puesto then
      i := i + 1;
    else
      v_en[i] := 0;
      i := i - 1;
    end if;
  end loop;
  return i > v_n;
end;
$$;

-- ¿Cabe en este san un grupo más de p_extra números, junto a los de quienes ya están?
create function public.cabe_en_san(p_san uuid, p_extra numeric, p_sin_miembro uuid default null) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare s public.sanes; v_caps numeric[]; v_nums numeric[];
begin
  select * into s from public.sanes where id = p_san;
  if not found or s.modalidad <> 'por_numeros' or s.orden <> 'sorteo_app' or s.frecuencia = 'a_medida' then return true; end if;
  select array_agg(s.numeros_por_fecha - coalesce((select sum(c.numeros) from public.cobros c join public.miembros m on m.id = c.miembro_id
                     where c.fecha_id = f.id and c.pedido and m.estado in ('invitado', 'activo')), 0) order by f.n)
    into v_caps from public.fechas f where f.san_id = p_san;
  if v_caps is null then
    v_caps := array_fill(s.numeros_por_fecha::numeric, array[s.cupo / s.numeros_por_fecha]);
  end if;
  select coalesce(array_agg(m.numeros), '{}') into v_nums from public.miembros m
   where m.san_id = p_san and m.estado in ('invitado', 'activo') and m.id is distinct from p_sin_miembro
     and not exists (select 1 from public.cobros c where c.miembro_id = m.id and c.pedido);
  if public.cabe(case when coalesce(p_extra, 0) > 0 then v_nums || p_extra else v_nums end, v_caps) then return true; end if;
  -- si los demás ya no cuadraban sin este grupo, no es culpa de quien entra: no se le bloquea
  return not public.cabe(v_nums, v_caps);
end;
$$;

-- =====================================================================
-- 5. unirse_con_clave: quien entra no puede dejar el san sin cuadrar
-- =====================================================================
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

-- =====================================================================
-- 6 y 7. Preguntar y decir la fecha preferida
-- =====================================================================
create function public.fechas_para_pedir(p_clave text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  s public.sanes;
  v_pide boolean;
  v_libres numeric;
  v_max numeric;
  v_q numeric;
  v_opciones jsonb;
  v_fechas jsonb := '[]'::jsonb;
  v_dias date[];
begin
  -- la clave del san o un código personal, como ver_invitacion
  select x.* into s from public.sanes x
   where x.estado = 'formando'
     and (x.clave = upper(trim(coalesce(p_clave, '')))
          or exists (select 1 from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id
                      where c.codigo = trim(coalesce(p_clave, '')) and m.san_id = x.id and (m.estado = 'invitado' or m.sin_app)));
  if not found then return null; end if;
  v_pide := s.pide_fecha and s.orden = 'sorteo_app' and s.modalidad = 'por_numeros';
  v_libres := greatest(s.cupo - public.numeros_ocupados(s.id), 0);
  if s.modalidad = 'por_numeros' and s.orden = 'sorteo_app' then
    v_opciones := '[]'::jsonb;
    v_max := least(coalesce(s.tope_por_persona, s.numeros_por_fecha), v_libres, s.numeros_por_fecha);
    -- lo que puede llevar una persona: ½ (solo con medios) o enteros
    for v_q in
      select q from (select 0.5 as q where s.medios union all select g::numeric from generate_series(1, floor(v_max)::int) g) t
       where q <= v_max order by q
    loop
      if public.cabe_en_san(s.id, v_q) then v_opciones := v_opciones || to_jsonb(v_q); end if;
    end loop;
  end if;
  if v_pide then
    select array_agg(f.fecha order by f.n) into v_dias from public.fechas f where f.san_id = s.id;
    if v_dias is null then
      v_dias := public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias, s.cupo / s.numeros_por_fecha);
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('n', t.i, 'fecha', t.d, 'pedidas',
             (select count(*) from public.miembros m
               where m.san_id = s.id and m.estado in ('invitado', 'activo') and m.fecha_pref = t.i)) order by t.i), '[]'::jsonb)
      into v_fechas from unnest(v_dias) with ordinality as t(d, i);
  end if;
  return jsonb_build_object('pide_fecha', v_pide, 'libres', v_libres, 'opciones', v_opciones, 'fechas', v_fechas);
end;
$$;

create function public.decir_fecha(p_san uuid, p_n smallint default null) returns void
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); s public.sanes; v_m uuid; v_total integer;
begin
  select * into s from public.sanes where id = p_san for update;
  select m.id into v_m from public.miembros m
   where m.san_id = p_san and m.persona_id = v_yo and m.estado in ('invitado', 'activo') for update;
  if v_m is null then raise exception 'No eres miembro de este san'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó.'; end if;
  if not (s.pide_fecha and s.orden = 'sorteo_app' and s.modalidad = 'por_numeros') then
    raise exception 'Este san no pregunta la fecha.';
  end if;
  select count(*) into v_total from public.fechas f where f.san_id = p_san;
  if v_total = 0 then v_total := s.cupo / s.numeros_por_fecha; end if;
  if p_n is not null and p_n not between 1 and v_total then raise exception 'Esa fecha no es de este san.'; end if;
  update public.miembros set fecha_pref = p_n where id = v_m;
end;
$$;

-- =====================================================================
-- 8. El reparto en grupos y con fechas pedidas
-- =====================================================================
-- repartir se queda como está (los sorteos guardados se rehacen con él). En un san por números los grupos grandes van
-- primero: colocando en orden al azar, un san de 100 números y 27 personas agotaba los pasos más de la mitad de las veces.
create or replace function public.repartir_paso(p_semilla text, p_gente jsonb, p_caps jsonb, p_tope integer) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare
  c_tope constant integer := p_tope;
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
  select array_agg((x ->> 'miembro')::uuid order by (x ->> 'numeros')::numeric desc, encode(extensions.digest(p_semilla || ':' || (x ->> 'miembro'), 'sha256'), 'hex'), (x ->> 'miembro')),
         array_agg(x ->> 'nombre' order by (x ->> 'numeros')::numeric desc, encode(extensions.digest(p_semilla || ':' || (x ->> 'miembro'), 'sha256'), 'hex'), (x ->> 'miembro')),
         array_agg((x ->> 'numeros')::numeric order by (x ->> 'numeros')::numeric desc, encode(extensions.digest(p_semilla || ':' || (x ->> 'miembro'), 'sha256'), 'hex'), (x ->> 'miembro'))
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

-- Hasta 20 intentos de 10000 pasos, cada uno con una semilla derivada: el mismo presupuesto que repartir, y el resultado
-- sigue saliendo solo de la semilla y la entrada.
create function public.repartir_grupos(p_semilla text, p_gente jsonb, p_caps jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare v_r jsonb; i integer;
begin
  for i in 1 .. 20 loop
    v_r := public.repartir_paso(case when i = 1 then p_semilla else p_semilla || ':' || i end, p_gente, p_caps, 10000);
    if (v_r ->> 'ok')::boolean or not (v_r ->> 'tope_de_pasos')::boolean then return v_r; end if;
    if i = 1 and not public.cabe(
         (select array_agg((x ->> 'numeros')::numeric) from jsonb_array_elements(p_gente) x),
         (select array_agg((x ->> 'cap')::numeric order by (x ->> 'n')::int) from jsonb_array_elements(p_caps) x)) then
      return jsonb_set(v_r, '{tope_de_pasos}', 'false');  -- está probado que no cabe
    end if;
  end loop;
  return v_r;
end;
$$;

create function public.repartir_con_pedidos(p_semilla text, p_gente jsonb, p_caps jsonb) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare
  v_libre jsonb;
  v_acep jsonb := '[]'::jsonb;
  v_resto jsonb;
  v_caps jsonb;
  v_r jsonb;
  v_asig jsonb;
  v_pedidos jsonb;
  g jsonb;
  k integer;
begin
  select coalesce(jsonb_object_agg(x ->> 'n', (x ->> 'cap')::numeric), '{}'::jsonb) into v_libre from jsonb_array_elements(p_caps) x;
  -- quienes pidieron, en el orden de sha256(semilla:pide:miembro): se aceptan mientras quepan en su fecha
  for g in
    select x from jsonb_array_elements(p_gente) x where x ->> 'pide' is not null
     order by encode(extensions.digest(p_semilla || ':pide:' || (x ->> 'miembro'), 'sha256'), 'hex'), x ->> 'miembro'
  loop
    if (v_libre ->> (g ->> 'pide'))::numeric >= (g ->> 'numeros')::numeric then
      v_libre := jsonb_set(v_libre, array[g ->> 'pide'], to_jsonb((v_libre ->> (g ->> 'pide'))::numeric - (g ->> 'numeros')::numeric));
      v_acep := v_acep || jsonb_build_object('miembro', g ->> 'miembro', 'n', (g ->> 'pide')::int, 'numeros', (g ->> 'numeros')::numeric);
    end if;
  end loop;
  loop
    k := jsonb_array_length(v_acep);
    select coalesce(jsonb_agg(x), '[]'::jsonb) into v_resto from jsonb_array_elements(p_gente) x
     where not exists (select 1 from jsonb_array_elements(v_acep) a where a ->> 'miembro' = x ->> 'miembro');
    select coalesce(jsonb_agg(jsonb_set(x, '{cap}', v_libre -> (x ->> 'n'))), '[]'::jsonb) into v_caps from jsonb_array_elements(p_caps) x;
    -- si ya está claro que los demás no caben, ni se intenta: se suelta otro pedido
    if k = 0 or public.cabe(
         (select array_agg((x ->> 'numeros')::numeric) from jsonb_array_elements(v_resto) x),
         (select array_agg((x ->> 'cap')::numeric) from jsonb_array_elements(v_caps) x)) then
      v_r := public.repartir_grupos(p_semilla, v_resto, v_caps);
      exit when (v_r ->> 'ok')::boolean or k = 0;
    end if;
    g := v_acep -> (k - 1);
    v_libre := jsonb_set(v_libre, array[g ->> 'n'], to_jsonb((v_libre ->> (g ->> 'n'))::numeric + (g ->> 'numeros')::numeric));
    v_acep := v_acep - (k - 1);
  end loop;
  if not (v_r ->> 'ok')::boolean then return v_r || jsonb_build_object('pedidos', '[]'::jsonb); end if;
  select coalesce(jsonb_agg(x - 'numeros'), '[]'::jsonb) || (v_r -> 'asignacion') into v_asig from jsonb_array_elements(v_acep) x;
  -- salio: quedó en la fecha que pidió; cabian: cuántos de quienes la pidieron quedaron en ella
  with t as (
    select x ->> 'miembro' as miembro, (x ->> 'pide')::int as pidio,
           exists (select 1 from jsonb_array_elements(v_asig) a
                    where a ->> 'miembro' = x ->> 'miembro' and (a ->> 'n')::int = (x ->> 'pide')::int) as salio
      from jsonb_array_elements(p_gente) x where x ->> 'pide' is not null
  )
  select coalesce(jsonb_agg(jsonb_build_object('miembro', t.miembro, 'pidio', t.pidio, 'salio', t.salio,
           'pidieron', (select count(*) from t u where u.pidio = t.pidio),
           'cabian', (select count(*) from t u where u.pidio = t.pidio and u.salio)) order by t.miembro), '[]'::jsonb)
    into v_pedidos from t;
  return jsonb_build_object('ok', true, 'asignacion', v_asig, 'pedidos', v_pedidos);
end;
$$;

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
      select jsonb_agg(jsonb_build_object('miembro', m.id, 'nombre', m.nombre, 'numeros', m.numeros)
               || case when s.pide_fecha and s.orden = 'sorteo_app' and s.modalidad = 'por_numeros' and m.fecha_pref is not null
                       then jsonb_build_object('pide', m.fecha_pref) else '{}'::jsonb end order by m.id)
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

-- =====================================================================
-- 8, 9 y 10. El sorteo: grupos, fechas pedidas, mensaje claro y aviso a cada quien
-- =====================================================================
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
  v_pedido jsonb;
  v_num numeric;
  r record;
  v_cuando text;
  v_otros text[];
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede sortear';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede sortear'; end if;
  if s.frecuencia = 'a_medida' then raise exception 'Este san tiene las fechas a la medida: se ponen a mano.'; end if;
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
  -- 0.42.0: el san por números arma grupos (repartir_grupos). La marca queda en la entrada para poder rehacerlo igual.
  if s.modalidad = 'por_numeros' then v_ent := v_ent || '{"metodo": 2}'::jsonb; end if;
  v_hay_fechas := exists (select 1 from public.fechas f where f.san_id = p_san);
  if not v_hay_fechas then
    v_fechas := public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias, s.cupo / s.numeros_por_fecha);
    v_ent := jsonb_set(v_ent, '{fechas}', (
      select jsonb_agg(jsonb_build_object('n', t.i, 'fecha', t.d, 'cap', s.numeros_por_fecha) order by t.i)
        from unnest(v_fechas) with ordinality as t(d, i)));
  end if;
  -- la huella no cuenta quién puso el turno fijo, ni la fecha preferida (cambiarla no permite repetir el sorteo), ni el método
  v_huella := encode(extensions.digest((jsonb_set(jsonb_set(v_ent - 'metodo', '{fijos}', coalesce((
      select jsonb_agg(f - 'pedido_por' order by o) from jsonb_array_elements(v_ent -> 'fijos') with ordinality t(f, o)), '[]'::jsonb)),
      '{entran}', coalesce((
      select jsonb_agg(g - 'pide' order by o) from jsonb_array_elements(v_ent -> 'entran') with ordinality t(g, o)), '[]'::jsonb)))::text, 'sha256'), 'hex');
  select * into v_prev from public.sorteos o where o.san_id = p_san and o.fecha_id is null order by o.hecho desc limit 1;
  if found and v_prev.huella = v_huella then
    raise exception 'Este san ya se sorteó con esta lista.';
  end if;
  v_sem := encode(extensions.gen_random_bytes(16), 'hex');
  if exists (select 1 from jsonb_array_elements(v_ent -> 'entran') g where g ? 'pide') then
    v_r := public.repartir_con_pedidos(v_sem, v_ent -> 'entran', v_ent -> 'fechas');
  elsif s.modalidad = 'por_numeros' then
    v_r := public.repartir_grupos(v_sem, v_ent -> 'entran', v_ent -> 'fechas');
  else
    v_r := public.repartir(v_sem, v_ent -> 'entran', v_ent -> 'fechas');
  end if;
  if not (v_r ->> 'ok')::boolean then
    if (v_r ->> 'tope_de_pasos')::boolean then
      return jsonb_build_object('ok', false, 'tope_de_pasos', true,
        'mensaje', 'No se encontró un reparto a tiempo. Vuelve a intentarlo.');
    end if;
    select m.numeros into v_num from public.miembros m where m.id = (v_r ->> 'miembro')::uuid;
    return jsonb_build_object('ok', false, 'tope_de_pasos', false,
      'mensaje', format('No cuadra todavía: a %s le tocan %s %s juntos y no queda una fecha con ese espacio. Cámbiale la cantidad a alguien o ponle la fecha a mano.',
                        v_r ->> 'no_cabe', public.num_txt(v_num), case when v_num <= 1 then 'número' else 'números' end),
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
    v_pedido := (select x - 'miembro' from jsonb_array_elements(coalesce(v_r -> 'pedidos', '[]'::jsonb)) x
                  where x ->> 'miembro' = a ->> 'miembro');
    v_res := v_res || (jsonb_build_object('miembro', a ->> 'miembro', 'n', (a ->> 'n')::int,
      'numeros', (select m.numeros from public.miembros m where m.id = (a ->> 'miembro')::uuid))
      || coalesce(v_pedido, '{}'::jsonb));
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
  -- 0.42.0: a cada quien con fecha, un solo aviso con su día y con quién puede cambiar (el del sorteo anterior se borra)
  delete from public.notificaciones n where n.tipo = 'tu_fecha' and n.datos ->> 'san_id' = p_san::text;
  for r in
    select m.id, m.persona_id,
           array_agg(public.dia_largo(f.fecha) order by f.fecha) as dias,
           (array_agg(f.id order by f.fecha))[1] as fecha_id,
           min(f.fecha) as fecha
      from public.miembros m
      join public.cobros c on c.miembro_id = m.id
      join public.fechas f on f.id = c.fecha_id
     where m.san_id = p_san and f.san_id = p_san and m.persona_id is not null and m.estado in ('invitado', 'activo')
     group by m.id, m.persona_id
  loop
    v_cuando := case when cardinality(r.dias) = 1 then 'el ' || r.dias[1]
                     else 'el ' || array_to_string(r.dias[1:cardinality(r.dias) - 1], ', el ') || ' y el ' || r.dias[cardinality(r.dias)] end;
    -- los dos con la fecha más cercana a la mía, con quienes la regla de cambios deja cambiar
    select array_agg(format('%s (%s)', public.nombre_corto(y.nombre), public.dia_largo(y.fecha)) order by y.fecha, y.nombre)
      into v_otros
      from (select x.nombre, x.fecha from (
              select distinct on (o.id) o.nombre, g.fecha, abs(g.fecha - r.fecha) as lejos
                from public.cobros k
                join public.fechas g on g.id = k.fecha_id
                join public.miembros o on o.id = k.miembro_id
               where g.san_id = p_san and o.id <> r.id and g.id <> r.fecha_id and o.estado in ('invitado', 'activo')
                 and public.cambio_regla(r.fecha_id, r.id, g.id, o.id, null) is null
               order by o.id, abs(g.fecha - r.fecha), g.fecha) x
             order by x.lejos, x.fecha, x.nombre limit 2) y;
    perform public.aviso(r.persona_id, 'tu_fecha',
      format('Ya se hizo la rifa de %s: te toca %s. · ', s.nombre, v_cuando) ||
      case coalesce(cardinality(v_otros), 0)
        when 0 then 'Toca para ver tu fecha'
        when 1 then format('Puedes cambiar con %s, que lleva los mismos números que tú', v_otros[1])
        else format('Puedes cambiar con %s o con %s, que llevan los mismos números que tú', v_otros[1], v_otros[2]) end,
      jsonb_build_object('san_id', p_san, 'fecha_id', r.fecha_id));
  end loop;
  select count(*) into v_veces from public.sorteos o where o.san_id = p_san and o.fecha_id is null;
  return jsonb_build_object('ok', true, 'clave', v_sem, 'veces', v_veces, 'resultado', v_res);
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
  sx public.sanes;
begin
  perform public.quien();
  if not public.es_miembro(p_san) then raise exception 'No eres miembro de este san'; end if;
  select * into o from public.sorteos x where x.san_id = p_san and x.fecha_id is null order by x.hecho desc limit 1;
  if not found then raise exception 'Este san no se sorteó'; end if;
  -- 0.42.0: se rehace con el mismo método con que se sorteó
  if o.entrada ->> 'metodo' is distinct from '2' then
    v_r := public.repartir(o.semilla, o.entrada -> 'entran', o.entrada -> 'fechas');
  elsif exists (select 1 from jsonb_array_elements(o.entrada -> 'entran') g where g ? 'pide') then
    v_r := public.repartir_con_pedidos(o.semilla, o.entrada -> 'entran', o.entrada -> 'fechas');
  else
    v_r := public.repartir_grupos(o.semilla, o.entrada -> 'entran', o.entrada -> 'fechas');
  end if;
  v_reproduce := (v_r ->> 'ok')::boolean and not exists (
    select 1 from jsonb_array_elements(v_r -> 'asignacion') a
     where not exists (select 1 from jsonb_array_elements(o.resultado) g
                        where g ->> 'miembro' = a ->> 'miembro' and (g ->> 'n')::int = (a ->> 'n')::int));
  v_ahora := public.foto_lista(p_san);
  v_dif := case when o.foto is null then '[]'::jsonb else public.diff_fotos(o.foto, v_ahora) end;
  v_lista := (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(v_dif) x where x ->> 'tipo' not in ('fecha', 'pedido_por'));
  v_estado := case when o.foto is null then 'sin_datos' when jsonb_array_length(v_lista) > 0 then 'lista_cambiada'
                   when jsonb_array_length(v_dif) > 0 then 'movido' else 'igual' end;
  -- si cambió el cupo después del sorteo, el sorteo ya no vale
  select * into sx from public.sanes where id = p_san;
  if sx.cupo_cambiado is not null and sx.cupo_cambiado > o.hecho then
    v_estado := 'lista_cambiada';
    v_lista := v_lista || jsonb_build_array(jsonb_build_object('tipo', 'cupo', 'a', sx.cupo));
  end if;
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
-- 11. Mi resultado del último sorteo
-- =====================================================================
create function public.mi_sorteo(p_san uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_m uuid; o public.sorteos; e jsonb;
begin
  select m.id into v_m from public.miembros m
   where m.san_id = p_san and m.persona_id = v_yo and m.estado in ('invitado', 'activo');
  if v_m is null then return null; end if;
  select * into o from public.sorteos x where x.san_id = p_san and x.fecha_id is null order by x.hecho desc limit 1;
  if not found then return null; end if;
  select x into e from jsonb_array_elements(o.resultado) x where x ->> 'miembro' = v_m::text;
  if e is null then return null; end if;
  return jsonb_build_object(
    'n', (e ->> 'n')::int,
    'fecha', (select f.fecha from public.fechas f where f.san_id = p_san and f.n = (e ->> 'n')::int),
    'numeros', (e ->> 'numeros')::numeric,
    'pidio_fecha', (select f.fecha from public.fechas f where f.san_id = p_san and f.n = (e ->> 'pidio')::int),
    'salio', (e ->> 'salio')::boolean,
    'pidieron', (e ->> 'pidieron')::int,
    'cabian', (e ->> 'cabian')::int);
end;
$$;

-- =====================================================================
-- 12. Los números que sobran
-- =====================================================================
create function public.ofrecer_libres(p_san uuid) returns integer
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); s public.sanes; v_libres numeric; v_n integer := 0; v_texto text; r record;
begin
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then raise exception 'Solo quien organiza ofrece los números libres'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó.'; end if;
  v_libres := s.cupo - public.numeros_ocupados(p_san);
  if v_libres <= 0 then raise exception 'No quedan números libres.'; end if;
  v_texto := case when v_libres <= 1
    then format('Queda %s número libre en %s. · ¿Lo quieres? Toca para tomar más', public.num_txt(v_libres), s.nombre)
    else format('Quedan %s números libres en %s. · ¿Los quieres? Toca para tomar más', public.num_txt(v_libres), s.nombre) end;
  delete from public.notificaciones n where n.tipo = 'numeros_libres' and n.datos ->> 'san_id' = p_san::text;
  for r in select m.persona_id from public.miembros m
            where m.san_id = p_san and m.estado = 'activo' and m.persona_id is not null and m.persona_id <> v_yo
  loop
    perform public.aviso(r.persona_id, 'numeros_libres', v_texto, jsonb_build_object('san_id', p_san, 'libres', v_libres));
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

create function public.tomar_mas(p_san uuid, p_numeros numeric) returns void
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
  if p_numeros > v_libres then raise exception 'Solo quedan % números', public.num_txt(v_libres); end if;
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
-- Permisos
-- =====================================================================
revoke all on function public.cabe(numeric[], numeric[]), public.cabe_en_san(uuid, numeric, uuid),
  public.repartir_paso(text, jsonb, jsonb, integer), public.repartir_grupos(text, jsonb, jsonb),
  public.repartir_con_pedidos(text, jsonb, jsonb)
  from public, anon, authenticated;
revoke all on function public.dia_largo(date), public.decir_fecha(uuid, smallint), public.mi_sorteo(uuid),
  public.ofrecer_libres(uuid), public.tomar_mas(uuid, numeric)
  from public, anon;
grant execute on function public.dia_largo(date), public.decir_fecha(uuid, smallint), public.mi_sorteo(uuid),
  public.ofrecer_libres(uuid), public.tomar_mas(uuid, numeric)
  to authenticated;
revoke all on function public.fechas_para_pedir(text) from public;
grant execute on function public.fechas_para_pedir(text) to anon, authenticated;
