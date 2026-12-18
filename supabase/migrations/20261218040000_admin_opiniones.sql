-- Opiniones para el panel completo (sección «reportes», nivel 1, con segundo paso), como admin_reportes.
-- Más nuevas primero; sin cuentas de prueba salvo p_con_prueba, y TODOS los totales respetan ese filtro.
-- p_limite se acota a 1–200 y p_desde a ≥ 0 (igual que admin_reportes).
create function public.admin_opiniones(p_limite integer default 50, p_desde integer default 0, p_con_prueba boolean default false) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_l int := greatest(1, least(coalesce(p_limite, 50), 200)); v_d int := greatest(0, coalesce(p_desde, 0)); v_p boolean := coalesce(p_con_prueba, false); v jsonb;
begin
  perform public.admin_exigir('reportes', 1::smallint);
  select jsonb_build_object(
    'total', t.total,
    'promedio', t.promedio,
    'por_puntaje', jsonb_build_object('1', t.p1, '2', t.p2, '3', t.p3, '4', t.p4, '5', t.p5),
    'ultimos_7_dias', t.ult7,
    'filas', coalesce((select jsonb_agg(jsonb_build_object(
        'id', x.id, 'creado', x.creado, 'puntaje', x.puntaje, 'comentario', x.comentario, 'momento', x.momento, 'version', x.version,
        'persona', jsonb_build_object('id', x.persona_id, 'nombre', x.nombre), 'de_prueba', x.de_prueba)
        order by x.creado desc, x.id)
      from (select o.id, o.creado, o.puntaje, o.comentario, o.momento, o.version, o.persona_id, public.es_cuenta_de_prueba(o.persona_id) as de_prueba,
                   nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '') as nombre
              from public.opiniones o left join public.personas pe on pe.id = o.persona_id
             where v_p or not public.es_cuenta_de_prueba(o.persona_id)
             order by o.creado desc, o.id limit v_l offset v_d) x), '[]'::jsonb)) into v
    from (select count(*)::int as total, round(avg(o.puntaje), 2) as promedio,
                 (count(*) filter (where o.puntaje = 1))::int as p1, (count(*) filter (where o.puntaje = 2))::int as p2,
                 (count(*) filter (where o.puntaje = 3))::int as p3, (count(*) filter (where o.puntaje = 4))::int as p4,
                 (count(*) filter (where o.puntaje = 5))::int as p5,
                 (count(*) filter (where o.creado >= now() - interval '7 days'))::int as ult7
            from public.opiniones o where v_p or not public.es_cuenta_de_prueba(o.persona_id)) t;
  return v;
end $$;
revoke all on function public.admin_opiniones(integer, integer, boolean) from public, anon;
grant execute on function public.admin_opiniones(integer, integer, boolean) to authenticated;
