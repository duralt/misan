-- Pulido del back office (revisión de diseño del 18 dic). Solo funciones admin_* y lo que ellas necesitan.
-- Desde el panel nunca se toca dinero: nada de esto mueve pagos.
--
--  F1  admin_resumen: la salud trae «vencida» (sin revisión desde hace más de 2 horas; el guion corre cada 30 minutos).
--  F2  admin_resumen: avisos trae si WhatsApp está en pausa, desde cuándo y quién la puso.
--  F59 admin_resumen: reportes trae la fecha del reporte abierto más viejo.
--  F64 admin_resumen: pagos trae los confirmados por día de los últimos 30 días.
--  F9  Una sola definición de las cifras de avisos: últimas 24 horas y sin cuentas de prueba, en Resumen y en Avisos.
--  F10/F20 admin_avisos: los fallos dicen a quién le tocó (con su ficha) y sin cuentas de prueba.
--  F19 admin_avisos: los «omitidos» vienen separados por motivo.
--  F5  admin_avisos: trae el san activo más grande (para calcular el tope por persona).
--  F6  admin_avisos: trae cuántos sanes sin Plus dejan de recibir WhatsApp al acabarse el periodo gratis; y admin_avisos_guardar
--      rechaza una fecha de «Gratis para todos hasta» que ya pasó.
--  F11 admin_reportes: p_sin_prueba (el mismo filtro que el Resumen y el contador del menú).
--  F57 reportes: estado «descartado» (spam y duplicados) en la tabla, admin_reportes y admin_reporte_marcar.
--  F23 admin_reportes_marcar_varios: cerrar de una vez los errores repetidos.
--  F14 admin_reporte_marcar: p_nota = '' borra la nota (ya era así; aquí se deja dicho y probado). null conserva.
--  F27 admin_personas: busca también por teléfono completo (coincidencia exacta, anotada sin el número).
--  F34 admin_bitacora: cada fila trae el nombre de la persona o del san sobre quien se actuó.
--  F35 admin_persona: reportes, avisos fallidos y si tiene WhatsApp vinculado (solo si quien mira ve esas secciones).
--  F21 admin_san: cada miembro trae su persona_id (si tiene cuenta), para abrir su ficha.

-- ===== F57. Estado «descartado» =====
do $$
declare c record;
begin
  for c in select conname from pg_constraint where conrelid = 'public.reportes'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%estado%' loop
    execute format('alter table public.reportes drop constraint %I', c.conname);
  end loop;
end $$;
alter table public.reportes add constraint reportes_estado_check check (estado in ('abierto', 'visto', 'resuelto', 'descartado'));

-- ===== admin_resumen =====
create or replace function public.admin_resumen() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v jsonb;
begin
  perform public.admin_exigir('resumen', 1::smallint);
  select jsonb_build_object(
    'personas', (select jsonb_build_object('total', count(*), 'nuevas_7d', count(*) filter (where pe.creada >= now() - interval '7 days'))
                   from public.personas pe where not public.es_cuenta_de_prueba(pe.id)),
    'sanes', (select coalesce(jsonb_object_agg(x.estado, x.n), '{}'::jsonb)
                from (select s.estado::text as estado, count(*) as n from public.sanes s
                       where not public.es_cuenta_de_prueba(s.organizadora_id) group by 1) x),
    'pagos', (select jsonb_build_object(
                'confirmados_7d', count(*) filter (where pa.estado = 'confirmado' and coalesce(pa.revisado, pa.enviado) >= now() - interval '7 days'),
                'confirmados_30d', count(*) filter (where pa.estado = 'confirmado' and coalesce(pa.revisado, pa.enviado) >= now() - interval '30 days'),
                'esperando_revision', count(*) filter (where pa.estado = 'enviado'))
                from public.pagos pa join public.fechas f on f.id = pa.fecha_id join public.sanes s on s.id = f.san_id
               where not public.es_cuenta_de_prueba(s.organizadora_id))
              || jsonb_build_object('confirmados_por_dia', coalesce((
                select jsonb_agg(jsonb_build_object('dia', d.dia, 'n', d.n) order by d.dia)
                  from (select (coalesce(pa.revisado, pa.enviado) at time zone 'America/Santo_Domingo')::date as dia, count(*) as n
                          from public.pagos pa join public.fechas f on f.id = pa.fecha_id join public.sanes s on s.id = f.san_id
                         where pa.estado = 'confirmado' and coalesce(pa.revisado, pa.enviado) >= now() - interval '30 days'
                           and not public.es_cuenta_de_prueba(s.organizadora_id)
                         group by 1) d), '[]'::jsonb)),
    'reportes', (select jsonb_build_object('abiertos', count(*), 'mas_viejo', min(r.creado))
                   from public.reportes r where r.estado = 'abierto' and not r.de_prueba),
    'avisos', (select jsonb_build_object(
                 'pendientes', count(*) filter (where m.estado = 'pendiente'),
                 'enviados_24h', count(*) filter (where m.estado = 'enviado' and coalesce(m.enviado, m.creado) >= now() - interval '24 hours'),
                 'fallidos_24h', count(*) filter (where m.estado = 'fallo' and m.creado >= now() - interval '24 hours'))
                 from public.mensajes m where m.persona_id is null or not public.es_cuenta_de_prueba(m.persona_id))
               || jsonb_build_object(
                 'pausado', public.wa_pausado(),
                 'pausado_desde', case when public.wa_pausado() then
                   (select b.cuando from public.bitacora_admin b where b.accion = 'avisos_guardar' and b.objetivo = 'wa_pausado' and b.datos ->> 'despues' = 'si' order by b.id desc limit 1) end,
                 'pausado_por', case when public.wa_pausado() then
                   (select b.quien_nombre from public.bitacora_admin b where b.accion = 'avisos_guardar' and b.objetivo = 'wa_pausado' and b.datos ->> 'despues' = 'si' order by b.id desc limit 1) end),
    'salud', coalesce((select jsonb_build_object('estado', h.estado, 'cuando', h.cuando, 'vencida', h.cuando < now() - interval '2 hours')
                         from public.salud_servidor h order by h.id desc limit 1),
                      jsonb_build_object('estado', null, 'cuando', null)),
    'versiones', coalesce((select jsonb_agg(jsonb_build_object('pieza', u.pieza, 'version', u.version, 'sha', u.sha, 'cuando', u.cuando) order by u.pieza)
                             from (select distinct on (pb.pieza) pb.pieza, pb.version, pb.sha, pb.cuando
                                     from public.publicaciones pb order by pb.pieza, pb.id desc) u), '[]'::jsonb)
  ) into v;
  return v;
end $$;

-- ===== admin_persona (F35) =====
create or replace function public.admin_persona(p_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v jsonb;
begin
  perform public.admin_exigir('personas', 1::smallint);
  select jsonb_build_object(
    'id', pe.id, 'nombre', nullif(trim(pe.nombre || ' ' || pe.apellido), ''), 'correo', coalesce(pp.correo, u.email), 'telefono', pp.telefono, 'desde', pe.creada,
    'sanes', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'nombre', s.nombre, 'estado', s.estado,
                          'papel', case when s.organizadora_id = pe.id then 'organiza' else 'participa' end) order by s.creado desc, s.id)
                         from public.sanes s
                        where s.organizadora_id = pe.id
                           or exists (select 1 from public.miembros m where m.san_id = s.id and m.persona_id = pe.id and m.estado in ('activo', 'invitado'))), '[]'::jsonb),
    'acceso', (select jsonb_build_object('rol', a.rol) from public.admin_accesos a where a.persona_id = pe.id),
    'whatsapp', public.wa_destino(pe.id) is not null,
    'reportes', case when public.admin_nivel('reportes') >= 1 then
      coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'creado', r.creado, 'texto', left(r.texto, 140), 'estado', r.estado, 'origen', r.origen) order by r.creado desc, r.id)
                  from (select * from public.reportes r0 where r0.persona_id = pe.id order by r0.creado desc, r0.id limit 5) r), '[]'::jsonb) end,
    'fallos', case when public.admin_nivel('avisos') >= 1 then
      coalesce((select jsonb_agg(jsonb_build_object('canal', f.canal, 'plantilla', f.plantilla, 'error', left(f.error, 200), 'creado', f.creado) order by f.creado desc, f.id desc)
                  from (select * from public.mensajes m where m.persona_id = pe.id and m.estado = 'fallo' order by m.creado desc, m.id desc limit 5) f), '[]'::jsonb) end)
    into v
    from public.personas pe
    left join public.personas_privado pp on pp.persona_id = pe.id
    left join auth.users u on u.id = pe.id
   where pe.id = p_id;
  if v is null then raise exception 'no_encontrado'; end if;
  perform public.admin_anotar('ver_persona', 'personas', p_id::text, null);
  return v;
end $$;

-- ===== admin_personas (F27): también por teléfono completo =====
create or replace function public.admin_personas(p_buscar text default '', p_limite integer default 30, p_desde integer default 0) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_b text := left(lower(trim(coalesce(p_buscar, ''))), 80); v_l int := greatest(1, least(coalesce(p_limite, 30), 200)); v_d int := greatest(0, coalesce(p_desde, 0)); v jsonb;
        v_dig text := regexp_replace(left(lower(trim(coalesce(p_buscar, ''))), 80), '[^0-9]', '', 'g');
        v_tel boolean;
begin
  perform public.admin_exigir('personas', 1::smallint);
  v_tel := v_b ~ '^[+]?[0-9 ()-]{7,20}$' and length(v_dig) >= 7;
  if position('@' in v_b) > 0 then
    perform public.admin_anotar('buscar_correo', 'personas', null, jsonb_build_object('correo', public.admin_enmascarar(v_b)));
  end if;
  if v_tel then
    perform public.admin_anotar('buscar_telefono', 'personas', null, jsonb_build_object('telefono', '••••' || right(v_dig, 2)));
  end if;
  with base as (
    select pe.id, trim(pe.nombre || ' ' || pe.apellido) as nombre, coalesce(pp.correo, u.email) as correo, pe.creada
      from public.personas pe
      left join public.personas_privado pp on pp.persona_id = pe.id
      left join auth.users u on u.id = pe.id
     where v_b = '' or position(v_b in lower(trim(pe.nombre || ' ' || pe.apellido))) > 0
        or (position('@' in v_b) > 0 and lower(coalesce(pp.correo, u.email, '')) = v_b)
        or (v_tel and pp.telefono is not null
            and (regexp_replace(pp.telefono, '[^0-9]', '', 'g') = v_dig
                 or (length(v_dig) >= 10 and right(regexp_replace(pp.telefono, '[^0-9]', '', 'g'), 10) = right(v_dig, 10))))
  )
  select jsonb_build_object(
    'total', (select count(*) from base),
    'filas', coalesce((select jsonb_agg(jsonb_build_object(
        'id', b.id, 'nombre', b.nombre, 'correo', public.admin_enmascarar(b.correo),
        'sanes', (select count(*) from public.miembros m where m.persona_id = b.id and m.estado in ('activo', 'invitado')),
        'organiza', (select count(*) from public.sanes s where s.organizadora_id = b.id),
        'desde', b.creada, 'de_prueba', public.es_cuenta_de_prueba(b.id)) order by b.creada desc, b.id)
      from (select * from base order by creada desc, id limit v_l offset v_d) b), '[]'::jsonb)
  ) into v;
  return v;
end $$;

-- ===== admin_san (F21): cada miembro con su persona_id =====
create or replace function public.admin_san(p_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v jsonb;
begin
  perform public.admin_exigir('personas', 1::smallint);
  select jsonb_build_object(
    'id', s.id, 'nombre', s.nombre, 'estado', s.estado,
    'organiza', jsonb_build_object('id', po.id, 'nombre', nullif(trim(po.nombre || ' ' || po.apellido), '')),
    'cuota', s.cuota::numeric,
    'miembros', coalesce((select jsonb_agg(jsonb_build_object('nombre', m.nombre, 'numeros', m.numeros, 'persona_id', m.persona_id) order by m.nombre, m.id)
                            from public.miembros m where m.san_id = s.id and m.estado in ('activo', 'invitado')), '[]'::jsonb),
    'fechas', coalesce((select jsonb_agg(jsonb_build_object('n', f.n, 'fecha', f.fecha, 'entregada', f.entregada,
                          'pagos', jsonb_build_object(
                            'confirmados', (select count(*) from public.pagos pa where pa.fecha_id = f.id and pa.estado = 'confirmado'),
                            'esperando', (select count(*) from public.pagos pa where pa.fecha_id = f.id and pa.estado = 'enviado'),
                            'pendientes', (select count(*) from public.pagos pa where pa.fecha_id = f.id and pa.estado = 'pendiente'))) order by f.n)
                          from public.fechas f where f.san_id = s.id), '[]'::jsonb),
    'plus', jsonb_build_object(
      'activo', exists (select 1 from public.planes_plus pl where pl.san_id = s.id and pl.activo and (pl.hasta is null or pl.hasta >= public.hoy_rd())),
      'hasta', (select pl.hasta from public.planes_plus pl where pl.san_id = s.id)))
    into v
    from public.sanes s join public.personas po on po.id = s.organizadora_id
   where s.id = p_id;
  if v is null then raise exception 'no_encontrado'; end if;
  perform public.admin_anotar('ver_san', 'personas', p_id::text, null);
  return v;
end $$;

-- ===== admin_reportes (F11, F57): p_sin_prueba y estado «descartado» =====
drop function public.admin_reportes(text, integer, integer);
create function public.admin_reportes(p_estado text default 'abierto', p_limite integer default 50, p_desde integer default 0, p_sin_prueba boolean default false) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_e text := nullif(trim(coalesce(p_estado, '')), ''); v_l int := greatest(1, least(coalesce(p_limite, 50), 200)); v_d int := greatest(0, coalesce(p_desde, 0));
        v_sp boolean := coalesce(p_sin_prueba, false); v jsonb;
begin
  perform public.admin_exigir('reportes', 1::smallint);
  if p_estado is not null and (v_e is null or v_e not in ('abierto', 'visto', 'resuelto', 'descartado')) then raise exception 'dato_invalido'; end if;
  select jsonb_build_object(
    'total', (select count(*) from public.reportes r where (v_e is null or r.estado = v_e) and (not v_sp or not r.de_prueba)),
    'filas', coalesce((select jsonb_agg(jsonb_build_object(
        'id', x.id, 'creado', x.creado, 'texto', x.texto, 'pantalla', x.pantalla, 'version', x.version, 'estado', x.estado,
        'nota_interna', x.nota_interna, 'persona', jsonb_build_object('id', x.persona_id, 'nombre', x.nombre), 'de_prueba', x.de_prueba,
        'detalle', x.detalle, 'origen', x.origen)
        order by x.creado desc, x.id)
      from (select r.id, r.creado, r.texto, r.pantalla, r.version, r.estado, r.nota_interna, r.persona_id, r.de_prueba, r.detalle, r.origen,
                   nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '') as nombre
              from public.reportes r left join public.personas pe on pe.id = r.persona_id
             where (v_e is null or r.estado = v_e) and (not v_sp or not r.de_prueba)
             order by r.creado desc, r.id limit v_l offset v_d) x), '[]'::jsonb)) into v;
  return v;
end $$;
revoke all on function public.admin_reportes(text, integer, integer, boolean) from public, anon;
grant execute on function public.admin_reportes(text, integer, integer, boolean) to authenticated;

-- ===== admin_reporte_marcar (F57, F14) =====
-- p_nota: null conserva la nota que había; un texto la cambia; '' (o solo espacios) la borra.
create or replace function public.admin_reporte_marcar(p_id uuid, p_estado text, p_nota text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.admin_exigir('reportes', 2::smallint);
  if p_estado is null or p_estado not in ('abierto', 'visto', 'resuelto', 'descartado') then raise exception 'dato_invalido'; end if;
  if char_length(coalesce(p_nota, '')) > 2000 then raise exception 'dato_invalido'; end if;
  update public.reportes
     set estado = p_estado, nota_interna = case when p_nota is null then nota_interna else nullif(trim(p_nota), '') end
   where id = p_id;
  if not found then raise exception 'no_encontrado'; end if;
  perform public.admin_anotar('reporte_marcar', 'reportes', p_id::text, jsonb_build_object('estado', p_estado, 'con_nota', p_nota is not null));
end $$;

-- ===== admin_reportes_marcar_varios (F23) =====
create function public.admin_reportes_marcar_varios(p_ids uuid[], p_estado text) returns integer
language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  perform public.admin_exigir('reportes', 2::smallint);
  if p_estado is null or p_estado not in ('abierto', 'visto', 'resuelto', 'descartado') then raise exception 'dato_invalido'; end if;
  if p_ids is null or coalesce(array_length(p_ids, 1), 0) not between 1 and 200 then raise exception 'dato_invalido'; end if;
  update public.reportes set estado = p_estado where id = any (p_ids);
  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'no_encontrado'; end if;
  perform public.admin_anotar('reporte_marcar_varios', 'reportes', null, jsonb_build_object('estado', p_estado, 'cantidad', v_n));
  return v_n;
end $$;
revoke all on function public.admin_reportes_marcar_varios(uuid[], text) from public, anon, service_role;
grant execute on function public.admin_reportes_marcar_varios(uuid[], text) to authenticated;

-- ===== admin_avisos (F9, F10, F19, F20, F5, F6, F2) =====
create or replace function public.admin_avisos() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_exigir('avisos', 1::smallint);
  return jsonb_build_object(
    'por_canal', (select jsonb_agg(jsonb_build_object('canal', c.canal, 'pendientes', c.pendientes, 'enviados_24h', c.enviados, 'fallidos_24h', c.fallidos) order by c.canal)
                    from (select k.canal,
                                 count(m.id) filter (where m.estado = 'pendiente') as pendientes,
                                 count(m.id) filter (where m.estado = 'enviado' and coalesce(m.enviado, m.creado) >= now() - interval '24 hours') as enviados,
                                 count(m.id) filter (where m.estado = 'fallo' and m.creado >= now() - interval '24 hours') as fallidos
                            from unnest(enum_range(null::public.canal)) k (canal)
                            left join public.mensajes m on m.canal = k.canal and (m.persona_id is null or not public.es_cuenta_de_prueba(m.persona_id))
                           group by k.canal) c),
    'ultimos_fallos', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'canal', f.canal, 'plantilla', f.plantilla, 'error', left(f.error, 300), 'creado', f.creado,
                                                                    'persona_id', f.persona_id, 'persona_nombre', f.nombre)
                                                  order by f.creado desc, f.id desc)
                                  from (select m.*, nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '') as nombre
                                          from public.mensajes m left join public.personas pe on pe.id = m.persona_id
                                         where m.estado = 'fallo' and (m.persona_id is null or not public.es_cuenta_de_prueba(m.persona_id))
                                         order by m.creado desc, m.id desc limit 20) f), '[]'::jsonb),
    'ajustes', jsonb_build_object('whatsapp', jsonb_build_object(
      'pausado', public.wa_pausado(),
      'pausado_desde', case when public.wa_pausado() then
        (select b.cuando from public.bitacora_admin b where b.accion = 'avisos_guardar' and b.objetivo = 'wa_pausado' and b.datos ->> 'despues' = 'si' order by b.id desc limit 1) end,
      'pausado_por', case when public.wa_pausado() then
        (select b.quien_nombre from public.bitacora_admin b where b.accion = 'avisos_guardar' and b.objetivo = 'wa_pausado' and b.datos ->> 'despues' = 'si' order by b.id desc limit 1) end,
      'numero_publico', public.wa_numero_publico(),
      'tope_diario', public.wa_tope(),
      'tope_destino', public.wa_tope_destino(),
      'gratis_hasta', public.wa_gratis_hasta(),
      'plantillas', (select jsonb_agg(jsonb_build_object('nombre', n.nombre,
                                        'estado', (select c.valor from public.avisos_config c where c.clave = 'wa_plantilla_' || n.nombre)) order by n.o)
                       from unnest(array['recordatorio_pago', 'te_toca_cobrar', 'pago_confirmado', 'pago_avisado', 'pago_avisado_org']) with ordinality n (nombre, o)),
      'vinculados', (select count(*) from public.personas_privado pp where public.wa_destino(pp.persona_id) is not null),
      'ultimas_24h', (select jsonb_build_object(
                'enviados', count(*) filter (where m.estado = 'enviado' and m.creado >= now() - interval '24 hours'),
                'pendientes', count(*) filter (where m.estado = 'pendiente'),
                'omitidos', count(*) filter (where m.estado = 'omitido' and m.creado >= now() - interval '24 hours'),
                'fallidos', count(*) filter (where m.estado = 'fallo' and m.creado >= now() - interval '24 hours'))
                from public.mensajes m
               where m.canal = 'whatsapp' and (m.persona_id is null or not public.es_cuenta_de_prueba(m.persona_id))),
      'omitidos_motivos', (select coalesce(jsonb_object_agg(x.motivo, x.n), '{}'::jsonb)
                             from (select coalesce(m.error, 'otro') as motivo, count(*) as n
                                     from public.mensajes m
                                    where m.canal = 'whatsapp' and m.estado = 'omitido' and m.creado >= now() - interval '24 hours'
                                      and (m.persona_id is null or not public.es_cuenta_de_prueba(m.persona_id))
                                    group by 1) x),
      'san_mayor', (select jsonb_build_object('nombre', y.nombre, 'miembros', y.n)
                      from (select s.nombre, count(m.id) as n
                              from public.sanes s join public.miembros m on m.san_id = s.id and m.estado in ('activo', 'invitado')
                             where s.estado in ('formando', 'activo') and not public.es_cuenta_de_prueba(s.organizadora_id)
                             group by s.id, s.nombre order by count(m.id) desc, s.nombre limit 1) y),
      'sanes_sin_plus', (select count(*) from public.sanes s
                          where s.estado in ('formando', 'activo') and not public.es_cuenta_de_prueba(s.organizadora_id)
                            and not exists (select 1 from public.planes_plus pl where pl.san_id = s.id and pl.activo and (pl.hasta is null or pl.hasta >= public.hoy_rd()))))));
end $$;

-- ===== admin_avisos_guardar (F6): «Gratis para todos hasta» no puede quedar en el pasado =====
create or replace function public.admin_avisos_guardar(p_clave text, p_valor text) returns void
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
      if v_val !~ '^[1-9][0-9]{0,2}$' or v_val::integer > 100 then raise exception 'dato_invalido'; end if;
    when 'wa_gratis_hasta' then
      if v_val !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then raise exception 'dato_invalido'; end if;
      begin
        if to_char(v_val::date, 'YYYY-MM-DD') <> v_val then raise exception 'dato_invalido'; end if;
      exception when others then raise exception 'dato_invalido';
      end;
      if v_val::date < public.hoy_rd() then raise exception 'dato_invalido'; end if;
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

-- ===== admin_bitacora (F34): nombre de la persona o del san sobre quien se actuó =====
create or replace function public.admin_bitacora(p_limite integer default 100, p_desde integer default 0) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_l int := greatest(1, least(coalesce(p_limite, 100), 500)); v_d int := greatest(0, coalesce(p_desde, 0));
begin
  perform public.admin_exigir('bitacora', 1::smallint);
  return jsonb_build_object(
    'total', (select count(*) from public.bitacora_admin),
    'filas', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'cuando', b.cuando, 'quien_nombre', b.quien_nombre, 'accion', b.accion,
                                                             'seccion', b.seccion, 'objetivo', b.objetivo, 'datos', b.datos,
                                                             'objetivo_nombre', case
                                                               when b.objetivo ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and b.accion in ('ver_persona', 'acceso_poner', 'acceso_quitar')
                                                                 then (select nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '') from public.personas pe where pe.id = b.objetivo::uuid)
                                                               when b.objetivo ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' and b.accion in ('ver_san', 'san_plus')
                                                                 then (select s.nombre from public.sanes s where s.id = b.objetivo::uuid)
                                                             end) order by b.id desc)
                         from (select * from public.bitacora_admin order by id desc limit v_l offset v_d) b), '[]'::jsonb));
end $$;
