begin;
create extension if not exists pgtap with schema extensions;
select plan(17);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- Los sanes de ejemplo ya terminaron, sin deudas.
update public.sanes set estado = 'terminado' where estado = 'activo';
update public.pagos set estado = 'confirmado' where estado in ('pendiente', 'enviado');
update public.cubiertas set estado = 'saldada' where estado = 'abierta';
update public.salidas set estado = 'cancelada' where estado in ('buscando', 'esperando_persona', 'por_devolver');

-- Marisol (06) organiza un san que arranca (obligación viva) y otro en formación; Darío (02) está en ambos.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.v', public.crear_san('{"nombre":"Vivo","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"primer_pago":"2026-11-02","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.cv', (select clave from public.sanes where id = current_setting('t.v')::uuid), true);
select set_config('t.f', public.crear_san('{"nombre":"Formando","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":500,"cupo":3,"primer_pago":"2027-01-04","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.cf', (select clave from public.sanes where id = current_setting('t.f')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.cv'), 1);
select public.unirse_con_clave(current_setting('t.cf'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.sortear_reparto(current_setting('t.v')::uuid);
select public.activar_san(current_setting('t.v')::uuid);

select throws_ok($$ select public.borrar_mi_cuenta() $$, 'P0001',
  'No puedes borrar tu cuenta todavía: sigues en Vivo (el san sigue en marcha). Cuando termine, o si te sacan, podrás borrarla.', 'Organizando un san activo no se puede');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.borrar_mi_cuenta() $$, 'P0001',
  'No puedes borrar tu cuenta todavía: sigues en Vivo (el san sigue en marcha). Cuando termine, o si te sacan, podrás borrarla.', 'Siendo miembro activo tampoco');
select is((select count(*)::int from public.miembros where persona_id = 'a0000000-0000-4000-8000-000000000002'), 4, 'y no se tocó nada');

-- Se acaba el san vivo; ahora Darío sí puede: sale del que está formando y su fila en el terminado se queda con nombre.
reset role;
update public.sanes set estado = 'terminado' where id = current_setting('t.v')::uuid;
update public.pagos set estado = 'confirmado' where estado in ('pendiente', 'enviado');
insert into public.cuentas_cobro (persona_id, banco, tipo, numero, titular) values ('a0000000-0000-4000-8000-000000000002', 'Popular', 'ahorro', '123', 'Darío');
insert into storage.objects (bucket_id, name, owner) values ('capturas', 'a0000000-0000-4000-8000-000000000002/x.jpg', 'a0000000-0000-4000-8000-000000000002'),
                                                           ('capturas', 'a0000000-0000-4000-8000-000000000003/y.jpg', 'a0000000-0000-4000-8000-000000000003');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select lives_ok($$ select public.borrar_mi_cuenta() $$, 'Sin obligaciones se borra');
reset role;
select is((select count(*)::int from auth.users where id = 'a0000000-0000-4000-8000-000000000002'), 0, 'La cuenta ya no existe');
select is((select count(*)::int from public.personas where id = 'a0000000-0000-4000-8000-000000000002'), 0, 'ni su persona');
select is((select count(*)::int from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000002'), 0, 'ni sus datos privados');
select is((select count(*)::int from public.cuentas_cobro where persona_id = 'a0000000-0000-4000-8000-000000000002'), 0, 'ni su cuenta de cobro');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.v')::uuid and nombre like 'Dar%' and persona_id is null), 1, 'En el san terminado queda su nombre sin cuenta');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.f')::uuid and nombre like 'Dar%'), 0, 'En el que se formaba, salió');
select is((select count(*)::int from storage.objects where name like 'a0000000-0000-4000-8000-000000000002/%' and owner is null), 1, 'Sus comprobantes siguen en el almacén (los limpia un trabajo aparte)');
select is((select count(*)::int from storage.objects where name like 'a0000000-0000-4000-8000-000000000003/%'), 1, 'y los de otros no');
select is((select count(*)::int from public.notificaciones where persona_id = 'a0000000-0000-4000-8000-000000000006' and tipo = 'miembro_salio'), 1, 'Quien organizaba recibió el aviso de que salió');

-- Marisol: ya sin san vivo, borra su cuenta: el formando se borra, el terminado queda sin organizadora.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.borrar_mi_cuenta() $$, 'Quien organizaba también, al terminar todo');
reset role;
select is((select count(*)::int from public.sanes where id = current_setting('t.f')::uuid), 0, 'Su san en formación se borró');
select is((select count(*)::int from public.sanes where id = current_setting('t.v')::uuid and organizadora_id is null), 1, 'El terminado sigue, sin organizadora');
select is((select organizadora from public.ver_invitacion(current_setting('t.cv'))), 'Cuenta borrada', 'y su clave dice «Cuenta borrada»');
select * from finish();
rollback;
