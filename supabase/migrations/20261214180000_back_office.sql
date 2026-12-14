-- Back office de MiSan: permisos por sección, segundo paso, bitácora de solo añadir y las funciones admin_* de la página.
-- La app sigue usando administradores / soy_admin() sin cambios. Nada de esto se imprime en registros públicos.

-- ===== Tablas (RLS activado y sin políticas: solo se llega por funciones) =====
create table public.admin_accesos (
  persona_id uuid primary key references public.personas (id) on delete cascade,
  rol text not null check (rol in ('dueno', 'administrador', 'soporte', 'vista', 'a_medida')),
  desde timestamptz not null default now(),
  puesto_por uuid references public.personas (id) on delete set null
);
create table public.admin_permisos (
  persona_id uuid not null references public.admin_accesos (persona_id) on delete cascade,
  seccion text not null check (seccion in ('resumen', 'personas', 'avisos', 'reportes', 'bitacora', 'accesos')),
  nivel smallint not null check (nivel between 0 and 2),
  primary key (persona_id, seccion)
);
-- Sin llave foránea en «quien»: borrar una cuenta haría un UPDATE y la bitácora no admite ninguno. Por eso también guarda el nombre.
create table public.bitacora_admin (
  id bigint generated always as identity primary key,
  cuando timestamptz not null default now(),
  quien uuid,
  quien_nombre text,
  accion text not null,
  seccion text,
  objetivo text,
  datos jsonb not null default '{}'
);
create table public.publicaciones (
  id bigint generated always as identity primary key,
  pieza text not null check (pieza in ('app', 'portada', 'admin', 'base', 'avisos')),
  version text not null check (char_length(version) between 1 and 60),
  sha text not null check (char_length(sha) between 1 and 64),
  cuando timestamptz not null default now()
);
create table public.salud_servidor (
  id bigint generated always as identity primary key,
  cuando timestamptz not null default now(),
  estado text not null check (estado in ('bien', 'aviso', 'falla')),
  detalle jsonb not null default '{}'
);
alter table public.reportes add column nota_interna text check (char_length(nota_interna) <= 2000);
-- La nota interna es solo del back office: quien hizo el reporte lee su fila (política reportes_ver) pero no esa columna.
revoke select on public.reportes from authenticated;
grant select (id, persona_id, creado, texto, pantalla, version, estado, detalle, origen, de_prueba) on public.reportes to authenticated;

alter table public.admin_accesos enable row level security;
alter table public.admin_permisos enable row level security;
alter table public.bitacora_admin enable row level security;
alter table public.publicaciones enable row level security;
alter table public.salud_servidor enable row level security;
revoke all on public.admin_accesos, public.admin_permisos, public.bitacora_admin, public.publicaciones, public.salud_servidor from public, anon, authenticated;
revoke all on sequence public.bitacora_admin_id_seq, public.publicaciones_id_seq, public.salud_servidor_id_seq from public, anon, authenticated;
revoke all on public.bitacora_admin from service_role;  -- admin_anotar es security definer: nadie más la toca
create index bitacora_admin_accion on public.bitacora_admin (accion, id desc);

-- La bitácora solo admite añadir: ni siquiera quien es dueño de la base la cambia, la borra ni la vacía sin quitar antes el disparador.
create function public.bitacora_admin_solo_anadir() returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'La bitácora solo admite añadir';
end $$;
revoke all on function public.bitacora_admin_solo_anadir() from public, anon, authenticated;
create trigger bitacora_admin_no_cambiar before update or delete on public.bitacora_admin
  for each row execute function public.bitacora_admin_solo_anadir();
create trigger bitacora_admin_no_vaciar before truncate on public.bitacora_admin
  for each statement execute function public.bitacora_admin_solo_anadir();

-- Quien ya administraba pasa a ser dueño.
insert into public.admin_accesos (persona_id, rol, desde, puesto_por)
select a.persona_id, 'dueno', a.desde, null from public.administradores a
on conflict (persona_id) do nothing;

-- ===== Auxiliares (internos: nadie los llama desde la página) =====
create function public.admin_niveles_del_rol(p_rol text) returns jsonb language sql immutable security definer set search_path = '' as $$
  select case p_rol
    when 'dueno' then '{"resumen":2,"personas":2,"avisos":2,"reportes":2,"bitacora":2,"accesos":2}'::jsonb
    when 'administrador' then '{"resumen":2,"personas":2,"avisos":2,"reportes":2,"bitacora":1,"accesos":0}'::jsonb
    when 'soporte' then '{"resumen":1,"personas":1,"avisos":0,"reportes":2,"bitacora":0,"accesos":0}'::jsonb
    when 'vista' then '{"resumen":1,"personas":1,"avisos":1,"reportes":1,"bitacora":1,"accesos":0}'::jsonb
    else null end;
$$;

-- Los seis niveles de una persona (null si no tiene acceso).
create function public.admin_permisos_de(p_persona uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select case when a.rol = 'a_medida'
    then (select jsonb_object_agg(s, coalesce((select p.nivel from public.admin_permisos p where p.persona_id = a.persona_id and p.seccion = s), 0))
            from unnest(array['resumen', 'personas', 'avisos', 'reportes', 'bitacora', 'accesos']) s)
    else public.admin_niveles_del_rol(a.rol) end
  from public.admin_accesos a where a.persona_id = p_persona;
$$;

create function public.admin_nivel(p_seccion text) returns smallint language sql stable security definer set search_path = '' as $$
  select coalesce((public.admin_permisos_de(auth.uid()) ->> p_seccion)::smallint, 0::smallint);
$$;

-- Sin nivel: sin_acceso. Con nivel pero sin segundo paso (aal2): falta_segundo_paso.
create function public.admin_exigir(p_seccion text, p_nivel smallint) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if public.admin_nivel(p_seccion) < p_nivel then raise exception 'sin_acceso'; end if;
  if coalesce(auth.jwt() ->> 'aal', 'aal1') <> 'aal2' then raise exception 'falta_segundo_paso'; end if;
end $$;

create function public.admin_anotar(p_accion text, p_seccion text, p_objetivo text, p_datos jsonb default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.bitacora_admin (quien, quien_nombre, accion, seccion, objetivo, datos)
  select auth.uid(), nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), ''), p_accion, p_seccion, p_objetivo, coalesce(p_datos, '{}'::jsonb)
    from (select 1) x left join public.personas pe on pe.id = auth.uid();
end $$;

create function public.admin_enmascarar(p_correo text) returns text language sql immutable security definer set search_path = '' as $$
  select case when p_correo is null then null
              when position('@' in p_correo) > 1 then left(p_correo, 1) || '•••@' || split_part(p_correo, '@', 2)
              else '•••' end;
$$;

revoke all on function public.admin_niveles_del_rol(text), public.admin_permisos_de(uuid), public.admin_nivel(text),
  public.admin_exigir(text, smallint), public.admin_anotar(text, text, text, jsonb), public.admin_enmascarar(text)
  from public, anon, authenticated;

-- ===== 1. admin_yo: la única que no pide segundo paso =====
create function public.admin_yo() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_a record; v_n text;
begin
  select a.rol, public.admin_permisos_de(a.persona_id) as permisos into v_a from public.admin_accesos a where a.persona_id = auth.uid();
  if not found then return jsonb_build_object('es', false); end if;
  select nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '') into v_n from public.personas pe where pe.id = auth.uid();
  return jsonb_build_object('es', true, 'nombre', v_n, 'rol', v_a.rol, 'permisos', v_a.permisos,
                            'segundo_paso', coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2');
end $$;

-- ===== 2. admin_resumen =====
create function public.admin_resumen() returns jsonb language plpgsql stable security definer set search_path = '' as $$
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
               where not public.es_cuenta_de_prueba(s.organizadora_id)),
    'reportes', jsonb_build_object('abiertos', (select count(*) from public.reportes r where r.estado = 'abierto' and not r.de_prueba)),
    'avisos', (select jsonb_build_object(
                 'pendientes', count(*) filter (where m.estado = 'pendiente'),
                 'enviados_24h', count(*) filter (where m.estado = 'enviado' and coalesce(m.enviado, m.creado) >= now() - interval '24 hours'),
                 'fallidos_24h', count(*) filter (where m.estado = 'fallo' and m.creado >= now() - interval '24 hours'))
                 from public.mensajes m where m.persona_id is null or not public.es_cuenta_de_prueba(m.persona_id)),
    'salud', coalesce((select jsonb_build_object('estado', h.estado, 'cuando', h.cuando) from public.salud_servidor h order by h.id desc limit 1),
                      jsonb_build_object('estado', null, 'cuando', null)),
    'versiones', coalesce((select jsonb_agg(jsonb_build_object('pieza', u.pieza, 'version', u.version, 'sha', u.sha, 'cuando', u.cuando) order by u.pieza)
                             from (select distinct on (pb.pieza) pb.pieza, pb.version, pb.sha, pb.cuando
                                     from public.publicaciones pb order by pb.pieza, pb.id desc) u), '[]'::jsonb)
  ) into v;
  return v;
end $$;

-- ===== 3. admin_personas =====
-- El texto se recorta a 80. Busca por pedazos solo en el nombre; con «@» busca además el correo EXACTO y lo anota (buscar_correo), para que nadie reconstruya correos letra a letra.
create function public.admin_personas(p_buscar text default '', p_limite integer default 30, p_desde integer default 0) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_b text := left(lower(trim(coalesce(p_buscar, ''))), 80); v_l int := greatest(1, least(coalesce(p_limite, 30), 200)); v_d int := greatest(0, coalesce(p_desde, 0)); v jsonb;
begin
  perform public.admin_exigir('personas', 1::smallint);
  if position('@' in v_b) > 0 then
    perform public.admin_anotar('buscar_correo', 'personas', null, jsonb_build_object('correo', public.admin_enmascarar(v_b)));
  end if;
  with base as (
    select pe.id, trim(pe.nombre || ' ' || pe.apellido) as nombre, coalesce(pp.correo, u.email) as correo, pe.creada
      from public.personas pe
      left join public.personas_privado pp on pp.persona_id = pe.id
      left join auth.users u on u.id = pe.id
     where v_b = '' or position(v_b in lower(trim(pe.nombre || ' ' || pe.apellido))) > 0
        or (position('@' in v_b) > 0 and lower(coalesce(pp.correo, u.email, '')) = v_b)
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

-- ===== 4. admin_persona (correo y teléfono completos: anota ver_persona) =====
create function public.admin_persona(p_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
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
    'acceso', (select jsonb_build_object('rol', a.rol) from public.admin_accesos a where a.persona_id = pe.id))
    into v
    from public.personas pe
    left join public.personas_privado pp on pp.persona_id = pe.id
    left join auth.users u on u.id = pe.id
   where pe.id = p_id;
  if v is null then raise exception 'no_encontrado'; end if;
  perform public.admin_anotar('ver_persona', 'personas', p_id::text, null);
  return v;
end $$;

-- ===== 5. admin_sanes =====
create function public.admin_sanes(p_buscar text default '', p_estado text default null, p_limite integer default 30, p_desde integer default 0) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_b text := left(lower(trim(coalesce(p_buscar, ''))), 80); v_e text := nullif(trim(coalesce(p_estado, '')), '');
        v_l int := greatest(1, least(coalesce(p_limite, 30), 200)); v_d int := greatest(0, coalesce(p_desde, 0)); v jsonb;
begin
  perform public.admin_exigir('personas', 1::smallint);
  with base as (
    select s.id, s.nombre, s.estado::text as estado, s.cuota, s.creado, trim(po.nombre || ' ' || po.apellido) as organiza
      from public.sanes s join public.personas po on po.id = s.organizadora_id
     where (v_b = '' or position(v_b in lower(s.nombre || ' ' || trim(po.nombre || ' ' || po.apellido))) > 0)
       and (v_e is null or s.estado::text = v_e)
  )
  select jsonb_build_object(
    'total', (select count(*) from base),
    'filas', coalesce((select jsonb_agg(jsonb_build_object(
        'id', b.id, 'nombre', b.nombre, 'estado', b.estado, 'organiza', b.organiza,
        'miembros', (select count(*) from public.miembros m where m.san_id = b.id and m.estado in ('activo', 'invitado')),
        'cuota', b.cuota::numeric,
        'proxima_fecha', (select min(f.fecha) from public.fechas f where f.san_id = b.id and not f.entregada and f.fecha >= public.hoy_rd()),
        'plus', exists (select 1 from public.planes_plus pl where pl.san_id = b.id and pl.activo and (pl.hasta is null or pl.hasta >= public.hoy_rd()))
      ) order by b.creado desc, b.id)
      from (select * from base order by creado desc, id limit v_l offset v_d) b), '[]'::jsonb)
  ) into v;
  return v;
end $$;

-- ===== 6. admin_san (anota ver_san) =====
create function public.admin_san(p_id uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare v jsonb;
begin
  perform public.admin_exigir('personas', 1::smallint);
  select jsonb_build_object(
    'id', s.id, 'nombre', s.nombre, 'estado', s.estado,
    'organiza', jsonb_build_object('id', po.id, 'nombre', nullif(trim(po.nombre || ' ' || po.apellido), '')),
    'cuota', s.cuota::numeric,
    'miembros', coalesce((select jsonb_agg(jsonb_build_object('nombre', m.nombre, 'numeros', m.numeros) order by m.nombre, m.id)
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

-- ===== 7. admin_san_plus =====
create function public.admin_san_plus(p_id uuid, p_activo boolean, p_hasta date default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.admin_exigir('personas', 2::smallint);
  if p_activo is null then raise exception 'dato_invalido'; end if;
  if not exists (select 1 from public.sanes where id = p_id) then raise exception 'no_encontrado'; end if;
  insert into public.planes_plus (san_id, activo, hasta) values (p_id, p_activo, p_hasta)
  on conflict (san_id) do update set activo = excluded.activo, hasta = excluded.hasta;
  perform public.admin_anotar('san_plus', 'personas', p_id::text, jsonb_build_object('activo', p_activo, 'hasta', p_hasta));
end $$;

-- ===== 8. admin_reportes =====
create function public.admin_reportes(p_estado text default 'abierto', p_limite integer default 50, p_desde integer default 0) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_e text := nullif(trim(coalesce(p_estado, '')), ''); v_l int := greatest(1, least(coalesce(p_limite, 50), 200)); v_d int := greatest(0, coalesce(p_desde, 0)); v jsonb;
begin
  perform public.admin_exigir('reportes', 1::smallint);
  if p_estado is not null and (v_e is null or v_e not in ('abierto', 'visto', 'resuelto')) then raise exception 'dato_invalido'; end if;
  select jsonb_build_object(
    'total', (select count(*) from public.reportes r where v_e is null or r.estado = v_e),
    'filas', coalesce((select jsonb_agg(jsonb_build_object(
        'id', x.id, 'creado', x.creado, 'texto', x.texto, 'pantalla', x.pantalla, 'version', x.version, 'estado', x.estado,
        'nota_interna', x.nota_interna, 'persona', jsonb_build_object('id', x.persona_id, 'nombre', x.nombre), 'de_prueba', x.de_prueba)
        order by x.creado desc, x.id)
      from (select r.id, r.creado, r.texto, r.pantalla, r.version, r.estado, r.nota_interna, r.persona_id, r.de_prueba,
                   nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '') as nombre
              from public.reportes r left join public.personas pe on pe.id = r.persona_id
             where v_e is null or r.estado = v_e
             order by r.creado desc, r.id limit v_l offset v_d) x), '[]'::jsonb)) into v;
  return v;
end $$;

-- ===== 9. admin_reporte_marcar (el id real de reportes es uuid) =====
create function public.admin_reporte_marcar(p_id uuid, p_estado text, p_nota text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.admin_exigir('reportes', 2::smallint);
  if p_estado is null or p_estado not in ('abierto', 'visto', 'resuelto') then raise exception 'dato_invalido'; end if;
  if char_length(coalesce(p_nota, '')) > 2000 then raise exception 'dato_invalido'; end if;
  update public.reportes
     set estado = p_estado, nota_interna = case when p_nota is null then nota_interna else nullif(trim(p_nota), '') end
   where id = p_id;
  if not found then raise exception 'no_encontrado'; end if;
  perform public.admin_anotar('reporte_marcar', 'reportes', p_id::text, jsonb_build_object('estado', p_estado, 'con_nota', p_nota is not null));
end $$;

-- ===== 10. admin_avisos =====
create function public.admin_avisos() returns jsonb language plpgsql stable security definer set search_path = '' as $$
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
    'ajustes', '{}'::jsonb);
end $$;

-- ===== 11. admin_bitacora =====
create function public.admin_bitacora(p_limite integer default 100, p_desde integer default 0) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_l int := greatest(1, least(coalesce(p_limite, 100), 500)); v_d int := greatest(0, coalesce(p_desde, 0));
begin
  perform public.admin_exigir('bitacora', 1::smallint);
  return jsonb_build_object(
    'total', (select count(*) from public.bitacora_admin),
    'filas', coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'cuando', b.cuando, 'quien_nombre', b.quien_nombre, 'accion', b.accion,
                                                             'seccion', b.seccion, 'objetivo', b.objetivo, 'datos', b.datos) order by b.id desc)
                         from (select * from public.bitacora_admin order by id desc limit v_l offset v_d) b), '[]'::jsonb));
end $$;

-- ===== 12. admin_versiones =====
create function public.admin_versiones() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_m jsonb := '[]'::jsonb;
begin
  perform public.admin_exigir('bitacora', 1::smallint);
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    execute 'select coalesce(jsonb_agg(jsonb_build_object(''version'', m.version, ''nombre'', to_jsonb(m) ->> ''name'') order by m.version desc), ''[]''::jsonb)
               from (select * from supabase_migrations.schema_migrations order by version desc limit 20) m' into v_m;
  end if;
  return jsonb_build_object(
    'publicaciones', coalesce((select jsonb_agg(jsonb_build_object('pieza', p.pieza, 'version', p.version, 'sha', p.sha, 'cuando', p.cuando) order by p.id desc)
                                 from (select * from public.publicaciones order by id desc limit 50) p), '[]'::jsonb),
    'migraciones', v_m);
end $$;

-- ===== 13. admin_accesos (correo enmascarado, como en las demás listas) =====
create function public.admin_accesos() returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_exigir('accesos', 1::smallint);
  return jsonb_build_object('filas', coalesce((
    select jsonb_agg(jsonb_build_object('persona_id', a.persona_id, 'nombre', nullif(trim(pe.nombre || ' ' || pe.apellido), ''),
                                         'correo', public.admin_enmascarar(coalesce(pp.correo, u.email)), 'rol', a.rol,
                                         'permisos', public.admin_permisos_de(a.persona_id), 'desde', a.desde) order by a.desde, a.persona_id)
      from public.admin_accesos a
      join public.personas pe on pe.id = a.persona_id
      left join public.personas_privado pp on pp.persona_id = a.persona_id
      left join auth.users u on u.id = a.persona_id), '[]'::jsonb));
end $$;

-- ===== 14. admin_acceso_poner =====
-- Solo un dueño escribe en Accesos (se revisa otra vez ya con el candado). «a medida» solo admite accesos 0 o 1.
create function public.admin_acceso_poner(p_correo text, p_rol text, p_permisos jsonb default null) returns void
language plpgsql security definer set search_path = '' as $$
declare v_obj uuid; v_antes text; v_yo text; s text; n jsonb;
begin
  perform public.admin_exigir('accesos', 2::smallint);
  perform pg_advisory_xact_lock(hashtext('misan_admin_accesos'));
  perform public.admin_exigir('accesos', 2::smallint);
  select a.rol into v_yo from public.admin_accesos a where a.persona_id = auth.uid();
  if v_yo is distinct from 'dueno' then raise exception 'sin_acceso'; end if;
  if p_rol is null or p_rol not in ('dueno', 'administrador', 'soporte', 'vista', 'a_medida') then raise exception 'rol_invalido'; end if;
  if p_rol = 'a_medida' then
    if p_permisos is null or jsonb_typeof(p_permisos) <> 'object' then raise exception 'rol_invalido'; end if;
    for s, n in select k, v from jsonb_each(p_permisos) as t (k, v) loop
      if s not in ('resumen', 'personas', 'avisos', 'reportes', 'bitacora', 'accesos') or jsonb_typeof(n) <> 'number' or n::text not in ('0', '1', '2') or (s = 'accesos' and n::text = '2') then
        raise exception 'rol_invalido';
      end if;
    end loop;
  end if;
  select pe.id into v_obj from auth.users u join public.personas pe on pe.id = u.id where lower(u.email) = lower(trim(coalesce(p_correo, '')));
  if v_obj is null then raise exception 'no_encontrado'; end if;

  select a.rol into v_antes from public.admin_accesos a where a.persona_id = v_obj;
  if v_antes = 'dueno' and p_rol <> 'dueno' and (select count(*) from public.admin_accesos where rol = 'dueno') <= 1 then raise exception 'ultimo_dueno'; end if;

  insert into public.admin_accesos (persona_id, rol, puesto_por) values (v_obj, p_rol, auth.uid())
  on conflict (persona_id) do update set rol = excluded.rol, puesto_por = excluded.puesto_por;
  delete from public.admin_permisos where persona_id = v_obj;
  if p_rol = 'a_medida' then
    insert into public.admin_permisos (persona_id, seccion, nivel)
    select v_obj, k, coalesce((p_permisos ->> k)::smallint, 0)
      from unnest(array['resumen', 'personas', 'avisos', 'reportes', 'bitacora', 'accesos']) k;
  end if;
  perform public.admin_anotar('acceso_poner', 'accesos', v_obj::text, jsonb_build_object('rol', p_rol, 'antes', v_antes,
            'permisos', case when p_rol = 'a_medida' then public.admin_permisos_de(v_obj) end));
end $$;

-- ===== 15. admin_acceso_quitar =====
create function public.admin_acceso_quitar(p_persona uuid) returns void language plpgsql security definer set search_path = '' as $$
declare v_antes text; v_yo text;
begin
  perform public.admin_exigir('accesos', 2::smallint);
  perform pg_advisory_xact_lock(hashtext('misan_admin_accesos'));
  perform public.admin_exigir('accesos', 2::smallint);
  select a.rol into v_yo from public.admin_accesos a where a.persona_id = auth.uid();
  if v_yo is distinct from 'dueno' then raise exception 'sin_acceso'; end if;
  select a.rol into v_antes from public.admin_accesos a where a.persona_id = p_persona;
  if v_antes is null then raise exception 'no_encontrado'; end if;
  if v_antes = 'dueno' and (select count(*) from public.admin_accesos where rol = 'dueno') <= 1 then raise exception 'ultimo_dueno'; end if;
  delete from public.admin_accesos where persona_id = p_persona;
  perform public.admin_anotar('acceso_quitar', 'accesos', p_persona::text, jsonb_build_object('rol', v_antes));
end $$;

-- ===== Solo para el servidor =====
create function public.anotar_publicacion(p_pieza text, p_version text, p_sha text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_pieza is null or p_pieza not in ('app', 'portada', 'admin', 'base', 'avisos')
     or char_length(coalesce(p_version, '')) not between 1 and 60 or char_length(coalesce(p_sha, '')) not between 1 and 64 then
    raise exception 'dato_invalido';
  end if;
  insert into public.publicaciones (pieza, version, sha) values (p_pieza, p_version, p_sha);
end $$;
create function public.anotar_salud(p_estado text, p_detalle jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_estado is null or p_estado not in ('bien', 'aviso', 'falla') then raise exception 'dato_invalido'; end if;
  insert into public.salud_servidor (estado, detalle) values (p_estado, coalesce(p_detalle, '{}'::jsonb));
end $$;
revoke all on function public.anotar_publicacion(text, text, text), public.anotar_salud(text, jsonb) from public, anon, authenticated;
grant execute on function public.anotar_publicacion(text, text, text), public.anotar_salud(text, jsonb) to service_role;

-- ===== Permisos de la página: solo authenticated =====
revoke all on function public.admin_yo(), public.admin_resumen(), public.admin_personas(text, integer, integer), public.admin_persona(uuid),
  public.admin_sanes(text, text, integer, integer), public.admin_san(uuid), public.admin_san_plus(uuid, boolean, date),
  public.admin_reportes(text, integer, integer), public.admin_reporte_marcar(uuid, text, text), public.admin_avisos(),
  public.admin_bitacora(integer, integer), public.admin_versiones(), public.admin_accesos(),
  public.admin_acceso_poner(text, text, jsonb), public.admin_acceso_quitar(uuid) from public, anon;
grant execute on function public.admin_yo(), public.admin_resumen(), public.admin_personas(text, integer, integer), public.admin_persona(uuid),
  public.admin_sanes(text, text, integer, integer), public.admin_san(uuid), public.admin_san_plus(uuid, boolean, date),
  public.admin_reportes(text, integer, integer), public.admin_reporte_marcar(uuid, text, text), public.admin_avisos(),
  public.admin_bitacora(integer, integer), public.admin_versiones(), public.admin_accesos(),
  public.admin_acceso_poner(text, text, jsonb), public.admin_acceso_quitar(uuid) to authenticated;
