-- DB23 punto 5: detalle de un cobro. cuotas_trozos reparte quién le paga a quién; cuotas_por_pagar y detalle_de_cobro la usan (una sola lógica).
create function public.cuotas_trozos(p_fecha uuid, p_miembro uuid)
returns table (para uuid, cobra uuid, monto integer, dir boolean, ord integer)
language plpgsql stable security definer set search_path = '' as $function$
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
  return query select u.a_para, u.a_cob, u.a_monto, u.a_dir, u.ord::integer
    from unnest(q_para, q_monto, q_cob, q_dir) with ordinality as u(a_para, a_monto, a_cob, a_dir, ord);
end;
$function$;
revoke all on function public.cuotas_trozos(uuid, uuid) from public, anon, authenticated;

-- cuotas_por_pagar sigue igual por fuera; ahora agrupa los trozos que reparte cuotas_trozos.
create or replace function public.cuotas_por_pagar(p_fecha uuid, p_miembro uuid)
returns table (para_miembro_id uuid, para_nombre text, monto integer, estado text, via text, cubierta_por text, propio boolean)
language plpgsql stable security definer set search_path = '' as $function$
declare c record;
begin
  for c in
    select case when u.para = p_miembro then u.cobra else u.para end as para, (u.para = p_miembro) as propio,
           sum(u.monto)::integer as total, bool_or(u.dir) as dir, min(u.ord) as primero
      from public.cuotas_trozos(p_fecha, p_miembro) u
     where u.para <> p_miembro
        or (u.cobra <> p_miembro and exists (select 1 from public.miembros x where x.id = u.cobra and x.sin_app))
     group by 1, 2
     order by min(u.ord)
  loop
    return query
      select c.para, pm.nombre, c.total,
             coalesce((select g.estado::text from public.pagos g
                        where g.fecha_id = p_fecha and g.de_miembro_id = p_miembro and g.para_miembro_id = c.para
                          and g.tipo = 'cuota' and g.cubierta_id is null
                        order by g.enviado desc nulls last limit 1), 'pendiente'),
             case when c.dir then 'directo' else 'organizadora' end,
             (select cm.nombre from public.cubiertas u join public.miembros cm on cm.id = u.cubre_miembro_id
               where u.fecha_id = p_fecha and u.deudor_miembro_id = p_miembro limit 1),
             c.propio
        from public.miembros pm where pm.id = c.para;
  end loop;
end;
$function$;

-- Detalle de un cobro: una fila por cada persona que le paga a quien cobra en esa fecha.
create function public.detalle_de_cobro(p_fecha uuid, p_cobra uuid default null)
returns table (de_miembro_id uuid, de_nombre text, monto integer, estado text, cuando timestamptz, sin_app boolean)
language plpgsql stable security definer set search_path = '' as $function$
declare f public.fechas; v_yo uuid; v_t uuid;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select mi.id into v_yo from public.miembros mi where mi.san_id = f.san_id and mi.persona_id = auth.uid() and mi.estado = 'activo';
  if v_yo is null then raise exception 'No eres miembro de este san'; end if;
  v_t := coalesce(p_cobra, v_yo);
  if (v_t is distinct from v_yo and not public.es_organizadora(f.san_id))
     or not exists (select 1 from public.cobros k join public.miembros km on km.id = k.miembro_id
                     where k.fecha_id = p_fecha and k.miembro_id = v_t and km.san_id = f.san_id) then
    raise exception 'Ese cobro no es tuyo';
  end if;
  return query
    select q.id, public.nombre_corto(q.nombre), z.total,
           case coalesce(x.estado, 'pendiente') when 'confirmado' then 'confirmado' when 'enviado' then 'por_confirmar'
                when 'no_llego' then 'no_llego' when 'rechazado' then 'no_llego' else 'falta' end,
           x.cuando, q.sin_app
      from public.miembros q
      cross join lateral (select sum(t.monto)::integer as total, max(t.para::text)::uuid as para
                            from public.cuotas_trozos(p_fecha, q.id) t where t.cobra = v_t) z
      left join lateral (
        select g.estado::text as estado, greatest(g.enviado, g.revisado) as cuando
          from public.pagos g
         where g.fecha_id = p_fecha
           and ((g.de_miembro_id = q.id and g.para_miembro_id = z.para and g.tipo = 'cuota' and g.cubierta_id is null)
                or g.cubierta_id in (select u.id from public.cubiertas u where u.fecha_id = p_fecha and u.deudor_miembro_id = q.id and u.cobra_miembro_id = v_t))
         order by g.enviado desc nulls last limit 1) x on true
     where q.san_id = f.san_id and q.estado = 'activo' and q.id <> v_t and z.total > 0
     order by z.total desc, q.nombre collate "C", q.id;
end;
$function$;
revoke all on function public.detalle_de_cobro(uuid, uuid) from public, anon;
grant execute on function public.detalle_de_cobro(uuid, uuid) to authenticated;
