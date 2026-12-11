begin;
create extension if not exists pgtap with schema extensions;
select plan(36);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.m(s text, q int) returns uuid language sql security definer as $$
  select id from public.miembros where san_id = current_setting(s)::uuid and persona_id = pg_temp.p(q) $$;
create function pg_temp.f(s text, n int) returns uuid language sql security definer as $$
  select id from public.fechas where san_id = current_setting(s)::uuid and fechas.n = $2 $$;
-- debe de cada persona en la fecha n, en orden de persona (6, 2, 3, 4, 5)
create function pg_temp.debe(s text, n int) returns text language sql security definer as $$
  select string_agg(e.debe::text, ',' order by array_position(array[6,2,3,4,5], right(m.persona_id::text, 1)::int))
    from public.estado_cuotas e join public.miembros m on m.id = e.miembro_id
   where e.san_id = current_setting(s)::uuid and e.n = $2 $$;
create function pg_temp.neto(s text, n int, q int) returns int language sql security definer as $$
  select e.neto from public.estado_cuotas e where e.san_id = current_setting(s)::uuid and e.n = $2 and e.miembro_id = pg_temp.m(s, q) $$;
create function pg_temp.al_dia(s text, n int) returns boolean language sql security definer as $$
  select bool_and(e.al_dia) from public.estado_cuotas e where e.san_id = current_setting(s)::uuid and e.n = $2 $$;
create function pg_temp.recibido(s text, n int, q int) returns int language sql security definer as $$
  select coalesce(sum(g.monto), 0)::int from public.pagos g
   where g.fecha_id = pg_temp.f(s, n) and g.para_miembro_id = pg_temp.m(s, q) and g.estado = 'confirmado' $$;
-- todos pagan lo que deben a quien cobra (persona c) y quien cobra lo confirma
create function pg_temp.pagar(p_s text, p_n int, p_c int) returns void language plpgsql as $f$
declare q int; v_debe int; v_pago uuid;
begin
  foreach q in array array[6,2,3,4,5] loop
    continue when q = p_c;
    select e.debe into v_debe from public.estado_cuotas e where e.fecha_id = pg_temp.f(p_s, p_n) and e.miembro_id = pg_temp.m(p_s, q);
    if v_debe > 0 then
      perform pg_temp.como(pg_temp.p(q));
      v_pago := public.enviar_pago(pg_temp.f(p_s, p_n), pg_temp.m(p_s, p_c), v_debe);
      perform pg_temp.como(pg_temp.p(p_c));
      perform public.revisar_pago(v_pago, 'confirmado');
    end if;
  end loop;
end $f$;

create function pg_temp.enlace(p_san uuid, p_n numeric, p_para text) returns void language plpgsql as $f$
declare r record;
begin
  select * into r from public.agregar_enlace(p_san, p_n, p_para);
  perform set_config('t.e4', r.miembro_id::text, true);
  perform set_config('t.c4', r.codigo, true);
end $f$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);

-- ============ El san de Alexis: por números, RD$1,000 mensual (día 17), 7 números, 7 fechas, a mano, 2/1/1/2/1 (quien organiza lleva 2)
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select set_config('t.s', public.crear_san('{"nombre":"Alexis","modalidad":"por_numeros","frecuencia":"mensual","dias":[17],"cuota":1000,"cupo":7,"numeros_por_fecha":1,"orden":"a_mano","primer_pago":"2027-01-17","mis_numeros":2,"entran_solos":true}'::jsonb)::text, true) $$,
  'crear_san: quien organiza lleva 2 números aunque se cobre 1 por fecha');
select set_config('t.cl', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.enlace(current_setting('t.s')::uuid, 2, 'Cuarto');
select pg_temp.como(pg_temp.p(2)); select public.unirse_con_clave(current_setting('t.cl'), 1);
select pg_temp.como(pg_temp.p(3)); select public.unirse_con_clave(current_setting('t.cl'), 1);
select pg_temp.como(pg_temp.p(5)); select public.unirse_con_clave(current_setting('t.cl'), 1);
select is((select numeros from public.miembros where id = current_setting('t.e4')::uuid), 2.0, 'Un enlace puede llevar 2 números con un cobro por fecha');

-- armar con 7 cobros: org f1,f5; p2 f2; p4 f3,f7; p3 f4; p5 f6
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.armar_san(current_setting('t.s')::uuid,
  '[{"n":1,"fecha":"2027-01-17"},{"n":2,"fecha":"2027-02-17"},{"n":3,"fecha":"2027-03-17"},{"n":4,"fecha":"2027-04-17"},{"n":5,"fecha":"2027-05-17"},{"n":6,"fecha":"2027-06-17"},{"n":7,"fecha":"2027-07-17"}]'::jsonb,
  jsonb_build_array(
    jsonb_build_object('nombre','Yo','numeros',2,'yo',true,'cobros','[{"n":1,"numeros":1},{"n":5,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',(select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = pg_temp.p(2)),'numeros',1,'cobros','[{"n":2,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',(select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = pg_temp.p(3)),'numeros',1,'cobros','[{"n":4,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',current_setting('t.e4')::uuid,'numeros',2,'cobros','[{"n":3,"numeros":1},{"n":7,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',(select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = pg_temp.p(5)),'numeros',1,'cobros','[{"n":6,"numeros":1}]'::jsonb))) $$,
  'armar_san con 7 cobros: quien organiza y otra persona cobran en dos fechas');
select is((select count(*)::int from public.cobros k join public.fechas f on f.id = k.fecha_id where f.san_id = current_setting('t.s')::uuid), 7, 'Hay 7 cobros');
reset role;
select is((select string_agg(f.n::text, ',' order by f.n) from public.cobros k join public.fechas f on f.id = k.fecha_id where k.miembro_id = current_setting('t.e4')::uuid), '3,7', 'La persona con 2 números cobra en las fechas 3 y 7');
select is(public.fecha_de_cobro(current_setting('t.e4')::uuid), pg_temp.f('t.s', 3), 'fecha_de_cobro con dos cobros es siempre la más cercana');
select is(jsonb_array_length(public.foto_lista(current_setting('t.s')::uuid) -> 'miembros'), 5, 'foto_lista: una entrada por persona');
select is((select x -> 'ns' from jsonb_array_elements(public.foto_lista(current_setting('t.s')::uuid) -> 'miembros') x where x ->> 'miembro' = current_setting('t.e4')), '[3, 7]'::jsonb, 'y a quien tiene dos le lista las dos fechas');

-- su enlace personal, ya armado: trae sus dos fechas; mi_fecha sigue siendo la primera
select is((select mis_fechas::text || ' / ' || mi_fecha::text from public.ver_invitacion(current_setting('t.c4'))), '{2027-03-17,2027-07-17} / 2027-03-17', 'ver_invitacion: mis_fechas ordenadas y mi_fecha la primera');
select pg_temp.como(pg_temp.p(4));
select public.aceptar_invitacion(current_setting('t.c4'));
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.activar_san(current_setting('t.s')::uuid) $$, 'activar_san con quien lleva varios turnos');

-- fecha por fecha: cuánto debe cada quien (orden 6,2,3,4,5), pagar, confirmar, lo que le llega a quien cobra
select is(pg_temp.debe('t.s', 1), '0,1000,1000,2000,1000', 'Fecha 1 (cobra la organizadora): debe cada quien');
select pg_temp.pagar('t.s', 1, 6);
select is(pg_temp.recibido('t.s', 1, 6) || '/' || pg_temp.neto('t.s', 1, 6) || '/' || pg_temp.al_dia('t.s', 1), '5000/5000/true', 'Fecha 1: le llegan RD$5,000 (7,000 menos su cuota de 2,000) y todos al día');
select is(pg_temp.debe('t.s', 2), '2000,0,1000,2000,1000', 'Fecha 2 (cobra el de 1 número): debe cada quien');
select pg_temp.pagar('t.s', 2, 2);
select is(pg_temp.recibido('t.s', 2, 2) || '/' || pg_temp.neto('t.s', 2, 2) || '/' || pg_temp.al_dia('t.s', 2), '6000/6000/true', 'Fecha 2: le llegan RD$6,000 y todos al día');
select is(pg_temp.debe('t.s', 3), '2000,1000,1000,0,1000', 'Fecha 3 (primer cobro de quien lleva 2): debe cada quien');
select pg_temp.pagar('t.s', 3, 4);
select is(pg_temp.recibido('t.s', 3, 4) || '/' || pg_temp.neto('t.s', 3, 4) || '/' || pg_temp.al_dia('t.s', 3), '5000/5000/true', 'Fecha 3: a quien lleva 2 le llegan RD$5,000 (7,000 menos su cuota de 2,000)');
select is(pg_temp.debe('t.s', 4), '2000,1000,0,2000,1000', 'Fecha 4: debe cada quien');
select pg_temp.pagar('t.s', 4, 3);
select is(pg_temp.recibido('t.s', 4, 3) || '/' || pg_temp.neto('t.s', 4, 3) || '/' || pg_temp.al_dia('t.s', 4), '6000/6000/true', 'Fecha 4: le llegan RD$6,000 y todos al día');
select is(pg_temp.debe('t.s', 5), '0,1000,1000,2000,1000', 'Fecha 5 (segundo cobro de la organizadora): debe cada quien');
select pg_temp.pagar('t.s', 5, 6);
select is(pg_temp.recibido('t.s', 5, 6) || '/' || pg_temp.neto('t.s', 5, 6) || '/' || pg_temp.al_dia('t.s', 5), '5000/5000/true', 'Fecha 5: otra vez RD$5,000 a la organizadora');
select is(pg_temp.debe('t.s', 6), '2000,1000,1000,2000,0', 'Fecha 6: debe cada quien');
select pg_temp.pagar('t.s', 6, 5);
select is(pg_temp.recibido('t.s', 6, 5) || '/' || pg_temp.neto('t.s', 6, 5) || '/' || pg_temp.al_dia('t.s', 6), '6000/6000/true', 'Fecha 6: le llegan RD$6,000 y todos al día');
select is(pg_temp.debe('t.s', 7), '2000,1000,1000,0,1000', 'Fecha 7 (segundo cobro de quien lleva 2): debe cada quien');
select pg_temp.pagar('t.s', 7, 4);
select is(pg_temp.recibido('t.s', 7, 4) || '/' || pg_temp.neto('t.s', 7, 4) || '/' || pg_temp.al_dia('t.s', 7), '5000/5000/true', 'Fecha 7: a quien lleva 2 le llegan RD$5,000 otra vez');
select pg_temp.como(pg_temp.p(6));
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s')::uuid)), 0, 'El cuadre final suma cero');
select is((select string_agg(saldo::text, ',' order by saldo) from public.cuadre_san(current_setting('t.s')::uuid)), '0,0,0,0,0', 'y cada persona queda en cero');
select is((select pagado - debia_pagar from public.cuadre_san(current_setting('t.s')::uuid) c join public.miembros m on m.id = c.miembro_id where m.persona_id = pg_temp.p(4)), 0, 'Quien lleva 2 pagó exactamente lo que debía');

-- bloqueos del PASO 1 con el san ya andando (quien lleva más de un turno)
select pg_temp.como(pg_temp.p(4));
select throws_ok($$ select public.pedir_division(current_setting('t.s')::uuid, 'Nuevo', '809-555-0071', 1) $$, 'P0001', 'Todavía no se puede dividir si llevas más de un turno.', 'No divide quien lleva dos turnos');
select throws_ok($$ select public.pedir_salida(current_setting('t.s')::uuid) $$, 'P0001', 'Todavía no se puede salir del san si llevas más de un turno. Habla con quien organiza.', 'No sale quien lleva dos turnos');

-- sorteo: bloqueado si alguien lleva más números de los que cobra una fecha
select pg_temp.como(pg_temp.p(6));
select set_config('t.z', public.crear_san('{"nombre":"Sorteo","modalidad":"por_numeros","frecuencia":"mensual","dias":[17],"cuota":1000,"cupo":3,"numeros_por_fecha":1,"orden":"sorteo_app","primer_pago":"2027-01-17","mis_numeros":2,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.zc', (select clave from public.sanes where id = current_setting('t.z')::uuid), true);
select pg_temp.como(pg_temp.p(3));
select public.unirse_con_clave(current_setting('t.zc'), 1);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.sortear_reparto(current_setting('t.z')::uuid) $$, 'P0001', 'Todavía no se puede sortear si alguien lleva más números de los que cobra una fecha. Pon las fechas a mano.', 'No se sortea si alguien lleva más números de los que cobra una fecha');

-- cambio de turno: quien ya cobra en esa fecha no puede cobrar dos veces
select set_config('t.c', public.crear_san('{"nombre":"Choque","modalidad":"por_numeros","frecuencia":"mensual","dias":[17],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"orden":"a_mano","primer_pago":"2027-01-17","mis_numeros":2,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.cc', (select clave from public.sanes where id = current_setting('t.c')::uuid), true);
select pg_temp.como(pg_temp.p(2));
select public.unirse_con_clave(current_setting('t.cc'), 2);
select pg_temp.como(pg_temp.p(6));
select public.armar_san(current_setting('t.c')::uuid, '[{"n":1,"fecha":"2027-01-17"},{"n":2,"fecha":"2027-02-17"}]'::jsonb,
  jsonb_build_array(
    jsonb_build_object('nombre','Yo','numeros',2,'yo',true,'cobros','[{"n":1,"numeros":1},{"n":2,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',(select id from public.miembros where san_id = current_setting('t.c')::uuid and persona_id = pg_temp.p(2)),'numeros',2,'cobros','[{"n":1,"numeros":1},{"n":2,"numeros":1}]'::jsonb)));
select public.activar_san(current_setting('t.c')::uuid);
select is((select count(*)::int from public.turnos_para_cambiar(pg_temp.f('t.c', 1))), 0, 'turnos_para_cambiar: nadie con quien cambiar si ya cobras en la otra fecha');
select throws_ok($$ select public.pedir_cambio(pg_temp.f('t.c', 1), pg_temp.m('t.c', 2), pg_temp.f('t.c', 2)) $$, 'P0001', 'Ya cobras en esa fecha', 'pedir_cambio: «Ya cobras en esa fecha»');

reset role;
-- el historial ve el cambio de la segunda fecha, sin inventar cambios en fotos viejas
select is((select jsonb_array_length(public.diff_fotos(
  '{"miembros":[{"miembro":"x","nombre":"N","numeros":2,"fijo":false,"n":3,"fecha":"2027-03-17","ns":[3,7]}]}'::jsonb,
  '{"miembros":[{"miembro":"x","nombre":"N","numeros":2,"fijo":false,"n":3,"fecha":"2027-03-17","ns":[3,6]}]}'::jsonb))), 1, 'diff_fotos: cambia solo su segunda fecha y el historial lo ve');
select is((select jsonb_array_length(public.diff_fotos(
  '{"miembros":[{"miembro":"x","nombre":"N","numeros":1,"fijo":false,"n":3,"fecha":"2027-03-17"}]}'::jsonb,
  '{"miembros":[{"miembro":"x","nombre":"N","numeros":1,"fijo":false,"n":3,"fecha":"2027-03-17"}]}'::jsonb))), 0, 'diff_fotos: una foto sin «ns» (sans de antes) no inventa cambios');

-- un san de antes (un cobro por persona) se comporta igual
select pg_temp.como(pg_temp.p(6));
select set_config('t.v', public.crear_san('{"nombre":"Viejo","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"orden":"a_mano","primer_pago":"2027-06-07","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.cv', (select codigo from public.agregar_enlace(current_setting('t.v')::uuid, 1)), true);
select public.armar_san(current_setting('t.v')::uuid, '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"},{"n":3,"fecha":"2027-06-21"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1}]},{"nombre":"B","numeros":1,"cobros":[{"n":2,"numeros":1}]},{"nombre":"C","numeros":1,"cobros":[{"n":3,"numeros":1}]}]'::jsonb);
select is((select count(*)::int from public.cobros k join public.fechas f on f.id = k.fecha_id where f.san_id = current_setting('t.v')::uuid), 3, 'San de antes: un cobro por persona');
select throws_ok($$ select public.armar_san(current_setting('t.v')::uuid, '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"},{"n":3,"fecha":"2027-06-21"}]'::jsonb,
  '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":2}]},{"nombre":"B","numeros":1,"cobros":[{"n":2,"numeros":1}]},{"nombre":"C","numeros":1,"cobros":[{"n":3,"numeros":1}]}]'::jsonb) $$,
  'P0001', 'Una persona no puede llevar más números de los que se cobran en una fecha.', 'Un solo cobro no pasa de los números por fecha (el tope sigue valiendo por cobro)');

select * from finish();
rollback;
