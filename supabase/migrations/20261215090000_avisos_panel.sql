-- Panel de avisos: pausa general, vencimiento de pendientes, guardar_avisos sin administrar el canal whatsapp,
-- ajustes en admin_avisos, admin_avisos_guardar y wa_san_resumen para quien organiza.

-- ¿Pausa general? (avisos_config.wa_pausado = 'si'; si falta, no)
create function public.wa_pausado() returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select c.valor = 'si' from public.avisos_config c where c.clave = 'wa_pausado'), false);
$$;
revoke all on function public.wa_pausado() from public, anon, authenticated, service_role;

-- A y B. wa_tomar (misma firma): pausa y vencimiento.
create or replace function public.wa_tomar(p_max integer default 20) returns table (id bigint, destino text, plantilla text, datos jsonb, intentos smallint)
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
       for update skip locked)
    update public.mensajes m set tomado_en = now(), intentos = m.intentos + 1
      from c where m.id = c.id
    returning m.id, m.destino, m.plantilla, m.datos, m.intentos;
end $$;

revoke all on function public.wa_tomar(integer) from public, anon, authenticated, service_role;
grant execute on function public.wa_tomar(integer) to avisos_worker, service_role;

-- C. guardar_avisos (misma firma): el canal whatsapp ya no se administra aquí. Se conserva como estaba guardado:
-- solo lo ponen y lo quitan wa_recibir, wa_quitar y wa_desvincular. Ya no exige Plus por ese canal.
create or replace function public.guardar_avisos(p_canales public.canal[], p_tipos jsonb default '{}') returns void
language plpgsql security definer set search_path = '' as $$
declare v_in public.canal[] := array_remove(coalesce(p_canales, '{}'), 'whatsapp'::public.canal);
        v_wa boolean;
begin
  perform public.quien();
  perform public.exige_plus(v_in, null);
  select 'whatsapp'::public.canal = any (a.canales) into v_wa from public.ajustes_avisos a where a.persona_id = auth.uid();
  v_wa := coalesce(v_wa, false);
  insert into public.ajustes_avisos as a (persona_id, canales, confirman_pago, te_envian_cuota, alguien_se_atrasa, dia_antes)
  values (auth.uid(), v_in,
          coalesce((p_tipos ->> 'confirman_pago')::boolean, true),
          coalesce((p_tipos ->> 'te_envian_cuota')::boolean, true),
          coalesce((p_tipos ->> 'alguien_se_atrasa')::boolean, true),
          coalesce((p_tipos ->> 'dia_antes')::boolean, true))
  on conflict (persona_id) do update set
    canales = case when v_wa then array_append(excluded.canales, 'whatsapp'::public.canal) else excluded.canales end,
    confirman_pago = coalesce((p_tipos ->> 'confirman_pago')::boolean, a.confirman_pago),
    te_envian_cuota = coalesce((p_tipos ->> 'te_envian_cuota')::boolean, a.te_envian_cuota),
    alguien_se_atrasa = coalesce((p_tipos ->> 'alguien_se_atrasa')::boolean, a.alguien_se_atrasa),
    dia_antes = coalesce((p_tipos ->> 'dia_antes')::boolean, a.dia_antes);
end $$;

-- D. admin_avisos: conserva sus claves y `ajustes` trae el estado de WhatsApp.
create or replace function public.admin_avisos() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_exigir('avisos', 1::smallint);
  return jsonb_build_object(
    'por_canal', (select jsonb_agg(jsonb_build_object('canal', c.canal, 'pendientes', c.pendientes, 'enviados_24h', c.enviados, 'fallidos_24h', c.fallidos) order by c.canal)
                    from (select k.canal,
                                 count(m.id) filter (where m.estado = 'pendiente') as pendientes,
                                 count(m.id) filter (where m.estado = 'enviado' and coalesce(m.enviado, m.creado) >= now() - interval '24 hours') as enviados,
                                 count(m.id) filter (where m.estado = 'fallo' and m.creado >= now() - interval '24 hours') as fallidos
                            from unnest(enum_range(null::public.canal)) k (canal) left join public.mensajes m on m.canal = k.canal
                           group by k.canal) c),
    'ultimos_fallos', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'canal', f.canal, 'plantilla', f.plantilla, 'error', left(f.error, 300), 'creado', f.creado)
                                                  order by f.creado desc, f.id desc)
                                  from (select * from public.mensajes m where m.estado = 'fallo' order by m.creado desc, m.id desc limit 20) f), '[]'::jsonb),
    'ajustes', jsonb_build_object('whatsapp', jsonb_build_object(
      'pausado', public.wa_pausado(),
      'numero_publico', public.wa_numero_publico(),
      'tope_diario', public.wa_tope(),
      'tope_destino', public.wa_tope_destino(),
      'gratis_hasta', public.wa_gratis_hasta(),
      'plantillas', (select jsonb_agg(jsonb_build_object('nombre', n.nombre,
                                        'estado', (select c.valor from public.avisos_config c where c.clave = 'wa_plantilla_' || n.nombre)) order by n.o)
                       from unnest(array['recordatorio_pago', 'te_toca_cobrar', 'pago_confirmado', 'pago_avisado']) with ordinality n (nombre, o)),
      'vinculados', (select count(*) from public.personas_privado pp where public.wa_destino(pp.persona_id) is not null),
      'hoy', (select jsonb_build_object(
                'enviados', count(*) filter (where m.estado = 'enviado'),
                'pendientes', count(*) filter (where m.estado = 'pendiente'),
                'omitidos', count(*) filter (where m.estado = 'omitido'),
                'fallidos', count(*) filter (where m.estado = 'fallo'))
                from public.mensajes m
               where m.canal = 'whatsapp' and (m.creado at time zone 'America/Santo_Domingo')::date = public.hoy_rd()))));
end $$;

-- E. admin_avisos_guardar: cambia un ajuste de los avisos desde el back office (nivel 2) y lo anota en la bitácora.
create function public.admin_avisos_guardar(p_clave text, p_valor text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_antes text; v_val text := btrim(coalesce(p_valor, '')); v_n integer;
begin
  perform public.admin_exigir('avisos', 2::smallint);
  if p_valor is null or p_clave is null then raise exception 'dato_invalido'; end if;
  case p_clave
    when 'wa_pausado' then
      if v_val not in ('si', 'no') then raise exception 'dato_invalido'; end if;
    when 'wa_numero_publico' then
      if v_val <> '' and v_val !~ '^[1-9][0-9]{7,14}$' then raise exception 'dato_invalido'; end if;
    when 'wa_tope_diario' then
      if v_val !~ '^[1-9][0-9]{0,3}$' or v_val::integer > 2000 then raise exception 'dato_invalido'; end if;
    when 'wa_tope_destino' then
      if v_val !~ '^[1-9][0-9]?$' or v_val::integer > 20 then raise exception 'dato_invalido'; end if;
    when 'wa_gratis_hasta' then
      if v_val !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'dato_invalido'; end if;
      begin
        if to_char(v_val::date, 'YYYY-MM-DD') <> v_val then raise exception 'dato_invalido'; end if;
      exception when others then raise exception 'dato_invalido';
      end;
    else raise exception 'dato_invalido';
  end case;
  select c.valor into v_antes from public.avisos_config c where c.clave = p_clave;
  if v_val = '' then
    delete from public.avisos_config where clave = p_clave;
  else
    insert into public.avisos_config (clave, valor) values (p_clave, v_val) on conflict (clave) do update set valor = excluded.valor;
  end if;
  perform public.admin_anotar('avisos_guardar', 'avisos', p_clave, jsonb_build_object('antes', v_antes, 'despues', nullif(v_val, '')));
end $$;

-- F. wa_san_resumen: para quien organiza el san, cifras (sin nombres ni teléfonos).
create function public.wa_san_resumen(p_san uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_con integer; v_vinc integer;
begin
  perform public.quien();
  if p_san is null or not public.es_organizadora(p_san) then raise exception 'sin_acceso'; end if;
  select count(*), count(*) filter (where public.wa_destino(m.persona_id) is not null) into v_con, v_vinc
    from public.miembros m where m.san_id = p_san and m.estado = 'activo' and m.persona_id is not null and not m.sin_app;
  return jsonb_build_object('activo', public.wa_numero_publico() is not null and not public.wa_pausado() and public.wa_san_con_avisos(p_san, public.hoy_rd()),
                            'vinculados', v_vinc, 'con_app', v_con);
end $$;

revoke all on function public.admin_avisos_guardar(text, text), public.wa_san_resumen(uuid) from public, anon, authenticated, service_role;
grant execute on function public.admin_avisos_guardar(text, text), public.wa_san_resumen(uuid) to authenticated;
revoke all on function public.admin_avisos(), public.guardar_avisos(public.canal[], jsonb) from public, anon;
grant execute on function public.admin_avisos(), public.guardar_avisos(public.canal[], jsonb) to authenticated;
