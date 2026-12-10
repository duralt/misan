-- DB36: textos del pulido de diseño. Sin reglas nuevas.
--  · el aviso del cambio de turno ya no usa «↔» (el iPhone lo dibuja como emoji);
--  · ninguna frase termina en un nombre corto (se evita «Yaritza M..»).
-- ver_invitacion ya devuelve `orden` y `ganancia_pct` (desde DB19/DB23): no hace falta tocarla.

CREATE OR REPLACE FUNCTION public.pedir_cambio(p_fecha_mia uuid, p_con_miembro uuid, p_fecha_suya uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_san uuid; v_san2 uuid; v_yo uuid; v_id uuid; v_msg text;
  v_org uuid; v_b record; v_estado text; v_sanombre text; v_fa date; v_fb date; v_a text; v_dato jsonb;
begin
  perform public.quien();
  select f.san_id, f.fecha into v_san, v_fa from public.fechas f where f.id = p_fecha_mia;
  select f.san_id, f.fecha into v_san2, v_fb from public.fechas f where f.id = p_fecha_suya;
  if v_san is null or v_san is distinct from v_san2 then raise exception 'Las fechas tienen que ser del mismo san'; end if;
  select m.id, public.nombre_corto(m.nombre) into v_yo, v_a from public.miembros m
   where m.san_id = v_san and m.persona_id = auth.uid() and m.estado = 'activo';
  if v_yo is null then raise exception 'No eres miembro de este san'; end if;
  if p_con_miembro = v_yo then raise exception 'No puedes cambiar contigo mismo'; end if;
  if not exists (select 1 from public.cobros c where c.fecha_id = p_fecha_mia and c.miembro_id = v_yo) then
    raise exception 'Tú no cobras en esa fecha';
  end if;
  if not exists (select 1 from public.cobros c where c.fecha_id = p_fecha_suya and c.miembro_id = p_con_miembro) then
    raise exception 'Esa persona no cobra en esa fecha';
  end if;
  v_msg := public.cambio_regla(p_fecha_mia, v_yo, p_fecha_suya, p_con_miembro, null);
  if v_msg is not null then raise exception '%', v_msg; end if;
  perform public.usar_tope('cambios');
  select m.persona_id, m.sin_app into v_b from public.miembros m where m.id = p_con_miembro;
  select s.organizadora_id into v_org from public.sanes s where s.id = v_san;
  v_estado := case when v_b.sin_app or v_b.persona_id is null then 'por_aprobar' else 'pedido' end;
  insert into public.cambios_turno (san_id, de_miembro_id, con_miembro_id, fecha_de_id, fecha_con_id, estado)
  values (v_san, v_yo, p_con_miembro, p_fecha_mia, p_fecha_suya, v_estado)
  returning id into v_id;
  v_sanombre := public.san_nombre(v_san);
  v_dato := jsonb_build_object('san_id', v_san, 'cambio_id', v_id);
  if v_estado = 'pedido' then
    perform public.aviso(v_b.persona_id, 'cambio_pedido',
      format('%s quiere cambiar su turno del %s por el tuyo del %s en %s. Responde.', v_a, public.dia_corto(v_fa), public.dia_corto(v_fb), v_sanombre), v_dato);
  elsif v_org is distinct from auth.uid() then
    perform public.aviso(v_org, 'cambio_por_aprobar',
      format('%s y %s quieren cambiar sus turnos en %s: %s por %s. Falta tu aprobación.',
             v_a, public.nombre_corto((select m.nombre from public.miembros m where m.id = p_con_miembro)), v_sanombre, public.dia_corto(v_fa), public.dia_corto(v_fb)), v_dato);
  end if;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.responder_cambio(p_cambio uuid, p_acepta boolean)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  x public.cambios_turno;
  v_org uuid; v_a_persona uuid; v_b_persona uuid; v_msg text;
begin
  perform public.quien();
  select * into x from public.cambios_turno where id = p_cambio for update;
  if not found then raise exception 'Ese cambio no existe'; end if;
  select m.persona_id into v_b_persona from public.miembros m where m.id = x.con_miembro_id;
  if v_b_persona is distinct from auth.uid() then raise exception 'Solo responde quien recibe el pedido'; end if;
  if x.estado <> 'pedido' then raise exception 'Ese cambio ya no espera tu respuesta'; end if;
  if p_acepta is null then raise exception 'Falta la respuesta'; end if;
  if not p_acepta then
    perform public.cambio_rechazar(x.id);
    return 'rechazado';
  end if;
  v_msg := public.cambio_regla(x.fecha_de_id, x.de_miembro_id, x.fecha_con_id, x.con_miembro_id, x.id);
  if v_msg is not null then raise exception '%', v_msg; end if;
  select s.organizadora_id into v_org from public.sanes s where s.id = x.san_id;
  select m.persona_id into v_a_persona from public.miembros m where m.id = x.de_miembro_id;
  update public.cambios_turno set respondido_en = now() where id = x.id;
  if v_org = v_a_persona or v_org = v_b_persona then
    perform public.cambio_cerrar(x.id);
    return 'aceptado';
  end if;
  update public.cambios_turno set estado = 'por_aprobar' where id = x.id;
  perform public.aviso(v_org, 'cambio_por_aprobar',
    format('%s y %s quieren cambiar sus turnos en %s: %s por %s. Falta tu aprobación.',
           (select public.nombre_corto(m.nombre) from public.miembros m where m.id = x.de_miembro_id),
           (select public.nombre_corto(m.nombre) from public.miembros m where m.id = x.con_miembro_id),
           public.san_nombre(x.san_id),
           public.dia_corto((select f.fecha from public.fechas f where f.id = x.fecha_de_id)),
           public.dia_corto((select f.fecha from public.fechas f where f.id = x.fecha_con_id))),
    jsonb_build_object('san_id', x.san_id, 'cambio_id', x.id));
  return 'por_aprobar';
end;
$function$;

CREATE OR REPLACE FUNCTION public.por_que_no_recordar(p_fecha uuid, p_de uuid, p_estado text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    return format('A %s ya le recordaste hoy: mañana puedes volver a recordarle.', v_nombre);
  end if;
  return null;
end $function$;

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
    raise exception '% cubrió esa cuota: págale a esa persona.', v_nom;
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
  if v_nom is not null then raise exception '% cubrió esa cuota: págale a esa persona.', v_nom; end if;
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
