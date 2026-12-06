-- DB19.4 · ver_invitacion devuelve también el estado del san (al final). Con la clave de un san que ya no está en formación
-- solo trae nombre del san, quién organiza y estado (lo demás va nulo).

drop function public.ver_invitacion(text);

create or replace function public.ver_invitacion(p_clave text)
 RETURNS TABLE(nombre text, modalidad modalidad_san, frecuencia frecuencia_san, cuota integer, cupo integer, organizadora text, lugares_libres numeric, medios boolean, ganancia_pct smallint, ganancia_por_numero integer, orden orden_san, dias smallint[], primera_fecha date, numeros_por_fecha integer, tope_por_persona numeric, entran_solos boolean, para_nombre text, numeros numeric, personal boolean, por_salida boolean, sale_nombre text, estado estado_san)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select s.nombre,
         case when dato then s.modalidad end,
         case when dato then s.frecuencia end,
         case when dato then s.cuota end,
         case when dato then s.cupo end,
         pe.nombre || coalesce(' ' || left(nullif(trim(pe.apellido), ''), 1) || '.', ''),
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
         s.estado
  from public.sanes s
  join public.personas pe on pe.id = s.organizadora_id
  left join lateral (
    select m.nombre, m.numeros, (select ms.nombre from public.salidas x join public.miembros ms on ms.id = x.miembro_id
                                  where x.toma_miembro_id = m.id and x.estado = 'esperando_persona' limit 1) as sale_nombre
      from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id
     where c.codigo = trim(coalesce(p_clave, '')) and m.san_id = s.id
       and ((m.estado = 'invitado' and s.estado = 'formando') or m.sin_app
            or public.salida_que_espera(m.id) is not null)
  ) per on true
  cross join lateral (select (s.estado = 'formando' or per.nombre is not null) as dato) d
  -- un san que ya empezó (o terminó) con su clave: solo se dice que existe, quién organiza y en qué estado está
  where s.clave = upper(trim(coalesce(p_clave, ''))) or per.nombre is not null;
$function$;

grant execute on function public.ver_invitacion(text) to anon, authenticated;
