-- 0.46.0 «¿Quién le paga a quién?»: cada persona le paga todo a una sola persona siempre que se pueda, y el reparto
-- completo de cada fecha para quien organiza.

-- 1. Qué regla usa cada fecha: 1 = la de antes (llenar a quien cobra uno tras otro), 2 = un solo pago por persona.
--    Una fecha pasada, o con algún pago de cuota ya registrado, se queda con la de antes: esa gente ya le pagó a alguien.
alter table public.fechas add column reparto smallint not null default 2;
alter table public.fechas add constraint fechas_reparto_check check (reparto in (1, 2));
do $$
begin
  perform set_config('misan.sin_anotar', 'on', true); -- esto no es un cambio del san: nada en su historial de «Cambios»
  update public.fechas f set reparto = 1
   where f.fecha < current_date
      or exists (select 1 from public.pagos g where g.fecha_id = f.id and g.tipo = 'cuota');
  perform set_config('misan.sin_anotar', '', true);
end $$;

-- 2. La regla «un solo pago por persona», sola (espejo de `un_pago` en docs/superpowers/specs/2026-12-30-0460-reparto-referencia.py
--    y de `repartoUnPago` en la app: si cambia una, cambian las tres). Las dos listas llegan ya ordenadas de mayor a menor.
--    Sin reparto exacto, con sumas distintas o al pasar de 5000 pasos, devuelve el de antes.
create function public.reparto_un_pago(p_deudas integer[], p_netos integer[])
returns table (pagador integer, cobrador integer, monto integer)
language plpgsql immutable set search_path = '' as $function$
declare
  c_limite constant integer := 5000;
  n integer := coalesce(cardinality(p_deudas), 0);
  m integer := coalesce(cardinality(p_netos), 0);
  v_falta integer[] := p_netos;
  v_asig integer[] := array_fill(0, array[n]);       -- a quién le paga cada quien (0 = todavía a nadie)
  v_desde integer[] := array_fill(1, array[n + 1]);  -- por cuál cobrador sigue probando cada quien
  i integer := 1; j integer; k integer := 1; v_pasos integer := 0; v_puesto boolean; v_exacto boolean := false;
  v_resto integer; v_t integer;
begin
  if n > 0 and m > 0 and (select sum(d) from unnest(p_deudas) d) = (select sum(c) from unnest(p_netos) c) then
    v_exacto := true;
    <<busca>>
    while i <= n loop
      v_puesto := false;
      j := v_desde[i];
      -- quien debe lo mismo que el anterior no prueba a nadie anterior al de ese
      if i > 1 and p_deudas[i] = p_deudas[i - 1] and j < v_asig[i - 1] then j := v_asig[i - 1]; end if;
      while j <= m loop
        v_pasos := v_pasos + 1;
        if v_pasos > c_limite then v_exacto := false; exit busca; end if;
        -- si a otro anterior le falta exactamente lo mismo, ya se probó ese caso
        if v_falta[j] >= p_deudas[i] and not (v_falta[j] = any (v_falta[1:j - 1])) then
          v_asig[i] := j;
          v_falta[j] := v_falta[j] - p_deudas[i];
          v_desde[i] := j + 1;
          i := i + 1;
          v_desde[i] := 1;
          v_puesto := true;
          exit;
        end if;
        j := j + 1;
      end loop;
      if not v_puesto then
        i := i - 1;
        if i < 1 then v_exacto := false; exit busca; end if;
        v_falta[v_asig[i]] := v_falta[v_asig[i]] + p_deudas[i];
        v_asig[i] := 0;
      end if;
    end loop;
  end if;

  if v_exacto then
    return query select a.quien::integer, a.a_quien, p_deudas[a.quien]
      from unnest(v_asig) with ordinality as a(a_quien, quien) order by a.quien;
    return;
  end if;

  -- la de antes
  v_falta := p_netos;
  for i in 1 .. n loop
    v_resto := p_deudas[i];
    while v_resto > 0 and k <= m loop
      v_t := least(v_resto, v_falta[k]);
      pagador := i; cobrador := k; monto := v_t;
      return next;
      v_resto := v_resto - v_t;
      v_falta[k] := v_falta[k] - v_t;
      if v_falta[k] = 0 then k := k + 1; end if;
    end loop;
  end loop;
end;
$function$;
revoke all on function public.reparto_un_pago(integer[], integer[]) from public, anon, authenticated;

-- 3. El reparto de TODA la fecha en una pasada: quién paga, a quién le entrega el dinero (`para`: quien cobra, o quien organiza
--    si el cobro es a través de ella) y de quién es el cobro (`cobra`). `ord` numera los trozos de cada quien que paga.
create function public.cuotas_reparto(p_fecha uuid)
returns table (paga uuid, para uuid, cobra uuid, monto integer, dir boolean, ord integer)
language plpgsql stable security definer set search_path = '' as $function$
declare
  f public.fechas; v_org uuid; p record;
  r_cob uuid[]; r_para uuid[]; r_dir boolean[]; r_falta integer[];
  r_paga uuid[]; r_deuda integer[];
  k integer := 1; v_resto integer; v_t integer; v_ord integer;
begin
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select mm.id into v_org from public.miembros mm join public.sanes s on s.id = mm.san_id
   where mm.san_id = f.san_id and mm.persona_id = s.organizadora_id;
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

  if f.reparto = 1 then
    for p in
      select e.miembro_id as pid, e.cuota_propia - e.bruto as deuda
        from public.estado_cuotas e
       where e.fecha_id = p_fecha and e.cuota_propia - e.bruto > 0
       order by e.cuota_propia - e.bruto desc, e.nombre collate "C", e.miembro_id
    loop
      v_resto := p.deuda; v_ord := 0;
      while v_resto > 0 and k <= cardinality(r_cob) loop
        v_t := least(v_resto, r_falta[k]);
        v_ord := v_ord + 1;
        paga := p.pid; para := r_para[k]; cobra := r_cob[k]; monto := v_t; dir := r_dir[k]; ord := v_ord;
        return next;
        v_resto := v_resto - v_t;
        r_falta[k] := r_falta[k] - v_t;
        if r_falta[k] = 0 then k := k + 1; end if;
      end loop;
    end loop;
    return;
  end if;

  select array_agg(z.mid order by z.pos), array_agg(z.deuda order by z.pos) into r_paga, r_deuda
    from (select e.miembro_id as mid, e.cuota_propia - e.bruto as deuda,
                 row_number() over (order by e.cuota_propia - e.bruto desc, e.nombre collate "C", e.miembro_id) as pos
            from public.estado_cuotas e
           where e.fecha_id = p_fecha and e.cuota_propia - e.bruto > 0) z;
  return query
    select r_paga[u.pagador], r_para[u.cobrador], r_cob[u.cobrador], u.monto, r_dir[u.cobrador],
           (row_number() over (partition by u.pagador order by u.cobrador))::integer
      from public.reparto_un_pago(r_deuda, r_falta) u
     order by u.pagador, u.cobrador;
end;
$function$;
revoke all on function public.cuotas_reparto(uuid) from public, anon, authenticated;

-- 4. Lo que le toca pagar a una persona: su parte del reparto de la fecha. Igual por fuera.
create or replace function public.cuotas_trozos(p_fecha uuid, p_miembro uuid)
returns table (para uuid, cobra uuid, monto integer, dir boolean, ord integer)
language plpgsql stable security definer set search_path = '' as $function$
declare f public.fechas;
begin
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  if not exists (select 1 from public.miembros mi where mi.id = p_miembro and mi.san_id = f.san_id and mi.estado = 'activo') then
    raise exception 'No eres miembro de este san';
  end if;
  return query select r.para, r.cobra, r.monto, r.dir, r.ord from public.cuotas_reparto(p_fecha) r where r.paga = p_miembro order by r.ord;
end;
$function$;
revoke all on function public.cuotas_trozos(uuid, uuid) from public, anon, authenticated;

-- 5. El pago con que alguien pagó (o le cubrieron) su parte de un cobro, y cómo va. Una sola regla para detalle_de_cobro y
--    reparto_del_san. Sin fila = todavía falta.
--    Cuando quien organiza le paga lo suyo a una persona sin la app que cobra a través de ella, el pago queda a nombre de
--    quien cobra (el «propio» de enviar_pago), no de quien organiza: ahí se busca.
create function public.pago_de_reparto(p_fecha uuid, p_paga uuid, p_para uuid, p_cobra uuid)
returns table (pago_id uuid, estado text, cuando timestamptz, captura_path text, enviado timestamptz, para_miembro_id uuid)
language sql stable security definer set search_path = '' as $$
  select g.id,
         case g.estado::text when 'confirmado' then 'confirmado' when 'enviado' then 'por_confirmar'
              when 'no_llego' then 'no_llego' when 'rechazado' then 'no_llego' else 'falta' end,
         greatest(g.enviado, g.revisado), g.captura_path, g.enviado, g.para_miembro_id
    from public.pagos g
   where g.fecha_id = p_fecha
     and ((g.de_miembro_id = p_paga and g.para_miembro_id = case when p_para = p_paga then p_cobra else p_para end
           and g.tipo = 'cuota' and g.cubierta_id is null)
          or g.cubierta_id in (select u.id from public.cubiertas u where u.fecha_id = p_fecha and u.deudor_miembro_id = p_paga and u.cobra_miembro_id = p_cobra))
   order by g.enviado desc nulls last limit 1;
$$;
revoke all on function public.pago_de_reparto(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- 6. detalle_de_cobro: igual por fuera; el reparto de la fecha se calcula una vez y no una por persona.
create or replace function public.detalle_de_cobro(p_fecha uuid, p_cobra uuid default null)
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
               coalesce(x.estado, 'falta') as estado,
               x.cuando, q.sin_app,
               x.pago_id, x.captura_path, rp.donde is not null as repetido, rp.donde as repetido_donde,
               (x.pago_id is not null and x.estado = 'por_confirmar'
                 and (pm.persona_id = auth.uid() or (pm.persona_id is null and pm.sin_app and v_org))) as puedo_revisar,
               x.enviado,
               public.por_que_no_recordar(p_fecha, q.id, coalesce(x.estado, 'falta')) as porque_no,
               (select max(rr.creado) from public.recordatorios_pago rr where rr.fecha_id = p_fecha and rr.de_miembro_id = q.id) as ultimo,
               case when q.sin_app and v_org then (select mc.telefono from public.miembros_contacto mc where mc.miembro_id = q.id) end as telefono,
               z.total as orden_total, q.nombre as orden_nombre, q.id as orden_id
          from (select t.paga, sum(t.monto)::integer as total, max(t.para::text)::uuid as para
                  from public.cuotas_reparto(p_fecha) t where t.cobra = v_t group by t.paga) z
          join public.miembros q on q.id = z.paga
          left join lateral public.pago_de_reparto(p_fecha, q.id, z.para, v_t) x on true
          left join public.miembros pm on pm.id = x.para_miembro_id
          left join lateral (select public.pago_repetido_donde(x.pago_id) as donde) rp on true
         where q.san_id = f.san_id and q.estado = 'activo' and q.id <> v_t and z.total > 0
      ) r
     order by r.orden_total desc, r.orden_nombre collate "C", r.orden_id;
end;
$function$;
revoke all on function public.detalle_de_cobro(uuid, uuid) from public, anon;
grant execute on function public.detalle_de_cobro(uuid, uuid) to authenticated;

-- 7. El reparto completo del san (o de una fecha) para quien organiza: una fila por fecha, quien cobra y quien le paga.
--    Las fechas de antes de MiSan no salen, ni pidiéndolas por su id. `neto_de_la_fecha` es lo que les tiene que llegar a
--    TODOS los que cobran esa fecha: si lo repartido suma menos, no cuadra (aunque alguien se quede sin ninguna fila).
create function public.reparto_del_san(p_san uuid, p_fecha uuid default null)
returns table (fecha_id uuid, n smallint, fecha date, cobra_id uuid, cobra_nombre text, cobra_numeros numeric(6,1), cobra_neto integer,
               de_miembro_id uuid, de_nombre text, monto integer, via text, estado text, cuando timestamptz, sin_app boolean, ord integer,
               neto_de_la_fecha integer)
language plpgsql stable security definer set search_path = '' as $function$
begin
  perform public.quien();
  if not coalesce(public.es_organizadora(p_san), false) then raise exception 'Solo quien organiza puede ver el reparto'; end if;
  return query
    select f.id, f.n, f.fecha, c.id, public.nombre_corto(c.nombre),
           (select sum(k.numeros) from public.cobros k where k.fecha_id = f.id and k.miembro_id = c.id)::numeric(6,1),
           e.neto_cobra, q.id, public.nombre_corto(q.nombre), z.total,
           case when z.dir then 'directo' else 'organizadora' end,
           coalesce(x.estado, 'falta'), x.cuando, q.sin_app,
           (row_number() over (order by f.n, e.neto_cobra desc, c.nombre collate "C", c.id, z.total desc, q.nombre collate "C", q.id))::integer,
           w.total_fecha
      from public.fechas f
      join public.sanes s on s.id = f.san_id
      cross join lateral (select t.cobra, t.paga, sum(t.monto)::integer as total, max(t.para::text)::uuid as para, bool_or(t.dir) as dir
                            from public.cuotas_reparto(f.id) t group by t.cobra, t.paga) z
      join public.miembros c on c.id = z.cobra
      join public.miembros q on q.id = z.paga
      cross join lateral (select ec.bruto - ec.cuota_propia as neto_cobra from public.estado_cuotas ec
                           where ec.fecha_id = f.id and ec.miembro_id = z.cobra) e
      cross join lateral (select sum(et.bruto - et.cuota_propia)::integer as total_fecha from public.estado_cuotas et
                           where et.fecha_id = f.id and et.bruto - et.cuota_propia > 0) w
      left join lateral public.pago_de_reparto(f.id, z.paga, z.para, z.cobra) x on true
     where f.san_id = p_san and f.n > coalesce(s.migrado_hasta, 0) and (p_fecha is null or f.id = p_fecha)
     order by f.n, e.neto_cobra desc, c.nombre collate "C", c.id, z.total desc, q.nombre collate "C", q.id;
end;
$function$;
revoke all on function public.reparto_del_san(uuid, uuid) from public, anon;
grant execute on function public.reparto_del_san(uuid, uuid) to authenticated;

-- 8. Anotar el pago de quien no tiene la app y cubrir una cuota: con la regla 2 van a quien le toca según el reparto (un pago
--    por cada persona a quien le entrega dinero), no a prorrata entre todos los que cobran. Con la regla 1, como siempre.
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
    -- regla 1: a prorrata entre todos los que cobran, como siempre; regla 2: lo que dice el reparto de esa persona
    select z.para, z.numeros, z.monto
      from (select case when k.via = 'directo' then k.miembro_id else v_org end as para, sum(k.numeros) as numeros, null::integer as monto, null::integer as ord
              from public.cobros k where f.reparto = 1 and k.fecha_id = p_fecha group by 1
            union all
            select t.para, null, sum(t.monto)::integer, min(t.ord)
              from public.cuotas_trozos(p_fecha, p_miembro) t where f.reparto = 2 group by t.para) z
     order by z.ord, z.para
  loop
    v_parte := coalesce(c.monto, e.debe * c.numeros / v_k);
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
    -- regla 1: a prorrata entre todos los que cobran, como siempre; regla 2: lo que dice el reparto de esa persona
    select z.para, z.numeros, z.monto
      from (select case when k.via = 'directo' then k.miembro_id else v_org end as para, sum(k.numeros) as numeros, null::integer as monto, null::integer as ord
              from public.cobros k where f.reparto = 1 and k.fecha_id = p_fecha group by 1
            union all
            select t.para, null, sum(t.monto)::integer, min(t.ord)
              from public.cuotas_trozos(p_fecha, p_miembro) t where f.reparto = 2 group by t.para) z
     order by z.ord, z.para
  loop
    v_parte := coalesce(c.monto, e.debe * c.numeros / v_k);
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
