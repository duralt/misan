-- DB29: un san tiene como máximo 100 números. Tope diario de personas nuevas: 200 (para poder armar un san de 100 en un día).
-- No se tocan los sanes que ya existan.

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
  if v_cupo is null or v_cupo not between 2 and 100 then
    raise exception 'Un san puede tener de 2 a 100 números';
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

CREATE OR REPLACE FUNCTION public.cambiar_cupo(p_san uuid, p_cupo numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  if p_cupo > 100 then raise exception 'Un san puede tener de 2 a 100 números'; end if;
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
$function$;

update public.topes_limites set limite = 200, descripcion = '200 personas nuevas' where tipo = 'personas';
