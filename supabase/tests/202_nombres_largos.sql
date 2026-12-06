begin;
create extension if not exists pgtap with schema extensions;
select plan(8);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.s', public.crear_san('{"nombre":"Nombres","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,"numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-12-06","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select public.invitar(current_setting('t.s')::uuid, repeat('x', 61), '+18095550031', 1) $$, 'P0001', 'El nombre va hasta 60 letras', 'invitar rechaza un nombre de 61 letras');
select throws_ok($$ select public.invitar(current_setting('t.s')::uuid, repeat('x', 10000), '+18095550031', 1) $$, 'P0001', 'El nombre va hasta 60 letras', 'y uno de 10 000');
select throws_ok($$ select public.invitar(current_setting('t.s')::uuid, repeat('x', 61), null, 1, true) $$, 'P0001', 'El nombre va hasta 60 letras', 'también para una persona sin la app');
select throws_ok($$ select public.armar_san(current_setting('t.s')::uuid, '[{"n":1,"fecha":"2027-12-06"},{"n":2,"fecha":"2027-12-13"}]'::jsonb,
  ('[{"nombre":"Yo","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1,"pedido":true}]},{"nombre":"' || repeat('y', 61) || '","telefono":"+18095550032","numeros":1,"cobros":[{"n":2,"numeros":1,"pedido":true}]}]')::jsonb) $$,
  'P0001', 'El nombre va hasta 60 letras', 'armar_san rechaza un nombre de 61 letras');
select is((select count(*)::int from public.fechas where san_id = current_setting('t.s')::uuid), 0, 'y no deja nada armado');
select lives_ok($$ select public.invitar(current_setting('t.s')::uuid, repeat('x', 60), '+18095550031', 1) $$, 'Uno de 60 letras sí entra');
select is((select char_length(nombre) from public.miembros where id = (select id from public.miembros where san_id = current_setting('t.s')::uuid and nombre like 'xxx%')), 60, 'y se guarda entero');
select throws_ok($$ select public.invitar(current_setting('t.s')::uuid, repeat(' ', 100) || 'Ana', '+18095550033', 1) $$, 'P0001', 'Solo quedan 0 números', 'Los espacios de más no cuentan (se recortan antes de medir)');
select * from finish();
rollback;
