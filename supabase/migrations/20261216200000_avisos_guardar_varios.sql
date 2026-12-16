-- Avisos: el tope por persona sube a 100 y el back office guarda el bloque «Límites» de una sola vez.
--
-- A. admin_avisos_guardar: igual que la de 20261215090000_avisos_panel.sql; solo cambia la rama wa_tope_destino (1 a 100 en vez de 1 a 20).
--    wa_tope_destino() (lectura) no recorta: acepta hasta 4 cifras y, si la clave no existe, vale 6. No se toca.
-- B. admin_avisos_guardar_varios: guarda varios ajustes en UNA transacción (todo o nada). El back office guarda el bloque «Límites» con un
--    solo botón; cada cambio sigue anotándose en la bitácora por separado, porque cada uno pasa por admin_avisos_guardar.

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

create or replace function public.admin_avisos_guardar_varios(p_cambios jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  perform public.admin_exigir('avisos', 2::smallint);
  if p_cambios is null or jsonb_typeof(p_cambios) <> 'object' then raise exception 'dato_invalido'; end if;
  if (select count(*) from jsonb_object_keys(p_cambios)) not between 1 and 8 then raise exception 'dato_invalido'; end if;
  if exists (select 1 from jsonb_each(p_cambios) e where jsonb_typeof(e.value) <> 'string') then raise exception 'dato_invalido'; end if;
  for r in select e.key, e.value from jsonb_each_text(p_cambios) e order by e.key loop
    perform public.admin_avisos_guardar(r.key, r.value);
  end loop;
end $$;

revoke all on function public.admin_avisos_guardar_varios(jsonb) from public, anon, authenticated, service_role;
grant execute on function public.admin_avisos_guardar_varios(jsonb) to authenticated;
