-- DB28: la palabra «comisión» en lo que lee una persona (solo textos: lógica, firmas, nombres, tipos y claves de datos no cambian).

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
  v_orden public.orden_san;
  v_primer date;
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
    v_ganancia := coalesce((p ->> 'ganancia')::integer, 0);
    v_via := coalesce((p ->> 'pago_via')::public.via_pago, 'directo');
    v_gracia := coalesce((p ->> 'gracia_dias')::smallint, 1);
    v_orden := coalesce((p ->> 'orden')::public.orden_san, 'sorteo_app');
    v_primer := (p ->> 'primer_pago')::date;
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
  if v_cupo is null or v_cupo not between 2 and 1000 then
    raise exception 'El cupo va de 2 a 1000 números';
  end if;
  if v_npf <= 0 or v_cupo % v_npf <> 0 then
    raise exception 'El cupo tiene que ser múltiplo de los números por fecha';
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
  perform public.revisar_numeros(v_medios, v_mis, v_npf);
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
                            clave, organizadora_id, medios, ganancia_pct, entran_solos)
  values (v_nombre, v_modalidad, v_frecuencia, v_dias, v_cuota, v_cupo, v_npf,
          v_tope, v_ganancia, v_via, v_gracia, v_orden, v_primer, v_clave, v_yo, v_medios, v_pct, v_entran)
  returning id into v_id;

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

CREATE OR REPLACE FUNCTION public.cambiar_ganancia(p_san uuid, p_pct integer)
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
    raise exception 'Solo quien organiza cambia la comisión';
  end if;
  if p_pct is null or p_pct not between 0 and 10 then raise exception 'La comisión va de 0 %% a 10 %%'; end if;
  if s.estado <> 'formando' or exists (
    select 1 from public.miembros m where m.san_id = p_san and m.rol = 'miembro' and m.estado = 'activo'
  ) then
    raise exception 'Ya hay gente dentro: no se puede cambiar.';
  end if;
  update public.sanes set ganancia_pct = p_pct where id = p_san;
end;
$function$;

CREATE OR REPLACE FUNCTION public.cuota_en(p_fecha uuid, p_tipo text DEFAULT 'cuota'::text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case p_tipo when 'ganancia' then 'comisión' when 'devolucion' then 'devolución' else 'cuota' end
         || ' del ' || public.dia_corto(f.fecha) || ' en ' || s.nombre
    from public.fechas f join public.sanes s on s.id = f.san_id where f.id = p_fecha;
$function$;

CREATE OR REPLACE FUNCTION public.pago_repetido_donde(p_pago uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select o.donde
    from public.pagos g
    join public.fechas fg on fg.id = g.fecha_id
    cross join lateral (
      select case when sx.organizadora_id = auth.uid()
                       or exists (select 1 from public.miembros mm where mm.san_id = fx.san_id and mm.persona_id = auth.uid() and mm.estado in ('activo', 'invitado'))
                  then (case x.tipo when 'ganancia' then 'comisión' when 'devolucion' then 'devolución' else 'cuota' end)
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
$function$;

CREATE OR REPLACE FUNCTION public.enviar_ganancia(p_fecha uuid, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  f public.fechas;
  s public.sanes;
  m public.miembros;
  c public.cobros;
  v_org uuid;
  v_monto integer;
  v_pago uuid;
  v_estado public.estado_pago;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha for update;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select * into s from public.sanes where id = f.san_id;
  if s.estado <> 'activo' then raise exception 'El san todavía no está activo'; end if;
  select * into m from public.miembros x
   where x.san_id = s.id and x.persona_id = auth.uid() and x.estado = 'activo';
  if not found then raise exception 'No eres miembro de este san'; end if;
  select * into c from public.cobros k where k.fecha_id = p_fecha and k.miembro_id = m.id;
  if not found then raise exception 'Tú no cobras en esa fecha'; end if;
  if m.rol = 'organizadora' then raise exception 'A quien organiza no se le descuenta comisión'; end if;
  if c.via = 'organizadora' then
    raise exception 'Cobras a través de quien organiza: no tienes comisión que enviar';
  end if;
  v_monto := floor((c.numeros * (s.cupo::numeric * s.cuota / s.numeros_por_fecha)) * s.ganancia_pct / 100)::integer;
  if v_monto <= 0 then raise exception 'En este san no hay comisión que enviar'; end if;
  select x.id into v_org from public.miembros x
   where x.san_id = s.id and x.persona_id = s.organizadora_id;
  if v_org is null then raise exception 'No hay quien organice este san'; end if;
  if p_captura_path is not null and (
    left(p_captura_path, length(auth.uid()::text) + 1) <> auth.uid()::text || '/'
    or not exists (select 1 from storage.objects o where o.bucket_id = 'capturas' and o.name = p_captura_path)
  ) then
    raise exception 'Esa captura no es tuya';
  end if;
  select p.id, p.estado into v_pago, v_estado from public.pagos p
   where p.fecha_id = p_fecha and p.de_miembro_id = m.id and p.tipo = 'ganancia';
  if v_pago is not null then
    if v_estado = 'confirmado' then raise exception 'Ese pago ya está confirmado'; end if;
    update public.pagos
       set monto = v_monto, estado = 'enviado', enviado = now(), para_miembro_id = v_org,
           captura_path = coalesce(p_captura_path, captura_path), revisado_por = null, revisado = null
     where id = v_pago;
  else
    insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, captura_path)
    values (p_fecha, m.id, v_org, 'ganancia', v_monto, 'enviado', p_captura_path)
    returning id into v_pago;
  end if;
  perform public.aviso(s.organizadora_id, 'pago_enviado', format('%s te envió la comisión de %s · %s', public.nombre_corto(m.nombre), public.rd(v_monto), public.cuota_en(p_fecha, 'ganancia')), jsonb_build_object('pago_id', v_pago, 'san_id', s.id, 'fecha_id', p_fecha));
  return v_pago;
end;
$function$;
