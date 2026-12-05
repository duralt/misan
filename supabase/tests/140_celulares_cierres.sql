begin;
create extension if not exists pgtap with schema extensions;
select plan(28);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  if p is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
  else
    perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
    perform set_config('role', 'authenticated', true);
  end if;
end $f$;

-- Teléfonos: rechazos nuevos
select is(public.normalizar_telefono('+1 809 555 00'), null, '«+1» con 8 cifras se rechaza');
select is(public.normalizar_telefono('+1809555000'), null, '«+1» con 9 cifras se rechaza');
select is(public.normalizar_telefono('++34612345678'), null, '«++» se rechaza');
select is(public.normalizar_telefono('1+8095550002'), null, 'Un «+» que no está al principio se rechaza');
select is(public.normalizar_telefono('+34 612 345 67a'), null, 'Con letras se rechaza');
select is(public.normalizar_telefono('+1 809 555 0002'), '+18095550002', '«+1» con 10 cifras vale');
select is(public.normalizar_telefono('+34 612 345 678'), '+34612345678', 'Otros países siguen valiendo');
select is(public.normalizar_telefono_cuenta('180955500'), null, 'La cuenta con 1 y 8 cifras tampoco vale');
select is(public.normalizar_telefono_cuenta('18095550002'), '+18095550002', 'La cuenta con 1 y 10 cifras vale');

-- Teléfono sin validar no enlaza ni acepta, con un número de fuera
insert into auth.users (id, instance_id, aud, role, email, phone, raw_user_meta_data)
values ('a0000000-0000-4000-8000-000000000104', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pepe@misan.test', '34699999999', '{"nombre":"Pepe","apellido":"Prueba"}');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.v', public.crear_san('{"nombre":"Sin validar","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":500,"cupo":2,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select lives_ok($$ select public.invitar(current_setting('t.v')::uuid, 'Pepe Prueba', '+34 699 999 999', 1) $$, 'Se invita a un número de fuera sin validar');
select is((select persona_id from public.miembros where san_id = current_setting('t.v')::uuid and nombre = 'Pepe Prueba'), null::uuid, 'No se enlaza a una cuenta sin validar');
select pg_temp.como('a0000000-0000-4000-8000-000000000104');
select throws_ok($$ select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.v')::uuid and nombre = 'Pepe Prueba'), true) $$,
  'P0001', 'Esa invitación no es tuya', 'Y esa cuenta no puede aceptar');

-- pedido_por: solo lo pone el servidor
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.f', public.crear_san('{"nombre":"Etiquetas","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"primer_pago":"2027-12-06","mis_numeros":2}'::jsonb)::text, true);
select public.armar_san(current_setting('t.f')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
    '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2,"pedido":true}]},{"nombre":"Darío Prueba","telefono":"809-555-0002","numeros":2,"cobros":[{"n":2,"numeros":2,"pedido":true}]}]'::jsonb);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.f')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.rep', (
  select jsonb_agg(jsonb_build_object('n', f.n, 'fecha', f.fecha, 'cobros', (
      select jsonb_agg(jsonb_build_object('miembro', c.miembro_id, 'numeros', c.numeros, 'via', c.via, 'pedido', c.pedido, 'pedido_por', 'persona'))
        from public.cobros c where c.fecha_id = f.id)) order by f.n)
    from public.fechas f where f.san_id = current_setting('t.f')::uuid)::text, true);
select lives_ok($$ select public.guardar_reparto(current_setting('t.f')::uuid, current_setting('t.rep')::jsonb) $$, 'Quien organiza manda «persona» en guardar_reparto');
reset role;
select is((select count(*)::int from public.cobros c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.f')::uuid and c.pedido_por = 'organiza'), 2, 'Y los dos turnos quedan «organiza»');
-- uno que de verdad eligió la persona se conserva si llega idéntico
update public.cobros set pedido_por = 'persona' where miembro_id = (select id from public.miembros where san_id = current_setting('t.f')::uuid and nombre = 'Darío Prueba');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.guardar_reparto(current_setting('t.f')::uuid, current_setting('t.rep')::jsonb) $$, 'Se reenvía igual');
reset role;
select is((select c.pedido_por from public.cobros c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.f')::uuid and m.nombre = 'Darío Prueba'), 'persona', 'Un «persona» idéntico se conserva');
select set_config('t.rep2', (
  select jsonb_agg(jsonb_build_object('n', f.n, 'fecha', f.fecha, 'cobros', (
      select jsonb_agg(jsonb_build_object('miembro', case when m.rol = 'organizadora' then (select id from public.miembros where san_id = f.san_id and nombre = 'Darío Prueba')
                                                                   else (select id from public.miembros where san_id = f.san_id and rol = 'organizadora') end,
                                          'numeros', c.numeros, 'via', c.via, 'pedido', c.pedido, 'pedido_por', 'persona'))
        from public.cobros c join public.miembros m on m.id = c.miembro_id where c.fecha_id = f.id)) order by f.n)
    from public.fechas f where f.san_id = current_setting('t.f')::uuid)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.guardar_reparto(current_setting('t.f')::uuid, current_setting('t.rep2')::jsonb) $$, 'Quien organiza le cambia la fecha a ese turno');
reset role;
select is((select c.pedido_por from public.cobros c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting('t.f')::uuid and m.nombre = 'Darío Prueba'), 'organiza', 'Con la fecha cambiada pasa a «organiza»');

-- La huella no cuenta las etiquetas
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.sortear_reparto(current_setting('t.f')::uuid);
reset role;
update public.cobros set pedido_por = 'persona' where miembro_id = (select id from public.miembros where san_id = current_setting('t.f')::uuid and nombre = 'Darío Prueba');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.sortear_reparto(current_setting('t.f')::uuid) $$, 'P0001', 'Este san ya se sorteó con esta lista.', 'Cambiar solo la etiqueta no permite sortear otra vez');
select is((select count(*)::int from jsonb_array_elements(public.ver_sorteo(current_setting('t.f')::uuid) -> 'movimientos') x where x ->> 'tipo' = 'pedido_por'), 1, 'Pero el cambio de etiqueta queda anotado');
select is(public.repetir_sorteo(current_setting('t.f')::uuid) ->> 'estado', 'movido', 'Y repetir_sorteo no dice «igual» (ni «lista_cambiada»)');
-- un sorteo guardado antes de esta migración (huella e entrada sin pedido_por) tampoco se repite con la misma lista
reset role;
set local session_replication_role = replica;
update public.sorteos set entrada = jsonb_set(entrada, '{fijos}', (select jsonb_agg(x - 'pedido_por') from jsonb_array_elements(entrada -> 'fijos') x)),
                          fuera = (select jsonb_agg(x - 'pedido_por') from jsonb_array_elements(fuera) x)
 where san_id = current_setting('t.f')::uuid;
set local session_replication_role = origin;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.sortear_reparto(current_setting('t.f')::uuid) $$, 'P0001', 'Este san ya se sorteó con esta lista.', 'Con un sorteo viejo (sin etiquetas) la misma lista tampoco se sortea otra vez');
select lives_ok($$ select public.activar_san(current_setting('t.f')::uuid) $$, 'La etiqueta no impide activar');
-- un sorteo guardado antes (entrada sin pedido_por) tampoco se puede repetir con la misma lista
reset role;

-- sorteos.hecho_por ya no bloquea borrar a una persona
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data)
values ('a0000000-0000-4000-8000-000000000105', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'sorteador@misan.test', '{"nombre":"Sorteador","apellido":"Prueba"}');
insert into public.sorteos (san_id, clave, semilla, resultado, hecho_por) values (current_setting('t.v')::uuid, 'X', 'otra', '[]', 'a0000000-0000-4000-8000-000000000105');
select is((select hecho_por_nombre from public.sorteos where semilla = 'otra'), 'Sorteador Prueba', 'El sorteo guarda el nombre de quien lo hizo');
select lives_ok($$ delete from public.personas where id = 'a0000000-0000-4000-8000-000000000105' $$, 'Se borra a quien hizo un sorteo');
select is((select hecho_por from public.sorteos where semilla = 'otra'), null::uuid, 'El sorteo queda con hecho_por en null');
select is((select hecho_por_nombre from public.sorteos where semilla = 'otra'), 'Sorteador Prueba', 'Y conserva el nombre');
select throws_ok($$ update public.sorteos set clave = 'Y' where semilla = 'otra' $$, 'P0001', 'Un sorteo guardado no se puede cambiar', 'Lo demás sigue sin poder cambiarse');

select * from finish();
rollback;
