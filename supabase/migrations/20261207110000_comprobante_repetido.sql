-- DB20: avisar a quien confirma cuando un comprobante ya se usó en otro pago.
-- La huella es el eTag que el almacén guarda de cada archivo (mismo contenido, misma huella, aunque la ruta cambie).
-- No se bloquea nada: una transferencia puede cubrir dos cuotas de verdad. Solo se avisa.
alter table public.pagos add column captura_huella text;
create index pagos_captura_huella on public.pagos (captura_huella) where captura_huella is not null;

-- Un solo gancho en la tabla (en vez de tocar las seis funciones que guardan captura_path): cualquiera que guarde
-- o cambie captura_path (enviar_pago, anotar_pago_por, devoluciones, ganancia, cubiertas) deja la huella puesta por el servidor.
create function public.huella_de_captura() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.captura_path is null then
    new.captura_huella := null;
  else
    select nullif(btrim(o.metadata ->> 'eTag', '"'), '') into new.captura_huella
      from storage.objects o where o.bucket_id = 'capturas' and o.name = new.captura_path limit 1;
  end if;
  return new;
end $$;
revoke all on function public.huella_de_captura() from public, anon, authenticated;
create trigger pagos_huella before insert or update of captura_path on public.pagos
  for each row execute function public.huella_de_captura();

-- Los pagos que ya existen con captura (si falta el objeto, queda nula).
select set_config('misan.sin_anotar', 'on', true);
update public.pagos p set captura_huella = (select nullif(btrim(o.metadata ->> 'eTag', '"'), '') from storage.objects o
                                              where o.bucket_id = 'capturas' and o.name = p.captura_path limit 1)
 where p.captura_path is not null;
select set_config('misan.sin_anotar', '', true);

-- Lo que alimenta «Confirmar pagos»: los pagos «enviado» que me toca revisar (quien recibe, o la organizadora cuando
-- cobra por alguien sin la app). Mismas columnas que lee la app de `pagos`, más repetido y repetido_donde.
create function public.pagos_por_confirmar()
returns table (id uuid, fecha_id uuid, de_miembro_id uuid, para_miembro_id uuid, tipo public.tipo_pago, monto integer, estado public.estado_pago,
               captura_path text, enviado timestamptz, cubierta_id uuid, salida_id uuid, anotado_por uuid, repetido boolean, repetido_donde text)
language sql stable security definer set search_path = '' as $$
  with mias as (
    select g.*, fg.san_id as san
      from public.pagos g
      join public.fechas fg on fg.id = g.fecha_id
      join public.miembros pm on pm.id = g.para_miembro_id
     where g.estado = 'enviado'
       and (pm.persona_id = auth.uid() or (pm.persona_id is null and pm.sin_app and public.es_organizadora(fg.san_id)))
  )
  select g.id, g.fecha_id, g.de_miembro_id, g.para_miembro_id, g.tipo, g.monto, g.estado, g.captura_path, g.enviado, g.cubierta_id, g.salida_id,
         g.anotado_por, o.id is not null, o.donde
    from mias g
    left join lateral (
      select x.id,
             case when sx.organizadora_id = auth.uid()
                       or exists (select 1 from public.miembros mm where mm.san_id = fx.san_id and mm.persona_id = auth.uid() and mm.estado in ('activo', 'invitado'))
                  then (case x.tipo when 'ganancia' then 'ganancia' when 'devolucion' then 'devolución' else 'cuota' end)
                       || ' del ' || extract(day from fx.fecha)::int || ' '
                       || (array['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'])[extract(month from fx.fecha)::int]
                       || case when fx.san_id <> g.san then ' en ' || sx.nombre
                               when (select m1.persona_id from public.miembros m1 where m1.id = x.de_miembro_id)
                                    is distinct from (select m2.persona_id from public.miembros m2 where m2.id = g.de_miembro_id)
                               then ' (lo envió otra persona)' else '' end
                  else 'otro san' end as donde
        from public.pagos x
        join public.fechas fx on fx.id = x.fecha_id
        join public.sanes sx on sx.id = fx.san_id
       where g.captura_huella is not null and x.captura_huella = g.captura_huella and x.id <> g.id and x.estado <> 'pendiente'
       order by x.enviado desc nulls last, x.id
       limit 1
    ) o on true
   order by g.enviado desc nulls last, g.id;
$$;
revoke all on function public.pagos_por_confirmar() from public, anon;
grant execute on function public.pagos_por_confirmar() to authenticated;
