begin;
create extension if not exists pgtap with schema extensions;
select plan(13);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

select public.hacer_admin('a0000000-0000-4000-8000-000000000006');
-- una cuenta de prueba y una persona real
insert into auth.users (id, instance_id, aud, role, email, phone, raw_user_meta_data) values
 ('a0000000-0000-4000-8000-0000000000a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'robot@misan.test', '18095550091', '{"nombre":"Robot","apellido":"Prueba"}'),
 ('a0000000-0000-4000-8000-0000000000a2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'persona@ejemplo.com', '18095550092', '{"nombre":"Rosa","apellido":"Real"}');
select pg_temp.como('a0000000-0000-4000-8000-0000000000a1');
select public.reportar_problema('de la prueba');
select public.opinar(3::smallint, 'de la prueba');
select pg_temp.como('a0000000-0000-4000-8000-0000000000a2');
select public.reportar_problema('de una persona');
select public.opinar(5::smallint, 'de una persona');
reset role;
select is((select string_agg(texto || ':' || de_prueba, ',' order by texto) from public.reportes), 'de la prueba:true,de una persona:false', 'Se guarda al crear si es de prueba');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
-- (a) la de prueba no cuenta ni sale por defecto, y sí con p_con_prueba
select is((select reportes_personas || '/' || opiniones_7_dias from public.resumen_admin()), '1/1', 'resumen_admin cuenta solo a la persona real');
select is((select count(*)::int from public.reportes_para_revisar()), 1, 'reportes_para_revisar la oculta por defecto');
select is((select count(*)::int from public.reportes_para_revisar('abierto', 100, null, true)), 2, 'y sale con p_con_prueba');
-- (d) lo mismo con la opinión
select is((select count(*)::int from public.opiniones_para_revisar()) || '/' || (select cuantas from public.resumen_opiniones()) || '/' || (select count(*)::int from public.opiniones_para_revisar(200, true)) || '/' || (select cuantas from public.resumen_opiniones(true)), '1/1/2/2', 'Con las opiniones pasa igual');
-- (b) borrar la cuenta de prueba borra sus reportes y opiniones
reset role;
delete from auth.users where id = 'a0000000-0000-4000-8000-0000000000a1';
select is((select count(*)::int from public.reportes where texto = 'de la prueba'), 0, 'Al borrar la cuenta de prueba su reporte se va');
select is((select count(*)::int from public.opiniones where comentario = 'de la prueba'), 0, 'y su opinión');
-- (c) la persona real borra su cuenta: el reporte se queda, sin nombre, y sigue contando
delete from auth.users where id = 'a0000000-0000-4000-8000-0000000000a2';
select is((select count(*)::int from public.reportes where texto = 'de una persona' and persona_id is null), 1, 'El reporte de una persona real se queda');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select reportes_personas from public.resumen_admin()), 1, 'y sigue contando');
select is((select de_nombre from public.reportes_para_revisar() where texto = 'de una persona'), null, 'sin nombre');
select is((select de_prueba from public.reportes_para_revisar() where texto = 'de una persona'), false, 'y no se marca como de prueba');
reset role;
select is((select count(*)::int from public.opiniones where comentario = 'de una persona'), 0, 'La opinión sigue la regla del FK: se va con la cuenta (como hasta hoy)');
-- no se pueden marcar a mano
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ update public.reportes set de_prueba = true $$, '42501', null, 'Nadie cambia la marca a mano');
select * from finish();
rollback;
