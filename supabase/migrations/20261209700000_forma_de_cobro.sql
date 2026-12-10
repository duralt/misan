-- DB35: cómo cobra cada quien en cada san (transferencia o efectivo). Lo pone la persona (la app lo hace obligatorio);
-- el servidor guarda y valida. Quien paga a alguien que cobra por transferencia adjunta el comprobante.

alter table public.miembros add column forma_de_cobro text check (forma_de_cobro in ('transferencia', 'efectivo'));

-- la cuenta de cobro de la persona está completa para cobrar por transferencia
create function public.cuenta_completa(p_persona uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.cuentas_cobro c where c.persona_id = p_persona
    and nullif(trim(c.banco), '') is not null and nullif(trim(c.tipo), '') is not null and nullif(trim(c.numero), '') is not null
    and nullif(trim(c.titular), '') is not null and nullif(trim(c.documento), '') is not null);
$$;
revoke all on function public.cuenta_completa(uuid) from public, anon, authenticated;

-- ¿ya le están pagando a ese miembro? (pagos enviados o confirmados hacia él)
create function public.cobro_con_pagos(p_miembro uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.pagos p where p.para_miembro_id = p_miembro and p.estado in ('enviado', 'confirmado'));
$$;
revoke all on function public.cobro_con_pagos(uuid) from public, anon, authenticated;

create function public.elegir_forma_de_cobro(p_san uuid, p_forma text) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.miembros;
begin
  perform public.quien();
  select * into m from public.miembros x where x.san_id = p_san and x.persona_id = auth.uid() and x.estado = 'activo' for update;
  if not found then raise exception 'No eres miembro de este san'; end if;
  if p_forma is null or p_forma not in ('transferencia', 'efectivo') then raise exception 'Elige cómo vas a cobrar: transferencia o efectivo'; end if;
  if p_forma = 'transferencia' and not public.cuenta_completa(auth.uid()) then
    raise exception 'Para cobrar por transferencia pon tu banco, tipo de cuenta, número de cuenta y cédula';
  end if;
  if m.forma_de_cobro is not null and m.forma_de_cobro <> p_forma and public.cobro_con_pagos(m.id) then
    raise exception 'Ya te están pagando ese turno: no se puede cambiar cómo cobras';
  end if;
  update public.miembros set forma_de_cobro = p_forma where id = m.id;
end;
$$;
revoke all on function public.elegir_forma_de_cobro(uuid, text) from public, anon;
grant execute on function public.elegir_forma_de_cobro(uuid, text) to authenticated;

create function public.mis_formas_de_cobro()
returns table (san_id uuid, san_nombre text, miembro_id uuid, forma_de_cobro text, cuenta_completa boolean, proximo_cobro date, puedo_cambiar boolean)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  perform public.quien();
  return query
    select s.id, s.nombre, m.id, m.forma_de_cobro, public.cuenta_completa(auth.uid()),
           (select min(f.fecha) from public.cobros c join public.fechas f on f.id = c.fecha_id
             where c.miembro_id = m.id and f.fecha >= public.hoy_rd()),
           (m.forma_de_cobro is null or not public.cobro_con_pagos(m.id))
      from public.miembros m join public.sanes s on s.id = m.san_id
     where m.persona_id = auth.uid() and m.estado = 'activo' and not m.sin_app and s.estado = 'activo'
     order by s.creado;
end;
$$;
revoke all on function public.mis_formas_de_cobro() from public, anon;
grant execute on function public.mis_formas_de_cobro() to authenticated;

drop function public.cuenta_para_pagar(uuid, uuid);
CREATE OR REPLACE FUNCTION public.cuenta_para_pagar(p_fecha uuid, p_para_miembro uuid)
 RETURNS TABLE(banco text, tipo text, numero text, titular text, documento text, forma_de_cobro text)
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
  if (select pm.forma_de_cobro from public.miembros pm where pm.id = p_para_miembro) = 'efectivo' then
    return query select null::text, null::text, null::text, null::text, null::text, 'efectivo'::text;
    return;
  end if;
  return query
    select cc.banco, cc.tipo, cc.numero, cc.titular, public.enmascarar_documento(cc.documento), m.forma_de_cobro
    from public.miembros m
    join public.cuentas_cobro cc on cc.persona_id = m.persona_id
    where m.id = p_para_miembro;
  if not found then
    raise exception 'Todavía no puso su cuenta de cobro';
  end if;
end;
$function$;
revoke all on function public.cuenta_para_pagar(uuid, uuid) from public, anon;
grant execute on function public.cuenta_para_pagar(uuid, uuid) to authenticated;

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
  perform public.aviso(v_para_persona, 'pago_enviado', format('%s te envió %s · %s%s', public.nombre_corto(m.nombre), public.rd(p_monto), public.cuota_en(p_fecha, 'cuota'), case when p_captura_path is null then ' · sin comprobante' else '' end), jsonb_build_object('pago_id', v_pago, 'san_id', v_san, 'fecha_id', p_fecha));
  return v_pago;
end;
$function$;
