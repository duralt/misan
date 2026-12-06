-- DB19.1 · un san que todavía no empezó: borrarlo, salirse, quitar a alguien y cambiar su nombre o su cuota.

create function public.borrar_san(p_san uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare s public.sanes; v_quien text; r record;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then raise exception 'Solo quien organiza borra el san'; end if;
  if s.estado <> 'formando' then raise exception 'Este san ya empezó: no se puede borrar.'; end if;
  select coalesce(nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'Quien organiza') into v_quien from public.personas pe where pe.id = auth.uid();
  for r in select distinct m.persona_id from public.miembros m
            where m.san_id = p_san and m.persona_id is not null and m.persona_id <> auth.uid() loop
    perform public.aviso(r.persona_id, 'san_borrado', format('%s borró el san %s', v_quien, s.nombre), jsonb_build_object('nombre', s.nombre));
  end loop;
  perform set_config('misan.sin_anotar', 'on', true);
  delete from public.borradores where san_id = p_san;
  delete from public.cobros c using public.fechas f where c.fecha_id = f.id and f.san_id = p_san;
  delete from public.sanes where id = p_san;
  perform set_config('misan.sin_anotar', '', true);
end;
$$;

create function public.salir_del_san(p_san uuid)
returns void language plpgsql security definer set search_path = '' as $$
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
  perform public.aviso(s.organizadora_id, 'miembro_salio', format('%s salió de %s', coalesce(nullif(trim(v_quien), ''), m.nombre), s.nombre),
                       jsonb_build_object('san_id', p_san));
end;
$$;

create function public.quitar_miembro(p_miembro uuid)
returns void language plpgsql security definer set search_path = '' as $$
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
  perform public.aviso(m.persona_id, 'quitado_del_san', format('%s te quitó de %s', v_quien, s.nombre), jsonb_build_object('nombre', s.nombre));
end;
$$;

create function public.cambiar_san(p_san uuid, p_nombre text default null, p_cuota integer default null)
returns void language plpgsql security definer set search_path = '' as $$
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
      perform public.aviso(r.persona_id, 'cuota_cambiada', format('La cuota de %s ahora es RD$%s', coalesce(v_nombre, s.nombre), p_cuota),
                           jsonb_build_object('san_id', p_san, 'cuota', p_cuota));
    end loop;
  end if;
end;
$$;

revoke execute on function public.borrar_san(uuid), public.salir_del_san(uuid), public.quitar_miembro(uuid), public.cambiar_san(uuid, text, integer) from public, anon;
grant execute on function public.borrar_san(uuid), public.salir_del_san(uuid), public.quitar_miembro(uuid), public.cambiar_san(uuid, text, integer) to authenticated;
