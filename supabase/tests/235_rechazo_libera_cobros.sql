begin;
create extension if not exists pgtap with schema extensions;
select plan(18);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.m(s text, q int) returns uuid language sql security definer as $$
  select id from public.miembros where san_id = current_setting(s)::uuid and persona_id = pg_temp.p(q) $$;
create function pg_temp.luis(s text) returns uuid language sql security definer as $$
  select id from public.miembros where san_id = current_setting(s)::uuid and nombre = 'Luis Prueba' $$;
create function pg_temp.ncobros(s text, q uuid) returns int language sql security definer as $$
  select count(*)::int from public.cobros k where k.miembro_id = q $$;
create function pg_temp.estado(q uuid) returns text language sql security definer as $$ select estado::text from public.miembros where id = q $$;
create function pg_temp.nombre(q uuid) returns text language sql security definer as $$ select nombre from public.miembros where id = q $$;
create function pg_temp.codigo(s text) returns text language sql security definer as $$
  select c.codigo from public.miembros_invitacion c join public.miembros m on m.id = c.miembro_id where m.san_id = current_setting(s)::uuid and m.nombre = 'Luis Prueba' $$;
create function pg_temp.avisos(q uuid) returns int language sql security definer as $$
  select count(*)::int from public.notificaciones where persona_id = q and tipo = 'invitacion_respondida' $$;
create function pg_temp.nuevo(s text, p_cupo int) returns void language plpgsql as $f$
declare v uuid; c text;
begin
  perform pg_temp.como(pg_temp.p(6));
  v := public.crear_san(jsonb_build_object('nombre','Rechazo','modalidad','por_numeros','frecuencia','semanal','dias',jsonb_build_array(1),'cuota',1000,
        'cupo',p_cupo,'numeros_por_fecha',1,'orden','a_mano','primer_pago','2027-06-07','mis_numeros',1,'entran_solos',true));
  perform set_config(s, v::text, true);
  select clave into c from public.sanes where id = v;
  perform set_config(s || 'c', c, true);
  perform pg_temp.como(pg_temp.p(2));
  perform public.unirse_con_clave(c, 1);
  perform pg_temp.como(pg_temp.p(6));
end $f$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);

-- A: Luis (enlace personal) cobra la fecha 3 y dice «No voy»
select pg_temp.nuevo('t.a', 3);
select public.armar_san(current_setting('t.a')::uuid, '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"},{"n":3,"fecha":"2027-06-21"}]'::jsonb,
  jsonb_build_array(
    jsonb_build_object('nombre','Yo','numeros',1,'yo',true,'cobros','[{"n":1,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',pg_temp.m('t.a',2),'numeros',1,'cobros','[{"n":2,"numeros":1}]'::jsonb),
    jsonb_build_object('nombre','Luis Prueba','numeros',1,'cobros','[{"n":3,"numeros":1}]'::jsonb)));
select is(pg_temp.ncobros('t.a', pg_temp.luis('t.a')), 1, 'Antes de decir que no, Luis tiene su cobro');
select pg_temp.como(pg_temp.p(5));
select lives_ok(format($$ select public.rechazar_invitacion(%L) $$, pg_temp.codigo('t.a')), 'Luis toca No voy');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.estado(pg_temp.luis('t.a')), 'rechazo', 'Queda el rastro: estado rechazo');
select is(pg_temp.ncobros('t.a', pg_temp.luis('t.a')), 0, 'Su cobro desaparece y la fecha 3 queda libre');
select ok(pg_temp.avisos(pg_temp.p(6)) >= 1, 'Quien organiza recibe el aviso');
select is((select count(*)::int from public.invitaciones_del_san(current_setting('t.a')::uuid)), 0, 'Ya no cuenta como invitación pendiente');
-- la fecha 3 se da a otra persona (se une y se coloca a mano); activar_san no tropieza con el rechazado
select pg_temp.como(pg_temp.p(3));
select public.unirse_con_clave(current_setting('t.ac'), 1);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.activar_san(current_setting('t.a')::uuid) $$, 'P0001',
  'Falta una fecha por poner: ' || pg_temp.nombre(pg_temp.m('t.a', 3)) || ' no tiene fecha de cobro.', 'Texto claro con el nombre de quien no tiene fecha');
select lives_ok($$ select public.guardar_reparto(current_setting('t.a')::uuid, jsonb_build_array(
  jsonb_build_object('n',1,'fecha','2027-06-07','cobros',jsonb_build_array(jsonb_build_object('miembro',(select id from public.miembros where san_id = current_setting('t.a')::uuid and rol = 'organizadora'),'numeros',1,'via','directo'))),
  jsonb_build_object('n',2,'fecha','2027-06-14','cobros',jsonb_build_array(jsonb_build_object('miembro',pg_temp.m('t.a',2),'numeros',1,'via','directo'))),
  jsonb_build_object('n',3,'fecha','2027-06-21','cobros',jsonb_build_array(jsonb_build_object('miembro',pg_temp.m('t.a',3),'numeros',1,'via','directo'))))) $$, 'La fecha 3 se le da a otra persona');
select lives_ok($$ select public.activar_san(current_setting('t.a')::uuid) $$, 'activar_san ya no tropieza con el rechazado');

-- B: dos turnos se liberan los dos
select pg_temp.nuevo('t.b', 4);
select public.armar_san(current_setting('t.b')::uuid, '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"},{"n":3,"fecha":"2027-06-21"},{"n":4,"fecha":"2027-06-28"}]'::jsonb,
  jsonb_build_array(
    jsonb_build_object('nombre','Yo','numeros',1,'yo',true,'cobros','[{"n":1,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',pg_temp.m('t.b',2),'numeros',1,'cobros','[{"n":2,"numeros":1}]'::jsonb),
    jsonb_build_object('nombre','Luis Prueba','numeros',2,'cobros','[{"n":3,"numeros":1},{"n":4,"numeros":1}]'::jsonb)));
select is(pg_temp.ncobros('t.b', pg_temp.luis('t.b')), 2, 'Luis cobra dos fechas');
select pg_temp.como(pg_temp.p(5));
select public.rechazar_invitacion(pg_temp.codigo('t.b'));
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.ncobros('t.b', pg_temp.luis('t.b')), 0, 'Con dos turnos se liberan los dos');
-- la fecha libre se puede dar a otra persona con un enlace nuevo y armar_san
select lives_ok($$ select public.agregar_enlace(current_setting('t.b')::uuid, 2) $$, 'agregar_enlace deja otro enlace para esos dos números');
select lives_ok($$ select public.armar_san(current_setting('t.b')::uuid, '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"},{"n":3,"fecha":"2027-06-21"},{"n":4,"fecha":"2027-06-28"}]'::jsonb,
  jsonb_build_array(
    jsonb_build_object('nombre','Yo','numeros',1,'yo',true,'cobros','[{"n":1,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',pg_temp.m('t.b',2),'numeros',1,'cobros','[{"n":2,"numeros":1}]'::jsonb),
    jsonb_build_object('nombre','Nueva Prueba','numeros',2,'cobros','[{"n":3,"numeros":1},{"n":4,"numeros":1}]'::jsonb))) $$, 'armar_san da esas fechas a otra persona');

-- C: invitada con cuenta (por teléfono) responde que no por responder_invitacion; quien organiza la puede volver a invitar
select pg_temp.nuevo('t.c', 3);
select public.invitar(current_setting('t.c')::uuid, 'Ana Prueba', '809-555-0004', 1);
select public.armar_san(current_setting('t.c')::uuid, '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"},{"n":3,"fecha":"2027-06-21"}]'::jsonb,
  jsonb_build_array(
    jsonb_build_object('nombre','Yo','numeros',1,'yo',true,'cobros','[{"n":1,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',pg_temp.m('t.c',2),'numeros',1,'cobros','[{"n":2,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',pg_temp.m('t.c',4),'numeros',1,'cobros','[{"n":3,"numeros":1}]'::jsonb)));
select is(pg_temp.ncobros('t.c', pg_temp.m('t.c', 4)), 1, 'Ana (con cuenta) tiene su cobro');
select pg_temp.como(pg_temp.p(4));
select lives_ok($$ select public.responder_invitacion(pg_temp.m('t.c', 4), false) $$, 'Ana responde que no');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.ncobros('t.c', pg_temp.m('t.c', 4)) || pg_temp.estado(pg_temp.m('t.c', 4)), '0rechazo', 'Su cobro se libera y queda el rastro');
select lives_ok($$ select public.invitar(current_setting('t.c')::uuid, 'Ana Prueba', '809-555-0004', 1) $$, 'Quien organiza puede volver a invitar a la misma persona');

-- D: en un san de sorteo no cambia nada para los demás
reset role;
select pg_temp.como(pg_temp.p(6));
select set_config('t.d', public.crear_san(jsonb_build_object('nombre','Sorteo','modalidad','por_numeros','frecuencia','semanal','dias',jsonb_build_array(1),'cuota',1000,
  'cupo',3,'numeros_por_fecha',1,'orden','sorteo_app','primer_pago','2027-06-07','mis_numeros',1,'entran_solos',true))::text, true);
select public.agregar_enlace(current_setting('t.d')::uuid, 1, 'Luis Prueba');
select pg_temp.como(pg_temp.p(5));
select public.rechazar_invitacion(pg_temp.codigo('t.d'));
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.estado(pg_temp.luis('t.d')), 'rechazo', 'En un san de sorteo también queda el rechazo, sin cobros que tocar');

select * from finish();
rollback;
