-- Encuesta: los precios que se enseñan pasan a ser RD$125, RD$150 y RD$199 (antes 99, 125 y 199).
-- RD$99 se sigue aceptando y contando para no perder las respuestas que ya lo traen; la página ya no lo enseña.
do $$ declare c text; begin
  for c in select conname from pg_constraint
            where conrelid = 'public.encuesta_respuestas'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%precio_mostrado%' loop
    execute format('alter table public.encuesta_respuestas drop constraint %I', c);
  end loop;
end $$;
alter table public.encuesta_respuestas add constraint encuesta_respuestas_precio_mostrado_check check (precio_mostrado in (99, 125, 150, 199));

create or replace function public.encuesta_guardar(p_id uuid, p_respuestas jsonb, p_precio integer, p_nota text, p_terminada boolean, p_origen text) returns jsonb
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
  if p_precio is not null and p_precio not in (99, 125, 150, 199) then raise exception 'ENCUESTA_PRECIO'; end if;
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

create or replace function public.admin_encuesta(p_con_notas boolean default true, p_solo_confirmadas boolean default false, p_grupo text default 'todos', p_con_prueba boolean default false) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v jsonb; v_grupo text := coalesce(p_grupo, 'todos');
begin
  perform public.admin_exigir('reportes', 1::smallint);
  if v_grupo not in ('todos', 'con_san', 'sin_san') then raise exception 'ENCUESTA_GRUPO'; end if;
  with sin_prueba as (
    select r.*, case when r.correo_confirmado is not null and r.correo is not null
                     then row_number() over (partition by lower(r.correo) order by r.correo_confirmado desc, r.creada desc, r.id)
                     else 1 end as rn
      from public.encuesta_respuestas r
     where coalesce(p_con_prueba, false) or r.origen is distinct from 'prueba'
  ), base as (
    select s.* from sin_prueba s
     where s.rn = 1
       and (not coalesce(p_solo_confirmadas, false) or s.correo_confirmado is not null)
       and (v_grupo = 'todos'
            or (v_grupo = 'con_san' and s.respuestas ->> 'p1' in ('organizo', 'participo', 'ambos'))
            or (v_grupo = 'sin_san' and s.respuestas ->> 'p1' like 'nunca%'))
  )
  select jsonb_build_object(
    'filtro', jsonb_build_object('solo_confirmadas', coalesce(p_solo_confirmadas, false), 'grupo', v_grupo, 'con_prueba', coalesce(p_con_prueba, false)),
    'repetidas_quitadas', (select count(*) from sin_prueba where rn > 1),
    'de_prueba', (select count(*) from public.encuesta_respuestas where origen = 'prueba'),
    'origenes', coalesce((select jsonb_object_agg(o, c) from (select coalesce(b.origen, '(sin origen)') as o, count(*) as c from base b group by 1) z), '{}'::jsonb),
    'por_dia', coalesce((select jsonb_agg(jsonb_build_object('dia', d.dia, 'n', d.n) order by d.dia)
                 from (select to_char((b.creada at time zone 'America/Santo_Domingo')::date, 'YYYY-MM-DD') as dia, count(*) as n
                         from base b
                        where (b.creada at time zone 'America/Santo_Domingo')::date >= (now() at time zone 'America/Santo_Domingo')::date - 29
                        group by 1) d), '[]'::jsonb),
    'total', (select count(*) from base),
    'terminadas', (select count(*) from base where terminada),
    'con_correo', (select count(*) from base where correo_confirmado is not null),
    'con_permiso', (select count(*) from base where correo_confirmado is not null and permiso),
    'ultimos_7_dias', (select count(*) from base where creada >= now() - interval '7 days'),
    'preguntas', (select jsonb_object_agg(q.k, coalesce(c.o, '{}'::jsonb) order by q.n)
                    from (select n, 'p' || n as k from generate_series(1, 12) n) q
                    left join (select k, jsonb_object_agg(val, cant) as o
                                 from (select e.key as k, x.val, count(*) as cant
                                         from base r
                                         cross join lateral jsonb_each(r.respuestas) e
                                         cross join lateral jsonb_array_elements_text(case when jsonb_typeof(e.value) = 'array' then e.value else jsonb_build_array(e.value) end) x(val)
                                        group by e.key, x.val) g
                                group by k) c on c.k = q.k),
    'precio', (select jsonb_object_agg(t.p::text, jsonb_build_object('si', t.si, 'tal_vez', t.tv, 'no', t.no, 'total', t.si + t.tv + t.no))
                 from (select pr.p,
                              (select count(*) from base r where r.precio_mostrado = pr.p and r.respuestas ->> 'p11' = 'si') as si,
                              (select count(*) from base r where r.precio_mostrado = pr.p and r.respuestas ->> 'p11' = 'tal_vez') as tv,
                              (select count(*) from base r where r.precio_mostrado = pr.p and r.respuestas ->> 'p11' = 'no') as no
                         from (values (99), (125), (150), (199)) pr(p) order by pr.p) t),
    'cruce_personas_frecuencia', coalesce((select jsonb_object_agg(k, cant)
                 from (select (r.respuestas ->> 'p2') || '|' || (r.respuestas ->> 'p3') as k, count(*) as cant
                         from base r
                        where jsonb_typeof(r.respuestas -> 'p2') = 'string' and jsonb_typeof(r.respuestas -> 'p3') = 'string'
                        group by 1) z), '{}'::jsonb),
    'notas', case when coalesce(p_con_notas, true) then coalesce((select jsonb_agg(jsonb_build_object('creada', n.creada, 'nota', n.nota) order by n.creada desc, n.id)
                 from (select r.id, r.creada, r.nota from base r where nullif(trim(coalesce(r.nota, '')), '') is not null order by r.creada desc, r.id limit 200) n), '[]'::jsonb)
             else '[]'::jsonb end,
    'correos', coalesce((select jsonb_agg(jsonb_build_object('correo', m.correo, 'permiso', m.permiso, 'creada', m.creada) order by m.correo_confirmado desc, m.id)
                 from (select r.id, r.correo, r.permiso, r.creada, r.correo_confirmado from base r
                        where r.correo_confirmado is not null order by r.correo_confirmado desc, r.id limit 1000) m), '[]'::jsonb)
  ) into v;
  return v;
end $$;
