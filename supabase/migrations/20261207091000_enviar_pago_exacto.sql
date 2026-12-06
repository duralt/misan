-- DB19.2 · enviar_pago exige el monto y el destino que dice la liquidación (la misma de mis_pagos_de_fecha).
-- La liquidación pasa a una función interna común: cuotas_por_pagar(fecha, miembro), que no llama nadie de afuera.

create or replace function public.cuotas_por_pagar(p_fecha uuid, p_miembro uuid)
 RETURNS TABLE(para_miembro_id uuid, para_nombre text, monto integer, estado text, via text, cubierta_por text, propio boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  f public.fechas; s public.sanes; m public.miembros;
  v_org uuid; c record; p record;
  r_cob uuid[]; r_para uuid[]; r_dir boolean[]; r_falta integer[];
  k integer := 1; v_resto integer; v_t integer;
  q_para uuid[] := '{}'; q_monto integer[] := '{}'; q_cob uuid[] := '{}'; q_dir boolean[] := '{}';
begin
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select mi.* into m from public.miembros mi where mi.id = p_miembro and mi.san_id = f.san_id and mi.estado = 'activo';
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
    select case when u.a_para = m.id then u.a_cob else u.a_para end as para, (u.a_para = m.id) as propio,
           sum(u.a_monto)::integer as total, array_agg(u.a_cob) as cobradores, bool_or(u.a_dir) as dir
      from unnest(q_para, q_monto, q_cob, q_dir) with ordinality as u(a_para, a_monto, a_cob, a_dir, ord)
     where u.a_para <> m.id
        or (u.a_cob <> m.id and exists (select 1 from public.miembros x where x.id = u.a_cob and x.sin_app))
     group by 1, 2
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
               where u.fecha_id = p_fecha and u.deudor_miembro_id = m.id limit 1),
             c.propio
        from public.miembros pm where pm.id = c.para;
  end loop;
end;
$function$;

revoke execute on function public.cuotas_por_pagar(uuid, uuid) from public, anon, authenticated;

create or replace function public.mis_pagos_de_fecha(p_fecha uuid)
returns table(para_miembro_id uuid, para_nombre text, monto integer, estado text, via text, cubierta_por text, propio boolean)
language plpgsql stable security definer set search_path = '' as $$
declare v_yo uuid;
begin
  perform public.quien();
  select mi.id into v_yo from public.fechas f join public.miembros mi on mi.san_id = f.san_id
   where f.id = p_fecha and mi.persona_id = auth.uid() and mi.estado = 'activo';
  if v_yo is null then
    if not exists (select 1 from public.fechas where id = p_fecha) then raise exception 'Esa fecha no existe'; end if;
    raise exception 'No eres miembro de este san';
  end if;
  return query select * from public.cuotas_por_pagar(p_fecha, v_yo);
end;
$$;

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
  v_propio boolean;
  fila record;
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
    raise exception 'El monto pasa lo que te falta por pagar (RD$%)', v_falta;
  end if;
  -- el monto y el destino salen de la misma liquidación que mis_pagos_de_fecha: ni de más, ni de menos, ni a otra persona
  select q.* into fila from public.cuotas_por_pagar(p_fecha, v_yo) q where q.para_miembro_id = p_para_miembro;
  if fila.para_miembro_id is null then raise exception 'A esa persona no le toca cobrar en esa fecha'; end if;
  if p_monto <> fila.monto then
    raise exception 'El monto no cuadra: a % le tocan RD$% de tu parte.', fila.para_nombre, fila.monto;
  end if;
  select p.id, p.estado into v_pago, v_estado from public.pagos p
   where p.fecha_id = p_fecha and p.de_miembro_id = v_yo and p.para_miembro_id = p_para_miembro
     and p.tipo = 'cuota' and p.cubierta_id is null;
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
  perform public.aviso(v_para_persona, 'pago_enviado',
    format('%s te envió RD$%s', m.nombre, p_monto),
    jsonb_build_object('pago_id', v_pago, 'san_id', v_san));
  return v_pago;
end;
$function$;

grant execute on function public.enviar_pago(uuid, uuid, integer, text) to authenticated;
