begin;
create extension if not exists pgtap with schema extensions;
select plan(39);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- Marisol (06) organiza; Darío (02) entra con la clave; Junior (03) está invitado; Yokasta (01) es de afuera.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Borrable","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":5,"primer_pago":"2027-12-06","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.clave', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.clave'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.invitar(current_setting('t.s')::uuid, 'Junior', '809-555-0003', 1);
select set_config('t.sa', public.invitar(current_setting('t.s')::uuid, 'Sin app', null, 1, true)::text, true);
select set_config('t.m2', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000002'), true);
select set_config('t.m6', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and rol = 'organizadora'), true);

-- quitar_miembro
select throws_ok($$ select public.quitar_miembro(current_setting('t.m6')::uuid) $$, 'P0001', 'No puedes quitarte a ti mismo: borra el san si ya no va.', 'Quien organiza no se quita a sí mismo');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.quitar_miembro(current_setting('t.m2')::uuid) $$, 'P0001', 'Solo quien organiza quita a alguien del san', 'Un miembro no quita a nadie');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.quitar_miembro(current_setting('t.sa')::uuid) $$, 'Quita a una persona sin la app');
select lives_ok($$ select public.quitar_miembro(current_setting('t.m2')::uuid) $$, 'Quita a quien YA entró');
select is((select count(*)::int from public.miembros where id in (current_setting('t.m2')::uuid, current_setting('t.sa')::uuid)), 0, 'Las dos filas ya no están');
reset role;
select is((select texto from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000002' and tipo = 'quitado_del_san'), 'Marisol C. te quitó de Borrable', 'Quien tiene cuenta recibe el aviso');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s')::uuid), 2, 'Quedan Marisol y Junior (invitado)');

-- salir_del_san
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.clave'), 1);
select lives_ok($$ select public.salir_del_san(current_setting('t.s')::uuid) $$, 'Darío se sale del san en formación');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000002'), 0, 'y su fila ya no está');
reset role;
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000006' and tipo = 'miembro_salio' and texto = 'Darío S. salió de Borrable'), 1, 'Quien organiza recibe «salió de»');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.salir_del_san(current_setting('t.s')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Salir dos veces se niega');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.salir_del_san(current_setting('t.s')::uuid) $$, 'P0001', 'Tú organizas este san: bórralo si ya no va.', 'Quien organiza no sale: borra');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.salir_del_san(current_setting('t.s')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Una cuenta de afuera tampoco');
select throws_ok($$ select public.quitar_miembro(current_setting('t.m6')::uuid) $$, 'P0001', 'Solo quien organiza quita a alguien del san', 'ni quita');

-- cambiar_san
select throws_ok($$ select public.cambiar_san(current_setting('t.s')::uuid, 'Intruso') $$, 'P0001', 'Solo quien organiza cambia el san', 'Una cuenta de afuera no cambia el san');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.cambiar_san(current_setting('t.s')::uuid, null, 1) $$, 'P0001', 'Solo quien organiza cambia el san', 'Un miembro tampoco');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.cambiar_san(current_setting('t.s')::uuid) $$, 'P0001', 'No hay nada que cambiar.', 'Sin nada que cambiar, se avisa');
select throws_ok($$ select public.cambiar_san(current_setting('t.s')::uuid, repeat('x', 61)) $$, 'P0001', 'Ponle un nombre al san (hasta 60 letras)', 'El nombre va hasta 60 letras');
select throws_ok($$ select public.cambiar_san(current_setting('t.s')::uuid, '  ') $$, 'P0001', 'Ponle un nombre al san (hasta 60 letras)', 'y no puede quedar vacío');
select throws_ok($$ select public.cambiar_san(current_setting('t.s')::uuid, null, 0) $$, 'P0001', 'La cuota tiene que ser mayor que cero', 'La cuota es mayor que cero');
select lives_ok($$ select public.cambiar_san(current_setting('t.s')::uuid, '  Nuevo nombre ') $$, 'Cambia el nombre');
select is((select nombre from public.sanes where id = current_setting('t.s')::uuid), 'Nuevo nombre', 'recortado');
select is((select count(*)::int from public.notificaciones where tipo = 'cuota_cambiada'), 0, 'Cambiar solo el nombre no avisa de cuota');
select lives_ok($$ select public.cambiar_san(current_setting('t.s')::uuid, null, 1500) $$, 'Cambia la cuota');
select is((select cuota from public.sanes where id = current_setting('t.s')::uuid), 1500, 'queda en 1500');
reset role;
select is((select texto from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000003' and tipo = 'cuota_cambiada'), 'Marisol C. cambió la cuota de Nuevo nombre a RD$1,500', 'Junior (con cuenta) recibe el aviso');
select is((select count(*)::int from public.notificaciones where tipo = 'cuota_cambiada' and persona_id = 'a0000000-0000-4000-8000-000000000006'), 0, 'y quien organiza no se avisa a sí mismo');


-- borrar_san
reset role;
insert into public.borradores (persona_id, nombre, datos, san_id) values ('a0000000-0000-4000-8000-000000000006', 'Ligado', '{}', current_setting('t.s')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.borrar_san(current_setting('t.s')::uuid) $$, 'P0001', 'Solo quien organiza borra el san', 'Un miembro no borra el san');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.borrar_san(current_setting('t.s')::uuid) $$, 'Quien organiza borra el san en formación');
select is((select count(*)::int from public.sanes where id = current_setting('t.s')::uuid), 0, 'El san ya no está');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s')::uuid), 0, 'ni sus miembros');
reset role;
select is((select count(*)::int from public.borradores where nombre = 'Ligado'), 0, 'ni el borrador ligado');
select is((select texto from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000003' and tipo = 'san_borrado'), 'Marisol C. borró el san Nuevo nombre', 'Junior recibe el aviso');
select is((select count(*)::int from public.notificaciones where tipo = 'san_borrado'), 1, 'Solo quien tenía cuenta y no organiza');

-- un san que ya empezó
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.a', public.crear_san('{"nombre":"Andando","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"primer_pago":"2027-12-06","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.ca', (select clave from public.sanes where id = current_setting('t.a')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.ca'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.sortear_reparto(current_setting('t.a')::uuid);
select public.activar_san(current_setting('t.a')::uuid);
select throws_ok($$ select public.borrar_san(current_setting('t.a')::uuid) $$, 'P0001', 'Este san ya empezó: no se puede borrar.', 'Un san que ya empezó no se borra');
select throws_ok($$ select public.cambiar_san(current_setting('t.a')::uuid, null, 2000) $$, 'P0001', 'El san ya empezó: ya no se cambia la cuota.', 'ni cambia su cuota');
select lives_ok($$ select public.cambiar_san(current_setting('t.a')::uuid, 'Sigue andando') $$, 'pero sí el nombre');
select throws_ok($$ select public.quitar_miembro((select id from public.miembros where san_id = current_setting('t.a')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000002')) $$, 'P0001', 'El san ya empezó: no se quita a nadie.', 'ni quita a nadie');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.salir_del_san(current_setting('t.a')::uuid) $$, 'P0001', 'Este san ya empezó: pide salir desde el san.', 'Un miembro no sale por aquí: usa pedir_salida');
select * from finish();
rollback;
