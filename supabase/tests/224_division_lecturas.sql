begin;
create extension if not exists pgtap with schema extensions;
select plan(35);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.qc(n int) returns text language sql security definer as $$ select public.quien_corto(pg_temp.p(n)) $$;
create function pg_temp.avisos(q int, t text) returns jsonb language sql security definer as $$
  select datos from public.notificaciones where persona_id = pg_temp.p(q) and tipo = t order by creada desc limit 1 $$;
create function pg_temp.texto(q int, t text) returns text language sql security definer as $$
  select texto from public.notificaciones where persona_id = pg_temp.p(q) and tipo = t limit 1 $$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);

-- =====================================================================
-- A. san en formación: 06 organiza, 02 lleva 2 números, 03 es la invitada
-- =====================================================================
select pg_temp.como(pg_temp.p(6));
select set_config('t.f', public.crear_san('{"nombre":"Dividir F","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"primer_pago":"2027-06-07","mis_numeros":2,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.cf', (select clave from public.sanes where id = current_setting('t.f')::uuid), true);
select pg_temp.como(pg_temp.p(2));
select public.unirse_con_clave(current_setting('t.cf'), 2);
select set_config('t.d', public.pedir_division(current_setting('t.f')::uuid, 'Berta Lora', '809-555-0003', 1)::text, true);
select is((select estado || '/' || mi_papel || '/' || puedo_responder || '/' || puedo_aprobar || '/' || puedo_cancelar || '/' || puedo_pagar || '/' || san_empezado from public.mis_divisiones(current_setting('t.f')::uuid)),
  'esperando/divido/false/false/true/false/false', 'A (formando): esperando, puede cancelar');
select is((select para_nombre || '/' || (para_telefono is not null) || '/' || numeros || '/' || numeros_quedan || '/' || cuota_a || '/' || cuota_b from public.mis_divisiones(current_setting('t.f')::uuid)),
  'Berta L./true/1.0/1.0/1000/1000', 'A ve a B, su teléfono, la parte y lo que paga cada una por fecha');
select is((select (monto is null)::text || (fecha_cobro is null)::text || (llega_a is null)::text from public.mis_divisiones(current_setting('t.f')::uuid)), 'truetruetrue', 'Sin fechas ni san empezado: monto, fecha y lo que llega van en nulo');
-- B por teléfono (sin persona_id todavía)
select pg_temp.como(pg_temp.p(3));
select is((select count(*)::int from public.mis_divisiones()), 1, 'B la encuentra por su celular');
select is((select mi_papel || '/' || puedo_responder || '/' || puedo_aprobar || '/' || puedo_cancelar from public.mis_divisiones()), 'me_invitan/true/false/false', 'B: puede responder');
select is((select (para_nombre is null and para_telefono is null and de_miembro_id is null and numeros_quedan is null and cuota_a is null and llega_a is null)::text || '/' || de_nombre from public.mis_divisiones()),
  'true/' || pg_temp.qc(2), 'B no ve ni teléfonos ni datos de otros: solo el nombre de quien la invita');
-- O
select pg_temp.como(pg_temp.p(6));
select is((select mi_papel || '/' || puedo_responder || '/' || puedo_aprobar || '/' || (para_telefono is not null) from public.mis_divisiones(current_setting('t.f')::uuid)), 'organizo/false/true/true', 'O: puede aprobar y ve el teléfono');
-- ajeno
select pg_temp.como(pg_temp.p(4));
select is((select count(*)::int from public.mis_divisiones()), 0, 'Un ajeno no ve nada');
select pg_temp.como(pg_temp.p(2));
select is((select count(*)::int from public.mis_divisiones('00000000-0000-0000-0000-000000000000')), 0, 'El filtro por san funciona');
-- B responde: ya tiene persona_id
select pg_temp.como(pg_temp.p(3));
select public.responder_division_persona(current_setting('t.d')::uuid, true);
select is((select estado || '/' || puedo_responder || '/' || acepta_persona from public.mis_divisiones()), 'aceptada_por_persona/false/true', 'B aceptó: ya no responde, y la sigue viendo por su persona');
select pg_temp.como(pg_temp.p(6));
select is((select puedo_aprobar from public.mis_divisiones(current_setting('t.f')::uuid)), true, 'O sigue pudiendo aprobar');
select pg_temp.como(pg_temp.p(2));
select is((select puedo_cancelar from public.mis_divisiones(current_setting('t.f')::uuid)), true, 'A puede cancelar');

-- =====================================================================
-- B. san empezado: 02 y 06 llevan 2 números; 02 divide 1 con 03
-- =====================================================================
select pg_temp.como(pg_temp.p(6));
select set_config('t.s', public.crear_san('{"nombre":"Dividir A","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"primer_pago":"2027-06-07","mis_numeros":2,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.cs', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como(pg_temp.p(2));
select public.unirse_con_clave(current_setting('t.cs'), 2);
select pg_temp.como(pg_temp.p(6));
select public.sortear_reparto(current_setting('t.s')::uuid);
select public.activar_san(current_setting('t.s')::uuid);
reset role;
-- 02 ya pagó (confirmado) la cuota de la fecha que cobra 06
select set_config('t.m2', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = pg_temp.p(2)), true);
select set_config('t.m6', (select id::text from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = pg_temp.p(6)), true);
select set_config('t.f6', (select fecha_id::text from public.cobros where miembro_id = current_setting('t.m6')::uuid), true);
select set_config('t.f2', (select fecha_id::text from public.cobros where miembro_id = current_setting('t.m2')::uuid), true);
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado, revisado) values (current_setting('t.f6')::uuid, current_setting('t.m2')::uuid, current_setting('t.m6')::uuid, 'cuota', 2000, 'confirmado', now());
select pg_temp.como(pg_temp.p(2));
select set_config('t.d2', public.pedir_division(current_setting('t.s')::uuid, 'Berta Lora', '809-555-0003', 1)::text, true);
select is((select san_empezado || '/' || monto || '/' || devuelto || '/' || falta from public.mis_divisiones(current_setting('t.s')::uuid)), 'true/1000/0/1000', 'San empezado: lo que B debe es la mitad de lo ya pagado');
select is((select llega_a || '/' || llega_b || '/' || cuota_a || '/' || cuota_b from public.mis_divisiones(current_setting('t.s')::uuid)), '1000/1000/1000/1000', 'Lo que llega: RD$1,000 cada una (RD$2,000 de cobro menos su cuota)');
select is((select fecha_cobro from public.mis_divisiones(current_setting('t.s')::uuid)), (select fecha from public.fechas where id = current_setting('t.f2')::uuid), 'La fecha en que cobran es la de A');
select pg_temp.como(pg_temp.p(3));
select public.responder_division_persona(current_setting('t.d2')::uuid, true);
select pg_temp.como(pg_temp.p(6));
select public.responder_division(current_setting('t.d2')::uuid, true);
select pg_temp.como(pg_temp.p(3));
select is((select estado || '/' || puedo_pagar || '/' || monto || '/' || falta from public.mis_divisiones(current_setting('t.s')::uuid)), 'por_devolver/true/1000/1000', 'B: por devolver, puede pagar RD$1,000');
select lives_ok($$ select public.pagar_devolucion_division(current_setting('t.d2')::uuid, 1000) $$, 'B paga');
select is(pg_temp.texto(2, 'pago_enviado'), 'Berta L. te envió RD$1,000 por la división de tu número en Dividir A', 'El aviso a A dice quién, cuánto y por qué');
select is((pg_temp.avisos(2, 'pago_enviado') ->> 'division_id'), current_setting('t.d2'), 'y lleva division_id');
select is((select puedo_pagar from public.mis_divisiones(current_setting('t.s')::uuid)), false, 'Con lo enviado ya no falta nada por pagar: no puede pagar más');
select pg_temp.como(pg_temp.p(2));
select is((select puedo_cancelar from public.mis_divisiones(current_setting('t.s')::uuid)), true, 'A todavía puede cancelar (nada confirmado)');
select public.revisar_pago((select id from public.pagos where division_id = current_setting('t.d2')::uuid and estado = 'enviado'), 'confirmado');
select is((select estado || '/' || monto || '/' || devuelto || '/' || falta || '/' || puedo_cancelar || '/' || (resuelta is not null) from public.mis_divisiones(current_setting('t.s')::uuid)), 'aceptada/1000/1000/0/false/true', 'Con todo devuelto queda aceptada y se ve resuelta');
select is((select llega_a || '/' || llega_b || '/' || numeros_quedan from public.mis_divisiones(current_setting('t.s')::uuid)), '1000/1000/1.0', 'Aplicada: lo que llega sale igual');
reset role;
select is((select e.neto from public.estado_cuotas e where e.fecha_id = current_setting('t.f2')::uuid and e.miembro_id = current_setting('t.m2')::uuid), 1000, 'estado_cuotas dice lo mismo para A');
select is((select e.neto from public.estado_cuotas e join public.divisiones d on d.nuevo_miembro_id = e.miembro_id where d.id = current_setting('t.d2')::uuid and e.fecha_id = current_setting('t.f2')::uuid), 1000, 'y para B');
update public.divisiones set resuelta = now() - interval '8 days' where id = current_setting('t.d2')::uuid;
select pg_temp.como(pg_temp.p(2));
select is((select count(*)::int from public.mis_divisiones(current_setting('t.s')::uuid)), 0, 'A los 8 días de resuelta ya no sale');

-- =====================================================================
-- C. tope de personas: dividir lo respeta
-- =====================================================================
select pg_temp.como(pg_temp.p(6));
select set_config('t.t', public.crear_san('{"nombre":"Dividir T","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"primer_pago":"2027-06-07","mis_numeros":1,"entran_solos":true,"tope_personas":3}'::jsonb)::text, true);
select set_config('t.ct', (select clave from public.sanes where id = current_setting('t.t')::uuid), true);
select pg_temp.como(pg_temp.p(2));
select public.unirse_con_clave(current_setting('t.ct'), 2);
select set_config('t.dt', public.pedir_division(current_setting('t.t')::uuid, 'Berta Lora', '809-555-0003', 1)::text, true);
select ok(true, 'Con 2 de 3 personas se puede pedir la división');
select pg_temp.como(pg_temp.p(4));
select public.unirse_con_clave(current_setting('t.ct'), 1);
select pg_temp.como(pg_temp.p(3));
select public.responder_division_persona(current_setting('t.dt')::uuid, true);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.responder_division(current_setting('t.dt')::uuid, true) $$, 'P0001', 'Este san es de 3 personas y ya están completas', 'Al aprobar con el tope ya lleno: error exacto');
select is((select estado from public.divisiones where id = current_setting('t.dt')::uuid), 'aceptada_por_persona', 'y la división sigue abierta');
select pg_temp.como(pg_temp.p(2));
select public.cancelar_division(current_setting('t.dt')::uuid);
select throws_ok($$ select public.pedir_division(current_setting('t.t')::uuid, 'Otra Persona', '809-555-0005', 1) $$, 'P0001', 'Este san es de 3 personas y ya están completas', 'Con el tope lleno ni se pide');

-- =====================================================================
-- D. permisos
-- =====================================================================
reset role;
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'
            and p.proname in ('pedir_division', 'responder_division_persona', 'responder_division', 'cancelar_division', 'pagar_devolucion_division', 'cuenta_de_division', 'cuenta_para_devolver', 'mis_divisiones')
            and (has_function_privilege('anon', p.oid, 'execute') or coalesce(p.proacl::text, '') ~ '(^\{|,)=X')), 0, 'anon y public no ejecutan las funciones públicas de división');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'
            and p.proname in ('pedir_division', 'responder_division_persona', 'responder_division', 'cancelar_division', 'pagar_devolucion_division', 'cuenta_de_division', 'cuenta_para_devolver', 'mis_divisiones')
            and not has_function_privilege('authenticated', p.oid, 'execute')), 0, 'authenticated sí');
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'
            and p.proname in ('aplicar_division', 'iniciar_division_activa', 'cerrar_division', 'evaluar_division', 'partes_division')
            and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'))), 0, 'las internas no las ejecuta nadie de afuera');

-- =====================================================================
-- E. mis_cambios con el nombre de quien rechazó
-- =====================================================================
insert into public.cambios_turno (san_id, de_miembro_id, con_miembro_id, fecha_de_id, fecha_con_id, estado, resuelto_en, rechazado_por, resuelto_por)
values (current_setting('t.s')::uuid, current_setting('t.m2')::uuid, current_setting('t.m6')::uuid, current_setting('t.f2')::uuid, current_setting('t.f6')::uuid, 'rechazado', now(), pg_temp.p(6), pg_temp.p(6));
select pg_temp.como(pg_temp.p(2));
select is((select rechazado_por_nombre from public.mis_cambios(current_setting('t.s')::uuid)), pg_temp.qc(6), 'mis_cambios dice quién rechazó');
reset role;
update public.cambios_turno set estado = 'cancelado', rechazado_por = null;
select pg_temp.como(pg_temp.p(2));
select is((select rechazado_por_nombre from public.mis_cambios(current_setting('t.s')::uuid)), null, 'y nulo si no aplica');

select * from finish();
rollback;
