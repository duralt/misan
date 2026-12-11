-- DB46 (2/2): sanes con fechas a la medida (solo a mano). crear_san las guarda al nacer; armar_san, calcular_fechas, sorteo y cambiar_orden las respetan;
-- ver_invitacion devuelve la lista de fechas. Los sanes semanal, quincenal y mensual no cambian.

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
  exception when others then
    raise exception 'Revisa los datos del san';
  end;
  if v_nombre is null or char_length(v_nombre) not between 1 and 60 then
    raise exception 'Ponle un nombre al san (hasta 60 letras)';
  end if;
  if v_modalidad is null or v_frecuencia is null then raise exception 'Revisa los datos del san'; end if;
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
    if v_fechas[1] < public.hoy_rd() then raise exception 'La primera fecha ya pasó.'; end if;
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
                            clave, organizadora_id, medios, ganancia_pct, entran_solos, tope_personas)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo, v_medios, v_pct, v_entran, v_tope_personas)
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
$function$
;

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
    if (select (x ->> 'fecha')::date from jsonb_array_elements(p_fechas) x order by (x ->> 'n')::int limit 1) < public.hoy_rd() then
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
      raise exception '% lleva % números pero sus cobros suman %', v_nombre, public.num_txt(v_numeros),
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
          update public.miembros_invitacion set codigo = v_cod where miembro_id = v_m;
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
$function$
;

CREATE OR REPLACE FUNCTION public.calcular_fechas(p_primer date, p_frec frecuencia_san, p_dias smallint[], p_n integer)
 RETURNS date[]
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  r date[] := '{}';
  v_dias smallint[];
  v_mes date;
  v_d smallint;
  v_c date;
  i integer;
begin
  if p_frec = 'a_medida' then raise exception 'Este san tiene las fechas a la medida: se ponen a mano.'; end if;
  if p_frec = 'semanal' then
    for i in 0 .. p_n - 1 loop
      r := r || (p_primer + 7 * i);
    end loop;
    return r;
  end if;
  select array_agg(x order by x) into v_dias
    from unnest(case when p_frec = 'mensual' then array[p_dias[1]] else p_dias end) x;
  v_mes := date_trunc('month', p_primer)::date;
  while cardinality(r) < p_n loop
    foreach v_d in array v_dias loop
      v_c := public.fecha_del_mes(extract(year from v_mes)::int, extract(month from v_mes)::int, v_d);
      if v_c >= p_primer and cardinality(r) < p_n then
        r := r || v_c;
      end if;
    end loop;
    v_mes := (v_mes + interval '1 month')::date;
  end loop;
  return r;
end;
$function$
;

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
$function$
;

CREATE OR REPLACE FUNCTION public.cambiar_orden(p_san uuid, p_orden text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; v_nuevo public.orden_san; v_max numeric;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then raise exception 'Solo quien organiza cambia el orden'; end if;
  if p_orden is null or p_orden not in ('sorteo_app', 'a_mano') then raise exception 'Ese orden no se puede elegir aquí'; end if;
  v_nuevo := p_orden::public.orden_san;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: ya no se cambia el orden.'; end if;
  if s.orden = 'rifa_cada_entrega' then raise exception 'En un san que se rifa no se cambia el orden.'; end if;
  if s.frecuencia = 'a_medida' and v_nuevo = 'sorteo_app' then raise exception 'Este san tiene las fechas a la medida: se ponen a mano.'; end if;
  if s.orden = v_nuevo then return; end if;
  -- un sorteo ya hecho deja la lista sellada: no se mezcla con otro orden
  if exists (select 1 from public.sorteos o where o.san_id = p_san) then
    raise exception 'Ya se sorteó: el orden no se puede cambiar.';
  end if;
  perform 1 from public.miembros m where m.san_id = p_san order by m.id for update;
  if v_nuevo = 'sorteo_app' then
    select max(m.numeros) into v_max from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo');
    if coalesce(v_max, 0) > s.numeros_por_fecha then
      raise exception 'Con sorteo cada persona lleva hasta %. Baja sus números o deja las fechas a mano.', public.num_txt(s.numeros_por_fecha);
    end if;
    -- como en armar_san con sorteo: a mano solo quedan los turnos pedidos; el resto lo reparte el sorteo
    perform set_config('misan.sin_anotar', 'on', true);
    delete from public.cobros c using public.fechas f where c.fecha_id = f.id and f.san_id = p_san and not c.pedido;
    update public.sanes set foto_anotada = case when foto_anotada is null then null else public.foto_lista(p_san) end where id = p_san;
    perform set_config('misan.sin_anotar', '', true);
  end if;
  update public.sanes set orden = v_nuevo where id = p_san;
end;
$function$
;

drop function public.ver_invitacion(text);
CREATE OR REPLACE FUNCTION public.ver_invitacion(p_clave text)
 RETURNS TABLE(nombre text, modalidad modalidad_san, frecuencia frecuencia_san, cuota integer, cupo integer, organizadora text, lugares_libres numeric, medios boolean, ganancia_pct smallint, ganancia_por_numero integer, orden orden_san, dias smallint[], primera_fecha date, numeros_por_fecha integer, tope_por_persona numeric, entran_solos boolean, para_nombre text, numeros numeric, personal boolean, por_salida boolean, sale_nombre text, estado estado_san, personas integer, tope_personas integer, mi_fecha date, mis_fechas date[], fechas date[])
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
         case when dato then (select array_agg(f.fecha order by f.n) from public.fechas f where f.san_id = s.id) end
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
