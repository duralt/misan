begin;
create extension if not exists pgtap with schema extensions;
select plan(19);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $f$;

-- Arma un san activo con fechas pasadas: 06 organiza; el resto entra por clave (con sus números) o es «sin app».
create function pg_temp.mk(p_nom text, p_json jsonb, p_quienes uuid[], p_nums numeric[], p_sinapp boolean) returns uuid language plpgsql as $f$
declare s uuid; c text; i int;
begin
  perform pg_temp.como('a0000000-0000-4000-8000-000000000006');
  s := public.crear_san(p_json || jsonb_build_object('nombre', p_nom, 'primer_pago', '2026-11-02', 'mis_numeros', 1, 'entran_solos', true));
  select clave into c from public.sanes where id = s;
  for i in 1..coalesce(cardinality(p_quienes), 0) loop
    perform pg_temp.como(p_quienes[i]); perform public.unirse_con_clave(c, p_nums[i]);
  end loop;
  perform pg_temp.como('a0000000-0000-4000-8000-000000000006');
  if p_sinapp then perform public.invitar(s, 'Sin app', null, 1, true); end if;
  perform public.sortear_reparto(s);
  perform public.activar_san(s);
  return s;
end $f$;

-- Cada miembro con cuenta paga todo lo que le toca (exacto); lo que falle (cubierto, etc.) se ignora.
create function pg_temp.pagar(p_san uuid) returns void language plpgsql as $f$
declare r record; x record;
begin
  for r in select distinct f.id as fecha, m.persona_id as p, m.id as mid from public.fechas f join public.miembros m on m.san_id = f.san_id
            where f.san_id = p_san and m.persona_id is not null and m.estado = 'activo' order by 1, 2 loop
    perform pg_temp.como(r.p);
    for x in select * from public.mis_pagos_de_fecha(r.fecha) loop
      if x.estado = 'pendiente' and not x.propio and x.cubierta_por is null then
        begin perform public.enviar_pago(r.fecha, x.para_miembro_id, x.monto); exception when others then null; end;
      end if;
    end loop;
  end loop;
end $f$;

-- Quien recibe revisa los pagos enviados: el 1.º, 5.º... se confirman; el 2.º no llegó; el 3.º se rechaza; el resto queda enviado.
create function pg_temp.revisar(p_san uuid) returns void language plpgsql as $f$
declare r record; n int := 0; v_p uuid; v_est public.estado_pago;
begin
  for r in select g.id, g.para_miembro_id, f.san_id from public.pagos g join public.fechas f on f.id = g.fecha_id
            where f.san_id = p_san and g.estado = 'enviado' order by g.fecha_id, g.id loop
    n := n + 1;
    select coalesce(m.persona_id, (select s.organizadora_id from public.sanes s where s.id = r.san_id)) into v_p from public.miembros m where m.id = r.para_miembro_id;
    v_est := case n % 5 when 1 then 'confirmado' when 2 then 'no_llego' when 3 then 'rechazado' when 0 then 'confirmado' else null end;
    if v_est is not null then
      perform pg_temp.como(v_p);
      begin perform public.revisar_pago(r.id, v_est); exception when others then null; end;
    end if;
  end loop;
end $f$;

-- Comprueba, para cada cobro del san, el invariante contra lo_que_te_llega. Devuelve (cobros revisados, fallos).
create function pg_temp.inv(p_san uuid, out revisados int, out fallos int) language plpgsql as $f$
declare r record; l record; d record; v_via text;
begin
  revisados := 0; fallos := 0;
  perform pg_temp.como('a0000000-0000-4000-8000-000000000006');
  for r in select distinct k.fecha_id, k.miembro_id from public.cobros k join public.fechas f on f.id = k.fecha_id where f.san_id = p_san loop
    select * into l from public.lo_que_te_llega(r.fecha_id, r.miembro_id);
    select coalesce(sum(x.monto), 0) as total, coalesce(sum(x.monto) filter (where x.estado = 'confirmado'), 0) as conf,
           coalesce(sum(x.monto) filter (where x.estado = 'por_confirmar'), 0) as porc into d
      from public.detalle_de_cobro(r.fecha_id, r.miembro_id) x;
    revisados := revisados + 1;
    if d.total <> greatest(l.bruto - l.cuota_propia, 0) then fallos := fallos + 1; raise notice 'total % vs % (fecha %)', d.total, l.bruto - l.cuota_propia, r.fecha_id; end if;
    if l.recibido is not null and d.conf <> l.recibido then fallos := fallos + 1; raise notice 'confirmado % vs recibido %', d.conf, l.recibido; end if;
    if l.por_confirmar is not null and d.porc <> l.por_confirmar then fallos := fallos + 1; raise notice 'por confirmar % vs %', d.porc, l.por_confirmar; end if;
  end loop;
end $f$;

update public.sanes set estado = 'terminado' where estado = 'activo';
update public.pagos set estado = 'confirmado' where estado = 'enviado';
create temp table sn (k text primary key, id uuid);
grant all on sn to authenticated;

-- 1. igual, con un «no llegó», un rechazado y uno enviado; y una cuota cubierta
insert into sn select 'igual', pg_temp.mk('Igual', '{"modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4}'::jsonb,
  array['a0000000-0000-4000-8000-000000000002'::uuid, 'a0000000-0000-4000-8000-000000000003'::uuid, 'a0000000-0000-4000-8000-000000000004'::uuid], array[1,1,1]::numeric[], false);
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select public.cubrir_cuota(e.fecha_id, e.miembro_id) from public.estado_cuotas e join public.miembros m on m.id = e.miembro_id
 where e.san_id = (select id from sn where k = 'igual') and e.debe > 0 and m.persona_id = 'a0000000-0000-4000-8000-000000000003' order by e.n limit 1;
select public.cubrir_cuota(e.fecha_id, e.miembro_id) from public.estado_cuotas e join public.miembros m on m.id = e.miembro_id
 where e.san_id = (select id from sn where k = 'igual') and e.debe > 0 and m.persona_id = 'a0000000-0000-4000-8000-000000000004' order by e.n desc limit 1;
select ok((select count(*) from public.cubiertas where san_id = (select id from sn where k = 'igual')) >= 2, 'igual: hay cuotas cubiertas');
select pg_temp.pagar((select id from sn where k = 'igual'));
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select fallos from pg_temp.inv((select id from sn where k = 'igual'))), 0, 'igual: antes de revisar, el detalle cuadra con lo_que_te_llega');
select pg_temp.revisar((select id from sn where k = 'igual'));
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select fallos from pg_temp.inv((select id from sn where k = 'igual'))), 0, 'igual: con confirmados, no llegó, rechazado y enviado, sigue cuadrando');
select ok((select revisados from pg_temp.inv((select id from sn where k = 'igual'))) >= 4, 'igual: se revisaron todos los cobros');

-- 2. por números (uno con 2 números)
insert into sn select 'nums', pg_temp.mk('Nums', '{"modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":4,"numeros_por_fecha":2,"tope_por_persona":2,"orden":"sorteo_app"}'::jsonb,
  array['a0000000-0000-4000-8000-000000000002'::uuid, 'a0000000-0000-4000-8000-000000000003'::uuid], array[1,2]::numeric[], false);
select pg_temp.pagar((select id from sn where k = 'nums'));
select pg_temp.revisar((select id from sn where k = 'nums'));
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select fallos from pg_temp.inv((select id from sn where k = 'nums'))), 0, 'por números: cuadra');
select ok((select revisados from pg_temp.inv((select id from sn where k = 'nums'))) >= 3, 'por números: se revisaron los cobros');

-- 3. con ganancia de quien organiza
insert into sn select 'gana', pg_temp.mk('Gana', '{"modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3,"ganancia_pct":10}'::jsonb,
  array['a0000000-0000-4000-8000-000000000002'::uuid, 'a0000000-0000-4000-8000-000000000003'::uuid], array[1,1]::numeric[], false);
select pg_temp.pagar((select id from sn where k = 'gana'));
select pg_temp.revisar((select id from sn where k = 'gana'));
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select fallos from pg_temp.inv((select id from sn where k = 'gana'))), 0, 'con ganancia: cuadra (la ganancia no es una fila)');
select ok((select revisados from pg_temp.inv((select id from sn where k = 'gana'))) >= 3, 'con ganancia: se revisaron los cobros');

-- 4. con una persona sin la app
insert into sn select 'sinapp', pg_temp.mk('SinApp', '{"modalidad":"igual","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":3}'::jsonb,
  array['a0000000-0000-4000-8000-000000000002'::uuid], array[1]::numeric[], true);
select pg_temp.pagar((select id from sn where k = 'sinapp'));
select pg_temp.revisar((select id from sn where k = 'sinapp'));
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select is((select fallos from pg_temp.inv((select id from sn where k = 'sinapp'))), 0, 'con una persona sin la app: cuadra');
select ok((select revisados from pg_temp.inv((select id from sn where k = 'sinapp'))) >= 3, 'sin app: se revisaron los cobros');

-- Forma de las filas (en el san «igual»): quién, monto, estados y nombres cortos
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.f6', (select f.id::text from public.fechas f join public.cobros c on c.fecha_id = f.id join public.miembros m on m.id = c.miembro_id
   where f.san_id = (select id from sn where k = 'igual') and m.persona_id = 'a0000000-0000-4000-8000-000000000006' limit 1), true);
select ok((select count(*) from public.detalle_de_cobro(current_setting('t.f6')::uuid)) >= 1, 'Quien cobra ve a quienes le pagan (p_cobra nulo = yo)');
select ok(not exists (select 1 from public.detalle_de_cobro(current_setting('t.f6')::uuid) where de_miembro_id = (select id from public.miembros where san_id = (select id from sn where k = 'igual') and persona_id = 'a0000000-0000-4000-8000-000000000006')),
  'Su propia cuota no sale');
select ok(not exists (select 1 from public.detalle_de_cobro(current_setting('t.f6')::uuid) where de_nombre !~ '^[^ ]+( [^ ]\.)?$'), 'Los nombres van cortos');
select ok(not exists (select 1 from public.detalle_de_cobro(current_setting('t.f6')::uuid) where estado not in ('confirmado', 'por_confirmar', 'no_llego', 'falta')), 'Solo hay los cuatro estados');
-- Permisos: otra persona que no cobra esa fecha, y una de afuera
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select * from public.detalle_de_cobro(current_setting('t.f6')::uuid) $$, 'P0001', 'Ese cobro no es tuyo', 'Quien no cobra esa fecha no ve el cobro');
select throws_ok($$ select * from public.detalle_de_cobro(current_setting('t.f6')::uuid, (select id from public.miembros where san_id = (select id from sn where k = 'igual') and persona_id = 'a0000000-0000-4000-8000-000000000006')) $$,
  'P0001', 'Ese cobro no es tuyo', 'Ni mirando el de otra persona sin organizar');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select * from public.detalle_de_cobro(current_setting('t.f6')::uuid) $$, 'P0001', 'No eres miembro de este san', 'Una persona de afuera tampoco');
select throws_ok($$ select * from public.detalle_de_cobro('00000000-0000-0000-0000-000000000000') $$, 'P0001', 'Esa fecha no existe', 'Una fecha que no existe');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select * from public.detalle_de_cobro(current_setting('t.f6')::uuid, (select id from public.miembros where san_id = (select id from sn where k = 'nums') limit 1)) $$,
  'P0001', 'Ese cobro no es tuyo', 'Un miembro de otro san no sirve como cobrador');
select * from finish();
rollback;
