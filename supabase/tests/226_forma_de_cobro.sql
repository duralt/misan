begin;
create extension if not exists pgtap with schema extensions;
select plan(22);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.mi(n int) returns uuid language sql security definer as $$
  select id from public.miembros where san_id = current_setting('t.s')::uuid and persona_id = pg_temp.p(n) $$;
create function pg_temp.fe(n int) returns uuid language sql security definer as $$
  select c.fecha_id from public.cobros c where c.miembro_id = pg_temp.mi(n) $$;
create function pg_temp.monto(f uuid, de uuid, para uuid) returns integer language sql security definer as $$
  select monto from public.cuotas_por_pagar(f, de) where para_miembro_id = para $$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);
delete from public.cuentas_cobro where persona_id in (pg_temp.p(2), pg_temp.p(3));

-- san formando (no sale en mis_formas_de_cobro)
select pg_temp.como(pg_temp.p(6));
select set_config('t.f', public.crear_san('{"nombre":"Forma F","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"primer_pago":"2027-06-07","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
-- san empezado
select set_config('t.s', public.crear_san('{"nombre":"Forma A","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"primer_pago":"2027-06-07","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = current_setting('t.s')::uuid), true);
select pg_temp.como(pg_temp.p(2));
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como(pg_temp.p(3));
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como(pg_temp.p(6));
select public.sortear_reparto(current_setting('t.s')::uuid);
select public.activar_san(current_setting('t.s')::uuid);

-- lecturas del punto de partida
select pg_temp.como(pg_temp.p(3));
select is((select count(*)::int from public.mis_formas_de_cobro() where san_id in (current_setting('t.s')::uuid, current_setting('t.f')::uuid)), 1, 'Solo sale el san empezado, no el que se forma');
select is((select (forma_de_cobro is null)::text || '/' || cuenta_completa || '/' || puedo_cambiar || '/' || (proximo_cobro is not null) from public.mis_formas_de_cobro() where san_id = current_setting('t.s')::uuid), 'true/false/true/true', 'Sin forma, sin cuenta completa, puede cambiar y tiene próximo cobro');
-- elegir
select throws_ok($$ select public.elegir_forma_de_cobro(current_setting('t.s')::uuid, 'transferencia') $$, 'P0001', 'Para cobrar por transferencia pon tu banco, tipo de cuenta, número de cuenta y cédula', 'Transferencia sin cuenta: error exacto');
select pg_temp.como(pg_temp.p(4));
select throws_ok($$ select public.elegir_forma_de_cobro(current_setting('t.s')::uuid, 'efectivo') $$, 'P0001', 'No eres miembro de este san', 'Un ajeno no elige');
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.elegir_forma_de_cobro(current_setting('t.s')::uuid, 'cheque') $$, 'P0001', 'Elige cómo vas a cobrar: transferencia o efectivo', 'Otra forma no vale');
reset role;
insert into public.cuentas_cobro (persona_id, banco, tipo, numero, titular, documento) values (pg_temp.p(3), 'Popular', 'ahorro', '123456', 'Junior R', '');
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.elegir_forma_de_cobro(current_setting('t.s')::uuid, 'transferencia') $$, 'P0001', 'Para cobrar por transferencia pon tu banco, tipo de cuenta, número de cuenta y cédula', 'Con la cédula vacía tampoco');
-- ver la cuenta con la forma en nulo: como hoy
select pg_temp.como(pg_temp.p(2));
select is((select banco || '/' || (forma_de_cobro is null)::text from public.cuenta_para_pagar(pg_temp.fe(3), pg_temp.mi(3))), 'Popular/true', 'Forma nula: quien paga sigue viendo la cuenta, como hoy');
reset role;
update public.cuentas_cobro set documento = '001-1234567-8' where persona_id = pg_temp.p(3);
select pg_temp.como(pg_temp.p(3));
select lives_ok($$ select public.elegir_forma_de_cobro(current_setting('t.s')::uuid, 'transferencia') $$, 'Con la cuenta completa, transferencia');
select is((select forma_de_cobro || '/' || cuenta_completa from public.mis_formas_de_cobro() where san_id = current_setting('t.s')::uuid), 'transferencia/true', 'y se lee');
select pg_temp.como(pg_temp.p(2));
select is((select banco || '/' || forma_de_cobro from public.cuenta_para_pagar(pg_temp.fe(3), pg_temp.mi(3))), 'Popular/transferencia', 'Quien paga ve la cuenta y la forma');
-- cambiar a efectivo sin pagos: bien, y no hay cuenta
select pg_temp.como(pg_temp.p(3));
select lives_ok($$ select public.elegir_forma_de_cobro(current_setting('t.s')::uuid, 'efectivo') $$, 'Cambiar a efectivo sin pagos');
select pg_temp.como(pg_temp.p(2));
select is((select (banco is null and numero is null and titular is null and documento is null)::text || '/' || forma_de_cobro from public.cuenta_para_pagar(pg_temp.fe(3), pg_temp.mi(3))), 'true/efectivo', 'Con efectivo NO sale la cuenta');
-- pagar a efectivo: sin captura, bien
select lives_ok($$ select public.enviar_pago(pg_temp.fe(3), pg_temp.mi(3), pg_temp.monto(pg_temp.fe(3), pg_temp.mi(2), pg_temp.mi(3))) $$, 'A quien cobra en efectivo se le paga sin comprobante');
-- 06 paga a 03 cuando cobra por transferencia
reset role;
update public.miembros set forma_de_cobro = 'transferencia' where id = pg_temp.mi(3);
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.enviar_pago(pg_temp.fe(3), pg_temp.mi(3), pg_temp.monto(pg_temp.fe(3), pg_temp.mi(6), pg_temp.mi(3))) $$, 'P0001', 'Adjunta el comprobante de la transferencia', 'A quien cobra por transferencia, sin comprobante no');
reset role;
insert into storage.objects (bucket_id, name, owner, metadata) values ('capturas', pg_temp.p(6)::text || '/forma.jpg', pg_temp.p(6), '{"eTag":"\"fff\""}');
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.enviar_pago(pg_temp.fe(3), pg_temp.mi(3), pg_temp.monto(pg_temp.fe(3), pg_temp.mi(6), pg_temp.mi(3)), (select pg_temp.p(6)::text || '/forma.jpg')) $$, 'Con comprobante, bien');
-- a quien organiza (forma nula) se le paga sin comprobante
select pg_temp.como(pg_temp.p(2));
select lives_ok($$ select public.enviar_pago(pg_temp.fe(6), pg_temp.mi(6), pg_temp.monto(pg_temp.fe(6), pg_temp.mi(2), pg_temp.mi(6))) $$, 'A quien aún no dijo cómo cobra, sin comprobante, como hoy');
-- cambiar con pagos
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.elegir_forma_de_cobro(current_setting('t.s')::uuid, 'efectivo') $$, 'P0001', 'Ya te están pagando ese turno: no se puede cambiar cómo cobras', 'Con pagos no se cambia');
select is((select puedo_cambiar from public.mis_formas_de_cobro() where san_id = current_setting('t.s')::uuid), false, 'y puedo_cambiar lo dice');
select lives_ok($$ select public.elegir_forma_de_cobro(current_setting('t.s')::uuid, 'transferencia') $$, 'Pero repetir la misma forma no falla');
-- quien organiza elige por su parte: nunca eligió, con pagos de por medio puede decir cómo cobra
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select public.elegir_forma_de_cobro(current_setting('t.s')::uuid, 'efectivo') $$, 'Quien nunca eligió puede elegir aunque ya le hayan pagado');
-- terminado
reset role;
update public.sanes set estado = 'terminado' where id = current_setting('t.s')::uuid;
select pg_temp.como(pg_temp.p(3));
select is((select count(*)::int from public.mis_formas_de_cobro() where san_id = current_setting('t.s')::uuid), 0, 'Un san terminado no sale');
-- permisos
reset role;
select is((select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'
            and p.proname in ('elegir_forma_de_cobro', 'mis_formas_de_cobro', 'cuenta_para_pagar')
            and (has_function_privilege('anon', p.oid, 'execute') or not has_function_privilege('authenticated', p.oid, 'execute'))), 0, 'anon no ejecuta; authenticated sí');

select * from finish();
rollback;
