begin;
create extension if not exists pgtap with schema extensions;
select plan(30);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.env(s text, q uuid) returns timestamptz language sql as $$
  select enviada_en from public.invitaciones_del_san(current_setting(s)::uuid) where miembro_id = q $$;
create function pg_temp.codigo(s text, q uuid) returns text language sql security definer as $$ select codigo from public.miembros_invitacion where miembro_id = q $$;

-- nombre_corto
select is(public.nombre_corto('Luis R. Montero'), 'Luis R. M.', 'Segunda palabra inicial con punto: se añade la inicial de la tercera');
select is(public.nombre_corto('Luis R. Calderon'), 'Luis R. C.', 'y se distingue del otro Luis R.');
select is(public.nombre_corto('Luis R Montero'), 'Luis R. M.', 'Inicial sin punto');
select is(public.nombre_corto('luis r. montero díaz'), 'luis R. M.', 'Con más palabras sigue con la tercera');
select is(public.nombre_corto('Luis R.'), 'Luis R.', 'Solo dos palabras: igual que antes');
select is(public.nombre_corto('Luis Montero'), 'Luis M.', 'Nombre y apellido: igual');
select is(public.nombre_corto('Juan Carlos Pérez Díaz'), 'Juan C.', 'Cuatro nombres: igual que antes');
select is(public.nombre_corto('De la Cruz'), 'De L.', 'De la Cruz: igual que antes');
select is(public.nombre_corto('Dr. Juan Mota'), 'Dr. Juan M.', 'Con tratamiento: igual');
select is(public.nombre_corto('Beto'), 'Beto', 'Una palabra: igual');

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);
select pg_temp.como(pg_temp.p(6));
select set_config('t.s', public.crear_san(jsonb_build_object('nombre','Enviadas','modalidad','por_numeros','frecuencia','semanal','dias',jsonb_build_array(1),'cuota',1000,
  'cupo',4,'numeros_por_fecha',1,'orden','a_mano','primer_pago','2099-06-07','mis_numeros',1,'entran_solos',true))::text, true);
select set_config('t.m1', (select miembro_id::text from public.agregar_enlace(current_setting('t.s')::uuid, 1, 'Luis R. Montero')), true);
select set_config('t.m2', (select miembro_id::text from public.agregar_enlace(current_setting('t.s')::uuid, 1, 'Luis R. Calderon')), true);

select is(pg_temp.env('t.s', current_setting('t.m1')::uuid), null, 'invitaciones_del_san trae enviada_en y empieza nula');
select lives_ok($$ select public.marcar_invitacion_enviada(current_setting('t.m1')::uuid) $$, 'Quien organiza marca la invitación como enviada');
select ok(pg_temp.env('t.s', current_setting('t.m1')::uuid) is not null, 'enviada_en queda con la hora');
select is(pg_temp.env('t.s', current_setting('t.m2')::uuid), null, 'La otra sigue sin enviar');
select is((select count(*)::int from public.notificaciones), 0, 'Marcar no manda avisos');
select lives_ok($$ select public.marcar_invitacion_enviada(current_setting('t.m1')::uuid) $$, 'Marcar otra vez la actualiza');
select throws_ok($$ select public.marcar_invitacion_enviada(gen_random_uuid()) $$, 'P0001', 'Esa invitación no existe o ya se usó.', 'Una que no existe');
select throws_ok($$ select public.marcar_invitacion_enviada((select id from public.miembros where san_id = current_setting('t.s')::uuid and rol = 'organizadora')) $$,
  'P0001', 'Esa invitación no existe o ya se usó.', 'Quien organiza no tiene invitación que marcar');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.marcar_invitacion_enviada(current_setting('t.m1')::uuid) $$, 'P0001', 'Solo quien organiza marca las invitaciones.', 'Otra persona no marca');
select pg_temp.como(pg_temp.p(6));
select is(has_function_privilege('anon', 'public.marcar_invitacion_enviada(uuid)', 'execute'), false, 'Sin sesión no se puede llamar');
select is(has_function_privilege('authenticated', 'public.marcar_invitacion_enviada(uuid)', 'execute'), true, 'Con sesión sí');

-- «Listo» (armar_san) con el mismo enlace conserva la marca
select set_config('t.c1', pg_temp.codigo('t.s', current_setting('t.m1')::uuid), true);
select set_config('t.c2', pg_temp.codigo('t.s', current_setting('t.m2')::uuid), true);
select lives_ok($$ select public.armar_san(current_setting('t.s')::uuid,
  '[{"n":1,"fecha":"2099-06-07"},{"n":2,"fecha":"2099-06-14"},{"n":3,"fecha":"2099-06-21"},{"n":4,"fecha":"2099-06-28"}]'::jsonb,
  jsonb_build_array(
    jsonb_build_object('nombre','Yo','numeros',2,'yo',true,'cobros','[{"n":1,"numeros":1},{"n":4,"numeros":1}]'::jsonb),
    jsonb_build_object('nombre','Luis R. Montero','numeros',1,'codigo',current_setting('t.c1'),'cobros','[{"n":2,"numeros":1}]'::jsonb),
    jsonb_build_object('nombre','Luis R. Calderon','numeros',1,'codigo',current_setting('t.c2'),'cobros','[{"n":3,"numeros":1}]'::jsonb))) $$, 'armar_san con los mismos enlaces');
select is((select count(*)::int from public.invitaciones_del_san(current_setting('t.s')::uuid) where enviada_en is not null and codigo = current_setting('t.c1')), 1, 'El enlace conserva su marca de enviado tras «Listo»');
select is((select count(*)::int from public.invitaciones_del_san(current_setting('t.s')::uuid) where enviada_en is null and codigo = current_setting('t.c2')), 1, 'y el que no se había mandado sigue sin marca');

-- sin app: solo con invitación; un enlace nuevo borra la marca
select set_config('t.u', public.crear_san(jsonb_build_object('nombre','SinApp','modalidad','por_numeros','frecuencia','semanal','dias',jsonb_build_array(1),'cuota',1000,
  'cupo',3,'numeros_por_fecha',1,'orden','a_mano','primer_pago','2099-06-07','mis_numeros',1,'entran_solos',true))::text, true);
select set_config('t.sa', (public.invitar(current_setting('t.u')::uuid, 'Persona Sin', '809-555-0123', 1, true))::text, true);
select throws_ok($$ select public.marcar_invitacion_enviada(current_setting('t.sa')::uuid) $$, 'P0001', 'Esa invitación no existe o ya se usó.', 'Una persona sin app y sin invitación no se marca');
select lives_ok($$ select public.invitar_a_la_app(current_setting('t.sa')::uuid) $$, 'Se le genera la invitación a la app');
select lives_ok($$ select public.marcar_invitacion_enviada(current_setting('t.sa')::uuid) $$, 'Con invitación ya se marca');
select ok(pg_temp.env('t.u', current_setting('t.sa')::uuid) is not null, 'Queda marcada');
select lives_ok($$ select public.invitar_a_la_app(current_setting('t.sa')::uuid) $$, 'Se vuelve a generar el enlace');
select is(pg_temp.env('t.u', current_setting('t.sa')::uuid), null, 'Con enlace nuevo la marca vuelve a nulo');

select * from finish();
rollback;
