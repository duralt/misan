-- MiSan · salir a mitad, sacar, «Lo tomo yo», «La cubro yo», dividir con el san andando y el cuadre.

alter type public.tipo_pago add value if not exists 'devolucion';

-- =====================================================================
-- Tablas nuevas
-- =====================================================================
create table public.salidas (
  id uuid primary key default gen_random_uuid(),
  san_id uuid not null references public.sanes (id) on delete cascade,
  miembro_id uuid not null references public.miembros (id),          -- quien sale
  pedida_por uuid references public.personas (id) on delete set null,
  toma_miembro_id uuid references public.miembros (id) on delete set null,               -- quien toma el número
  estado text not null default 'buscando'
    check (estado in ('buscando', 'esperando_persona', 'por_devolver', 'aplicada', 'cancelada', 'rechazada')),
  creada timestamptz not null default clock_timestamp(),
  actualizada timestamptz not null default clock_timestamp(),
  resuelta timestamptz
);
create index salidas_san_idx on public.salidas (san_id);
create index salidas_miembro_idx on public.salidas (miembro_id);
create index salidas_toma_idx on public.salidas (toma_miembro_id);
create index salidas_pedida_idx on public.salidas (pedida_por);
create unique index salidas_una_abierta on public.salidas (miembro_id)
  where estado in ('buscando', 'esperando_persona', 'por_devolver');

create table public.cubiertas (
  id uuid primary key default gen_random_uuid(),
  san_id uuid not null references public.sanes (id) on delete cascade,
  fecha_id uuid not null references public.fechas (id),
  deudor_miembro_id uuid not null references public.miembros (id),    -- quien debía
  cubre_miembro_id uuid not null references public.miembros (id),     -- quien organiza, que cubrió
  cobra_miembro_id uuid not null references public.miembros (id),     -- a quién se le debía la cuota
  monto integer not null check (monto > 0),
  pago_id uuid,                                                       -- pago de quien cubre a quien cobra (nulo si cobra quien cubre)
  estado text not null default 'abierta' check (estado in ('abierta', 'saldada')),
  creada timestamptz not null default clock_timestamp(),
  saldada timestamptz,
  unique (fecha_id, deudor_miembro_id, cobra_miembro_id)
);
create index cubiertas_san_idx on public.cubiertas (san_id);
create index cubiertas_deudor_idx on public.cubiertas (deudor_miembro_id);
create index cubiertas_cubre_idx on public.cubiertas (cubre_miembro_id);
create index cubiertas_cobra_idx on public.cubiertas (cobra_miembro_id);

alter table public.pagos
  add column salida_id uuid references public.salidas (id),
  add column division_id uuid references public.divisiones (id),
  add column cubierta_id uuid references public.cubiertas (id),
  add column heredado boolean not null default false,                -- la cuota la pagó otra persona antes de salir o dividir
  add column heredado_de uuid references public.miembros (id);       -- quien puso el dinero de verdad
alter table public.cubiertas add constraint cubiertas_pago_fkey foreign key (pago_id) references public.pagos (id);
create index pagos_salida_idx on public.pagos (salida_id);
create index pagos_division_idx on public.pagos (division_id);
create index pagos_cubierta_idx on public.pagos (cubierta_id);
create index pagos_heredado_de_idx on public.pagos (heredado_de);
alter table public.pagos drop constraint pagos_check;
alter table public.pagos add constraint pagos_de_distinto_para check (de_miembro_id <> para_miembro_id or heredado);
alter table public.pagos add constraint pagos_una_referencia
  check (num_nonnulls(salida_id, division_id, cubierta_id) <= 1
         and (tipo::text <> 'devolucion' or num_nonnulls(salida_id, division_id, cubierta_id) = 1));

alter table public.salidas enable row level security;
alter table public.cubiertas enable row level security;
revoke all on public.salidas, public.cubiertas from anon, authenticated;

create function public.ve_salida(p_salida uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.salidas x
     where x.id = p_salida
       and (public.es_miembro(x.san_id)
            or exists (select 1 from public.miembros m
                        where m.id in (x.miembro_id, x.toma_miembro_id) and m.persona_id = auth.uid())));
$$;
create policy salidas_ver on public.salidas for select to authenticated using (public.ve_salida(id));
grant select on public.salidas, public.cubiertas to authenticated;

alter table public.divisiones drop constraint divisiones_estado_check;
alter table public.divisiones add constraint divisiones_estado_check
  check (estado = any (array['esperando', 'aceptada_por_persona', 'aceptada', 'rechazada', 'no_aceptada', 'cancelada', 'pendiente_cuadre', 'por_devolver']));
drop index public.divisiones_una_abierta;
create unique index divisiones_una_abierta on public.divisiones (miembro_id)
  where estado = any (array['esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver']);

alter table public.movimientos_sorteo drop constraint movimientos_sorteo_tipo_check;
alter table public.movimientos_sorteo add constraint movimientos_sorteo_tipo_check
  check (tipo in ('fecha', 'numeros', 'turno_fijo', 'entra', 'sale', 'cambio_aprobado', 'pedido_por', 'salida'));

-- =====================================================================
-- Una segunda fecha solo nace por tomar_numero, y solo para quien organiza
-- =====================================================================
alter table public.cobros add column tomado_de uuid references public.miembros (id);
create index cobros_tomado_de_idx on public.cobros (tomado_de);
drop index public.cobros_un_cobro_por_miembro;
create unique index cobros_un_cobro_por_miembro on public.cobros (miembro_id) where tomado_de is null;

create function public.cobro_tomado_solo_organiza() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.tomado_de is not null and not exists (
    select 1 from public.fechas f join public.sanes s on s.id = f.san_id
      join public.miembros m on m.id = new.miembro_id and m.san_id = s.id and m.persona_id = s.organizadora_id
     where f.id = new.fecha_id
  ) then
    raise exception 'Un cobro tomado solo puede ser de quien organiza el san';
  end if;
  return new;
end;
$$;
create trigger cobro_tomado_solo_organiza before insert or update on public.cobros
  for each row execute function public.cobro_tomado_solo_organiza();

-- =====================================================================
-- estado_cuotas: la cuota cubierta cuenta como pagada y se enseña la deuda con quien cubrió
-- =====================================================================
create function public.ve_cubierta(p_cubierta uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.cubiertas u join public.miembros m on m.id in (u.deudor_miembro_id, u.cubre_miembro_id, u.cobra_miembro_id)
                  where u.id = p_cubierta and m.persona_id = auth.uid());
$$;

-- Lo cubierto y ya recibido de una cuota (lo ve cualquiera del san: explica por qué está al día, sin decir quién debe a quién).
create function public.cubierto_de(p_fecha uuid, p_miembro uuid) returns bigint
language sql stable security definer set search_path = '' as $$
  select coalesce(sum(u.monto), 0) from public.cubiertas u
   where u.fecha_id = p_fecha and u.deudor_miembro_id = p_miembro
     and (u.pago_id is null or exists (select 1 from public.pagos pu where pu.id = u.pago_id and pu.estado = 'confirmado'))
     and public.es_miembro(u.san_id);
$$;

create or replace view public.estado_cuotas with (security_invoker = true) as
 SELECT f.san_id,
    f.id AS fecha_id,
    f.n,
    f.fecha,
    m.id AS miembro_id,
    m.nombre,
    d.debe,
    (COALESCE(p.enviado, (0)::bigint))::integer AS enviado,
    (COALESCE(p.confirmado, (0)::bigint) + COALESCE(cu.cubierto, (0)::bigint))::integer AS confirmado,
    ((COALESCE(p.confirmado, (0)::bigint) + COALESCE(cu.cubierto, (0)::bigint)) >= d.debe) AS al_dia,
    d.bruto,
    d.cuota_propia,
    d.ganancia,
    (
        CASE
            WHEN (d.bruto > 0) THEN GREATEST((d.bruto - d.cuota_propia), 0)
            ELSE 0
        END - d.ganancia) AS neto,
    (COALESCE(cu.cubierto, (0)::bigint))::integer AS cubierto,
    (COALESCE(cu2.deuda, (0)::bigint))::integer AS debe_a_quien_cubrio
   FROM ((((fechas f
     JOIN sanes s ON ((s.id = f.san_id)))
     JOIN miembros m ON (((m.san_id = f.san_id) AND (m.estado = 'activo'::estado_miembro))))
     CROSS JOIN LATERAL ( SELECT (GREATEST((((s.cuota)::numeric * m.numeros) - (COALESCE(k.numeros, (0)::numeric) * (((s.cupo * s.cuota) / s.numeros_por_fecha))::numeric)), (0)::numeric))::integer AS debe,
            ((COALESCE(k.numeros, (0)::numeric) * (((s.cupo * s.cuota) / s.numeros_por_fecha))::numeric))::integer AS bruto,
            (((s.cuota)::numeric * m.numeros))::integer AS cuota_propia,
                CASE
                    WHEN ((m.rol = 'organizadora'::rol_miembro) OR (k.via IS DISTINCT FROM 'directo'::via_pago)) THEN 0
                    ELSE (floor((((COALESCE(k.numeros, (0)::numeric) * (((s.cupo)::numeric * (s.cuota)::numeric) / (s.numeros_por_fecha)::numeric)) * (s.ganancia_pct)::numeric) / (100)::numeric)))::integer
                END AS ganancia
           FROM ( SELECT sum(c.numeros) AS numeros,
                    min((c.via)::text) AS via_t,
                    (array_agg(c.via))[1] AS via
                   FROM cobros c
                  WHERE ((c.fecha_id = f.id) AND (c.miembro_id = m.id))) k) d)
     LEFT JOIN LATERAL ( SELECT sum(pg.monto) FILTER (WHERE (pg.estado = 'enviado'::estado_pago)) AS enviado,
            sum(pg.monto) FILTER (WHERE (pg.estado = 'confirmado'::estado_pago)) AS confirmado
           FROM pagos pg
          WHERE ((pg.fecha_id = f.id) AND (pg.de_miembro_id = m.id) AND (pg.tipo = 'cuota'::tipo_pago) AND (pg.cubierta_id IS NULL))) p ON (true))
     LEFT JOIN LATERAL ( SELECT public.cubierto_de(f.id, m.id) AS cubierto) cu ON (true)
     LEFT JOIN LATERAL ( SELECT sum(u.monto) AS deuda FROM cubiertas u WHERE u.fecha_id = f.id AND u.deudor_miembro_id = m.id AND u.estado = 'abierta') cu2 ON (true);

-- =====================================================================
-- Piezas internas
-- =====================================================================
create function public.org_miembro(p_san uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select m.id from public.miembros m join public.sanes s on s.id = m.san_id and s.organizadora_id = m.persona_id
   where m.san_id = p_san;
$$;

-- Orden de bloqueos (para que no haya abrazo mortal): SIEMPRE primero las filas de `miembros` implicadas,
-- en orden de id, después la fila de `salidas` / `divisiones` y al final los pagos. Quien paga, quien revisa,
-- quien devuelve y quien aplica o cancela una salida toman el mismo bloqueo sobre quien sale: no puede entrar
-- una cuota entre la cuenta y el traspaso de lo pagado.
create function public.bloquear_miembros(p_ids uuid[]) returns void
language sql security definer set search_path = '' as $$
  select 1 from public.miembros m where m.id = any (p_ids) order by m.id for no key update;
$$;

create function public.bloquear_salida(p_salida uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare x public.salidas;
begin
  select * into x from public.salidas where id = p_salida;
  if not found then return; end if;
  perform public.bloquear_miembros(array_remove(array[x.miembro_id, x.toma_miembro_id], null));
  perform 1 from public.salidas where id = p_salida for update;
end;
$$;

-- Lo que alguien tiene confirmado en cuotas (sin las que puso quien organiza al cubrir).
create function public.cuotas_confirmadas(p_miembro uuid) returns integer
language sql stable security definer set search_path = '' as $$
  select coalesce(sum(g.monto), 0)::integer from public.pagos g
   where g.de_miembro_id = p_miembro and g.tipo = 'cuota' and g.estado = 'confirmado' and g.cubierta_id is null;
$$;

create function public.fecha_de_cobro(p_miembro uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select c.fecha_id from public.cobros c where c.miembro_id = p_miembro and c.tomado_de is null limit 1;
$$;

-- Pasa lo ya pagado (todo, o una parte si se divide) a quien se queda con el número.
create function public.heredar_cuotas(p_de uuid, p_a uuid, p_parte numeric, p_total numeric) returns void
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
                                nota, heredado, heredado_de)
      values (g.fecha_id, p_a, g.para_miembro_id, 'cuota', v_parte::integer, 'confirmado', g.enviado, g.revisado_por, g.revisado,
              'Parte heredada al dividir', true, coalesce(g.heredado_de, g.de_miembro_id));
    end if;
  end loop;
end;
$$;

create function public.descartar_invitado(p_miembro uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_miembro is null then return; end if;
  begin
    delete from public.miembros where id = p_miembro and estado = 'invitado' and rol <> 'organizadora';
  exception when foreign_key_violation then
    update public.miembros set estado = 'rechazo' where id = p_miembro and estado = 'invitado';
  end;
end;
$$;

-- =====================================================================
-- Salir antes de cobrar y sacar
-- =====================================================================
create function public.pedir_salida(p_san uuid, p_miembro uuid default null) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  m public.miembros;
  k record;
  v_es_org boolean;
  v_id uuid;
  v_cubre uuid;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found then raise exception 'Ese san no existe'; end if;
  v_es_org := public.es_organizadora(p_san);
  if p_miembro is null then
    select * into m from public.miembros x where x.san_id = p_san and x.persona_id = auth.uid() and x.estado in ('activo', 'salio');
  else
    select * into m from public.miembros x where x.id = p_miembro and x.san_id = p_san;
  end if;
  if m.id is null then raise exception 'No eres miembro de este san'; end if;
  perform public.bloquear_miembros(array[m.id]);
  if m.persona_id is distinct from auth.uid() and not v_es_org then
    raise exception 'Solo quien organiza saca a otra persona del san';
  end if;
  if s.estado <> 'activo' then raise exception 'El san no está andando'; end if;
  if s.orden = 'rifa_cada_entrega' then
    raise exception 'En un san que se rifa todavía no se puede salir a mitad.';
  end if;
  if m.estado <> 'activo' then raise exception 'Esa persona ya no está en el san'; end if;
  if m.rol = 'organizadora' then raise exception 'Quien organiza no puede salir del san.'; end if;
  select c.id, c.fecha_id, f.fecha, f.entregada into k from public.cobros c join public.fechas f on f.id = c.fecha_id
   where c.miembro_id = m.id and c.tomado_de is null;
  if k.id is null then raise exception 'Esa persona todavía no tiene fecha de cobro'; end if;
  if k.entregada or k.fecha <= current_date then
    raise exception 'Ya cobraste: no puedes salir. Sigues pagando tus cuotas.';
  end if;
  if exists (select 1 from public.estado_cuotas e
              where e.miembro_id = m.id and e.fecha <= current_date and e.debe > 0 and e.confirmado + e.enviado < e.debe) then
    raise exception 'Págala antes de salir.';
  end if;
  if exists (select 1 from public.pagos g where g.para_miembro_id = m.id and g.fecha_id = k.fecha_id
               and g.estado in ('enviado', 'confirmado') and g.tipo::text <> 'devolucion') then
    raise exception 'Ya te pagaron cuotas de tu fecha: no puedes salir.';
  end if;
  select cb.cubre_miembro_id into v_cubre from public.cubiertas cb where cb.deudor_miembro_id = m.id and cb.estado = 'abierta' limit 1;
  if v_cubre is not null then
    raise exception 'Le debes una cuota a %: págasela antes de salir.', (select mm.nombre from public.miembros mm where mm.id = v_cubre);
  end if;
  if exists (select 1 from public.divisiones d where d.miembro_id = m.id
             and d.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver')) then
    raise exception 'Primero resuelve la división abierta.';
  end if;
  begin
    insert into public.salidas (san_id, miembro_id, pedida_por) values (p_san, m.id, auth.uid()) returning id into v_id;
  exception when unique_violation then
    raise exception 'Ya hay una salida abierta para esa persona.';
  end;
  perform public.aviso(s.organizadora_id, 'salida_pedida',
    format('%s quiere salir de %s: hay que buscar quién tome su número', m.nombre, s.nombre),
    jsonb_build_object('salida_id', v_id, 'san_id', p_san));
  return v_id;
end;
$$;

create function public.tomar_numero(p_salida uuid, p_nombre text default null, p_telefono text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare
  x public.salidas;
  s public.sanes;
  l public.miembros;
  v_tel text;
  v_persona uuid;
  v_nuevo uuid;
begin
  perform public.quien();
  perform public.bloquear_salida(p_salida);
  select * into x from public.salidas where id = p_salida for update;
  if not found then raise exception 'Esa salida no existe'; end if;
  if not public.es_organizadora(x.san_id) then raise exception 'Solo quien organiza decide quién toma el número'; end if;
  if x.estado <> 'buscando' then raise exception 'Esa salida ya no está buscando quién tome el número'; end if;
  select * into s from public.sanes where id = x.san_id for update;
  select * into l from public.miembros where id = x.miembro_id;
  if nullif(trim(coalesce(p_nombre, '')), '') is null and nullif(trim(coalesce(p_telefono, '')), '') is null then
    -- «Lo tomo yo»: quien organiza, aunque ya cobre en otra fecha
    update public.salidas set toma_miembro_id = public.org_miembro(x.san_id), estado = 'por_devolver', actualizada = clock_timestamp()
     where id = x.id;
  else
    if nullif(trim(coalesce(p_nombre, '')), '') is null then raise exception 'Ponle un nombre a quien toma el número'; end if;
    if nullif(trim(coalesce(p_telefono, '')), '') is null then raise exception 'Falta el teléfono'; end if;
    v_tel := public.telefono_o_error(p_telefono);
    v_persona := public.persona_por_telefono(v_tel);
    if exists (
      select 1 from public.miembros_contacto c join public.miembros o on o.id = c.miembro_id
       where o.san_id = x.san_id and c.telefono = v_tel and o.estado in ('invitado', 'activo')
    ) or (v_persona is not null and exists (
      select 1 from public.miembros o where o.san_id = x.san_id and o.persona_id = v_persona and o.estado in ('invitado', 'activo')
    )) then
      raise exception 'Ya cobra en otra fecha de este san: busca a otra persona.';
    end if;
    begin
      v_nuevo := public.agregar_invitado(x.san_id, p_nombre, v_tel, l.numeros, v_persona);
    exception when unique_violation then
      raise exception 'Esa persona ya estuvo en este san: busca a otra persona.';
    end;
    update public.salidas set toma_miembro_id = v_nuevo, estado = 'esperando_persona', actualizada = clock_timestamp()
     where id = x.id;
    perform public.aviso(v_persona, 'salida_para_ti',
      format('Te proponen tomar el número de %s en %s', l.nombre, s.nombre),
      jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  end if;
  perform public.aviso(l.persona_id, 'salida_con_quien_toma',
    format('Ya hay quién tome tu número en %s: falta que te devuelva lo que pagaste', s.nombre),
    jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.evaluar_salida(x.id);
end;
$$;

create function public.responder_salida(p_salida uuid, p_acepta boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  x public.salidas;
  s public.sanes;
  t public.miembros;
begin
  perform public.quien();
  perform public.bloquear_salida(p_salida);
  select * into x from public.salidas where id = p_salida for update;
  if not found then raise exception 'Esa salida no existe'; end if;
  if x.estado <> 'esperando_persona' then raise exception 'Esa salida ya no espera tu respuesta'; end if;
  select * into t from public.miembros where id = x.toma_miembro_id;
  if not (t.persona_id = auth.uid()
          or (t.persona_id is null and exists (select 1 from public.miembros_contacto c
                                                where c.miembro_id = t.id and c.telefono is not distinct from public.mi_telefono()))) then
    raise exception 'Esa salida no es para ti';
  end if;
  if p_acepta is null then raise exception 'Falta tu respuesta'; end if;
  select * into s from public.sanes where id = x.san_id;
  if not p_acepta then
    update public.salidas set toma_miembro_id = null, estado = 'buscando', actualizada = clock_timestamp() where id = x.id;
    perform public.descartar_invitado(t.id);
    perform public.aviso(s.organizadora_id, 'salida_rechazada',
      format('%s no aceptó tomar el número en %s', t.nombre, s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
    return;
  end if;
  if exists (select 1 from public.miembros o where o.san_id = x.san_id and o.persona_id = auth.uid() and o.id <> t.id) then
    raise exception 'Ya cobra en otra fecha de este san: busca a otra persona.';
  end if;
  -- sigue invitada hasta que la salida se aplique: así cancelar no deja a nadie activo sin cobro
  update public.miembros set persona_id = auth.uid() where id = t.id;
  update public.salidas set estado = 'por_devolver', actualizada = clock_timestamp() where id = x.id;
  perform public.aviso(s.organizadora_id, 'salida_aceptada',
    format('%s aceptó tomar el número en %s', t.nombre, s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.evaluar_salida(x.id);
end;
$$;

create function public.cuenta_de_salida(p_salida uuid) returns table(monto integer, devuelto integer, falta integer)
language plpgsql stable security definer set search_path = '' as $$
declare x public.salidas; v_monto integer; v_dev integer;
begin
  perform public.quien();
  select * into x from public.salidas where id = p_salida;
  if not found or not public.ve_salida(p_salida) then raise exception 'Esa salida no existe'; end if;
  v_monto := public.cuotas_confirmadas(x.miembro_id);
  select coalesce(sum(g.monto), 0)::integer into v_dev from public.pagos g
   where g.salida_id = p_salida and g.estado = 'confirmado';
  return query select v_monto, v_dev, greatest(v_monto - v_dev, 0);
end;
$$;

create function public.pagar_devolucion(p_salida uuid, p_monto integer, p_captura_path text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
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
  if p_monto > v_falta then raise exception 'El monto pasa lo que falta devolver (RD$%)', v_falta; end if;
  insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path, salida_id)
  values (public.fecha_de_cobro(l.id), t.id, l.id, 'devolucion', p_monto, 'enviado', p_captura_path, p_salida)
  returning id into v_pago;
  perform public.aviso(l.persona_id, 'pago_enviado', format('%s te devolvió RD$%s', t.nombre, p_monto),
    jsonb_build_object('pago_id', v_pago, 'san_id', x.san_id));
  return v_pago;
end;
$$;

create function public.cancelar_salida(p_salida uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare x public.salidas; l public.miembros; s public.sanes;
begin
  perform public.quien();
  perform public.bloquear_salida(p_salida);
  select * into x from public.salidas where id = p_salida for update;
  if not found then raise exception 'Esa salida no existe'; end if;
  select * into l from public.miembros where id = x.miembro_id;
  if not (x.pedida_por = auth.uid() or public.es_organizadora(x.san_id)) then
    raise exception 'Solo quien la pidió o quien organiza cancela la salida';
  end if;
  if x.estado not in ('buscando', 'esperando_persona', 'por_devolver') then
    raise exception 'Esa salida ya no se puede cancelar';
  end if;
  if exists (select 1 from public.pagos g where g.salida_id = p_salida and g.estado = 'confirmado') then
    raise exception 'Ya hay dinero devuelto: no se puede cancelar.';
  end if;
  select * into s from public.sanes where id = x.san_id;
  update public.pagos set estado = 'rechazado', nota = 'Salida cancelada', revisado = now()
   where salida_id = p_salida and estado = 'enviado';
  if x.toma_miembro_id is distinct from public.org_miembro(x.san_id) then
    perform public.descartar_invitado(x.toma_miembro_id);
  end if;
  update public.salidas set estado = 'cancelada', actualizada = clock_timestamp(), resuelta = clock_timestamp() where id = x.id;
  perform public.aviso(s.organizadora_id, 'salida_cancelada', format('Se canceló la salida de %s en %s', l.nombre, s.nombre),
    jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.aviso(l.persona_id, 'salida_cancelada', format('Se canceló tu salida de %s', s.nombre),
    jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
end;
$$;

-- Se aplica sola cuando lo devuelto es igual a lo confirmado y no queda nada por revisar.
create function public.evaluar_salida(p_salida uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare x public.salidas; v_monto integer; v_dev integer;
begin
  perform public.bloquear_salida(p_salida);
  select * into x from public.salidas where id = p_salida for update;
  if not found or x.estado <> 'por_devolver' then return; end if;
  -- otra vez, por si algo entró mientras tanto: no se aplica con dinero a nombre de quien sale ni con una cubierta sin devolver
  if exists (select 1 from public.pagos g join public.cobros k on k.fecha_id = g.fecha_id and k.miembro_id = x.miembro_id and k.tomado_de is null
              where g.para_miembro_id = x.miembro_id and g.estado in ('enviado', 'confirmado') and g.tipo::text <> 'devolucion') then
    return;
  end if;
  if exists (select 1 from public.cubiertas cb where cb.deudor_miembro_id = x.miembro_id and cb.estado = 'abierta') then return; end if;
  if exists (select 1 from public.pagos g where g.de_miembro_id = x.miembro_id and g.tipo = 'cuota'
               and g.estado in ('pendiente', 'enviado') and g.cubierta_id is null) then
    return;
  end if;
  v_monto := public.cuotas_confirmadas(x.miembro_id);
  select coalesce(sum(g.monto), 0)::integer into v_dev from public.pagos g where g.salida_id = p_salida and g.estado = 'confirmado';
  if v_dev <> v_monto then return; end if;
  perform public.aplicar_salida(p_salida);
end;
$$;

create function public.aplicar_salida(p_salida uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  x public.salidas;
  s public.sanes;
  l public.miembros;
  t public.miembros;
  k public.cobros;
begin
  perform public.bloquear_salida(p_salida);
  select * into x from public.salidas where id = p_salida for update;
  select * into s from public.sanes where id = x.san_id for update;
  select * into l from public.miembros where id = x.miembro_id;
  select * into t from public.miembros where id = x.toma_miembro_id;
  select * into k from public.cobros where miembro_id = l.id and tomado_de is null;
  perform set_config('misan.tipo_mov', 'salida', true);
  perform public.heredar_cuotas(l.id, t.id, 1, 1);
  if t.rol = 'organizadora' then
    if exists (select 1 from public.cobros c where c.fecha_id = k.fecha_id and c.miembro_id = t.id) then
      update public.cobros set numeros = numeros + k.numeros where fecha_id = k.fecha_id and miembro_id = t.id;
      delete from public.cobros where id = k.id;
    else
      update public.cobros set miembro_id = t.id, tomado_de = l.id where id = k.id;
    end if;
    update public.miembros set numeros = numeros + l.numeros where id = t.id;
  else
    update public.miembros set estado = 'activo', unido = now() where id = t.id;
    update public.cobros set miembro_id = t.id where id = k.id;
  end if;
  update public.miembros set estado = 'salio' where id = l.id;
  update public.salidas set estado = 'aplicada', actualizada = clock_timestamp(), resuelta = clock_timestamp() where id = x.id;
  perform set_config('misan.tipo_mov', '', true);
  perform public.aviso(l.persona_id, 'salida_aplicada', format('Saliste de %s: ya te devolvieron lo que pagaste', s.nombre),
    jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.aviso(t.persona_id, 'salida_aplicada', format('Ahora el número de %s en %s es tuyo', l.nombre, s.nombre),
    jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.aviso(s.organizadora_id, 'salida_aplicada', format('%s salió de %s', l.nombre, s.nombre),
    jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
end;
$$;

-- =====================================================================
-- «La cubro yo»
-- =====================================================================
create function public.cubrir_cuota(p_fecha uuid, p_miembro uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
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
    if v_parte <> trunc(v_parte) then raise exception 'La cuenta no da pesos enteros.'; end if;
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
      perform public.aviso((select persona_id from public.miembros where id = c.para), 'pago_enviado',
        format('%s te envió RD$%s por la cuota de %s', (select nombre from public.miembros where id = v_org), v_parte::integer, m.nombre),
        jsonb_build_object('pago_id', v_pago, 'san_id', f.san_id));
    end if;
  end loop;
  if v_primera is null then raise exception 'Esa cuota no se puede cubrir'; end if;
  perform public.aviso(m.persona_id, 'cuota_cubierta',
    format('%s cubrió tu cuota: ahora se la debes a esa persona', (select nombre from public.miembros where id = v_org)),
    jsonb_build_object('cubierta_id', v_primera, 'san_id', f.san_id));
  return v_primera;
end;
$$;

create function public.devolver_cubierta(p_cubierta uuid, p_captura_path text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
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
  perform public.aviso((select persona_id from public.miembros where id = u.cubre_miembro_id), 'pago_enviado',
    format('%s te devolvió RD$%s', d.nombre, u.monto), jsonb_build_object('pago_id', v_pago, 'san_id', u.san_id));
  return v_pago;
end;
$$;

-- =====================================================================
-- Dividir con el san andando
-- =====================================================================
-- Lo que la persona nueva le debe a quien divide: su parte de lo ya pagado.
create function public.partes_division(p_division uuid) returns table(pago_id uuid, parte integer)
language plpgsql stable security definer set search_path = '' as $$
declare d public.divisiones; k public.cobros; v numeric; g record;
begin
  select * into d from public.divisiones where id = p_division;
  select * into k from public.cobros where miembro_id = d.miembro_id and tomado_de is null;
  for g in select x.id, x.monto from public.pagos x
            where x.de_miembro_id = d.miembro_id and x.tipo = 'cuota' and x.estado = 'confirmado' and x.cubierta_id is null loop
    v := g.monto * d.numeros / k.numeros;
    if v <> trunc(v) then raise exception 'La cuenta no da pesos enteros.'; end if;
    pago_id := g.id; parte := v::integer; return next;
  end loop;
end;
$$;

create function public.cuenta_de_division(p_division uuid) returns table(monto integer, devuelto integer, falta integer)
language plpgsql stable security definer set search_path = '' as $$
declare d public.divisiones; v_monto integer; v_dev integer;
begin
  perform public.quien();
  select * into d from public.divisiones where id = p_division;
  if not found or not (public.es_miembro(d.san_id) or d.persona_id = auth.uid()) then raise exception 'Esa división no existe'; end if;
  select coalesce(sum(p.parte), 0)::integer into v_monto from public.partes_division(p_division) p;
  select coalesce(sum(g.monto), 0)::integer into v_dev from public.pagos g where g.division_id = p_division and g.estado = 'confirmado';
  return query select v_monto, v_dev, greatest(v_monto - v_dev, 0);
end;
$$;

create function public.iniciar_division_activa(p_division uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare d public.divisiones; s public.sanes; m public.miembros; v_nuevo uuid;
begin
  select * into d from public.divisiones where id = p_division for update;
  select * into s from public.sanes where id = d.san_id for update;
  select * into m from public.miembros where id = d.miembro_id;
  if m.numeros - d.numeros <= 0 then raise exception 'Tu parte ya no alcanza para dividirla'; end if;
  if exists (select 1 from public.miembros o where o.san_id = s.id and o.persona_id = d.persona_id) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  perform 1 from public.partes_division(p_division);   -- falla si la cuenta no da pesos enteros
  v_nuevo := public.agregar_invitado(s.id, d.nombre, d.telefono, d.numeros, d.persona_id);
  update public.divisiones set estado = 'por_devolver', nuevo_miembro_id = v_nuevo, actualizada = now() where id = d.id;
  perform public.aviso(m.persona_id, 'division_por_devolver',
    format('La división en %s sigue: %s tiene que pagarte su parte de lo ya pagado', s.nombre, d.nombre),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(d.persona_id, 'division_por_devolver',
    format('Para entrar a %s tienes que pagar tu parte de lo ya pagado', s.nombre),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.evaluar_division(d.id);
end;
$$;

create function public.pagar_devolucion_division(p_division uuid, p_monto integer, p_captura_path text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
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
  if p_monto > v_falta then raise exception 'El monto pasa lo que falta pagar (RD$%)', v_falta; end if;
  insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path, division_id)
  values (public.fecha_de_cobro(d.miembro_id), d.nuevo_miembro_id, d.miembro_id, 'devolucion', p_monto, 'enviado', p_captura_path, p_division)
  returning id into v_pago;
  perform public.aviso((select persona_id from public.miembros where id = d.miembro_id), 'pago_enviado',
    format('%s te envió RD$%s por su parte', d.nombre, p_monto), jsonb_build_object('pago_id', v_pago, 'san_id', d.san_id));
  return v_pago;
end;
$$;

create function public.evaluar_division(p_division uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare d public.divisiones; v_monto integer; v_dev integer;
begin
  select * into d from public.divisiones where id = p_division;
  if not found or d.estado <> 'por_devolver' then return; end if;
  perform public.bloquear_miembros(array_remove(array[d.miembro_id, d.nuevo_miembro_id], null));
  select * into d from public.divisiones where id = p_division for update;
  if d.estado <> 'por_devolver' then return; end if;
  if exists (select 1 from public.pagos g where g.de_miembro_id = d.miembro_id and g.tipo = 'cuota'
               and g.estado in ('pendiente', 'enviado') and g.cubierta_id is null) then
    return;
  end if;
  select coalesce(sum(p.parte), 0)::integer into v_monto from public.partes_division(p_division) p;
  select coalesce(sum(g.monto), 0)::integer into v_dev from public.pagos g where g.division_id = p_division and g.estado = 'confirmado';
  if v_dev <> v_monto then return; end if;
  perform public.cerrar_division(p_division);
end;
$$;

create function public.cerrar_division(p_division uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare d public.divisiones; s public.sanes; m public.miembros; k public.cobros;
begin
  select * into d from public.divisiones where id = p_division for update;
  select * into s from public.sanes where id = d.san_id for update;
  select * into m from public.miembros where id = d.miembro_id;
  select * into k from public.cobros where miembro_id = m.id and tomado_de is null;
  perform public.heredar_cuotas(m.id, d.nuevo_miembro_id, d.numeros, k.numeros);
  update public.miembros set numeros = numeros - d.numeros where id = m.id;
  update public.miembros set estado = 'activo', persona_id = d.persona_id, unido = now() where id = d.nuevo_miembro_id;
  update public.cobros set numeros = numeros - d.numeros where id = k.id;
  insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido, pedido_por)
  values (k.fecha_id, d.nuevo_miembro_id, d.numeros, k.via, k.pedido, k.pedido_por);
  update public.divisiones set estado = 'aceptada', actualizada = now(), resuelta = now() where id = d.id;
  perform public.aviso(m.persona_id, 'division_aceptada', format('Listo: dividiste tu número en %s', s.nombre),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(d.persona_id, 'division_aceptada',
    format('Ya estás en %s con %s número(s)', s.nombre, public.num_txt(d.numeros)),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(s.organizadora_id, 'division_aceptada', format('%s entró a %s al dividir un número', d.nombre, s.nombre),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
end;
$$;

-- Después de revisar un pago: lo que estaba esperando dinero se aplica solo.
create function public.evaluar_pagos_san(p_san uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id from public.salidas where san_id = p_san and estado = 'por_devolver' loop
    perform public.evaluar_salida(r.id);
  end loop;
  for r in select id from public.divisiones where san_id = p_san and estado = 'por_devolver' loop
    perform public.evaluar_division(r.id);
  end loop;
  update public.cubiertas u set estado = 'saldada', saldada = clock_timestamp()
   where u.san_id = p_san and u.estado = 'abierta'
     and exists (select 1 from public.pagos g where g.cubierta_id = u.id and g.tipo = 'devolucion' and g.estado = 'confirmado');
end;
$$;

-- =====================================================================
-- Cuadre
-- =====================================================================
-- Usa EXACTAMENTE la cuenta de `estado_cuotas` (la misma que cobra `enviar_pago`): lo que cada quien debía pagar es su `debe`,
-- y lo que debía cobrar quien cobra es su `bruto` menos su propia cuota. Ningún reparto propio, ningún redondeo.
create function public.cuadre_calculo(p_san uuid)
returns table(miembro_id uuid, nombre text, pagado integer, cobrado integer, debia_pagar integer, debia_cobrar integer, saldo integer)
language plpgsql stable security definer set search_path = '' as $$
declare v_org uuid := public.org_miembro(p_san);
begin
  return query
  with ec as (
    select e.fecha_id, e.miembro_id as mid, e.debe, e.bruto, e.cuota_propia, e.ganancia,
           (select min(c.via::text) from public.cobros c where c.fecha_id = e.fecha_id and c.miembro_id = e.miembro_id) as via
      from public.estado_cuotas e
     where e.san_id = p_san and e.fecha <= current_date
       and exists (select 1 from public.cobros c where c.fecha_id = e.fecha_id)
  ),
  cob as (select ec.fecha_id, ec.mid, ec.via, greatest(ec.bruto - ec.cuota_propia, 0)::numeric as neto from ec where ec.bruto > 0),
  ob as (
    select ec.mid, ec.debe::numeric as pagar, 0::numeric as cobrar from ec
    union all select cob.mid, 0, cob.neto from cob
    union all select v_org, cob.neto, cob.neto from cob where cob.via <> 'directo' and cob.mid <> v_org
    union all select ec.mid, ec.ganancia::numeric, 0 from ec where ec.ganancia > 0
    union all select v_org, 0, ec.ganancia::numeric from ec where ec.ganancia > 0
  ),
  obs as (select ob.mid, sum(ob.pagar) as pagar, sum(ob.cobrar) as cobrar from ob group by ob.mid),
  din as (
    select coalesce(g.heredado_de, g.de_miembro_id) as mid, g.monto::numeric as pagado, 0::numeric as cobrado
      from public.pagos g join public.fechas f on f.id = g.fecha_id
     where f.san_id = p_san and g.estado = 'confirmado' and (g.tipo::text = 'devolucion' or f.fecha <= current_date)
    union all
    select g.para_miembro_id, 0, g.monto::numeric
      from public.pagos g join public.fechas f on f.id = g.fecha_id
     where f.san_id = p_san and g.estado = 'confirmado' and (g.tipo::text = 'devolucion' or f.fecha <= current_date)
  ),
  dins as (select din.mid, sum(din.pagado) as pagado, sum(din.cobrado) as cobrado from din group by din.mid),
  fila as (
    select m.id as mid, m.nombre as nom, m.estado,
           coalesce(d.pagado, 0) as pagado, coalesce(d.cobrado, 0) as cobrado,
           coalesce(o.pagar, 0) as pagar, coalesce(o.cobrar, 0) as cobrar
      from public.miembros m left join dins d on d.mid = m.id left join obs o on o.mid = m.id
     where m.san_id = p_san
  )
  select fila.mid, fila.nom, fila.pagado::integer, fila.cobrado::integer, fila.pagar::integer, fila.cobrar::integer,
         ((fila.cobrado - fila.pagado) - (fila.cobrar - fila.pagar))::integer
    from fila
   where fila.estado in ('activo', 'salio') or fila.pagado <> 0 or fila.cobrado <> 0 or fila.pagar <> 0 or fila.cobrar <> 0
   order by fila.nom, fila.mid;
end;
$$;

create function public.cuadre_san(p_san uuid)
returns table(miembro_id uuid, nombre text, pagado integer, cobrado integer, debia_pagar integer, debia_cobrar integer, saldo integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not public.es_organizadora(p_san) then raise exception 'Solo quien organiza ve el cuadre'; end if;
  return query select * from public.cuadre_calculo(p_san);
end;
$$;

create function public.mi_cuadre(p_san uuid)
returns table(miembro_id uuid, nombre text, pagado integer, cobrado integer, debia_pagar integer, debia_cobrar integer, saldo integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.quien();
  if not exists (select 1 from public.miembros m where m.san_id = p_san and m.persona_id = auth.uid() and m.estado in ('activo', 'salio')) then
    raise exception 'No eres miembro de este san';
  end if;
  return query select c.* from public.cuadre_calculo(p_san) c
    where c.miembro_id in (select m.id from public.miembros m where m.san_id = p_san and m.persona_id = auth.uid());
end;
$$;

create policy cubiertas_ver on public.cubiertas for select to authenticated using (public.ve_cubierta(id));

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
       set monto = p_monto, estado = 'enviado', enviado = now(),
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

create or replace function public.revisar_pago(p_pago uuid, p_estado estado_pago)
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
  select f.san_id into v_san from public.fechas f where f.id = g.fecha_id;
  -- Revisa quien recibe: el que cobra (directo) o la organizadora (cuando cobra por ella).
  select m.persona_id into v_para_persona from public.miembros m where m.id = g.para_miembro_id;
  if v_para_persona is distinct from auth.uid() then
    raise exception 'Solo quien recibe el pago lo puede revisar';
  end if;
  if g.estado = 'confirmado' then raise exception 'Ese pago ya está confirmado'; end if;
  update public.pagos
     set estado = p_estado, revisado_por = auth.uid(), revisado = now()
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

create or replace function public.aplicar_division(p_division uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d public.divisiones;
  s public.sanes;
  m public.miembros;
  k public.cobros;
  v_nuevo uuid;
  v_dividio uuid;
begin
  select * into d from public.divisiones where id = p_division for update;
  select * into s from public.sanes where id = d.san_id for update;
  select * into m from public.miembros where id = d.miembro_id;
  select persona_id into v_dividio from public.miembros where id = d.miembro_id;
  if s.estado <> 'formando' then
    perform public.iniciar_division_activa(d.id);
    return;
  end if;
  if m.numeros - d.numeros <= 0 then raise exception 'Tu parte ya no alcanza para dividirla'; end if;
  if exists (select 1 from public.miembros o where o.san_id = s.id and o.persona_id = d.persona_id) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  update public.miembros set numeros = numeros - d.numeros where id = m.id;
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado, unido)
  values (s.id, d.persona_id, d.nombre, d.numeros, 'activo', now())
  returning id into v_nuevo;
  insert into public.miembros_contacto (miembro_id, telefono) values (v_nuevo, d.telefono);
  select * into k from public.cobros where miembro_id = m.id;
  if found then
    if k.numeros - d.numeros <= 0 then raise exception 'Tu parte ya no alcanza para dividirla'; end if;
    update public.cobros set numeros = numeros - d.numeros where id = k.id;
    insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido, pedido_por)
    values (k.fecha_id, v_nuevo, d.numeros, k.via, k.pedido, k.pedido_por);
  end if;
  update public.divisiones
     set estado = 'aceptada', nuevo_miembro_id = v_nuevo, actualizada = now(), resuelta = now()
   where id = d.id;
  perform public.aviso(v_dividio, 'division_aceptada',
    format('Listo: dividiste tu número en %s', s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(d.persona_id, 'division_aceptada',
    format('Ya estás en %s con %s número(s)', s.nombre, public.num_txt(d.numeros)),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(s.organizadora_id, 'division_aceptada',
    format('%s entró a %s al dividir un número', d.nombre, s.nombre),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
end;
$function$;

create or replace function public.cancelar_division(p_division uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d public.divisiones;
  s public.sanes;
  m public.miembros;
begin
  perform public.quien();
  select * into d from public.divisiones where id = p_division for update;
  if not found then raise exception 'Esa división no existe'; end if;
  select * into m from public.miembros where id = d.miembro_id;
  if m.persona_id is distinct from auth.uid() then raise exception 'Esa división no es tuya'; end if;
  if d.estado not in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre', 'por_devolver') then
    raise exception 'Esa división ya no se puede cancelar';
  end if;
  if exists (select 1 from public.pagos g where g.division_id = d.id and g.estado = 'confirmado') then
    raise exception 'Ya hay dinero devuelto: no se puede cancelar.';
  end if;
  select * into s from public.sanes where id = d.san_id;
  update public.pagos set estado = 'rechazado', nota = 'División cancelada', revisado = now() where division_id = d.id and estado = 'enviado';
  perform public.descartar_invitado(d.nuevo_miembro_id);
  update public.divisiones set estado = 'cancelada', actualizada = now(), resuelta = now() where id = d.id;
  perform public.aviso(s.organizadora_id, 'division_cancelada',
    format('%s canceló la división de su número en %s', m.nombre, s.nombre),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(coalesce(d.persona_id, public.persona_por_telefono(d.telefono)), 'division_cancelada',
    format('%s canceló la división del número en %s', m.nombre, s.nombre),
    jsonb_build_object('division_id', d.id, 'san_id', s.id));
end;
$function$;

create or replace function public.responder_division(p_division uuid, p_acepta boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d public.divisiones;
  s public.sanes;
  m public.miembros;
  v_persona uuid;
begin
  perform public.quien();
  select * into d from public.divisiones where id = p_division for update;
  if not found then raise exception 'Esa división no existe'; end if;
  if not public.es_organizadora(d.san_id) then raise exception 'Solo quien organiza responde divisiones'; end if;
  if d.estado in ('pendiente_cuadre', 'por_devolver') then
    if p_acepta is distinct from false then raise exception 'Esa división espera el cuadre: solo se puede rechazar'; end if;
  elsif d.estado not in ('esperando', 'aceptada_por_persona') or d.acepta_organiza is not null then
    raise exception 'Esa división ya no espera tu respuesta';
  end if;
  if p_acepta is null then raise exception 'Falta tu respuesta'; end if;
  select * into s from public.sanes where id = d.san_id;
  select * into m from public.miembros where id = d.miembro_id;
  v_persona := coalesce(d.persona_id, public.persona_por_telefono(d.telefono));
  if not p_acepta then
    if exists (select 1 from public.pagos g where g.division_id = d.id and g.estado = 'confirmado') then
      raise exception 'Ya hay dinero devuelto: no se puede rechazar.';
    end if;
    update public.pagos set estado = 'rechazado', nota = 'División no aceptada', revisado = now() where division_id = d.id and estado = 'enviado';
    perform public.descartar_invitado(d.nuevo_miembro_id);
    update public.divisiones set estado = 'no_aceptada', acepta_organiza = false,
           actualizada = now(), resuelta = now() where id = d.id;
    perform public.aviso(m.persona_id, 'division_no_aceptada',
      format('Quien organiza %s no aceptó la división de tu número', s.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
    perform public.aviso(v_persona, 'division_no_aceptada',
      format('Quien organiza %s no aceptó la división', s.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
    return;
  end if;
  update public.divisiones set acepta_organiza = true, actualizada = now() where id = d.id;
  if d.acepta_persona then
    perform public.aplicar_division(d.id);
  else
    perform public.aviso(m.persona_id, 'division_organiza_acepto',
      format('Quien organiza %s aprobó la división; falta que %s acepte', s.nombre, d.nombre),
      jsonb_build_object('division_id', d.id, 'san_id', s.id));
  end if;
end;
$function$;

create or replace function public.foto_lista(p_san uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('miembros', coalesce((
    select jsonb_agg(jsonb_build_object('miembro', m.id, 'nombre', m.nombre, 'numeros', m.numeros,
             'fijo', coalesce(c.pedido, false), 'n', f.n, 'fecha', f.fecha, 'pedido_por', c.pedido_por) order by m.id)
      from public.miembros m
      left join public.cobros c on c.miembro_id = m.id and c.tomado_de is null
      left join public.fechas f on f.id = c.fecha_id
     where m.san_id = p_san and m.estado in ('invitado', 'activo')
       and not exists (select 1 from public.salidas sx where sx.toma_miembro_id = m.id and sx.estado in ('esperando_persona', 'por_devolver'))
       and not exists (select 1 from public.divisiones dx where dx.nuevo_miembro_id = m.id and dx.estado = 'por_devolver')), '[]'::jsonb));
$function$;

create or replace function public.anotar_cambios(p_san uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  v_ahora jsonb;
  v_dif jsonb;
begin
  if coalesce(current_setting('misan.sin_anotar', true), '') = 'on' then return; end if;
  select * into s from public.sanes where id = p_san for update;
  if not found or s.foto_anotada is null or s.estado not in ('formando', 'activo') then return; end if;
  v_ahora := public.foto_lista(p_san);
  v_dif := public.diff_fotos(s.foto_anotada, v_ahora);
  if jsonb_array_length(v_dif) = 0 then return; end if;
  insert into public.movimientos_sorteo (san_id, miembro_id, tipo, nombre, de_n, a_n, de_fecha, a_fecha, detalle, por, por_nombre)
  select p_san, case when exists (select 1 from public.miembros m where m.id = (x ->> 'miembro')::uuid) then (x ->> 'miembro')::uuid end,
         case when x ->> 'tipo' in ('fecha', 'turno_fijo', 'entra', 'sale', 'numeros') and nullif(current_setting('misan.tipo_mov', true), '') is not null then current_setting('misan.tipo_mov', true) else x ->> 'tipo' end, x ->> 'nombre', (x ->> 'de_n')::smallint, (x ->> 'a_n')::smallint,
         (x ->> 'de_fecha')::date, (x ->> 'a_fecha')::date,
         jsonb_build_object('miembro', x ->> 'miembro', 'de', x -> 'de', 'a', x -> 'a'), auth.uid(),
         (select coalesce((select mm.nombre from public.miembros mm where mm.san_id = p_san and mm.persona_id = auth.uid() limit 1),
                          (select trim(pe.nombre || ' ' || pe.apellido) from public.personas pe where pe.id = auth.uid())))
    from jsonb_array_elements(v_dif) x;
  update public.sanes set foto_anotada = v_ahora where id = p_san;
end;
$function$;


revoke execute on function
  public.ve_salida(uuid), public.ve_cubierta(uuid), public.cubierto_de(uuid, uuid), public.bloquear_miembros(uuid[]), public.bloquear_salida(uuid), public.org_miembro(uuid), public.cuotas_confirmadas(uuid), public.fecha_de_cobro(uuid),
  public.heredar_cuotas(uuid, uuid, numeric, numeric), public.evaluar_salida(uuid), public.aplicar_salida(uuid),
  public.partes_division(uuid), public.iniciar_division_activa(uuid), public.evaluar_division(uuid), public.cerrar_division(uuid),
  public.evaluar_pagos_san(uuid), public.descartar_invitado(uuid), public.cuadre_calculo(uuid), public.cobro_tomado_solo_organiza(),
  public.pedir_salida(uuid, uuid), public.tomar_numero(uuid, text, text), public.responder_salida(uuid, boolean),
  public.cuenta_de_salida(uuid), public.pagar_devolucion(uuid, integer, text), public.cancelar_salida(uuid),
  public.cubrir_cuota(uuid, uuid), public.devolver_cubierta(uuid, text), public.cuenta_de_division(uuid),
  public.pagar_devolucion_division(uuid, integer, text), public.cuadre_san(uuid), public.mi_cuadre(uuid),
  public.enviar_pago(uuid, uuid, integer, text), public.revisar_pago(uuid, estado_pago), public.cancelar_division(uuid),
  public.foto_lista(uuid), public.responder_division(uuid, boolean), public.anotar_cambios(uuid), public.aplicar_division(uuid)
  from public, anon, authenticated;
grant execute on function
  public.ve_salida(uuid), public.ve_cubierta(uuid), public.cubierto_de(uuid, uuid),
  public.pedir_salida(uuid, uuid), public.tomar_numero(uuid, text, text), public.responder_salida(uuid, boolean),
  public.cuenta_de_salida(uuid), public.pagar_devolucion(uuid, integer, text), public.cancelar_salida(uuid),
  public.cubrir_cuota(uuid, uuid), public.devolver_cubierta(uuid, text), public.cuenta_de_division(uuid),
  public.pagar_devolucion_division(uuid, integer, text), public.cuadre_san(uuid), public.mi_cuadre(uuid),
  public.enviar_pago(uuid, uuid, integer, text), public.revisar_pago(uuid, estado_pago), public.cancelar_division(uuid), public.responder_division(uuid, boolean)
  to authenticated;
