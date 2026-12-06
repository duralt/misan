begin;
create extension if not exists pgtap with schema extensions;
select plan(33);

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

-- Marisol (06) organiza; Darío (02), Junior (03), Ana Lucía (04) y Yokasta (01) son cuentas sin teléfono de invitación
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Personal","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.clave', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select public.invitar(current_setting('t.s')::uuid, 'Uno', '809-555-0091', 1);
select public.invitar(current_setting('t.s')::uuid, 'Dos', '809-555-0092', 1);
select public.invitar(current_setting('t.s')::uuid, 'Tres', '809-555-0093', 1);
select set_config('t.c1', (select codigo from public.invitaciones_del_san(current_setting('t.s')::uuid) where nombre = 'Uno'), true);
select set_config('t.c2', (select codigo from public.invitaciones_del_san(current_setting('t.s')::uuid) where nombre = 'Dos'), true);
select set_config('t.c3', (select codigo from public.invitaciones_del_san(current_setting('t.s')::uuid) where nombre = 'Tres'), true);

select is((select count(*)::int from public.invitaciones_del_san(current_setting('t.s')::uuid)), 3, 'Quien organiza ve las 3 invitaciones');
select ok((select bool_and(char_length(codigo) = 16) from public.invitaciones_del_san(current_setting('t.s')::uuid)), 'Cada código tiene 16 caracteres');
select is((select count(distinct codigo)::int from public.invitaciones_del_san(current_setting('t.s')::uuid)), 3, 'Y son distintos');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select * from public.invitaciones_del_san(current_setting('t.s')::uuid) $$, 'P0001', 'Solo quien organiza ve las invitaciones', 'Quien no organiza no ve los códigos');
select throws_ok($$ select * from public.miembros_invitacion $$, '42501', null, 'La app no lee la tabla de códigos');
select pg_temp.como(null);
select throws_ok($$ select * from public.miembros_invitacion $$, '42501', null, 'Sin sesión tampoco');
select throws_ok($$ select public.aceptar_invitacion(current_setting('t.c1')) $$, '42501', null, 'Sin sesión no se acepta');
select is((select count(*)::int from public.ver_invitacion('no-existe-ninguno')), 0, 'Un código que no existe no devuelve nada');
select results_eq($$ select para_nombre, numeros, personal, entran_solos, organizadora from public.ver_invitacion(current_setting('t.c1')) $$,
  $$ values ('Uno', 1.0, true, false, 'Marisol C.') $$, 'Con el código personal se ve a quién invitaron, sin apellido completo');
select ok((select to_jsonb(v)::text !~ '809|\+1' from public.ver_invitacion(current_setting('t.c1')) v), 'Sin teléfonos');
select results_eq($$ select personal, para_nombre is null, orden::text, frecuencia::text, cupo, primera_fecha from public.ver_invitacion(current_setting('t.clave')) $$,
  $$ values (false, true, 'sorteo_app', 'semanal', 4, '2027-12-06'::date) $$, 'Con la clave del san se ve lo general');

-- unirse con la clave: negado en un san por invitación
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.unirse_con_clave(current_setting('t.clave'), 1) $$, 'P0001', 'Este san es por invitación: pídele tu enlace a quien organiza.', 'Con la clave sola no se entra a un san por invitación');

-- aceptar con el código
select lives_ok($$ select public.aceptar_invitacion(current_setting('t.c1')) $$, 'Darío acepta con el código');
reset role;
select is((select persona_id from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Uno'), 'a0000000-0000-4000-8000-000000000002'::uuid, 'Queda enganchado a su cuenta');
select is((select estado from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Uno'), 'activo', 'y activo');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s')::uuid), 4, 'El san sigue con 4 miembros');
select is((select count(*)::int from public.miembros_invitacion where codigo = current_setting('t.c1')), 0, 'El código se borró');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.aceptar_invitacion(current_setting('t.c1')) $$, 'P0001', 'Esa invitación no existe o ya se usó.', 'Un solo uso');
select throws_ok($$ select public.aceptar_invitacion(current_setting('t.c2')) $$, 'P0001', 'Ya estás en este san.', 'Quien ya es del san no toma otro lugar');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.aceptar_invitacion('xxxxxxxxxxxxxxxx') $$, 'P0001', 'Esa invitación no existe o ya se usó.', 'Un código inventado no vale');
reset role;
update public.miembros set persona_id = 'a0000000-0000-4000-8000-000000000004' where san_id = current_setting('t.s')::uuid and nombre = 'Tres';
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.aceptar_invitacion(current_setting('t.c3')) $$, 'P0001', 'Esa invitación no existe o ya se usó.', 'Si la fila es de otra persona, el mismo texto');

-- rechazar
select lives_ok($$ select public.rechazar_invitacion(current_setting('t.c2')) $$, 'Junior rechaza');
reset role;
select is((select estado from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Dos'), 'rechazo', 'La fila queda en rechazo');
select is((select count(*)::int from public.miembros_invitacion where codigo = current_setting('t.c2')), 0, 'y el código se borra');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.rechazar_invitacion(current_setting('t.c2')) $$, 'P0001', 'Esa invitación no existe o ya se usó.', 'No se rechaza dos veces');

-- retirar borra el código y volver a invitar da uno nuevo
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.retirar_invitacion(current_setting('t.s')::uuid, (select miembro_id from public.invitaciones_del_san(current_setting('t.s')::uuid) where nombre = 'Tres'));
reset role;
select is((select count(*)::int from public.miembros_invitacion where codigo = current_setting('t.c3')), 0, 'Retirar la invitación borra el código');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.invitar(current_setting('t.s')::uuid, 'Tres', '809-555-0093', 1);
select isnt((select codigo from public.invitaciones_del_san(current_setting('t.s')::uuid) where nombre = 'Tres'), current_setting('t.c3'), 'Al invitar de nuevo hay un código nuevo');

-- sanes abiertos y tope con medio
select set_config('t.o', public.crear_san('{"nombre":"Abierto","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"primer_pago":"2027-12-06","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.co', (select clave from public.sanes where id = current_setting('t.o')::uuid), true);
select is((select entran_solos from public.ver_invitacion(current_setting('t.co'))), true, 'ver_invitacion dice que es abierto');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select lives_ok($$ select public.unirse_con_clave(current_setting('t.co'), 1) $$, 'En un san abierto se entra con la clave');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.crear_san('{"nombre":"M","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"tope_por_persona":0.5,"primer_pago":"2027-12-06"}'::jsonb) $$,
  'P0001', 'El tope de medio número solo vale en un san con medios', 'Un tope de medio sin medios no vale');
select throws_ok($$ select public.crear_san('{"nombre":"M","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"tope_por_persona":1.5,"medios":true,"primer_pago":"2027-12-06"}'::jsonb) $$,
  'P0001', 'El tope va de medio o enteros: ½, 1, 2, 3…', 'Tampoco 1½');
select lives_ok($$ select set_config('t.m', public.crear_san('{"nombre":"M","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"tope_por_persona":0.5,"medios":true,"mis_numeros":0.5,"primer_pago":"2027-12-06"}'::jsonb)::text, true) $$, 'Con medios el tope puede ser medio');
select is((select tope_por_persona from public.sanes where id = current_setting('t.m')::uuid), 0.5, 'Y se guarda como 0.5');

select * from finish();
rollback;
