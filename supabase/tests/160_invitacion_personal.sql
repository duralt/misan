begin;
create extension if not exists pgtap with schema extensions;
select plan(38);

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
select set_config('t.vj', (select to_jsonb(v)::text from public.ver_invitacion(current_setting('t.c1')) v), true);
reset role;
select ok(not exists (
  select 1 from jsonb_each_text(current_setting('t.vj')::jsonb) e, public.miembros_contacto c join public.miembros m on m.id = c.miembro_id
   where m.san_id = current_setting('t.s')::uuid
     and (e.value = c.telefono or regexp_replace(e.value, '\D', '', 'g') = regexp_replace(c.telefono, '\D', '', 'g')
          or strpos(e.value, right(c.telefono, 7)) > 0)), 'Ningún valor de la invitación es un teléfono del san');
select pg_temp.como(null);
select results_eq($$ select personal, para_nombre is null, orden::text, frecuencia::text, cupo, primera_fecha from public.ver_invitacion(current_setting('t.clave')) $$,
  $$ values (false, true, 'sorteo_app', 'semanal', 4, '2027-12-06'::date) $$, 'Con la clave del san se ve lo general');

-- unirse con la clave: negado en un san por invitación
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.unirse_con_clave(current_setting('t.clave'), 1) $$, 'P0001', 'Este san es por invitación: pídele tu enlace a quien organiza.', 'Con la clave sola no se entra a un san por invitación');

-- aceptar con el código
select lives_ok($$ select public.aceptar_invitacion(current_setting('t.c1')) $$, 'Darío acepta con el código');
reset role;
select is((select persona_id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000002'), 'a0000000-0000-4000-8000-000000000002'::uuid, 'Queda enganchado a su cuenta');
select is((select estado from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000002'), 'activo', 'y activo');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s')::uuid), 4, 'El san sigue con 4 miembros');
select is((select count(*)::int from public.miembros_invitacion where codigo = current_setting('t.c1')), 0, 'El código se borró');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select p.nombre from public.personas p join public.miembros m on m.persona_id = p.id where m.san_id = current_setting('t.s')::uuid and m.persona_id = 'a0000000-0000-4000-8000-000000000002'), 'Darío', 'Quien organiza ve el nombre de la cuenta que aceptó');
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

-- con el san ya empezado
select public.invitar(current_setting('t.o')::uuid, 'Cuatro', '809-555-0094', 1);
select set_config('t.c4', (select codigo from public.invitaciones_del_san(current_setting('t.o')::uuid) where nombre = 'Cuatro'), true);
reset role;
update public.sanes set estado = 'activo' where id = current_setting('t.o')::uuid;
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.aceptar_invitacion(current_setting('t.c4')) $$, 'P0001', 'El san ya empezó', 'Con el san empezado no se acepta');

-- un san por invitación: quien tiene su fila por teléfono validado la reclama con la clave; quien no, no entra
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.v', public.crear_san('{"nombre":"Por teléfono","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.cv', (select clave from public.sanes where id = current_setting('t.v')::uuid), true);
select public.invitar(current_setting('t.v')::uuid, 'Junior', '809-555-0003', 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.unirse_con_clave(current_setting('t.cv'), 1) $$, 'P0001', 'Este san es por invitación: pídele tu enlace a quien organiza.', 'Sin fila invitada no se entra con la clave');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.unirse_con_clave(current_setting('t.cv'), 1) $$, 'Con teléfono validado reclama su fila con la clave');
select results_eq($$ select count(*)::int, max(estado::text) from public.miembros where san_id = current_setting('t.v')::uuid and persona_id = 'a0000000-0000-4000-8000-000000000003' $$,
  $$ values (1, 'activo') $$, 'Una sola fila, activa');

select * from finish();
rollback;
