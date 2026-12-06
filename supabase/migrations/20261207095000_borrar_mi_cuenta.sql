-- DB19 punto 5: borrar mi cuenta.
-- Los sanes ya terminados o cancelados sobreviven a quien los organizó: organizadora_id puede quedar nula («cuenta borrada»).
-- Ojo: sanes.organizadora_id y miembros.persona_id NO eran «on delete cascade» sino «no action»: un borrado directo de auth.users fallaba, no arrasaba.
alter table public.sanes alter column organizadora_id drop not null;

CREATE OR REPLACE FUNCTION public.ver_invitacion(p_clave text)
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
         s.estado
  from public.sanes s
  left join public.personas pe on pe.id = s.organizadora_id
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

create function public.borrar_mi_cuenta() returns void
language plpgsql security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); r record; v_lista text; v_n integer; v_miembros uuid[];
begin
  -- 1. Obligaciones vivas: se piden TODAS antes de tocar nada.
  select string_agg(distinct s.nombre, ', '), count(distinct s.id) into v_lista, v_n
    from public.sanes s
   where s.estado = 'activo'
     and (s.organizadora_id = v_yo
          or exists (select 1 from public.miembros m where m.san_id = s.id and m.persona_id = v_yo and m.estado in ('activo', 'invitado')));
  if v_n > 0 then
    raise exception 'No puedes borrar tu cuenta todavía: sigues en % (el san sigue en marcha). Cuando termine, o si te sacan, podrás borrarla.', v_lista;
  end if;
  select string_agg(distinct s.nombre, ', '), count(distinct s.id) into v_lista, v_n
    from public.miembros m join public.sanes s on s.id = m.san_id
   where m.persona_id = v_yo and s.estado <> 'formando'
     and (exists (select 1 from public.pagos p where (p.de_miembro_id = m.id or p.para_miembro_id = m.id) and p.estado in ('pendiente', 'enviado'))
          or exists (select 1 from public.cubiertas u where u.estado = 'abierta' and (u.deudor_miembro_id = m.id or u.cubre_miembro_id = m.id or u.cobra_miembro_id = m.id))
          or exists (select 1 from public.salidas x where x.estado in ('buscando', 'esperando_persona', 'por_devolver') and (x.miembro_id = m.id or x.toma_miembro_id = m.id)));
  if v_n > 0 then
    raise exception 'No puedes borrar tu cuenta todavía: sigues en % (hay pagos o cuentas sin cerrar).', v_lista;
  end if;

  -- 2. Sanes en formación: los que organiza se borran (avisa a su gente); en los demás sale.
  for r in select s.id from public.sanes s where s.estado = 'formando' and s.organizadora_id = v_yo loop
    perform public.borrar_san(r.id);
  end loop;
  for r in select distinct m.san_id from public.miembros m join public.sanes s on s.id = m.san_id
            where m.persona_id = v_yo and s.estado = 'formando' and m.estado in ('activo', 'invitado') loop
    perform public.salir_del_san(r.san_id);
  end loop;

  -- 3. Lo que queda (sanes terminados, cancelados, o filas que salieron): se queda el nombre, sin cuenta enlazada.
  select coalesce(array_agg(m.id), '{}') into v_miembros from public.miembros m where m.persona_id = v_yo;
  perform set_config('misan.sin_anotar', 'on', true);
  delete from public.miembros_contacto where miembro_id = any (v_miembros);
  update public.pagos set captura_path = null where captura_path like v_yo::text || '/%';
  update public.pagos set revisado_por = null where revisado_por = v_yo;
  update public.cambios_turno set resuelto_por = null where resuelto_por = v_yo;
  update public.sanes set organizadora_id = null where organizadora_id = v_yo;   -- solo quedan terminados o cancelados
  update public.miembros set persona_id = null where persona_id = v_yo;
  perform set_config('misan.sin_anotar', '', true);

  -- 4. Almacén: NO se borran archivos por SQL (quedarían huérfanos en el almacén); un trabajo aparte los limpia con la API.
  -- Se suelta solo el dueño, por si la cuenta no se pudiera borrar con él puesto.
  update storage.objects set owner = null where owner = v_yo;
  -- Mensajes con su teléfono.
  delete from public.mensajes where persona_id = v_yo;

  -- 5. La cuenta: personas, personas_privado, cuentas de cobro, avisos y demás cuelgan de ella (on delete cascade).
  delete from auth.users where id = v_yo;
end $$;
revoke all on function public.borrar_mi_cuenta() from public, anon;
grant execute on function public.borrar_mi_cuenta() to authenticated;
