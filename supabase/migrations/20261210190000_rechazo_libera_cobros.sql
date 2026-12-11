-- DB45: «No voy» en un san que se forma deja el san como si quien organiza hubiera quitado a la persona (sin cobros), con el rastro del rechazo;
-- activar_san dice con nombres quién no tiene fecha; se puede volver a invitar a quien dijo que no.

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
  delete from public.cobros where miembro_id = m.id;
  update public.miembros set estado = 'rechazo', unido = null where id = m.id;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida', format('%s rechazó la invitación a %s', public.nombre_corto(m.nombre), s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', m.id));
end;
$function$
;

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
  if not p_acepta then delete from public.cobros where miembro_id = p_miembro; end if;
  update public.miembros
     set estado = case when p_acepta then 'activo'::public.estado_miembro else 'rechazo'::public.estado_miembro end,
         unido = case when p_acepta then now() else null end
   where id = p_miembro;
  perform public.aviso(s.organizadora_id, 'invitacion_respondida', format('%s %s la invitación a %s', public.nombre_corto(m.nombre), case when p_acepta then 'aceptó' else 'rechazó' end, s.nombre), jsonb_build_object('san_id', s.id, 'miembro_id', p_miembro));
end;
$function$
;

CREATE OR REPLACE FUNCTION public.activar_san(p_san uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.sanes; o public.sorteos; v_sin text; v_n_sin int;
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
    if s.orden = 'a_mano' then
      select string_agg(x.nombre, ', ' order by x.nombre), count(*) into v_sin, v_n_sin from (
        select m.nombre from public.miembros m
         where m.san_id = p_san and m.estado = 'activo'
           and not exists (select 1 from public.cobros k where k.miembro_id = m.id)) x;
      if v_n_sin = 1 then
        raise exception 'Falta una fecha por poner: % no tiene fecha de cobro.', v_sin;
      elsif v_n_sin > 1 then
        raise exception 'Faltan fechas por poner: % no tienen fecha de cobro.', regexp_replace(v_sin, ', ([^,]*)$', ' y \1');
      end if;
    end if;
    perform public.validar_reparto(p_san, public.reparto_guardado(p_san));
  end if;
  update public.sanes set estado = 'activo' where id = p_san;
end;
$function$
;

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
    v_tel := null;
  else
    v_tel := public.telefono_o_error(p_telefono);
    if exists (select 1 from public.personas_privado pp where pp.persona_id = auth.uid() and pp.telefono = v_tel) then raise exception 'Ese número es el tuyo'; end if;
  end if;
  perform public.revisar_numeros(s.medios, p_numeros);
  if s.tope_por_persona is not null and p_numeros > s.tope_por_persona then
    raise exception 'Pasa el tope de % por persona', public.num_txt(s.tope_por_persona);
  end if;
  if v_tel is not null and exists (
    select 1 from public.miembros_contacto c join public.miembros m on m.id = c.miembro_id
    where m.san_id = p_san and c.telefono = v_tel and m.estado in ('invitado', 'activo')
  ) then
    raise exception 'Ya invitaste a ese número';
  end if;
  perform public.revisar_tope_personas(p_san);
  if p_numeros > s.cupo - public.numeros_ocupados(p_san) then
    raise exception 'Solo quedan % números', public.num_txt(s.cupo - public.numeros_ocupados(p_san));
  end if;
  perform public.usar_tope('personas');
  if coalesce(p_sin_app, false) then
    return public.agregar_sin_app(p_san, p_nombre, v_tel, p_numeros);
  end if;
  v_persona := public.persona_por_telefono(v_tel);
  if v_persona = auth.uid() then raise exception 'Ese número es el tuyo'; end if;
  -- quien dijo «No voy» se puede volver a invitar: el rastro anterior se cambia por la invitación nueva
  if v_persona is not null then
    delete from public.cobros where miembro_id in (select m.id from public.miembros m where m.san_id = p_san and m.persona_id = v_persona and m.estado = 'rechazo');
    delete from public.miembros m where m.san_id = p_san and m.persona_id = v_persona and m.estado = 'rechazo';
  end if;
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
$function$
;


-- Saneo de lo que ya está en la base: quien dijo «No voy» con el san todavía formándose no puede seguir ocupando fechas.
do $$
declare v_n int;
begin
  perform set_config('misan.sin_anotar', 'on', true);
  with d as (
    delete from public.cobros c using public.miembros m, public.sanes s
     where c.miembro_id = m.id and m.estado = 'rechazo' and s.id = m.san_id and s.estado = 'formando'
    returning c.id)
  select count(*) into v_n from d;
  perform set_config('misan.sin_anotar', '', true);
  raise notice 'DB45: % cobros de personas que dijeron «No voy» quitados', v_n;
end $$;
