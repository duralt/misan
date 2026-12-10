-- DB38: avisos que se pueden quitar de la campanita. La fila NO se borra: solo se oculta (oculta = fecha).
-- Ninguna regla de negocio mira `notificaciones` (el «una vez al día» del recordatorio usa recordatorios_pago);
-- solo la leen mis_avisos y marcar_leidas, y la escribe aviso().

alter table public.notificaciones add column oculta timestamptz;

-- lectura directa de la tabla: tampoco muestra los ocultos
drop policy notificaciones_ver on public.notificaciones;
create policy notificaciones_ver on public.notificaciones for select to authenticated
  using (persona_id = auth.uid() and oculta is null);

create or replace function public.mis_avisos(p_limite integer default 50)
returns table (id uuid, tipo text, texto text, datos jsonb, leida boolean, creada timestamptz)
language sql stable security definer set search_path = '' as $$
  select n.id, n.tipo, n.texto, n.datos, n.leida, n.creada
    from public.notificaciones n
   where n.persona_id = auth.uid() and n.oculta is null
   order by n.creada desc, n.id
   limit least(greatest(coalesce(p_limite, 50), 1), 200);
$$;

create or replace function public.marcar_leidas() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.quien();
  update public.notificaciones set leida = true where persona_id = auth.uid() and not leida and oculta is null;
end;
$$;

create function public.ocultar_aviso(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.quien();
  update public.notificaciones set oculta = now(), leida = true
   where id = p_id and persona_id = auth.uid() and oculta is null;
end;
$$;
revoke all on function public.ocultar_aviso(uuid) from public, anon;
grant execute on function public.ocultar_aviso(uuid) to authenticated;

create function public.ocultar_avisos() returns integer
language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  perform public.quien();
  update public.notificaciones set oculta = now(), leida = true where persona_id = auth.uid() and oculta is null;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;
revoke all on function public.ocultar_avisos() from public, anon;
grant execute on function public.ocultar_avisos() to authenticated;
