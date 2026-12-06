-- Cambiar cuántos lugares tiene un san que aún se está formando.
-- Se anota cuándo cambió el cupo: un sorteo hecho antes deja de valer (activar_san pide sortear otra vez y repetir_sorteo dice
-- «lista_cambiada»), igual que cuando cambia la lista de gente.

alter table public.sanes add column cupo_cambiado timestamptz;
alter table public.movimientos_sorteo drop constraint movimientos_sorteo_tipo_check;
alter table public.movimientos_sorteo add constraint movimientos_sorteo_tipo_check
  check (tipo in ('fecha', 'numeros', 'turno_fijo', 'entra', 'sale', 'cambio_aprobado', 'pedido_por', 'salida', 'sin_app', 'cupo'));

create function public.cambiar_cupo(p_san uuid, p_cupo numeric) returns void
language plpgsql security definer set search_path = '' as $$
declare
  s public.sanes;
  v_ocupados numeric;
  v_hay boolean;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza cambia cuántos lugares tiene el san.';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: ya no se cambian los lugares.'; end if;
  if p_cupo is null or p_cupo <> trunc(p_cupo) or p_cupo < 2 then raise exception 'El san necesita al menos 2 lugares.'; end if;
  if p_cupo > 1000 then raise exception 'El cupo va de 2 a 1000 números'; end if;
  if p_cupo % s.numeros_por_fecha <> 0 then raise exception 'Los lugares tienen que cuadrar con los números por fecha.'; end if;
  if s.medios and ((p_cupo * s.cuota) % s.numeros_por_fecha <> 0 or ((p_cupo * s.cuota) / s.numeros_por_fecha) % 2 <> 0) then
    raise exception 'Con medio número, lo que paga cada número tiene que ser par';
  end if;
  perform 1 from public.miembros m where m.san_id = p_san order by m.id for update;
  v_ocupados := public.numeros_ocupados(p_san);
  if v_ocupados > p_cupo then
    raise exception 'Ya hay % números ocupados: no puede haber menos lugares.', public.num_txt(v_ocupados);
  end if;
  if p_cupo = s.cupo then return; end if;
  v_hay := exists (select 1 from public.fechas f where f.san_id = p_san)
        or exists (select 1 from public.sorteos o where o.san_id = p_san);
  if v_hay then
    -- Las fechas, los turnos y el sorteo se hicieron con el cupo anterior y ya no valen: se quitan las fechas y sus cobros
    -- (con el san formando no puede haber pagos) y el sorteo queda como no vigente (cupo_cambiado). No se anotan como
    -- movimientos de cada persona: se anota un solo movimiento «cupo».
    perform set_config('misan.sin_anotar', 'on', true);
    delete from public.cobros c using public.fechas f where c.fecha_id = f.id and f.san_id = p_san;
    delete from public.fechas where san_id = p_san;
    insert into public.movimientos_sorteo (san_id, miembro_id, tipo, nombre, detalle, por)
    values (p_san, null, 'cupo', null, jsonb_build_object('de', s.cupo, 'a', p_cupo), auth.uid());
    update public.sanes set foto_anotada = case when foto_anotada is null then null else public.foto_lista(p_san) end
     where id = p_san;
    perform set_config('misan.sin_anotar', '', true);
  end if;
  update public.sanes set cupo = p_cupo::integer, cupo_cambiado = case when v_hay then clock_timestamp() else cupo_cambiado end
   where id = p_san;
end;
$$;
revoke execute on function public.cambiar_cupo(uuid, numeric) from public, anon, authenticated;
grant execute on function public.cambiar_cupo(uuid, numeric) to authenticated;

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
  if (select count(*) from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo')) < 2 then
    raise exception 'El san necesita al menos 2 personas.';
  end if;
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
  v_huella := encode(extensions.digest((jsonb_set(v_ent, '{fijos}', coalesce((
      select jsonb_agg(f - 'pedido_por' order by o) from jsonb_array_elements(v_ent -> 'fijos') with ordinality t(f, o)), '[]'::jsonb)))::text, 'sha256'), 'hex');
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
  if (select count(*) from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo')) < 2 then
    raise exception 'El san necesita al menos 2 personas.';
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
      if s.cupo_cambiado is not null and o.hecho < s.cupo_cambiado then
        raise exception 'Falta sortear: cambió el número de lugares después del último sorteo.';
      end if;
      if o.foto is not null and exists (
        select 1 from jsonb_array_elements(public.diff_fotos(o.foto, public.foto_lista(p_san))) x where x ->> 'tipo' not in ('fecha', 'pedido_por')
      ) then
        raise exception 'Falta sortear: la lista cambió después del último sorteo.';
      end if;
    end if;
    perform public.validar_reparto(p_san, public.reparto_guardado(p_san));
  end if;
  update public.sanes set estado = 'activo' where id = p_san;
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
  sx public.sanes;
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
  v_lista := (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(v_dif) x where x ->> 'tipo' not in ('fecha', 'pedido_por'));
  v_estado := case when o.foto is null then 'sin_datos' when jsonb_array_length(v_lista) > 0 then 'lista_cambiada'
                   when jsonb_array_length(v_dif) > 0 then 'movido' else 'igual' end;
  -- si cambió el cupo después del sorteo, el sorteo ya no vale
  select * into sx from public.sanes where id = p_san;
  if sx.cupo_cambiado is not null and sx.cupo_cambiado > o.hecho then
    v_estado := 'lista_cambiada';
    v_lista := v_lista || jsonb_build_array(jsonb_build_object('tipo', 'cupo', 'a', sx.cupo));
  end if;
  return jsonb_build_object(
    'estado', v_estado,
    'igual', v_estado = 'igual',
    'reproduce', v_reproduce,
    'diferencias', case when v_estado = 'lista_cambiada' then v_lista else v_dif end,
    'movimientos', coalesce((
      select jsonb_agg(jsonb_build_object('tipo', mv.tipo, 'nombre', coalesce(m.nombre, mv.nombre),
               'de_n', mv.de_n, 'a_n', mv.a_n, 'de_fecha', mv.de_fecha, 'a_fecha', mv.a_fecha,
               'por', mv.por, 'por_nombre', coalesce((select mm.nombre from public.miembros mm where mm.san_id = p_san and mm.persona_id = mv.por limit 1), mv.por_nombre),
               'cuando', mv.cuando) order by mv.cuando)
        from public.movimientos_sorteo mv left join public.miembros m on m.id = mv.miembro_id
       where mv.san_id = p_san), '[]'::jsonb));
end;
$function$;

grant execute on function public.sortear_reparto(uuid), public.activar_san(uuid), public.repetir_sorteo(uuid) to authenticated;
