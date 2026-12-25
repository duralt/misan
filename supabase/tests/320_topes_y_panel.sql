-- Topes de subida por persona, correo de la cuenta y ayudas internas. Todo inventado.
begin;
create extension if not exists pgtap with schema extensions;
select plan(19);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.sube(n int, nombre text, tam int default 1000, caja text default 'capturas') returns void language sql as $$
  insert into storage.objects (bucket_id, name, owner, metadata)
  values (caja, pg_temp.p(n)::text || '/' || nombre, pg_temp.p(n), jsonb_build_object('size', tam)) $$;
create function pg_temp.cuenta(quien int, t text) returns integer language sql security definer as $$
  select coalesce((select d.n from public.topes_diarios d where d.persona_id = pg_temp.p(quien) and d.tipo = t
                      and d.dia = (now() at time zone 'America/Santo_Domingo')::date), 0) $$;

-- ===== Valores =====
select is((select string_agg(tipo || '=' || limite, ',' order by tipo) from public.topes_limites where tipo like 'archivos%'),
  'archivos=60,archivos_bytes=15728640,archivos_total=314572800', 'Los topes de subida');

-- ===== Cantidad por día =====
select pg_temp.como(pg_temp.p(1));
select lives_ok($$ select pg_temp.sube(1, 'n' || g || '.jpg') from generate_series(1, 60) g $$, 'Sesenta archivos en un día pasan');
select throws_ok($$ select pg_temp.sube(1, 'n61.jpg') $$, 'P0001',
  'Llegaste al tope de hoy (60 fotos y comprobantes). Mañana puedes seguir.', 'El 61 se niega');
select is(pg_temp.cuenta(1, 'archivos'), 60, 'El rechazado no cuenta');
select throws_ok($$ select pg_temp.sube(1, 'f.jpg', 1000, 'fotos') $$, 'P0001', null, 'El tope es uno para los dos almacenes');
select pg_temp.como(pg_temp.p(2));
select lives_ok($$ select pg_temp.sube(2, 'a.jpg') $$, 'Otra persona sigue subiendo');

-- Ayer no cuenta.
reset role;
update public.topes_diarios set dia = dia - 1 where persona_id = pg_temp.p(1);
select pg_temp.como(pg_temp.p(1));
select lives_ok($$ select pg_temp.sube(1, 'hoy.jpg') $$, 'Al otro día puede seguir');

-- ===== Peso por día (con ajuste por persona) =====
reset role;
insert into public.topes_personas values (pg_temp.p(3), 'archivos_bytes', 5000);
select pg_temp.como(pg_temp.p(3));
select lives_ok($$ select pg_temp.sube(3, 'a.jpg', 3000), pg_temp.sube(3, 'f.jpg', 2000, 'fotos') $$, 'Justo en el tope de peso pasa');
select throws_ok($$ select pg_temp.sube(3, 'b.jpg', 1) $$, 'P0001',
  'Llegaste al tope de hoy (15 MB en fotos y comprobantes). Mañana puedes seguir.', 'Un byte más se niega');
-- Reemplazar una foto también es subir.
select throws_ok($$ update storage.objects set metadata = '{"size":2500}' where bucket_id = 'fotos' and name = pg_temp.p(3)::text || '/f.jpg' $$,
  'P0001', null, 'Reemplazar cuenta para el tope del día');

-- ===== Espacio total =====
reset role;
insert into public.topes_personas values (pg_temp.p(4), 'archivos_total', 5000);
select pg_temp.como(pg_temp.p(4));
select lives_ok($$ select pg_temp.sube(4, 'a.jpg', 3000), pg_temp.sube(4, 'f.jpg', 2000, 'fotos') $$, 'Justo en el espacio total pasa');
select throws_ok($$ select pg_temp.sube(4, 'b.jpg', 1) $$, 'P0001', 'Llenaste tu espacio para fotos y comprobantes.', 'Pasado el espacio se niega');
reset role;
update public.topes_diarios set dia = dia - 1 where persona_id = pg_temp.p(4);
select pg_temp.como(pg_temp.p(4));
select throws_ok($$ select pg_temp.sube(4, 'c.jpg', 1) $$, 'P0001', 'Llenaste tu espacio para fotos y comprobantes.', 'y no se renueva al otro día');
-- Cambiar solo el dueño (al borrar la cuenta) no cuenta.
reset role;
select lives_ok($$ update storage.objects set owner = null where name like pg_temp.p(1)::text || '/%' $$, 'Soltar el dueño no cuenta como subida');

-- ===== Correo =====
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ update public.personas_privado set correo = 'otra@ejemplo.org' where persona_id = auth.uid() $$, '42501', null, 'El correo no se escribe a mano');
reset role;
update auth.users set email = 'nuevo@ejemplo.org' where id = pg_temp.p(5);
select is((select correo from public.personas_privado where persona_id = pg_temp.p(5)), 'nuevo@ejemplo.org', 'Sigue al correo de la cuenta');

-- ===== Ayudas internas =====
select is(has_function_privilege('authenticated', 'public.quien_corto(uuid)', 'execute'), false, 'quien_corto es interna');
select is(has_function_privilege('authenticated', 'public.san_nombre(uuid)', 'execute'), false, 'san_nombre es interna');
select is(has_function_privilege('authenticated', 'public.cuota_en(uuid, text)', 'execute'), false, 'cuota_en es interna');

select * from finish();
rollback;
