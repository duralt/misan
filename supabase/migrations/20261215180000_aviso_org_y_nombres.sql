-- Aviso a quien organiza cuando alguien avisa un pago (plantilla pago_avisado_org) y corrección de nombres de quien aún no tiene cuenta.
-- Texto de la plantilla en Meta: «MiSan: {{nombre}} avisó su pago de {{monto}} a {{recibe}} en el san {{san}}.»

-- A. trg_wa_pago: además de pago_avisado a quien verifica, pago_avisado_org a quien organiza.
create or replace function public.trg_wa_pago() returns trigger language plpgsql security definer set search_path = '' as $$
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
      -- y a quien organiza, si no es quien verifica ni quien paga (decisión: se entera quien recibe el dinero Y quien organiza)
      if v_para is not null and v_org is not null and v_org is distinct from v_para and v_org is distinct from v_de
         and coalesce((select aj.te_envian_cuota from public.ajustes_avisos aj where aj.persona_id = v_org), true) then
        perform public.wa_encolar(v_org, v_san, 'pago_avisado_org',
          jsonb_build_object('nombre', public.nombre_corto(v_de_nombre), 'monto', public.rd(new.monto),
                             'recibe', public.nombre_corto((select m.nombre from public.miembros m where m.id = new.para_miembro_id)), 'san', v_san_nombre),
          'pago_avisado_org:' || v_org || ':' || new.id || ':' || floor(extract(epoch from coalesce(new.enviado, now())) * 1000000)::bigint, v_hoy);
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

-- wa_plantilla acepta la quinta plantilla.
create or replace function public.wa_plantilla(p_nombre text, p_estado text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_est text := lower(btrim(coalesce(p_estado, '')));
begin
  -- Meta avisa de TODAS las plantillas de la cuenta: las que no son nuestras (o un estado raro) se ignoran sin error.
  if p_nombre is null or p_nombre not in ('recordatorio_pago', 'te_toca_cobrar', 'pago_confirmado', 'pago_avisado', 'pago_avisado_org') or v_est !~ '^[a-z_]{3,30}$' then
    return;
  end if;
  insert into public.avisos_config (clave, valor) values ('wa_plantilla_' || p_nombre, v_est)
  on conflict (clave) do update set valor = excluded.valor;
end $$;

-- admin_avisos: las plantillas son cinco, en orden.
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
                       from unnest(array['recordatorio_pago', 'te_toca_cobrar', 'pago_confirmado', 'pago_avisado', 'pago_avisado_org']) with ordinality n (nombre, o)),
      'vinculados', (select count(*) from public.personas_privado pp where public.wa_destino(pp.persona_id) is not null),
      'hoy', (select jsonb_build_object(
                'enviados', count(*) filter (where m.estado = 'enviado'),
                'pendientes', count(*) filter (where m.estado = 'pendiente'),
                'omitidos', count(*) filter (where m.estado = 'omitido'),
                'fallidos', count(*) filter (where m.estado = 'fallo'))
                from public.mensajes m
               where m.canal = 'whatsapp' and (m.creado at time zone 'America/Santo_Domingo')::date = public.hoy_rd()))));
end $$;

-- B. cambiar_nombre_miembro: corrige un nombre mal escrito (p. ej. de un Excel) de alguien que aún no tiene cuenta.
create function public.cambiar_nombre_miembro(p_miembro uuid, p_nombre text) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.miembros; v_nombre text := btrim(regexp_replace(coalesce(p_nombre, ''), '[[:space:]]+', ' ', 'g'));
begin
  perform public.quien();
  select * into m from public.miembros where id = p_miembro;
  if not found or not public.es_organizadora(m.san_id) then raise exception 'Solo quien organiza cambia el nombre'; end if;
  if m.persona_id is not null then
    raise exception 'Esa persona ya tiene su cuenta; el nombre lo cambia ella en su Perfil.';
  end if;
  if char_length(v_nombre) not between 2 and 60 then raise exception 'El nombre va de 2 a 60 letras'; end if;
  update public.miembros set nombre = v_nombre where id = p_miembro;
end $$;
revoke all on function public.cambiar_nombre_miembro(uuid, text) from public, anon, authenticated, service_role, avisos_worker;
grant execute on function public.cambiar_nombre_miembro(uuid, text) to authenticated;
