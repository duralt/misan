-- Avisos automáticos por WhatsApp (base). La base decide qué se manda y lo deja en la cola `mensajes`;
-- un servicio pequeño («avisos», rol `avisos_worker`) recibe el webhook de Meta y vacía la cola.
-- Diseño: docs/superpowers/specs/2026-12-14-avisos-whatsapp-design.md · Plan: docs/superpowers/plans/2026-12-14-avisos-whatsapp.md
-- Los teléfonos completos solo viven en personas_privado y en mensajes.destino (nadie las lee desde la app);
-- en errores, avisos y registros salen enmascarados (•••1234).

-- =====================================================================
-- 1. Tablas y columnas (RLS activado y sin permisos: solo se llega por funciones)
-- =====================================================================
-- Ajustes del servidor: wa_numero_publico (el número de MiSan, solo dígitos), wa_tope_diario, wa_tope_destino (por teléfono y día), wa_gratis_hasta y wa_plantilla_<nombre>.
-- Solo los cambia quien administra la base (o la llave de servicio): ninguna función de la app los toca.
create table public.avisos_config (
  clave text primary key check (char_length(clave) between 1 and 60),
  valor text not null check (char_length(valor) <= 200)
);
-- Piloto gratis para todos los sanes hasta esa fecha (seis meses, lo que cubre el presupuesto); después, solo sanes con Plus.
insert into public.avisos_config (clave, valor) values ('wa_tope_diario', '150'), ('wa_tope_destino', '6'), ('wa_gratis_hasta', '2027-06-14');

-- Código para vincular: uno vigente por persona, vale 30 minutos y se guarda solo su huella. Al llegar por WhatsApp el
-- código NO vincula: deja una espera (confirma_tel, 10 minutos como máximo) hasta que ese mismo teléfono responda SÍ.
create table public.wa_codigos (
  persona_id uuid primary key references public.personas (id) on delete cascade,
  codigo_hash text not null unique,
  creado timestamptz not null default now(),
  vence timestamptz not null,
  confirma_tel text,
  confirma_vence timestamptz
);
-- Mensajes entrantes ya procesados (Meta repite el webhook hasta 7 días): solo el id, la hora y qué se hizo. Nunca el texto ni el teléfono.
create table public.wa_entrantes (
  mensaje_id text primary key check (char_length(mensaje_id) between 1 and 200),
  recibido timestamptz not null default now(),
  accion text not null check (accion in ('vinculado', 'baja', 'codigo_invalido', 'nada', 'por_confirmar', 'cancelado'))
);
create index wa_entrantes_recibido on public.wa_entrantes (recibido);

alter table public.avisos_config enable row level security;
alter table public.wa_codigos enable row level security;
alter table public.wa_entrantes enable row level security;
revoke all on public.avisos_config, public.wa_codigos, public.wa_entrantes from public, anon, authenticated;

-- mensajes: clave de no duplicado, hora de toma por el servicio, id de Meta y estado de entrega.
alter table public.mensajes
  add column clave text unique,
  add column tomado_en timestamptz,
  add column wa_mensaje_id text,
  add column entrega text check (entrega is null or entrega in ('sent', 'delivered', 'read', 'failed')),
  add column entrega_en timestamptz;
create index mensajes_wa_id_idx on public.mensajes (wa_mensaje_id) where wa_mensaje_id is not null;
create index mensajes_wa_pendientes on public.mensajes (id) where canal = 'whatsapp' and estado = 'pendiente';

-- personas_privado: cuándo dio su permiso. (La tabla es de lectura para su dueña por RLS: ve solo su propia fila.)
alter table public.personas_privado add column wa_permiso_en timestamptz;

-- Tope diario de códigos pedidos por persona (usar_tope).
insert into public.topes_limites (tipo, limite, descripcion) values ('codigos_wa', 10, '10 códigos de WhatsApp');

-- Rol del servicio: sin permisos de tablas; solo ejecuta las funciones wa_* de abajo. Sin acceso hasta que la
-- instalación del servidor le ponga contraseña y LOGIN.
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'avisos_worker') then
    create role avisos_worker nologin nosuperuser nocreatedb nocreaterole noinherit;
  end if;
end $$;
grant usage on schema public to avisos_worker;
-- sin_app_celular_libre quedó ejecutable por PUBLIC (y por eso por cualquier rol nuevo): solo la usan otras funciones y, con sesión, la app.
revoke execute on function public.sin_app_celular_libre(text) from public, anon;

-- =====================================================================
-- 2. Piezas internas (nadie las llama desde fuera)
-- =====================================================================
create function public.wa_numero_publico() returns text language sql stable security definer set search_path = '' as $$
  select case when d ~ '^[1-9][0-9]{7,14}$' then d end
    from (select regexp_replace(left(coalesce((select c.valor from public.avisos_config c where c.clave = 'wa_numero_publico'), ''), 40), '[^0-9]', '', 'g') as d) x;
$$;

create function public.wa_tope() returns integer language sql stable security definer set search_path = '' as $$
  select coalesce((select case when c.valor ~ '^[0-9]{1,6}$' then c.valor::integer end from public.avisos_config c where c.clave = 'wa_tope_diario'), 150);
$$;

create function public.wa_tope_destino() returns integer language sql stable security definer set search_path = '' as $$
  select coalesce((select case when c.valor ~ '^[0-9]{1,4}$' then c.valor::integer end from public.avisos_config c where c.clave = 'wa_tope_destino'), 6);
$$;

create function public.wa_gratis_hasta() returns date language plpgsql stable security definer set search_path = '' as $$
declare v text;
begin
  select c.valor into v from public.avisos_config c where c.clave = 'wa_gratis_hasta';
  if v is null or v !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then return null; end if;
  return v::date;
exception when others then
  return null;
end $$;

-- ¿El san tiene avisos activos ese día? Gratis hasta wa_gratis_hasta; después, solo con Plus.
create function public.wa_san_con_avisos(p_san uuid, p_hoy date) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(p_hoy <= public.wa_gratis_hasta(), false)
      or exists (select 1 from public.planes_plus pp where pp.san_id = p_san and pp.activo and (pp.hasta is null or pp.hasta >= p_hoy));
$$;

-- Teléfono en dígitos de una persona que vinculó su WhatsApp y no lo ha quitado; nulo si no.
create function public.wa_destino(p_persona uuid) returns text language sql stable security definer set search_path = '' as $$
  select substr(pp.telefono, 2)
    from public.personas_privado pp
    join public.ajustes_avisos a on a.persona_id = pp.persona_id
   where pp.persona_id = p_persona
     and pp.wa_permiso_en is not null and pp.telefono_validado_en is not null
     and pp.telefono ~ '^\+[1-9][0-9]{7,14}$'
     and 'whatsapp'::public.canal = any (a.canales);
$$;

create function public.wa_hash(p_codigo text) returns text language sql immutable security definer set search_path = '' as $$
  select encode(extensions.digest(p_codigo, 'sha256'), 'hex');
$$;

-- Un texto de error de Meta o del servicio, sin teléfonos (se cambian por •••1234) y de hasta 300 letras.
create function public.wa_enmascarar_texto(p_texto text) returns text language sql immutable security definer set search_path = '' as $$
  select left(regexp_replace(left(coalesce(p_texto, ''), 2000), '\+?[0-9][0-9 ()-]{3,}([0-9]{4})', '•••\1', 'g'), 300);
$$;

-- Deja un aviso en la cola. Respeta: san con avisos activos, permiso vigente de la persona y la clave de no duplicado.
create function public.wa_encolar(p_persona uuid, p_san uuid, p_plantilla text, p_datos jsonb, p_clave text, p_hoy date) returns boolean
language plpgsql security definer set search_path = '' as $$
declare v_destino text; v_id bigint;
begin
  if p_persona is null or not public.wa_san_con_avisos(p_san, p_hoy) then return false; end if;
  v_destino := public.wa_destino(p_persona);
  if v_destino is null then return false; end if;
  insert into public.mensajes (persona_id, destino, canal, plantilla, datos, san_id, clave)
  values (p_persona, v_destino, 'whatsapp', p_plantilla, p_datos, p_san, p_clave)
  on conflict (clave) do nothing
  returning id into v_id;
  return v_id is not null;
end $$;

-- Quita el WhatsApp de una persona: sale de sus canales, se borra el permiso y lo que esperaba en la cola queda omitido.
create function public.wa_desvincular(p_persona uuid, p_motivo text) returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.ajustes_avisos set canales = array_remove(canales, 'whatsapp'::public.canal) where persona_id = p_persona;
  update public.personas_privado set wa_permiso_en = null where persona_id = p_persona;
  delete from public.wa_codigos where persona_id = p_persona;
  update public.mensajes set estado = 'omitido', error = p_motivo
   where persona_id = p_persona and canal = 'whatsapp' and estado = 'pendiente';
end $$;

-- =====================================================================
-- 3. Para la app (authenticated)
-- =====================================================================
create function public.wa_pedir_codigo() returns table (codigo text, numero text, vence timestamptz)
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
      on conflict (persona_id) do update set codigo_hash = excluded.codigo_hash, creado = now(), vence = excluded.vence, confirma_tel = null, confirma_vence = null;
      exit;
    exception when unique_violation then   -- la huella ya la tenía otra persona: se saca otro código
      v_vez := v_vez + 1;
      if v_vez > 8 then raise; end if;
    end;
  end loop;
  return query select v_cod, v_num, v_vence;
end $$;

create function public.wa_estado() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_yo uuid := public.quien(); v_dest text := null; v_desde timestamptz := null;
begin
  v_dest := public.wa_destino(v_yo);
  if v_dest is not null then
    select pp.wa_permiso_en into v_desde from public.personas_privado pp where pp.persona_id = v_yo;
  end if;
  return jsonb_build_object('disponible', public.wa_numero_publico() is not null,
                            'vinculado', v_dest is not null,
                            'esperando_confirmacion', exists (select 1 from public.wa_codigos c where c.persona_id = v_yo
                                                               and c.confirma_tel is not null and c.confirma_vence > now() and c.vence > now()),
                            'termina_en', case when v_dest is not null then right(v_dest, 4) end,
                            'desde', v_desde);
end $$;

create function public.wa_quitar() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.wa_desvincular(public.quien(), 'quitado');
end $$;

-- =====================================================================
-- 4. Para el servicio (avisos_worker y service_role)
-- =====================================================================
-- ¿Se puede conectar este celular a esa cuenta? (la cuenta no tiene otro celular validado y ese celular no es de otra cuenta)
create function public.wa_comprobar(p_persona uuid, p_tel text) returns boolean language plpgsql security definer set search_path = '' as $$
declare v_pp public.personas_privado;
begin
  select * into v_pp from public.personas_privado pp where pp.persona_id = p_persona for update;
  if not found then return false; end if;
  if v_pp.telefono_validado_en is not null and v_pp.telefono is distinct from p_tel then return false; end if;
  return not exists (select 1 from public.personas_privado o where o.telefono = p_tel and o.persona_id <> p_persona and o.telefono_validado_en is not null);
end $$;

-- Lo que llega por WhatsApp. Idempotente por p_mensaje_id: Meta reintenta el mismo webhook y no se hace nada dos veces.
-- Vincular es en dos pasos, para que mandar un mensaje que otra persona te pidió no conecte tu celular a su cuenta:
--  1. llega un código vigente: no se vincula; se guarda una espera de 10 minutos para ese teléfono y se pregunta
--     «¿Conectar este WhatsApp con la cuenta de … ?» (nombre y correo enmascarado);
--  2. desde ese mismo teléfono llega SÍ: se repiten las comprobaciones y se vincula; NO borra el código.
-- Del texto no se guarda nada salvo lo que coincida con un código vigente o con una palabra de baja. Todo lo que no sirva
-- para vincular (vencido, desconocido, ajeno o no vinculable) da la misma respuesta, para no decir de quién era un código.
create function public.wa_recibir(p_wa text, p_texto text, p_mensaje_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_id text := left(btrim(coalesce(p_mensaje_id, '')), 200);
  v_tel text; v_txt text; v_norm text; v_w text; v_cand text; v_persona uuid; v_nombre text; v_n integer; v_ok boolean;
  v_arr uuid[]; v_nom text; v_cor text; v_quien text;
  c_nada constant jsonb := jsonb_build_object('accion', 'nada', 'responder', null);
  c_invalido constant jsonb := jsonb_build_object('accion', 'codigo_invalido', 'responder', 'Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo.');
begin
  if v_id = '' then raise exception 'dato_invalido'; end if;
  insert into public.wa_entrantes (mensaje_id, accion) values (v_id, 'nada') on conflict (mensaje_id) do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return c_nada; end if;   -- el mismo webhook otra vez

  v_tel := public.normalizar_telefono_cuenta(regexp_replace(left(coalesce(p_wa, ''), 40), '[^0-9]', '', 'g'));
  if v_tel is null then return c_nada; end if;
  v_txt := left(btrim(coalesce(p_texto, '')), 500);
  v_norm := translate(upper(v_txt), 'ÁÉÍÓÚÜ', 'AEIOUU');
  -- mensaje entero sin mayúsculas, acentos, espacios sobrantes ni puntuación en los extremos
  v_w := btrim(regexp_replace(regexp_replace(regexp_replace(v_norm, '[[:space:]]+', ' ', 'g'), '^[[:space:][:punct:]¿¡]+', ''), '[[:space:][:punct:]¿¡]+$', ''));

  -- BAJA y sus sinónimos («NO» solo es la respuesta a una confirmación; «NO MAS» sí es baja)
  if v_w in ('BAJA', 'STOP', 'PARAR', 'ALTO', 'CANCELAR', 'SALIR', 'NO MAS') then
    select pp.persona_id into v_persona from public.personas_privado pp
     where pp.telefono = v_tel and pp.wa_permiso_en is not null and pp.telefono_validado_en is not null;
    if v_persona is null then return c_nada; end if;
    perform public.wa_desvincular(v_persona, 'baja');
    update public.wa_entrantes set accion = 'baja' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'baja', 'responder', 'Listo. MiSan ya no te escribe por aquí. Puedes volver a activarlo en la app cuando quieras.');
  end if;

  -- SÍ: confirma la espera de ESTE teléfono (si hay exactamente una)
  if v_w = 'SI' then
    select array_agg(c.persona_id) into v_arr from public.wa_codigos c
     where c.confirma_tel = v_tel and c.confirma_vence > now() and c.vence > now();
    v_n := coalesce(cardinality(v_arr), 0);
    if v_n = 0 then return c_nada; end if;
    if v_n > 1 then
      update public.wa_codigos set confirma_tel = null, confirma_vence = null where persona_id = any (v_arr);
      update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
      return c_invalido;
    end if;
    v_persona := v_arr[1];
    v_ok := public.wa_comprobar(v_persona, v_tel);
    if v_ok then
      begin
        perform public.fijar_telefono_validado(v_persona, v_tel);
      exception when others then
        v_ok := false;
      end;
    end if;
    if not v_ok then
      update public.wa_codigos set confirma_tel = null, confirma_vence = null where persona_id = v_persona;
      update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
      return c_invalido;
    end if;
    update public.personas_privado set wa_permiso_en = now() where persona_id = v_persona;
    insert into public.ajustes_avisos as a (persona_id, canales) values (v_persona, array['notificacion', 'whatsapp']::public.canal[])
    on conflict (persona_id) do update
      set canales = case when 'whatsapp'::public.canal = any (a.canales) then a.canales else array_append(a.canales, 'whatsapp'::public.canal) end;
    delete from public.wa_codigos where persona_id = v_persona;
    select nullif(btrim(pe.nombre), '') into v_nombre from public.personas pe where pe.id = v_persona;
    update public.wa_entrantes set accion = 'vinculado' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'vinculado',
      'responder', 'Listo' || case when v_nombre is null then '' else ', ' || v_nombre end || '. Desde ahora MiSan te avisa por aquí. Para dejar de recibir avisos escribe BAJA.');
  end if;

  -- NO: borra el código entero de la espera de este teléfono
  if v_w = 'NO' then
    delete from public.wa_codigos c where c.confirma_tel = v_tel and c.confirma_vence > now() and c.vence > now();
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
    if not public.wa_comprobar(v_persona, v_tel) then continue; end if;

    update public.wa_codigos set confirma_tel = v_tel, confirma_vence = least(now() + interval '10 minutes', vence) where persona_id = v_persona;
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

-- Toma pendientes de WhatsApp para entregarlos. Un mensaje tomado y sin resultado vuelve a salir pasados 5 minutos
-- (servicio caído), hasta 3 intentos en total; si se agotan sin respuesta queda en fallo. Aplica el tope diario:
-- lo que pase del cupo del día queda omitido con su motivo y no se vuelve a intentar.
create function public.wa_tomar(p_max integer default 20) returns table (id bigint, destino text, plantilla text, datos jsonb, intentos smallint)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_max integer := least(greatest(coalesce(p_max, 20), 1), 100);
  v_hoy date := public.hoy_rd();
  v_usados integer; v_cupo integer;
begin
  -- agotaron sus intentos y el servicio no contestó
  update public.mensajes m set estado = 'fallo', error = coalesce(m.error, 'sin_respuesta_del_servicio')
   where m.canal = 'whatsapp' and m.estado = 'pendiente' and m.intentos >= 3 and m.tomado_en < now() - interval '5 minutes';
  -- ya no hay permiso vigente (BAJA, se quitó, cambió de celular o borró su cuenta)
  update public.mensajes m set estado = 'omitido', error = 'sin_permiso'
   where m.canal = 'whatsapp' and m.estado = 'pendiente' and (m.tomado_en is null or m.tomado_en < now() - interval '5 minutes')
     and public.wa_destino(m.persona_id) is distinct from m.destino;
  -- tope por destino: como mucho wa_tope_destino (6) al día al mismo teléfono, contando lo enviado hoy y lo que está en manos del servicio
  update public.mensajes m set estado = 'omitido', error = 'tope_destino'
   where m.id in (
     select x.id from (
       select e.id, e.destino, row_number() over (partition by e.destino order by e.id) as rn
         from public.mensajes e
        where e.canal = 'whatsapp' and e.estado = 'pendiente' and e.intentos < 3
          and (e.tomado_en is null or e.tomado_en < now() - interval '5 minutes')) x
      where x.rn > greatest(public.wa_tope_destino() - (
              select count(*) from public.mensajes u
               where u.canal = 'whatsapp' and u.destino = x.destino
                 and ((u.estado = 'enviado' and (u.enviado at time zone 'America/Santo_Domingo')::date = v_hoy)
                      or (u.estado = 'pendiente' and u.tomado_en >= now() - interval '5 minutes'))), 0));
  -- cupo del día (hora de Santo Domingo): lo enviado hoy y lo que está en manos del servicio
  select count(*) into v_usados from public.mensajes m
   where m.canal = 'whatsapp'
     and ((m.estado = 'enviado' and (m.enviado at time zone 'America/Santo_Domingo')::date = v_hoy)
          or (m.estado = 'pendiente' and m.tomado_en >= now() - interval '5 minutes'));
  v_cupo := greatest(public.wa_tope() - v_usados, 0);
  update public.mensajes m set estado = 'omitido', error = 'tope_diario'
   where m.id in (select x.id from public.mensajes x
                   where x.canal = 'whatsapp' and x.estado = 'pendiente' and x.intentos < 3
                     and (x.tomado_en is null or x.tomado_en < now() - interval '5 minutes')
                   order by x.id offset v_cupo);
  return query
    with c as (
      select x.id from public.mensajes x
       where x.canal = 'whatsapp' and x.estado = 'pendiente' and x.intentos < 3
         and (x.tomado_en is null or x.tomado_en < now() - interval '5 minutes')
       order by x.id
       limit least(v_max, v_cupo)
       for update skip locked)
    update public.mensajes m set tomado_en = now(), intentos = m.intentos + 1
      from c where m.id = c.id
    returning m.id, m.destino, m.plantilla, m.datos, m.intentos;
end $$;

-- Lo que pasó al entregar. Con fallo, hasta 3 intentos: el siguiente espera los 5 minutos de wa_tomar.
create function public.wa_resultado(p_id bigint, p_ok boolean, p_wa_mensaje_id text, p_error text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(p_ok, false) then
    update public.mensajes set estado = 'enviado', enviado = now(), error = null, wa_mensaje_id = nullif(left(btrim(coalesce(p_wa_mensaje_id, '')), 200), '')
     where id = p_id and canal = 'whatsapp' and estado = 'pendiente';
  else
    update public.mensajes
       set error = coalesce(nullif(public.wa_enmascarar_texto(p_error), ''), 'sin_detalle'),
           estado = case when intentos >= 3 then 'fallo'::public.estado_mensaje else estado end
     where id = p_id and canal = 'whatsapp' and estado = 'pendiente';
  end if;
end $$;

-- Estados que manda Meta (sent, delivered, read, failed). Un estado tardío no le quita el «read» a uno ya leído.
create function public.wa_entrega(p_wa_mensaje_id text, p_estado text, p_error text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_id text := left(btrim(coalesce(p_wa_mensaje_id, '')), 200);
  v_est text := lower(btrim(coalesce(p_estado, '')));
begin
  if v_id = '' or v_est not in ('sent', 'delivered', 'read', 'failed') then return; end if;
  update public.mensajes m
     set entrega = case when v_est = 'failed' or (m.entrega is distinct from 'failed'
                            and coalesce(array_position(array['sent', 'delivered', 'read'], m.entrega), 0) < array_position(array['sent', 'delivered', 'read'], v_est))
                        then v_est else m.entrega end,
         entrega_en = case when v_est = 'failed' or (m.entrega is distinct from 'failed'
                            and coalesce(array_position(array['sent', 'delivered', 'read'], m.entrega), 0) < array_position(array['sent', 'delivered', 'read'], v_est))
                        then now() else m.entrega_en end,
         estado = case when v_est = 'failed' then 'fallo'::public.estado_mensaje else m.estado end,
         error = case when v_est = 'failed' then coalesce(nullif(public.wa_enmascarar_texto(p_error), ''), 'entrega_fallida') else m.error end
   where m.wa_mensaje_id = v_id and m.canal = 'whatsapp';
end $$;

-- Estado de una plantilla en Meta (approved, pending, rejected…), para que el back office lo muestre.
create function public.wa_plantilla(p_nombre text, p_estado text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_est text := lower(btrim(coalesce(p_estado, '')));
begin
  -- Meta avisa de TODAS las plantillas de la cuenta: las que no son nuestras (o un estado raro) se ignoran sin error.
  if p_nombre is null or p_nombre not in ('recordatorio_pago', 'te_toca_cobrar', 'pago_confirmado', 'pago_avisado') or v_est !~ '^[a-z_]{3,30}$' then
    return;
  end if;
  insert into public.avisos_config (clave, valor) values ('wa_plantilla_' || p_nombre, v_est)
  on conflict (clave) do update set valor = excluded.valor;
end $$;

-- =====================================================================
-- 5. Encolado: la víspera (todos los días) y los pagos (al momento)
-- =====================================================================
-- Para cada san con avisos activos y cada fecha que cae mañana (hora de Santo Domingo):
--  · recordatorio_pago a quien le toca pagar y aún no ha avisado todo su pago ni se lo cubrieron;
--  · te_toca_cobrar a quien cobra (lo que le llega, neto, como lo muestra la app).
-- Los dos respetan el interruptor personal dia_antes. Devuelve cuántos avisos nuevos dejó en la cola.
create function public.encolar_avisos_vispera(p_hoy date default (now() at time zone 'America/Santo_Domingo')::date) returns integer
language plpgsql security definer set search_path = '' as $$
declare r record; v_n integer := 0; v_manana date;
begin
  if p_hoy is null then raise exception 'dato_invalido'; end if;
  v_manana := p_hoy + 1;
  -- limpieza de lo que ya no sirve
  delete from public.wa_codigos where vence < now();
  delete from public.wa_entrantes where recibido < now() - interval '10 days';

  for r in
    select s.id as san_id, s.nombre as san, f.fecha, m.persona_id, (e.debe - a.pagado - b.cubierto)::integer as falta
      from public.fechas f
      join public.sanes s on s.id = f.san_id and s.estado = 'activo'
      join public.estado_cuotas e on e.fecha_id = f.id
      join public.miembros m on m.id = e.miembro_id and m.persona_id is not null and not m.sin_app
      cross join lateral (select coalesce(sum(pg.monto), 0) as pagado from public.pagos pg
                           where pg.fecha_id = f.id and pg.de_miembro_id = m.id and pg.tipo = 'cuota' and pg.cubierta_id is null
                             and pg.estado in ('enviado', 'confirmado')) a
      cross join lateral (select coalesce(sum(u.monto), 0) as cubierto from public.cubiertas u
                           where u.fecha_id = f.id and u.deudor_miembro_id = m.id
                             and (u.pago_id is null or exists (select 1 from public.pagos pu where pu.id = u.pago_id and pu.estado = 'confirmado'))) b
     where f.fecha = v_manana and e.debe > 0 and e.debe - a.pagado - b.cubierto > 0
       and coalesce((select aj.dia_antes from public.ajustes_avisos aj where aj.persona_id = m.persona_id), true)
     order by s.id, m.persona_id
  loop
    if public.wa_encolar(r.persona_id, r.san_id, 'recordatorio_pago',
         jsonb_build_object('fecha', public.dia_corto(r.fecha), 'monto', public.rd(r.falta), 'san', r.san),
         'recordatorio_pago:' || r.persona_id || ':' || r.san_id || ':' || to_char(r.fecha, 'YYYY-MM-DD'), p_hoy) then
      v_n := v_n + 1;
    end if;
  end loop;

  for r in
    select s.id as san_id, s.nombre as san, f.fecha, m.persona_id, e.neto
      from public.fechas f
      join public.sanes s on s.id = f.san_id and s.estado = 'activo'
      join public.estado_cuotas e on e.fecha_id = f.id
      join public.miembros m on m.id = e.miembro_id and m.persona_id is not null and not m.sin_app
     where f.fecha = v_manana and e.neto > 0
       and coalesce((select aj.dia_antes from public.ajustes_avisos aj where aj.persona_id = m.persona_id), true)
     order by s.id, m.persona_id
  loop
    if public.wa_encolar(r.persona_id, r.san_id, 'te_toca_cobrar',
         jsonb_build_object('fecha', public.dia_corto(r.fecha), 'monto', public.rd(r.neto), 'san', r.san),
         'te_toca_cobrar:' || r.persona_id || ':' || r.san_id || ':' || to_char(r.fecha, 'YYYY-MM-DD'), p_hoy) then
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end $$;

-- Pagos de cuota: al pasar a «enviado» avisa a quien debe verificarlo (te_envian_cuota); al pasar a «confirmado» avisa a
-- quien pagó (confirman_pago). Si encolar falla por lo que sea, el pago se guarda igual y solo queda un aviso en el registro
-- de la base (sin datos de la fila: ahí hay teléfonos).
create function public.trg_wa_pago() returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_san uuid; v_san_nombre text; v_org uuid; v_hoy date := public.hoy_rd();
  v_para uuid; v_de uuid; v_de_nombre text;
begin
  begin
    if new.tipo <> 'cuota' then return new; end if;
    select f.san_id, s.nombre, s.organizadora_id into v_san, v_san_nombre, v_org
      from public.fechas f join public.sanes s on s.id = f.san_id where f.id = new.fecha_id;
    select m.persona_id, m.nombre into v_de, v_de_nombre from public.miembros m where m.id = new.de_miembro_id;

    if new.estado = 'enviado' and (tg_op = 'INSERT' or old.estado is distinct from 'enviado') then
      -- quien debe verificarlo: quien recibe el dinero; si es alguien que lleva quien organiza, quien organiza
      select coalesce(m.persona_id, case when m.sin_app then v_org end) into v_para from public.miembros m where m.id = new.para_miembro_id;
      if v_para is not null and v_para is distinct from v_de
         and coalesce((select aj.te_envian_cuota from public.ajustes_avisos aj where aj.persona_id = v_para), true) then
        perform public.wa_encolar(v_para, v_san, 'pago_avisado',
          jsonb_build_object('nombre', public.nombre_corto(v_de_nombre), 'monto', public.rd(new.monto), 'san', v_san_nombre),
          'pago_avisado:' || v_para || ':' || new.id || ':' || floor(extract(epoch from coalesce(new.enviado, now())) * 1000000)::bigint, v_hoy);
      end if;
    elsif new.estado = 'confirmado' and (tg_op = 'INSERT' or old.estado is distinct from 'confirmado') then
      if v_de is not null and v_de is distinct from new.revisado_por
         and coalesce((select aj.confirman_pago from public.ajustes_avisos aj where aj.persona_id = v_de), true) then
        perform public.wa_encolar(v_de, v_san, 'pago_confirmado',
          jsonb_build_object('organiza', public.quien_corto(coalesce(new.revisado_por, v_org)), 'monto', public.rd(new.monto), 'san', v_san_nombre),
          'pago_confirmado:' || v_de || ':' || new.id, v_hoy);
      end if;
    end if;
  exception when others then
    raise warning 'avisos_whatsapp: no se pudo encolar el aviso de un pago (%)', sqlstate;
  end;
  return new;
end $$;
create trigger wa_pago_aviso after insert or update of estado on public.pagos
  for each row when (new.estado in ('enviado', 'confirmado')) execute function public.trg_wa_pago();

-- Todos los días a las 13:00 UTC (9:00 a. m. en RD). Si pg_cron no está disponible, la migración sigue y se avisa.
do $$
begin
  create extension if not exists pg_cron;
  perform cron.schedule('avisos-vispera', '0 13 * * *', 'select public.encolar_avisos_vispera()');
exception when others then
  raise notice 'pg_cron no está disponible (%): programar encolar_avisos_vispera() desde el servidor', sqlerrm;
end $$;

-- =====================================================================
-- 6. Permisos
-- =====================================================================
-- Piezas internas y encolado: nadie desde fuera (corren con los permisos del dueño).
revoke all on function
  public.wa_numero_publico(), public.wa_tope(), public.wa_tope_destino(), public.wa_comprobar(uuid, text), public.wa_gratis_hasta(), public.wa_san_con_avisos(uuid, date), public.wa_destino(uuid),
  public.wa_hash(text), public.wa_enmascarar_texto(text), public.wa_encolar(uuid, uuid, text, jsonb, text, date),
  public.wa_desvincular(uuid, text), public.encolar_avisos_vispera(date), public.trg_wa_pago()
  from public, anon, authenticated, service_role;

-- La app: solo con sesión.
revoke all on function public.wa_pedir_codigo(), public.wa_estado(), public.wa_quitar() from public, anon, authenticated, service_role;
grant execute on function public.wa_pedir_codigo(), public.wa_estado(), public.wa_quitar() to authenticated;

-- El servicio: su rol propio y la llave de servicio.
revoke all on function
  public.wa_recibir(text, text, text), public.wa_tomar(integer), public.wa_resultado(bigint, boolean, text, text),
  public.wa_entrega(text, text, text), public.wa_plantilla(text, text)
  from public, anon, authenticated, service_role;
grant execute on function
  public.wa_recibir(text, text, text), public.wa_tomar(integer), public.wa_resultado(bigint, boolean, text, text),
  public.wa_entrega(text, text, text), public.wa_plantilla(text, text)
  to avisos_worker, service_role;
