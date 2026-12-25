-- Topes de subida por persona, correo de soporte y permisos de ayudas internas.

-- ===== 1. Subidas: topes por persona (día de Santo Domingo) y de espacio guardado =====
-- Como los demás topes: se le puede subir a una cuenta concreta en topes_personas.
insert into public.topes_limites (tipo, limite, descripcion) values
  ('archivos', 60, '60 fotos y comprobantes'),
  ('archivos_bytes', 15728640, '15 MB en fotos y comprobantes'),
  ('archivos_total', 314572800, '300 MB guardados');

create function public.topar_archivo() returns trigger language plpgsql security definer set search_path = '' as $$
declare v_carpeta text := split_part(new.name, '/', 1); v_p uuid; v_dia date := (now() at time zone 'America/Santo_Domingo')::date;
        v_tam bigint; r record; v_n bigint;
begin
  if new.bucket_id not in ('capturas', 'fotos') then return null; end if;
  if tg_op = 'UPDATE' then
    if new.bucket_id = old.bucket_id and new.metadata is not distinct from old.metadata then return null; end if;
  end if;
  if v_carpeta !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return null; end if;
  select pe.id into v_p from public.personas pe where pe.id = v_carpeta::uuid;
  if v_p is null then return null; end if;
  v_tam := coalesce((new.metadata ->> 'size')::bigint, 0);

  for r in
    select tl.tipo, coalesce(tp.limite, tl.limite) as limite, tl.descripcion
      from public.topes_limites tl left join public.topes_personas tp on tp.tipo = tl.tipo and tp.persona_id = v_p
     where tl.tipo in ('archivos', 'archivos_bytes', 'archivos_total')
     order by tl.tipo
  loop
    if r.tipo = 'archivos_total' then
      if v_tam > 0 then
        select coalesce(sum((o.metadata ->> 'size')::bigint), 0) into v_n from storage.objects o
         where o.bucket_id in ('capturas', 'fotos')
           and o.name collate "C" >= v_carpeta || '/' and o.name collate "C" < v_carpeta || '0';
        if v_n > r.limite then raise exception 'Llenaste tu espacio para fotos y comprobantes.'; end if;
      end if;
    else
      insert into public.topes_diarios as t (persona_id, dia, tipo, n)
      values (v_p, v_dia, r.tipo, case when r.tipo = 'archivos' then 1 else v_tam end)
      on conflict (persona_id, dia, tipo) do update set n = t.n + excluded.n returning t.n into v_n;
      if v_n > r.limite then
        raise exception 'Llegaste al tope de hoy (%). Mañana puedes seguir.', r.descripcion;
      end if;
    end if;
  end loop;
  return null;
end $$;
revoke all on function public.topar_archivo() from public, anon, authenticated;

-- «after»: con una subida que reemplaza, solo cuenta una vez.
create trigger misan_topes_al_subir after insert on storage.objects
  for each row execute function public.topar_archivo();
create trigger misan_topes_al_reemplazar after update of bucket_id, name, metadata on storage.objects
  for each row execute function public.topar_archivo();

-- ===== 2. El correo de la ficha es siempre el de la cuenta =====
revoke update (correo) on public.personas_privado from authenticated;
update public.personas_privado pp set correo = u.email from auth.users u
 where u.id = pp.persona_id and pp.correo is distinct from u.email;

create function public.copiar_correo() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.personas_privado set correo = new.email where persona_id = new.id;
  return new;
end $$;
revoke all on function public.copiar_correo() from public, anon, authenticated;
create trigger correo_cambiado after update of email on auth.users
  for each row when (old.email is distinct from new.email) execute function public.copiar_correo();

-- ===== 3. Ayudas internas: solo las usan otras funciones =====
revoke execute on function public.quien_corto(uuid), public.san_nombre(uuid), public.cuota_en(uuid, text) from authenticated;
