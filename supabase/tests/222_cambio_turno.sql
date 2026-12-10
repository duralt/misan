begin;
create extension if not exists pgtap with schema extensions;
select plan(69);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
-- fecha y miembro de una persona en el san de la prueba (t.s)
create function pg_temp.f(n int) returns uuid language sql security definer as $$
  select c.fecha_id from public.cobros c join public.miembros m on m.id = c.miembro_id
   where m.san_id = current_setting('t.s')::uuid and m.persona_id = pg_temp.p(n) $$;
create function pg_temp.m(n int) returns uuid language sql security definer as $$
  select m.id from public.miembros m where m.san_id = current_setting('t.s')::uuid and m.persona_id = pg_temp.p(n) $$;
create function pg_temp.d(q int) returns text language sql security definer as $$
  select public.dia_corto(x.fecha) from public.fechas x where x.id = pg_temp.f(q) $$;
create function pg_temp.dato(q int, t text) returns jsonb language sql security definer as $$
  select datos from public.notificaciones where persona_id = pg_temp.p(q) and tipo = t $$;
create function pg_temp.txt(n int, t text) returns text language sql security definer as $$
  select string_agg(texto, ' | ' order by texto) from public.notificaciones where persona_id = pg_temp.p(n) and tipo = t $$;
create function pg_temp.avisos(n int) returns int language sql security definer as $$
  select count(*)::int from public.notificaciones where persona_id = pg_temp.p(n) and tipo like 'cambio%' $$;
create function pg_temp.qc(n int) returns text language sql security definer as $$ select public.quien_corto(pg_temp.p(n)) $$;
create function pg_temp.limpiar() returns void language sql security definer as $$ delete from public.notificaciones $$;
create function pg_temp.estado(c uuid) returns text language sql security definer as $$ select estado from public.cambios_turno where id = c $$;
create function pg_temp.nuevo() returns void language plpgsql as $f$
declare v uuid; c text; i int;
begin
  perform pg_temp.como(pg_temp.p(6));
  v := public.crear_san('{"nombre":"Cambios","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":5,"primer_pago":"2027-06-07","mis_numeros":1,"entran_solos":true}'::jsonb);
  perform set_config('t.s', v::text, true);
  select clave into c from public.sanes where id = v;
  for i in 2..5 loop
    perform pg_temp.como(pg_temp.p(i));
    perform public.unirse_con_clave(c, 1);
  end loop;
  perform pg_temp.como(pg_temp.p(6));
  perform public.sortear_reparto(v);
  perform public.activar_san(v);
end $f$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100);

-- 1. camino completo: A (02) pide, B (03) acepta, O (06) aprueba
select pg_temp.nuevo();
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(2));
select set_config('t.c', public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3))::text, true);
select is(pg_temp.estado(current_setting('t.c')::uuid), 'pedido', 'Nace «pedido»: falta B');
select is(pg_temp.txt(3, 'cambio_pedido'), (select public.nombre_corto(nombre) from public.miembros where id = pg_temp.m(2)) || ' quiere cambiar su turno del ' || pg_temp.d(2) || ' por el tuyo del ' || pg_temp.d(3) || ' en Cambios. Responde.', 'B recibe el aviso con el texto exacto');
select is(pg_temp.avisos(6), 0, 'O todavía no sabe nada');
select is(pg_temp.dato(3, 'cambio_pedido'), jsonb_build_object('san_id', current_setting('t.s'), 'cambio_id', current_setting('t.c')), 'El aviso lleva san_id y cambio_id');
select pg_temp.como(pg_temp.p(3));
select is(public.responder_cambio(current_setting('t.c')::uuid, true), 'por_aprobar', 'B acepta: falta O');
select is(pg_temp.txt(6, 'cambio_por_aprobar'), (select public.nombre_corto(nombre) from public.miembros where id = pg_temp.m(2)) || ' y ' || (select public.nombre_corto(nombre) from public.miembros where id = pg_temp.m(3)) || ' quieren cambiar sus turnos en Cambios: ' || pg_temp.d(2) || ' por ' || pg_temp.d(3) || '. Falta tu aprobación.', 'O recibe el aviso de aprobar');
select set_config('t.f2', pg_temp.f(2)::text, true);
select set_config('t.f3', pg_temp.f(3)::text, true);
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.resolver_cambio(current_setting('t.c')::uuid, true) $$, 'O aprueba');
select is(pg_temp.estado(current_setting('t.c')::uuid), 'aceptado', 'Queda aceptado');
select is((pg_temp.f(2), pg_temp.f(3)), (current_setting('t.f3')::uuid, current_setting('t.f2')::uuid), 'Los cobros quedaron intercambiados');
select ok(pg_temp.txt(2, 'cambio_aceptado') like 'Se aprobó el cambio en Cambios: ahora cobras el ' || pg_temp.d(2) || ' (antes el ' || pg_temp.d(3) || ').', 'A recibe el aviso con su día nuevo y el viejo');
select ok(pg_temp.txt(3, 'cambio_aceptado') like 'Se aprobó el cambio en Cambios: ahora cobras el ' || pg_temp.d(3) || ' (antes el ' || pg_temp.d(2) || ').', 'B también');
select is((select count(*)::int from public.movimientos_sorteo where san_id = current_setting('t.s')::uuid and tipo = 'cambio_aprobado'), 2, 'Quedan dos movimientos anotados');

-- 2. atajo: O es A
select pg_temp.nuevo();
select pg_temp.como(pg_temp.p(6));
select set_config('t.c', public.pedir_cambio(pg_temp.f(6), pg_temp.m(4), pg_temp.f(4))::text, true);
select is(pg_temp.estado(current_setting('t.c')::uuid), 'pedido', 'O pide: nace «pedido»');
select pg_temp.como(pg_temp.p(4));
select is(public.responder_cambio(current_setting('t.c')::uuid, true), 'aceptado', 'Cuando B acepta, como O es A, queda aceptado de una vez');
-- 3. atajo: O es B
select pg_temp.nuevo();
select pg_temp.como(pg_temp.p(5));
select set_config('t.c', public.pedir_cambio(pg_temp.f(5), pg_temp.m(6), pg_temp.f(6))::text, true);
select pg_temp.como(pg_temp.p(6));
select is(public.responder_cambio(current_setting('t.c')::uuid, true), 'aceptado', 'Si O es B, su «Aceptar» lo deja aceptado');
-- 4. atajo: B sin la app (lo lleva O)
select pg_temp.nuevo();
reset role;
select set_config('t.m4', pg_temp.m(4)::text, true);
select set_config('t.f4', pg_temp.f(4)::text, true);
update public.miembros set sin_app = true, persona_id = null where id = current_setting('t.m4')::uuid;
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(2));
select set_config('t.c', public.pedir_cambio(pg_temp.f(2), current_setting('t.m4')::uuid, current_setting('t.f4')::uuid)::text, true);
select is(pg_temp.estado(current_setting('t.c')::uuid), 'por_aprobar', 'B sin app: nace «por_aprobar»');
select is(pg_temp.avisos(6), 1, 'y O recibe el aviso de aprobar');
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.resolver_cambio(current_setting('t.c')::uuid, false) $$, 'O no aprueba');
select is(pg_temp.estado(current_setting('t.c')::uuid), 'rechazado', 'Queda rechazado');
select is(pg_temp.txt(2, 'cambio_rechazado'), pg_temp.qc(6) || ' no aceptó el cambio de turno en Cambios. Tu turno sigue el ' || pg_temp.d(2) || '.', 'A recibe el aviso de rechazo');

-- 5. rechaza B
select pg_temp.nuevo();
select pg_temp.como(pg_temp.p(3));
select set_config('t.c', public.pedir_cambio(pg_temp.f(3), pg_temp.m(5), pg_temp.f(5))::text, true);
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(5));
select is(public.responder_cambio(current_setting('t.c')::uuid, false), 'rechazado', 'B dice que no');
select is(pg_temp.txt(3, 'cambio_rechazado'), pg_temp.qc(5) || ' no aceptó el cambio de turno en Cambios. Tu turno sigue el ' || pg_temp.d(3) || '.', 'A recibe el aviso');
select is(pg_temp.avisos(5) + pg_temp.avisos(6), 0, 'Nadie más recibe aviso');
-- 6. rechaza O después de que B aceptó: avisan a A y a B
select pg_temp.como(pg_temp.p(3));
select set_config('t.c', public.pedir_cambio(pg_temp.f(3), pg_temp.m(5), pg_temp.f(5))::text, true);
select pg_temp.como(pg_temp.p(5));
select public.responder_cambio(current_setting('t.c')::uuid, true);
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(6));
select public.resolver_cambio(current_setting('t.c')::uuid, false);
select is(pg_temp.avisos(3) + pg_temp.avisos(5), 2, 'Si O dice que no, avisan a A y a B');
select is(pg_temp.txt(5, 'cambio_rechazado'), pg_temp.qc(6) || ' no aceptó el cambio de turno en Cambios. Tu turno sigue el ' || pg_temp.d(5) || '.', 'con el día de cada uno');
-- 7. cancela A
select pg_temp.como(pg_temp.p(3));
select set_config('t.c', public.pedir_cambio(pg_temp.f(3), pg_temp.m(5), pg_temp.f(5))::text, true);
select pg_temp.limpiar();
select lives_ok($$ select public.cancelar_cambio(current_setting('t.c')::uuid) $$, 'A retira su pedido');
select is(pg_temp.estado(current_setting('t.c')::uuid), 'cancelado', 'Queda cancelado');
select is(pg_temp.txt(5, 'cambio_cancelado'), pg_temp.qc(3) || ' retiró el cambio de turno que había pedido en Cambios.', 'B recibe el aviso');
select is(pg_temp.avisos(6), 0, 'O no, porque aún no le tocaba');
select set_config('t.c', public.pedir_cambio(pg_temp.f(3), pg_temp.m(5), pg_temp.f(5))::text, true);
select pg_temp.como(pg_temp.p(5));
select public.responder_cambio(current_setting('t.c')::uuid, true);
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(3));
select public.cancelar_cambio(current_setting('t.c')::uuid);
select is(pg_temp.avisos(5) + pg_temp.avisos(6), 2, 'Retirado en «por_aprobar»: avisan a B y a O');

-- 8. los ajenos no pueden
select set_config('t.c', public.pedir_cambio(pg_temp.f(3), pg_temp.m(5), pg_temp.f(5))::text, true);
select pg_temp.como(pg_temp.p(1));
select throws_ok($$ select public.responder_cambio(current_setting('t.c')::uuid, true) $$, 'P0001', 'Solo responde quien recibe el pedido', 'Un ajeno no responde');
select throws_ok($$ select public.cancelar_cambio(current_setting('t.c')::uuid) $$, 'P0001', 'Solo quien pidió el cambio puede retirarlo', 'Un ajeno no retira');
select throws_ok($$ select public.resolver_cambio(current_setting('t.c')::uuid, true) $$, 'P0001', 'Solo quien organiza resuelve cambios', 'Un ajeno no aprueba');
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.responder_cambio(current_setting('t.c')::uuid, true) $$, 'P0001', 'Solo responde quien recibe el pedido', 'A no responde su propio pedido');
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ select public.cancelar_cambio(current_setting('t.c')::uuid) $$, 'P0001', 'Solo quien pidió el cambio puede retirarlo', 'B no lo retira');
select throws_ok($$ select public.resolver_cambio(current_setting('t.c')::uuid, true) $$, 'P0001', 'Solo quien organiza resuelve cambios', 'B no aprueba');
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.resolver_cambio(current_setting('t.c')::uuid, true) $$, 'P0001', 'Falta que la otra persona acepte el cambio', 'O no aprueba antes que B responda');
select throws_ok($$ select public.responder_cambio(current_setting('t.c')::uuid, true) $$, 'P0001', 'Solo responde quien recibe el pedido', 'O no responde por B');
select pg_temp.como(pg_temp.p(5));
select public.responder_cambio(current_setting('t.c')::uuid, true);
select throws_ok($$ select public.responder_cambio(current_setting('t.c')::uuid, true) $$, 'P0001', 'Ese cambio ya no espera tu respuesta', 'B no responde dos veces');
select pg_temp.como(pg_temp.p(3));
select public.cancelar_cambio(current_setting('t.c')::uuid);
select throws_ok($$ select public.cancelar_cambio(current_setting('t.c')::uuid) $$, 'P0001', 'Ese cambio ya se resolvió', 'Retirado no se retira otra vez');

-- 9. cada regla con su mensaje
select pg_temp.nuevo();
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.pedir_cambio(pg_temp.f(2), pg_temp.m(2), pg_temp.f(2)) $$, 'P0001', 'No puedes cambiar contigo mismo', 'Contigo mismo no');
reset role;
update public.fechas set fecha = public.hoy_rd() where id = pg_temp.f(3);
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3)) $$, 'P0001', 'Solo se cambian turnos de fechas que no han llegado', 'Una fecha que es hoy ya llegó');
reset role;
update public.fechas set fecha = public.hoy_rd() - 3 where id = pg_temp.f(3);
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3)) $$, 'P0001', 'Solo se cambian turnos de fechas que no han llegado', 'Ni una pasada');
reset role;
update public.fechas set fecha = public.hoy_rd() + 30 where id = pg_temp.f(3);
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado) values (pg_temp.f(3), pg_temp.m(4), pg_temp.m(3), 'cuota', 1000, 'enviado');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3)) $$, 'P0001', 'Ese turno ya tiene pagos: no se puede cambiar', 'Con un pago enviado no');
reset role;
update public.pagos set estado = 'confirmado' where fecha_id = pg_temp.f(3);
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3)) $$, 'P0001', 'Ese turno ya tiene pagos: no se puede cambiar', 'Con uno confirmado tampoco');
reset role;
update public.pagos set estado = 'rechazado' where fecha_id = pg_temp.f(3);
select pg_temp.como(pg_temp.p(2));
select lives_ok($$ select public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3)) $$, 'Un pago rechazado no cuenta');
select pg_temp.como(pg_temp.p(5));
select throws_ok($$ select public.pedir_cambio(pg_temp.f(5), pg_temp.m(3), pg_temp.f(3)) $$, 'P0001', 'Ya hay un cambio pendiente con ese turno', 'Un turno con cambio abierto no entra en otro');
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.pedir_cambio(pg_temp.f(3), pg_temp.m(4), pg_temp.f(4)) $$, 'P0001', 'Ya hay un cambio pendiente con ese turno', 'Ni el de B para pedir uno suyo');
reset role;
delete from public.cambios_turno;
update public.pagos set estado = 'confirmado' where fecha_id = pg_temp.f(3);
update public.pagos set estado = 'rechazado' where fecha_id = pg_temp.f(3);
update public.fechas set entregada = true where id = pg_temp.f(3);
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3)) $$, 'P0001', 'Ese turno ya tiene pagos: no se puede cambiar', 'Con la entrega anotada tampoco');
reset role;
update public.fechas set entregada = false where id = pg_temp.f(3);
update public.cobros set numeros = 2 where fecha_id = pg_temp.f(3);
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3)) $$, 'P0001', 'Solo se pueden cambiar turnos entre quienes llevan los mismos números', 'Con otros números no');

-- 10. turnos_para_cambiar: solo lo que se puede
select pg_temp.nuevo();
reset role;
update public.fechas set fecha = public.hoy_rd() - 1 where id = pg_temp.f(3);
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado) values (pg_temp.f(4), pg_temp.m(5), pg_temp.m(4), 'cuota', 1000, 'enviado');
update public.cobros set numeros = 2 where fecha_id = pg_temp.f(5);
select pg_temp.como(pg_temp.p(2));
select is((select count(*)::int from public.turnos_para_cambiar(pg_temp.f(2))), 1, 'Quedan 1 de 4: sin la pasada, sin pagos, sin otros números');
select is((select miembro_id from public.turnos_para_cambiar(pg_temp.f(2))), pg_temp.m(6), 'y es el de quien organiza');
select is((select numeros from public.turnos_para_cambiar(pg_temp.f(2))), 1::numeric, 'con sus números');
select pg_temp.como(pg_temp.p(6));
select set_config('t.c', public.pedir_cambio(pg_temp.f(6), pg_temp.m(2), pg_temp.f(2))::text, true);
select pg_temp.como(pg_temp.p(2));
select is((select count(*)::int from public.turnos_para_cambiar(pg_temp.f(2))), 0, 'Con un cambio abierto ya no sale');
select pg_temp.como(pg_temp.p(1));
select is((select count(*)::int from public.turnos_para_cambiar(pg_temp.f(2))), 0, 'Un ajeno no ve nada');

-- 11. al aprobar con un pago metido entre medio: error y el cambio sigue como estaba
select pg_temp.nuevo();
select pg_temp.como(pg_temp.p(2));
select set_config('t.c', public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3))::text, true);
select pg_temp.como(pg_temp.p(3));
select public.responder_cambio(current_setting('t.c')::uuid, true);
reset role;
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado) values (pg_temp.f(3), pg_temp.m(4), pg_temp.m(3), 'cuota', 1000, 'enviado');
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.resolver_cambio(current_setting('t.c')::uuid, true) $$, 'P0001', 'Ese turno ya tiene pagos: no se puede cambiar', 'Al aprobar con un pago de por medio: error con el motivo');
select is(pg_temp.estado(current_setting('t.c')::uuid), 'por_aprobar', 'y nada cambió: sigue por aprobar');
select lives_ok($$ select public.resolver_cambio(current_setting('t.c')::uuid, false) $$, 'O lo cierra con «No aprobar»');
select is(pg_temp.estado(current_setting('t.c')::uuid), 'rechazado', 'y queda rechazado');

-- 12. mis_cambios
select pg_temp.nuevo();
select pg_temp.como(pg_temp.p(2));
select set_config('t.c', public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3))::text, true);
select is((select mi_papel || '/' || puedo_responder || '/' || puedo_aprobar || '/' || puedo_cancelar from public.mis_cambios(current_setting('t.s')::uuid)), 'pido/false/false/true', 'A: pido, solo puede retirar');
select pg_temp.como(pg_temp.p(3));
select is((select mi_papel || '/' || puedo_responder || '/' || puedo_aprobar || '/' || puedo_cancelar from public.mis_cambios(current_setting('t.s')::uuid)), 'me_piden/true/false/false', 'B: me piden, puede responder');
select pg_temp.como(pg_temp.p(6));
select is((select mi_papel || '/' || puedo_responder || '/' || puedo_aprobar || '/' || puedo_cancelar from public.mis_cambios(current_setting('t.s')::uuid)), 'organizo/false/false/false', 'O lo ve, pero aún no puede aprobar');
select pg_temp.como(pg_temp.p(3));
select public.responder_cambio(current_setting('t.c')::uuid, true);
select pg_temp.como(pg_temp.p(6));
select is((select estado || '/' || puedo_aprobar from public.mis_cambios() where san_id = current_setting('t.s')::uuid), 'por_aprobar/true', 'Con B aceptado, O puede aprobar (sin filtrar por san)');
select is((select san_nombre || '/' || de_nombre || '/' || con_nombre from public.mis_cambios() where san_id = current_setting('t.s')::uuid), 'Cambios/' || (select public.nombre_corto(nombre) from public.miembros where id = pg_temp.m(2)) || '/' || (select public.nombre_corto(nombre) from public.miembros where id = pg_temp.m(3)), 'con el nombre del san y los nombres cortos');
select pg_temp.como(pg_temp.p(1));
select is((select count(*)::int from public.mis_cambios()), 0, 'Un ajeno no ve nada');
select pg_temp.como(pg_temp.p(6));
select public.resolver_cambio(current_setting('t.c')::uuid, true);
select is((select estado from public.mis_cambios(current_setting('t.s')::uuid)), 'aceptado', 'Un cambio resuelto se ve unos días');
reset role;
update public.cambios_turno set resuelto_en = now() - interval '8 days';
select pg_temp.como(pg_temp.p(6));
select is((select count(*)::int from public.mis_cambios() where san_id = current_setting('t.s')::uuid), 0, 'y a los 8 días ya no');

-- 13. tope diario: 5 pedidos
select pg_temp.nuevo();
reset role;
insert into public.topes_diarios (persona_id, dia, tipo, n) values (pg_temp.p(2), public.hoy_rd(), 'cambios', 4) on conflict (persona_id, dia, tipo) do update set n = excluded.n;
select pg_temp.como(pg_temp.p(2));
select lives_ok($$ select public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3)) $$, 'El quinto pedido del día pasa');
reset role;
insert into public.topes_diarios (persona_id, dia, tipo, n) values (pg_temp.p(4), public.hoy_rd(), 'cambios', 5) on conflict (persona_id, dia, tipo) do update set n = excluded.n;
select pg_temp.como(pg_temp.p(4));
select throws_ok($$ select public.pedir_cambio(pg_temp.f(4), pg_temp.m(5), pg_temp.f(5)) $$, 'P0001', 'Llegaste al tope de hoy (5 pedidos de cambio de turno). Mañana puedes seguir.', 'El sexto pedido del día se rechaza');

select * from finish();
rollback;
