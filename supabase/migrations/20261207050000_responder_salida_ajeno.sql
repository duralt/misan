-- Hallazgo del robot de abuso (ALTA): con quien toma el número todavía sin cuenta (persona_id nulo), «persona_id = auth.uid()» daba NULL,
-- «NULL o falso» da NULL y «if not NULL» no entra: cualquier cuenta podía aceptar o rechazar la salida de otra persona.

create or replace function public.responder_salida(p_salida uuid, p_acepta boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  x public.salidas;
  s public.sanes;
  t public.miembros;
begin
  perform public.quien();
  perform public.bloquear_salida(p_salida);
  select * into x from public.salidas where id = p_salida for update;
  if not found then raise exception 'Esa salida no existe'; end if;
  if x.estado <> 'esperando_persona' then raise exception 'Esa salida ya no espera tu respuesta'; end if;
  select * into t from public.miembros where id = x.toma_miembro_id;
  if not (coalesce(t.persona_id = auth.uid(), false)
          or (t.persona_id is null and exists (select 1 from public.miembros_contacto c
                                                where c.miembro_id = t.id and c.telefono is not distinct from public.mi_telefono()))) then
    raise exception 'Esa salida no es para ti';
  end if;
  if p_acepta is null then raise exception 'Falta tu respuesta'; end if;
  select * into s from public.sanes where id = x.san_id;
  if not p_acepta then
    update public.salidas set toma_miembro_id = null, estado = 'buscando', actualizada = clock_timestamp() where id = x.id;
    perform public.descartar_invitado(t.id);
    perform public.aviso(s.organizadora_id, 'salida_rechazada',
      format('%s no aceptó tomar el número en %s', t.nombre, s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
    return;
  end if;
  if exists (select 1 from public.miembros o where o.san_id = x.san_id and o.persona_id = auth.uid() and o.id <> t.id) then
    raise exception 'Ya cobra en otra fecha de este san: busca a otra persona.';
  end if;
  -- sigue invitada hasta que la salida se aplique: así cancelar no deja a nadie activo sin cobro
  update public.miembros set persona_id = auth.uid() where id = t.id;
  update public.salidas set estado = 'por_devolver', actualizada = clock_timestamp() where id = x.id;
  perform public.aviso(s.organizadora_id, 'salida_aceptada',
    format('%s aceptó tomar el número en %s', t.nombre, s.nombre), jsonb_build_object('salida_id', x.id, 'san_id', x.san_id));
  perform public.evaluar_salida(x.id);
end;
$function$;
