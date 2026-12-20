-- Encuesta pública de misan.do/encuesta (12 preguntas de selección). Solo se entra por RPC: la tabla tiene RLS y ninguna política.
-- El id lo genera el cliente; la página guarda tras cada respuesta (guardado parcial, upsert por id).
-- La huella del visitante (huella_del_visitante, misma del reporte sin sesión) solo limita el ritmo de filas nuevas (300 por huella en 24 h, por CGNAT).
-- Actualizar una fila existente NO exige la misma huella: quien conoce el id (UUID aleatorio) puede seguir guardando aunque cambie de IP. La huella guardada es la de la creación.
-- La nota de más de 500 letras se RECHAZA (ENCUESTA_NOTA_LARGA), no se recorta.
create table public.encuesta_respuestas (
  id uuid primary key,
  creada timestamptz not null default now(),
  actualizada timestamptz not null default now(),
  version smallint not null default 1,
  respuestas jsonb not null default '{}',
  precio_mostrado integer null check (precio_mostrado in (99, 125, 199)),
  nota text null check (char_length(nota) <= 500),
  terminada boolean not null default false,
  origen text null check (char_length(origen) <= 40),
  huella text not null,
  correo text null,
  permiso boolean not null default false,
  correo_confirmado timestamptz null,
  persona_id uuid null
);
create index encuesta_respuestas_huella_creada_idx on public.encuesta_respuestas (huella, creada);
create index encuesta_respuestas_creada_idx on public.encuesta_respuestas (creada);
alter table public.encuesta_respuestas enable row level security;
revoke all on public.encuesta_respuestas from public, anon, authenticated;

create function public.encuesta_guardar(p_id uuid, p_respuestas jsonb, p_precio integer, p_nota text, p_terminada boolean, p_origen text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_r jsonb := coalesce(p_respuestas, '{}'::jsonb);
  v_k text; v_v jsonb; v_e jsonb;
  v_nota text := nullif(trim(coalesce(p_nota, '')), '');
  v_origen text := case when p_origen ~ '^[A-Za-z0-9_-]{1,40}$' then p_origen else null end;
  v_h text; v_existe boolean;
begin
  if p_id is null then raise exception 'ENCUESTA_ID'; end if;
  if jsonb_typeof(v_r) <> 'object' then raise exception 'ENCUESTA_RESPUESTAS'; end if;
  for v_k, v_v in select key, value from jsonb_each(v_r) loop
    if v_k !~ '^p([1-9]|1[0-2])$' then raise exception 'ENCUESTA_CLAVE'; end if;
    if jsonb_typeof(v_v) = 'string' then
      if (v_v #>> '{}') !~ '^[a-z0-9_+-]{1,20}$' then raise exception 'ENCUESTA_VALOR'; end if;
    elsif jsonb_typeof(v_v) = 'array' then
      if jsonb_array_length(v_v) not between 1 and 6 then raise exception 'ENCUESTA_VALOR'; end if;
      for v_e in select value from jsonb_array_elements(v_v) loop
        if jsonb_typeof(v_e) <> 'string' or (v_e #>> '{}') !~ '^[a-z0-9_+-]{1,20}$' then raise exception 'ENCUESTA_VALOR'; end if;
      end loop;
    else
      raise exception 'ENCUESTA_VALOR';
    end if;
  end loop;
  if p_precio is not null and p_precio not in (99, 125, 199) then raise exception 'ENCUESTA_PRECIO'; end if;
  if v_nota is not null and char_length(v_nota) > 500 then raise exception 'ENCUESTA_NOTA_LARGA'; end if;

  v_h := public.huella_del_visitante();
  select true into v_existe from public.encuesta_respuestas e where e.id = p_id;
  if v_existe is null then
    -- Fila nueva: topes por visitante (300 ids nuevos en 24 h) y generales (3000 filas nuevas en 24 h).
    if (select count(*) from public.encuesta_respuestas e where e.huella = v_h and e.creada > now() - interval '24 hours') >= 300 then raise exception 'ENCUESTA_DEMASIADAS'; end if;
    if (select count(*) from public.encuesta_respuestas e where e.creada > now() - interval '24 hours') >= 3000 then raise exception 'ENCUESTA_LLENA'; end if;
  end if;

  insert into public.encuesta_respuestas as t (id, respuestas, precio_mostrado, nota, terminada, origen, huella)
  values (p_id, v_r, p_precio, v_nota, coalesce(p_terminada, false), v_origen, v_h)
  on conflict (id) do update
    set respuestas = excluded.respuestas, precio_mostrado = excluded.precio_mostrado, nota = excluded.nota,
        terminada = t.terminada or excluded.terminada, origen = excluded.origen, actualizada = now();
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.encuesta_guardar(uuid, jsonb, integer, text, boolean, text) from public;
grant execute on function public.encuesta_guardar(uuid, jsonb, integer, text, boolean, text) to anon, authenticated;

create function public.encuesta_dejar_correo(p_id uuid, p_permiso boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_correo text; v_n int;
begin
  if v_uid is null then raise exception 'ENCUESTA_SIN_SESION'; end if;
  select u.email into v_correo from auth.users u where u.id = v_uid;
  update public.encuesta_respuestas e
     set correo = v_correo, correo_confirmado = now(), permiso = coalesce(p_permiso, false), persona_id = v_uid, actualizada = now()
   where e.id = p_id;
  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'ENCUESTA_NO_EXISTE'; end if;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.encuesta_dejar_correo(uuid, boolean) from public, anon;
grant execute on function public.encuesta_dejar_correo(uuid, boolean) to authenticated;

create function public.admin_encuesta(p_con_notas boolean default true) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v jsonb;
begin
  perform public.admin_exigir('reportes', 1::smallint);
  select jsonb_build_object(
    'total', (select count(*) from public.encuesta_respuestas),
    'terminadas', (select count(*) from public.encuesta_respuestas where terminada),
    'con_correo', (select count(*) from public.encuesta_respuestas where correo_confirmado is not null),
    'con_permiso', (select count(*) from public.encuesta_respuestas where correo_confirmado is not null and permiso),
    'ultimos_7_dias', (select count(*) from public.encuesta_respuestas where creada >= now() - interval '7 days'),
    'preguntas', (select jsonb_object_agg(q.k, coalesce(c.o, '{}'::jsonb) order by q.n)
                    from (select n, 'p' || n as k from generate_series(1, 12) n) q
                    left join (select k, jsonb_object_agg(val, cant) as o
                                 from (select e.key as k, x.val, count(*) as cant
                                         from public.encuesta_respuestas r
                                         cross join lateral jsonb_each(r.respuestas) e
                                         cross join lateral jsonb_array_elements_text(case when jsonb_typeof(e.value) = 'array' then e.value else jsonb_build_array(e.value) end) x(val)
                                        group by e.key, x.val) g
                                group by k) c on c.k = q.k),
    'precio', (select jsonb_object_agg(pr.p::text, jsonb_build_object(
                  'si', (select count(*) from public.encuesta_respuestas r where r.precio_mostrado = pr.p and r.respuestas ->> 'p11' = 'si'),
                  'tal_vez', (select count(*) from public.encuesta_respuestas r where r.precio_mostrado = pr.p and r.respuestas ->> 'p11' = 'tal_vez'),
                  'no', (select count(*) from public.encuesta_respuestas r where r.precio_mostrado = pr.p and r.respuestas ->> 'p11' = 'no')))
                 from (values (99), (125), (199)) pr(p)),
    'cruce_personas_frecuencia', coalesce((select jsonb_object_agg(k, cant)
                 from (select (r.respuestas ->> 'p2') || '|' || (r.respuestas ->> 'p3') as k, count(*) as cant
                         from public.encuesta_respuestas r
                        where jsonb_typeof(r.respuestas -> 'p2') = 'string' and jsonb_typeof(r.respuestas -> 'p3') = 'string'
                        group by 1) z), '{}'::jsonb),
    'notas', case when coalesce(p_con_notas, true) then coalesce((select jsonb_agg(jsonb_build_object('creada', n.creada, 'nota', n.nota) order by n.creada desc, n.id)
                 from (select r.id, r.creada, r.nota from public.encuesta_respuestas r where nullif(trim(coalesce(r.nota, '')), '') is not null order by r.creada desc, r.id limit 200) n), '[]'::jsonb)
             else '[]'::jsonb end,
    'correos', coalesce((select jsonb_agg(jsonb_build_object('correo', m.correo, 'permiso', m.permiso, 'creada', m.creada) order by m.correo_confirmado desc, m.id)
                 from (select r.id, r.correo, r.permiso, r.creada, r.correo_confirmado from public.encuesta_respuestas r
                        where r.correo_confirmado is not null order by r.correo_confirmado desc, r.id limit 1000) m), '[]'::jsonb)
  ) into v;
  return v;
end $$;
revoke all on function public.admin_encuesta(boolean) from public, anon;
grant execute on function public.admin_encuesta(boolean) to authenticated;
