-- MiSan · últimos cierres del sorteo: no se activa sin sortear, el rastro sigue con el san andando.

alter table public.movimientos_sorteo drop constraint movimientos_sorteo_tipo_check;
alter table public.movimientos_sorteo
  add constraint movimientos_sorteo_tipo_check
  check (tipo in ('fecha', 'numeros', 'turno_fijo', 'entra', 'sale', 'cambio_aprobado'));

-- movimientos_sorteo es de solo añadir también por trigger: solo se permite que miembro_id pase a null
-- (cuando se borra a alguien) y que se vaya con el san entero.
create function public.movimiento_inmutable() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    if new.miembro_id is null and (to_jsonb(new) - 'miembro_id') = (to_jsonb(old) - 'miembro_id') then
      return new;
    end if;
    raise exception 'Un movimiento anotado no se puede cambiar';
  end if;
  if exists (select 1 from public.sanes s where s.id = old.san_id) then
    raise exception 'Un movimiento anotado no se puede borrar';
  end if;
  return old;
end;
$$;
create trigger movimiento_inmutable before update or delete on public.movimientos_sorteo
  for each row execute function public.movimiento_inmutable();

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
  insert into public.movimientos_sorteo (san_id, miembro_id, tipo, nombre, de_n, a_n, de_fecha, a_fecha, detalle, por)
  select p_san, case when exists (select 1 from public.miembros m where m.id = (x ->> 'miembro')::uuid) then (x ->> 'miembro')::uuid end,
         case when x ->> 'tipo' in ('fecha', 'turno_fijo') and nullif(current_setting('misan.tipo_mov', true), '') is not null then current_setting('misan.tipo_mov', true) else x ->> 'tipo' end, x ->> 'nombre', (x ->> 'de_n')::smallint, (x ->> 'a_n')::smallint,
         (x ->> 'de_fecha')::date, (x ->> 'a_fecha')::date,
         jsonb_build_object('miembro', x ->> 'miembro', 'de', x -> 'de', 'a', x -> 'a'), auth.uid()
    from jsonb_array_elements(v_dif) x;
  update public.sanes set foto_anotada = v_ahora where id = p_san;
end;
$function$;

create or replace function public.repetir_sorteo(p_san uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  o public.sorteos;
  v_r jsonb;
  v_reproduce boolean;
  v_ahora jsonb;
  v_dif jsonb;
  v_lista jsonb;
  v_estado text;
begin
  perform public.quien();
  if not public.es_miembro(p_san) then raise exception 'No eres miembro de este san'; end if;
  select * into o from public.sorteos x where x.san_id = p_san and x.fecha_id is null order by x.hecho desc limit 1;
  if not found then raise exception 'Este san no se sorteó'; end if;
  v_r := public.repartir(o.semilla, o.entrada -> 'entran', o.entrada -> 'fechas');
  v_reproduce := (v_r ->> 'ok')::boolean and not exists (
    select 1 from jsonb_array_elements(v_r -> 'asignacion') a
     where not exists (select 1 from jsonb_array_elements(o.resultado) g
                        where g ->> 'miembro' = a ->> 'miembro' and (g ->> 'n')::int = (a ->> 'n')::int));
  v_ahora := public.foto_lista(p_san);
  v_dif := case when o.foto is null then '[]'::jsonb else public.diff_fotos(o.foto, v_ahora) end;
  v_lista := (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(v_dif) x where x ->> 'tipo' <> 'fecha');
  v_estado := case when o.foto is null then 'sin_datos' when jsonb_array_length(v_lista) > 0 then 'lista_cambiada'
                   when jsonb_array_length(v_dif) > 0 then 'movido' else 'igual' end;
  return jsonb_build_object(
    'estado', v_estado,
    'igual', v_estado = 'igual',
    'reproduce', v_reproduce,
    'diferencias', case when v_estado = 'lista_cambiada' then v_lista else v_dif end,
    'movimientos', coalesce((
      select jsonb_agg(jsonb_build_object('tipo', mv.tipo, 'nombre', coalesce(m.nombre, mv.nombre),
               'de_n', mv.de_n, 'a_n', mv.a_n, 'de_fecha', mv.de_fecha, 'a_fecha', mv.a_fecha,
               'por', mv.por, 'por_nombre', (select mm.nombre from public.miembros mm where mm.san_id = p_san and mm.persona_id = mv.por limit 1),
               'cuando', mv.cuando) order by mv.cuando)
        from public.movimientos_sorteo mv left join public.miembros m on m.id = mv.miembro_id
       where mv.san_id = p_san), '[]'::jsonb));
end;
$function$;

create or replace function public.sortear_reparto(p_san uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  v_fechas date[];
  v_ent jsonb;
  v_sem text;
  v_r jsonb;
  v_res jsonb;
  v_veces integer;
  v_tot numeric;
  v_huella text;
  v_prev public.sorteos;
  v_foto jsonb;
  v_cambios jsonb;
  a jsonb;
  v_f uuid;
  v_hay_fechas boolean;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede sortear';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede sortear'; end if;
  if s.orden <> 'sorteo_app' then raise exception 'Este san no se sortea en la app'; end if;
  perform 1 from public.miembros m where m.san_id = p_san for update;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado = 'invitado'
              and not exists (select 1 from public.cobros c where c.miembro_id = m.id and c.pedido)) then
    raise exception 'Falta gente por responder la invitación';
  end if;
  select coalesce(sum(m.numeros), 0) into v_tot from public.miembros m
   where m.san_id = p_san and m.estado in ('invitado', 'activo');
  if v_tot < s.cupo then
    raise exception 'Faltan miembros: hay % y el cupo es %', public.num_txt(v_tot), public.num_txt(s.cupo);
  end if;
  v_ent := public.entrada_sorteo(p_san);
  v_hay_fechas := exists (select 1 from public.fechas f where f.san_id = p_san);
  if not v_hay_fechas then
    v_fechas := public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias, s.cupo / s.numeros_por_fecha);
    v_ent := jsonb_set(v_ent, '{fechas}', (
      select jsonb_agg(jsonb_build_object('n', t.i, 'fecha', t.d, 'cap', s.numeros_por_fecha) order by t.i)
        from unnest(v_fechas) with ordinality as t(d, i)));
  end if;
  v_huella := encode(extensions.digest(v_ent::text, 'sha256'), 'hex');
  select * into v_prev from public.sorteos o where o.san_id = p_san and o.fecha_id is null order by o.hecho desc limit 1;
  if found and v_prev.huella = v_huella then
    raise exception 'Este san ya se sorteó con esta lista.';
  end if;
  v_sem := encode(extensions.gen_random_bytes(16), 'hex');
  v_r := public.repartir(v_sem, v_ent -> 'entran', v_ent -> 'fechas');
  if not (v_r ->> 'ok')::boolean then
    if (v_r ->> 'tope_de_pasos')::boolean then
      return jsonb_build_object('ok', false, 'tope_de_pasos', true,
        'mensaje', 'No se encontró un reparto a tiempo. Vuelve a intentarlo.');
    end if;
    return jsonb_build_object('ok', false, 'tope_de_pasos', false,
      'mensaje', format('A %s no le caben sus números juntos.', v_r ->> 'no_cabe'),
      'no_cabe', v_r ->> 'no_cabe', 'libres', v_r -> 'libres');
  end if;
  -- con el reparto en la mano: guarda (los triggers no anotan esto, es el sorteo mismo)
  perform set_config('misan.sin_anotar', 'on', true);
  if not v_hay_fechas then
    insert into public.fechas (san_id, n, fecha)
    select p_san, t.i::smallint, t.d from unnest(v_fechas) with ordinality as t(d, i);
  end if;
  delete from public.cobros c using public.fechas f
   where c.fecha_id = f.id and f.san_id = p_san and not c.pedido;
  v_res := '[]'::jsonb;
  for a in select x from jsonb_array_elements(v_r -> 'asignacion') x loop
    select f.id into v_f from public.fechas f where f.san_id = p_san and f.n = (a ->> 'n')::int;
    insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido)
    select v_f, m.id, m.numeros, s.pago_via, false from public.miembros m where m.id = (a ->> 'miembro')::uuid;
    v_res := v_res || jsonb_build_object('miembro', a ->> 'miembro', 'n', (a ->> 'n')::int,
      'numeros', (select m.numeros from public.miembros m where m.id = (a ->> 'miembro')::uuid));
  end loop;
  v_foto := public.foto_lista(p_san);
  -- qué cambió en la lista respecto al sorteo anterior (sin contar dónde cayó cada quien)
  v_cambios := case when v_prev.id is null or v_prev.foto is null then '[]'::jsonb else (
    select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(public.diff_fotos(v_prev.foto, v_foto)) x
     where x ->> 'tipo' <> 'fecha') end;
  insert into public.sorteos (san_id, clave, semilla, hecho_por, resultado, entrada, fuera, huella, foto, cambios)
  values (p_san, s.clave, v_sem, auth.uid(), v_res, v_ent, v_ent -> 'fijos', v_huella, v_foto, v_cambios);
  update public.sanes set foto_anotada = v_foto where id = p_san;
  perform set_config('misan.sin_anotar', '', true);
  select count(*) into v_veces from public.sorteos o where o.san_id = p_san and o.fecha_id is null;
  return jsonb_build_object('ok', true, 'clave', v_sem, 'veces', v_veces, 'resultado', v_res);
end;
$function$;

create or replace function public.guardar_reparto(p_san uuid, p_fechas jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  e jsonb;
  c jsonb;
  v_fecha uuid;
  v_antes jsonb;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza guarda el reparto';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se cambia el reparto'; end if;
  perform public.validar_reparto(p_san, p_fechas);
  if s.orden = 'sorteo_app' and exists (
    select 1 from jsonb_array_elements(p_fechas) ee, jsonb_array_elements(ee -> 'cobros') cc
     where not coalesce((cc ->> 'pedido')::boolean, false)
       and not exists (select 1 from public.cobros k join public.fechas f on f.id = k.fecha_id
                        where k.miembro_id = (cc ->> 'miembro')::uuid and not k.pedido
                          and f.san_id = p_san and f.n = (ee ->> 'n')::int)
  ) then
    raise exception 'En un san que se sortea en la app solo se colocan a mano los turnos pedidos';
  end if;
  perform set_config('misan.sin_anotar', 'on', true);
  v_antes := public.cobros_de(p_san);
  delete from public.fechas where san_id = p_san;
  for e in select * from jsonb_array_elements(p_fechas) loop
    insert into public.fechas (san_id, n, fecha)
    values (p_san, (e ->> 'n')::smallint, (e ->> 'fecha')::date)
    returning id into v_fecha;
    for c in select * from jsonb_array_elements(e -> 'cobros') loop
      insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido)
      values (v_fecha, (c ->> 'miembro')::uuid, (c ->> 'numeros')::numeric, (c ->> 'via')::public.via_pago,
              coalesce((c ->> 'pedido')::boolean, false));
    end loop;
  end loop;
  perform set_config('misan.sin_anotar', '', true);
  perform public.anotar_cambios(p_san);
end;
$function$;

create or replace function public.activar_san(p_san uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; o public.sorteos;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede empezar el san';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó'; end if;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado = 'invitado') then
    raise exception 'Falta gente por responder la invitación';
  end if;
  if s.orden = 'rifa_cada_entrega' then
    -- Sin reparto: cada entrega se rifa después. Solo hay que tener las fechas y el cupo lleno.
    if public.numeros_ocupados(p_san) <> s.cupo then
      raise exception 'Los números de los miembros suman % y el cupo es %',
        public.num_txt(public.numeros_ocupados(p_san)), s.cupo;
    end if;
    if exists (select 1 from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo')
                and m.numeros <> s.numeros_por_fecha) then
      raise exception 'En un san que se rifa cada quien lleva los números de una entrega (%)', public.num_txt(s.numeros_por_fecha);
    end if;
    if not exists (select 1 from public.fechas f where f.san_id = p_san) then
      insert into public.fechas (san_id, n, fecha)
      select p_san, t.i::smallint, t.d
        from unnest(public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias,
                                           s.cupo / s.numeros_por_fecha)) with ordinality as t(d, i);
    end if;
  else
    if s.orden = 'sorteo_app' then
      select * into o from public.sorteos x where x.san_id = p_san and x.fecha_id is null order by x.hecho desc limit 1;
      if not found then raise exception 'Falta sortear el orden.'; end if;
      if o.foto is not null and exists (
        select 1 from jsonb_array_elements(public.diff_fotos(o.foto, public.foto_lista(p_san))) x where x ->> 'tipo' <> 'fecha'
      ) then
        raise exception 'Falta sortear: la lista cambió después del último sorteo.';
      end if;
    end if;
    perform public.validar_reparto(p_san, public.reparto_guardado(p_san));
  end if;
  update public.sanes set estado = 'activo' where id = p_san;
end;
$function$;

create or replace function public.resolver_cambio(p_cambio uuid, p_acepta boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  x public.cambios_turno;
  v_antes jsonb;
begin
  perform public.quien();
  select * into x from public.cambios_turno where id = p_cambio for update;
  if not found then raise exception 'Ese cambio no existe'; end if;
  if not public.es_organizadora(x.san_id) then raise exception 'Solo quien organiza resuelve cambios'; end if;
  if x.estado <> 'pedido' then raise exception 'Ese cambio ya se resolvió'; end if;
  if p_acepta then
    if (select c.numeros from public.cobros c where c.fecha_id = x.fecha_de_id and c.miembro_id = x.de_miembro_id)
       is distinct from
       (select c.numeros from public.cobros c where c.fecha_id = x.fecha_con_id and c.miembro_id = x.con_miembro_id) then
      raise exception 'Solo se pueden cambiar turnos entre quienes llevan los mismos números';
    end if;
    v_antes := public.cobros_de(x.san_id);
    perform set_config('misan.tipo_mov', 'cambio_aprobado', true);
    begin
      update public.cobros set fecha_id = x.fecha_con_id
       where fecha_id = x.fecha_de_id and miembro_id = x.de_miembro_id;
      update public.cobros set fecha_id = x.fecha_de_id
       where fecha_id = x.fecha_con_id and miembro_id = x.con_miembro_id;
    exception when unique_violation then
      raise exception 'No se puede cambiar: ya cobra en esa fecha';
    end;
    perform set_config('misan.tipo_mov', '', true);
    perform public.mover_registrado(x.san_id, v_antes);
  end if;
  update public.cambios_turno
     set estado = case when p_acepta then 'aceptado' else 'rechazado' end, resuelto_por = auth.uid()
   where id = p_cambio;
end;
$function$;

create or replace function public.retirar_invitacion(p_san uuid, p_miembro uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; m public.miembros;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza retira invitaciones';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se retiran invitaciones'; end if;
  select * into m from public.miembros where id = p_miembro and san_id = p_san;
  if not found then raise exception 'Esa persona no está en este san'; end if;
  if m.estado <> 'invitado' then raise exception 'Solo se retira a quien todavía no aceptó'; end if;
  delete from public.cobros where miembro_id = p_miembro;
  delete from public.miembros where id = p_miembro;
end;
$function$;

revoke execute on function public.movimiento_inmutable() from public, anon, authenticated;
revoke execute on function public.anotar_cambios(uuid), public.repetir_sorteo(uuid), public.sortear_reparto(uuid),
  public.guardar_reparto(uuid, jsonb), public.activar_san(uuid), public.resolver_cambio(uuid, boolean)
  from public, anon;
revoke execute on function public.anotar_cambios(uuid) from authenticated;
grant execute on function public.repetir_sorteo(uuid), public.sortear_reparto(uuid),
  public.guardar_reparto(uuid, jsonb), public.activar_san(uuid), public.resolver_cambio(uuid, boolean)
  to authenticated;
