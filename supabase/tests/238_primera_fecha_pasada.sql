begin;
create extension if not exists pgtap with schema extensions;
select plan(28);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.d(k int) returns date language sql as $$ select public.hoy_rd() + k $$;
create function pg_temp.salto(s text, dias int) returns void language sql security definer as $$
  update public.fechas set fecha = fecha + dias where san_id = current_setting(s)::uuid $$;
create function pg_temp.codigo(m text) returns text language sql security definer as $$ select codigo from public.miembros_invitacion where miembro_id = current_setting(m)::uuid $$;
create function pg_temp.fj(s text) returns jsonb language sql security definer as $$
  select jsonb_agg(jsonb_build_object('n', n, 'fecha', fecha) order by n) from public.fechas where san_id = current_setting(s)::uuid $$;
create function pg_temp.gj(s text, a text, b text) returns jsonb language sql as $$
  select jsonb_build_array(
    jsonb_build_object('nombre','Yo','numeros',1,'yo',true,'cobros','[{"n":1,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',current_setting(a)::uuid,'numeros',1,'cobros','[{"n":2,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',current_setting(b)::uuid,'numeros',1,'cobros','[{"n":3,"numeros":1}]'::jsonb)) $$;
create function pg_temp.estado(s text) returns text language sql security definer as $$ select estado::text from public.sanes where id = current_setting(s)::uuid $$;
create function pg_temp.al_dia(s text, n int, per int) returns boolean language sql security definer as $$
  select e.al_dia from public.estado_cuotas e join public.miembros m on m.id = e.miembro_id where e.san_id = current_setting(s)::uuid and e.n = n and m.persona_id = pg_temp.p(per) $$;
create function pg_temp.avisos(tipo text) returns int language sql security definer as $$ select count(*)::int from public.notificaciones where notificaciones.tipo = $1 $$;
create function pg_temp.nuevo(s text, f1 int, f2 int, f3 int) returns void language plpgsql as $f$
declare v uuid;
begin
  perform pg_temp.como(pg_temp.p(6));
  v := public.crear_san(jsonb_build_object('nombre','Tarde','modalidad','por_numeros','frecuencia','a_medida','cuota',1000,'cupo',3,'numeros_por_fecha',1,
        'mis_numeros',1,'fechas',jsonb_build_array(pg_temp.d(f1), pg_temp.d(f2), pg_temp.d(f3))));
  perform set_config(s, v::text, true);
  perform set_config(s || 'a', (select miembro_id::text from public.agregar_enlace(v, 1, 'Persona A')), true);
  perform set_config(s || 'b', (select miembro_id::text from public.agregar_enlace(v, 1, 'Persona B')), true);
  perform set_config(s || 'ca', pg_temp.codigo(s || 'a'), true);
  perform set_config(s || 'cb', pg_temp.codigo(s || 'b'), true);
end $f$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);

-- 1) el MISMO día de la primera fecha
select pg_temp.nuevo('t.a', 0, 7, 14);
select is((select count(*)::int from public.fechas where san_id = current_setting('t.a')::uuid), 3, '1. crear_san acepta una primera fecha igual a hoy');
select lives_ok($$ select public.armar_san(current_setting('t.a')::uuid, pg_temp.fj('t.a'), pg_temp.gj('t.a', 't.aa', 't.ab')) $$, '1. armar_san acepta una primera fecha igual a hoy');

-- 2) pasan 5 días: la primera fecha ya quedó atrás y la gente apenas acepta
select pg_temp.salto('t.a', -5);
select pg_temp.como(pg_temp.p(2));
select lives_ok($$ select public.aceptar_invitacion(current_setting('t.aca')) $$, '2. la primera persona acepta después de la fecha 1');
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.armar_san(current_setting('t.a')::uuid, pg_temp.fj('t.a'), pg_temp.gj('t.a', 't.aa', 't.ab')) $$,
  '2. «Listo» otra vez con la fecha 1 ya pasada, si se mantiene: funciona (DB48)');
select pg_temp.como(pg_temp.p(3));
select lives_ok($$ select public.aceptar_invitacion(current_setting('t.acb')) $$, '2. la segunda persona acepta');
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.activar_san(current_setting('t.a')::uuid) $$, '2. activar_san deja empezar con la fecha 1 ya pasada');
select is(pg_temp.estado('t.a'), 'activo', '2. el san queda activo');

-- 3) cuotas de la fecha 1 ya pasada
select is(pg_temp.al_dia('t.a', 1, 2), false, '3. antes de pagar, la cuota de la fecha 1 figura sin pagar (al_dia = false)');
select pg_temp.como(pg_temp.p(2));
select set_config('t.f1', (select id::text from public.fechas where san_id = current_setting('t.a')::uuid and n = 1), true);
select set_config('t.para', (select para_miembro_id::text from public.mis_pagos_de_fecha(current_setting('t.f1')::uuid)), true);
select set_config('t.pago', public.enviar_pago(current_setting('t.f1')::uuid, current_setting('t.para')::uuid, 1000)::text, true);
select ok(current_setting('t.pago') is not null, '3. se puede pagar una fecha ya pasada');
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.revisar_pago(current_setting('t.pago')::uuid, 'confirmado') $$, '3. y quien cobra la confirma');
select is(pg_temp.al_dia('t.a', 1, 2), true, '3. queda al día');
select is(pg_temp.al_dia('t.a', 1, 3), false, '3. quien no pagó sigue sin estar al día (no hay mora ni multa: solo al_dia)');
select is(pg_temp.avisos('recordatorio') + pg_temp.avisos('pago_vencido'), 0, '3. nada se avisa solo por activar tarde');

-- 4) el san se activa cuando ya pasaron DOS fechas
select pg_temp.nuevo('t.b', 0, 7, 14);
select public.armar_san(current_setting('t.b')::uuid, pg_temp.fj('t.b'), pg_temp.gj('t.b', 't.ba', 't.bb'));
select pg_temp.salto('t.b', -9);
select pg_temp.como(pg_temp.p(4));
select public.aceptar_invitacion(current_setting('t.bca'));
select pg_temp.como(pg_temp.p(5));
select public.aceptar_invitacion(current_setting('t.bcb'));
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.activar_san(current_setting('t.b')::uuid) $$, '4. se activa con DOS fechas ya pasadas');
select pg_temp.como(pg_temp.p(5));
select set_config('t.f2', (select id::text from public.fechas where san_id = current_setting('t.b')::uuid and n = 2), true);
select lives_ok($$ select public.enviar_pago(current_setting('t.f2')::uuid, (select para_miembro_id from public.mis_pagos_de_fecha(current_setting('t.f2')::uuid)), 1000) $$, '4. se paga la fecha 2 ya pasada');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.al_dia('t.b', 1, 4), false, '4. la fecha 1 sin pagar sigue figurando sin pagar');
select is(pg_temp.al_dia('t.b', 3, 4), false, '4. la fecha 3 (futura) también figura sin pagar: al_dia no distingue atraso');
select is((select count(*)::int from public.fechas where san_id = current_setting('t.b')::uuid and fecha < public.hoy_rd()), 2, '4. dos fechas quedaron atrás');

-- 5) DB48: con la fecha 1 pasada, todo lo que hace quien organiza mientras se forma
select pg_temp.nuevo('t.c', 0, 7, 14);
select public.armar_san(current_setting('t.c')::uuid, pg_temp.fj('t.c'), pg_temp.gj('t.c', 't.ca', 't.cb'));
select pg_temp.salto('t.c', -5);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.armar_san(current_setting('t.c')::uuid,
  jsonb_build_array(jsonb_build_object('n',1,'fecha',pg_temp.d(-3)), jsonb_build_object('n',2,'fecha',pg_temp.d(2)), jsonb_build_object('n',3,'fecha',pg_temp.d(9))),
  pg_temp.gj('t.c', 't.ca', 't.cb')) $$, 'P0001', 'La primera fecha ya pasó.', '5. mover la fecha 1 a OTRA fecha pasada sigue rechazado');
select lives_ok($$ select public.armar_san(current_setting('t.c')::uuid,
  jsonb_build_array(jsonb_build_object('n',1,'fecha',pg_temp.d(-5)), jsonb_build_object('n',2,'fecha',pg_temp.d(3)), jsonb_build_object('n',3,'fecha',pg_temp.d(10))),
  pg_temp.gj('t.c', 't.ca', 't.cb')) $$, '5. mantener la fecha 1 pasada y mover las otras vale');
-- cubrir un «No voy»: una persona rechaza, se agrega otro enlace y «Listo»
select pg_temp.como(pg_temp.p(2));
select public.rechazar_invitacion(current_setting('t.cca'));
select pg_temp.como(pg_temp.p(6));
select set_config('t.cn', (select miembro_id::text from public.agregar_enlace(current_setting('t.c')::uuid, 1, 'Persona N')), true);
select is((select count(*)::int from public.fechas where san_id = current_setting('t.c')::uuid), 3, '5. agregar enlace con la fecha 1 pasada vale');
select lives_ok($$ select public.armar_san(current_setting('t.c')::uuid, pg_temp.fj('t.c'), pg_temp.gj('t.c', 't.cn', 't.cb')) $$, '5. «Listo» cubriendo un «No voy» con la fecha 1 pasada');
-- quitar a alguien
select lives_ok($$ select public.retirar_invitacion(current_setting('t.c')::uuid, current_setting('t.cb')::uuid) $$, '5. quitar a alguien con la fecha 1 pasada');
select lives_ok($$ select public.agregar_enlace(current_setting('t.c')::uuid, 1, 'Persona M') $$, '5. y agregar a otra');
-- activar y pagar la fecha 1
select pg_temp.como(pg_temp.p(6));
select set_config('t.cm', (select m.id::text from public.miembros m where m.san_id = current_setting('t.c')::uuid and m.nombre = 'Persona M'), true);
select lives_ok($$ select public.armar_san(current_setting('t.c')::uuid, pg_temp.fj('t.c'), pg_temp.gj('t.c', 't.cn', 't.cm')) $$, '5. «Listo» con las dos personas nuevas');
select pg_temp.como(pg_temp.p(3));
select public.aceptar_invitacion(pg_temp.codigo('t.cn'));
select pg_temp.como(pg_temp.p(4));
select public.aceptar_invitacion(pg_temp.codigo('t.cm'));
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.activar_san(current_setting('t.c')::uuid) $$, '5. activar con la fecha 1 pasada');
select pg_temp.como(pg_temp.p(3));
select lives_ok($$ select public.enviar_pago((select id from public.fechas where san_id = current_setting('t.c')::uuid and n = 1),
  (select para_miembro_id from public.mis_pagos_de_fecha((select id from public.fechas where san_id = current_setting('t.c')::uuid and n = 1))), 1000) $$, '5. y se paga la fecha 1');

-- sanes de siempre: las fechas pasadas no entran en un san semanal
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.crear_san(jsonb_build_object('nombre','Pasado','modalidad','por_numeros','frecuencia','a_medida','cuota',1000,'cupo',3,'numeros_por_fecha',1,
  'mis_numeros',1,'fechas',jsonb_build_array(pg_temp.d(-1), pg_temp.d(7), pg_temp.d(14)))) $$, 'P0001', 'La primera fecha ya pasó.', 'crear_san sigue sin aceptar una primera fecha pasada');

select * from finish();
rollback;
