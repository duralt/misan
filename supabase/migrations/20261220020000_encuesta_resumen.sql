-- Resumen de la encuesta con filtros. Reemplaza admin_encuesta(boolean) por una versión con 4 parámetros (todos con valor por defecto).
-- Conjunto base (se usa para TODO lo que devuelve): 1) sin origen 'prueba' salvo p_con_prueba; 2) una sola fila por correo confirmado
-- (minúsculas; gana la de correo_confirmado más reciente, luego creada); 3) p_solo_confirmadas; 4) p_grupo (todos | con_san | sin_san).
-- La regla 2 se aplica antes de 3 y 4. 'de_prueba' cuenta las filas origen 'prueba' de toda la tabla.
drop function public.admin_encuesta(boolean);

create function public.admin_encuesta(p_con_notas boolean default true, p_solo_confirmadas boolean default false, p_grupo text default 'todos', p_con_prueba boolean default false) returns jsonb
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
                         from (values (99), (125), (199)) pr(p) order by pr.p) t),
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
revoke all on function public.admin_encuesta(boolean, boolean, text, boolean) from public, anon;
grant execute on function public.admin_encuesta(boolean, boolean, text, boolean) to authenticated;
