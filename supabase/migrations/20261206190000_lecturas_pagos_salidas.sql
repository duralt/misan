-- DB13 · lecturas de pagos y salidas, y la propuesta de tomar un número por la invitación normal.

-- =====================================================================
-- 1. Cuánto le pago a cada quien en una fecha
-- =====================================================================
-- La liquidación de la fecha, en pesos enteros y siempre igual para todos (con los datos fijos de la fecha, no con lo ya pagado).
-- Es el algoritmo de la maqueta (lib/libro.dart, transferenciasDeEntrega y _transferencias):
--   neto de cada persona activa = lo que cobra en la fecha − su cuota (estado_cuotas.bruto − cuota_propia);
--   pagan quienes quedan en negativo y reciben quienes quedan en positivo; ambas listas van ordenadas por el monto (de mayor a menor)
--   y, si empatan, por nombre (comparación por código de carácter) y, si aún empatan, por id del miembro (la base no tiene el orden
--   de la lista de la maqueta);
--   en ese orden, cada quien que paga cubre al primero de los que reciben que aún no tiene completo, y pasa al siguiente.
-- Si el cobro de quien recibe es por quien organiza, el pago va a quien organiza (varias partes juntas son una sola fila); si quien
-- organiza fuera la que recibe y también la que paga esa parte, esa parte no sale: ya la tiene.
-- Devuelve MI parte de la matriz, con el estado de cada pago. La suma de monto es el debe de estado_cuotas.
create function public.mis_pagos_de_fecha(p_fecha uuid)
returns table(para_miembro_id uuid, para_nombre text, monto integer, estado text, via text, cubierta_por text)
language plpgsql stable security definer set search_path = '' as $$
declare
  f public.fechas; s public.sanes; m public.miembros;
  v_org uuid; c record; p record;
  r_cob uuid[]; r_para uuid[]; r_dir boolean[]; r_falta integer[];
  k integer := 1; v_resto integer; v_t integer;
  q_para uuid[] := '{}'; q_monto integer[] := '{}'; q_cob uuid[] := '{}'; q_dir boolean[] := '{}';
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select mi.* into m from public.miembros mi where mi.san_id = f.san_id and mi.persona_id = auth.uid() and mi.estado = 'activo';
  if not found then raise exception 'No eres miembro de este san'; end if;
  select * into s from public.sanes where id = f.san_id;
  select mm.id into v_org from public.miembros mm where mm.san_id = s.id and mm.persona_id = s.organizadora_id;
  select array_agg(z.mid order by z.pos), array_agg(z.para order by z.pos), array_agg(z.dir order by z.pos), array_agg(z.neto order by z.pos)
    into r_cob, r_para, r_dir, r_falta
    from (select e.miembro_id as mid,
                 case when coalesce(v.v_via, 'directo') = 'directo' then e.miembro_id else v_org end as para,
                 coalesce(v.v_via, 'directo') = 'directo' as dir,
                 e.bruto - e.cuota_propia as neto,
                 row_number() over (order by e.bruto - e.cuota_propia desc, e.nombre collate "C", e.miembro_id) as pos
            from public.estado_cuotas e
            left join lateral (select min(k2.via::text) as v_via from public.cobros k2
                                where k2.fecha_id = p_fecha and k2.miembro_id = e.miembro_id) v on true
           where e.fecha_id = p_fecha and e.bruto - e.cuota_propia > 0) z;
  if r_cob is null then return; end if;
  for p in
    select e.miembro_id as pid, e.cuota_propia - e.bruto as deuda
      from public.estado_cuotas e
     where e.fecha_id = p_fecha and e.cuota_propia - e.bruto > 0
     order by e.cuota_propia - e.bruto desc, e.nombre collate "C", e.miembro_id
  loop
    v_resto := p.deuda;
    while v_resto > 0 and k <= cardinality(r_cob) loop
      v_t := least(v_resto, r_falta[k]);
      if p.pid = m.id then
        q_para := q_para || r_para[k]; q_monto := q_monto || v_t; q_cob := q_cob || r_cob[k]; q_dir := q_dir || r_dir[k];
      end if;
      v_resto := v_resto - v_t;
      r_falta[k] := r_falta[k] - v_t;
      if r_falta[k] = 0 then k := k + 1; end if;
    end loop;
  end loop;
  for c in
    select u.a_para as para, sum(u.a_monto)::integer as total, array_agg(u.a_cob) as cobradores, bool_or(u.a_dir) as dir
      from unnest(q_para, q_monto, q_cob, q_dir) with ordinality as u(a_para, a_monto, a_cob, a_dir, ord)
     where u.a_para <> m.id
     group by u.a_para
     order by min(u.ord)
  loop
    return query
      select c.para, pm.nombre, c.total,
             coalesce((select g.estado::text from public.pagos g
                        where g.fecha_id = p_fecha and g.de_miembro_id = m.id and g.para_miembro_id = c.para
                          and g.tipo = 'cuota' and g.cubierta_id is null
                        order by g.enviado desc nulls last limit 1), 'pendiente'),
             case when c.dir then 'directo' else 'organizadora' end,
             (select cm.nombre from public.cubiertas u join public.miembros cm on cm.id = u.cubre_miembro_id
               where u.fecha_id = p_fecha and u.deudor_miembro_id = m.id limit 1)
        from public.miembros pm where pm.id = c.para;
  end loop;
end;
$$;

-- =====================================================================
-- 2. Las salidas, con nombres
-- =====================================================================
-- Dentro del san, los movimientos de dinero los ven sus miembros (así lo dicen las políticas de salidas y pagos); fuera, nadie.
-- Por eso los montos salen para todos los miembros. Quien tomaría un número y aún no es miembro ve solo las suyas.
create function public.ver_salidas(p_san uuid)
returns table(salida_id uuid, estado text, sale_miembro_id uuid, sale_nombre text, toma_miembro_id uuid, toma_nombre text,
              toma_es_organiza boolean, monto integer, devuelto integer, falta integer, pedida_por_organiza boolean, creada timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare v_todos boolean; v_mios uuid[];
begin
  perform public.quien();
  v_todos := public.es_miembro(p_san);
  select coalesce(array_agg(m.id), '{}') into v_mios from public.miembros m
   where m.san_id = p_san
     and (m.persona_id = auth.uid()
          or (m.persona_id is null and exists (select 1 from public.miembros_contacto c
                                                where c.miembro_id = m.id and c.telefono is not distinct from public.mi_telefono())));
  if not (v_todos or cardinality(v_mios) > 0) then
    raise exception 'No eres miembro de este san';
  end if;
  return query
    select x.id, x.estado, x.miembro_id, ms.nombre, x.toma_miembro_id, mt.nombre, coalesce(mt.rol = 'organizadora', false),
           case when x.estado = 'aplicada' then d.dev else public.cuotas_confirmadas(x.miembro_id) end,
           d.dev,
           case when x.estado = 'aplicada' then 0 else greatest(public.cuotas_confirmadas(x.miembro_id) - d.dev, 0) end,
           (x.pedida_por is not null and x.pedida_por = s.organizadora_id),
           x.creada
      from public.salidas x
      join public.sanes s on s.id = x.san_id
      join public.miembros ms on ms.id = x.miembro_id
      left join public.miembros mt on mt.id = x.toma_miembro_id
      cross join lateral (select coalesce(sum(g.monto), 0)::integer as dev from public.pagos g
                           where g.salida_id = x.id and g.estado = 'confirmado') d
     where x.san_id = p_san
       and (v_todos or x.miembro_id = any (v_mios) or x.toma_miembro_id = any (v_mios))
     order by x.creada desc, x.id;
end;
$$;

-- =====================================================================
-- 3. Quien tomaría un número y la invitación normal
-- =====================================================================
-- aceptar o rechazar por cualquier camino de invitación equivale a responder_salida (la fila sigue `invitado` hasta que se aplique).
create function public.salida_que_espera(p_miembro uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select x.id from public.salidas x where x.toma_miembro_id = p_miembro and x.estado = 'esperando_persona' limit 1;
$$;
create or replace function public.responder_invitacion(p_miembro uuid, p_acepta boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare m public.miembros; s public.sanes;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found or m.persona_id is distinct from auth.uid() then
    raise exception 'Esa invitación no es tuya';
  end if;
  if m.estado <> 'invitado' then raise exception 'Ya respondiste esa invitación'; end if;
  -- Nota: arriba se exige persona_id = auth.uid(). Una propuesta de tomar un número cuya fila aún no está enlazada a una cuenta
  -- (persona_id nulo) no se acepta por aquí: solo con su código (aceptar_invitacion / rechazar_invitacion).
  if exists (select 1 from public.salidas x where x.toma_miembro_id = m.id and x.estado = 'por_devolver') then
    raise exception 'Ya respondiste esa invitación';
  end if;
  if public.salida_que_espera(m.id) is not null then
    -- es una propuesta de tomar un número: equivale a responder_salida
    perform public.responder_salida(public.salida_que_espera(m.id), p_acepta);
    return;
  end if;
  select * into s from public.sanes where id = m.san_id for update;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  update public.miembros
     set estado = case when p_acepta then 'activo'::public.estado_miembro else 'rechazo'::public.estado_miembro end,
         unido = case when p_acepta then now() else null end
   where id = p_miembro;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida',
    format('%s %s la invitación a %s', m.nombre, case when p_acepta then 'aceptó' else 'rechazó' end, s.nombre),
    jsonb_build_object('san_id', s.id, 'miembro_id', p_miembro));
end;
$function$;

create or replace function public.aceptar_invitacion(p_codigo text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_yo uuid := public.quien(); v_cod text := trim(coalesce(p_codigo, '')); v_san uuid; m public.miembros; s public.sanes;
begin
  select mm.san_id into v_san from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if v_san is null then raise exception 'Esa invitación no existe o ya se usó.'; end if;
  -- Orden de bloqueos, el mismo de armar_san y sortear_reparto: primero el san, luego sus miembros.
  select * into s from public.sanes where id = v_san for update;
  perform 1 from public.miembros where san_id = v_san order by id for update;
  select mm.* into m from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if not found or (m.estado <> 'invitado' and not m.sin_app) or (m.persona_id is not null and m.persona_id <> v_yo) then
    raise exception 'Esa invitación no existe o ya se usó.';
  end if;
  if exists (select 1 from public.miembros o where o.san_id = m.san_id and o.persona_id = v_yo and o.id <> m.id) then
    raise exception 'Ya estás en este san.';
  end if;
  if exists (select 1 from public.salidas x where x.toma_miembro_id = m.id and x.estado = 'por_devolver') then
    raise exception 'Ya respondiste esa invitación';
  end if;
  if public.salida_que_espera(m.id) is not null then
    -- propuesta de tomar un número: equivale a responder_salida(…, true); la fila sigue invitada hasta que se aplique
    begin
      update public.miembros set persona_id = v_yo where id = m.id;
    exception when unique_violation then
      raise exception 'Ya estás en este san.';
    end;
    perform public.responder_salida(public.salida_que_espera(m.id), true);
    delete from public.miembros_invitacion where miembro_id = m.id;
    return m.id;
  end if;
  -- una persona que llevaba quien organiza puede pasarse a la app con el san ya andando
  if s.estado <> 'formando' and not m.sin_app then raise exception 'El san ya empezó'; end if;
  begin
    update public.miembros set persona_id = v_yo, estado = 'activo', sin_app = false, unido = coalesce(unido, now()) where id = m.id;
  exception when unique_violation then
    raise exception 'Ya estás en este san.';
  end;
  -- Cobros de quien llevaba quien organiza: con el san formando vuelven al camino del san (como llevar_sin_app(false));
  -- con el san activo siguen por quien organiza (no se cambia el camino del dinero a mitad).
  if m.sin_app and s.estado = 'formando' then
    update public.cobros set via = s.pago_via where miembro_id = m.id;
  end if;
  delete from public.miembros_invitacion where miembro_id = m.id;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida',
    format('%s aceptó la invitación a %s', m.nombre, s.nombre),
    jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
  return m.id;
end;
$function$;

create or replace function public.rechazar_invitacion(p_codigo text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_yo uuid := public.quien(); v_cod text := trim(coalesce(p_codigo, '')); v_san uuid; m public.miembros; s public.sanes;
begin
  select mm.san_id into v_san from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if v_san is null then raise exception 'Esa invitación no existe o ya se usó.'; end if;
  select * into s from public.sanes where id = v_san for update;
  perform 1 from public.miembros where san_id = v_san order by id for update;
  select mm.* into m from public.miembros mm join public.miembros_invitacion c on c.miembro_id = mm.id where c.codigo = v_cod;
  if not found or (m.estado <> 'invitado' and not m.sin_app) or (m.persona_id is not null and m.persona_id <> v_yo) then
    raise exception 'Esa invitación no existe o ya se usó.';
  end if;
  if public.salida_que_espera(m.id) is not null then
    -- propuesta de tomar un número: equivale a responder_salida(…, false)
    update public.miembros set persona_id = v_yo where id = m.id;
    perform public.responder_salida(public.salida_que_espera(m.id), false);
    return;
  end if;
  if m.sin_app then
    -- no quiere la app: sigue siendo una persona que lleva quien organiza
    delete from public.miembros_invitacion where miembro_id = m.id;
    return;
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  update public.miembros set estado = 'rechazo', unido = null where id = m.id;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida',
    format('%s rechazó la invitación a %s', m.nombre, s.nombre),
    jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
end;
$function$;


drop function public.ver_invitacion(text);
create function public.ver_invitacion(p_clave text)
returns table(nombre text, modalidad public.modalidad_san, frecuencia public.frecuencia_san, cuota integer, cupo integer,
              organizadora text, lugares_libres numeric, medios boolean, ganancia_pct smallint, ganancia_por_numero integer,
              orden public.orden_san, dias smallint[], primera_fecha date, numeros_por_fecha integer,
              tope_por_persona numeric, entran_solos boolean, para_nombre text, numeros numeric, personal boolean,
              por_salida boolean, sale_nombre text)
language sql stable security definer set search_path = '' as $$
  select s.nombre, s.modalidad, s.frecuencia, s.cuota, s.cupo,
         pe.nombre || coalesce(' ' || left(nullif(trim(pe.apellido), ''), 1) || '.', ''),
         greatest(s.cupo - public.numeros_ocupados(s.id), 0),
         s.medios, s.ganancia_pct,
         floor((s.cupo::numeric * s.cuota / s.numeros_por_fecha) * s.ganancia_pct / 100)::integer,
         s.orden, s.dias,
         coalesce((select min(f.fecha) from public.fechas f where f.san_id = s.id), s.primer_pago),
         s.numeros_por_fecha, s.tope_por_persona, s.entran_solos,
         per.nombre, per.numeros, per.nombre is not null,
         coalesce(per.sale_nombre is not null, false), per.sale_nombre
  from public.sanes s
  join public.personas pe on pe.id = s.organizadora_id
  left join lateral (
    select m.nombre, m.numeros, (select ms.nombre from public.salidas x join public.miembros ms on ms.id = x.miembro_id
                                  where x.toma_miembro_id = m.id and x.estado = 'esperando_persona' limit 1) as sale_nombre
      from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id
     where c.codigo = trim(coalesce(p_clave, '')) and m.san_id = s.id
       and ((m.estado = 'invitado' and s.estado = 'formando') or m.sin_app
            or public.salida_que_espera(m.id) is not null)
  ) per on true
  where (s.estado = 'formando' and s.clave = upper(trim(coalesce(p_clave, '')))) or per.nombre is not null;
$$;

-- =====================================================================
-- 4. Lo que te llega: todo lo de la pestaña «Cobros»
-- =====================================================================
-- Los cuatro campos de siempre, en el mismo orden, y al final: n, fecha, nombre, via (del cobro), recibido y por_confirmar
-- (cuotas que le llegaron a esa persona en esa fecha, confirmadas y por confirmar; nulos si el cobro es por quien organiza).
drop function public.lo_que_te_llega(uuid, uuid);
create function public.lo_que_te_llega(p_fecha uuid, p_miembro uuid)
returns table(bruto integer, cuota_propia integer, ganancia integer, neto integer,
              n smallint, fecha date, nombre text, via text, recibido integer, por_confirmar integer)
language plpgsql stable security definer set search_path = '' as $$
declare v_san uuid;
begin
  perform public.quien();
  select f.san_id into v_san from public.fechas f where f.id = p_fecha;
  if v_san is null then raise exception 'Esa fecha no existe'; end if;
  if not public.es_miembro(v_san) then raise exception 'No eres miembro de este san'; end if;
  return query
    select e.bruto, e.cuota_propia, e.ganancia, e.neto, e.n, e.fecha, e.nombre,
           (select min(k.via::text) from public.cobros k where k.fecha_id = p_fecha and k.miembro_id = p_miembro),
           case when exists (select 1 from public.cobros k where k.fecha_id = p_fecha and k.miembro_id = p_miembro and k.via = 'directo')
                then (select coalesce(sum(g.monto) filter (where g.estado = 'confirmado'), 0)::integer from public.pagos g
                       where g.fecha_id = p_fecha and g.para_miembro_id = p_miembro and g.tipo = 'cuota') end,
           case when exists (select 1 from public.cobros k where k.fecha_id = p_fecha and k.miembro_id = p_miembro and k.via = 'directo')
                then (select coalesce(sum(g.monto) filter (where g.estado = 'enviado'), 0)::integer from public.pagos g
                       where g.fecha_id = p_fecha and g.para_miembro_id = p_miembro and g.tipo = 'cuota') end
      from public.estado_cuotas e
     where e.fecha_id = p_fecha and e.miembro_id = p_miembro;
end;
$$;


-- =====================================================================
-- 5. revisar_pago con «lo que vio»; enviar_pago marca el reenvío con la hora real
-- =====================================================================
drop function public.revisar_pago(uuid, public.estado_pago);
create or replace function public.revisar_pago(p_pago uuid, p_estado public.estado_pago, p_visto timestamptz default null)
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
  perform public.aviso(v_de_persona, 'pago_revisado',
    case p_estado
      when 'confirmado' then format('Confirmaron tu pago de RD$%s', g.monto)
      when 'rechazado' then format('Rechazaron tu pago de RD$%s', g.monto)
      else format('No les llegó tu pago de RD$%s', g.monto)
    end,
    jsonb_build_object('pago_id', p_pago, 'san_id', v_san, 'estado', p_estado));
  perform public.evaluar_pagos_san(v_san);
end;
$function$;

create or replace function public.enviar_pago(p_fecha uuid, p_para_miembro uuid, p_monto integer, p_captura_path text DEFAULT NULL::text)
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
    raise exception '% cubrió esa cuota: págale a %.', v_nom, v_nom;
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
    raise exception 'El monto pasa lo que te falta por pagar (RD$%)', v_falta;
  end if;
  select p.id, p.estado into v_pago, v_estado from public.pagos p
   where p.fecha_id = p_fecha and p.de_miembro_id = v_yo and p.para_miembro_id = p_para_miembro
     and p.tipo = 'cuota' and p.cubierta_id is null;
  if v_pago is not null then
    if v_estado = 'confirmado' then raise exception 'Ese pago ya está confirmado'; end if;
    update public.pagos
       set monto = p_monto, estado = 'enviado', enviado = clock_timestamp(),
           captura_path = coalesce(p_captura_path, captura_path),
           revisado_por = null, revisado = null
     where id = v_pago;
  else
    insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path)
    values (p_fecha, v_yo, p_para_miembro, 'cuota', p_monto, 'enviado', p_captura_path)
    returning id into v_pago;
  end if;
  select pe.persona_id into v_para_persona from public.miembros pe where pe.id = p_para_miembro;
  perform public.aviso(v_para_persona, 'pago_enviado',
    format('%s te envió RD$%s', m.nombre, p_monto),
    jsonb_build_object('pago_id', v_pago, 'san_id', v_san));
  return v_pago;
end;
$function$;

create or replace function public.cuenta_para_pagar(p_fecha uuid, p_para_miembro uuid)
 RETURNS TABLE(banco text, tipo text, numero text, titular text, documento text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_column
declare
  v_yo uuid;
  v_debe integer;
  v_conf integer;
  v_nom text;
  v_san uuid;
begin
  perform public.quien();
  v_yo := public.pagar_a(p_fecha, p_para_miembro);
  if exists (
    select 1 from public.pagos p
    where p.fecha_id = p_fecha and p.de_miembro_id = v_yo and p.para_miembro_id = p_para_miembro
      and p.tipo = 'cuota' and p.estado = 'confirmado'
  ) then
    raise exception 'Ese pago ya está confirmado';
  end if;
  -- solo quien de verdad tiene que pagarle a esa persona en esa fecha: el san activo, que deba algo y no lo haya pagado ya,
  -- y que no se lo haya cubierto quien organiza
  select f.san_id into v_san from public.fechas f where f.id = p_fecha;
  if not exists (select 1 from public.sanes s where s.id = v_san and s.estado = 'activo') then
    raise exception 'El san todavía no está activo';
  end if;
  select e.debe, e.confirmado into v_debe, v_conf from public.estado_cuotas e where e.fecha_id = p_fecha and e.miembro_id = v_yo;
  if v_debe is null or v_debe <= 0 then raise exception 'No te toca pagarle a esa persona en esa fecha'; end if;
  if v_conf >= v_debe then raise exception 'Ya no te falta nada por pagar en esa fecha'; end if;
  select mm.nombre into v_nom from public.cubiertas u join public.miembros mm on mm.id = u.cubre_miembro_id
   where u.fecha_id = p_fecha and u.deudor_miembro_id = v_yo limit 1;
  if v_nom is not null then raise exception '% cubrió esa cuota: págale a %.', v_nom, v_nom; end if;
  if not exists (select 1 from public.miembros pm where pm.id = p_para_miembro and pm.estado = 'activo') then
    raise exception 'A esa persona no le toca cobrar en esa fecha';
  end if;
  -- le toca pagarle a ESA persona según la liquidación de la fecha (la misma que lee mis_pagos_de_fecha)
  if not exists (select 1 from public.mis_pagos_de_fecha(p_fecha) z where z.para_miembro_id = p_para_miembro) then
    raise exception 'No te toca pagarle a esa persona en esa fecha';
  end if;
  return query
    select cc.banco, cc.tipo, cc.numero, cc.titular, public.enmascarar_documento(cc.documento)
    from public.miembros m
    join public.cuentas_cobro cc on cc.persona_id = m.persona_id
    where m.id = p_para_miembro;
  if not found then
    raise exception 'Todavía no puso su cuenta de cobro';
  end if;
end;
$function$;



-- =====================================================================
-- cuenta_para_devolver: quien debe una devolución ve la cuenta de quien la recibe
-- =====================================================================
create function public.cuenta_para_devolver(p_salida uuid default null, p_cubierta uuid default null, p_division uuid default null)
returns table(banco text, tipo text, numero text, titular text, documento text)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_recibe uuid;   -- miembro que recibe
  v_falta integer;
  x public.salidas; u public.cubiertas; d public.divisiones; t public.miembros; l public.miembros; w public.miembros;
begin
  perform public.quien();
  if (p_salida is not null)::int + (p_cubierta is not null)::int + (p_division is not null)::int <> 1 then
    raise exception 'Pide una sola cosa: una salida, una cubierta o una división';
  end if;
  if p_salida is not null then
    select * into x from public.salidas where id = p_salida;
    if not found then raise exception 'Esa salida no existe'; end if;
    select * into t from public.miembros where id = x.toma_miembro_id;
    if x.estado <> 'por_devolver' or t.persona_id is distinct from auth.uid() then raise exception 'No te toca devolver eso'; end if;
    select c.falta into v_falta from public.cuenta_de_salida(p_salida) c;
    if v_falta <= 0 then raise exception 'Ya no falta devolver nada'; end if;
    v_recibe := x.miembro_id;
  elsif p_cubierta is not null then
    select * into u from public.cubiertas where id = p_cubierta;
    if not found then raise exception 'Esa cuota cubierta no existe'; end if;
    select * into w from public.miembros where id = u.deudor_miembro_id;
    if w.persona_id is distinct from auth.uid() or u.estado <> 'abierta' then raise exception 'No te toca devolver eso'; end if;
    v_recibe := u.cubre_miembro_id;
  else
    select * into d from public.divisiones where id = p_division;
    if not found then raise exception 'Esa división no existe'; end if;
    if d.estado <> 'por_devolver' or d.persona_id is distinct from auth.uid() then raise exception 'No te toca devolver eso'; end if;
    select c.falta into v_falta from public.cuenta_de_division(p_division) c;
    if v_falta <= 0 then raise exception 'Ya no falta devolver nada'; end if;
    v_recibe := d.miembro_id;
  end if;
  -- si quien recibe no tiene cuenta guardada (por ejemplo una persona sin la app), no sale nada y no es un error
  return query
    select cc.banco, cc.tipo, cc.numero, cc.titular, public.enmascarar_documento(cc.documento)
      from public.miembros m join public.cuentas_cobro cc on cc.persona_id = m.persona_id
     where m.id = v_recibe;
end;
$$;
revoke execute on function public.cuenta_para_devolver(uuid, uuid, uuid) from public, anon, authenticated;
grant execute on function public.cuenta_para_devolver(uuid, uuid, uuid) to authenticated;

revoke execute on function public.mis_pagos_de_fecha(uuid), public.ver_salidas(uuid), public.salida_que_espera(uuid),
  public.ver_invitacion(text), public.lo_que_te_llega(uuid, uuid), public.responder_invitacion(uuid, boolean),
  public.aceptar_invitacion(text), public.rechazar_invitacion(text), public.revisar_pago(uuid, public.estado_pago, timestamptz) from public, anon, authenticated;
grant execute on function public.mis_pagos_de_fecha(uuid), public.ver_salidas(uuid), public.lo_que_te_llega(uuid, uuid),
  public.responder_invitacion(uuid, boolean), public.aceptar_invitacion(text), public.rechazar_invitacion(text), public.revisar_pago(uuid, public.estado_pago, timestamptz) to authenticated;
grant execute on function public.ver_invitacion(text) to anon, authenticated;
