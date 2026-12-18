-- 0.40.0 · Migrar un san que ya empezó (en libreta, Excel o WhatsApp).
-- Diseño: docs/superpowers/specs/2026-12-18-0400-migrar-san-design.md · Plan: docs/superpowers/plans/2026-12-18-0400-migrar-san.md (Task 1).
-- El san nace «por migrar» (crear_san con "migrar": true, siempre a mano) y, mientras se forma, acepta fechas que ya pasaron.
-- migrar_san lo empieza con las reglas de siempre y deja lo de antes como pasó: entregas hechas y cuotas y comisión
-- «pagadas antes de MiSan» (confirmadas), salvo las cuotas que quien organiza marca como debidas, que quedan como atrasos
-- normales. Lo de antes no avisa a nadie. Un san normal no cambia en nada.

-- =====================================================================
-- 1. Columnas
-- =====================================================================
-- migracion: nulo en un san normal; 'pendiente' desde que se crea por «Migrar un san»; 'hecha' cuando ya se migró.
-- migrado_hasta: la última entrega que ya se había hecho fuera de la app (solo en un san migrado).
alter table public.sanes
  add column migracion text check (migracion in ('pendiente', 'hecha')),
  add column migrado_hasta smallint check (migrado_hasta > 0);
alter table public.sanes add constraint sanes_migrado_hasta_con_migracion
  check (coalesce(migracion = 'hecha', false) = (migrado_hasta is not null));

-- antes_de_misan: cuota o comisión pagada antes de pasar el san a MiSan. Queda confirmada para siempre: no pide comprobante,
-- no está por confirmar y no se puede rechazar.
alter table public.pagos add column antes_de_misan boolean not null default false;
alter table public.pagos add constraint pagos_antes_de_misan_check
  check (not antes_de_misan or (estado = 'confirmado' and tipo in ('cuota', 'ganancia')));

-- =====================================================================
-- 2. crear_san: "migrar": true deja el san por migrar (orden a mano; la primera fecha puede haber pasado)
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
                            clave, organizadora_id, medios, ganancia_pct, entran_solos, tope_personas, migracion)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo, v_medios, v_pct, v_entran, v_tope_personas,
          case when v_migrar then 'pendiente' end)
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
-- 3. armar_san: en un san por migrar no se exige que la primera fecha esté por llegar
-- =====================================================================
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

-- =====================================================================
-- 4. «Empezar el san»: las reglas y el efecto pasan a una pieza interna que comparten activar_san y migrar_san
-- =====================================================================
-- Quien la llama ya comprobó que es quien organiza y tiene el san bloqueado. Nadie la llama desde fuera.
create function public.activar_san_interno(p_san uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; o public.sorteos; v_sin text; v_n_sin int;
begin
  select * into s from public.sanes where id = p_san for update;
  if not found then raise exception 'Ese san no existe'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado = 'invitado') then
    raise exception 'Falta gente por responder la invitación';
  end if;
  if (select count(*) from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo')) < 2 then
    raise exception 'El san necesita al menos 2 personas.';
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
      if s.cupo_cambiado is not null and o.hecho < s.cupo_cambiado then
        raise exception 'Falta sortear: cambió el número de lugares después del último sorteo.';
      end if;
      if o.foto is not null and exists (
        select 1 from jsonb_array_elements(public.diff_fotos(o.foto, public.foto_lista(p_san))) x where x ->> 'tipo' not in ('fecha', 'pedido_por')
      ) then
        raise exception 'Falta sortear: la lista cambió después del último sorteo.';
      end if;
    end if;
    if s.orden = 'a_mano' then
      select string_agg(x.nombre, ', ' order by x.nombre), count(*) into v_sin, v_n_sin from (
        select m.nombre from public.miembros m
         where m.san_id = p_san and m.estado = 'activo'
           and not exists (select 1 from public.cobros k where k.miembro_id = m.id)) x;
      if v_n_sin = 1 then
        raise exception 'Falta una fecha por poner: % no tiene fecha de cobro.', v_sin;
      elsif v_n_sin > 1 then
        raise exception 'Faltan fechas por poner: % no tienen fecha de cobro.', regexp_replace(v_sin, ', ([^,]*)$', ' y \1');
      end if;
    end if;
    perform public.validar_reparto(p_san, public.reparto_guardado(p_san));
  end if;
  update public.sanes set estado = 'activo' where id = p_san;
end;
$function$;

CREATE OR REPLACE FUNCTION public.activar_san(p_san uuid)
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
  if s.migracion = 'pendiente' then raise exception 'Este san se empieza con «Migrar san».'; end if;
  perform public.activar_san_interno(p_san);
end;
$function$;

-- Un san por migrar se queda a mano.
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
  if s.migracion = 'pendiente' and v_nuevo <> 'a_mano' then raise exception 'Un san que se migra lleva el orden a mano.'; end if;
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
$function$;

-- =====================================================================
-- 5. migrar_san: la única que migra
-- =====================================================================
-- p_hasta: la última entrega que ya se hizo (de hoy o antes; al menos una tiene que quedar por hacer).
-- p_deben: [{"miembro_id": uuid, "cuotas": n}] — quien quedó debiendo n cuotas de antes: sus n fechas más recientes hasta
-- p_hasta en que le tocaba pagar (debe > 0) quedan sin pagar, como atrasos normales. El tope de cada quien son esas fechas.
-- En una sola transacción: empieza el san (las reglas de «Empezar el san»), marca entregadas las fechas 1..p_hasta y escribe
-- lo de antes como pagado, confirmado, anotado y revisado por quien organiza y marcado antes_de_misan:
--   · cuotas: lo que cada quien debía en cada fecha (estado_cuotas.debe), a quien recibe y por el monto que da la liquidación
--     de la fecha (cuotas_por_pagar, la misma de enviar_pago: cobro directo → quien cobra; por quien organiza → quien
--     organiza; la cuota de quien organiza a una persona sin la app que él lleva → a esa persona);
--   · comisión: la ganancia de cada quien cobra en esa fecha (estado_cuotas.ganancia), a quien organiza.
-- Devuelve {"hasta", "cuotas" (pagos de cuota escritos), "comisiones" (pagos de comisión escritos), "deben" (cuotas que
-- quedaron debidas)}. Una segunda llamada falla.
create function public.migrar_san(p_san uuid, p_hasta smallint, p_deben jsonb default '[]'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_yo uuid := public.quien();
  s public.sanes;
  v_org uuid;
  v_fecha date;
  v_ultima smallint;
  v_deben jsonb := coalesce(p_deben, '[]'::jsonb);
  v_ids uuid[] := '{}';
  v_cuantas integer[] := '{}';
  v_mid uuid;
  v_k integer;
  v_tope integer;
  v_nombre text;
  v_debidas integer := 0;
  v_cuotas integer := 0;
  v_comisiones integer := 0;
  d jsonb;
  r record;
  q record;
begin
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede migrar el san';
  end if;
  if s.migracion = 'hecha' then raise exception 'Este san ya se migró.'; end if;
  if s.migracion is distinct from 'pendiente' then raise exception 'Este san no se creó para migrar.'; end if;
  if s.orden <> 'a_mano' then raise exception 'Un san que se migra lleva el orden a mano.'; end if;
  -- el mismo orden de bloqueos de armar_san y aceptar_invitacion: primero el san, luego su gente
  perform 1 from public.miembros m where m.san_id = p_san order by m.id for update;

  -- 1) Las reglas de «Empezar el san», las de siempre. Si algo falla aquí o más abajo, no se guarda nada.
  perform public.activar_san_interno(p_san);

  -- 2) Hasta dónde va.
  select f.fecha into v_fecha from public.fechas f where f.san_id = p_san and f.n = p_hasta;
  if v_fecha is null then raise exception 'Esa entrega no es de este san.'; end if;
  select max(f.n) into v_ultima from public.fechas f where f.san_id = p_san;
  if p_hasta >= v_ultima then raise exception 'Tiene que quedar al menos una entrega por hacer.'; end if;
  if v_fecha > public.hoy_rd() then raise exception 'Esa fecha todavía no llega.'; end if;

  -- 3) Quién quedó debiendo.
  if jsonb_typeof(v_deben) <> 'array' then raise exception 'Revisa quién quedó debiendo.'; end if;
  for d in select x from jsonb_array_elements(v_deben) x loop
    begin
      v_mid := (d ->> 'miembro_id')::uuid;
      v_k := (d ->> 'cuotas')::integer;
    exception when others then
      raise exception 'Revisa quién quedó debiendo.';
    end;
    if v_mid is null or v_k is null or v_k < 0 or v_mid = any (v_ids) then
      raise exception 'Revisa quién quedó debiendo.';
    end if;
    select m.nombre into v_nombre from public.miembros m where m.id = v_mid and m.san_id = p_san and m.estado = 'activo';
    if not found then raise exception 'Esa persona no está en este san'; end if;
    select count(*)::integer into v_tope from public.estado_cuotas e
     where e.san_id = p_san and e.miembro_id = v_mid and e.n <= p_hasta and e.debe > 0;
    if v_k > v_tope then
      raise exception '%', case when v_tope = 0 then format('%s no debía cuotas antes.', v_nombre)
                                when v_tope = 1 then format('%s solo puede deber 1 cuota.', v_nombre)
                                else format('%s solo puede deber %s cuotas.', v_nombre, v_tope) end;
    end if;
    v_ids := v_ids || v_mid;
    v_cuantas := v_cuantas || v_k;
    v_debidas := v_debidas + v_k;
  end loop;

  -- 4) Lo de antes: cuotas pagadas (menos las más recientes de quien quedó debiendo)...
  for r in
    select z.fecha_id, z.miembro_id
      from (select e.fecha_id, e.n, e.miembro_id, e.nombre,
                   row_number() over (partition by e.miembro_id order by e.n desc) as reciente
              from public.estado_cuotas e
             where e.san_id = p_san and e.n <= p_hasta and e.debe > 0) z
      left join unnest(v_ids, v_cuantas) as k(mid, cuotas) on k.mid = z.miembro_id
     where z.reciente > coalesce(k.cuotas, 0)
     order by z.n, z.nombre collate "C", z.miembro_id
  loop
    for q in select c.para_miembro_id, c.monto from public.cuotas_por_pagar(r.fecha_id, r.miembro_id) c loop
      insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, revisado_por, revisado,
                                anotado_por, antes_de_misan)
      values (r.fecha_id, r.miembro_id, q.para_miembro_id, 'cuota', q.monto, 'confirmado', v_yo, now(), v_yo, true);
      v_cuotas := v_cuotas + 1;
    end loop;
  end loop;

  -- ...y la comisión de quien cobró, pagada a quien organiza.
  v_org := public.org_miembro(p_san);
  for r in
    select e.fecha_id, e.miembro_id, e.ganancia from public.estado_cuotas e
     where e.san_id = p_san and e.n <= p_hasta and e.ganancia > 0
     order by e.n, e.nombre collate "C", e.miembro_id
  loop
    insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, revisado_por, revisado,
                              anotado_por, antes_de_misan)
    values (r.fecha_id, r.miembro_id, v_org, 'ganancia', r.ganancia, 'confirmado', v_yo, now(), v_yo, true);
    v_comisiones := v_comisiones + 1;
  end loop;

  -- 5) Las entregas de antes quedan hechas y el san, activo y migrado. Marcar las entregas no es un cambio de la lista:
  --    no se anota en «Cambios» (movimientos_sorteo), como hacen armar_san y borrar_san con misan.sin_anotar.
  perform set_config('misan.sin_anotar', 'on', true);
  update public.fechas set entregada = true where san_id = p_san and n <= p_hasta;
  perform set_config('misan.sin_anotar', '', true);
  update public.sanes set migracion = 'hecha', migrado_hasta = p_hasta where id = p_san;
  return jsonb_build_object('hasta', p_hasta, 'cuotas', v_cuotas, 'comisiones', v_comisiones, 'deben', v_debidas);
end;
$function$;

-- =====================================================================
-- 6. Lo de antes no avisa a nadie
-- =====================================================================
-- De todo lo que avisa, notifica o encola por un pago, solo el disparador wa_pago_aviso (trg_wa_pago) salta solo al
-- escribir un pago: ignora las filas antes_de_misan. migrar_san no llama a aviso() ni a wa_encolar(). Las demás
-- funciones que avisan por un pago lo hacen al enviarlo, anotarlo o revisarlo, y no aceptan un pago ya confirmado.
create or replace function public.trg_wa_pago() returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_san uuid; v_san_nombre text; v_org uuid; v_hoy date := public.hoy_rd();
  v_para uuid; v_de uuid; v_de_nombre text;
begin
  begin
    -- 0.40.0: lo pagado antes de MiSan (lo escribe migrar_san) no avisa a nadie
    if new.tipo <> 'cuota' or new.antes_de_misan then return new; end if;
    select f.san_id, s.nombre, s.organizadora_id into v_san, v_san_nombre, v_org
      from public.fechas f join public.sanes s on s.id = f.san_id where f.id = new.fecha_id;
    select m.persona_id, m.nombre into v_de, v_de_nombre from public.miembros m where m.id = new.de_miembro_id;

    if new.estado = 'enviado' and (tg_op = 'INSERT' or old.estado is distinct from 'enviado') then
      -- quien debe verificarlo: quien recibe el dinero; si es alguien que lleva quien organiza, quien organiza
      select coalesce(m.persona_id, case when m.sin_app then v_org end) into v_para from public.miembros m where m.id = new.para_miembro_id;
      if v_para is not null and v_para is distinct from v_de
         and coalesce((select aj.te_envian_cuota from public.ajustes_avisos aj where aj.persona_id = v_para), true) then
        perform public.wa_encolar(v_para, v_san, 'pago_avisado',
          jsonb_build_object('nombre', public.nombre_corto(v_de_nombre), 'monto', public.rd(new.monto), 'san', v_san_nombre),
          'pago_avisado:' || v_para || ':' || new.id || ':' || floor(extract(epoch from coalesce(new.enviado, now())) * 1000000)::bigint, v_hoy);
      end if;
      -- y a quien organiza, si no es quien verifica ni quien paga (decisión: se entera quien recibe el dinero Y quien organiza)
      if v_para is not null and v_org is not null and v_org is distinct from v_para and v_org is distinct from v_de
         and coalesce((select aj.te_envian_cuota from public.ajustes_avisos aj where aj.persona_id = v_org), true) then
        perform public.wa_encolar(v_org, v_san, 'pago_avisado_org',
          jsonb_build_object('nombre', public.nombre_corto(v_de_nombre), 'monto', public.rd(new.monto),
                             'recibe', public.nombre_corto((select m.nombre from public.miembros m where m.id = new.para_miembro_id)), 'san', v_san_nombre),
          'pago_avisado_org:' || v_org || ':' || new.id || ':' || floor(extract(epoch from coalesce(new.enviado, now())) * 1000000)::bigint, v_hoy);
      end if;
    elsif new.estado = 'confirmado' and (tg_op = 'INSERT' or old.estado is distinct from 'confirmado') then
      if v_de is not null and v_de is distinct from new.revisado_por
         and coalesce((select aj.confirman_pago from public.ajustes_avisos aj where aj.persona_id = v_de), true) then
        perform public.wa_encolar(v_de, v_san, 'pago_confirmado',
          jsonb_build_object('organiza', public.quien_corto(coalesce(new.revisado_por, v_org)), 'monto', public.rd(new.monto), 'san', v_san_nombre),
          'pago_confirmado:' || v_de || ':' || new.id, v_hoy);
      end if;
    end if;
  exception when others then
    raise warning 'avisos_whatsapp: no se pudo encolar el aviso de un pago (%)', sqlstate;
  end;
  return new;
end $$;

-- Al heredar una parte de lo pagado (dividir un número), la parte nueva sigue siendo de antes de MiSan: tampoco avisa.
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
      if v_parte <> trunc(v_parte) then raise exception 'La cuenta no da pesos enteros.'; end if;
      update public.pagos set monto = monto - v_parte::integer where id = g.id;
      insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, enviado, revisado_por, revisado,
                                nota, heredado, heredado_de, antes_de_misan)
      values (g.fecha_id, p_a, g.para_miembro_id, 'cuota', v_parte::integer, 'confirmado', g.enviado, g.revisado_por, g.revisado,
              'Parte heredada al dividir', true, coalesce(g.heredado_de, g.de_miembro_id), g.antes_de_misan);
    end if;
  end loop;
end;
$$;

-- =====================================================================
-- 7. Permisos (activar_san, crear_san, armar_san, cambiar_orden, trg_wa_pago y heredar_cuotas conservan los suyos)
-- =====================================================================
revoke all on function public.activar_san_interno(uuid) from public, anon, authenticated, service_role, avisos_worker;
revoke all on function public.migrar_san(uuid, smallint, jsonb) from public, anon, authenticated, service_role, avisos_worker;
grant execute on function public.migrar_san(uuid, smallint, jsonb) to authenticated;
