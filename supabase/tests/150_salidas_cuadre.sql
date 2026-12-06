begin;
create extension if not exists pgtap with schema extensions;
select plan(170);
insert into public.topes_personas (persona_id, tipo, limite) values ('a0000000-0000-4000-8000-000000000006', 'sanes', 100000), ('a0000000-0000-4000-8000-000000000006', 'personas', 100000);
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

-- Gente: 06 organiza (Marisol), 02 Darío, 03 Junior, 04 Ana Lucía, 05 Eddy (persona nueva), 01 Yokasta (de fuera)
-- Un san de 6 con cuota de RD$2,000: Marisol n1, Junior n2, Ana n3, Fantasma Uno n4, Darío n5, Fantasma Dos n6.
create function pg_temp.mk(p_nombre text, p_pasadas int) returns uuid language plpgsql as $f$
declare s uuid; r record;
begin
  perform pg_temp.como('a0000000-0000-4000-8000-000000000006');
  s := public.crear_san(jsonb_build_object('nombre', p_nombre, 'modalidad', 'por_numeros', 'frecuencia', 'semanal', 'dias', '[1]'::jsonb,
         'cuota', 2000, 'cupo', 6, 'numeros_por_fecha', 1, 'tope_por_persona', 1, 'medios', true, 'orden', 'a_mano', 'primer_pago', '2027-12-06', 'mis_numeros', 1));
  perform public.armar_san(s,
    '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"},{"n":3,"fecha":"2027-12-20"},{"n":4,"fecha":"2027-12-27"},{"n":5,"fecha":"2028-01-03"},{"n":6,"fecha":"2028-01-10"}]'::jsonb,
    '[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},
      {"nombre":"Junior","telefono":"809-555-0003","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]},
      {"nombre":"Ana Lucía","telefono":"809-555-0004","numeros":1,"cobros":[{"n":3,"numeros":1,"pedido":true}]},
      {"nombre":"Fantasma Uno","telefono":"809-555-0090","numeros":1,"cobros":[{"n":4,"numeros":1,"pedido":true}]},
      {"nombre":"Darío","telefono":"809-555-0002","numeros":1,"cobros":[{"n":5,"numeros":1,"pedido":true}]},
      {"nombre":"Fantasma Dos","telefono":"809-555-0091","numeros":1,"cobros":[{"n":6,"numeros":1,"pedido":true}]}]'::jsonb);
  for r in select u from unnest(array['a0000000-0000-4000-8000-000000000002','a0000000-0000-4000-8000-000000000003','a0000000-0000-4000-8000-000000000004']::uuid[]) u loop
    perform pg_temp.como(r.u);
    perform public.responder_invitacion((select id from public.miembros where san_id = s and persona_id = auth.uid()), true);
  end loop;
  reset role;
  update public.miembros set estado = 'activo' where san_id = s and estado = 'invitado';
  -- fechas: las primeras p_pasadas ya llegaron, las demás vienen
  update public.fechas set fecha = current_date + ((n - p_pasadas - 1) * 7 + 7) - 0 where san_id = s and n > p_pasadas;
  update public.fechas set fecha = current_date - ((p_pasadas - n + 1) * 7) where san_id = s and n <= p_pasadas;
  perform pg_temp.como('a0000000-0000-4000-8000-000000000006');
  perform public.activar_san(s);
  reset role;
  return s;
end $f$;
create function pg_temp.mm(s uuid, nom text) returns uuid language sql as $f$ select id from public.miembros where san_id = s and nombre = nom order by id limit 1 $f$;
create function pg_temp.pagar(s uuid, de text, p_n int) returns void language sql as $f$
  insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
  select f.id, pg_temp.mm(s, de), c.miembro_id, 'cuota', 2000, 'confirmado'
    from public.fechas f join public.cobros c on c.fecha_id = f.id where f.san_id = s and f.n = p_n $f$;

-- =====================================================================
-- 1 · Salir antes de cobrar: toma otra persona y devuelve lo pagado
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Salida', 3)::text, true);
select set_config('t.s', current_setting('t.cur'), true);
update public.sanes set foto_anotada = public.foto_lista(id) where id = current_setting('t.cur')::uuid;
select set_config('t.org', pg_temp.mm(current_setting('t.cur')::uuid, 'Marisol Cruz')::text, true);
select set_config('t.dar', pg_temp.mm(current_setting('t.cur')::uuid, 'Darío')::text, true);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 2);

-- sin la tercera cuota (ya venció) no se sale
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.pedir_salida(current_setting('t.s')::uuid) $$, 'P0001', 'Págala antes de salir.', 'Con una cuota vencida sin pagar no se sale');
reset role;
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 3);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.pedir_salida(current_setting('t.s')::uuid) $$, 'Con todo al día pide salir');
select set_config('t.sal', (select id::text from public.salidas where san_id = current_setting('t.s')::uuid), true);
select is((select estado from public.salidas where id = current_setting('t.sal')::uuid), 'buscando', 'Queda buscando quién tome el número');
select throws_ok($$ select public.pedir_salida(current_setting('t.s')::uuid) $$, 'P0001', 'Ya hay una salida abierta para esa persona.', 'No se abren dos salidas');
select is((select count(*)::int from public.notificaciones where tipo = 'salida_pedida'), 0, 'Quien pide no recibe su propio aviso');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from public.notificaciones where tipo = 'salida_pedida'), 1, 'Quien organiza recibe el aviso');
select throws_ok($$ select public.tomar_numero(current_setting('t.sal')::uuid, 'Eddy', '809-555-0003') $$, 'P0001',
  'Ya cobra en otra fecha de este san: busca a otra persona.', 'Quien ya cobra en el san no toma el número');
select throws_ok($$ select public.tomar_numero(current_setting('t.sal')::uuid, 'Eddy', null) $$, 'P0001', 'Falta el teléfono', 'Con nombre pero sin teléfono no vale');
select lives_ok($$ select public.tomar_numero(current_setting('t.sal')::uuid, 'Eddy', '809-555-0005') $$, 'Se propone a una persona nueva');
select is((select estado from public.salidas where id = current_setting('t.sal')::uuid), 'esperando_persona', 'Espera la respuesta de la persona nueva');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Eddy' and estado = 'invitado'), 1, 'La persona nueva entra como invitada');

-- la persona nueva rechaza: vuelve a buscar y no queda rastro
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.pagar_devolucion(current_setting('t.sal')::uuid, 1000) $$, 'P0001', 'Esa salida no está esperando una devolución', 'Antes de aceptar no devuelve nada');
select lives_ok($$ select public.responder_salida(current_setting('t.sal')::uuid, false) $$, 'La persona nueva rechaza');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select estado from public.salidas where id = current_setting('t.sal')::uuid), 'buscando', 'La salida vuelve a buscar');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Eddy'), 0, 'Y la persona rechazada no queda en el san');
select lives_ok($$ select public.tomar_numero(current_setting('t.sal')::uuid, 'Eddy', '809-555-0005') $$, 'Se vuelve a proponer');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.responder_salida(current_setting('t.sal')::uuid, true) $$, 'P0001', 'Esa salida no es para ti', 'Otra persona no responde por ella');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.responder_salida(current_setting('t.sal')::uuid, true) $$, 'La persona nueva acepta');
select is((select estado from public.salidas where id = current_setting('t.sal')::uuid), 'por_devolver', 'Queda por devolver');
select results_eq($$ select monto, devuelto, falta from public.cuenta_de_salida(current_setting('t.sal')::uuid) $$, $$ values (6000, 0, 6000) $$, 'La cuenta: RD$6,000 confirmados, nada devuelto');
select throws_ok($$ select public.pagar_devolucion(current_setting('t.sal')::uuid, 6500) $$, 'P0001', 'El monto pasa lo que falta devolver (RD$6000)', 'No devuelve de más');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.pagar_devolucion(current_setting('t.sal')::uuid, 1000) $$, 'P0001', 'Solo quien toma el número devuelve lo pagado', 'Otro no devuelve por ella');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.pagar_devolucion(current_setting('t.sal')::uuid, 4000) $$, 'Devuelve RD$4,000');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where salida_id = current_setting('t.sal')::uuid and estado = 'enviado'), 'confirmado') $$, 'Quien salía confirma que le llegaron');
select is((select estado from public.salidas where id = current_setting('t.sal')::uuid), 'por_devolver', 'Con 4,000 sigue por devolver');
select results_eq($$ select monto, devuelto, falta from public.cuenta_de_salida(current_setting('t.sal')::uuid) $$, $$ values (6000, 4000, 2000) $$, 'Faltan RD$2,000');
select throws_ok($$ select public.cancelar_salida(current_setting('t.sal')::uuid) $$, 'P0001', 'Ya hay dinero devuelto: no se puede cancelar.', 'Con dinero devuelto no se cancela');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.pagar_devolucion(current_setting('t.sal')::uuid, 2000) $$, 'Devuelve el resto');
select is((select estado from public.salidas where id = current_setting('t.sal')::uuid), 'por_devolver', 'Enviado y sin confirmar todavía no se aplica');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where salida_id = current_setting('t.sal')::uuid and estado = 'enviado'), 'confirmado') $$, 'Confirma el resto');
select is((select estado from public.salidas where id = current_setting('t.sal')::uuid), 'aplicada', 'Con todo confirmado se aplica sola');
reset role;
select is((select estado from public.miembros where id = current_setting('t.dar')::uuid), 'salio', 'Quien salía queda como «salió»');
select is((select m.nombre from public.cobros c join public.fechas f on f.id = c.fecha_id join public.miembros m on m.id = c.miembro_id
            where f.san_id = current_setting('t.s')::uuid and f.n = 5), 'Eddy', 'El cobro pasa a la persona nueva');
select is((select estado from public.miembros where san_id = current_setting('t.s')::uuid and nombre = 'Eddy'), 'activo', 'Y la persona nueva queda activa');
select results_eq($$ select e.debe from public.estado_cuotas e join public.fechas f on f.id = e.fecha_id join public.miembros m on m.id = e.miembro_id
                      where f.san_id = current_setting('t.s')::uuid and f.n = 4 and m.nombre = 'Eddy' $$, $$ values (2000) $$, 'La próxima cuota la debe la persona nueva');
select is((select count(*)::int from public.estado_cuotas e where e.miembro_id = current_setting('t.dar')::uuid), 0, 'Quien salió ya no debe cuotas');
select ok((select count(*) from public.movimientos_sorteo where san_id = current_setting('t.s')::uuid and tipo = 'salida') >= 1, 'Queda anotada la salida en los movimientos');
select is((select sum(saldo)::int from public.cuadre_calculo(current_setting('t.s')::uuid)), 0, 'El cuadre del san suma cero (con quien salió)');

-- =====================================================================
-- 2 · «Lo tomo yo»: quien organiza toma el número aunque ya cobre en otra fecha
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Lo tomo yo', 3)::text, true);
select set_config('t.s2', current_setting('t.cur'), true);
select set_config('t.org2', pg_temp.mm(current_setting('t.cur')::uuid, 'Marisol Cruz')::text, true);
select set_config('t.dar2', pg_temp.mm(current_setting('t.cur')::uuid, 'Darío')::text, true);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 2);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 3);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.pedir_salida(current_setting('t.s2')::uuid, current_setting('t.dar2')::uuid) $$, 'P0001',
  'Solo quien organiza saca a otra persona del san', 'Una persona común no saca a otra');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.pedir_salida(current_setting('t.s2')::uuid, current_setting('t.org2')::uuid) $$, 'P0001',
  'Quien organiza no puede salir del san.', 'Quien organiza no puede salir');
select lives_ok($$ select public.pedir_salida(current_setting('t.s2')::uuid, current_setting('t.dar2')::uuid) $$, 'Quien organiza saca a Darío');
select set_config('t.sal2', (select id::text from public.salidas where san_id = current_setting('t.s2')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.tomar_numero(current_setting('t.sal2')::uuid) $$, 'P0001', 'Solo quien organiza decide quién toma el número', 'Solo quien organiza decide quién toma el número');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.tomar_numero(current_setting('t.sal2')::uuid) $$, '«Lo tomo yo»: quien organiza toma el número aunque cobre el primero');
select is((select estado from public.salidas where id = current_setting('t.sal2')::uuid), 'por_devolver', 'Va directo a devolver');
select results_eq($$ select monto, devuelto, falta from public.cuenta_de_salida(current_setting('t.sal2')::uuid) $$, $$ values (6000, 0, 6000) $$, 'Quien organiza debe devolver RD$6,000');
select lives_ok($$ select public.pagar_devolucion(current_setting('t.sal2')::uuid, 6000) $$, 'Quien organiza devuelve lo pagado');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where salida_id = current_setting('t.sal2')::uuid and estado = 'enviado'), 'confirmado') $$, 'Darío confirma');
reset role;
select is((select estado from public.salidas where id = current_setting('t.sal2')::uuid), 'aplicada', 'Se aplica');
select is((select count(*)::int from public.cobros where miembro_id = current_setting('t.org2')::uuid), 2, 'Quien organiza queda con dos cobros');
select is((select count(*)::int from public.cobros where miembro_id = current_setting('t.org2')::uuid and tomado_de = current_setting('t.dar2')::uuid), 1, 'Uno de ellos es el tomado de Darío');
select is((select numeros from public.miembros where id = current_setting('t.org2')::uuid), 2.0, 'Y ahora tiene 2 números');
select results_eq($$ select e.debe from public.estado_cuotas e join public.fechas f on f.id = e.fecha_id
                      where f.san_id = current_setting('t.s2')::uuid and f.n = 4 and e.miembro_id = current_setting('t.org2')::uuid $$,
  $$ values (4000) $$, 'Debe 2 cuotas (RD$4,000) en cada fecha');
select throws_ok($$ insert into public.cobros (fecha_id, miembro_id, numeros, via) select id, miembro_id, 1, 'directo' from (
    select f.id, pg_temp.mm(current_setting('t.s2')::uuid, 'Junior') as miembro_id from public.fechas f where f.san_id = current_setting('t.s2')::uuid and f.n = 6) q $$,
  '23505', null, 'Nadie más puede cobrar en una segunda fecha');
select throws_ok($$ insert into public.cobros (fecha_id, miembro_id, numeros, via, tomado_de) select f.id, pg_temp.mm(current_setting('t.s2')::uuid, 'Junior'), 1, 'directo', current_setting('t.dar2')::uuid
    from public.fechas f where f.san_id = current_setting('t.s2')::uuid and f.n = 6 $$,
  'P0001', 'Un cobro tomado solo puede ser de quien organiza el san', 'Un cobro «tomado» solo puede ser de quien organiza');
select is((select sum(saldo)::int from public.cuadre_calculo(current_setting('t.s2')::uuid)), 0, 'El cuadre suma cero también con «Lo tomo yo»');

-- =====================================================================
-- 3 · «La cubro yo»
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Cubro', 3)::text, true);
select set_config('t.s3', current_setting('t.cur'), true);
select set_config('t.org3', pg_temp.mm(current_setting('t.cur')::uuid, 'Marisol Cruz')::text, true);
select set_config('t.ana3', pg_temp.mm(current_setting('t.cur')::uuid, 'Ana Lucía')::text, true);
select set_config('t.jun3', pg_temp.mm(current_setting('t.cur')::uuid, 'Junior')::text, true);
select set_config('t.f2', (select id::text from public.fechas where san_id = current_setting('t.cur')::uuid and n = 2), true);
select set_config('t.f1', (select id::text from public.fechas where san_id = current_setting('t.cur')::uuid and n = 1), true);
select set_config('t.f4', (select id::text from public.fechas where san_id = current_setting('t.cur')::uuid and n = 4), true);

select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.cubrir_cuota(current_setting('t.f2')::uuid, current_setting('t.ana3')::uuid) $$, 'P0001', 'Solo quien organiza cubre cuotas', 'Solo quien organiza cubre');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.cubrir_cuota(current_setting('t.f4')::uuid, current_setting('t.ana3')::uuid) $$, 'P0001', 'Esa fecha todavía no llega', 'No se cubre una fecha que no ha llegado');
select throws_ok($$ select public.cubrir_cuota(current_setting('t.f2')::uuid, current_setting('t.org3')::uuid) $$, 'P0001', 'No puedes cubrir tu propia cuota', 'No cubre la suya');
select lives_ok($$ select public.cubrir_cuota(current_setting('t.f2')::uuid, current_setting('t.ana3')::uuid) $$, 'Cubre la cuota vencida de Ana (cobra Junior)');
select results_eq($$ select de_miembro_id = current_setting('t.org3')::uuid, para_miembro_id = current_setting('t.jun3')::uuid, monto, estado::text
                       from public.pagos where cubierta_id is not null $$, $$ values (true, true, 2000, 'enviado') $$, 'Se crea el pago de quien organiza hacia quien cobra');
select results_eq($$ select confirmado, cubierto, debe_a_quien_cubrio from public.estado_cuotas
                      where fecha_id = current_setting('t.f2')::uuid and miembro_id = current_setting('t.ana3')::uuid $$, $$ values (0, 0, 2000) $$,
  'Mientras no confirman el pago de quien cubre, no cuenta como recibido');
select throws_ok($$ select public.cubrir_cuota(current_setting('t.f2')::uuid, current_setting('t.ana3')::uuid) $$, 'P0001', 'Esa cuota ya está cubierta', 'No se cubre dos veces');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select throws_ok($$ select public.enviar_pago(current_setting('t.f2')::uuid, current_setting('t.jun3')::uuid, 2000) $$, 'P0001',
  'Marisol Cruz cubrió esa cuota: págale a Marisol Cruz.', 'Ana ya no le paga directo a Junior');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where cubierta_id is not null), 'confirmado') $$, 'Junior confirma lo que le mandó quien organiza');
select results_eq($$ select confirmado, cubierto, debe_a_quien_cubrio, al_dia from public.estado_cuotas
                      where fecha_id = current_setting('t.f2')::uuid and miembro_id = current_setting('t.ana3')::uuid $$, $$ values (2000, 2000, 2000, true) $$,
  'Confirmado: cuenta como pagada y se ve que le debe a quien cubrió');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s3')::uuid)), 0, 'El cuadre suma cero con una cuota cubierta');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.devolver_cubierta((select id from public.cubiertas limit 1)) $$, 'P0001', 'Solo quien debía devuelve lo cubierto', 'Solo quien debía devuelve');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select lives_ok($$ select public.devolver_cubierta((select id from public.cubiertas limit 1)) $$, 'Ana le devuelve a quien cubrió');
select throws_ok($$ select public.devolver_cubierta((select id from public.cubiertas limit 1)) $$, 'P0001', 'Ya enviaste esa devolución', 'Y no la envía dos veces');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select estado from public.cubiertas limit 1), 'abierta', 'Sin confirmar sigue abierta');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where tipo::text = 'devolucion' and estado = 'enviado'), 'confirmado') $$, 'Quien cubrió confirma');
select is((select estado from public.cubiertas limit 1), 'saldada', 'Queda saldada');
select is((select debe_a_quien_cubrio from public.estado_cuotas where fecha_id = current_setting('t.f2')::uuid and miembro_id = current_setting('t.ana3')::uuid), 0, 'Y ya no debe nada');
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s3')::uuid)), 0, 'El cuadre sigue sumando cero');

-- cuando quien cobra es quien organiza no hay pago: cuenta como recibido
select lives_ok($$ select public.cubrir_cuota(current_setting('t.f1')::uuid, current_setting('t.ana3')::uuid) $$, 'Cubre una cuota de la fecha que cobra quien organiza');
select is((select count(*)::int from public.pagos where cubierta_id is not null and tipo = 'cuota'), 1, 'No se crea otro pago (solo el de antes)');
select results_eq($$ select confirmado, cubierto, debe_a_quien_cubrio from public.estado_cuotas
                      where fecha_id = current_setting('t.f1')::uuid and miembro_id = current_setting('t.ana3')::uuid $$, $$ values (2000, 2000, 2000) $$,
  'Cuenta como recibida de inmediato');
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s3')::uuid)), 0, 'Con las dos cubiertas el cuadre suma cero');

-- =====================================================================
-- 4 · Dividir con el san andando
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Divido', 4)::text, true);
select set_config('t.s4', current_setting('t.cur'), true);
select set_config('t.dar4', pg_temp.mm(current_setting('t.cur')::uuid, 'Darío')::text, true);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 2);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 3);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 4);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.d4', public.pedir_division(current_setting('t.s4')::uuid, 'Eddy', '809-555-0005', 0.5)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.responder_division_persona(current_setting('t.d4')::uuid, true) $$, 'Eddy acepta la mitad');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.responder_division(current_setting('t.d4')::uuid, true) $$, 'Quien organiza acepta');
select is((select estado from public.divisiones where id = current_setting('t.d4')::uuid), 'por_devolver', 'Con cuotas pagadas queda por pagar su parte');
select results_eq($$ select monto, devuelto, falta from public.cuenta_de_division(current_setting('t.d4')::uuid) $$, $$ values (4000, 0, 4000) $$,
  'Su parte es la mitad de RD$8,000 confirmados');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.pagar_devolucion_division(current_setting('t.d4')::uuid, 1000) $$, 'P0001', 'Solo quien entra por la división paga su parte', 'Otra persona no paga por Eddy');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.pagar_devolucion_division(current_setting('t.d4')::uuid, 5000) $$, 'P0001', 'El monto pasa lo que falta pagar (RD$4000)', 'No paga de más');
select lives_ok($$ select public.pagar_devolucion_division(current_setting('t.d4')::uuid, 4000) $$, 'Eddy paga RD$4,000');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where division_id = current_setting('t.d4')::uuid and estado = 'enviado'), 'confirmado') $$, 'Darío confirma');
reset role;
select is((select estado from public.divisiones where id = current_setting('t.d4')::uuid), 'aceptada', 'Con todo confirmado se aplica');
select results_eq($$ select m.numeros::text, c.numeros::text from public.miembros m join public.cobros c on c.miembro_id = m.id where m.id = current_setting('t.dar4')::uuid $$,
  $$ values ('0.5', '0.5') $$, 'Darío queda con medio número');
select results_eq($$ select e.debe from public.estado_cuotas e join public.fechas f on f.id = e.fecha_id join public.miembros m on m.id = e.miembro_id
                      where f.san_id = current_setting('t.s4')::uuid and f.n = 6 and m.nombre in ('Darío', 'Eddy') order by m.nombre $$,
  $$ values (1000), (1000) $$, 'Cada uno paga RD$1,000 por fecha');
select is((select sum(saldo)::int from public.cuadre_calculo(current_setting('t.s4')::uuid)), 0, 'El cuadre suma cero después de dividir');
select is((select count(*)::int from public.pagos g join public.fechas f on f.id = g.fecha_id where f.san_id = current_setting('t.s4')::uuid and g.heredado and g.tipo = 'cuota'), 4, 'Lo ya pagado se reparte: 4 partes heredadas para Eddy');

-- =====================================================================
-- 5 · Una cuota que se confirma entre la devolución y su revisión
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Carrera', 3)::text, true);
select set_config('t.s5', current_setting('t.cur'), true);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 2);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.enviar_pago((select id from public.fechas where san_id = current_setting('t.s5')::uuid and n = 3),
  pg_temp.mm(current_setting('t.s5')::uuid, 'Ana Lucía'), 2000);
select public.pedir_salida(current_setting('t.s5')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.tomar_numero((select id from public.salidas where san_id = current_setting('t.s5')::uuid), 'Eddy', '809-555-0005');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.responder_salida((select id from public.salidas where san_id = current_setting('t.s5')::uuid), true);
select public.pagar_devolucion((select id from public.salidas where san_id = current_setting('t.s5')::uuid), 4000);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.revisar_pago((select id from public.pagos where tipo::text = 'devolucion' and estado = 'enviado'), 'confirmado');
select is((select estado from public.salidas where san_id = current_setting('t.s5')::uuid), 'por_devolver', 'Con una cuota todavía sin revisar no se aplica');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select lives_ok($$ select public.revisar_pago((select id from public.pagos where tipo = 'cuota' and estado = 'enviado'), 'confirmado') $$, 'Ana confirma la tercera cuota de Darío');
select is((select estado from public.salidas where san_id = current_setting('t.s5')::uuid), 'por_devolver', 'Con 4,000 devueltos y 6,000 confirmados no se aplica');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select monto, devuelto, falta from public.cuenta_de_salida((select id from public.salidas where san_id = current_setting('t.s5')::uuid)) $$,
  $$ values (6000, 4000, 2000) $$, 'La cuenta dice que faltan RD$2,000');
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s5')::uuid)), 0, 'El cuadre suma cero a medio camino');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.pagar_devolucion((select id from public.salidas where san_id = current_setting('t.s5')::uuid), 2000);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.revisar_pago((select id from public.pagos where tipo::text = 'devolucion' and estado = 'enviado'), 'confirmado');
select is((select estado from public.salidas where san_id = current_setting('t.s5')::uuid), 'aplicada', 'Al devolver lo que faltaba se aplica');

-- =====================================================================
-- 6 · Lo que no se puede: ya cobró, rifa, cancelar, quien organiza
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Cobrado', 5)::text, true);
select set_config('t.s6', current_setting('t.cur'), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.pedir_salida(current_setting('t.s6')::uuid) $$, 'P0001', 'Ya cobraste: no puedes salir. Sigues pagando tus cuotas.', 'Quien ya cobró no sale');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.pedir_salida(current_setting('t.s6')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Quien no es del san no pide salir');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.r', public.crear_san('{"nombre":"Rifa","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"orden":"rifa_cada_entrega","primer_pago":"2027-06-07","mis_numeros":2}'::jsonb)::text, true);
select public.invitar(current_setting('t.r')::uuid, 'Darío', '809-555-0002', 2);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.responder_invitacion((select id from public.miembros where san_id = current_setting('t.r')::uuid and persona_id = auth.uid()), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.activar_san(current_setting('t.r')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.pedir_salida(current_setting('t.r')::uuid) $$, 'P0001', 'En un san que se rifa todavía no se puede salir a mitad.', 'En un san que se rifa no se sale a mitad');

select set_config('t.cur', pg_temp.mk('Cancela', 3)::text, true);
select set_config('t.s7', current_setting('t.cur'), true);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 2);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 3);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.sal7', public.pedir_salida(current_setting('t.s7')::uuid)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select throws_ok($$ select public.cancelar_salida(current_setting('t.sal7')::uuid) $$, 'P0001', 'Solo quien la pidió o quien organiza cancela la salida', 'Otra persona no cancela la salida');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.cancelar_salida(current_setting('t.sal7')::uuid) $$, 'Quien la pidió la cancela mientras busca');
select is((select estado from public.salidas where id = current_setting('t.sal7')::uuid), 'cancelada', 'Queda cancelada');
select lives_ok($$ select public.pedir_salida(current_setting('t.s7')::uuid) $$, 'Y puede pedirla de nuevo');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.cancelar_salida((select id from public.salidas where san_id = current_setting('t.s7')::uuid and estado = 'buscando')) $$, 'Quien organiza también la cancela');
select throws_ok($$ select public.cancelar_salida(current_setting('t.sal7')::uuid) $$, 'P0001', 'Esa salida ya no se puede cancelar', 'Una cancelada no se cancela otra vez');

-- =====================================================================
-- 7 · El cuadre, a mano: cada fila
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Cuadre', 2)::text, true);
select set_config('t.s8', current_setting('t.cur'), true);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Junior', 1);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Ana Lucía', 1);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Fantasma Uno', 1);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Marisol Cruz', 2);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Ana Lucía', 2);
select pg_temp.pagar(current_setting('t.cur')::uuid, 'Darío', 2);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select nombre, pagado, cobrado, debia_pagar, debia_cobrar, saldo from public.cuadre_san(current_setting('t.s8')::uuid) order by nombre collate "C" $$,
  $$ values ('Ana Lucía', 4000, 0, 4000, 0, 0),
            ('Darío', 4000, 0, 4000, 0, 0),
            ('Fantasma Dos', 0, 0, 4000, 0, 4000),
            ('Fantasma Uno', 2000, 0, 4000, 0, 2000),
            ('Junior', 2000, 6000, 2000, 10000, -4000),
            ('Marisol Cruz', 2000, 8000, 2000, 10000, -2000) $$,
  'El cuadre a mano: quien debe tiene saldo positivo, a quien le deben, negativo');
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s8')::uuid)), 0, 'Y todo suma cero');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select * from public.cuadre_san(current_setting('t.s8')::uuid) $$, 'P0001', 'Solo quien organiza ve el cuadre', 'Un miembro común no ve el cuadre de todos');
select results_eq($$ select nombre, saldo from public.mi_cuadre(current_setting('t.s8')::uuid) $$, $$ values ('Junior', -4000) $$, 'Pero sí el suyo');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select * from public.mi_cuadre(current_setting('t.s8')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Quien no es del san no ve ningún cuadre');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select ok(not exists (select 1 from public.cuadre_san(current_setting('t.s8')::uuid) c where to_jsonb(c)::text ~ '809|\+1'), 'El cuadre no trae teléfonos');

-- =====================================================================
-- 8 · Permisos
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select count(*)::int from public.mi_cuadre(current_setting('t.s')::uuid)), 1, 'Quien salió sigue viendo su cuadre');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select is((select count(*)::int from public.salidas), 0, 'Quien no es del san no lee salidas');
select is((select count(*)::int from public.cubiertas), 0, 'Ni cubiertas');
select throws_ok($$ select * from public.cuenta_de_salida(current_setting('t.sal')::uuid) $$, 'P0001', 'Esa salida no existe', 'Ni la cuenta de una salida ajena');
select throws_ok($$ select public.tomar_numero(current_setting('t.sal')::uuid) $$, 'P0001', 'Solo quien organiza decide quién toma el número', 'Ni toma el número');
select throws_ok($$ select public.cubrir_cuota(current_setting('t.f2')::uuid, current_setting('t.ana3')::uuid) $$, 'P0001', 'Solo quien organiza cubre cuotas', 'Ni cubre cuotas');
select throws_ok($$ insert into public.salidas (san_id, miembro_id) values (current_setting('t.s')::uuid, current_setting('t.dar')::uuid) $$, '42501', null, 'Las salidas no se escriben directo');
select throws_ok($$ insert into public.cubiertas (san_id, fecha_id, deudor_miembro_id, cubre_miembro_id, cobra_miembro_id, monto)
                    values (current_setting('t.s')::uuid, current_setting('t.f2')::uuid, current_setting('t.ana3')::uuid, current_setting('t.ana3')::uuid, current_setting('t.ana3')::uuid, 1) $$,
  '42501', null, 'Las cubiertas tampoco');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is((select count(*)::int from public.miembros_contacto c where c.telefono is not null and c.miembro_id = pg_temp.mm(current_setting('t.s')::uuid, 'Eddy')), 0, 'Un miembro común no ve el teléfono de la persona nueva');
select pg_temp.como(null);
select throws_ok($$ select public.pedir_salida(current_setting('t.s')::uuid) $$, '42501', null, 'Sin sesión no se pide salida');
select throws_ok($$ select public.tomar_numero(current_setting('t.sal')::uuid) $$, '42501', null, 'Sin sesión no se toma el número');
select throws_ok($$ select public.pagar_devolucion(current_setting('t.sal')::uuid, 1) $$, '42501', null, 'Sin sesión no se devuelve');
select throws_ok($$ select public.cubrir_cuota(current_setting('t.f2')::uuid, current_setting('t.ana3')::uuid) $$, '42501', null, 'Sin sesión no se cubre');
select throws_ok($$ select * from public.cuadre_san(current_setting('t.s')::uuid) $$, '42501', null, 'Sin sesión no hay cuadre');
select throws_ok($$ select * from public.mi_cuadre(current_setting('t.s')::uuid) $$, '42501', null, 'Sin sesión no hay mi cuadre');
select throws_ok($$ select * from public.salidas $$, '42501', null, 'Sin sesión no se leen las salidas');
select throws_ok($$ select public.aplicar_salida(current_setting('t.sal')::uuid) $$, '42501', null, 'Las piezas internas no se llaman desde fuera');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.aplicar_salida(current_setting('t.sal')::uuid) $$, '42501', null, 'Ni con sesión');

-- =====================================================================
-- 9 · Cancelar una salida ya aceptada no deja a nadie a medias
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Fantasma', 3)::text, true);
select set_config('t.s9', current_setting('t.cur'), true);
select set_config('t.dar9', pg_temp.mm(current_setting('t.s9')::uuid, 'Darío')::text, true);
select pg_temp.pagar(current_setting('t.s9')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.s9')::uuid, 'Darío', 2);
select pg_temp.pagar(current_setting('t.s9')::uuid, 'Darío', 3);
select set_config('t.n9', (select sum(numeros)::text from public.miembros where san_id = current_setting('t.s9')::uuid and estado in ('invitado', 'activo')), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.sal9', public.pedir_salida(current_setting('t.s9')::uuid)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.tomar_numero(current_setting('t.sal9')::uuid, 'Eddy', '809-555-0005');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.responder_salida(current_setting('t.sal9')::uuid, true);
reset role;
select is((select estado from public.miembros where san_id = current_setting('t.s9')::uuid and nombre = 'Eddy'), 'invitado', 'Quien toma sigue invitada hasta que se aplica');
select is((select persona_id from public.miembros where san_id = current_setting('t.s9')::uuid and nombre = 'Eddy'), 'a0000000-0000-4000-8000-000000000005'::uuid, 'Pero ya está enlazada a su cuenta');
select is((select count(*)::int from public.estado_cuotas where san_id = current_setting('t.s9')::uuid and nombre = 'Eddy'), 0, 'Y todavía no debe cuotas');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.cancelar_salida(current_setting('t.sal9')::uuid) $$, 'Quien salía cancela con la persona ya aceptada');
reset role;
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s9')::uuid and nombre = 'Eddy'), 0, 'No queda la persona nueva');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s9')::uuid and estado = 'activo'), 6, 'Siguen los 6 activos de antes');
select is((select sum(numeros)::text from public.miembros where san_id = current_setting('t.s9')::uuid and estado in ('invitado', 'activo')), current_setting('t.n9'), 'Los mismos números');
select is((select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id where f.san_id = current_setting('t.s9')::uuid), 6, 'Y los mismos 6 cobros');
-- aceptar, pagar parte y cancelar
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.sal9', public.pedir_salida(current_setting('t.s9')::uuid)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.tomar_numero(current_setting('t.sal9')::uuid, 'Eddy', '809-555-0005');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.responder_salida(current_setting('t.sal9')::uuid, true);
select lives_ok($$ select public.pagar_devolucion(current_setting('t.sal9')::uuid, 2000) $$, 'Quien toma puede pagar siendo todavía invitada');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.cancelar_salida(current_setting('t.sal9')::uuid) $$, 'Quien organiza cancela');
reset role;
select is((select estado::text from public.pagos where salida_id = current_setting('t.sal9')::uuid), 'rechazado', 'La devolución enviada queda rechazada');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s9')::uuid and estado = 'activo' and nombre = 'Eddy'), 0, 'No queda nadie activo sin cobro');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.s9')::uuid and estado = 'activo'), 6, 'Siguen los 6 activos');

-- =====================================================================
-- 10 · Dinero que le llega a quien sale como cobrador
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Adelanto', 3)::text, true);
select set_config('t.s10', current_setting('t.cur'), true);
select pg_temp.pagar(current_setting('t.s10')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.s10')::uuid, 'Darío', 2);
select pg_temp.pagar(current_setting('t.s10')::uuid, 'Darío', 3);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.enviar_pago((select id from public.fechas where san_id = current_setting('t.s10')::uuid and n = 5),
  pg_temp.mm(current_setting('t.s10')::uuid, 'Darío'), 2000) $$, 'Junior le adelanta su cuota a Darío para su fecha');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.pedir_salida(current_setting('t.s10')::uuid) $$, 'P0001', 'Ya te pagaron cuotas de tu fecha: no puedes salir.', 'Con un pago adelantado a su fecha no sale');

select set_config('t.cur', pg_temp.mk('Adelanto2', 3)::text, true);
select set_config('t.s11', current_setting('t.cur'), true);
select pg_temp.pagar(current_setting('t.s11')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.s11')::uuid, 'Darío', 2);
select pg_temp.pagar(current_setting('t.s11')::uuid, 'Darío', 3);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.sal11', public.pedir_salida(current_setting('t.s11')::uuid)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.enviar_pago((select id from public.fechas where san_id = current_setting('t.s11')::uuid and n = 5),
  pg_temp.mm(current_setting('t.s11')::uuid, 'Darío'), 2000) $$, 'P0001', 'Darío está saliendo del san: espera a que se resuelva.', 'Con una salida abierta nadie le paga por su fecha');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.tomar_numero(current_setting('t.sal11')::uuid, 'Eddy', '809-555-0005');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.responder_salida(current_setting('t.sal11')::uuid, true);
select public.pagar_devolucion(current_setting('t.sal11')::uuid, 6000);
reset role;
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
  select f.id, pg_temp.mm(current_setting('t.s11')::uuid, 'Junior'), pg_temp.mm(current_setting('t.s11')::uuid, 'Darío'), 'cuota', 2000, 'confirmado'
    from public.fechas f where f.san_id = current_setting('t.s11')::uuid and f.n = 5;
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.revisar_pago((select id from public.pagos where salida_id = current_setting('t.sal11')::uuid and estado = 'enviado'), 'confirmado');
select is((select estado from public.salidas where id = current_setting('t.sal11')::uuid), 'por_devolver', 'Si apareció dinero a nombre de quien sale, no se aplica');

-- =====================================================================
-- 11 · Salir debiendo una cuota cubierta, y el cuadre
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Debe', 3)::text, true);
select set_config('t.s12', current_setting('t.cur'), true);
select set_config('t.dar12', pg_temp.mm(current_setting('t.s12')::uuid, 'Darío')::text, true);
select pg_temp.pagar(current_setting('t.s12')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.s12')::uuid, 'Darío', 3);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.cubrir_cuota((select id from public.fechas where san_id = current_setting('t.s12')::uuid and n = 2), current_setting('t.dar12')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.revisar_pago((select id from public.pagos where cubierta_id is not null and estado = 'enviado'), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.pedir_salida(current_setting('t.s12')::uuid) $$, 'P0001', 'Le debes una cuota a Marisol Cruz: págasela antes de salir.', 'Con una cuota cubierta sin devolver no se sale');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select pagado, saldo from public.cuadre_san(current_setting('t.s12')::uuid) where miembro_id = current_setting('t.dar12')::uuid $$,
  $$ values (4000, 2000) $$, 'La cuota cubierta sin devolver es saldo de quien la debe');
select is((select pagado from public.cuadre_san(current_setting('t.s12')::uuid) where nombre = 'Marisol Cruz'), 2000, 'Y quien cubrió aparece con lo que puso');
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s12')::uuid)), 0, 'Sumando cero');
reset role;
select is((select saldo from public.cuadre_calculo(current_setting('t.s')::uuid) where miembro_id = current_setting('t.dar')::uuid), 0, 'Quien salió aparece en el cuadre con saldo 0');

-- =====================================================================
-- 12 · Cuadre = la cuenta que cobra, con medios; quién ve las cubiertas; pagos propios y de cubierta
-- =====================================================================
select is((select count(*)::int from public.cuadre_calculo(current_setting('t.s4')::uuid) c
            where c.debia_pagar <> (select coalesce(sum(e.debe), 0) from public.estado_cuotas e
                                     where e.miembro_id = c.miembro_id and e.fecha <= current_date)), 0,
  'Con medios: lo que el cuadre dice que se debía pagar es lo que cobra estado_cuotas, fila por fila');
select is((select count(*)::int from public.cuadre_calculo(current_setting('t.s4')::uuid) c
            where c.debia_cobrar <> (select coalesce(sum(greatest(e.bruto - e.cuota_propia, 0)), 0) from public.estado_cuotas e
                                      where e.miembro_id = c.miembro_id and e.fecha <= current_date)), 0,
  'Y lo que debía cobrar es su bruto menos su cuota');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select count(*)::int from public.cubiertas where san_id = current_setting('t.s3')::uuid), 0, 'Un miembro ajeno a la cubierta no la ve');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select is((select count(*)::int from public.cubiertas where san_id = current_setting('t.s3')::uuid), 1, 'Quien cobra ve la suya');
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select is((select count(*)::int from public.cubiertas where san_id = current_setting('t.s3')::uuid), 2, 'Quien debía ve las suyas');
select is((select confirmado from public.estado_cuotas where fecha_id = current_setting('t.f2')::uuid and miembro_id = current_setting('t.ana3')::uuid), 2000, 'Y lo cubierto cuenta para todos en estado_cuotas');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.enviar_pago(current_setting('t.f2')::uuid, current_setting('t.jun3')::uuid, 2000) $$, 'Quien organiza paga además su propia cuota en esa fecha');
select results_eq($$ select count(*)::int, count(*) filter (where cubierta_id is not null)::int, min(monto), max(monto) from public.pagos
                      where fecha_id = current_setting('t.f2')::uuid and de_miembro_id = current_setting('t.org3')::uuid and tipo = 'cuota' $$,
  $$ values (2, 1, 2000, 2000) $$, 'Quedan dos pagos distintos con los montos intactos');

-- =====================================================================
-- 13 · Cubrir lo ya enviado; dividir con cuenta rara
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Cubre2', 3)::text, true);
select set_config('t.s13', current_setting('t.cur'), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.enviar_pago((select id from public.fechas where san_id = current_setting('t.s13')::uuid and n = 2), pg_temp.mm(current_setting('t.s13')::uuid, 'Junior'), 2000);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.cubrir_cuota((select id from public.fechas where san_id = current_setting('t.s13')::uuid and n = 2), pg_temp.mm(current_setting('t.s13')::uuid, 'Ana Lucía')) $$,
  'P0001', 'Esa cuota ya tiene un pago enviado o confirmado', 'No se cubre una cuota ya enviada');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select public.revisar_pago((select id from public.pagos where tipo = 'cuota' and estado = 'enviado' and de_miembro_id = pg_temp.mm(current_setting('t.s13')::uuid, 'Ana Lucía')), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.cubrir_cuota((select id from public.fechas where san_id = current_setting('t.s13')::uuid and n = 2), pg_temp.mm(current_setting('t.s13')::uuid, 'Ana Lucía')) $$,
  'P0001', 'Esa cuota ya tiene un pago enviado o confirmado', 'Ni una ya confirmada');

select set_config('t.cur', pg_temp.mk('Entero', 2)::text, true);
select set_config('t.s14', current_setting('t.cur'), true);
reset role;
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
  select f.id, pg_temp.mm(current_setting('t.s14')::uuid, 'Darío'), c.miembro_id, 'cuota', 2001, 'confirmado'
    from public.fechas f join public.cobros c on c.fecha_id = f.id where f.san_id = current_setting('t.s14')::uuid and f.n = 1;
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.d14', public.pedir_division(current_setting('t.s14')::uuid, 'Eddy', '809-555-0005', 0.5)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.responder_division_persona(current_setting('t.d14')::uuid, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.responder_division(current_setting('t.d14')::uuid, true) $$, 'P0001', 'La cuenta no da pesos enteros.', 'Si la parte no da pesos enteros no se divide');

-- =====================================================================
-- 14 · Cuadre con ganancia de quien organiza (5 %: RD$600 por entrega de RD$12,000)
-- =====================================================================
select set_config('t.cur', pg_temp.mk('Ganancia', 2)::text, true);
select set_config('t.s15', current_setting('t.cur'), true);
update public.sanes set ganancia_pct = 5 where id = current_setting('t.s15')::uuid;
select pg_temp.pagar(current_setting('t.s15')::uuid, 'Junior', 1);
select pg_temp.pagar(current_setting('t.s15')::uuid, 'Ana Lucía', 1);
select pg_temp.pagar(current_setting('t.s15')::uuid, 'Fantasma Uno', 1);
select pg_temp.pagar(current_setting('t.s15')::uuid, 'Darío', 1);
select pg_temp.pagar(current_setting('t.s15')::uuid, 'Fantasma Dos', 1);
select pg_temp.pagar(current_setting('t.s15')::uuid, 'Marisol Cruz', 2);
select pg_temp.pagar(current_setting('t.s15')::uuid, 'Ana Lucía', 2);
select pg_temp.pagar(current_setting('t.s15')::uuid, 'Fantasma Uno', 2);
select pg_temp.pagar(current_setting('t.s15')::uuid, 'Darío', 2);
select pg_temp.pagar(current_setting('t.s15')::uuid, 'Fantasma Dos', 2);
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
  select f.id, pg_temp.mm(current_setting('t.s15')::uuid, 'Junior'), pg_temp.mm(current_setting('t.s15')::uuid, 'Marisol Cruz'), 'ganancia', 600, 'confirmado'
    from public.fechas f where f.san_id = current_setting('t.s15')::uuid and f.n = 2;
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select nombre, pagado, cobrado, debia_pagar, debia_cobrar, saldo from public.cuadre_san(current_setting('t.s15')::uuid) order by nombre collate "C" $$,
  $$ values ('Ana Lucía', 4000, 0, 4000, 0, 0),
            ('Darío', 4000, 0, 4000, 0, 0),
            ('Fantasma Dos', 4000, 0, 4000, 0, 0),
            ('Fantasma Uno', 4000, 0, 4000, 0, 0),
            ('Junior', 2600, 10000, 2600, 10000, 0),
            ('Marisol Cruz', 2000, 10600, 2000, 10600, 0) $$,
  'Con ganancia pagada todos quedan en cero, a mano');
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s15')::uuid)), 0, 'Y suman cero');

-- la ganancia de una fecha sin pagar
reset role;
delete from public.pagos where tipo = 'ganancia' and fecha_id in (select id from public.fechas where san_id = current_setting('t.s15')::uuid);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select results_eq($$ select nombre, saldo from public.cuadre_san(current_setting('t.s15')::uuid) where nombre in ('Junior', 'Marisol Cruz') order by nombre collate "C" $$,
  $$ values ('Junior', 600), ('Marisol Cruz', -600) $$, 'Sin pagar la ganancia: quien cobró debe 600 y a quien organiza le deben 600');
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s15')::uuid)), 0, 'Suma cero con la ganancia sin pagar');

-- y después de una salida aplicada
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select set_config('t.sal15', public.pedir_salida(current_setting('t.s15')::uuid)::text, true);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.tomar_numero(current_setting('t.sal15')::uuid, 'Eddy', '809-555-0005');
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select public.responder_salida(current_setting('t.sal15')::uuid, true);
select public.pagar_devolucion(current_setting('t.sal15')::uuid, 4000);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.revisar_pago((select id from public.pagos where salida_id = current_setting('t.sal15')::uuid and estado = 'enviado'), 'confirmado');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select estado from public.salidas where id = current_setting('t.sal15')::uuid), 'aplicada', 'La salida con ganancia se aplica');
select is((select sum(saldo)::int from public.cuadre_san(current_setting('t.s15')::uuid)), 0, 'Después de la salida el cuadre suma cero');
select results_eq($$ select nombre, saldo from public.cuadre_san(current_setting('t.s15')::uuid) where nombre in ('Darío', 'Eddy') order by nombre collate "C" $$,
  $$ values ('Darío', 0), ('Eddy', 0) $$, 'Quien salió y quien tomó quedan en cero');

select * from finish();
rollback;
