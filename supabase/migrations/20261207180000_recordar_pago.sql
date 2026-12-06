-- DB26: recordar un pago que falta (respetando los días de gracia) y lo necesario para confirmar desde «Detalle de tu cobro».

-- Hoy en hora de Santo Domingo.
create function public.hoy_rd() returns date language sql stable set search_path = '' as $$
  select (now() at time zone 'America/Santo_Domingo')::date;
$$;
revoke all on function public.hoy_rd() from public, anon;
grant execute on function public.hoy_rd() to authenticated;

-- La regla del «comprobante repetido» de pagos_por_confirmar, para un pago: la frase o nulo. (Una sola regla para las dos lecturas.)
create function public.pago_repetido_donde(p_pago uuid) returns text language sql stable security definer set search_path = '' as $$
  select o.donde
    from public.pagos g
    join public.fechas fg on fg.id = g.fecha_id
    cross join lateral (
      select case when sx.organizadora_id = auth.uid()
                       or exists (select 1 from public.miembros mm where mm.san_id = fx.san_id and mm.persona_id = auth.uid() and mm.estado in ('activo', 'invitado'))
                  then (case x.tipo when 'ganancia' then 'ganancia' when 'devolucion' then 'devolución' else 'cuota' end)
                       || ' del ' || public.dia_corto(fx.fecha)
                       || case when fx.san_id <> fg.san_id then ' en ' || sx.nombre
                               when (select m1.persona_id from public.miembros m1 where m1.id = x.de_miembro_id)
                                    is distinct from (select m2.persona_id from public.miembros m2 where m2.id = g.de_miembro_id)
                               then ' (lo envió otra persona)' else '' end
                  else 'otro san' end as donde
        from public.pagos x
        join public.fechas fx on fx.id = x.fecha_id
        join public.sanes sx on sx.id = fx.san_id
       where g.captura_huella is not null and x.captura_huella = g.captura_huella and x.id <> g.id and x.estado <> 'pendiente'
       order by x.enviado desc nulls last, x.id
       limit 1) o
   where g.id = p_pago;
$$;
revoke all on function public.pago_repetido_donde(uuid) from public, anon, authenticated;

-- pagos_por_confirmar: igual por fuera, ahora con la regla compartida.
create or replace function public.pagos_por_confirmar()
returns table (id uuid, fecha_id uuid, de_miembro_id uuid, para_miembro_id uuid, tipo public.tipo_pago, monto integer, estado public.estado_pago,
               captura_path text, enviado timestamptz, cubierta_id uuid, salida_id uuid, anotado_por uuid, repetido boolean, repetido_donde text)
language sql stable security definer set search_path = '' as $$
  select g.id, g.fecha_id, g.de_miembro_id, g.para_miembro_id, g.tipo, g.monto, g.estado, g.captura_path, g.enviado, g.cubierta_id, g.salida_id,
         g.anotado_por, d.donde is not null, d.donde
    from public.pagos g
    join public.fechas fg on fg.id = g.fecha_id
    join public.miembros pm on pm.id = g.para_miembro_id
    cross join lateral (select public.pago_repetido_donde(g.id) as donde) d
   where g.estado = 'enviado'
     and (pm.persona_id = auth.uid() or (pm.persona_id is null and pm.sin_app and public.es_organizadora(fg.san_id)))
   order by g.enviado desc nulls last, g.id;
$$;

-- Recordatorios
create table public.recordatorios_pago (
  id uuid primary key default gen_random_uuid(),
  fecha_id uuid not null references public.fechas (id) on delete cascade,
  de_miembro_id uuid not null references public.miembros (id) on delete cascade,
  por_persona uuid references public.personas (id) on delete set null,
  creado timestamptz not null default now()
);
create index recordatorios_pago_cuota on public.recordatorios_pago (fecha_id, de_miembro_id, creado desc);
alter table public.recordatorios_pago enable row level security;
revoke all on public.recordatorios_pago from public, anon, authenticated;
insert into public.topes_limites (tipo, limite, descripcion) values ('recordatorios', 60, '60 recordatorios');

-- Por qué NO se puede recordar (o nulo si sí): el mismo mensaje en detalle_de_cobro y en recordar_pago.
create function public.por_que_no_recordar(p_fecha uuid, p_de uuid, p_estado text) returns text
language plpgsql stable security definer set search_path = '' as $$
declare f public.fechas; v_gracia integer; v_hoy date := public.hoy_rd(); v_nombre text; v_quedan integer;
begin
  select * into f from public.fechas where id = p_fecha;
  select s.gracia_dias into v_gracia from public.sanes s where s.id = f.san_id;
  select public.nombre_corto(m.nombre) into v_nombre from public.miembros m where m.id = p_de;
  if p_estado in ('confirmado', 'por_confirmar') then return format('%s ya te envió ese pago', v_nombre); end if;
  if v_hoy < f.fecha then return format('Todavía no le toca pagar: la fecha es el %s.', public.dia_corto(f.fecha)); end if;
  if v_gracia > 0 and v_hoy <= f.fecha + v_gracia then
    v_quedan := f.fecha + v_gracia - v_hoy;
    if v_quedan = 0 then return format('Hoy es el último día de gracia de %s: mañana ya le puedes recordar.', v_nombre); end if;
    return format('%s todavía tiene %s %s de gracia (hasta el %s): aún no se le puede enviar recordatorio.', v_nombre, v_quedan,
                  case when v_quedan = 1 then 'día' else 'días' end, public.dia_corto(f.fecha + v_gracia));
  end if;
  if exists (select 1 from public.recordatorios_pago r where r.fecha_id = p_fecha and r.de_miembro_id = p_de and r.creado > now() - interval '24 hours') then
    return format('Ya le recordaste hoy a %s. Mañana puedes volver a recordarle.', v_nombre);
  end if;
  return null;
end $$;
revoke all on function public.por_que_no_recordar(uuid, uuid, text) from public, anon, authenticated;

-- detalle_de_cobro con las columnas nuevas AL FINAL.
drop function public.detalle_de_cobro(uuid, uuid);
create function public.detalle_de_cobro(p_fecha uuid, p_cobra uuid default null)
returns table (de_miembro_id uuid, de_nombre text, monto integer, estado text, cuando timestamptz, sin_app boolean,
               pago_id uuid, captura_path text, repetido boolean, repetido_donde text, puedo_revisar boolean, enviado timestamptz,
               puede_recordar boolean, porque_no text, ultimo_recordatorio timestamptz, telefono text)
language plpgsql stable security definer set search_path = '' as $function$
declare f public.fechas; v_yo uuid; v_t uuid; v_org boolean;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select mi.id into v_yo from public.miembros mi where mi.san_id = f.san_id and mi.persona_id = auth.uid() and mi.estado = 'activo';
  if v_yo is null then raise exception 'No eres miembro de este san'; end if;
  v_org := public.es_organizadora(f.san_id);
  v_t := coalesce(p_cobra, v_yo);
  if (v_t is distinct from v_yo and not v_org)
     or not exists (select 1 from public.cobros k join public.miembros km on km.id = k.miembro_id
                     where k.fecha_id = p_fecha and k.miembro_id = v_t and km.san_id = f.san_id) then
    raise exception 'Ese cobro no es tuyo';
  end if;
  return query
    select r.de_miembro_id, r.de_nombre, r.monto, r.estado, r.cuando, r.sin_app,
           r.pago_id, r.captura_path, r.repetido, r.repetido_donde, r.puedo_revisar, r.enviado,
           r.porque_no is null, r.porque_no, r.ultimo, r.telefono
      from (
        select q.id as de_miembro_id, public.nombre_corto(q.nombre) as de_nombre, z.total as monto,
               case coalesce(x.estado, 'pendiente') when 'confirmado' then 'confirmado' when 'enviado' then 'por_confirmar'
                    when 'no_llego' then 'no_llego' when 'rechazado' then 'no_llego' else 'falta' end as estado,
               x.cuando, q.sin_app,
               x.id as pago_id, x.captura_path, rp.donde is not null as repetido, rp.donde as repetido_donde,
               (x.id is not null and x.estado = 'enviado'
                 and (pm.persona_id = auth.uid() or (pm.persona_id is null and pm.sin_app and v_org))) as puedo_revisar,
               x.enviado,
               public.por_que_no_recordar(p_fecha, q.id,
                 case coalesce(x.estado, 'pendiente') when 'confirmado' then 'confirmado' when 'enviado' then 'por_confirmar' else 'falta' end) as porque_no,
               (select max(rr.creado) from public.recordatorios_pago rr where rr.fecha_id = p_fecha and rr.de_miembro_id = q.id) as ultimo,
               case when q.sin_app and v_org then (select mc.telefono from public.miembros_contacto mc where mc.miembro_id = q.id) end as telefono,
               z.total as orden_total, q.nombre as orden_nombre, q.id as orden_id
          from public.miembros q
          cross join lateral (select sum(t.monto)::integer as total, max(t.para::text)::uuid as para
                                from public.cuotas_trozos(p_fecha, q.id) t where t.cobra = v_t) z
          left join lateral (
            select g.id, g.estado::text as estado, greatest(g.enviado, g.revisado) as cuando, g.captura_path, g.enviado, g.para_miembro_id
              from public.pagos g
             where g.fecha_id = p_fecha
               and ((g.de_miembro_id = q.id and g.para_miembro_id = z.para and g.tipo = 'cuota' and g.cubierta_id is null)
                    or g.cubierta_id in (select u.id from public.cubiertas u where u.fecha_id = p_fecha and u.deudor_miembro_id = q.id and u.cobra_miembro_id = v_t))
             order by g.enviado desc nulls last limit 1) x on true
          left join public.miembros pm on pm.id = x.para_miembro_id
          left join lateral (select public.pago_repetido_donde(x.id) as donde) rp on true
         where q.san_id = f.san_id and q.estado = 'activo' and q.id <> v_t and z.total > 0
      ) r
     order by r.orden_total desc, r.orden_nombre collate "C", r.orden_id;
end;
$function$;
revoke all on function public.detalle_de_cobro(uuid, uuid) from public, anon;
grant execute on function public.detalle_de_cobro(uuid, uuid) to authenticated;

-- recordar_pago
create function public.recordar_pago(p_fecha uuid, p_de_miembro uuid) returns text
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
    format('%s te recuerda tu cuota de %s · %s', public.quien_corto(auth.uid()), public.rd(d.monto), public.cuota_en(p_fecha, 'cuota')),
    jsonb_build_object('san_id', f.san_id, 'fecha_id', p_fecha));
  return 'aviso';
end $function$;
revoke all on function public.recordar_pago(uuid, uuid) from public, anon;
grant execute on function public.recordar_pago(uuid, uuid) to authenticated;
