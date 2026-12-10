-- DB40: mis_avisos trae `pendiente`: los avisos que piden una acción se quedan mientras la acción siga abierta
-- (se calcula al leer, contra el estado real); los de acción ya resueltos no salen.
drop function public.mis_avisos(integer);
create function public.mis_avisos(p_limite integer default 50)
returns table(id uuid, tipo text, texto text, datos jsonb, leida boolean, creada timestamp with time zone, pendiente boolean)
language sql stable security definer set search_path = ''
as $$
  with base as (
    select n.id, n.tipo, n.texto, n.datos, n.leida, n.creada,
           coalesce(n.datos ->> 'pago_id', n.datos ->> 'cambio_id', n.datos ->> 'salida_id', n.datos ->> 'cubierta_id',
                    n.datos ->> 'division_id', n.datos ->> 'fecha_id', n.datos ->> 'miembro_id') as clave,
           case n.tipo
             when 'invitacion' then
               case when n.datos ->> 'miembro_id' is not null then exists (
                 select 1 from public.miembros m join public.sanes s on s.id = m.san_id
                  where m.id = (n.datos ->> 'miembro_id')::uuid and m.estado = 'invitado' and m.persona_id = auth.uid()
                    and s.estado = 'formando') end
             when 'cambio_pedido' then
               case when n.datos ->> 'cambio_id' is not null then exists (
                 select 1 from public.cambios_turno c join public.miembros m on m.id = c.con_miembro_id
                  where c.id = (n.datos ->> 'cambio_id')::uuid and c.estado = 'pedido' and m.persona_id = auth.uid()) end
             when 'cambio_por_aprobar' then
               case when n.datos ->> 'cambio_id' is not null then exists (
                 select 1 from public.cambios_turno c join public.sanes s on s.id = c.san_id
                  where c.id = (n.datos ->> 'cambio_id')::uuid and c.estado = 'por_aprobar' and s.organizadora_id = auth.uid()) end
             when 'salida_para_ti' then
               case when n.datos ->> 'salida_id' is not null then exists (
                 select 1 from public.salidas x join public.miembros m on m.id = x.toma_miembro_id
                  where x.id = (n.datos ->> 'salida_id')::uuid and x.estado = 'esperando_persona' and m.persona_id = auth.uid()) end
             when 'salida_pedida' then
               case when n.datos ->> 'salida_id' is not null then exists (
                 select 1 from public.salidas x join public.sanes s on s.id = x.san_id
                  where x.id = (n.datos ->> 'salida_id')::uuid and x.estado = 'buscando' and s.organizadora_id = auth.uid()) end
             when 'division_pedida' then
               -- a quien organiza solo se le informa; a la persona invitada se le pide responder
               case when n.datos ->> 'division_id' is not null
                         and not exists (select 1 from public.divisiones d join public.sanes s on s.id = d.san_id
                                          where d.id = (n.datos ->> 'division_id')::uuid and s.organizadora_id = auth.uid()) then exists (
                 select 1 from public.divisiones d
                  where d.id = (n.datos ->> 'division_id')::uuid and d.estado = 'esperando'
                    and (d.persona_id = auth.uid() or public.persona_por_telefono(d.telefono) = auth.uid())) end
             when 'division_por_aprobar' then
               case when n.datos ->> 'division_id' is not null then exists (
                 select 1 from public.divisiones d join public.sanes s on s.id = d.san_id
                  where d.id = (n.datos ->> 'division_id')::uuid and d.estado = 'aceptada_por_persona' and s.organizadora_id = auth.uid()) end
             when 'division_por_devolver' then
               -- a quien entra se le pide pagar su parte; a quien dividía solo se le informa
               case when n.datos ->> 'division_id' is not null
                         and exists (select 1 from public.divisiones d where d.id = (n.datos ->> 'division_id')::uuid and d.persona_id = auth.uid()) then exists (
                 select 1 from public.divisiones d
                  where d.id = (n.datos ->> 'division_id')::uuid and d.estado = 'por_devolver' and d.persona_id = auth.uid()) end
             when 'pago_enviado' then
               case when n.datos ->> 'pago_id' is not null then exists (
                 select 1 from public.pagos g join public.miembros m on m.id = g.para_miembro_id
                  where g.id = (n.datos ->> 'pago_id')::uuid and g.estado = 'enviado' and m.persona_id = auth.uid()) end
             when 'cuota_cubierta' then
               case when n.datos ->> 'cubierta_id' is not null then exists (
                 select 1 from public.cubiertas u join public.miembros m on m.id = u.deudor_miembro_id
                  where u.id = (n.datos ->> 'cubierta_id')::uuid and u.estado = 'abierta' and m.persona_id = auth.uid()) end
             when 'recordatorio' then
               case when n.datos ->> 'fecha_id' is not null then exists (
                 select 1 from public.fechas f join public.miembros m on m.san_id = f.san_id
                  where f.id = (n.datos ->> 'fecha_id')::uuid and m.persona_id = auth.uid() and m.estado = 'activo'
                    and exists (select 1 from public.cuotas_trozos(f.id, m.id) t where t.monto > 0)
                    and not exists (
                      select 1 from public.pagos g
                       where g.fecha_id = f.id and g.estado in ('enviado', 'confirmado')
                         and ((g.de_miembro_id = m.id and g.tipo = 'cuota' and g.cubierta_id is null)
                              or g.cubierta_id in (select u.id from public.cubiertas u where u.fecha_id = f.id and u.deudor_miembro_id = m.id)))) end
             when 'sin_app_ya_tiene_app' then
               case when n.datos ->> 'miembro_id' is not null then exists (
                 select 1 from public.miembros m join public.sanes s on s.id = m.san_id
                  where m.id = (n.datos ->> 'miembro_id')::uuid and m.sin_app and s.organizadora_id = auth.uid()) end
           end as abierta
      from public.notificaciones n
     where n.persona_id = auth.uid() and n.oculta is null
  ), ordenados as (
    select b.*, coalesce(b.abierta, false) as pendiente,
           row_number() over (partition by b.tipo, b.clave, b.abierta is true order by b.creada desc, b.id) as rn
      from base b
     where b.abierta is distinct from false
  )
  select o.id, o.tipo, o.texto, o.datos, o.leida, o.creada, o.pendiente
    from ordenados o
   where not o.pendiente or o.rn = 1
   order by o.pendiente desc, o.creada desc, o.id
   limit least(greatest(coalesce(p_limite, 50), 1), 200);
$$;
revoke execute on function public.mis_avisos(integer) from public, anon, authenticated;
grant execute on function public.mis_avisos(integer) to authenticated;
