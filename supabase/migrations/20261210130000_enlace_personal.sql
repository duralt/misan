-- DB39: el enlace personal sobrevive al guardado del armado; el nombre lo pone quien acepta; ver_invitacion dice su fecha de cobro.
CREATE OR REPLACE FUNCTION public.armar_san(p_san uuid, p_fechas jsonb, p_gente jsonb, p_cupo numeric DEFAULT NULL::numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s public.sanes;
  v_org public.miembros;
  v_n integer;
  v_orgs integer;
  v_total numeric;
  v_tels text[] := '{}';
  v_sin_tel integer := 0;
  v_tel text;
  v_persona uuid;
  v_m uuid;
  v_fecha uuid;
  v_nombre text;
  v_numeros numeric;
  v_sorteo boolean;
  v_yo boolean;
  e jsonb;
  c jsonb;
  r record;
  v_cods text[];
  v_usados text[] := '{}';
  v_cod text;
begin
  perform set_config('misan.sin_anotar', 'on', true);
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then
    raise exception 'Solo quien organiza puede armar el san';
  end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: no se puede armar'; end if;
  if s.orden = 'rifa_cada_entrega' then raise exception 'En un san que se rifa no se arman turnos.'; end if;
  v_sorteo := s.orden = 'sorteo_app';
  perform 1 from public.miembros m where m.san_id = p_san for update;
  if exists (select 1 from public.miembros m where m.san_id = p_san and m.rol = 'miembro' and m.estado = 'activo' and not m.sin_app) then
    raise exception 'Ya hay gente que entró a este san: cambia los números y las fechas uno por uno';
  end if;
  select * into v_org from public.miembros where san_id = p_san and rol = 'organizadora';
  -- DB16: el cambio de cupo va en la misma transacción: si el armado falla, el cupo no cambia
  if p_cupo is not null then
    perform public.cambiar_cupo(p_san, p_cupo);
    select * into s from public.sanes where id = p_san;
  end if;
  if p_fechas is null or jsonb_typeof(p_fechas) <> 'array' or p_gente is null or jsonb_typeof(p_gente) <> 'array' then
    raise exception 'El armado no tiene el formato correcto';
  end if;

  -- Fechas: de 1 a N, sin huecos y crecientes.
  v_n := s.cupo / s.numeros_por_fecha;
  if jsonb_array_length(p_fechas) <> v_n then
    raise exception 'El san necesita % fechas y vienen %', v_n, jsonb_array_length(p_fechas);
  end if;
  if exists (select 1 from jsonb_array_elements(p_fechas) x where (x ->> 'n') is null or (x ->> 'fecha') is null) then
    raise exception 'Falta el número o la fecha de una de las entregas';
  end if;
  if (select array_agg((x ->> 'n')::int order by (x ->> 'n')::int) from jsonb_array_elements(p_fechas) x)
     is distinct from (select array_agg(i) from generate_series(1, v_n) i) then
    raise exception 'Las fechas tienen que numerarse del 1 al %, sin huecos', v_n;
  end if;
  if exists (
    select 1 from (
      select (x ->> 'fecha')::date as f,
             lag((x ->> 'fecha')::date) over (order by (x ->> 'n')::int) as antes
      from jsonb_array_elements(p_fechas) x
    ) y where y.antes is not null and y.f <= y.antes
  ) then
    raise exception 'Las fechas tienen que ir de la más cercana a la más lejana';
  end if;

  -- Gente: cada persona cuadra por sí sola.
  select count(*) into v_orgs from jsonb_array_elements(p_gente) x where coalesce((x ->> 'yo')::boolean, false);
  if v_orgs > 1 then raise exception 'Solo una persona puede ser quien organiza'; end if;
  v_total := case when v_orgs = 0 then v_org.numeros else 0 end;
  for e in select x from jsonb_array_elements(p_gente) x loop
    v_nombre := trim(coalesce(e ->> 'nombre', ''));
    v_numeros := (e ->> 'numeros')::numeric;
    v_yo := coalesce((e ->> 'yo')::boolean, false);
    if v_yo and coalesce((e ->> 'sin_app')::boolean, false) then
      raise exception 'Quien organiza no puede ser una persona sin la app';
    end if;
    if v_nombre = '' then raise exception 'Falta el nombre de una persona'; end if;
    if v_numeros is null or v_numeros <= 0 then
      raise exception '% tiene que llevar más de cero números', v_nombre;
    end if;
    if s.tope_por_persona is not null and v_numeros > s.tope_por_persona then
      raise exception '% pasa el tope de % por persona', v_nombre, public.num_txt(s.tope_por_persona);
    end if;
    perform public.revisar_numeros(s.medios, v_numeros, s.numeros_por_fecha);
    if jsonb_typeof(coalesce(e -> 'cobros', '[]'::jsonb)) <> 'array' then
      raise exception 'Los cobros de % no tienen el formato correcto', v_nombre;
    end if;
    if exists (
      select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
      where (k ->> 'n') is null or (k ->> 'n')::int not between 1 and v_n
         or coalesce((k ->> 'numeros')::numeric, 0) <= 0
    ) then
      raise exception 'Un cobro de % tiene fecha o números que no valen', v_nombre;
    end if;
    perform public.revisar_numeros(s.medios, (k ->> 'numeros')::numeric, s.numeros_por_fecha)
      from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k;
    if exists (
      select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
      group by (k ->> 'n')::int having count(*) > 1
    ) then
      raise exception '% aparece dos veces en la misma fecha', v_nombre;
    end if;
    if jsonb_array_length(coalesce(e -> 'cobros', '[]'::jsonb)) > 1 then
      raise exception 'Cada persona cobra en una sola fecha.';
    end if;
    if v_sorteo and exists (select 1 from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k
                             where not coalesce((k ->> 'pedido')::boolean, false)) then
      raise exception 'En un san que se sortea en la app solo se colocan a mano los turnos pedidos';
    end if;
    if not (v_sorteo and jsonb_array_length(coalesce(e -> 'cobros', '[]'::jsonb)) = 0)
       and (select coalesce(sum((k ->> 'numeros')::numeric), 0)
          from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k) <> v_numeros then
      raise exception '% lleva % números pero sus cobros suman %', v_nombre, public.num_txt(v_numeros),
        public.num_txt((select coalesce(sum((k ->> 'numeros')::numeric), 0)
           from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k));
    end if;
    if not v_yo then
      if nullif(trim(coalesce(e ->> 'telefono', '')), '') is null then
        if not coalesce((e ->> 'sin_app')::boolean, false) then v_sin_tel := v_sin_tel + 1; end if;
      else
        v_tel := public.normalizar_telefono(e ->> 'telefono');
        if v_tel is null then raise exception 'El teléfono de % necesita el código del país.', v_nombre; end if;
        if v_tel = any (v_tels) then raise exception 'Hay un teléfono repetido'; end if;
        v_tels := v_tels || v_tel;
        if public.persona_por_telefono(v_tel) = auth.uid()
           or exists (select 1 from public.personas_privado pp where pp.persona_id = auth.uid() and pp.telefono = v_tel) then
          raise exception 'El teléfono de % es el tuyo', v_nombre;
        end if;
      end if;
    end if;
    v_total := v_total + v_numeros;
  end loop;

  if v_sin_tel > 0 then
    raise exception '%', case when v_sin_tel = 1 then 'Falta 1 teléfono' else format('Faltan %s teléfonos', v_sin_tel) end;
  end if;

  -- El total y cada fecha.
  if v_total < s.cupo then
    raise exception '%', case when s.cupo - v_total = 1 then 'Falta 1 número por repartir'
                              else format('Faltan %s números por repartir', public.num_txt(s.cupo - v_total)) end;
  end if;
  if v_total > s.cupo then
    raise exception 'Sobran % números: el cupo es %', public.num_txt(v_total - s.cupo), s.cupo;
  end if;
  for r in
    select (x ->> 'n')::int as n,
           coalesce((select sum((k ->> 'numeros')::numeric)
                       from jsonb_array_elements(p_gente) g,
                            jsonb_array_elements(coalesce(g -> 'cobros', '[]'::jsonb)) k
                      where (k ->> 'n')::int = (x ->> 'n')::int), 0) as suma
    from jsonb_array_elements(p_fechas) x
    order by 1
  loop
    if (not v_sorteo and r.suma <> s.numeros_por_fecha) or (v_sorteo and r.suma > s.numeros_por_fecha) then
      raise exception 'La fecha % suma % de %', r.n, public.num_txt(r.suma), s.numeros_por_fecha;
    end if;
  end loop;

  if s.tope_personas is not null
     and jsonb_array_length(p_gente) + (case when v_orgs = 0 then 1 else 0 end) > s.tope_personas then
    raise exception 'Este san es de % personas y ya están completas', s.tope_personas;
  end if;
  perform public.usar_tope('personas', (select count(*)::int from jsonb_array_elements(p_gente) x where not coalesce((x ->> 'yo')::boolean, false)));
  -- Todo cuadra: se guarda en esta misma transacción.
  -- DB39: los enlaces personales de quien aún no aceptó sobreviven al guardado
  select coalesce(array_agg(c.codigo), '{}') into v_cods
    from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id
   where m.san_id = p_san and m.rol = 'miembro' and m.estado <> 'activo' and not m.sin_app;
  delete from public.fechas where san_id = p_san;
  delete from public.miembros where san_id = p_san and rol = 'miembro' and (estado <> 'activo' or sin_app);
  for e in select x from jsonb_array_elements(p_fechas) x order by (x ->> 'n')::int loop
    insert into public.fechas (san_id, n, fecha)
    values (p_san, (e ->> 'n')::smallint, (e ->> 'fecha')::date);
  end loop;
  for e in select x from jsonb_array_elements(p_gente) x loop
    v_numeros := (e ->> 'numeros')::numeric;
    if coalesce((e ->> 'yo')::boolean, false) then
      v_m := v_org.id;
      update public.miembros set numeros = v_numeros where id = v_m;
    else
      v_tel := public.normalizar_telefono(nullif(trim(coalesce(e ->> 'telefono', '')), ''));
      if coalesce((e ->> 'sin_app')::boolean, false) then
        v_m := public.agregar_sin_app(p_san, e ->> 'nombre', v_tel, v_numeros);
      else
        v_m := public.agregar_invitado(p_san, e ->> 'nombre', v_tel, v_numeros,
                                       public.persona_por_telefono(v_tel));
        v_cod := nullif(trim(coalesce(e ->> 'codigo', '')), '');
        if v_cod is not null and v_cod = any (v_cods) and not (v_cod = any (v_usados)) then
          update public.miembros_invitacion set codigo = v_cod where miembro_id = v_m;
          if found then v_usados := v_usados || v_cod; end if;
        end if;
      end if;
    end if;
    for c in select k from jsonb_array_elements(coalesce(e -> 'cobros', '[]'::jsonb)) k loop
      select f.id into v_fecha from public.fechas f where f.san_id = p_san and f.n = (c ->> 'n')::int;
      insert into public.cobros (fecha_id, miembro_id, numeros, via, pedido)
      values (v_fecha, v_m, (c ->> 'numeros')::numeric, s.pago_via, coalesce((c ->> 'pedido')::boolean, false));
    end loop;
  end loop;
  perform set_config('misan.sin_anotar', '', true);
  perform public.anotar_cambios(p_san);
exception
  when invalid_text_representation or invalid_datetime_format or datetime_field_overflow
       or invalid_parameter_value or numeric_value_out_of_range or null_value_not_allowed then
    raise exception 'El armado no tiene el formato correcto';
end;
$function$;

CREATE OR REPLACE FUNCTION public.aceptar_invitacion(p_codigo text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_yo uuid := public.quien(); v_nom text; v_cod text := trim(coalesce(p_codigo, '')); v_san uuid; m public.miembros; s public.sanes;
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
    -- DB39: el nombre lo pone quien acepta (el de su cuenta)
    select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Sin nombre') into v_nom from public.personas pe where pe.id = v_yo;
    update public.miembros set persona_id = v_yo, estado = 'activo', sin_app = false, unido = coalesce(unido, now()), nombre = coalesce(v_nom, nombre) where id = m.id;
  exception when unique_violation then
    raise exception 'Ya estás en este san.';
  end;
  -- Cobros de quien llevaba quien organiza: con el san formando vuelven al camino del san (como llevar_sin_app(false));
  -- con el san activo siguen por quien organiza (no se cambia el camino del dinero a mitad).
  if m.sin_app and s.estado = 'formando' then
    update public.cobros set via = s.pago_via where miembro_id = m.id;
  end if;
  delete from public.miembros_invitacion where miembro_id = m.id;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida', format('%s aceptó la invitación a %s', public.nombre_corto(coalesce(v_nom, m.nombre)), s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
  return m.id;
end;
$function$;

drop function public.ver_invitacion(text);
CREATE OR REPLACE FUNCTION public.ver_invitacion(p_clave text)
 RETURNS TABLE(nombre text, modalidad modalidad_san, frecuencia frecuencia_san, cuota integer, cupo integer, organizadora text, lugares_libres numeric, medios boolean, ganancia_pct smallint, ganancia_por_numero integer, orden orden_san, dias smallint[], primera_fecha date, numeros_por_fecha integer, tope_por_persona numeric, entran_solos boolean, para_nombre text, numeros numeric, personal boolean, por_salida boolean, sale_nombre text, estado estado_san, personas integer, tope_personas integer, mi_fecha date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select s.nombre,
         case when dato then s.modalidad end,
         case when dato then s.frecuencia end,
         case when dato then s.cuota end,
         case when dato then s.cupo end,
         coalesce(pe.nombre || coalesce(' ' || left(nullif(trim(pe.apellido), ''), 1) || '.', ''), 'Cuenta borrada'),
         case when dato then greatest(s.cupo - public.numeros_ocupados(s.id), 0) end,
         case when dato then s.medios end,
         case when dato then s.ganancia_pct end,
         case when dato then floor((s.cupo::numeric * s.cuota / s.numeros_por_fecha) * s.ganancia_pct / 100)::integer end,
         case when dato then s.orden end,
         case when dato then s.dias end,
         case when dato then coalesce((select min(f.fecha) from public.fechas f where f.san_id = s.id), s.primer_pago) end,
         case when dato then s.numeros_por_fecha end,
         case when dato then s.tope_por_persona end,
         case when dato then s.entran_solos end,
         per.nombre, per.numeros, per.nombre is not null,
         coalesce(per.sale_nombre is not null, false), per.sale_nombre,
         s.estado,
         case when dato then public.personas_ocupadas(s.id) end,
         case when dato then s.tope_personas end,
         per.mi_fecha
  from public.sanes s
  left join public.personas pe on pe.id = s.organizadora_id
  left join lateral (
    select m.nombre, m.numeros, (select ms.nombre from public.salidas x join public.miembros ms on ms.id = x.miembro_id
                                  where x.toma_miembro_id = m.id and x.estado = 'esperando_persona' limit 1) as sale_nombre,
           (select min(f.fecha) from public.cobros co join public.fechas f on f.id = co.fecha_id where co.miembro_id = m.id) as mi_fecha
      from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id
     where c.codigo = trim(coalesce(p_clave, '')) and m.san_id = s.id
       and ((m.estado = 'invitado' and s.estado = 'formando') or m.sin_app
            or public.salida_que_espera(m.id) is not null)
  ) per on true
  cross join lateral (select (s.estado = 'formando' or per.nombre is not null) as dato) d
  -- un san que ya empezó (o terminó) con su clave: solo se dice que existe, quién organiza y en qué estado está
  where s.clave = upper(trim(coalesce(p_clave, ''))) or per.nombre is not null;
$function$;

revoke all on function public.ver_invitacion(text) from public;
grant execute on function public.ver_invitacion(text) to anon, authenticated;
