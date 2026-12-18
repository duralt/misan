-- Avisos de WhatsApp para personas sin teléfono visible (BSUID).
-- Diseño: docs/superpowers/specs/2026-12-18-avisos-bsuid-design.md
-- Quien tiene nombre de usuario en WhatsApp le escribe a MiSan y Meta manda el mensaje sin teléfono, solo con su BSUID
-- (dos letras de país, punto y hasta 128 alfanuméricos; se guarda tal cual). La identidad de WhatsApp de una persona es
-- su teléfono o su BSUID:
--  · con teléfono, todo sigue como antes y además se guarda el BSUID que venga con él;
--  · solo con BSUID, se conecta por BSUID, con los mismos dos pasos (código → «SÍ») y SIN validar el celular de la cuenta;
--  · un BSUID es de una sola cuenta (único) y no se conecta a otra mientras la primera lo tenga, como un celular validado;
--  · los avisos salen al teléfono (dígitos) si se conectó por teléfono, o al BSUID si se conectó por BSUID.

-- =====================================================================
-- 1. Columnas
-- =====================================================================
-- wa_usuario: el BSUID de su WhatsApp (de quien se conectó; se borra al darse de baja o quitarlo).
-- wa_por_usuario: se conectó solo con el BSUID (sin teléfono): los avisos van al BSUID y el celular no quedó validado.
-- Sigue el patrón de personas_privado: RLS de solo su fila y la app no la puede escribir (solo update (correo)).
alter table public.personas_privado
  add column wa_usuario text unique check (wa_usuario ~ '^[A-Z]{2}\.[A-Za-z0-9]{1,128}$'),
  add column wa_por_usuario boolean not null default false;
-- El BSUID que espera su «SÍ» (como confirma_tel).
alter table public.wa_codigos
  add column confirma_usuario text check (confirma_usuario ~ '^[A-Z]{2}\.[A-Za-z0-9]{1,128}$');
create index wa_codigos_confirma_usuario on public.wa_codigos (confirma_usuario) where confirma_usuario is not null;
create index wa_codigos_confirma_tel on public.wa_codigos (confirma_tel) where confirma_tel is not null;

-- =====================================================================
-- 2. Piezas internas
-- =====================================================================
-- Un BSUID con su forma, tal cual; nulo si no la tiene.
create function public.wa_usuario_valido(p text) returns text language sql immutable security definer set search_path = '' as $$
  select case when p ~ '^[A-Z]{2}\.[A-Za-z0-9]{1,128}$' then p end;
$$;

-- ¿Se puede conectar este BSUID a esa cuenta? (la cuenta existe y el BSUID no es de otra cuenta). Como wa_comprobar
-- con un celular ya validado en otra cuenta: no se quita a nadie, se rechaza.
create function public.wa_usuario_libre(p_persona uuid, p_usuario text) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if p_usuario is null then return false; end if;
  perform 1 from public.personas_privado pp where pp.persona_id = p_persona for update;
  if not found then return false; end if;
  return not exists (select 1 from public.personas_privado o where o.wa_usuario = p_usuario and o.persona_id <> p_persona);
end $$;

-- Destino de los avisos de una persona conectada: el teléfono en dígitos si se conectó por teléfono (como antes), o su
-- BSUID si se conectó solo con el BSUID. Nulo si no está conectada.
create or replace function public.wa_destino(p_persona uuid) returns text language sql stable security definer set search_path = '' as $$
  select case when pp.wa_por_usuario then pp.wa_usuario
              when pp.telefono_validado_en is not null and pp.telefono ~ '^\+[1-9][0-9]{7,14}$' then substr(pp.telefono, 2) end
    from public.personas_privado pp
    join public.ajustes_avisos a on a.persona_id = pp.persona_id
   where pp.persona_id = p_persona
     and pp.wa_permiso_en is not null
     and 'whatsapp'::public.canal = any (a.canales);
$$;

-- Quitar el WhatsApp también suelta el BSUID (queda libre para conectarse de nuevo, aquí o en otra cuenta).
create or replace function public.wa_desvincular(p_persona uuid, p_motivo text) returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.ajustes_avisos set canales = array_remove(canales, 'whatsapp'::public.canal) where persona_id = p_persona;
  update public.personas_privado set wa_permiso_en = null, wa_usuario = null, wa_por_usuario = false where persona_id = p_persona;
  delete from public.wa_codigos where persona_id = p_persona;
  update public.mensajes set estado = 'omitido', error = p_motivo
   where persona_id = p_persona and canal = 'whatsapp' and estado = 'pendiente';
end $$;

-- =====================================================================
-- 3. Para la app (misma firma)
-- =====================================================================
-- wa_pedir_codigo: un código nuevo borra también la espera por BSUID.
create or replace function public.wa_pedir_codigo() returns table (codigo text, numero text, vence timestamptz)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_yo uuid := public.quien();
  v_num text := public.wa_numero_publico();
  v_alfabeto constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';   -- sin I, L, O, 0 ni 1
  v_cod text; v_vence timestamptz := now() + interval '30 minutes'; v_b bytea; k integer; v_vez integer := 0;
begin
  if v_num is null then raise exception 'avisos_no_disponibles'; end if;
  perform public.usar_tope('codigos_wa');
  delete from public.wa_codigos w where w.vence < now();
  loop
    v_cod := '';
    v_b := extensions.gen_random_bytes(48);
    for k in 0..47 loop
      exit when char_length(v_cod) = 6;
      if get_byte(v_b, k) < 248 then   -- 248 = 31 × 8: sin sesgo al repartir entre 31 caracteres
        v_cod := v_cod || substr(v_alfabeto, get_byte(v_b, k) % 31 + 1, 1);
      end if;
    end loop;
    continue when char_length(v_cod) < 6;
    begin
      insert into public.wa_codigos as w (persona_id, codigo_hash, vence) values (v_yo, public.wa_hash(v_cod), v_vence)
      on conflict (persona_id) do update set codigo_hash = excluded.codigo_hash, creado = now(), vence = excluded.vence,
                                             confirma_tel = null, confirma_usuario = null, confirma_vence = null;
      exit;
    exception when unique_violation then   -- la huella ya la tenía otra persona: se saca otro código
      v_vez := v_vez + 1;
      if v_vez > 8 then raise; end if;
    end;
  end loop;
  return query select v_cod, v_num, v_vence;
end $$;

-- wa_estado: conectada también por BSUID; termina_en solo cuando el destino es un teléfono (con BSUID, nulo).
create or replace function public.wa_estado() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_dest text := null; v_desde timestamptz := null;
begin
  v_dest := public.wa_destino(v_yo);
  if v_dest is not null then
    select pp.wa_permiso_en into v_desde from public.personas_privado pp where pp.persona_id = v_yo;
  end if;
  return jsonb_build_object('disponible', public.wa_numero_publico() is not null,
                            'vinculado', v_dest is not null,
                            'esperando_confirmacion', exists (select 1 from public.wa_codigos c where c.persona_id = v_yo
                                                               and (c.confirma_tel is not null or c.confirma_usuario is not null)
                                                               and c.confirma_vence > now() and c.vence > now()),
                            'termina_en', case when v_dest ~ '^[0-9]{8,15}$' then right(v_dest, 4) end,
                            'desde', v_desde);
end $$;

-- =====================================================================
-- 4. Para el servicio
-- =====================================================================
-- wa_recibir con BSUID. Se cambia la firma (se borra la de tres argumentos y nace la de cuatro con p_usuario por omisión
-- nulo), así una llamada de tres argumentos, posicional o con nombre, llega aquí sin ambigüedad y hace lo mismo que antes.
-- El remitente es el teléfono (p_wa) o, si no viene o no sirve, el BSUID (p_usuario). Ninguno de los dos: «nada».
-- Con teléfono rigen las reglas de siempre (wa_comprobar) y además el BSUID, si viene, no puede ser de otra cuenta.
-- Solo con BSUID: el BSUID no puede ser de otra cuenta y el celular de la cuenta no se toca.
drop function public.wa_recibir(text, text, text);
create function public.wa_recibir(p_wa text, p_texto text, p_mensaje_id text, p_usuario text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_id text := left(btrim(coalesce(p_mensaje_id, '')), 200);
  v_tel text; v_usr text; v_txt text; v_norm text; v_w text; v_cand text; v_persona uuid; v_nombre text; v_n integer; v_ok boolean;
  v_arr uuid[]; v_nom text; v_cor text; v_quien text; v_antes text; v_dest text;
  c_nada constant jsonb := jsonb_build_object('accion', 'nada', 'responder', null);
  c_invalido constant jsonb := jsonb_build_object('accion', 'codigo_invalido', 'responder', 'Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo.');
begin
  if v_id = '' then raise exception 'dato_invalido'; end if;
  insert into public.wa_entrantes (mensaje_id, accion) values (v_id, 'nada') on conflict (mensaje_id) do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return c_nada; end if;   -- el mismo webhook otra vez

  -- p_wa solo es teléfono si TODO el valor son dígitos (con «+» delante como mucho): letras, punto o espacios = sin
  -- teléfono. Un p_wa con forma de BSUID tampoco se toma como BSUID: eso solo llega por p_usuario.
  v_tel := case when p_wa ~ '^\+?[0-9]{6,20}$' then public.normalizar_telefono_cuenta(regexp_replace(p_wa, '[^0-9]', '', 'g')) end;
  v_usr := public.wa_usuario_valido(p_usuario);
  if v_tel is null and v_usr is null then return c_nada; end if;

  -- Quien ya está conectada por su teléfono y escribe con teléfono y BSUID: se le completa (o actualiza) el BSUID,
  -- si no es de otra cuenta. Así se la reconoce si mañana Meta deja de mandar su teléfono.
  if v_tel is not null and v_usr is not null then
    begin
      update public.personas_privado pp set wa_usuario = v_usr
       where pp.telefono = v_tel and pp.telefono_validado_en is not null and pp.wa_permiso_en is not null and not pp.wa_por_usuario
         and pp.wa_usuario is distinct from v_usr
         and not exists (select 1 from public.personas_privado o where o.wa_usuario = v_usr and o.persona_id <> pp.persona_id);
    exception when unique_violation then
      null;   -- otra cuenta lo tomó a la vez: se deja como estaba
    end;
  end if;

  v_txt := left(btrim(coalesce(p_texto, '')), 500);
  v_norm := translate(upper(v_txt), 'ÁÉÍÓÚÜ', 'AEIOUU');
  -- mensaje entero sin mayúsculas, acentos, espacios sobrantes ni puntuación en los extremos
  v_w := btrim(regexp_replace(regexp_replace(regexp_replace(v_norm, '[[:space:]]+', ' ', 'g'), '^[[:space:][:punct:]¿¡]+', ''), '[[:space:][:punct:]¿¡]+$', ''));

  -- BAJA y sus sinónimos («NO» solo es la respuesta a una confirmación; «NO MAS» sí es baja). Da de baja a toda cuenta
  -- conectada a este WhatsApp, por su teléfono validado o por su BSUID.
  if v_w in ('BAJA', 'STOP', 'PARAR', 'ALTO', 'CANCELAR', 'SALIR', 'NO MAS') then
    v_n := 0;
    for v_persona in
      select pp.persona_id from public.personas_privado pp
       where pp.wa_permiso_en is not null
         and ((v_tel is not null and pp.telefono = v_tel and pp.telefono_validado_en is not null)
              or (v_usr is not null and pp.wa_usuario = v_usr))
       order by pp.persona_id
    loop
      perform public.wa_desvincular(v_persona, 'baja');
      v_n := v_n + 1;
    end loop;
    if v_n = 0 then return c_nada; end if;
    update public.wa_entrantes set accion = 'baja' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'baja', 'responder', 'Listo. MiSan ya no te escribe por aquí. Puedes volver a activarlo en la app cuando quieras.');
  end if;

  -- SÍ: confirma la espera de ESTE remitente (si hay exactamente una)
  if v_w = 'SI' then
    select array_agg(c.persona_id) into v_arr from public.wa_codigos c
     where ((v_tel is not null and c.confirma_tel = v_tel) or (v_usr is not null and c.confirma_usuario = v_usr))
       and c.confirma_vence > now() and c.vence > now();
    v_n := coalesce(cardinality(v_arr), 0);
    if v_n = 0 then return c_nada; end if;
    if v_n > 1 then
      update public.wa_codigos set confirma_tel = null, confirma_usuario = null, confirma_vence = null where persona_id = any (v_arr);
      update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
      return c_invalido;
    end if;
    v_persona := v_arr[1];
    v_antes := public.wa_destino(v_persona);
    if v_tel is not null then
      -- por teléfono: como siempre (valida el celular) y guarda el BSUID si vino
      v_ok := public.wa_comprobar(v_persona, v_tel) and (v_usr is null or public.wa_usuario_libre(v_persona, v_usr));
      if v_ok then
        begin
          perform public.fijar_telefono_validado(v_persona, v_tel);
          update public.personas_privado set wa_permiso_en = now(), wa_por_usuario = false, wa_usuario = coalesce(v_usr, wa_usuario)
           where persona_id = v_persona;
        exception when others then
          v_ok := false;
        end;
      end if;
    else
      -- solo BSUID: no toca el celular de la cuenta
      v_ok := public.wa_usuario_libre(v_persona, v_usr);
      if v_ok then
        begin
          update public.personas_privado set wa_permiso_en = now(), wa_por_usuario = true, wa_usuario = v_usr where persona_id = v_persona;
        exception when unique_violation then
          v_ok := false;
        end;
      end if;
    end if;
    if not v_ok then
      update public.wa_codigos set confirma_tel = null, confirma_usuario = null, confirma_vence = null where persona_id = v_persona;
      update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
      return c_invalido;
    end if;
    insert into public.ajustes_avisos as a (persona_id, canales) values (v_persona, array['notificacion', 'whatsapp']::public.canal[])
    on conflict (persona_id) do update
      set canales = case when 'whatsapp'::public.canal = any (a.canales) then a.canales else array_append(a.canales, 'whatsapp'::public.canal) end;
    delete from public.wa_codigos where persona_id = v_persona;
    -- Aviso dentro de la app (solo notificaciones, nunca por WhatsApp) a la dueña de la cuenta, por si no fue ella.
    -- Una vez por cada WhatsApp (huella de su destino): reconectar el mismo no lo repite.
    v_dest := public.wa_destino(v_persona);
    if v_dest is not null and v_dest is distinct from v_antes
       and not exists (select 1 from public.notificaciones n where n.persona_id = v_persona and n.tipo = 'whatsapp_conectado'
                         and n.datos ->> 'huella' = public.wa_hash('wa:' || v_dest)) then
      perform public.aviso(v_persona, 'whatsapp_conectado', 'Se conectó un WhatsApp a tu cuenta. Si no fuiste tú, quítalo en Perfil.',
                           jsonb_build_object('huella', public.wa_hash('wa:' || v_dest)));
    end if;
    select nullif(btrim(pe.nombre), '') into v_nombre from public.personas pe where pe.id = v_persona;
    update public.wa_entrantes set accion = 'vinculado' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'vinculado',
      'responder', 'Listo' || case when v_nombre is null then '' else ', ' || v_nombre end || '. Desde ahora MiSan te avisa por aquí. Para dejar de recibir avisos escribe BAJA.');
  end if;

  -- NO: borra el código entero de la espera de este remitente
  if v_w = 'NO' then
    delete from public.wa_codigos c
     where ((v_tel is not null and c.confirma_tel = v_tel) or (v_usr is not null and c.confirma_usuario = v_usr))
       and c.confirma_vence > now() and c.vence > now();
    get diagnostics v_n = row_count;
    if v_n = 0 then return c_nada; end if;
    update public.wa_entrantes set accion = 'cancelado' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'cancelado', 'responder', 'Entendido. No conectamos nada.');
  end if;

  -- Código: el texto de wa.me trae «Mi código es XXXXXX», pero sirve cualquier texto que traiga un código vigente.
  for v_cand in
    select m[1] from regexp_matches(v_norm, '\m([ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6})\M', 'g') m limit 10
  loop
    select c.persona_id into v_persona from public.wa_codigos c where c.codigo_hash = public.wa_hash(v_cand) and c.vence > now();
    if v_persona is null then continue; end if;
    if v_tel is not null then
      if not public.wa_comprobar(v_persona, v_tel) then continue; end if;
      if v_usr is not null and not public.wa_usuario_libre(v_persona, v_usr) then continue; end if;
    elsif not public.wa_usuario_libre(v_persona, v_usr) then
      continue;
    end if;

    update public.wa_codigos set confirma_tel = v_tel, confirma_usuario = v_usr, confirma_vence = least(now() + interval '10 minutes', vence)
     where persona_id = v_persona;
    select nullif(btrim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), ''), public.admin_enmascarar(coalesce(nullif(pp.correo, ''), u.email))
      into v_nom, v_cor
      from public.personas pe left join public.personas_privado pp on pp.persona_id = pe.id left join auth.users u on u.id = pe.id
     where pe.id = v_persona;
    v_quien := case when v_nom is not null and v_cor is not null then v_nom || ' (' || v_cor || ')'
                    else coalesce(v_nom, v_cor, 'esta cuenta') end;
    update public.wa_entrantes set accion = 'por_confirmar' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'por_confirmar',
      'responder', '¿Conectar este WhatsApp con la cuenta de MiSan de ' || v_quien || '? Responde SÍ para conectar. Si tú no sacaste este código en la app, responde NO.');
  end loop;

  -- ¿Parecía un intento de código? Si dice «código» o es solo un código, se contesta; un saludo cualquiera no.
  if v_norm like '%CODIGO%' or v_norm ~ '^[[:space:]]*[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}[[:space:]]*$' then
    update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
    return c_invalido;
  end if;
  return c_nada;
end $$;

-- Meta avisa que el BSUID de alguien cambió (user_id_update: anterior → actual). Se mueve el vínculo, la espera de su
-- «SÍ» y lo que tiene pendiente en la cola. Si nadie tiene el anterior, nada. Si el actual ya es de OTRA cuenta, no se
-- pisa a nadie: no se hace nada (la cuenta del anterior sigue con su BSUID viejo hasta que vuelva a conectar o se quite).
create function public.wa_usuario_cambio(p_anterior text, p_actual text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_ant text := public.wa_usuario_valido(p_anterior);
  v_act text := public.wa_usuario_valido(p_actual);
  v_persona uuid;
begin
  if v_ant is null or v_act is null or v_ant = v_act then return; end if;
  select pp.persona_id into v_persona from public.personas_privado pp where pp.wa_usuario = v_ant for update;
  if v_persona is not null then
    if exists (select 1 from public.personas_privado o where o.wa_usuario = v_act and o.persona_id <> v_persona) then return; end if;
    begin
      update public.personas_privado set wa_usuario = v_act where persona_id = v_persona;
    exception when unique_violation then
      return;   -- otra cuenta lo tomó a la vez: no se pisa
    end;
    update public.mensajes set destino = v_act
     where persona_id = v_persona and canal = 'whatsapp' and estado = 'pendiente' and destino = v_ant;
  end if;
  update public.wa_codigos set confirma_usuario = v_act where confirma_usuario = v_ant;
end $$;

-- =====================================================================
-- 5. Permisos (como las demás wa_)
-- =====================================================================
revoke all on function public.wa_usuario_valido(text), public.wa_usuario_libre(uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.wa_destino(uuid), public.wa_desvincular(uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.wa_pedir_codigo(), public.wa_estado() from public, anon, authenticated, service_role;
grant execute on function public.wa_pedir_codigo(), public.wa_estado() to authenticated;
revoke all on function public.wa_recibir(text, text, text, text), public.wa_usuario_cambio(text, text) from public, anon, authenticated, service_role;
grant execute on function public.wa_recibir(text, text, text, text), public.wa_usuario_cambio(text, text) to avisos_worker, service_role;
