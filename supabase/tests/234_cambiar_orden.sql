begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.m(s text, q int) returns uuid language sql security definer as $$
  select id from public.miembros where san_id = current_setting(s)::uuid and persona_id = pg_temp.p(q) $$;
create function pg_temp.orden(s text) returns text language sql security definer as $$ select orden::text from public.sanes where id = current_setting(s)::uuid $$;
create function pg_temp.cobros(s text) returns text language sql security definer as $$
  select coalesce(string_agg(right(m.persona_id::text, 1) || ':' || f.n || ':' || k.pedido, ',' order by f.n), '') from public.cobros k join public.fechas f on f.id = k.fecha_id join public.miembros m on m.id = k.miembro_id
   where f.san_id = current_setting(s)::uuid $$;
create function pg_temp.nuevo(s text, p_orden text, p_cupo int, p_mis int) returns void language plpgsql as $f$
declare v uuid; c text; i int;
begin
  perform pg_temp.como(pg_temp.p(6));
  v := public.crear_san(jsonb_build_object('nombre','Orden','modalidad','por_numeros','frecuencia','semanal','dias',jsonb_build_array(1),'cuota',1000,
        'cupo',p_cupo,'numeros_por_fecha',1,'orden',p_orden,'primer_pago','2027-06-07','mis_numeros',p_mis,'entran_solos',true));
  perform set_config(s, v::text, true);
  select clave into c from public.sanes where id = v;
  for i in 2..3 loop
    perform pg_temp.como(pg_temp.p(i));
    perform public.unirse_con_clave(c, 1);
  end loop;
  perform pg_temp.como(pg_temp.p(6));
end $f$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100);

-- a mano → sorteo: los cobros puestos a mano que no son «pedidos» se quitan; los pedidos se quedan
select pg_temp.nuevo('t.a', 'a_mano', 3, 1);
select public.armar_san(current_setting('t.a')::uuid, '[{"n":1,"fecha":"2027-06-07"},{"n":2,"fecha":"2027-06-14"},{"n":3,"fecha":"2027-06-21"}]'::jsonb,
  jsonb_build_array(
    jsonb_build_object('nombre','Yo','numeros',1,'yo',true,'cobros','[{"n":1,"numeros":1}]'::jsonb),
    jsonb_build_object('miembro_id',pg_temp.m('t.a',2),'numeros',1,'cobros','[{"n":2,"numeros":1,"pedido":true}]'::jsonb),
    jsonb_build_object('miembro_id',pg_temp.m('t.a',3),'numeros',1,'cobros','[{"n":3,"numeros":1}]'::jsonb)));
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.cambiar_orden(current_setting('t.a')::uuid, 'sorteo_app') $$, 'P0001', 'Solo quien organiza cambia el orden', 'Solo quien organiza cambia el orden');
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.cambiar_orden(current_setting('t.a')::uuid, 'rifa_cada_entrega') $$, 'P0001', 'Ese orden no se puede elegir aquí', 'Otro orden no se puede elegir aquí');
select throws_ok($$ select public.cambiar_orden(current_setting('t.a')::uuid, null) $$, 'P0001', 'Ese orden no se puede elegir aquí', 'Ni uno vacío');
select lives_ok($$ select public.cambiar_orden(current_setting('t.a')::uuid, 'sorteo_app') $$, 'De fechas a mano a sorteo');
select is(pg_temp.orden('t.a') || '|' || pg_temp.cobros('t.a'), 'sorteo_app|2:2:true', 'Pasa a sorteo y solo se quedan los turnos pedidos');
select lives_ok($$ select public.cambiar_orden(current_setting('t.a')::uuid, 'a_mano') $$, 'De sorteo a fechas a mano');
select is(pg_temp.orden('t.a') || '|' || pg_temp.cobros('t.a'), 'a_mano|2:2:true', 'Pasa a mano y los cobros que había se conservan');

-- sorteo con alguien que lleva más números de los que cobra una fecha: no pasa
select pg_temp.nuevo('t.b', 'a_mano', 4, 2);
select throws_ok($$ select public.cambiar_orden(current_setting('t.b')::uuid, 'sorteo_app') $$, 'P0001', 'Con sorteo cada persona lleva hasta 1. Baja sus números o deja las fechas a mano.', 'No pasa a sorteo si alguien lleva más de lo que cobra una fecha');

-- ya sorteado: no se cambia
select pg_temp.nuevo('t.c', 'sorteo_app', 3, 1);
select public.sortear_reparto(current_setting('t.c')::uuid);
select throws_ok($$ select public.cambiar_orden(current_setting('t.c')::uuid, 'a_mano') $$, 'P0001', 'Ya se sorteó: el orden no se puede cambiar.', 'Ya sorteado, no se cambia el orden');

-- san que ya empezó
select public.activar_san(current_setting('t.c')::uuid);
select throws_ok($$ select public.cambiar_orden(current_setting('t.c')::uuid, 'a_mano') $$, 'P0001', 'El san ya empezó: ya no se cambia el orden.', 'Con el san andando no se cambia');

select * from finish();
rollback;
