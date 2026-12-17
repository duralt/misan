-- Reporte de fallo de quien todavía no ha entrado (pide su código por correo): reportar_problema exige sesión y a anon se le niega.
-- Esta función es una puerta abierta a cualquiera: solo guarda errores técnicos (origen 'error') sin persona y con topes generales.
-- Los topes cuentan solo los reportes sin persona; el tope por persona (usar_tope) no aplica porque no hay persona.
-- Las filas quedan con de_prueba = false (no hay cuenta que mirar) y cuentan en errores_app del resumen; reportes_para_revisar y admin_reportes ya aceptan persona nula.
create function public.reportar_fallo_sin_sesion(p_detalle text, p_pantalla text default null, p_version text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare v_d text := nullif(trim(coalesce(p_detalle, '')), '');
begin
  if v_d is null then raise exception 'Falta el detalle del error'; end if;
  if char_length(v_d) > 2000 then raise exception 'El detalle es muy largo (máximo 2000 letras)'; end if;
  if char_length(coalesce(p_pantalla, '')) > 80 then raise exception 'El nombre de la pantalla es muy largo'; end if;
  if char_length(coalesce(p_version, '')) > 20 then raise exception 'La versión es muy larga'; end if;
  -- Puerta abierta a cualquiera: topes generales para que nadie la use para llenar la tabla. Si se pasan, no se guarda y no se avisa.
  if (select count(*) from public.reportes r where r.persona_id is null and r.origen = 'error' and r.creado > now() - interval '1 minute') >= 10 then return; end if;
  if (select count(*) from public.reportes r where r.persona_id is null and r.origen = 'error' and r.creado > now() - interval '1 day') >= 300 then return; end if;
  insert into public.reportes (persona_id, texto, pantalla, version, detalle, origen)
  values (null, '(antes de entrar)', nullif(trim(p_pantalla), ''), nullif(trim(p_version), ''), v_d, 'error');
end $$;
revoke all on function public.reportar_fallo_sin_sesion(text, text, text) from public;
grant execute on function public.reportar_fallo_sin_sesion(text, text, text) to anon, authenticated;

-- admin_reportes: la definición vigente (20261214180000_back_office.sql) más 'detalle' y 'origen' en cada fila.
create or replace function public.admin_reportes(p_estado text default 'abierto', p_limite integer default 50, p_desde integer default 0) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_e text := nullif(trim(coalesce(p_estado, '')), ''); v_l int := greatest(1, least(coalesce(p_limite, 50), 200)); v_d int := greatest(0, coalesce(p_desde, 0)); v jsonb;
begin
  perform public.admin_exigir('reportes', 1::smallint);
  if p_estado is not null and (v_e is null or v_e not in ('abierto', 'visto', 'resuelto')) then raise exception 'dato_invalido'; end if;
  select jsonb_build_object(
    'total', (select count(*) from public.reportes r where v_e is null or r.estado = v_e),
    'filas', coalesce((select jsonb_agg(jsonb_build_object(
        'id', x.id, 'creado', x.creado, 'texto', x.texto, 'pantalla', x.pantalla, 'version', x.version, 'estado', x.estado,
        'nota_interna', x.nota_interna, 'persona', jsonb_build_object('id', x.persona_id, 'nombre', x.nombre), 'de_prueba', x.de_prueba,
        'detalle', x.detalle, 'origen', x.origen)
        order by x.creado desc, x.id)
      from (select r.id, r.creado, r.texto, r.pantalla, r.version, r.estado, r.nota_interna, r.persona_id, r.de_prueba, r.detalle, r.origen,
                   nullif(trim(coalesce(pe.nombre, '') || ' ' || coalesce(pe.apellido, '')), '') as nombre
              from public.reportes r left join public.personas pe on pe.id = r.persona_id
             where v_e is null or r.estado = v_e
             order by r.creado desc, r.id limit v_l offset v_d) x), '[]'::jsonb)) into v;
  return v;
end $$;
