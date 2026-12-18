-- 0.38.1: conectar y validar el celular en un solo paso (botón de compartir número) y consumo de WhatsApp en el panel.
-- Diseño: docs/superpowers/specs/2026-12-18-0381-design.md (secciones 1 y 3, parte «Base»).
--  · La pregunta de conexión lleva el botón de compartir número ("boton_numero": true). Tocarlo manda un contacto con
--    origin = "contact_request" y el servicio llama a wa_numero_compartido: confirma la conexión (la misma lógica que
--    el «SÍ», en wa_confirmar) y valida el celular si el número es el del Perfil, o si la cuenta no tiene celular y ese
--    número no es de nadie más. Si es otro número no se toca nada de ninguna cuenta.
--  · Un WhatsApp ya conectado sin celular validado escribe «validar» → se le manda el botón.
--  · Consumo: el servicio guarda lo que dice Meta (wa_consumo_guardar) y el panel lo lee (admin_wa_consumo).
-- Nunca se guardan textos ni teléfonos de los mensajes entrantes; solo id, hora y acción.

-- =====================================================================
-- 1. Acciones nuevas de los mensajes entrantes
-- =====================================================================
alter table public.wa_entrantes drop constraint wa_entrantes_accion_check;
alter table public.wa_entrantes add constraint wa_entrantes_accion_check
  check (accion in ('vinculado', 'baja', 'codigo_invalido', 'nada', 'por_confirmar', 'cancelado',
                    'pedir_numero', 'ya_validado', 'numero_validado', 'numero_distinto'));

-- =====================================================================
-- 2. Piezas internas (nadie las llama desde fuera)
-- =====================================================================
-- El teléfono del remitente: solo si TODO p_wa son dígitos (con «+» delante como mucho), como siempre en wa_recibir.
create function public.wa_tel_remitente(p_wa text) returns text language sql immutable security definer set search_path = '' as $$
  select case when p_wa ~ '^\+?[0-9]{6,20}$' then public.normalizar_telefono_cuenta(regexp_replace(p_wa, '[^0-9]', '', 'g')) end;
$$;

-- La única cuenta conectada (con avisos por WhatsApp activos) a este remitente: por su teléfono validado o por su BSUID.
-- Nula si no hay ninguna o si hubiera más de una (no se adivina).
create function public.wa_conectada(p_tel text, p_usr text) returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v_arr uuid[];
begin
  if p_tel is null and p_usr is null then return null; end if;
  select array_agg(distinct pp.persona_id) into v_arr from public.personas_privado pp
   where pp.wa_permiso_en is not null
     and ((p_tel is not null and pp.telefono = p_tel and pp.telefono_validado_en is not null)
          or (p_usr is not null and pp.wa_usuario = p_usr))
     and public.wa_destino(pp.persona_id) is not null;
  if coalesce(cardinality(v_arr), 0) <> 1 then return null; end if;
  return v_arr[1];
end $$;

-- Confirmar la espera de ESTE remitente (lo que hace el «SÍ»; también el botón de compartir número).
-- o_estado: 'sin_espera' (no hay ninguna viva), 'invalido' (más de una, o no se puede conectar: se borra la espera)
-- o 'vinculado' (o_persona conectada). Por teléfono valida ese celular como siempre; solo con BSUID no toca el celular.
-- El aviso dentro de la app «Se conectó un WhatsApp…» sale una vez por cada WhatsApp.
create function public.wa_confirmar(p_tel text, p_usr text, out o_estado text, out o_persona uuid)
language plpgsql security definer set search_path = '' as $$
declare v_arr uuid[]; v_n integer; v_ok boolean; v_antes text; v_dest text;
begin
  o_persona := null;
  select array_agg(c.persona_id) into v_arr from public.wa_codigos c
   where ((p_tel is not null and c.confirma_tel = p_tel) or (p_usr is not null and c.confirma_usuario = p_usr))
     and c.confirma_vence > now() and c.vence > now();
  v_n := coalesce(cardinality(v_arr), 0);
  if v_n = 0 then o_estado := 'sin_espera'; return; end if;
  if v_n > 1 then
    update public.wa_codigos set confirma_tel = null, confirma_usuario = null, confirma_vence = null where persona_id = any (v_arr);
    o_estado := 'invalido'; return;
  end if;
  o_persona := v_arr[1];
  v_antes := public.wa_destino(o_persona);
  if p_tel is not null then
    -- por teléfono: como siempre (valida el celular) y guarda el BSUID si vino
    v_ok := public.wa_comprobar(o_persona, p_tel) and (p_usr is null or public.wa_usuario_libre(o_persona, p_usr));
    if v_ok then
      begin
        perform public.fijar_telefono_validado(o_persona, p_tel);
        update public.personas_privado set wa_permiso_en = now(), wa_por_usuario = false, wa_usuario = coalesce(p_usr, wa_usuario)
         where persona_id = o_persona;
      exception when others then
        v_ok := false;
      end;
    end if;
  else
    -- solo BSUID: no toca el celular de la cuenta
    v_ok := public.wa_usuario_libre(o_persona, p_usr);
    if v_ok then
      begin
        update public.personas_privado set wa_permiso_en = now(), wa_por_usuario = true, wa_usuario = p_usr where persona_id = o_persona;
      exception when unique_violation then
        v_ok := false;
      end;
    end if;
  end if;
  if not v_ok then
    update public.wa_codigos set confirma_tel = null, confirma_usuario = null, confirma_vence = null where persona_id = o_persona;
    o_persona := null;
    o_estado := 'invalido'; return;
  end if;
  insert into public.ajustes_avisos as a (persona_id, canales) values (o_persona, array['notificacion', 'whatsapp']::public.canal[])
  on conflict (persona_id) do update
    set canales = case when 'whatsapp'::public.canal = any (a.canales) then a.canales else array_append(a.canales, 'whatsapp'::public.canal) end;
  delete from public.wa_codigos where persona_id = o_persona;
  -- Aviso dentro de la app (solo notificaciones, nunca por WhatsApp) a la dueña de la cuenta, por si no fue ella.
  -- Una vez por cada WhatsApp (huella de su destino): reconectar el mismo no lo repite.
  v_dest := public.wa_destino(o_persona);
  if v_dest is not null and v_dest is distinct from v_antes
     and not exists (select 1 from public.notificaciones n where n.persona_id = o_persona and n.tipo = 'whatsapp_conectado'
                       and n.datos ->> 'huella' = public.wa_hash('wa:' || v_dest)) then
    perform public.aviso(o_persona, 'whatsapp_conectado', 'Se conectó un WhatsApp a tu cuenta. Si no fuiste tú, quítalo en Perfil.',
                         jsonb_build_object('huella', public.wa_hash('wa:' || v_dest)));
  end if;
  o_estado := 'vinculado';
end $$;

-- ¿Queda validado el número compartido p_comp en la cuenta? Sí cuando es el celular del Perfil, o cuando la cuenta no
-- tiene celular; y en los dos casos ninguna otra cuenta tiene ese número (validado o no). Si el remitente trae teléfono,
-- el número compartido tiene que ser ese mismo (el botón comparte el número propio). Si no, no se toca nada.
-- Devuelve el celular validado (+…) o nulo.
create function public.wa_validar_compartido(p_persona uuid, p_comp text, p_tel text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_pp public.personas_privado;
begin
  if p_persona is null or p_comp is null then return null; end if;
  if p_tel is not null and p_tel <> p_comp then return null; end if;
  select * into v_pp from public.personas_privado pp where pp.persona_id = p_persona for update;
  if not found then return null; end if;
  if v_pp.telefono is not null and v_pp.telefono <> p_comp then return null; end if;
  if v_pp.telefono = p_comp and v_pp.telefono_validado_en is not null then return p_comp; end if;   -- ya estaba validado
  if exists (select 1 from public.personas_privado o where o.telefono = p_comp and o.persona_id <> p_persona) then return null; end if;
  begin
    perform public.fijar_telefono_validado(p_persona, p_comp);
  exception when others then
    return null;
  end;
  return p_comp;
end $$;

-- El texto «quedó validado» sale por el estado real de la cuenta: el celular p_tel si de verdad está validado en ella.
create function public.wa_celular_real(p_persona uuid, p_tel text) returns text language sql stable security definer set search_path = '' as $$
  select pp.telefono from public.personas_privado pp
   where pp.persona_id = p_persona and pp.telefono = p_tel and pp.telefono_validado_en is not null;
$$;

-- =====================================================================
-- 3. wa_recibir (misma firma): botón en la pregunta, «SÍ» por wa_confirmar y «validar»
-- =====================================================================
create or replace function public.wa_recibir(p_wa text, p_texto text, p_mensaje_id text, p_usuario text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_id text := left(btrim(coalesce(p_mensaje_id, '')), 200);
  v_tel text; v_usr text; v_txt text; v_norm text; v_w text; v_cand text; v_persona uuid; v_nombre text; v_n integer;
  v_nom text; v_cor text; v_quien text; v_estado text;
  c_nada constant jsonb := jsonb_build_object('accion', 'nada', 'responder', null);
  c_invalido constant jsonb := jsonb_build_object('accion', 'codigo_invalido', 'responder', 'Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo.');
begin
  if v_id = '' then raise exception 'dato_invalido'; end if;
  insert into public.wa_entrantes (mensaje_id, accion) values (v_id, 'nada') on conflict (mensaje_id) do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return c_nada; end if;   -- el mismo webhook otra vez

  -- p_wa solo es teléfono si TODO el valor son dígitos (con «+» delante como mucho). Un p_wa con forma de BSUID tampoco
  -- se toma como BSUID: eso solo llega por p_usuario.
  v_tel := public.wa_tel_remitente(p_wa);
  v_usr := public.wa_usuario_valido(p_usuario);
  if v_tel is null and v_usr is null then return c_nada; end if;

  -- Quien ya está conectada por su teléfono y escribe con teléfono y BSUID: se le completa (o actualiza) el BSUID,
  -- si no es de otra cuenta.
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

  -- BAJA y sus sinónimos. Da de baja a toda cuenta conectada a este WhatsApp, por su teléfono validado o por su BSUID.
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

  -- SÍ: confirma la espera de ESTE remitente (si hay exactamente una). Respaldo del botón.
  if v_w = 'SI' then
    select c.o_estado, c.o_persona into v_estado, v_persona from public.wa_confirmar(v_tel, v_usr) c;
    if v_estado = 'sin_espera' then return c_nada; end if;
    if v_estado <> 'vinculado' then
      update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
      return c_invalido;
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
  v_persona := null;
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
      'responder', '¿Conectar este WhatsApp con la cuenta de MiSan de ' || v_quien || '? Toca el botón para compartir tu número y conectar. Si no ves el botón, responde SÍ. Si tú no sacaste este código en la app, responde NO.',
      'boton_numero', true);
  end loop;

  -- «validar» (cualquier frase que lo contenga) de un WhatsApp ya conectado: el botón para compartir su número.
  if v_norm like '%VALIDAR%' then
    v_persona := public.wa_conectada(v_tel, v_usr);
    if v_persona is not null then
      if exists (select 1 from public.personas_privado pp where pp.persona_id = v_persona
                  and pp.telefono is not null and pp.telefono_validado_en is not null) then
        update public.wa_entrantes set accion = 'ya_validado' where mensaje_id = v_id;
        return jsonb_build_object('accion', 'ya_validado', 'responder', 'Tu celular ya está validado.');
      end if;
      update public.wa_entrantes set accion = 'pedir_numero' where mensaje_id = v_id;
      return jsonb_build_object('accion', 'pedir_numero',
        'responder', 'Toca el botón y comparte tu número para validar tu celular en MiSan.', 'boton_numero', true);
    end if;
  end if;

  -- ¿Parecía un intento de código? Si dice «código» o es solo un código, se contesta; un saludo cualquiera no.
  if v_norm like '%CODIGO%' or v_norm ~ '^[[:space:]]*[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}[[:space:]]*$' then
    update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
    return c_invalido;
  end if;
  return c_nada;
end $$;

-- =====================================================================
-- 4. wa_numero_compartido: el número que la persona compartió con el botón (contacto con origin = "contact_request")
-- =====================================================================
-- Idempotente por p_mensaje_id (comparte wa_entrantes con wa_recibir). El remitente se identifica igual que en
-- wa_recibir. El número compartido se normaliza como en guardar_mi_telefono.
--  1. Hay una espera viva para este remitente: se conecta igual que con «SÍ» y además se valida el celular si se puede.
--  2. No hay espera pero ya está conectado: se valida si se puede; si es otro número no se cambia nada.
--  3. Desconocido o repetido: nada.
create function public.wa_numero_compartido(p_wa text, p_usuario text, p_telefono text, p_mensaje_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_id text := left(btrim(coalesce(p_mensaje_id, '')), 200);
  v_tel text; v_usr text; v_comp text; v_estado text; v_persona uuid; v_nombre text; v_valido text; v_n integer; v_listo text;
  c_nada constant jsonb := jsonb_build_object('accion', 'nada', 'responder', null);
begin
  if v_id = '' then raise exception 'dato_invalido'; end if;
  insert into public.wa_entrantes (mensaje_id, accion) values (v_id, 'nada') on conflict (mensaje_id) do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return c_nada; end if;   -- el mismo webhook otra vez

  v_tel := public.wa_tel_remitente(p_wa);
  v_usr := public.wa_usuario_valido(p_usuario);
  if v_tel is null and v_usr is null then return c_nada; end if;
  v_comp := public.normalizar_telefono_cuenta(left(btrim(coalesce(p_telefono, '')), 40));
  -- Si el remitente trae teléfono, ese teléfono manda: el número compartido no se compara (Meta puede mandarlo con
  -- otro formato). Solo con BSUID cuenta el número compartido.
  if v_tel is not null then v_comp := v_tel; end if;

  -- 1. Espera viva: el toque del botón confirma la conexión (como el «SÍ»)
  select c.o_estado, c.o_persona into v_estado, v_persona from public.wa_confirmar(v_tel, v_usr) c;
  if v_estado = 'invalido' then
    update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'codigo_invalido', 'responder', 'Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo.');
  end if;
  if v_estado = 'vinculado' then
    select nullif(btrim(pe.nombre), '') into v_nombre from public.personas pe where pe.id = v_persona;
    v_listo := 'Listo' || case when v_nombre is null then '' else ', ' || v_nombre end || '. Desde ahora MiSan te avisa por aquí';
    v_valido := public.wa_validar_compartido(v_persona, v_comp, v_tel);
    v_valido := public.wa_celular_real(v_persona, coalesce(v_tel, v_valido));
    update public.wa_entrantes set accion = 'vinculado' where mensaje_id = v_id;
    if v_valido is not null then
      return jsonb_build_object('accion', 'vinculado',
        'responder', v_listo || ' y tu celular terminado en ' || right(v_valido, 4) || ' quedó validado. Para dejar de recibir avisos escribe BAJA.');
    end if;
    return jsonb_build_object('accion', 'vinculado',
      'responder', v_listo || '. Ojo: este WhatsApp es de otro número que el de tu Perfil; corrígelo en Perfil → Celular. Para dejar de recibir avisos escribe BAJA.');
  end if;

  -- 2. Ya conectado
  v_persona := public.wa_conectada(v_tel, v_usr);
  if v_persona is null then return c_nada; end if;   -- 3. desconocido
  v_valido := public.wa_validar_compartido(v_persona, v_comp, v_tel);
  v_valido := public.wa_celular_real(v_persona, coalesce(v_tel, v_valido));
  if v_valido is not null then
    update public.wa_entrantes set accion = 'numero_validado' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'numero_validado',
      'responder', 'Validado. Tu celular terminado en ' || right(v_valido, 4) || ' quedó confirmado en MiSan.');
  end if;
  update public.wa_entrantes set accion = 'numero_distinto' where mensaje_id = v_id;
  return jsonb_build_object('accion', 'numero_distinto',
    'responder', 'Este WhatsApp es de otro número que el de tu Perfil. Corrígelo en Perfil → Celular y escribe VALIDAR.');
end $$;

-- =====================================================================
-- 5. wa_estado (misma firma): además celular_validado y numero
-- =====================================================================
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
                            'desde', v_desde,
                            'celular_validado', exists (select 1 from public.personas_privado pp where pp.persona_id = v_yo
                                                         and pp.telefono is not null and pp.telefono_validado_en is not null),
                            -- el número de MiSan (dígitos) para abrir el chat; nulo sin número o con los avisos en pausa
                            'numero', case when not public.wa_pausado() then public.wa_numero_publico() end);
end $$;

-- =====================================================================
-- 6. Consumo de WhatsApp (lo que dice Meta) para el panel
-- =====================================================================
-- Mensajes enviados por día, tipo de precio (REGULAR, FREE_CUSTOMER_SERVICE, FREE_ENTRY_POINT…) y categoría
-- (UTILITY, MARKETING, SERVICE…), con su costo en la moneda de la cuenta. Lo reemplaza el servicio cada 30 minutos.
create table public.wa_consumo_dia (
  dia date not null,
  tipo text not null check (tipo ~ '^[A-Z][A-Z0-9_]{0,39}$'),
  categoria text not null check (categoria ~ '^[A-Z][A-Z0-9_]{0,39}$'),
  cantidad integer not null check (cantidad between 0 and 100000000),
  costo numeric(16, 6) not null check (costo between 0 and 1000000000),
  primary key (dia, tipo, categoria)
);
-- Una sola fila: límite diario de Meta, calidad del número, moneda y cuándo llegaron los datos.
create table public.wa_consumo_estado (
  id boolean primary key default true check (id),
  limite text check (limite ~ '^[A-Za-z0-9_]{1,40}$'),
  calidad text check (calidad ~ '^[A-Za-z0-9_]{1,40}$'),
  moneda text check (moneda ~ '^[A-Z]{3}$'),
  actualizado timestamptz not null default now()
);
-- Mensajes recibidos por día (hora de República Dominicana). Se cuenta al entrar a wa_entrantes, que se purga a los 10
-- días: así el mes completo no se pierde.
create table public.wa_recibidos_dia (
  dia date primary key,
  cantidad integer not null default 0 check (cantidad >= 0)
);
alter table public.wa_consumo_dia enable row level security;
alter table public.wa_consumo_estado enable row level security;
alter table public.wa_recibidos_dia enable row level security;
revoke all on public.wa_consumo_dia, public.wa_consumo_estado, public.wa_recibidos_dia from public, anon, authenticated;

insert into public.wa_recibidos_dia (dia, cantidad)
select (e.recibido at time zone 'America/Santo_Domingo')::date, count(*) from public.wa_entrantes e group by 1;

create function public.wa_contar_recibido() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.wa_recibidos_dia as r (dia, cantidad) values ((new.recibido at time zone 'America/Santo_Domingo')::date, 1)
  on conflict (dia) do update set cantidad = r.cantidad + 1;
  return null;
end $$;
create trigger wa_entrantes_contar after insert on public.wa_entrantes for each row execute function public.wa_contar_recibido();

-- Lo que trae el servicio de Meta. p_dias: [{"dia","tipo","categoria","cantidad","costo"}] (hasta 2000 filas); cada día
-- que trae se reemplaza por completo (filas repetidas se suman). p_estado: {"limite","calidad","moneda"} (cada uno
-- texto o nulo) o nulo. Cualquier forma mala: dato_invalido y no se guarda nada.
create function public.wa_consumo_guardar(p_dias jsonb, p_estado jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare e jsonb; v text; k text;
begin
  if p_dias is null or jsonb_typeof(p_dias) <> 'array' or jsonb_array_length(p_dias) > 2000 or pg_column_size(p_dias) > 524288 then
    raise exception 'dato_invalido';
  end if;
  for e in select x from jsonb_array_elements(p_dias) x loop
    if jsonb_typeof(e) <> 'object'
       or exists (select 1 from jsonb_object_keys(e) o where o not in ('dia', 'tipo', 'categoria', 'cantidad', 'costo'))
       or jsonb_typeof(e -> 'dia') is distinct from 'string' or (e ->> 'dia') !~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}$'
       or jsonb_typeof(e -> 'tipo') is distinct from 'string' or (e ->> 'tipo') !~ '^[A-Z][A-Z0-9_]{0,39}$'
       or jsonb_typeof(e -> 'categoria') is distinct from 'string' or (e ->> 'categoria') !~ '^[A-Z][A-Z0-9_]{0,39}$'
       or jsonb_typeof(e -> 'cantidad') is distinct from 'number' or (e ->> 'cantidad') !~ '^[0-9]{1,9}$'
       or jsonb_typeof(e -> 'costo') is distinct from 'number' or (e ->> 'costo') !~ '^[0-9]{1,9}(\.[0-9]{1,12})?$' then
      raise exception 'dato_invalido';
    end if;
    begin
      perform (e ->> 'dia')::date;
    exception when others then
      raise exception 'dato_invalido';
    end;
  end loop;
  if p_estado is not null then
    if jsonb_typeof(p_estado) <> 'object'
       or exists (select 1 from jsonb_object_keys(p_estado) o where o not in ('limite', 'calidad', 'moneda')) then
      raise exception 'dato_invalido';
    end if;
    foreach k in array array['limite', 'calidad', 'moneda'] loop
      if jsonb_typeof(p_estado -> k) not in ('string', 'null') then raise exception 'dato_invalido'; end if;
      v := p_estado ->> k;
      if v is not null and v !~ (case when k = 'moneda' then '^[A-Z]{3}$' else '^[A-Za-z0-9_]{1,40}$' end) then
        raise exception 'dato_invalido';
      end if;
    end loop;
  end if;

  delete from public.wa_consumo_dia d
   where d.dia in (select distinct (x ->> 'dia')::date from jsonb_array_elements(p_dias) x);
  insert into public.wa_consumo_dia (dia, tipo, categoria, cantidad, costo)
  select (x ->> 'dia')::date, x ->> 'tipo', x ->> 'categoria', sum((x ->> 'cantidad')::integer), sum((x ->> 'costo')::numeric)
    from jsonb_array_elements(p_dias) x
   group by 1, 2, 3;

  insert into public.wa_consumo_estado as s (id, limite, calidad, moneda, actualizado)
  values (true, p_estado ->> 'limite', p_estado ->> 'calidad', p_estado ->> 'moneda', now())
  on conflict (id) do update
    set limite = case when p_estado is null then s.limite else excluded.limite end,
        calidad = case when p_estado is null then s.calidad else excluded.calidad end,
        moneda = case when p_estado is null then s.moneda else excluded.moneda end,
        actualizado = now();
exception when numeric_value_out_of_range or check_violation or invalid_datetime_format or datetime_field_overflow then
  raise exception 'dato_invalido';
end $$;

-- Para el panel (sección Avisos, nivel 1). Mes en curso en hora de República Dominicana.
create function public.admin_wa_consumo() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_hoy date; v_ini date; v_est public.wa_consumo_estado; r record;
begin
  perform public.admin_exigir('avisos', 1::smallint);
  v_hoy := public.hoy_rd();
  v_ini := date_trunc('month', v_hoy)::date;
  select * into v_est from public.wa_consumo_estado where id;
  select coalesce(sum(d.cantidad), 0)::bigint as enviados,
         coalesce(sum(d.cantidad) filter (where d.tipo <> 'REGULAR'), 0)::bigint as gratis,
         coalesce(sum(d.cantidad) filter (where d.tipo = 'REGULAR'), 0)::bigint as con_costo,
         coalesce(sum(d.costo), 0)::numeric as costo
    into r
    from public.wa_consumo_dia d where d.dia between v_ini and v_hoy;
  return jsonb_build_object(
    'mes', to_char(v_ini, 'YYYY-MM'),
    'recibidos', (select coalesce(sum(x.cantidad), 0)::bigint from public.wa_recibidos_dia x where x.dia between v_ini and v_hoy),
    'enviados', r.enviados,
    'gratis', r.gratis,
    'con_costo', r.con_costo,
    'costo', r.costo,
    'moneda', v_est.moneda,
    'por_dia', (select jsonb_agg(jsonb_build_object('dia', to_char(g.dia, 'YYYY-MM-DD'),
                                                    'enviados', (select coalesce(sum(d.cantidad), 0)::bigint from public.wa_consumo_dia d where d.dia = g.dia))
                                 order by g.dia)
                  from (select s::date as dia from generate_series(v_ini, v_hoy, interval '1 day') s) g),
    'limite', v_est.limite,
    'calidad', v_est.calidad,
    'actualizado', v_est.actualizado);
end $$;

-- =====================================================================
-- 7. Permisos
-- =====================================================================
revoke all on function public.wa_tel_remitente(text), public.wa_conectada(text, text), public.wa_confirmar(text, text),
  public.wa_validar_compartido(uuid, text, text), public.wa_celular_real(uuid, text), public.wa_contar_recibido()
  from public, anon, authenticated, service_role;
revoke all on function public.wa_recibir(text, text, text, text), public.wa_numero_compartido(text, text, text, text),
  public.wa_consumo_guardar(jsonb, jsonb)
  from public, anon, authenticated, service_role;
grant execute on function public.wa_recibir(text, text, text, text), public.wa_numero_compartido(text, text, text, text),
  public.wa_consumo_guardar(jsonb, jsonb)
  to avisos_worker, service_role;
revoke all on function public.wa_estado(), public.admin_wa_consumo() from public, anon, authenticated, service_role;
grant execute on function public.wa_estado(), public.admin_wa_consumo() to authenticated;
