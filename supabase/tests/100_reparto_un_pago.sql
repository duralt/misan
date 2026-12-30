-- 0.46.0 · «¿Quién le paga a quién?»: un solo pago por persona, la regla de antes intacta con reparto = 1 y reparto_del_san.
-- Todo inventado. San «Reparto» (por números, 18 números, 2 por fecha, cuota 1,000; cada número cobra 9,000), organiza Marisol (6):
--   Marisol 4 · Ana Lucía 3 · Junior 3 · Eddy 2 · Carmen Inventada 2 · Tomás Inventado 2 · Darío 1 · Rosa Inventada 1
--   (Carmen, Tomás y Rosa no tienen la app). En la fecha 1 cobran Darío (directo) y Rosa (por quien organiza), 8,000 cada uno: es el caso H.
begin;
create extension if not exists pgtap with schema extensions;
select plan(81);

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
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.s() returns uuid language sql as $$ select current_setting('t.s')::uuid $$;
create function pg_temp.f(k int) returns uuid language sql security definer as $$
  select id from public.fechas where san_id = pg_temp.s() and n = k $$;
create function pg_temp.m(q text) returns uuid language sql security definer as $$
  select id from public.miembros where san_id = pg_temp.s() and split_part(nombre, ' ', 1) = q $$;
-- el resultado de la regla como texto: «pagador:cobrador:monto»
create function pg_temp.r(d int[], c int[]) returns text language sql security definer as $$
  select string_agg(pagador || ':' || cobrador || ':' || monto, ' ' order by o)
    from public.reparto_un_pago(d, c) with ordinality x(pagador, cobrador, monto, o) $$;
-- el reparto de una fecha como texto: «paga>cobra:monto»
create function pg_temp.rf(k int) returns text language sql security definer as $$
  select string_agg(split_part(a.nombre, ' ', 1) || '>' || split_part(b.nombre, ' ', 1) || ':' || r.monto, ' ' order by a.nombre collate "C", r.ord)
    from public.cuotas_reparto(pg_temp.f(k)) r join public.miembros a on a.id = r.paga join public.miembros b on b.id = r.cobra $$;
-- cómo ve quien organiza el pago de alguien en una fecha (la 1 si no se dice)
create function pg_temp.est(q text, k int default 1) returns text language sql as $$
  select string_agg(split_part(cobra_nombre, ' ', 1) || ':' || via || ':' || estado || ':' || (cuando is not null), ' ')
    from public.reparto_del_san(pg_temp.s(), pg_temp.f(k)) where de_miembro_id = pg_temp.m(q) $$;
-- los pagos de cuota que hay de alguien en una fecha: «a quién:monto:estado»
create function pg_temp.pg(q text, k int) returns text language sql security definer as $$
  select string_agg(split_part(b.nombre, ' ', 1) || ':' || g.monto || ':' || g.estado, ' ' order by b.nombre collate "C")
    from public.pagos g join public.miembros b on b.id = g.para_miembro_id
   where g.fecha_id = pg_temp.f(k) and g.de_miembro_id = pg_temp.m(q) and g.tipo = 'cuota' and g.cubierta_id is null $$;
-- lo cubierto a alguien en una fecha: «a quién se le debía:monto:pago de quien cubre»
create function pg_temp.cub(q text, k int) returns text language sql security definer as $$
  select string_agg(split_part(b.nombre, ' ', 1) || ':' || u.monto || ':' || coalesce(g.monto || '/' || split_part(p.nombre, ' ', 1), 'sin pago'), ' ' order by b.nombre collate "C")
    from public.cubiertas u join public.miembros b on b.id = u.cobra_miembro_id
    left join public.pagos g on g.id = u.pago_id left join public.miembros p on p.id = g.para_miembro_id
   where u.fecha_id = pg_temp.f(k) and u.deudor_miembro_id = pg_temp.m(q) $$;
-- cuotas_trozos tal como era antes de 0.46.0, para comparar
create function pg_temp.trozos_de_antes(p_fecha uuid, p_miembro uuid)
returns table (para uuid, cobra uuid, monto integer, dir boolean, ord integer)
language plpgsql stable security definer set search_path = '' as $function$
declare
  f public.fechas; s public.sanes; m public.miembros;
  v_org uuid; c record; p record;
  r_cob uuid[]; r_para uuid[]; r_dir boolean[]; r_falta integer[];
  k integer := 1; v_resto integer; v_t integer;
  q_para uuid[] := '{}'; q_monto integer[] := '{}'; q_cob uuid[] := '{}'; q_dir boolean[] := '{}';
begin
  select * into f from public.fechas where id = p_fecha;
  if not found then raise exception 'Esa fecha no existe'; end if;
  select mi.* into m from public.miembros mi where mi.id = p_miembro and mi.san_id = f.san_id and mi.estado = 'activo';
  if not found then raise exception 'No eres miembro de este san'; end if;
  select * into s from public.sanes where id = f.san_id;
  select mm.id into v_org from public.miembros mm where mm.san_id = s.id and mm.persona_id = s.organizadora_id;
  select array_agg(z.mid order by z.pos), array_agg(z.para order by z.pos), array_agg(z.dir order by z.pos), array_agg(z.neto order by z.pos)
    into r_cob, r_para, r_dir, r_falta
    from (select e.miembro_id as mid,
                 case when coalesce(v.v_via, 'directo') = 'directo' then e.miembro_id else v_org end as para,
                 coalesce(v.v_via, 'directo') = 'directo' as dir,
                 e.bruto - e.cuota_propia as neto,
                 row_number() over (order by e.bruto - e.cuota_propia desc, e.nombre collate "C", e.miembro_id) as pos
            from public.estado_cuotas e
            left join lateral (select min(k2.via::text) as v_via from public.cobros k2
                                where k2.fecha_id = p_fecha and k2.miembro_id = e.miembro_id) v on true
           where e.fecha_id = p_fecha and e.bruto - e.cuota_propia > 0) z;
  if r_cob is null then return; end if;
  for p in
    select e.miembro_id as pid, e.cuota_propia - e.bruto as deuda
      from public.estado_cuotas e
     where e.fecha_id = p_fecha and e.cuota_propia - e.bruto > 0
     order by e.cuota_propia - e.bruto desc, e.nombre collate "C", e.miembro_id
  loop
    v_resto := p.deuda;
    while v_resto > 0 and k <= cardinality(r_cob) loop
      v_t := least(v_resto, r_falta[k]);
      if p.pid = m.id then
        q_para := q_para || r_para[k]; q_monto := q_monto || v_t; q_cob := q_cob || r_cob[k]; q_dir := q_dir || r_dir[k];
      end if;
      v_resto := v_resto - v_t;
      r_falta[k] := r_falta[k] - v_t;
      if r_falta[k] = 0 then k := k + 1; end if;
    end loop;
  end loop;
  return query select u.a_para, u.a_cob, u.a_monto, u.a_dir, u.ord::integer
    from unnest(q_para, q_monto, q_cob, q_dir) with ordinality as u(a_para, a_monto, a_cob, a_dir, ord);
end;
$function$;

-- ===== 1. La regla sola: los 8 casos (los mismos de la app) =====
select is(pg_temp.r('{3,2,1,1}', '{7}'), '1:1:3 2:1:2 3:1:1 4:1:1', 'A: una sola persona cobra');
select is(pg_temp.r('{5,4,3,3,2,2,1}', '{12,8}'), '1:1:5 2:1:4 3:1:3 4:2:3 5:2:2 6:2:2 7:2:1', 'B: dos cobran y sale de una vez');
select is(pg_temp.r('{6,5,5,4,4,3,3}', '{15,15}'), '1:1:6 2:1:5 3:2:5 4:1:4 5:2:4 6:2:3 7:2:3', 'C: el de antes partía un pago; este no');
select is(pg_temp.r('{2,2,2,2,1,1,1,1}', '{6,4,2}'), '1:1:2 2:1:2 3:1:2 4:2:2 5:2:1 6:2:1 7:3:1 8:3:1', 'D: tres cobran');
select is(pg_temp.r('{2,2,2}', '{3,3}'), '1:1:2 2:1:1 2:2:1 3:2:2', 'E: no hay reparto exacto, sale el de antes');
select is(pg_temp.r('{10,5,5,4,3,3,2,2,1,1,1,1,1,1}', '{18,13,9}'),
  '1:1:10 2:1:5 3:2:5 4:2:4 5:1:3 6:2:3 7:3:2 8:3:2 9:2:1 10:3:1 11:3:1 12:3:1 13:3:1 14:3:1', 'F: catorce pagan y tres cobran');
select is(pg_temp.r('{3,2}', '{4}'), '1:1:3 2:1:1', 'G: las sumas no coinciden, sale el de antes');
select is(pg_temp.r('{4,3,3,2,2,2}', '{8,8}'), '1:1:4 2:2:3 3:2:3 4:1:2 5:1:2 6:2:2', 'H: hay que volver atrás');
select is(pg_temp.r('{}', '{}'), null, 'Sin nadie, nada');
select is(pg_temp.r('{3}', '{}'), null, 'Si nadie cobra, nadie paga');
select is(pg_temp.r('{13,13,13,10,10,10,9,7,7,7,7,7,7,6,6,6,6,6,6,4}', '{42,33,32,27,26}'),
  '1:1:13 2:1:13 3:1:13 4:1:3 4:2:7 5:2:10 6:2:10 7:2:6 7:3:3 8:3:7 9:3:7 10:3:7 11:3:7 12:3:1 12:4:6 13:4:7 14:4:6 15:4:6 16:4:2 16:5:4 17:5:6 18:5:6 19:5:6 20:5:4', 'Tiene reparto exacto, pero hallarlo pasa de 5000 pasos: sale el de antes');

-- ===== 2. Permisos =====
select ok(not has_function_privilege(r, fn, 'execute'), r || ' no ejecuta ' || fn)
  from unnest(array['anon', 'authenticated']) r,
       unnest(array['public.reparto_un_pago(integer[],integer[])', 'public.cuotas_reparto(uuid)', 'public.cuotas_trozos(uuid,uuid)',
                    'public.pago_de_reparto(uuid,uuid,uuid,uuid)']) fn;
select ok(not has_function_privilege('anon', 'public.reparto_del_san(uuid,uuid)', 'execute'), 'anon no ejecuta reparto_del_san');
select ok(has_function_privilege('authenticated', 'public.reparto_del_san(uuid,uuid)', 'execute'), 'authenticated sí');
select col_not_null('public', 'fechas', 'reparto', 'fechas.reparto no es nulo');
select col_default_is('public', 'fechas', 'reparto', '2', 'Una fecha nueva usa la regla nueva');

-- ===== 3. Un san con una fecha de dos que cobran =====
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);
select pg_temp.como(pg_temp.p(6));
select set_config('t.s', public.crear_san('{"nombre":"Reparto","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":18,
  "numeros_por_fecha":2,"tope_por_persona":4,"orden":"a_mano","primer_pago":"2027-06-07","mis_numeros":4,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = pg_temp.s()), true);
select public.invitar(pg_temp.s(), 'Carmen Inventada', null, 2, true);
select public.invitar(pg_temp.s(), 'Tomás Inventado', null, 2, true);
select public.invitar(pg_temp.s(), 'Rosa Inventada', null, 1, true);
do $$
declare x int[];
begin
  foreach x slice 1 in array array[[2,1],[3,3],[4,3],[5,2]] loop
    perform pg_temp.como(pg_temp.p(x[1]));
    perform public.unirse_con_clave(current_setting('t.c'), x[2]);
  end loop;
end $$;
select pg_temp.como(pg_temp.p(6));
select public.guardar_reparto(pg_temp.s(), (
  select jsonb_agg(jsonb_build_object('n', z.n, 'fecha', '2027-06-07'::date + 7 * (z.n - 1), 'cobros', z.cobros) order by z.n)
    from (select v.n, jsonb_agg(jsonb_build_object('miembro', pg_temp.m(v.quien), 'numeros', v.nums, 'via', v.via)) as cobros
            from (values (1, 'Darío', 1, 'directo'), (1, 'Rosa', 1, 'organizadora'), (2, 'Marisol', 2, 'directo'), (3, 'Marisol', 2, 'directo'),
                         (4, 'Ana', 2, 'directo'), (5, 'Ana', 1, 'directo'), (5, 'Junior', 1, 'directo'), (6, 'Junior', 2, 'directo'),
                         (7, 'Carmen', 2, 'organizadora'), (8, 'Eddy', 2, 'directo'), (9, 'Tomás', 2, 'organizadora')) v(n, quien, nums, via)
           group by v.n) z));
select public.activar_san(pg_temp.s());
reset role;
select set_config('t.otra', (select id::text from public.fechas where san_id <> pg_temp.s() limit 1), true);
select is((select string_agg(distinct reparto::text, ',') from public.fechas where san_id = pg_temp.s()), '2', 'Las fechas nacen con la regla nueva');
select is(pg_temp.rf(1), 'Ana>Rosa:3000 Carmen>Darío:2000 Eddy>Darío:2000 Junior>Rosa:3000 Marisol>Darío:4000 Tomás>Rosa:2000',
  'Una persona, un pago (caso H)');
select is((select count(*)::int from (select paga from public.cuotas_reparto(pg_temp.f(1)) group by paga having count(*) > 1) x), 0, 'Nadie paga en dos partes');
select is((select string_agg(distinct (para = pg_temp.m('Marisol'))::text || dir, ',') from public.cuotas_reparto(pg_temp.f(1)) where cobra = pg_temp.m('Rosa')),
  'truefalse', 'Lo de Rosa se le entrega a quien organiza');
select is((select string_agg(distinct (para = cobra)::text || dir, ',') from public.cuotas_reparto(pg_temp.f(1)) where cobra = pg_temp.m('Darío')),
  'truetrue', 'y lo de Darío, a él mismo');
select results_eq(
  $$ select f.n, r.paga, r.para, r.cobra, r.monto, r.dir, r.ord from public.fechas f, public.cuotas_reparto(f.id) r where f.san_id = pg_temp.s() order by 1, 2, 7 $$,
  $$ select f.n, m.id, t.para, t.cobra, t.monto, t.dir, t.ord from public.fechas f join public.miembros m on m.san_id = f.san_id,
       public.cuotas_trozos(f.id, m.id) t where f.san_id = pg_temp.s() order by 1, 2, 7 $$,
  'cuotas_trozos da a cada quien su parte del mismo reparto');
select throws_ok($$ select * from public.cuotas_reparto('00000000-0000-0000-0000-000000000000') $$, 'P0001', 'Esa fecha no existe', 'cuotas_reparto: fecha que no existe');
select throws_ok($$ select * from public.cuotas_trozos('00000000-0000-0000-0000-000000000000', pg_temp.m('Ana')) $$, 'P0001', 'Esa fecha no existe',
  'cuotas_trozos: el mensaje de siempre si la fecha no existe');
select throws_ok($$ select * from public.cuotas_trozos(pg_temp.f(1), '00000000-0000-0000-0000-000000000000') $$, 'P0001', 'No eres miembro de este san',
  'cuotas_trozos: y si la persona no está en el san');

-- con reparto = 1, exactamente lo de antes (en este san y en todos los del seed)
update public.fechas set reparto = 1;
select is(pg_temp.rf(1), 'Ana>Darío:3000 Carmen>Rosa:2000 Eddy>Rosa:2000 Junior>Darío:1000 Junior>Rosa:2000 Marisol>Darío:4000 Tomás>Rosa:2000',
  'Con reparto = 1 sale lo de antes: Junior paga en dos partes');
select is((select count(*)::int from public.fechas f join public.miembros m on m.san_id = f.san_id and m.estado = 'activo'
            where (select array_agg(row(t.para, t.cobra, t.monto, t.dir, t.ord)::text order by t.o) from public.cuotas_trozos(f.id, m.id) with ordinality t(para, cobra, monto, dir, ord, o))
               is distinct from
                  (select array_agg(row(t.para, t.cobra, t.monto, t.dir, t.ord)::text order by t.o) from pg_temp.trozos_de_antes(f.id, m.id) with ordinality t(para, cobra, monto, dir, ord, o))),
  0, 'Con reparto = 1, cuotas_trozos es idéntica a la de antes en todas las fechas y personas');
select ok((select count(*) from public.fechas f join public.miembros m on m.san_id = f.san_id and m.estado = 'activo', pg_temp.trozos_de_antes(f.id, m.id)) > 40,
  'y se compararon bastantes trozos');
select throws_ok($$ update public.fechas set reparto = 3 where id = pg_temp.f(1) $$, '23514', null, 'Solo hay regla 1 y regla 2');
update public.fechas set reparto = 2 where san_id = pg_temp.s();

-- ===== 4. reparto_del_san: quién lo ve =====
select pg_temp.como(null);
select throws_ok($$ select * from public.reparto_del_san(pg_temp.s()) $$, '42501', null, 'Sin sesión, no');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select * from public.reparto_del_san(pg_temp.s()) $$, 'P0001', 'Solo quien organiza puede ver el reparto', 'Quien solo participa no lo ve');
select pg_temp.como(pg_temp.p(1));
select throws_ok($$ select * from public.reparto_del_san(pg_temp.s()) $$, 'P0001', 'Solo quien organiza puede ver el reparto', 'Quien organiza otro san tampoco');
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select * from public.reparto_del_san('00000000-0000-0000-0000-000000000000') $$, 'P0001', 'Solo quien organiza puede ver el reparto',
  'Un san que no existe');

-- ===== 5. reparto_del_san: qué trae =====
select is((select string_agg(format('%s|%s|%s|%s|%s|%s|%s', cobra_nombre, cobra_numeros, cobra_neto, de_nombre, monto, via, estado), E'\n' order by ord)
             from public.reparto_del_san(pg_temp.s(), pg_temp.f(1))),
  concat_ws(E'\n', 'Darío S.|1.0|8000|Marisol C.|4000|directo|falta', 'Darío S.|1.0|8000|Carmen I.|2000|directo|falta', 'Darío S.|1.0|8000|Eddy F.|2000|directo|falta',
    'Rosa I.|1.0|8000|Ana L.|3000|organizadora|falta', 'Rosa I.|1.0|8000|Junior R.|3000|organizadora|falta', 'Rosa I.|1.0|8000|Tomás I.|2000|organizadora|falta'),
  'La fecha 1 completa, en orden y con nombres cortos');
select is((select string_agg(de_nombre, ',' order by ord) from public.reparto_del_san(pg_temp.s(), pg_temp.f(1)) where sin_app), 'Carmen I.,Tomás I.', 'Dice quién no tiene la app');
select is((select string_agg(distinct n || ':' || fecha, ',') from public.reparto_del_san(pg_temp.s(), pg_temp.f(5))), '5:2027-07-05', 'Con p_fecha sale solo esa fecha');
select is((select count(distinct fecha_id)::int from public.reparto_del_san(pg_temp.s())), 9, 'Sin p_fecha salen todas');
select is((select array_agg(ord) from (select ord from public.reparto_del_san(pg_temp.s()) order by n, ord) x),
  (select array_agg(g::int) from generate_series(1, (select count(*) from public.reparto_del_san(pg_temp.s()))) g), 'ord va de corrido por fecha');
select is((select count(*)::int from (select 1 from public.reparto_del_san(pg_temp.s()) group by fecha_id, cobra_id having sum(monto) <> min(cobra_neto) or min(cobra_neto) <> max(cobra_neto)) x),
  0, 'Cuadra: por cada cobrador, lo que le pagan es lo que le falta');
select is((select sum(monto)::int from public.reparto_del_san(pg_temp.s())),
  (select sum(e.bruto - e.cuota_propia)::int from public.estado_cuotas e where e.san_id = pg_temp.s() and e.bruto > e.cuota_propia), 'y en todo el san también');
select is((select string_agg(n || ':' || repartido || '/' || neto, ' ' order by n) from (
             select n, sum(monto) as repartido, string_agg(distinct neto_de_la_fecha::text, '+') as neto from public.reparto_del_san(pg_temp.s()) group by n) x),
  '1:16000/16000 2:14000/14000 3:14000/14000 4:15000/15000 5:12000/12000 6:15000/15000 7:16000/16000 8:16000/16000 9:16000/16000',
  'En cada fecha lo repartido es el neto_de_la_fecha');
select is((select count(*)::int from (select 1 from public.reparto_del_san(pg_temp.s()) group by fecha_id, cobra_id, de_miembro_id having count(*) > 1) x), 0, 'Una fila por pagador y cobrador');
select is((select count(*)::int from public.reparto_del_san(pg_temp.s(), current_setting('t.otra')::uuid)), 0, 'Una fecha de otro san no trae nada');

-- ===== 6. Estados: enviar, confirmar, no llegó y cubierta =====
select pg_temp.como(pg_temp.p(5));
select is((select string_agg(para_nombre || ':' || monto, ',') from public.mis_pagos_de_fecha(pg_temp.f(1))), 'Darío Santos:2000', 'Eddy ve que le paga todo a Darío');
select lives_ok($$ select public.enviar_pago(pg_temp.f(1), pg_temp.m('Darío'), 2000) $$, 'Eddy le envía el pago');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.est('Eddy'), 'Darío:directo:por_confirmar:true', 'Enviado: por confirmar');
select pg_temp.como(pg_temp.p(2));
select public.revisar_pago((select id from public.pagos_por_confirmar() where fecha_id = pg_temp.f(1)), 'confirmado');
select is((select string_agg(de_nombre || ':' || monto || ':' || estado, ',') from public.detalle_de_cobro(pg_temp.f(1))),
  'Marisol C.:4000:falta,Carmen I.:2000:falta,Eddy F.:2000:confirmado', 'Darío ve en su cobro a las mismas personas y estados');
select pg_temp.como(pg_temp.p(3));
select lives_ok($$ select public.enviar_pago(pg_temp.f(1), pg_temp.m('Marisol'), 3000) $$, 'Junior le paga a quien organiza lo de Rosa');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.est('Eddy'), 'Darío:directo:confirmado:true', 'Confirmado');
select public.revisar_pago((select id from public.pagos_por_confirmar() where fecha_id = pg_temp.f(1)), 'no_llego');
select is(pg_temp.est('Junior'), 'Rosa:organizadora:no_llego:true', 'No llegó, en un cobro por quien organiza');
select is(pg_temp.est('Ana'), 'Rosa:organizadora:falta:false', 'Quien no ha pagado, falta');
-- anotar el pago de quien no tiene la app
select lives_ok($$ select public.anotar_pago_por(pg_temp.f(1), pg_temp.m('Carmen')) $$, 'Se anota el pago de Carmen');
select is(pg_temp.pg('Carmen', 1), 'Darío:2000:enviado', 'Queda UN pago de 2,000 a Darío, no la mitad a cada quien');
select is(pg_temp.est('Carmen'), 'Darío:directo:por_confirmar:true', 'y así sale en el reparto');
select is((select monto || ':' || estado from public.detalle_de_cobro(pg_temp.f(1), pg_temp.m('Darío')) where de_miembro_id = pg_temp.m('Carmen')), '2000:por_confirmar',
  'y en el detalle del cobro de Darío');
select public.anotar_pago_por(pg_temp.f(1), pg_temp.m('Tomás'));
select is(pg_temp.pg('Tomás', 1), 'Marisol:2000:confirmado', 'Lo de un cobro por quien organiza se anota entero a quien organiza, ya confirmado');
select is(pg_temp.est('Tomás'), 'Rosa:organizadora:confirmado:true', 'y sale confirmado en el cobro de Rosa');
-- cubrir una cuota (la fecha 5: cobran Ana y Junior)
reset role;
update public.fechas set fecha = current_date where id in (pg_temp.f(1), pg_temp.f(5));
select pg_temp.como(pg_temp.p(6));
select public.cubrir_cuota(pg_temp.f(5), pg_temp.m('Darío'));
select is(pg_temp.cub('Darío', 5), 'Junior:1000:1000/Junior', 'Cubrir: una sola cubierta y un solo pago, a quien le tocaba');
select is(pg_temp.est('Darío', 5), 'Junior:directo:por_confirmar:true', 'Una cuota cubierta sigue el pago de quien la cubrió');
select public.cubrir_cuota(pg_temp.f(1), pg_temp.m('Ana'));
select is(pg_temp.cub('Ana', 1), 'Marisol:3000:sin pago', 'Si el cobro es por quien organiza, la cubierta es entera con quien organiza, sin pago');
-- con reparto = 1, a prorrata como siempre
reset role;
update public.fechas set reparto = 1 where id = pg_temp.f(5);
select pg_temp.como(pg_temp.p(6));
select public.anotar_pago_por(pg_temp.f(5), pg_temp.m('Rosa'));
select is(pg_temp.pg('Rosa', 5), 'Ana:500:enviado Junior:500:enviado', 'Con reparto = 1, anotar divide entre los que cobran, como antes');
select public.cubrir_cuota(pg_temp.f(5), pg_temp.m('Eddy'));
select is(pg_temp.cub('Eddy', 5), 'Ana:1000:1000/Ana Junior:1000:1000/Junior', 'y cubrir también');
-- quien organiza paga lo suyo a una persona sin la app que cobra a través de ella
select is(pg_temp.est('Marisol', 7), 'Carmen:organizadora:falta:false', 'Antes de pagar lo suyo a Carmen, falta');
select public.enviar_pago(pg_temp.f(7), pg_temp.m('Carmen'), 4000);
select is(pg_temp.est('Marisol', 7), 'Carmen:organizadora:confirmado:true', 'Pagado: sale confirmado en el reparto');
select is((select monto || ':' || estado from public.detalle_de_cobro(pg_temp.f(7), pg_temp.m('Carmen')) where de_miembro_id = pg_temp.m('Marisol')), '4000:confirmado',
  'y en el detalle del cobro de Carmen');
select is((select string_agg(cobra_id::text || de_miembro_id || monto || estado || coalesce(cuando::text, ''), ',' order by ord) from public.reparto_del_san(pg_temp.s(), pg_temp.f(1))),
  (select string_agg(c.id::text || d.de_miembro_id || d.monto || d.estado || coalesce(d.cuando::text, ''), ',' order by c.o, d.o)
     from (values (1, pg_temp.m('Darío')), (2, pg_temp.m('Rosa'))) c(o, id),
          lateral (select x.de_miembro_id, x.monto, x.estado, x.cuando, row_number() over () as o from public.detalle_de_cobro(pg_temp.f(1), c.id) x) d),
  'reparto_del_san dice lo mismo que detalle_de_cobro de cada cobrador');

-- ===== 7. Las fechas de antes de MiSan no salen =====
reset role;
update public.sanes set migracion = 'hecha', migrado_hasta = 2 where id = pg_temp.s();
select pg_temp.como(pg_temp.p(6));
select is((select min(n) || '/' || count(distinct n) from public.reparto_del_san(pg_temp.s())), '3/7', 'Migrado hasta la 2: salen de la 3 en adelante');
select is((select count(*)::int from public.reparto_del_san(pg_temp.s(), pg_temp.f(1))), 0, 'ni pidiendo una de antes por su id');

-- ===== 8. Sin reparto exacto (caso E): dos trozos, dos pagos =====
select set_config('t.s', public.crear_san('{"nombre":"Caso E","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":8,
  "numeros_por_fecha":2,"tope_por_persona":2,"orden":"a_mano","primer_pago":"2027-06-07","mis_numeros":2,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = pg_temp.s()), true);
select public.invitar(pg_temp.s(), 'Bruno Inventado', null, 2, true);
select public.invitar(pg_temp.s(), 'Carmen Inventada', null, 2, true);
select pg_temp.como(pg_temp.p(2));
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como(pg_temp.p(3));
select public.unirse_con_clave(current_setting('t.c'), 1);
select pg_temp.como(pg_temp.p(6));
select public.guardar_reparto(pg_temp.s(), (
  select jsonb_agg(jsonb_build_object('n', z.n, 'fecha', '2027-06-07'::date + 7 * (z.n - 1), 'cobros', z.cobros) order by z.n)
    from (select v.n, jsonb_agg(jsonb_build_object('miembro', pg_temp.m(v.quien), 'numeros', v.nums, 'via', v.via)) as cobros
            from (values (1, 'Darío', 1, 'directo'), (1, 'Junior', 1, 'directo'), (2, 'Marisol', 2, 'directo'), (3, 'Bruno', 2, 'organizadora'),
                         (4, 'Carmen', 2, 'organizadora')) v(n, quien, nums, via)
           group by v.n) z));
select public.activar_san(pg_temp.s());
select is(pg_temp.rf(1), 'Bruno>Darío:2000 Carmen>Darío:1000 Carmen>Junior:1000 Marisol>Junior:2000', 'Caso E: solo Carmen paga en dos partes');
select public.anotar_pago_por(pg_temp.f(1), pg_temp.m('Carmen'));
select is(pg_temp.pg('Carmen', 1), 'Darío:1000:enviado Junior:1000:enviado', 'Dos trozos, dos pagos');
select public.anotar_pago_por(pg_temp.f(1), pg_temp.m('Bruno'));
select is(pg_temp.pg('Bruno', 1), 'Darío:2000:enviado', 'y Bruno, uno solo');

-- Si salen Bruno y Carmen y nadie toma sus números, a la fecha 1 solo llegan los 2,000 de Marisol: no cuadra.
reset role;
update public.miembros set estado = 'salio' where id in (pg_temp.m('Bruno'), pg_temp.m('Carmen'));
select pg_temp.como(pg_temp.p(6));
select is((select sum(monto) || '/' || string_agg(distinct neto_de_la_fecha::text, '+') from public.reparto_del_san(pg_temp.s(), pg_temp.f(1))), '2000/6000',
  'Con gente que salió, lo repartido queda por debajo de neto_de_la_fecha');
select is((select string_agg(cobra_nombre || ':' || cobra_neto || ':' || monto, ' ' order by ord) from public.reparto_del_san(pg_temp.s(), pg_temp.f(1))), 'Darío S.:3000:2000',
  'aunque Junior, que también cobra, se quedó sin ninguna fila');

-- ===== 9. Medio número: no se redondea =====
select set_config('t.s', public.crear_san('{"nombre":"Medios","modalidad":"por_numeros","medios":true,"frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":2,
  "numeros_por_fecha":1,"tope_por_persona":1,"orden":"a_mano","primer_pago":"2027-06-07","mis_numeros":1,"entran_solos":true}'::jsonb)::text, true);
select set_config('t.c', (select clave from public.sanes where id = pg_temp.s()), true);
select pg_temp.como(pg_temp.p(2));
select public.unirse_con_clave(current_setting('t.c'), 0.5);
select pg_temp.como(pg_temp.p(3));
select public.unirse_con_clave(current_setting('t.c'), 0.5);
select pg_temp.como(pg_temp.p(6));
select public.guardar_reparto(pg_temp.s(), jsonb_build_array(
  jsonb_build_object('n', 1, 'fecha', '2027-06-07', 'cobros', jsonb_build_array(
    jsonb_build_object('miembro', pg_temp.m('Darío'), 'numeros', 0.5, 'via', 'directo'), jsonb_build_object('miembro', pg_temp.m('Junior'), 'numeros', 0.5, 'via', 'directo'))),
  jsonb_build_object('n', 2, 'fecha', '2027-06-14', 'cobros', jsonb_build_array(jsonb_build_object('miembro', pg_temp.m('Marisol'), 'numeros', 1, 'via', 'directo')))));
select public.activar_san(pg_temp.s());
select is((select string_agg(cobra_nombre || ':' || cobra_numeros || ':' || monto, ' ' order by n, ord) from public.reparto_del_san(pg_temp.s())),
  'Darío S.:0.5:500 Junior R.:0.5:500 Marisol C.:1.0:500 Marisol C.:1.0:500', 'cobra_numeros trae el medio número');

select * from finish();
rollback;
