-- pago_avisado_org (aviso a quien organiza cuando otra persona recibe el pago) y cambiar_nombre_miembro.
-- Seed: 1 Yokasta (organiza «San de la oficina») · 2 Darío · 3 Junior (organiza «San de Contabilidad») · 6 Marisol.
-- San de la oficina, fecha del 21 dic: cobra Junior. Los celulares son inventados.
begin;
create extension if not exists pgtap with schema extensions;
select plan(31);
grant usage on schema extensions to avisos_worker;
do $$ begin
  if not pg_has_role(current_user, 'avisos_worker', 'SET') then execute format('grant avisos_worker to %I', current_user); end if;
end $$;

create function pg_temp.como(p uuid, aal text default 'aal2') returns void language plpgsql as $f$
begin
  if p is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
  else
    perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', aal)::text, true);
    perform set_config('role', 'authenticated', true);
  end if;
end $f$;
create function pg_temp.como_worker() returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'avisos_worker', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.err(p text) returns text language plpgsql as $f$
begin execute p; return 'ok'; exception when others then return sqlerrm; end $f$;
create function pg_temp.q(p text) returns text language plpgsql security definer as $f$
declare r text;
begin execute p into r; return r; end $f$;

-- Yokasta, Darío y Junior con WhatsApp conectado
update public.personas_privado set wa_permiso_en = now() where persona_id in (pg_temp.p(1), pg_temp.p(2), pg_temp.p(3));
update public.ajustes_avisos set canales = canales || 'whatsapp'::public.canal where persona_id in (pg_temp.p(1), pg_temp.p(2), pg_temp.p(3));
insert into public.admin_accesos (persona_id, rol, puesto_por) values (pg_temp.p(1), 'dueno', pg_temp.p(1));

-- ===== A. pago_avisado_org =====
-- Darío avisa un pago a Junior (quien recibe); organiza Yokasta
insert into public.pagos (id, fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('e0000000-0000-4000-8000-000000000001', 'd1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000009', 'c1000000-0000-4000-8000-000000000007', 'cuota', 1000, 'enviado');
select is(pg_temp.q($$ select datos::text from public.mensajes where plantilla = 'pago_avisado_org' and persona_id = 'a0000000-0000-4000-8000-000000000001' and destino = '18095550001' $$),
  '{"san": "San de la oficina", "monto": "RD$1,000", "nombre": "Darío S.", "recibe": "Junior R."}', 'A quien organiza le llega pago_avisado_org con nombre, monto, recibe y san');
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla = 'pago_avisado' and persona_id = 'a0000000-0000-4000-8000-000000000003' $$), '1', 'Quien recibe sigue recibiendo pago_avisado');
select is(pg_temp.q($$ select datos::text from public.mensajes where plantilla = 'pago_avisado' $$), '{"san": "San de la oficina", "monto": "RD$1,000", "nombre": "Darío S."}', 'Y pago_avisado queda igual');
-- repetido: de enviado a pendiente y otra vez enviado (misma hora de envío) no duplica
update public.pagos set estado = 'pendiente' where id = 'e0000000-0000-4000-8000-000000000001';
update public.pagos set estado = 'enviado' where id = 'e0000000-0000-4000-8000-000000000001';
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla in ('pago_avisado', 'pago_avisado_org') $$), '2', 'Repetir el aviso del mismo envío no duplica');
-- organiza = quien recibe
delete from public.mensajes;
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('d1000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000009', 'c1000000-0000-4000-8000-000000000006', 'cuota', 1000, 'enviado');
select is(pg_temp.q($$ select string_agg(plantilla, ',' order by plantilla) from public.mensajes $$), 'pago_avisado', 'Si quien organiza es quien recibe, solo recibe pago_avisado');
-- organiza = quien paga
delete from public.mensajes;
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('d1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000006', 'c1000000-0000-4000-8000-000000000007', 'cuota', 1000, 'enviado');
select is(pg_temp.q($$ select string_agg(plantilla, ',' order by plantilla) from public.mensajes $$), 'pago_avisado', 'Si quien organiza es quien paga, no se avisa a sí misma');
-- te_envian_cuota apagado
delete from public.mensajes;
delete from public.pagos where id <> 'e0000000-0000-4000-8000-000000000001' and fecha_id = 'd1000000-0000-4000-8000-000000000003';
update public.ajustes_avisos set te_envian_cuota = false where persona_id = pg_temp.p(1);
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000006', 'c1000000-0000-4000-8000-000000000009', 'cuota', 500, 'enviado');
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000007', 'c1000000-0000-4000-8000-000000000009', 'cuota', 500, 'enviado');
select is(pg_temp.q($$ select count(*) filter (where plantilla = 'pago_avisado_org') || '/' || count(*) filter (where plantilla = 'pago_avisado') from public.mensajes $$), '0/2', 'Con te_envian_cuota apagado en quien organiza no sale el aviso (el de quien recibe sí)');
update public.ajustes_avisos set te_envian_cuota = true where persona_id = pg_temp.p(1);
-- quien organiza sin WhatsApp conectado
delete from public.mensajes;
update public.personas_privado set wa_permiso_en = null where persona_id = pg_temp.p(1);
insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
values ('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000007', 'c1000000-0000-4000-8000-000000000009', 'cuota', 300, 'enviado');
select is(pg_temp.q($$ select count(*) from public.mensajes where plantilla = 'pago_avisado_org' $$), '0', 'Sin WhatsApp conectado no se encola');
update public.personas_privado set wa_permiso_en = now() where persona_id = pg_temp.p(1);
-- un fallo al encolar no frena el pago
alter table public.mensajes add constraint t_rompe check (plantilla <> 'pago_avisado_org');
select lives_ok($$ insert into public.pagos (fecha_id, de_miembro_id, para_miembro_id, tipo, monto, estado)
  values ('d1000000-0000-4000-8000-000000000003', 'c1000000-0000-4000-8000-000000000009', 'c1000000-0000-4000-8000-000000000007', 'cuota', 777, 'enviado') $$, 'Si encolar falla, el pago se guarda igual');
alter table public.mensajes drop constraint t_rompe;

-- wa_plantilla acepta el quinto nombre
select pg_temp.como_worker();
select lives_ok($$ select public.wa_plantilla('pago_avisado_org', 'APPROVED') $$, 'wa_plantilla acepta pago_avisado_org');
reset role;
select is(pg_temp.q($$ select valor from public.avisos_config where clave = 'wa_plantilla_pago_avisado_org' $$), 'approved', 'Y lo guarda');
select pg_temp.como_worker();
select public.wa_plantilla('otra_cosa', 'approved');
reset role;
select is(pg_temp.q($$ select count(*) from public.avisos_config where clave = 'wa_plantilla_otra_cosa' $$), '0', 'Una plantilla ajena sigue ignorándose');
-- admin_avisos lista cinco
select pg_temp.como(pg_temp.p(1));
select is(public.admin_avisos() #> '{ajustes,whatsapp,plantillas}',
  '[{"nombre":"recordatorio_pago","estado":null},{"nombre":"te_toca_cobrar","estado":null},{"nombre":"pago_confirmado","estado":null},{"nombre":"pago_avisado","estado":null},{"nombre":"pago_avisado_org","estado":"approved"}]'::jsonb,
  'admin_avisos lista las cinco plantillas en orden');
reset role;

-- ===== B. cambiar_nombre_miembro =====
select is((select count(*)::int from pg_proc where proname = 'cambiar_nombre_miembro' and pronamespace = 'public'::regnamespace), 1, 'Existe cambiar_nombre_miembro');
select ok(has_function_privilege('authenticated', 'public.cambiar_nombre_miembro(uuid,text)', 'execute')
      and not has_function_privilege('anon', 'public.cambiar_nombre_miembro(uuid,text)', 'execute')
      and not has_function_privilege('service_role', 'public.cambiar_nombre_miembro(uuid,text)', 'execute')
      and not has_function_privilege('avisos_worker', 'public.cambiar_nombre_miembro(uuid,text)', 'execute'), 'Solo authenticated la ejecuta');
select is((select count(*)::int from pg_proc where proname = 'cambiar_nombre_miembro' and prosecdef and 'search_path=""' = any (proconfig)), 1, 'security definer con search_path vacío');
-- «Wader» en vez de «Wander»: lleva quien organiza el san de Contabilidad (Junior)
insert into public.miembros (id, san_id, persona_id, nombre, numeros, estado, sin_app, unido)
values ('c2000000-0000-4000-8000-0000000000a1', 'b0000000-0000-4000-8000-000000000002', null, 'Wader Ejemplo', 1, 'activo', true, now());
select pg_temp.como(pg_temp.p(3));
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-0000000000a1', '  Wander    Ejemplo ') $$), 'ok', 'Quien organiza corrige el nombre');
reset role;
select is(pg_temp.q($$ select nombre from public.miembros where id = 'c2000000-0000-4000-8000-0000000000a1' $$), 'Wander Ejemplo', 'Se recortan y juntan los espacios');
select pg_temp.como(pg_temp.p(3));
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-0000000000a1', 'Wa') $$), 'ok', 'Dos letras valen');
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-0000000000a1', repeat('x', 60)) $$), 'ok', 'Sesenta valen');
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-0000000000a1', 'W') $$), 'El nombre va de 2 a 60 letras', 'Una letra: error');
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-0000000000a1', '   ') $$), 'El nombre va de 2 a 60 letras', 'Solo espacios: error');
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-0000000000a1', null) $$), 'El nombre va de 2 a 60 letras', 'Nulo: error');
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-0000000000a1', repeat('x', 61)) $$), 'El nombre va de 2 a 60 letras', 'Sesenta y una: error');
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-000000000002', 'Dario Nuevo') $$), 'Esa persona ya tiene su cuenta; el nombre lo cambia ella en su Perfil.', 'Un miembro con cuenta: error claro');
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('00000000-0000-4000-8000-000000000000', 'Nadie') $$), 'Solo quien organiza cambia el nombre', 'Un miembro que no existe da el error de quien no organiza');
select pg_temp.como(pg_temp.p(1));
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-0000000000a1', 'Wander Ejemplo') $$), 'Solo quien organiza cambia el nombre', 'Otro miembro del san: error');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-0000000000a1', 'Wander Ejemplo') $$), 'Solo quien organiza cambia el nombre', 'Alguien de fuera: el mismo error');
select pg_temp.como(null);
select ok(pg_temp.err($$ select public.cambiar_nombre_miembro('c2000000-0000-4000-8000-0000000000a1', 'Wander Ejemplo') $$) like 'permission denied%', 'Sin sesión no puede');
reset role;
select is(pg_temp.q($$ select nombre from public.miembros where id = 'c2000000-0000-4000-8000-0000000000a1' $$), repeat('x', 60), 'Lo rechazado no cambió nada');
select is(pg_temp.q($$ select nombre from public.miembros where id = 'c2000000-0000-4000-8000-000000000002' $$), 'Darío Santos', 'Ni el del miembro con cuenta');

select * from finish();
rollback;
