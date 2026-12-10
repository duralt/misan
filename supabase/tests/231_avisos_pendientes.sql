begin;
create extension if not exists pgtap with schema extensions;
select plan(39);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.f(q int) returns uuid language sql security definer as $$
  select c.fecha_id from public.cobros c join public.miembros m on m.id = c.miembro_id
   where m.san_id = current_setting('t.s')::uuid and m.persona_id = pg_temp.p(q) $$;
create function pg_temp.m(q int) returns uuid language sql security definer as $$
  select m.id from public.miembros m where m.san_id = current_setting('t.s')::uuid and m.persona_id = pg_temp.p(q) $$;
-- cuántos avisos del tipo t ve la persona q, y cuántos de ellos son pendientes
create function pg_temp.ve(q int, t text) returns text language plpgsql as $f$
declare r text;
begin
  perform pg_temp.como(pg_temp.p(q));
  select count(*) || '/' || count(*) filter (where pendiente) into r from public.mis_avisos(200) where tipo = t;
  return r;
end $f$;
create function pg_temp.nuevo() returns void language plpgsql as $f$
declare v uuid; c text; i int;
begin
  perform pg_temp.como(pg_temp.p(6));
  v := public.crear_san('{"nombre":"Pendientes","medios":true,"modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"primer_pago":"2027-06-07","mis_numeros":1,"entran_solos":true}'::jsonb);
  perform set_config('t.s', v::text, true);
  select clave into c from public.sanes where id = v;
  for i in 2..4 loop
    perform pg_temp.como(pg_temp.p(i));
    perform public.unirse_con_clave(c, 1);
  end loop;
  perform pg_temp.como(pg_temp.p(6));
  perform public.sortear_reparto(v);
  perform public.activar_san(v);
end $f$;
create function pg_temp.sin_app(v boolean) returns void language sql security definer as $$
  update public.miembros set sin_app = v, persona_id = case when v then null else pg_temp.p(5) end where id = current_setting('t.mi')::uuid $$;
create function pg_temp.fijar() returns void language plpgsql security definer as $f$
declare v_u uuid := gen_random_uuid();
begin
  insert into public.cubiertas (id, san_id, fecha_id, deudor_miembro_id, cubre_miembro_id, cobra_miembro_id, monto)
  values (v_u, current_setting('t.s')::uuid, pg_temp.f(3), pg_temp.m(4), pg_temp.m(6), pg_temp.m(3), 1000);
  perform set_config('t.u', v_u::text, true);
  perform public.aviso(pg_temp.p(4), 'cuota_cubierta', 'x', jsonb_build_object('cubierta_id', v_u, 'san_id', current_setting('t.s')));
  update public.divisiones set estado = 'por_devolver', persona_id = pg_temp.p(5) where id = current_setting('t.d')::uuid;
  perform public.aviso(pg_temp.p(5), 'division_por_devolver', 'x', jsonb_build_object('division_id', current_setting('t.d'), 'san_id', current_setting('t.s')));
  perform public.aviso(pg_temp.p(3), 'division_por_devolver', 'x', jsonb_build_object('division_id', current_setting('t.d'), 'san_id', current_setting('t.s')));
end $f$;
create function pg_temp.resolver() returns void language sql security definer as $$
  update public.cubiertas set estado = 'saldada' where id = current_setting('t.u')::uuid;
  update public.divisiones set estado = 'cancelada' where id = current_setting('t.d')::uuid $$;
create function pg_temp.limpiar() returns void language sql security definer as $$ delete from public.notificaciones $$;
-- un aviso cualquiera, escrito como lo hace el motor
create function pg_temp.avisar(q int, t text, d jsonb) returns void language sql security definer as $$
  select public.aviso(pg_temp.p(q), t, 'aviso de prueba', d) $$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100);
select pg_temp.nuevo();
select pg_temp.limpiar();

-- cambio de turno: pedido (a la otra persona) y por aprobar (a quien organiza)
select pg_temp.como(pg_temp.p(2));
select set_config('t.c', public.pedir_cambio(pg_temp.f(2), pg_temp.m(3), pg_temp.f(3))::text, true);
select is(pg_temp.ve(3, 'cambio_pedido'), '1/1', 'cambio_pedido: pendiente para quien debe responder');
select is(pg_temp.ve(2, 'cambio_pedido'), '0/0', 'y quien lo pidió no ve ese aviso');
select pg_temp.como(pg_temp.p(3));
select public.responder_cambio(current_setting('t.c')::uuid, true);
select is(pg_temp.ve(3, 'cambio_pedido'), '0/0', 'cambio_pedido: al responder, ya no sale');
select is(pg_temp.ve(6, 'cambio_por_aprobar'), '1/1', 'cambio_por_aprobar: pendiente para quien organiza');
select pg_temp.como(pg_temp.p(6));
select public.resolver_cambio(current_setting('t.c')::uuid, true);
select is(pg_temp.ve(6, 'cambio_por_aprobar'), '0/0', 'cambio_por_aprobar: al aprobar, ya no sale');
select is(pg_temp.ve(2, 'cambio_aceptado'), '1/0', 'cambio_aceptado: informativo, pendiente = false');

-- pago: quien recibe lo ve pendiente hasta que lo revisa
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(4));
select set_config('t.f3', pg_temp.f(3)::text, true);
select public.enviar_pago(current_setting('t.f3')::uuid, pg_temp.m(3), 1000);
select is(pg_temp.ve(3, 'pago_enviado'), '1/1', 'pago_enviado: pendiente para quien recibe');
select is(pg_temp.ve(4, 'pago_enviado'), '0/0', 'y quien pagó no lo ve');
select pg_temp.como(pg_temp.p(3));
select public.revisar_pago((select id from public.pagos where fecha_id = current_setting('t.f3')::uuid and estado = 'enviado' limit 1), 'confirmado');
select is(pg_temp.ve(3, 'pago_enviado'), '0/0', 'pago_enviado: al confirmar, ya no sale');
select is(pg_temp.ve(4, 'pago_revisado'), '1/0', 'pago_revisado: informativo');

-- recordatorio: pendiente mientras la cuota no esté enviada; dos recordatorios de la misma cuota, uno solo
select pg_temp.limpiar();
select pg_temp.avisar(2, 'recordatorio', jsonb_build_object('san_id', current_setting('t.s'), 'fecha_id', current_setting('t.f3')));
select pg_temp.avisar(2, 'recordatorio', jsonb_build_object('san_id', current_setting('t.s'), 'fecha_id', current_setting('t.f3')));
select is(pg_temp.ve(2, 'recordatorio'), '1/1', 'recordatorio: dos de la misma cuota salen como uno, pendiente');
select pg_temp.como(pg_temp.p(2));
select public.enviar_pago(current_setting('t.f3')::uuid, pg_temp.m(3), 1000);
select is(pg_temp.ve(2, 'recordatorio'), '0/0', 'recordatorio: al enviar el pago, ya no sale');
select is(pg_temp.ve(3, 'recordatorio'), '0/0', 'y quien cobra no lo ve');

-- salida: pedida (quien organiza), para ti (quien toma)
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(4));
select set_config('t.sal', public.pedir_salida(current_setting('t.s')::uuid, pg_temp.m(4))::text, true);
select is(pg_temp.ve(6, 'salida_pedida'), '1/1', 'salida_pedida: pendiente para quien organiza');
select pg_temp.como(pg_temp.p(6));
select public.tomar_numero(current_setting('t.sal')::uuid, 'Eddy', '809-555-0005');
select is(pg_temp.ve(6, 'salida_pedida'), '0/0', 'salida_pedida: al aparecer quien toma, ya no sale');
select is(pg_temp.ve(5, 'salida_para_ti'), '1/1', 'salida_para_ti: pendiente para quien toma');
select is(pg_temp.ve(4, 'salida_con_quien_toma'), '1/0', 'salida_con_quien_toma: informativo');
select pg_temp.como(pg_temp.p(5));
select public.responder_salida(current_setting('t.sal')::uuid, false);
select is(pg_temp.ve(5, 'salida_para_ti'), '0/0', 'salida_para_ti: al responder, ya no sale');
select pg_temp.como(pg_temp.p(4));
select public.cancelar_salida(current_setting('t.sal')::uuid);

-- división: pedida (a la persona), por aprobar (a quien organiza)
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(3));
select set_config('t.d', public.pedir_division(current_setting('t.s')::uuid, 'Eddy', '809-555-0005', 0.5)::text, true);
select is(pg_temp.ve(5, 'division_pedida'), '1/1', 'division_pedida: pendiente para la persona invitada');
select is(pg_temp.ve(6, 'division_pedida'), '1/0', 'division_pedida: a quien organiza solo se le informa');
select pg_temp.como(pg_temp.p(5));
select public.responder_division_persona(current_setting('t.d')::uuid, true);
select is(pg_temp.ve(5, 'division_pedida'), '0/0', 'division_pedida: al responder, ya no sale');
select is(pg_temp.ve(6, 'division_por_aprobar'), '1/1', 'division_por_aprobar: pendiente para quien organiza');
select pg_temp.como(pg_temp.p(6));
select public.responder_division(current_setting('t.d')::uuid, false);
select is(pg_temp.ve(6, 'division_por_aprobar'), '0/0', 'division_por_aprobar: al responder, ya no sale');

-- invitación y sin la app
select pg_temp.limpiar();
select pg_temp.como(pg_temp.p(6));
select set_config('t.g', public.crear_san('{"nombre":"Formando","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"primer_pago":"2027-06-07","mis_numeros":1}'::jsonb)::text, true);
select public.invitar(current_setting('t.g')::uuid, 'Eddy', '809-555-0005', 1);
select set_config('t.mi', (select id::text from public.miembros where san_id = current_setting('t.g')::uuid and persona_id = pg_temp.p(5)), true);
select is(pg_temp.ve(5, 'invitacion'), '1/1', 'invitacion: pendiente para quien la recibe');
select pg_temp.como(pg_temp.p(5));
select public.responder_invitacion(current_setting('t.mi')::uuid, true);
select is(pg_temp.ve(5, 'invitacion'), '0/0', 'invitacion: al aceptar, ya no sale');
select is(pg_temp.ve(6, 'invitacion_respondida'), '1/0', 'invitacion_respondida: informativo');
select pg_temp.limpiar();
select pg_temp.avisar(6, 'sin_app_ya_tiene_app', jsonb_build_object('san_id', current_setting('t.g'), 'miembro_id', current_setting('t.mi')));
select pg_temp.sin_app(true);
select is(pg_temp.ve(6, 'sin_app_ya_tiene_app'), '1/1', 'sin_app_ya_tiene_app: pendiente mientras siga sin la app');
select pg_temp.sin_app(false);
select is(pg_temp.ve(6, 'sin_app_ya_tiene_app'), '0/0', 'sin_app_ya_tiene_app: al pasarle su lugar, ya no sale');

-- cuota cubierta y división por devolver: el aviso se queda hasta que el estado cambia
select pg_temp.limpiar();
select pg_temp.fijar();
select is(pg_temp.ve(4, 'cuota_cubierta'), '1/1', 'cuota_cubierta: pendiente para quien debe devolver');
select is(pg_temp.ve(5, 'division_por_devolver'), '1/1', 'division_por_devolver: pendiente para quien entra');
select is(pg_temp.ve(3, 'division_por_devolver'), '1/0', 'division_por_devolver: a quien dividía solo se le informa');
select pg_temp.resolver();
select is(pg_temp.ve(4, 'cuota_cubierta'), '0/0', 'cuota_cubierta: al saldarse, ya no sale');
select is(pg_temp.ve(5, 'division_por_devolver'), '0/0', 'division_por_devolver: al cerrarse, ya no sale');

-- un pendiente se puede ignorar y no vuelve
select pg_temp.limpiar();
select pg_temp.avisar(2, 'recordatorio', jsonb_build_object('san_id', current_setting('t.s'), 'fecha_id', pg_temp.f(4)::text));
select pg_temp.como(pg_temp.p(2));
select is((select count(*)::int from public.mis_avisos(200) where pendiente), 1, 'Hay un pendiente');
select public.ocultar_aviso((select id from public.mis_avisos(200) where pendiente limit 1));
select is((select count(*)::int from public.mis_avisos(200)), 0, 'Ignorado: no vuelve');

-- informativo, ajeno y oculto
select pg_temp.limpiar();
select pg_temp.avisar(2, 'se_unio', '{}'::jsonb);
select is(pg_temp.ve(2, 'se_unio'), '1/0', 'se_unio: informativo');
select pg_temp.avisar(3, 'pago_enviado', jsonb_build_object('pago_id', 'f0000000-0000-4000-8000-0000000000aa'));
select is(pg_temp.ve(3, 'pago_enviado'), '0/0', 'un aviso de acción cuyo dato ya no existe no sale');
select pg_temp.avisar(3, 'pago_enviado', '{}'::jsonb);
select is(pg_temp.ve(3, 'pago_enviado'), '1/0', 'sin datos suficientes se trata como informativo');
select is(pg_temp.ve(4, 'pago_enviado'), '0/0', 'lo ajeno no se ve');

select * from finish();
rollback;
