begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- Persona 05 sin ajuste: cae el tope real de sanes (10 por día).
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.crear_san(json_build_object('nombre','Tope '||g,'modalidad','igual','frecuencia','semanal','dias',array[1],'cuota',100,'cupo',2,'primer_pago','2027-01-04','mis_numeros',1)::jsonb) from generate_series(1,10) g $$,
  'Diez sanes en un día pasan');
select throws_ok($$ select public.crear_san('{"nombre":"Once","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":100,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$, 'P0001',
  'Llegaste al tope de hoy (10 sanes nuevos). Mañana puedes seguir.', 'El once se niega');
select is((select count(*)::int from public.sanes where organizadora_id = 'a0000000-0000-4000-8000-000000000005'), 10, 'y no deja un san a medias');

-- Un error de negocio no gasta el contador (todo es una transacción de la llamada).
reset role;
update public.topes_diarios set n = 0 where persona_id = 'a0000000-0000-4000-8000-000000000005';
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select throws_ok($$ select public.crear_san('{"nombre":"","cuota":0}'::jsonb) $$, 'P0001', null, 'Un san inválido falla');
reset role;
select is((select coalesce(sum(n),0)::int from public.topes_diarios where persona_id = 'a0000000-0000-4000-8000-000000000005' and tipo = 'sanes'), 0, 'sin gastar el tope');

-- Ajuste por persona (solo con llave de servicio): sube el tope.
insert into public.topes_personas values ('a0000000-0000-4000-8000-000000000005', 'sanes', 12);
select pg_temp.como('a0000000-0000-4000-8000-000000000005');
select lives_ok($$ select public.crear_san(json_build_object('nombre','Extra '||g,'modalidad','igual','frecuencia','semanal','dias',array[1],'cuota',100,'cupo',2,'primer_pago','2027-01-04','mis_numeros',1)::jsonb) from generate_series(1,12) g $$,
  'Con ajuste de 12 pasan 12');
select throws_ok($$ select public.crear_san('{"nombre":"Trece","modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":100,"cupo":2,"primer_pago":"2027-01-04","mis_numeros":1}'::jsonb) $$, 'P0001',
  'Llegaste al tope de hoy (10 sanes nuevos). Mañana puedes seguir.', 'y el trece se niega');

-- Nadie lee ni toca las tablas de topes ni la función interna.
select throws_ok($$ select * from public.topes_diarios $$, '42501', null, 'topes_diarios no se lee');
select throws_ok($$ insert into public.topes_personas values ('a0000000-0000-4000-8000-000000000005', 'sanes', 99999) $$, '42501', null, 'topes_personas no se escribe');
select throws_ok($$ select public.usar_tope('sanes', 1) $$, '42501', null, 'usar_tope no se llama desde fuera');
select * from finish();
rollback;
