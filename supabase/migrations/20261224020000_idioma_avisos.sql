-- 0.45.1 · Avisos, respuestas del chat y correo en el idioma de cada persona (es, en, fr). Lo que falte sale en español.
-- Diseño: docs/superpowers/specs/2026-12-24-idiomas-etapas-2-y-3.md (parte «Base»).
--  · Estado de plantilla por idioma (wa_plantilla_idioma) y reparto con idioma (wa_tomar_idioma). wa_tomar no cambia.
--  · wa_recibir y wa_numero_compartido contestan en el idioma de la persona y entienden YES/OUI, STOP/ARRET, VALIDATE/VALIDER y NON.
--  · personas.idioma se copia a los metadatos de la cuenta (para los correos) y nace de ellos al crearla.
--  · El aviso de cambios del san ya no manda el código «a_medida».

-- =====================================================================
-- 1. Piezas internas (nadie las llama desde fuera)
-- =====================================================================
-- La fecha que va en `datos`, escrita para la plantilla en inglés o francés (sin depender de lc_time).
create function public.wa_fecha_en(p_fecha date, p_idioma text) returns text language sql immutable security definer set search_path = '' as $$
  select case p_idioma
    when 'en' then (array['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])[extract(isodow from p_fecha)::int] || ' '
      || (array['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'])[extract(month from p_fecha)::int] || ' '
      || extract(day from p_fecha)::int
    when 'fr' then (array['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'])[extract(isodow from p_fecha)::int] || ' '
      || extract(day from p_fecha)::int || ' '
      || (array['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'])[extract(month from p_fecha)::int]
    else public.dia_corto(p_fecha) end;
$$;

-- El idioma de una persona; español si no se sabe.
create function public.wa_idioma(p_persona uuid) returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select pe.idioma from public.personas pe where pe.id = p_persona), 'es');
$$;

-- El idioma de quien escribe: el de la dueña del código que espera su respuesta o, si no hay, el de la cuenta conectada.
-- Si esperan varias con idiomas distintos, o no se sabe quién es, español.
create function public.wa_idioma_remitente(p_tel text, p_usr text) returns text language plpgsql stable security definer set search_path = '' as $$
declare v_arr text[];
begin
  select array_agg(distinct public.wa_idioma(c.persona_id)) into v_arr from public.wa_codigos c
   where ((p_tel is not null and c.confirma_tel = p_tel) or (p_usr is not null and c.confirma_usuario = p_usr))
     and c.confirma_vence > now() and c.vence > now();
  if v_arr is null then return public.wa_idioma(public.wa_conectada(p_tel, p_usr)); end if;
  if cardinality(v_arr) = 1 then return v_arr[1]; end if;
  return 'es';
end $$;

-- Lo que contesta el chat. {0} es el nombre, la cuenta o los 4 últimos dígitos.
create function public.wa_texto(p_clave text, p_idioma text) returns text language sql immutable security definer set search_path = '' as $$
  select case p_clave
    when 'codigo_invalido' then case p_idioma
      when 'en' then 'That code is not valid or has expired. Open MiSan and get a new one.'
      when 'fr' then 'Ce code n’est pas valide ou a expiré. Ouvrez MiSan et demandez-en un nouveau.'
      else 'Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo.' end
    when 'baja' then case p_idioma
      when 'en' then 'Done. MiSan won’t message you here anymore. You can turn this back on in the app anytime.'
      when 'fr' then 'C’est fait. MiSan ne vous écrit plus ici. Vous pouvez réactiver les messages dans l’appli quand vous voulez.'
      else 'Listo. MiSan ya no te escribe por aquí. Puedes volver a activarlo en la app cuando quieras.' end
    when 'cancelado' then case p_idioma
      when 'en' then 'Got it. Nothing was connected.'
      when 'fr' then 'Compris. Rien n’a été connecté.'
      else 'Entendido. No conectamos nada.' end
    when 'esta_cuenta' then case p_idioma
      when 'en' then 'this user'
      when 'fr' then 'cette personne'
      else 'esta cuenta' end
    when 'conectar' then case p_idioma
      when 'en' then 'Connect this WhatsApp to the MiSan account of {0}? Tap the button to share your number and connect. If you don’t see the button, reply YES. If you didn’t get this code in the app, reply NO.'
      when 'fr' then 'Connecter ce WhatsApp au compte MiSan de {0} ? Touchez le bouton pour partager votre numéro et vous connecter. Si vous ne voyez pas le bouton, répondez OUI. Si ce n’est pas vous qui avez demandé ce code dans l’appli, répondez NON.'
      else '¿Conectar este WhatsApp con la cuenta de MiSan de {0}? Toca el botón para compartir tu número y conectar. Si no ves el botón, responde SÍ. Si tú no sacaste este código en la app, responde NO.' end
    when 'listo' then case p_idioma
      when 'en' then 'Done{0}. From now on, MiSan will notify you here'
      when 'fr' then 'C’est fait{0}. Désormais, MiSan vous prévient ici'
      else 'Listo{0}. Desde ahora MiSan te avisa por aquí' end
    when 'para_dejar' then case p_idioma
      when 'en' then '. To stop getting notifications, send STOP.'
      when 'fr' then '. Pour ne plus recevoir de notifications, écrivez ARRET.'
      else '. Para dejar de recibir avisos escribe BAJA.' end
    when 'y_validado' then case p_idioma
      when 'en' then ' and your mobile number ending in {0} is now verified. To stop getting notifications, send STOP.'
      when 'fr' then ' et votre portable se terminant par {0} est validé. Pour ne plus recevoir de notifications, écrivez ARRET.'
      else ' y tu celular terminado en {0} quedó validado. Para dejar de recibir avisos escribe BAJA.' end
    when 'ojo_otro_numero' then case p_idioma
      when 'en' then '. Note: this WhatsApp uses a different number from the one in your Profile; fix it in Profile → Mobile. To stop getting notifications, send STOP.'
      when 'fr' then '. Attention : ce WhatsApp a un autre numéro que celui de votre Profil ; corrigez-le dans Profil → Portable. Pour ne plus recevoir de notifications, écrivez ARRET.'
      else '. Ojo: este WhatsApp es de otro número que el de tu Perfil; corrígelo en Perfil → Celular. Para dejar de recibir avisos escribe BAJA.' end
    when 'ya_validado' then case p_idioma
      when 'en' then 'Your mobile number is already verified.'
      when 'fr' then 'Votre portable est déjà validé.'
      else 'Tu celular ya está validado.' end
    when 'pedir_numero' then case p_idioma
      when 'en' then 'Tap the button and share your number to verify your mobile number on MiSan.'
      when 'fr' then 'Touchez le bouton et partagez votre numéro pour valider votre portable sur MiSan.'
      else 'Toca el botón y comparte tu número para validar tu celular en MiSan.' end
    when 'numero_validado' then case p_idioma
      when 'en' then 'Verified. Your mobile number ending in {0} is now confirmed on MiSan.'
      when 'fr' then 'Validé. Votre portable se terminant par {0} est confirmé sur MiSan.'
      else 'Validado. Tu celular terminado en {0} quedó confirmado en MiSan.' end
    when 'numero_distinto' then case p_idioma
      when 'en' then 'This WhatsApp uses a different number from the one in your Profile. Fix it in Profile → Mobile and send VALIDATE.'
      when 'fr' then 'Ce WhatsApp a un autre numéro que celui de votre Profil. Corrigez-le dans Profil → Portable et écrivez VALIDER.'
      else 'Este WhatsApp es de otro número que el de tu Perfil. Corrígelo en Perfil → Celular y escribe VALIDAR.' end
  end;
$$;

-- =====================================================================
-- 2. Plantillas por idioma y reparto de la cola
-- =====================================================================
create function public.wa_plantilla_idioma(p_nombre text, p_idioma text, p_estado text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_est text := lower(btrim(coalesce(p_estado, '')));
begin
  if p_idioma = 'es' then perform public.wa_plantilla(p_nombre, p_estado); return; end if;
  -- igual que wa_plantilla: lo que no es nuestro (o un idioma o estado raro) se ignora sin error
  if p_idioma is null or p_idioma not in ('en', 'fr') or p_nombre is null
     or p_nombre not in ('recordatorio_pago', 'te_toca_cobrar', 'pago_confirmado', 'pago_avisado', 'pago_avisado_org') or v_est !~ '^[a-z_]{3,30}$' then
    return;
  end if;
  insert into public.avisos_config (clave, valor) values ('wa_plantilla_' || p_nombre || '_' || p_idioma, v_est)
  on conflict (clave) do update set valor = excluded.valor;
end $$;

-- La fecha del aviso, para escribirla en el idioma que toque. Lo encolado antes queda nulo y sale en español.
alter table public.mensajes add column fecha date;

-- La lógica de siempre (pausa, vencidos, reintentos, topes y bloqueo), una sola vez para las dos funciones.
create function public.wa_repartir(p_max integer, p_con_idioma boolean)
returns table (id bigint, destino text, plantilla text, datos jsonb, intentos smallint, idioma text)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_max integer := least(greatest(coalesce(p_max, 20), 1), 100);
  v_hoy date := public.hoy_rd();
  v_usados integer; v_cupo integer;
begin
  -- nada vencido sale jamás («mañana te toca pagar» al día siguiente): pasadas 18 horas queda omitido, haya pausa o no
  update public.mensajes m set estado = 'omitido', error = 'vencido'
   where m.canal = 'whatsapp' and m.estado = 'pendiente' and m.creado < now() - interval '18 hours'
     and (m.tomado_en is null or m.tomado_en < now() - interval '5 minutes');
  -- pausa general: no se entrega ni se marca nada (la víspera y los disparadores siguen encolando)
  if public.wa_pausado() then return; end if;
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
       for update skip locked),
    u as (
      update public.mensajes m set tomado_en = now(), intentos = m.intentos + 1
        from c where m.id = c.id
      returning m.id, m.destino, m.plantilla, m.datos, m.intentos, m.persona_id, m.fecha)
    select u.id, u.destino, u.plantilla,
           case when i.idioma <> 'es' and u.datos ? 'fecha'
                then jsonb_set(u.datos, '{fecha}', to_jsonb(public.wa_fecha_en(u.fecha, i.idioma))) else u.datos end,
           u.intentos, i.idioma
      from u
     cross join lateral (
       -- el de la persona, solo con la plantilla aprobada en ese idioma (y, si lleva fecha, sabiendo cuál es)
       select case when p_con_idioma and public.wa_idioma(u.persona_id) <> 'es'
                    and (u.fecha is not null or not coalesce(u.datos ? 'fecha', false))
                    and exists (select 1 from public.avisos_config a
                                 where a.clave = 'wa_plantilla_' || u.plantilla || '_' || public.wa_idioma(u.persona_id) and a.valor = 'approved')
              then public.wa_idioma(u.persona_id) else 'es' end as idioma) i
     order by u.id;
end $$;

create or replace function public.wa_tomar(p_max integer default 20) returns table (id bigint, destino text, plantilla text, datos jsonb, intentos smallint)
language sql security definer set search_path = '' as $$
  select t.id, t.destino, t.plantilla, t.datos, t.intentos from public.wa_repartir(p_max, false) t;
$$;

create function public.wa_tomar_idioma(p_max integer default 20)
returns table (id bigint, destino text, plantilla text, datos jsonb, intentos smallint, idioma text)
language sql security definer set search_path = '' as $$
  select * from public.wa_repartir(p_max, true);
$$;

-- copia de 20261223030000_moneda.sql: además guarda la fecha del aviso
create or replace function public.encolar_avisos_vispera(p_hoy date default (now() at time zone 'America/Santo_Domingo')::date) returns integer
language plpgsql security definer set search_path = '' as $$
declare r record; v_n integer := 0; v_manana date; v_clave text;
begin
  if p_hoy is null then raise exception 'dato_invalido'; end if;
  v_manana := p_hoy + 1;
  -- limpieza de lo que ya no sirve
  delete from public.wa_codigos where vence < now();
  delete from public.wa_entrantes where recibido < now() - interval '10 days';

  for r in
    select s.id as san_id, s.nombre as san, s.moneda, f.fecha, m.persona_id, (e.debe - a.pagado - b.cubierto)::integer as falta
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
    v_clave := 'recordatorio_pago:' || r.persona_id || ':' || r.san_id || ':' || to_char(r.fecha, 'YYYY-MM-DD');
    if public.wa_encolar(r.persona_id, r.san_id, 'recordatorio_pago',
         jsonb_build_object('fecha', public.dia_corto(r.fecha), 'monto', public.dinero(r.falta, r.moneda), 'san', r.san),
         v_clave, p_hoy) then
      update public.mensajes set fecha = r.fecha where clave = v_clave;
      v_n := v_n + 1;
    end if;
  end loop;

  for r in
    select s.id as san_id, s.nombre as san, s.moneda, f.fecha, m.persona_id, e.neto
      from public.fechas f
      join public.sanes s on s.id = f.san_id and s.estado = 'activo'
      join public.estado_cuotas e on e.fecha_id = f.id
      join public.miembros m on m.id = e.miembro_id and m.persona_id is not null and not m.sin_app
     where f.fecha = v_manana and e.neto > 0
       and coalesce((select aj.dia_antes from public.ajustes_avisos aj where aj.persona_id = m.persona_id), true)
     order by s.id, m.persona_id
  loop
    v_clave := 'te_toca_cobrar:' || r.persona_id || ':' || r.san_id || ':' || to_char(r.fecha, 'YYYY-MM-DD');
    if public.wa_encolar(r.persona_id, r.san_id, 'te_toca_cobrar',
         jsonb_build_object('fecha', public.dia_corto(r.fecha), 'monto', public.dinero(r.neto, r.moneda), 'san', r.san),
         v_clave, p_hoy) then
      update public.mensajes set fecha = r.fecha where clave = v_clave;
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end $$;

-- =====================================================================
-- 3. Respuestas del chat en el idioma de la persona
-- =====================================================================
-- copia de 20261218020000_wa_validar_celular.sql
create or replace function public.wa_recibir(p_wa text, p_texto text, p_mensaje_id text, p_usuario text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_id text := left(btrim(coalesce(p_mensaje_id, '')), 200);
  v_tel text; v_usr text; v_txt text; v_norm text; v_w text; v_cand text; v_persona uuid; v_nombre text; v_n integer;
  v_nom text; v_cor text; v_quien text; v_estado text;
  v_idi text; v_duena uuid;
  c_nada constant jsonb := jsonb_build_object('accion', 'nada', 'responder', null);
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
  v_norm := translate(upper(v_txt), 'ÁÉÍÓÚÜÀÂÄÈÊËÎÏÔÖÙÛ', 'AEIOUUAAAEEEIIOOUU');
  -- mensaje entero sin mayúsculas, acentos, espacios sobrantes ni puntuación en los extremos
  v_w := btrim(regexp_replace(regexp_replace(regexp_replace(v_norm, '[[:space:]]+', ' ', 'g'), '^[[:space:][:punct:]¿¡]+', ''), '[[:space:][:punct:]¿¡]+$', ''));

  -- BAJA y sus sinónimos. Da de baja a toda cuenta conectada a este WhatsApp, por su teléfono validado o por su BSUID.
  if v_w in ('BAJA', 'STOP', 'PARAR', 'ALTO', 'CANCELAR', 'SALIR', 'NO MAS', 'ARRET') then
    v_n := 0;
    for v_persona in
      select pp.persona_id from public.personas_privado pp
       where pp.wa_permiso_en is not null
         and ((v_tel is not null and pp.telefono = v_tel and pp.telefono_validado_en is not null)
              or (v_usr is not null and pp.wa_usuario = v_usr))
       order by pp.persona_id
    loop
      if v_n = 0 then v_idi := public.wa_idioma(v_persona); end if;
      perform public.wa_desvincular(v_persona, 'baja');
      v_n := v_n + 1;
    end loop;
    if v_n = 0 then return c_nada; end if;
    update public.wa_entrantes set accion = 'baja' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'baja', 'responder', public.wa_texto('baja', v_idi));
  end if;

  -- SÍ: confirma la espera de ESTE remitente (si hay exactamente una). Respaldo del botón.
  if v_w in ('SI', 'YES', 'OUI') then
    v_idi := public.wa_idioma_remitente(v_tel, v_usr);
    select c.o_estado, c.o_persona into v_estado, v_persona from public.wa_confirmar(v_tel, v_usr) c;
    if v_estado = 'sin_espera' then return c_nada; end if;
    if v_estado <> 'vinculado' then
      update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
      return jsonb_build_object('accion', 'codigo_invalido', 'responder', public.wa_texto('codigo_invalido', v_idi));
    end if;
    v_idi := public.wa_idioma(v_persona);
    select nullif(btrim(pe.nombre), '') into v_nombre from public.personas pe where pe.id = v_persona;
    update public.wa_entrantes set accion = 'vinculado' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'vinculado',
      'responder', replace(public.wa_texto('listo', v_idi), '{0}', case when v_nombre is null then '' else ', ' || v_nombre end) || public.wa_texto('para_dejar', v_idi));
  end if;

  -- NO: borra el código entero de la espera de este remitente
  if v_w in ('NO', 'NON') then
    v_idi := public.wa_idioma_remitente(v_tel, v_usr);
    delete from public.wa_codigos c
     where ((v_tel is not null and c.confirma_tel = v_tel) or (v_usr is not null and c.confirma_usuario = v_usr))
       and c.confirma_vence > now() and c.vence > now();
    get diagnostics v_n = row_count;
    if v_n = 0 then return c_nada; end if;
    update public.wa_entrantes set accion = 'cancelado' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'cancelado', 'responder', public.wa_texto('cancelado', v_idi));
  end if;

  -- Código: el texto de wa.me trae «Mi código es XXXXXX», pero sirve cualquier texto que traiga un código vigente.
  v_persona := null;
  for v_cand in
    select m[1] from regexp_matches(v_norm, '\m([ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6})\M', 'g') m limit 10
  loop
    select c.persona_id into v_persona from public.wa_codigos c where c.codigo_hash = public.wa_hash(v_cand) and c.vence > now();
    if v_persona is null then continue; end if;
    v_duena := v_persona;
    if v_tel is not null then
      if not public.wa_comprobar(v_persona, v_tel) then continue; end if;
      if v_usr is not null and not public.wa_usuario_libre(v_persona, v_usr) then continue; end if;
    elsif not public.wa_usuario_libre(v_persona, v_usr) then
      continue;
    end if;

    update public.wa_codigos set confirma_tel = v_tel, confirma_usuario = v_usr, confirma_vence = least(now() + interval '10 minutes', vence)
     where persona_id = v_persona;
    v_idi := public.wa_idioma(v_persona);
    select nullif(btrim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), ''), public.admin_enmascarar(coalesce(nullif(pp.correo, ''), u.email))
      into v_nom, v_cor
      from public.personas pe left join public.personas_privado pp on pp.persona_id = pe.id left join auth.users u on u.id = pe.id
     where pe.id = v_persona;
    v_quien := case when v_nom is not null and v_cor is not null then v_nom || ' (' || v_cor || ')'
                    else coalesce(v_nom, v_cor, public.wa_texto('esta_cuenta', v_idi)) end;
    update public.wa_entrantes set accion = 'por_confirmar' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'por_confirmar',
      'responder', replace(public.wa_texto('conectar', v_idi), '{0}', v_quien),
      'boton_numero', true);
  end loop;

  -- «validar» (cualquier frase que lo contenga) de un WhatsApp ya conectado: el botón para compartir su número.
  if v_norm like '%VALIDAR%' or v_norm like '%VALIDATE%' or v_norm like '%VALIDER%' then
    v_persona := public.wa_conectada(v_tel, v_usr);
    if v_persona is not null then
      v_idi := public.wa_idioma(v_persona);
      if exists (select 1 from public.personas_privado pp where pp.persona_id = v_persona
                  and pp.telefono is not null and pp.telefono_validado_en is not null) then
        update public.wa_entrantes set accion = 'ya_validado' where mensaje_id = v_id;
        return jsonb_build_object('accion', 'ya_validado', 'responder', public.wa_texto('ya_validado', v_idi));
      end if;
      update public.wa_entrantes set accion = 'pedir_numero' where mensaje_id = v_id;
      return jsonb_build_object('accion', 'pedir_numero',
        'responder', public.wa_texto('pedir_numero', v_idi), 'boton_numero', true);
    end if;
  end if;

  -- ¿Parecía un intento de código? Si dice «código» o es solo un código, se contesta; un saludo cualquiera no.
  if v_norm like '%CODIGO%' or v_norm ~ '^[[:space:]]*[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}[[:space:]]*$' then
    update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
    v_idi := case when v_duena is not null then public.wa_idioma(v_duena) else public.wa_idioma_remitente(v_tel, v_usr) end;
    return jsonb_build_object('accion', 'codigo_invalido', 'responder', public.wa_texto('codigo_invalido', v_idi));
  end if;
  return c_nada;
end $$;

-- copia de 20261218020000_wa_validar_celular.sql
create or replace function public.wa_numero_compartido(p_wa text, p_usuario text, p_telefono text, p_mensaje_id text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_id text := left(btrim(coalesce(p_mensaje_id, '')), 200);
  v_tel text; v_usr text; v_comp text; v_estado text; v_persona uuid; v_nombre text; v_valido text; v_n integer; v_listo text; v_idi text;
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

  v_idi := public.wa_idioma_remitente(v_tel, v_usr);

  -- 1. Espera viva: el toque del botón confirma la conexión (como el «SÍ»)
  select c.o_estado, c.o_persona into v_estado, v_persona from public.wa_confirmar(v_tel, v_usr) c;
  if v_estado = 'invalido' then
    update public.wa_entrantes set accion = 'codigo_invalido' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'codigo_invalido', 'responder', public.wa_texto('codigo_invalido', v_idi));
  end if;
  if v_estado = 'vinculado' then
    select nullif(btrim(pe.nombre), '') into v_nombre from public.personas pe where pe.id = v_persona;
    v_idi := public.wa_idioma(v_persona);
    v_listo := replace(public.wa_texto('listo', v_idi), '{0}', case when v_nombre is null then '' else ', ' || v_nombre end);
    v_valido := public.wa_validar_compartido(v_persona, v_comp, v_tel);
    v_valido := public.wa_celular_real(v_persona, coalesce(v_tel, v_valido));
    update public.wa_entrantes set accion = 'vinculado' where mensaje_id = v_id;
    if v_valido is not null then
      return jsonb_build_object('accion', 'vinculado',
        'responder', v_listo || replace(public.wa_texto('y_validado', v_idi), '{0}', right(v_valido, 4)));
    end if;
    return jsonb_build_object('accion', 'vinculado',
      'responder', v_listo || public.wa_texto('ojo_otro_numero', v_idi));
  end if;

  -- 2. Ya conectado
  v_persona := public.wa_conectada(v_tel, v_usr);
  if v_persona is null then return c_nada; end if;   -- 3. desconocido
  v_idi := public.wa_idioma(v_persona);
  v_valido := public.wa_validar_compartido(v_persona, v_comp, v_tel);
  v_valido := public.wa_celular_real(v_persona, coalesce(v_tel, v_valido));
  if v_valido is not null then
    update public.wa_entrantes set accion = 'numero_validado' where mensaje_id = v_id;
    return jsonb_build_object('accion', 'numero_validado',
      'responder', replace(public.wa_texto('numero_validado', v_idi), '{0}', right(v_valido, 4)));
  end if;
  update public.wa_entrantes set accion = 'numero_distinto' where mensaje_id = v_id;
  return jsonb_build_object('accion', 'numero_distinto',
    'responder', public.wa_texto('numero_distinto', v_idi));
end $$;

-- =====================================================================
-- 4. El idioma, también en los metadatos de la cuenta (lo usan los correos)
-- =====================================================================
-- copia de 20261206100000_celulares_del_mundo.sql
create or replace function public.nueva_persona()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_tel text;
begin
  v_tel := public.normalizar_telefono_cuenta(new.phone);
  insert into public.personas (id, nombre, apellido, idioma)
  values (new.id, left(coalesce(new.raw_user_meta_data ->> 'nombre', ''), 60),
          left(coalesce(new.raw_user_meta_data ->> 'apellido', ''), 60),
          -- cualquier otra cosa en el metadato: español (la cuenta se crea igual)
          case when new.raw_user_meta_data ->> 'idioma' in ('en', 'fr') then new.raw_user_meta_data ->> 'idioma' else 'es' end);
  insert into public.personas_privado (persona_id, telefono, correo)
  values (new.id, v_tel, new.email);
  insert into public.ajustes_avisos (persona_id) values (new.id);
  -- Solo un teléfono confirmado por la cuenta cuenta como «ese número».
  if v_tel is not null and new.phone_confirmed_at is not null then
    perform public.fijar_telefono_validado(new.id, v_tel);
  end if;
  return new;
end;
$function$;

-- Sin bucle: en auth.users no hay disparador que mire los metadatos al cambiarlos.
create function public.copiar_idioma_cuenta() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  begin
    update auth.users u
       set raw_user_meta_data = coalesce(u.raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('idioma', new.idioma)
     where u.id = new.id and u.raw_user_meta_data ->> 'idioma' is distinct from new.idioma;
  exception when others then
    raise warning 'idioma: no se pudo copiar a la cuenta (%)', sqlstate;
  end;
  return null;
end $$;
create trigger personas_copiar_idioma after update of idioma on public.personas
  for each row when (old.idioma is distinct from new.idioma) execute function public.copiar_idioma_cuenta();

-- Puesta al día de quien ya eligió inglés o francés.
update auth.users u
   set raw_user_meta_data = coalesce(u.raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('idioma', pe.idioma)
  from public.personas pe
 where pe.id = u.id and pe.idioma in ('en', 'fr') and u.raw_user_meta_data ->> 'idioma' is distinct from pe.idioma;

-- =====================================================================
-- 5. El aviso de cambios del san no manda el código «a_medida»
-- =====================================================================
-- copia de 20261223030000_moneda.sql
create or replace function public.editar_san(p_san uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_yo uuid := public.quien();
  s public.sanes;
  n public.sanes;  -- cómo queda
  v_tope numeric;  -- sin el redondeo de la columna, como en crear_san
  v_ocupados numeric;
  v_max numeric;
  v_personas integer;
  v_nums numeric[];
  v_mueve boolean;
  v_hay boolean;
  v_viejas date[];
  v_nuevas date[];
  v_frases text[] := '{}';
  v_texto text;
  v_avisados integer := 0;
  r record;
begin
  -- primero quién llama; solo entonces se bloquea la fila
  if not public.es_organizadora(p_san) then raise exception 'Solo quien organiza cambia el san'; end if;
  select * into s from public.sanes where id = p_san for update;
  if not found then raise exception 'Solo quien organiza cambia el san'; end if;
  if s.estado <> 'formando' then raise exception 'El san ya empezó.'; end if;
  if p is null or p in ('{}'::jsonb, 'null'::jsonb) then raise exception 'No hay nada que cambiar.'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'Revisa los datos del san'; end if;
  if p - array['nombre', 'cuota', 'frecuencia', 'dias', 'primer_pago', 'cupo', 'numeros_por_fecha', 'tope_por_persona',
               'tope_personas', 'ganancia_pct', 'pago_via', 'pide_fecha', 'moneda'] <> '{}'::jsonb then
    raise exception 'Eso no se puede cambiar en un san ya creado.';
  end if;
  perform 1 from public.miembros m where m.san_id = p_san order by m.id for update;
  if p - 'nombre' <> '{}'::jsonb
     and exists (select 1 from public.cobros c join public.fechas f on f.id = c.fecha_id where f.san_id = p_san) then
    raise exception 'Ya se repartieron las fechas: solo puedes cambiar el nombre.';
  end if;

  n := s;
  v_tope := s.tope_por_persona;
  begin
    if p ? 'nombre' then n.nombre := trim(p ->> 'nombre'); end if;
    if p ? 'cuota' then n.cuota := (p ->> 'cuota')::integer; end if;
    if p ? 'moneda' then n.moneda := p ->> 'moneda'; end if;
    if p ? 'frecuencia' then n.frecuencia := (p ->> 'frecuencia')::public.frecuencia_san; end if;
    if p ? 'dias' then n.dias := array(select x::smallint from jsonb_array_elements_text(p -> 'dias') x); end if;
    if p ? 'primer_pago' then n.primer_pago := (p ->> 'primer_pago')::date; end if;
    if p ? 'cupo' then n.cupo := (p ->> 'cupo')::integer; end if;
    if p ? 'numeros_por_fecha' then n.numeros_por_fecha := coalesce((p ->> 'numeros_por_fecha')::integer, 1); end if;
    if p ? 'tope_por_persona' then v_tope := (p ->> 'tope_por_persona')::numeric; end if;
    if p ? 'tope_personas' then n.tope_personas := (p ->> 'tope_personas')::integer; end if;
    if p ? 'ganancia_pct' then n.ganancia_pct := coalesce((p ->> 'ganancia_pct')::smallint, 0); end if;
    if p ? 'pago_via' then n.pago_via := coalesce((p ->> 'pago_via')::public.via_pago, 'directo'); end if;
    if p ? 'pide_fecha' then
      n.pide_fecha := coalesce((p ->> 'pide_fecha')::boolean, false) and s.modalidad = 'por_numeros' and s.orden = 'sorteo_app';
    end if;
  exception when others then
    raise exception 'Revisa los datos del san';
  end;

  -- solo el nombre: lo demás ni se mira (el san puede tener ya sus fechas)
  if p - 'nombre' = '{}'::jsonb then
    if n.nombre is null or char_length(n.nombre) not between 1 and 60 then
      raise exception 'Ponle un nombre al san (hasta 60 letras)';
    end if;
    update public.sanes set nombre = n.nombre where id = p_san;
    return jsonb_build_object('avisados', 0);
  end if;

  -- pasar a fechas a la medida pediría las fechas y el orden a mano: eso no se edita
  if n.frecuencia = 'a_medida' and s.frecuencia <> 'a_medida' then
    raise exception 'Eso no se puede cambiar en un san ya creado.';
  end if;
  -- los días de antes significan otra cosa con otra frecuencia (el 3 del mes no es el miércoles)
  if n.frecuencia <> s.frecuencia and not p ? 'dias' then raise exception 'Faltan los días de pago'; end if;
  if n.frecuencia = 'a_medida' and (n.dias is distinct from s.dias or n.primer_pago is distinct from s.primer_pago) then
    raise exception 'Este san tiene las fechas a la medida: se ponen a mano.';
  end if;

  perform public.revisar_san(n.nombre, n.modalidad, n.frecuencia, n.dias, n.cuota, n.cupo, n.numeros_por_fecha, v_tope, n.medios,
                             n.orden, n.primer_pago, n.tope_personas, n.ganancia_pct, p_moneda => n.moneda);
  n.tope_por_persona := v_tope;
  if n.frecuencia = 'a_medida' and n.cupo / n.numeros_por_fecha <> s.cupo / s.numeros_por_fecha then
    raise exception 'Con % números y % por fecha hacen falta % fechas.', n.cupo, n.numeros_por_fecha, n.cupo / n.numeros_por_fecha;
  end if;

  -- contra lo que ya hay en el san
  select coalesce(sum(m.numeros), 0), max(m.numeros), count(*), coalesce(array_agg(m.numeros), '{}')
    into v_ocupados, v_max, v_personas, v_nums
    from public.miembros m where m.san_id = p_san and m.estado in ('invitado', 'activo');
  if n.cupo <> s.cupo and v_ocupados > n.cupo then
    if s.modalidad = 'igual' then
      raise exception 'Ya son % personas: el san no puede tener menos.', public.num_txt(ceil(v_ocupados));
    end if;
    raise exception 'Ya hay % números tomados: el san no puede tener menos.', public.num_txt(v_ocupados);
  end if;
  if n.tope_por_persona is distinct from s.tope_por_persona and v_max > n.tope_por_persona then
    raise exception 'Alguien ya lleva % %: el máximo no puede ser menor.', public.num_txt(v_max),
      case when v_max <= 1 then 'número' else 'números' end;
  end if;
  if n.tope_personas is distinct from s.tope_personas and v_personas > n.tope_personas then
    raise exception 'Ya hay % personas: el tope no puede ser menor', v_personas;
  end if;
  if s.orden = 'sorteo_app' and (n.cupo <> s.cupo or n.numeros_por_fecha <> s.numeros_por_fecha)
     and not public.cabe(v_nums, array_fill(n.numeros_por_fecha::numeric, array[n.cupo / n.numeros_por_fecha])) then
    raise exception 'Con esos cambios el san ya no cuadra con los números que ya tomaron.';
  end if;

  v_mueve := n.frecuencia <> s.frecuencia or n.dias <> s.dias or n.primer_pago <> s.primer_pago
             or n.cupo <> s.cupo or n.numeros_por_fecha <> s.numeros_por_fecha;
  if v_mueve and n.frecuencia <> 'a_medida' then
    -- la preferencia se guarda como el n de la fecha: sigue al día que la persona pidió; si ese día ya no está, se borra
    if exists (select 1 from public.miembros m where m.san_id = p_san and m.fecha_pref is not null) then
      select array_agg(f.fecha order by f.n) into v_viejas from public.fechas f where f.san_id = p_san;
      if v_viejas is null and s.frecuencia <> 'a_medida' then
        v_viejas := public.calcular_fechas(s.primer_pago, s.frecuencia, s.dias, s.cupo / s.numeros_por_fecha);
      end if;
      v_nuevas := public.calcular_fechas(n.primer_pago, n.frecuencia, n.dias, n.cupo / n.numeros_por_fecha);
      update public.miembros m
         set fecha_pref = (select t.i::smallint from unnest(v_nuevas) with ordinality as t(d, i)
                            where t.d = v_viejas[m.fecha_pref] order by t.i limit 1)
       where m.san_id = p_san and m.fecha_pref is not null;
    end if;
  end if;
  v_hay := exists (select 1 from public.fechas f where f.san_id = p_san)
        or exists (select 1 from public.sorteos o where o.san_id = p_san);
  if v_mueve and v_hay then
    -- fechas guardadas sin nadie en ellas: ya no valen y se calculan de nuevo (las de a la medida se quedan)
    if n.frecuencia <> 'a_medida' then delete from public.fechas where san_id = p_san; end if;
    -- como en cambiar_cupo: un sorteo hecho con otro cupo deja de valer y queda anotado
    if n.cupo <> s.cupo then
      insert into public.movimientos_sorteo (san_id, miembro_id, tipo, nombre, detalle, por)
      values (p_san, null, 'cupo', null, jsonb_build_object('de', s.cupo, 'a', n.cupo), v_yo);
      n.cupo_cambiado := clock_timestamp();
    end if;
  end if;

  update public.sanes set nombre = n.nombre, cuota = n.cuota, moneda = n.moneda, frecuencia = n.frecuencia, dias = n.dias, primer_pago = n.primer_pago,
         cupo = n.cupo, numeros_por_fecha = n.numeros_por_fecha, tope_por_persona = n.tope_por_persona,
         tope_personas = n.tope_personas, ganancia_pct = n.ganancia_pct, pago_via = n.pago_via, pide_fecha = n.pide_fecha,
         cupo_cambiado = n.cupo_cambiado
   where id = p_san;

  -- un solo aviso a cada quien, con todo lo que le importa
  if n.moneda <> s.moneda then
    v_frases := v_frases || format('ahora es en %s', public.moneda_palabra(n.moneda));
  end if;
  if n.cuota <> s.cuota or n.moneda <> s.moneda then
    v_frases := v_frases || format('la cuota pasó de %s a %s', public.dinero(s.cuota, s.moneda), public.dinero(n.cuota, n.moneda));
  end if;
  if n.frecuencia <> s.frecuencia then
    v_frases := v_frases || format('ahora se paga %s', case when n.frecuencia = 'a_medida' then 'en fechas a la medida' else n.frecuencia::text end);
  elsif (select array_agg(x order by x) from unnest(n.dias) x) <> (select array_agg(x order by x) from unnest(s.dias) x) then
    v_frases := v_frases || 'cambió el día de pago'::text;
  end if;
  if n.primer_pago <> s.primer_pago then
    v_frases := v_frases || format('el primer pago es el %s', public.dia_largo(n.primer_pago));
  end if;
  if n.cupo <> s.cupo then
    v_frases := v_frases || format('ahora son %s %s', n.cupo, case when s.modalidad = 'igual' then 'personas' else 'números' end);
  end if;
  if n.cupo / n.numeros_por_fecha <> s.cupo / s.numeros_por_fecha then
    v_frases := v_frases || format('ahora dura %s %s', n.cupo / n.numeros_por_fecha,
                                   case when n.cupo = n.numeros_por_fecha then 'fecha' else 'fechas' end);
  end if;
  if n.ganancia_pct <> s.ganancia_pct then
    v_frases := v_frases || case when n.ganancia_pct = 0 then 'ya no hay comisión'
                                 else format('la comisión pasó a %s %%', n.ganancia_pct) end;
  end if;
  if n.pago_via <> s.pago_via then
    v_frases := v_frases || case when n.pago_via = 'organizadora' then 'ahora se le paga a quien organiza'::text
                                 else 'ahora cada quien le paga directo a quien cobra' end;
  end if;
  if cardinality(v_frases) > 0 then
    v_texto := format('%s cambió %s: %s. Si no estás de acuerdo, puedes salir del san.',
                      public.quien_corto(v_yo), n.nombre, array_to_string(v_frases, '; '));
    for r in select distinct m.persona_id from public.miembros m
              where m.san_id = p_san and m.persona_id is not null and m.persona_id <> v_yo and m.estado in ('invitado', 'activo') loop
      perform public.aviso(r.persona_id, 'san_cambiado', v_texto, jsonb_build_object('san_id', p_san));
      v_avisados := v_avisados + 1;
    end loop;
  end if;
  return jsonb_build_object('avisados', v_avisados);
end;
$$;

-- =====================================================================
-- 6. Permisos
-- =====================================================================
revoke all on function public.wa_fecha_en(date, text), public.wa_idioma(uuid), public.wa_idioma_remitente(text, text), public.wa_texto(text, text),
  public.wa_repartir(integer, boolean), public.wa_plantilla_idioma(text, text, text), public.wa_tomar_idioma(integer),
  public.copiar_idioma_cuenta() from public, anon, authenticated, service_role, avisos_worker;
grant execute on function public.wa_plantilla_idioma(text, text, text), public.wa_tomar_idioma(integer) to avisos_worker, service_role;
