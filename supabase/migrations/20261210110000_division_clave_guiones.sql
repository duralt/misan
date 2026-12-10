-- DB37: la clave de una división se acepta con o sin guiones, con espacios y en mayúsculas o minúsculas
-- (la app manda el enlace sin guiones: 12 caracteres; en la base está como XXXX-XXXX-XXXX).

create function public.normalizar_clave(p text) returns text
language sql immutable set search_path = '' as $$
  select upper(regexp_replace(coalesce(p, ''), '[\s-]', '', 'g'));
$$;
revoke all on function public.normalizar_clave(text) from public, anon, authenticated;
create index divisiones_clave_normal_idx on public.divisiones (public.normalizar_clave(clave));

CREATE OR REPLACE FUNCTION public.ver_division(p_clave text)
 RETURNS TABLE(id uuid, san_id uuid, san_nombre text, san_empezado boolean, estado text, de_miembro_id uuid, de_nombre text, para_nombre text, para_telefono text, numeros numeric, numeros_quedan numeric, cuota_a integer, cuota_b integer, llega_a integer, llega_b integer, fecha_cobro date, monto integer, devuelto integer, falta integer, acepta_persona boolean, acepta_organiza boolean, mi_papel text, puedo_responder boolean, puedo_aprobar boolean, puedo_cancelar boolean, puedo_pagar boolean, creada timestamp with time zone, resuelta timestamp with time zone, clave text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid;
begin
  perform public.quien();
  select x.id into v_id from public.divisiones x where public.normalizar_clave(x.clave) = public.normalizar_clave(p_clave) and public.normalizar_clave(p_clave) <> '';
  if v_id is null then return; end if;
  return query select * from public.divisiones_vista(null, v_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.responder_division_con_clave(p_clave text, p_acepta boolean)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d public.divisiones;
  m public.miembros;
begin
  perform public.quien();
  select * into d from public.divisiones where public.normalizar_clave(clave) = public.normalizar_clave(p_clave) and public.normalizar_clave(p_clave) <> '' for update;
  if not found then raise exception 'Esa invitación no existe'; end if;
  select * into m from public.miembros where id = d.miembro_id;
  if m.persona_id = auth.uid() then raise exception 'Esa división la pediste tú'; end if;
  if d.persona_id is not null and d.persona_id <> auth.uid() then raise exception 'Esa invitación ya la respondió otra persona'; end if;
  perform public.division_responder_persona(d.id, p_acepta);
  return (select x.estado from public.divisiones x where x.id = d.id);
end;
$function$;
