begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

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

reset role;
insert into storage.objects (bucket_id, name, owner) values
  ('capturas', 'a0000000-0000-4000-8000-000000000001/x.jpg', 'a0000000-0000-4000-8000-000000000001'), ('capturas', 'a0000000-0000-4000-8000-000000000003/ok.jpg', 'a0000000-0000-4000-8000-000000000003');

-- 1. Capturas: solo las tuyas y que existan. Junior paga a Darío (fecha 1 de la oficina).
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select throws_ok($$ select public.enviar_pago('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000009', 500, 'a0000000-0000-4000-8000-000000000001/x.jpg') $$,
  'P0001', 'Esa captura no es tuya', 'No se envía con la captura de otra persona');
select throws_ok($$ select public.enviar_pago('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000009', 500, 'a0000000-0000-4000-8000-000000000003/no-existe.jpg') $$,
  'P0001', 'Esa captura no es tuya', 'La captura tiene que existir en el almacén');
select lives_ok($$ select public.enviar_pago('d1000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000009', 500, 'a0000000-0000-4000-8000-000000000003/ok.jpg') $$, 'Con su propia captura sí');
select is((select captura_path from public.pagos where fecha_id = 'd1000000-0000-4000-8000-000000000001' and de_miembro_id = 'c1000000-0000-4000-8000-000000000007'),
  'a0000000-0000-4000-8000-000000000003/ok.jpg', 'El pago guarda la captura');

-- 2. Quién lee esa captura: quien recibe y la organizadora; nadie más.
select is((select count(*)::int from storage.objects where name = 'a0000000-0000-4000-8000-000000000003/ok.jpg'), 1, 'Quien la subió la ve');
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select is((select count(*)::int from storage.objects where name = 'a0000000-0000-4000-8000-000000000003/ok.jpg'), 1, 'Quien recibe el pago la ve');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select is((select count(*)::int from storage.objects where name = 'a0000000-0000-4000-8000-000000000003/ok.jpg'), 1, 'La organizadora del san la ve');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select count(*)::int from storage.objects where name = 'a0000000-0000-4000-8000-000000000003/ok.jpg'), 0, 'Una desconocida no la ve');

-- 3. Sorteo con semilla.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.a', public.crear_san('{"nombre":"A","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":500,"cupo":3,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.b', public.crear_san('{"nombre":"B","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":500,"cupo":3,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.ca', (select clave from public.sanes where id = current_setting('t.a')::uuid), true);
select set_config('t.cb', (select clave from public.sanes where id = current_setting('t.b')::uuid), true);
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select public.unirse_con_clave(current_setting('t.ca'), 1);
select public.unirse_con_clave(current_setting('t.cb'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000004');
select public.unirse_con_clave(current_setting('t.ca'), 1);
select public.unirse_con_clave(current_setting('t.cb'), 1);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.sortear(current_setting('t.a')::uuid) $$, 'Se sortea el san A');
select lives_ok($$ select public.sortear(current_setting('t.b')::uuid) $$, 'Se sortea el san B');
select throws_ok($$ select public.sortear(current_setting('t.a')::uuid) $$, 'P0001', 'Este san ya se sorteó',
  'El segundo sorteo falla');
reset role;
select ok((select semilla from public.sorteos where san_id = current_setting('t.a')::uuid)
          <> (select semilla from public.sorteos where san_id = current_setting('t.b')::uuid),
  'Cada sorteo tiene su propia semilla');
select is(
  (select array_agg(c.miembro_id order by f.n) from public.cobros c join public.fechas f on f.id = c.fecha_id
    where f.san_id = current_setting('t.a')::uuid),
  (select array_agg(m.id order by encode(extensions.digest(o.semilla || ':' || m.id::text, 'sha256'), 'hex'))
     from public.miembros m join public.sorteos o on o.san_id = m.san_id
    where m.san_id = current_setting('t.a')::uuid),
  'El orden guardado coincide con recalcularlo desde la semilla');

-- 4. Tope diario de búsquedas.
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select count(*) from public.buscar_por_telefono(array(select '+1809555' || lpad(g::text, 4, '0') from generate_series(1, 500) g)) $$,
  'Primeras 500 búsquedas del día');
select lives_ok($$ select count(*) from public.buscar_por_telefono(array(select '+1809556' || lpad(g::text, 4, '0') from generate_series(1, 500) g)) $$,
  'Otras 500: llega a 1,000');
select throws_ok($$ select count(*) from public.buscar_por_telefono(array['+18095550001']) $$,
  'P0001', 'Ya buscaste muchos números hoy; prueba mañana', 'Pasado el tope diario no se busca más');
select throws_ok($$ select * from public.consultas_telefono $$, '42501', null, 'La app no lee el contador de búsquedas');

-- 5. Teléfono sin formato enlaza la invitación guardada como +E.164.
select set_config('t.s', public.crear_san('{"nombre":"Tel","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":500,"cupo":4,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.inv', public.invitar(current_setting('t.s')::uuid, 'Sin formato', '809-555-0098', 1)::text, true);
reset role;
insert into auth.users (id, instance_id, aud, role, email, phone, phone_confirmed_at, raw_user_meta_data)
values ('a0000000-0000-4000-8000-000000000098', '00000000-0000-0000-0000-000000000000',
        'authenticated', 'authenticated', 'sinformato@misan.test', '8095550098', now(), '{"nombre":"Sin"}');
select is((select telefono from public.personas_privado where persona_id = 'a0000000-0000-4000-8000-000000000098'),
  '+18095550098', 'El teléfono de la cuenta se guarda normalizado');
select is((select persona_id from public.miembros where id = current_setting('t.inv')::uuid),
  'a0000000-0000-4000-8000-000000000098'::uuid, 'La invitación se enlazó aunque el teléfono vino sin +1');

-- 6. La vista no es para anon.
select pg_temp.como(null);
select throws_ok($$ select * from public.estado_cuotas $$, '42501', null, 'Sin sesión no se ve estado_cuotas');

select * from finish();
rollback;
