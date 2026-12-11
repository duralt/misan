-- DB44: cambiar el orden de un san que se está formando, solo entre sorteo en la app y fechas a mano.
create function public.cambiar_orden(p_san uuid, p_orden text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare s public.sanes; v_nuevo public.orden_san; v_max numeric;
begin
  perform public.quien();
  select * into s from public.sanes where id = p_san for update;
  if not found or not public.es_organizadora(p_san) then raise exception 'Solo quien organiza cambia el orden'; end if;
  if p_orden is null or p_orden not in ('sorteo_app', 'a_mano') then raise exception 'Ese orden no se puede elegir aquí'; end if;
  v_nuevo := p_orden::public.orden_san;
  if s.estado <> 'formando' then raise exception 'El san ya empezó: ya no se cambia el orden.'; end if;
  if s.orden = 'rifa_cada_entrega' then raise exception 'En un san que se rifa no se cambia el orden.'; end if;
  if s.orden = v_nuevo then return; end if;
  -- un sorteo ya hecho deja la lista sellada: no se mezcla con otro orden
  if exists (select 1 from public.sorteos o where o.san_id = p_san) then
    raise exception 'Ya se sorteó: el orden no se puede cambiar.';
  end if;
  perform 1 from public.miembros m where m.san_id = p_san order by m.id for update;
  if v_nuevo = 'sorteo_app' then
    select max(m.numeros) into v_max from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo');
    if coalesce(v_max, 0) > s.numeros_por_fecha then
      raise exception 'Con sorteo cada persona lleva hasta %. Baja sus números o deja las fechas a mano.', public.num_txt(s.numeros_por_fecha);
    end if;
    -- como en armar_san con sorteo: a mano solo quedan los turnos pedidos; el resto lo reparte el sorteo
    perform set_config('misan.sin_anotar', 'on', true);
    delete from public.cobros c using public.fechas f where c.fecha_id = f.id and f.san_id = p_san and not c.pedido;
    update public.sanes set foto_anotada = case when foto_anotada is null then null else public.foto_lista(p_san) end where id = p_san;
    perform set_config('misan.sin_anotar', '', true);
  end if;
  update public.sanes set orden = v_nuevo where id = p_san;
end;
$$;
revoke execute on function public.cambiar_orden(uuid, text) from public, anon, authenticated;
grant execute on function public.cambiar_orden(uuid, text) to authenticated;
