-- Hallazgo del robot de abuso: invitar y armar_san aceptaban nombres de 10 000 letras. Las personas llevan hasta 60 (como el nombre del san).

create or replace function public.agregar_invitado(p_san uuid, p_nombre text, p_tel text, p_numeros numeric, p_persona uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid;
begin
  if char_length(trim(coalesce(p_nombre, ''))) > 60 then raise exception 'El nombre va hasta 60 letras'; end if;
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado)
  values (p_san, p_persona, trim(p_nombre), p_numeros, 'invitado')
  returning id into v_id;
  if p_tel is not null then
    insert into public.miembros_contacto (miembro_id, telefono) values (v_id, p_tel);
  end if;
  return v_id;
end;
$function$;

create or replace function public.agregar_sin_app(p_san uuid, p_nombre text, p_tel text, p_numeros numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid;
begin
  if char_length(trim(coalesce(p_nombre, ''))) > 60 then raise exception 'El nombre va hasta 60 letras'; end if;
  perform public.sin_app_celular_libre(p_tel);
  insert into public.miembros (san_id, persona_id, nombre, numeros, estado, sin_app, unido)
  values (p_san, null, trim(p_nombre), p_numeros, 'activo', true, now()) returning id into v_id;
  if p_tel is not null then
    insert into public.miembros_contacto (miembro_id, telefono) values (v_id, p_tel);
  end if;
  return v_id;
end;
$function$;
