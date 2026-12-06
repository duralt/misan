-- DB23: avisos claros. Dicen QUIÉN, de qué san y de qué cuota, con el dinero bien escrito (RD$1,000).
-- Solo cambian los textos y `datos` (ahora con san_id, fecha_id y pago_id); los tipos y la lógica no. Los avisos viejos no se tocan.

create function public.nombre_corto(p_nombre text) returns text language sql immutable set search_path = '' as $$
  select case when coalesce(w[1], '') = '' then 'Alguien'
              when w[2] is null then w[1]
              else w[1] || ' ' || upper(left(w[2], 1)) || '.' end
    from (select regexp_split_to_array(btrim(coalesce(p_nombre, '')), '\s+') as w) x;
$$;
create function public.quien_corto(p_persona uuid) returns text language sql stable security definer set search_path = '' as $$
  select public.nombre_corto((select nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '') from public.personas pe where pe.id = p_persona));
$$;
create function public.rd(p_monto integer) returns text language sql immutable set search_path = '' as $$
  select 'RD$' || to_char(p_monto, 'FM999,999,999,990');
$$;
create function public.rd(p_monto numeric) returns text language sql immutable set search_path = '' as $$
  select 'RD$' || to_char(round(p_monto), 'FM999,999,999,990');
$$;
create function public.dia_corto(p_fecha date) returns text language sql immutable set search_path = '' as $$
  select extract(day from p_fecha)::int || ' ' || (array['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'])[extract(month from p_fecha)::int];
$$;
create function public.san_nombre(p_san uuid) returns text language sql stable security definer set search_path = '' as $$
  select s.nombre from public.sanes s where s.id = p_san;
$$;
-- «cuota del 6 dic en Mi san» (o «ganancia del …»; las devoluciones dicen «devolución del …»)
create function public.cuota_en(p_fecha uuid, p_tipo text default 'cuota') returns text language sql stable security definer set search_path = '' as $$
  select case p_tipo when 'ganancia' then 'ganancia' when 'devolucion' then 'devolución' else 'cuota' end
         || ' del ' || public.dia_corto(f.fecha) || ' en ' || s.nombre
    from public.fechas f join public.sanes s on s.id = f.san_id where f.id = p_fecha;
$$;
revoke all on function public.nombre_corto(text), public.quien_corto(uuid), public.rd(integer), public.rd(numeric), public.dia_corto(date),
  public.san_nombre(uuid), public.cuota_en(uuid, text) from public, anon;
grant execute on function public.nombre_corto(text), public.rd(integer), public.rd(numeric), public.dia_corto(date) to authenticated;
-- quien_corto, san_nombre y cuota_en las usan las funciones (con permisos del dueño); nadie las llama desde fuera.

CREATE OR REPLACE FUNCTION public.aceptar_invitacion(p_codigo text)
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
  perform public.aviso(s.organizadora_id, 'invitacion_respondida', format('%s aceptó la invitación a %s', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
  return m.id;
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
    select case when k.via = 'directo' then k.miembro_id else v_org end as para, sum(k.numeros) as numeros
      from public.cobros k where k.fecha_id = p_fecha group by 1 order by 1
  loop
    v_parte := e.debe * c.numeros / v_k;
    if v_parte <> trunc(v_parte) then raise exception 'La cuenta no da pesos enteros.'; end if;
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
      perform public.aviso(v_para_m.persona_id, 'pago_enviado', format('%s anotó que %s te pagó %s · %s', public.nombre_corto((select nombre from public.miembros where id = v_org)), public.nombre_corto(m.nombre), public.rd(v_parte::integer), public.cuota_en(f.id, 'cuota')), jsonb_build_object('pago_id', v_pago, 'san_id', f.san_id, 'fecha_id', f.id));
    end if;
  end loop;
  if v_primero is null then raise exception 'No hay a quién pagarle esa cuota'; end if;
  return v_primero;
end;
$function$;

CREATE OR REPLACE FUNCTION public.aplicar_division(p_division uuid)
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
  perform public.aviso(v_dividio, 'division_aceptada', format('Listo: dividiste tu número en %s', s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(d.persona_id, 'division_aceptada', format('Ya estás en %s con %s número(s)', s.nombre, public.num_txt(d.numeros)), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(s.organizadora_id, 'division_aceptada', format('%s entró a %s al dividir un número', public.nombre_corto(d.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
end;
$function$;

CREATE OR REPLACE FUNCTION public.aplicar_salida(p_salida uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  perform public.aviso(l.persona_id, 'salida_aplicada', format('Saliste de %s · ya te devolvieron lo que pagaste', s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.aviso(t.persona_id, 'salida_aplicada', format('Ahora el número de %s en %s es tuyo', public.nombre_corto(l.nombre), s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.aviso(s.organizadora_id, 'salida_aplicada', format('%s salió de %s', public.nombre_corto(l.nombre), s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
end;
$function$;

CREATE OR REPLACE FUNCTION public.borrar_san(p_san uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; v_quien text; r record;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then raise exception 'Solo quien organiza borra el san'; end if;
  if s.estado <> 'formando' then raise exception 'Este san ya empezó: no se puede borrar.'; end if;
  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Quien organiza') into v_quien from public.personas pe where pe.id = auth.uid();
  for r in select distinct m.persona_id from public.miembros m
            where m.san_id = p_san and m.persona_id is not null and m.persona_id <> auth.uid() loop
    perform public.aviso(r.persona_id, 'san_borrado', format('%s borró el san %s', public.nombre_corto(v_quien), s.nombre), jsonb_build_object('nombre', s.nombre));
  end loop;
  perform set_config('misan.sin_anotar', 'on', true);
  delete from public.borradores where san_id = p_san;
  delete from public.cobros c using public.fechas f where c.fecha_id = f.id and f.san_id = p_san;
  delete from public.sanes where id = p_san;
  perform set_config('misan.sin_anotar', '', true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.cambiar_fecha(p_fecha uuid, p_nueva date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  f public.fechas;
  s public.sanes;
  v_antes date;
  v_despues date;
  r record;
begin
  perform public.quien();
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select * into s from public.sanes where id = f.san_id for update;
  if not public.es_organizadora(s.id) then
    raise exception 'Solo quien organiza cambia fechas';
  end if;
  if s.estado not in ('formando', 'activo') then raise exception 'Ese san ya terminó'; end if;
  if f.entregada then raise exception 'Esa fecha ya se entregó'; end if;
  if p_nueva is null then raise exception 'Falta la nueva fecha'; end if;
  select x.fecha into v_antes from public.fechas x where x.san_id = s.id and x.n = f.n - 1;
  select x.fecha into v_despues from public.fechas x where x.san_id = s.id and x.n = f.n + 1;
  if (v_antes is not null and p_nueva <= v_antes) or (v_despues is not null and p_nueva >= v_despues) then
    raise exception '%', case
      when v_antes is not null and v_despues is not null then
        format('Esa fecha tiene que quedar entre el %s y el %s',
               to_char(v_antes, 'DD/MM/YYYY'), to_char(v_despues, 'DD/MM/YYYY'))
      when v_antes is not null then
        format('Esa fecha tiene que quedar después del %s', to_char(v_antes, 'DD/MM/YYYY'))
      else
        format('Esa fecha tiene que quedar antes del %s', to_char(v_despues, 'DD/MM/YYYY'))
    end;
  end if;
  update public.fechas set fecha = p_nueva where id = p_fecha;
  if s.estado = 'activo' then
    for r in
      select m.persona_id from public.miembros m
       where m.san_id = s.id and m.estado = 'activo' and m.persona_id is not null
         and m.persona_id <> auth.uid()
    loop
      perform public.aviso(r.persona_id, 'fecha_cambiada', format('%s cambió la fecha %s de %s al %s', public.quien_corto(auth.uid()), f.n, s.nombre, public.dia_corto(p_nueva)), jsonb_build_object('san_id', s.id, 'fecha_id', f.id));
    end loop;
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.cambiar_san(p_san uuid, p_nombre text DEFAULT NULL::text, p_cuota integer DEFAULT NULL::integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; v_nombre text; r record;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then raise exception 'Solo quien organiza cambia el san'; end if;
  if p_nombre is null and p_cuota is null then raise exception 'No hay nada que cambiar.'; end if;
  if p_nombre is not null then
    v_nombre := trim(p_nombre);
    if char_length(v_nombre) not between 1 and 60 then raise exception 'Ponle un nombre al san (hasta 60 letras)'; end if;
  end if;
  if p_cuota is not null then
    if s.estado <> 'formando' then raise exception 'El san ya empezó: ya no se cambia la cuota.'; end if;
    if p_cuota <= 0 then raise exception 'La cuota tiene que ser mayor que cero'; end if;
    if s.medios and (p_cuota % 2 <> 0 or (s.cupo * p_cuota) % s.numeros_por_fecha <> 0
                     or ((s.cupo * p_cuota) / s.numeros_por_fecha) % 2 <> 0) then
      raise exception 'Con medio número, lo que paga cada número tiene que ser par';
    end if;
  end if;
  update public.sanes set nombre = coalesce(v_nombre, nombre), cuota = coalesce(p_cuota, cuota) where id = p_san;
  if p_cuota is not null and p_cuota <> s.cuota then
    for r in select distinct m.persona_id from public.miembros m
              where m.san_id = p_san and m.persona_id is not null and m.persona_id <> auth.uid() loop
      perform public.aviso(r.persona_id, 'cuota_cambiada', format('%s cambió la cuota de %s a %s', public.quien_corto(auth.uid()), coalesce(v_nombre, s.nombre), public.rd(p_cuota)), jsonb_build_object('san_id', p_san, 'cuota', p_cuota));
    end loop;
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.cancelar_division(p_division uuid)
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
  perform public.aviso(s.organizadora_id, 'division_cancelada', format('%s canceló la división de su número en %s', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(coalesce(d.persona_id, public.persona_por_telefono(d.telefono)), 'division_cancelada', format('%s canceló la división del número en %s', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
end;
$function$;

CREATE OR REPLACE FUNCTION public.cancelar_salida(p_salida uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  perform public.aviso(s.organizadora_id, 'salida_cancelada', format('Se canceló la salida de %s en %s', public.nombre_corto(l.nombre), s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.aviso(l.persona_id, 'salida_cancelada', format('Se canceló tu salida de %s', s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
end;
$function$;

CREATE OR REPLACE FUNCTION public.cerrar_division(p_division uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  perform public.aviso(m.persona_id, 'division_aceptada', format('Listo: dividiste tu número en %s', s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(d.persona_id, 'division_aceptada', format('Ya estás en %s con %s número(s)', s.nombre, public.num_txt(d.numeros)), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(s.organizadora_id, 'division_aceptada', format('%s entró a %s al dividir un número', public.nombre_corto(d.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
end;
$function$;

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
      perform public.aviso((select persona_id from public.miembros where id = c.para), 'pago_enviado', format('%s te envió %s por la cuota de %s · %s', public.nombre_corto((select nombre from public.miembros where id = v_org)), public.rd(v_parte::integer), public.nombre_corto(m.nombre), public.cuota_en(f.id, 'cuota')), jsonb_build_object('pago_id', v_pago, 'san_id', f.san_id, 'fecha_id', f.id));
    end if;
  end loop;
  if v_primera is null then raise exception 'Esa cuota no se puede cubrir'; end if;
  perform public.aviso(m.persona_id, 'cuota_cubierta', format('%s cubrió tu cuota (%s) · %s · ahora se la debes a esa persona', public.nombre_corto((select nombre from public.miembros where id = v_org)), public.rd(v_parte::integer), public.cuota_en(f.id, 'cuota')), jsonb_build_object('cubierta_id', v_primera, 'san_id', f.san_id, 'fecha_id', f.id));
  return v_primera;
end;
$function$;

CREATE OR REPLACE FUNCTION public.devolver_cubierta(p_cubierta uuid, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  perform public.aviso((select persona_id from public.miembros where id = u.cubre_miembro_id), 'pago_enviado', format('%s te devolvió %s en %s', public.nombre_corto(d.nombre), public.rd(u.monto), public.san_nombre(u.san_id)), jsonb_build_object('pago_id', v_pago, 'san_id', u.san_id, 'fecha_id', u.fecha_id));
  return v_pago;
end;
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
  if m.rol = 'organizadora' then raise exception 'A quien organiza no se le descuenta ganancia'; end if;
  if c.via = 'organizadora' then
    raise exception 'Cobras a través de quien organiza: no tienes ganancia que pasar';
  end if;
  v_monto := floor((c.numeros * (s.cupo::numeric * s.cuota / s.numeros_por_fecha)) * s.ganancia_pct / 100)::integer;
  if v_monto <= 0 then raise exception 'En este san no hay ganancia que pasar'; end if;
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
  perform public.aviso(s.organizadora_id, 'pago_enviado', format('%s te pasó la ganancia de %s · %s', public.nombre_corto(m.nombre), public.rd(v_monto), public.cuota_en(p_fecha, 'ganancia')), jsonb_build_object('pago_id', v_pago, 'san_id', s.id, 'fecha_id', p_fecha));
  return v_pago;
end;
$function$;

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
  perform public.aviso(v_para_persona, 'pago_enviado', format('%s te envió %s · %s%s', public.nombre_corto(m.nombre), public.rd(p_monto), public.cuota_en(p_fecha, 'cuota'), case when p_captura_path is null then ' · sin comprobante' else '' end), jsonb_build_object('pago_id', v_pago, 'san_id', v_san, 'fecha_id', p_fecha));
  return v_pago;
end;
$function$;

CREATE OR REPLACE FUNCTION public.fijar_telefono_validado(p_persona uuid, p_tel text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_ya boolean;
begin
  select exists (select 1 from public.personas_privado pp where pp.persona_id = p_persona and pp.telefono = p_tel and pp.telefono_validado_en is not null) into v_ya;
  if p_tel is null then raise exception 'Ese teléfono no es válido'; end if;
  if exists (select 1 from public.personas_privado pp
              where pp.telefono = p_tel and pp.persona_id <> p_persona and pp.telefono_validado_en is not null) then
    raise exception 'Ese teléfono ya está validado en otra cuenta';
  end if;
  update public.personas_privado set telefono = null
   where telefono = p_tel and persona_id <> p_persona and telefono_validado_en is null;
  update public.personas_privado
     set telefono = p_tel,
         telefono_validado_en = case when telefono = p_tel and telefono_validado_en is not null
                                     then telefono_validado_en else now() end
   where persona_id = p_persona;
  update public.miembros m
     set persona_id = p_persona
    from public.miembros_contacto c
   where c.miembro_id = m.id and m.persona_id is null and not m.sin_app and c.telefono = p_tel
     and not exists (select 1 from public.miembros o where o.san_id = m.san_id and o.persona_id = p_persona);
  -- una persona que lleva quien organiza NO se engancha sola: se avisa a quien organiza para que le pase su lugar
  if not v_ya then
    perform public.aviso(s.organizadora_id, 'sin_app_ya_tiene_app', format('%s ya tiene la app en %s · pásale su lugar', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', m.id))
      from public.miembros m
      join public.miembros_contacto c on c.miembro_id = m.id
      join public.sanes s on s.id = m.san_id
     where m.sin_app and c.telefono = p_tel and s.estado in ('formando', 'activo');
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.iniciar_division_activa(p_division uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  perform public.aviso(m.persona_id, 'division_por_devolver', format('La división en %s sigue · %s tiene que pagarte su parte de lo ya pagado', s.nombre, public.nombre_corto(d.nombre)), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.aviso(d.persona_id, 'division_por_devolver', format('Para entrar a %s tienes que pagar tu parte de lo ya pagado', s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  perform public.evaluar_division(d.id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.invitar(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric DEFAULT 1, p_sin_app boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  v_tel text;
  v_persona uuid;
  v_id uuid;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede invitar';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede invitar'; end if;
  if p_nombre is null or trim(p_nombre) = '' then raise exception 'Ponle un nombre a quien invitas'; end if;
  if nullif(trim(coalesce(p_telefono, '')), '') is null then
    if not coalesce(p_sin_app, false) then raise exception 'Falta el teléfono'; end if;
    v_tel := null;
  else
    v_tel := public.telefono_o_error(p_telefono);
    if exists (select 1 from public.personas_privado pp where pp.persona_id = auth.uid() and pp.telefono = v_tel) then raise exception 'Ese número es el tuyo'; end if;
  end if;
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  if v_tel is not null and exists (
    select 1 from public.miembros_contacto c join public.miembros m on m.id = c.miembro_id
    where m.san_id = p_san and c.telefono = v_tel and m.estado in ('invitado', 'activo')
  ) then
    raise exception 'Ya invitaste a ese número';
  end if;
  if p_numeros > s.cupo - public.numeros_ocupados(p_san) then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(p_san));
  end if;
  perform public.usar_tope('personas');
  if coalesce(p_sin_app, false) then
    return public.agregar_sin_app(p_san, p_nombre, v_tel, p_numeros);
  end if;
  v_persona := public.persona_por_telefono(v_tel);
  if v_persona = auth.uid() then raise exception 'Ese número es el tuyo'; end if;
  if v_persona is not null and exists (
    select 1 from public.miembros m where m.san_id = p_san and m.persona_id = v_persona
  ) then
    raise exception 'Esa persona ya está en el san';
  end if;
  v_id := public.agregar_invitado(p_san, p_nombre, v_tel, p_numeros, v_persona);
  if v_persona is not null then
    perform public.aviso(v_persona, 'invitacion', format('%s te invitó a %s', public.quien_corto(s.organizadora_id), s.nombre), jsonb_build_object('san_id', p_san, 'miembro_id', v_id));
  end if;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.limpiar_borradores()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r record;
  v_borrados integer := 0;
begin
  for r in
    select b.id, b.persona_id, coalesce(nullif(b.nombre, ''), 'San sin nombre') as nombre
      from public.borradores b where b.tocado <= now() - interval '30 days'
  loop
    perform public.aviso(r.persona_id, 'borrador_borrado', format('Se borró “%s” porque llevaba 30 días sin terminar', r.nombre), '{}');
    delete from public.borradores where id = r.id;
    v_borrados := v_borrados + 1;
  end loop;
  for r in
    select b.id, b.persona_id, coalesce(nullif(b.nombre, ''), 'San sin nombre') as nombre
      from public.borradores b
     where b.tocado <= now() - interval '29 days' and b.aviso_1 is null
  loop
    perform public.aviso(r.persona_id, 'borrador_vence',
      format('Tu san sin terminar “%s” se borra mañana. Ábrelo para conservarlo', r.nombre),
      jsonb_build_object('borrador_id', r.id));
    update public.borradores set aviso_1 = now(), aviso_7 = coalesce(aviso_7, now()) where id = r.id;
  end loop;
  for r in
    select b.id, b.persona_id, coalesce(nullif(b.nombre, ''), 'San sin nombre') as nombre
      from public.borradores b
     where b.tocado <= now() - interval '23 days' and b.aviso_7 is null
  loop
    perform public.aviso(r.persona_id, 'borrador_vence',
      format('Tu san sin terminar “%s” se borra en 7 días. Ábrelo para conservarlo', r.nombre),
      jsonb_build_object('borrador_id', r.id));
    update public.borradores set aviso_7 = now() where id = r.id;
  end loop;
  return v_borrados;
end;
$function$;

CREATE OR REPLACE FUNCTION public.pagar_devolucion(p_salida uuid, p_monto integer, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  perform public.aviso(l.persona_id, 'pago_enviado', format('%s te devolvió %s en %s', public.nombre_corto(t.nombre), public.rd(p_monto), public.san_nombre(x.san_id)), jsonb_build_object('pago_id', v_pago, 'san_id', x.san_id, 'fecha_id', (select pg.fecha_id from public.pagos pg where pg.id = v_pago)));
  return v_pago;
end;
$function$;

CREATE OR REPLACE FUNCTION public.pagar_devolucion_division(p_division uuid, p_monto integer, p_captura_path text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  perform public.aviso((select persona_id from public.miembros where id = d.miembro_id), 'pago_enviado', format('%s te envió %s por su parte en %s', public.nombre_corto(d.nombre), public.rd(p_monto), public.san_nombre(d.san_id)), jsonb_build_object('pago_id', v_pago, 'san_id', d.san_id, 'fecha_id', (select pg.fecha_id from public.pagos pg where pg.id = v_pago)));
  return v_pago;
end;
$function$;

CREATE OR REPLACE FUNCTION public.pedir_cambio(p_fecha_mia uuid, p_con_miembro uuid, p_fecha_suya uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_san uuid;
  v_san2 uuid;
  v_yo uuid;
  v_id uuid;
begin
  perform public.quien();
  select f.san_id into v_san from public.fechas f where f.id = p_fecha_mia;
  select f.san_id into v_san2 from public.fechas f where f.id = p_fecha_suya;
  if v_san is null or v_san is distinct from v_san2 then raise exception 'Las fechas tienen que ser del mismo san'; end if;
  select m.id into v_yo from public.miembros m
   where m.san_id = v_san and m.persona_id = auth.uid() and m.estado = 'activo';
  if v_yo is null then raise exception 'No eres miembro de este san'; end if;
  if not exists (select 1 from public.cobros c where c.fecha_id = p_fecha_mia and c.miembro_id = v_yo) then
    raise exception 'Tú no cobras en esa fecha';
  end if;
  if not exists (select 1 from public.cobros c where c.fecha_id = p_fecha_suya and c.miembro_id = p_con_miembro) then
    raise exception 'Esa persona no cobra en esa fecha';
  end if;
  insert into public.cambios_turno (san_id, de_miembro_id, con_miembro_id, fecha_de_id, fecha_con_id)
  values (v_san, v_yo, p_con_miembro, p_fecha_mia, p_fecha_suya)
  returning id into v_id;
  perform public.aviso((select s.organizadora_id from public.sanes s where s.id = v_san), 'cambio_pedido', format('%s pidió un cambio de turno en %s · falta tu aprobación', public.quien_corto(auth.uid()), public.san_nombre(v_san)), jsonb_build_object('cambio_id', v_id, 'san_id', v_san));
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.pedir_division(p_san uuid, p_nombre text, p_telefono text, p_numeros numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  m public.miembros;
  v_tel text;
  v_resto numeric;
  v_persona uuid;
  v_id uuid;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san;
  if not found then raise exception 'Ese san no existe'; end if;
  select * into m from public.miembros x
   where x.san_id = p_san and x.persona_id = auth.uid() and x.estado = 'activo' and x.rol = 'miembro';
  if not found then
    raise exception 'Solo quien participa en el san puede dividir su número; quien organiza reparte al armar';
  end if;
  if s.estado not in ('formando', 'activo') then raise exception 'El san ya terminó'; end if;
  if s.orden = 'rifa_cada_entrega' then
    raise exception 'En un san que se rifa no se puede dividir un número.';
  end if;
  if p_nombre is null or trim(p_nombre) = '' then raise exception 'Ponle un nombre a quien invitas'; end if;
  if p_telefono is null or trim(p_telefono) = '' then raise exception 'Falta el teléfono'; end if;
  v_tel := public.telefono_o_error(p_telefono);
  if exists (select 1 from public.miembros_contacto c join public.miembros o on o.id = c.miembro_id
              where o.san_id = p_san and o.sin_app and c.telefono = v_tel) then
    raise exception 'Para dividir, esa persona necesita la app.';
  end if;
  if exists (select 1 from public.divisiones d where d.miembro_id = m.id
             and d.estado in ('esperando', 'aceptada_por_persona', 'pendiente_cuadre')) then
    raise exception 'Ya tienes una división abierta';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  v_resto := m.numeros - p_numeros;
  if v_resto <= 0 then raise exception 'Tienes que quedarte con una parte'; end if;
  perform public.revisar_numeros(s.medios, v_resto, null);
  if (p_numeros = 0.5 or v_resto = 0.5) and s.cuota % 2 <> 0 then
    raise exception 'La mitad de la cuota no da pesos enteros';
  end if;
  if v_tel = public.mi_telefono() then raise exception 'Ese número es el tuyo'; end if;
  v_persona := public.persona_por_telefono(v_tel);
  if exists (
    select 1 from public.miembros_contacto c join public.miembros o on o.id = c.miembro_id
    where o.san_id = p_san and c.telefono = v_tel and o.estado in ('invitado', 'activo')
  ) or (v_persona is not null and exists (
    select 1 from public.miembros o where o.san_id = p_san and o.persona_id = v_persona
      and o.estado in ('invitado', 'activo')
  )) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  insert into public.divisiones (san_id, miembro_id, nombre, telefono, numeros)
  values (p_san, m.id, trim(p_nombre), v_tel, p_numeros) returning id into v_id;
  perform public.aviso(v_persona, 'division_pedida', format('%s te invita a dividir un número en %s', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('division_id', v_id, 'san_id', p_san));
  perform public.aviso(s.organizadora_id, 'division_pedida', format('%s quiere dividir su número en %s con %s', public.nombre_corto(m.nombre), s.nombre, public.nombre_corto(trim(p_nombre))), jsonb_build_object('division_id', v_id, 'san_id', p_san));
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.pedir_salida(p_san uuid, p_miembro uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  perform public.aviso(s.organizadora_id, 'salida_pedida', format('%s quiere salir de %s · hay que buscar quién tome su número', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('salida_id', v_id, 'san_id', p_san));
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.poner_telefono(p_miembro uuid, p_telefono text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  m public.miembros;
  s public.sanes;
  v_tel text := public.normalizar_telefono(p_telefono);
  v_persona uuid;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found then raise exception 'Ese miembro no existe'; end if;
  select * into s from public.sanes where id = m.san_id;
  if not public.es_organizadora(s.id) then
    raise exception 'Solo quien organiza cambia teléfonos';
  end if;
  if v_tel is null then raise exception 'Ese número necesita el código del país.'; end if;
  if exists (select 1 from public.personas_privado pp where pp.persona_id = auth.uid() and pp.telefono = v_tel) then raise exception 'Ese es tu propio número.'; end if;
  if exists (
    select 1 from public.miembros_contacto c join public.miembros o on o.id = c.miembro_id
    where o.san_id = s.id and o.id <> m.id and c.telefono = v_tel and o.estado in ('invitado', 'activo')
  ) then
    raise exception 'Ese teléfono ya está en este san';
  end if;
  insert into public.miembros_contacto (miembro_id, telefono) values (m.id, v_tel)
  on conflict (miembro_id) do update set telefono = excluded.telefono;
  if m.persona_id is null and not m.sin_app then
    v_persona := public.persona_por_telefono(v_tel);
    if v_persona is not null and v_persona <> auth.uid()
       and not exists (select 1 from public.miembros o where o.san_id = s.id and o.persona_id = v_persona) then
      update public.miembros set persona_id = v_persona where id = m.id;
      if m.estado = 'invitado' then
        perform public.aviso(v_persona, 'invitacion', format('%s te invitó a %s', public.quien_corto(s.organizadora_id), s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
      end if;
    end if;
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.quitar_miembro(p_miembro uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; m public.miembros; v_quien text;
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found then raise exception 'Esa persona no está en este san'; end if;
  select * into s from public.sanes where id = m.san_id for update;
  if not public.es_organizadora(s.id) then raise exception 'Solo quien organiza quita a alguien del san'; end if;
  if m.persona_id = auth.uid() or m.rol = 'organizadora' then raise exception 'No puedes quitarte a ti mismo: borra el san si ya no va.'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se quita a nadie.'; end if;
  perform public.bloquear_miembros(array[m.id]);
  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Quien organiza') into v_quien from public.personas pe where pe.id = auth.uid();
  perform set_config('misan.sin_anotar', 'on', true);
  delete from public.cobros where miembro_id = m.id;
  delete from public.miembros where id = m.id;
  perform set_config('misan.sin_anotar', '', true);
  perform public.aviso(m.persona_id, 'quitado_del_san', format('%s te quitó de %s', public.nombre_corto(v_quien), s.nombre), jsonb_build_object('nombre', s.nombre));
end;
$function$;

CREATE OR REPLACE FUNCTION public.rechazar_invitacion(p_codigo text)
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
  perform public.aviso(s.organizadora_id, 'invitacion_respondida', format('%s rechazó la invitación a %s', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
end;
$function$;

CREATE OR REPLACE FUNCTION public.responder_division(p_division uuid, p_acepta boolean)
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
    perform public.aviso(m.persona_id, 'division_no_aceptada', format('Quien organiza %s no aceptó la división de tu número', s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
    perform public.aviso(v_persona, 'division_no_aceptada', format('Quien organiza %s no aceptó la división', s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
    return;
  end if;
  update public.divisiones set acepta_organiza = true, actualizada = now() where id = d.id;
  if d.acepta_persona then
    perform public.aplicar_division(d.id);
  else
    perform public.aviso(m.persona_id, 'division_organiza_acepto', format('Quien organiza %s aprobó la división · falta que %s acepte', s.nombre, public.nombre_corto(d.nombre)), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.responder_division_persona(p_division uuid, p_acepta boolean)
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
  if m.persona_id = auth.uid() then raise exception 'No puedes responder tu propia división'; end if;
  if d.telefono is distinct from public.mi_telefono() then raise exception 'Esa división no es para ti'; end if;
  if d.estado <> 'esperando' or d.acepta_persona is not null then
    raise exception 'Esa división ya no espera tu respuesta';
  end if;
  if p_acepta is null then raise exception 'Falta tu respuesta'; end if;
  select * into s from public.sanes where id = d.san_id;
  if not p_acepta then
    update public.divisiones set estado = 'rechazada', acepta_persona = false, persona_id = auth.uid(),
           actualizada = now(), resuelta = now() where id = d.id;
    perform public.aviso(m.persona_id, 'division_rechazada', format('%s no aceptó dividir el número en %s', public.nombre_corto(d.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
    return;
  end if;
  if exists (select 1 from public.miembros o where o.san_id = d.san_id and o.persona_id = auth.uid()) then
    raise exception 'Esa persona ya está en este san.';
  end if;
  update public.divisiones set acepta_persona = true, persona_id = auth.uid(),
         estado = 'aceptada_por_persona', actualizada = now() where id = d.id;
  if d.acepta_organiza then
    perform public.aplicar_division(d.id);
  else
    perform public.aviso(s.organizadora_id, 'division_por_aprobar', format('%s aceptó dividir un número en %s · falta tu aprobación', public.nombre_corto(d.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
    perform public.aviso(m.persona_id, 'division_aceptada_persona', format('%s aceptó dividir tu número en %s · falta que quien organiza lo apruebe', public.nombre_corto(d.nombre), s.nombre), jsonb_build_object('division_id', d.id, 'san_id', s.id));
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.responder_invitacion(p_miembro uuid, p_acepta boolean)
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
  perform public.aviso(s.organizadora_id, 'invitacion_respondida', format('%s %s la invitación a %s', public.nombre_corto(m.nombre), case when p_acepta then 'aceptó' else 'rechazó' end, s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', p_miembro));
end;
$function$;

CREATE OR REPLACE FUNCTION public.responder_salida(p_salida uuid, p_acepta boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if not (coalesce(t.persona_id = auth.uid(), false)
          or (t.persona_id is null and exists (select 1 from public.miembros_contacto c
                                                where c.miembro_id = t.id and c.telefono is not distinct from public.mi_telefono()))) then
    raise exception 'Esa salida no es para ti';
  end if;
  if p_acepta is null then raise exception 'Falta tu respuesta'; end if;
  select * into s from public.sanes where id = x.san_id;
  if not p_acepta then
    update public.salidas set toma_miembro_id = null, estado = 'buscando', actualizada = clock_timestamp() where id = x.id;
    perform public.descartar_invitado(t.id);
    perform public.aviso(s.organizadora_id, 'salida_rechazada', format('%s no aceptó tomar el número en %s', public.nombre_corto(t.nombre), s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
    return;
  end if;
  if exists (select 1 from public.miembros o where o.san_id = x.san_id and o.persona_id = auth.uid() and o.id <> t.id) then
    raise exception 'Ya cobra en otra fecha de este san: busca a otra persona.';
  end if;
  -- sigue invitada hasta que la salida se aplique: así cancelar no deja a nadie activo sin cobro
  update public.miembros set persona_id = auth.uid() where id = t.id;
  update public.salidas set estado = 'por_devolver', actualizada = clock_timestamp() where id = x.id;
  perform public.aviso(s.organizadora_id, 'salida_aceptada', format('%s aceptó tomar el número en %s', public.nombre_corto(t.nombre), s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.evaluar_salida(x.id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.revisar_pago(p_pago uuid, p_estado estado_pago, p_visto timestamp with time zone DEFAULT NULL::timestamp with time zone)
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
  perform public.aviso(v_de_persona, 'pago_revisado', case p_estado when 'confirmado' then format('%s confirmó tu pago de %s · %s', public.quien_corto(auth.uid()), public.rd(g.monto), public.cuota_en(g.fecha_id, g.tipo::text)) when 'rechazado' then format('%s rechazó tu pago de %s · %s', public.quien_corto(auth.uid()), public.rd(g.monto), public.cuota_en(g.fecha_id, g.tipo::text)) else format('%s dice que no le llegó tu pago de %s · %s', public.quien_corto(auth.uid()), public.rd(g.monto), public.cuota_en(g.fecha_id, g.tipo::text)) end, jsonb_build_object('pago_id', p_pago, 'san_id', v_san, 'fecha_id', g.fecha_id, 'estado', p_estado));
  perform public.evaluar_pagos_san(v_san);
end;
$function$;

CREATE OR REPLACE FUNCTION public.salir_del_san(p_san uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; m public.miembros; v_quien text;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found then raise exception 'Ese san no existe'; end if;
  select * into m from public.miembros x where x.san_id = p_san and x.persona_id = auth.uid() and x.estado in ('activo', 'invitado');
  if m.id is null then raise exception 'No eres miembro de este san'; end if;
  if s.organizadora_id = auth.uid() then raise exception 'Tú organizas este san: bórralo si ya no va.'; end if;
  if s.estado <> 'formando' then raise exception 'Este san ya empezó: pide salir desde el san.'; end if;
  perform public.bloquear_miembros(array[m.id]);
  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Quien organiza') into v_quien from public.personas pe where pe.id = auth.uid();
  perform set_config('misan.sin_anotar', 'on', true);
  delete from public.cobros where miembro_id = m.id;
  delete from public.miembros where id = m.id;
  perform set_config('misan.sin_anotar', '', true);
  perform public.aviso(s.organizadora_id, 'miembro_salio', format('%s salió de %s', public.nombre_corto(coalesce(nullif(trim(v_quien), ''), m.nombre)), s.nombre), jsonb_build_object('san_id', p_san));
end;
$function$;

CREATE OR REPLACE FUNCTION public.tomar_numero(p_salida uuid, p_nombre text DEFAULT NULL::text, p_telefono text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    perform public.aviso(v_persona, 'salida_para_ti', format('Te proponen tomar el número de %s en %s', public.nombre_corto(l.nombre), s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  end if;
  perform public.aviso(l.persona_id, 'salida_con_quien_toma', format('Ya hay quién tome tu número en %s · falta que te devuelva lo que pagaste', s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.evaluar_salida(x.id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.unirse_con_clave(p_clave text, p_numeros numeric DEFAULT 1)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_yo uuid := public.quien();
  s public.sanes;
  v_tel text;
  v_m public.miembros;
  v_id uuid;
  v_nombre text;
begin
  select * into s from public.sanes where clave = upper(trim(p_clave)) and estado = 'formando' for update;
  if not found then raise exception 'Esa clave no existe o el san ya empezó'; end if;
  -- el nombre sale de la cuenta de quien entra (se usa en el aviso a quien organiza)
  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Sin nombre') into v_nombre
    from public.personas pe where pe.id = v_yo;
  select pp.telefono into v_tel from public.personas_privado pp
   where pp.persona_id = v_yo and pp.telefono_validado_en is not null;
  select * into v_m from public.miembros m where m.san_id = s.id and m.persona_id = v_yo;
  if v_m.id is null and v_tel is not null then
    select m.* into v_m from public.miembros m
      join public.miembros_contacto c on c.miembro_id = m.id
     where m.san_id = s.id and m.persona_id is null and not m.sin_app and c.telefono = v_tel
     limit 1;
  end if;
  if v_m.id is not null then
    if v_m.estado = 'activo' then raise exception 'Ya estás en este san'; end if;
    if v_m.estado in ('rechazo', 'salio')
       and v_m.numeros > s.cupo - public.numeros_ocupados(s.id) then
      raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(s.id));
    end if;
    update public.miembros set persona_id = v_yo, estado = 'activo', unido = now() where id = v_m.id;
    if s.organizadora_id <> v_yo then
      perform public.aviso(s.organizadora_id, 'se_unio', format('%s se unió a %s', public.nombre_corto(v_nombre), s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', v_m.id));
    end if;
    return v_m.id;
  end if;
  if not s.entran_solos then
    raise exception 'Este san es por invitación: pídele tu enlace a quien organiza.';
  end if;
  perform public.revisar_numeros(s.medios, p_numeros, s.numeros_por_fecha);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  if p_numeros > s.cupo - public.numeros_ocupados(s.id) then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(s.id));
  end if;
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado, unido)
  values (s.id, v_yo, v_nombre, p_numeros, 'activo', now())
  returning id into v_id;
  if v_tel is not null then
    insert into public.miembros_contacto (miembro_id, telefono) values (v_id, v_tel);
  end if;
  if s.organizadora_id <> v_yo then
    perform public.aviso(s.organizadora_id, 'se_unio', format('%s se unió a %s', public.nombre_corto(v_nombre), s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', v_id));
  end if;
  return v_id;
end;
$function$;
