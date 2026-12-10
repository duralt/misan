begin;
create extension if not exists pgtap with schema extensions;
select plan(22);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);
select pg_temp.como(pg_temp.p(6));

-- crear
select set_config('t.s', public.crear_san('{"nombre":"Tope","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":10,"numeros_por_fecha":5,"orden":"a_mano","primer_pago":"2027-06-07","mis_numeros":1,"entran_solos":true,"tope_personas":5}'::jsonb)::text, true);
select is((select tope_personas from public.sanes where id = current_setting('t.s')::uuid), 5, 'Un san de 10 con tope de 5 personas se crea');
select throws_ok($$ select public.crear_san('{"nombre":"X","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":10,"primer_pago":"2027-06-07","mis_numeros":1,"tope_personas":1}'::jsonb) $$, 'P0001', 'El tope de personas va de 2 a 10', 'Tope 1: no');
select throws_ok($$ select public.crear_san('{"nombre":"X","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":10,"primer_pago":"2027-06-07","mis_numeros":1,"tope_personas":11}'::jsonb) $$, 'P0001', 'El tope de personas va de 2 a 10', 'Más de lo que caben: no');
select throws_ok($$ select public.crear_san('{"nombre":"X","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":100,"primer_pago":"2027-06-07","mis_numeros":1,"tope_personas":101}'::jsonb) $$, 'P0001', 'El tope de personas va de 2 a 100', 'Tope 101: no');
select lives_ok($$ select public.crear_san('{"nombre":"M","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":1,"medios":true,"primer_pago":"2027-06-07","mis_numeros":1,"tope_personas":8}'::jsonb) $$, 'Con medios caben el doble de personas');
select throws_ok($$ select public.crear_san('{"nombre":"M2","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":1,"medios":true,"primer_pago":"2027-06-07","mis_numeros":1,"tope_personas":9}'::jsonb) $$, 'P0001', 'El tope de personas va de 2 a 8', 'Con medios, más del doble no');

select set_config('t.c', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
-- llenar: quien organiza + 4 = 5 personas (2 por clave, 2 sin app)
select pg_temp.como(pg_temp.p(2));
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como(pg_temp.p(3));
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como(pg_temp.p(6));
select public.invitar(current_setting('t.s')::uuid, 'Sin App Uno', '809-555-0701', 1, true);
select lives_ok($$ select public.invitar(current_setting('t.s')::uuid, 'Sin App Dos', '809-555-0702', 1, true) $$, 'La quinta persona entra');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s')::uuid and estado in ('invitado','activo')), 5, 'Ya son cinco');
select throws_ok($$ select public.invitar(current_setting('t.s')::uuid, 'Sexta', '809-555-0703', 1, true) $$, 'P0001', 'Este san es de 5 personas y ya están completas', 'La sexta por invitar: no');
select pg_temp.como(pg_temp.p(4));
select throws_ok($$ select public.unirse_con_clave(current_setting('t.c'), 1) $$, 'P0001', 'Este san es de 5 personas y ya están completas', 'La sexta por unirse_con_clave: no');
-- armar
select pg_temp.como(pg_temp.p(6));
select set_config('t.a', public.crear_san('{"nombre":"Armado","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"orden":"a_mano","primer_pago":"2027-06-07","mis_numeros":1,"tope_personas":3}'::jsonb)::text, true);
select throws_ok($$ select public.armar_san(current_setting('t.a')::uuid,
  '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1}]},
    {"nombre":"A","numeros":1,"sin_app":true,"cobros":[{"n":1,"numeros":1}]},
    {"nombre":"B","numeros":1,"sin_app":true,"cobros":[{"n":2,"numeros":1}]},
    {"nombre":"C","numeros":1,"sin_app":true,"cobros":[{"n":2,"numeros":1}]}]'::jsonb) $$, 'P0001', 'Este san es de 3 personas y ya están completas', 'armar_san con 4 personas y tope 3: no');
select lives_ok($$ select public.armar_san(current_setting('t.a')::uuid,
  '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"}]'::jsonb,
  '[{"nombre":"Yo","numeros":2,"yo":true,"cobros":[{"n":1,"numeros":2}]},
    {"nombre":"A","numeros":1,"sin_app":true,"cobros":[{"n":2,"numeros":1}]},
    {"nombre":"B","numeros":1,"sin_app":true,"cobros":[{"n":2,"numeros":1}]}]'::jsonb) $$, 'armar_san con 3 personas cabe');

-- más números a alguien que ya está, con el tope lleno: bien
select lives_ok($$ select public.asignar_numeros((select id from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Sin App Uno'), 3) $$, 'Darle más números a quien ya está no choca con el tope');
-- cambiar el tope
select throws_ok($$ select public.cambiar_tope_personas(current_setting('t.s')::uuid, 4) $$, 'P0001', 'Ya hay 5 personas: el tope no puede ser menor', 'Bajarlo por debajo de las que hay: no');
select throws_ok($$ select public.cambiar_tope_personas(current_setting('t.s')::uuid, 1) $$, 'P0001', 'El tope de personas va de 2 a 10', 'Fuera de rango: no');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.cambiar_tope_personas(current_setting('t.s')::uuid, 8) $$, 'P0001', 'Solo quien organiza cambia el tope de personas.', 'Un miembro no lo cambia');
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.cambiar_tope_personas(current_setting('t.s')::uuid, null) $$, 'Quitar el tope');
select is((select tope_personas from public.sanes where id = current_setting('t.s')::uuid), null, 'queda sin tope');
select lives_ok($$ select public.invitar(current_setting('t.s')::uuid, 'Sexta', '809-555-0703', 1, true) $$, 'Sin tope entra la sexta');
select lives_ok($$ select public.cambiar_tope_personas(current_setting('t.s')::uuid, 8) $$, 'Poner un tope de nuevo');

-- ver_invitacion
reset role;
select is((select personas || '/' || tope_personas from public.ver_invitacion(current_setting('t.c'))), '6/8', 'ver_invitacion trae personas y tope_personas');
-- un san empezado no se cambia
select pg_temp.como(pg_temp.p(6));
reset role;
update public.sanes set estado = 'activo' where id = current_setting('t.a')::uuid;
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.cambiar_tope_personas(current_setting('t.a')::uuid, 3) $$, 'P0001', 'El san ya empezó: no se cambia el tope de personas', 'Con el san empezado no se cambia');

select * from finish();
rollback;
