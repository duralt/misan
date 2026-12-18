-- 0.40.0 · Migrar un san que ya empezó: crear_san con "migrar", armar con fechas pasadas, migrar_san y que lo de antes no avise.
-- Todo inventado. Personas del seed (se enlazan por su celular de prueba): 2 Darío · 3 Junior · 4 Ana Lucía · 5 Eddy ·
-- 6 Marisol (organiza aquí). Rosa Inventada no tiene la app (la lleva Marisol; celular +1 809 555-0151).
--
-- San A (quincenal, 12 números, 2 por fecha, cuota 1,000, comisión 5 %, fechas desde hace 10 semanas):
--   1 (hace 70 días) Junior 2 · 2 (hace 56) Darío 1 + Ana 1 · 3 (hace 42) Rosa 2 (sin la app: cobra por quien organiza)
--   4 (hace 28) Darío 1 + Ana 1 · 5 (mañana) Marisol 2 · 6 (en 15 días) Eddy 2.   Cada quien lleva 2 números.
--   Cada número cobra 6,000; cada quien paga 2,000 por fecha. Migra hasta la 3 y Eddy queda debiendo 1 cuota.
-- San B (a la medida, medio número, comisión 5 %): 1 (hace 14 días) Ana 1 · 2 (hoy) Darío ½ + Junior ½ · 3 (en 14) Marisol 1.
begin;
create extension if not exists pgtap with schema extensions;
select plan(95);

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
create function pg_temp.d(k int) returns date language sql as $$ select public.hoy_rd() + k $$;
create function pg_temp.s(k text) returns uuid language sql as $$ select current_setting(k)::uuid $$;
-- consulta con permisos del dueño (sin RLS): para mirar la base desde cualquier rol
create function pg_temp.q(p text) returns text language plpgsql security definer as $f$
declare r text;
begin execute p into r; return r; end $f$;
create function pg_temp.err(p text) returns text language plpgsql as $f$
begin execute p; return 'ok'; exception when others then return sqlerrm; end $f$;
-- «estado/migracion/hasta» de un san
create function pg_temp.san(k text) returns text language sql security definer as $$
  select estado || '/' || coalesce(migracion, '-') || '/' || coalesce(migrado_hasta::text, '-') from public.sanes where id = current_setting(k)::uuid $$;
-- «n:entregada» de cada fecha de un san
create function pg_temp.entregadas(k text) returns text language sql security definer as $$
  select string_agg(n || ':' || entregada, ',' order by n) from public.fechas where san_id = current_setting(k)::uuid $$;
-- pagos de antes de un san (de un tipo)
create function pg_temp.antes(k text, t text) returns int language sql security definer as $$
  select count(*)::int from public.pagos g join public.fechas f on f.id = g.fecha_id
   where f.san_id = current_setting(k)::uuid and g.antes_de_misan and g.tipo::text = t $$;
-- huella del contenido de cada tabla de public salvo las que migrar_san escribe (pagos, fechas y sanes)
create function pg_temp.huellas() returns jsonb language plpgsql security definer as $f$
declare r record; v jsonb := '{}'; h text;
begin
  for r in select c.relname from pg_class c join pg_namespace ns on ns.oid = c.relnamespace
            where ns.nspname = 'public' and c.relkind = 'r' and c.relname not in ('pagos', 'fechas', 'sanes') order by 1 loop
    execute format('select md5(coalesce(string_agg(t::text, %L order by t::text), %L)) from public.%I t', '|', '', r.relname) into h;
    v := v || jsonb_build_object(r.relname, h);
  end loop;
  return v;
end $f$;
-- las tablas que cambiaron desde la huella guardada en k
create function pg_temp.cambiaron(k text) returns text language sql as $$
  select coalesce(string_agg(a.key, ',' order by a.key), '') from jsonb_each_text(pg_temp.huellas()) a
   where a.value is distinct from current_setting(k)::jsonb ->> a.key $$;
create function pg_temp.como_servicio() returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  perform set_config('role', 'service_role', true);
end $f$;
create function pg_temp.mensajes() returns int language sql security definer as $$ select count(*)::int from public.mensajes $$;
create function pg_temp.notificaciones() returns int language sql security definer as $$ select count(*)::int from public.notificaciones $$;
-- id de miembro de un san por persona (o la persona sin la app)
create function pg_temp.mid(k text, per int) returns text language sql security definer as $$
  select id::text from public.miembros where san_id = current_setting(k)::uuid
     and (persona_id = pg_temp.p(per) or (per = 0 and sin_app)) $$;
create function pg_temp.fid(k text, n int) returns text language sql security definer as $$
  select id::text from public.fechas where san_id = current_setting(k)::uuid and fechas.n = $2 $$;
-- «n:nombre:al_dia» de la gente de un san en las fechas 1..h
create function pg_temp.al_dia(k text, per int) returns text language sql security definer as $$
  select string_agg(e.n || ':' || e.al_dia, ',' order by e.n) from public.estado_cuotas e
   where e.san_id = current_setting(k)::uuid and e.miembro_id = pg_temp.mid(k, per)::uuid $$;

reset role;
insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);
-- Todos con WhatsApp conectado y el piloto gratis abierto: si algo se encolara, se vería en mensajes.
update public.personas_privado set wa_permiso_en = now() where persona_id in (pg_temp.p(2), pg_temp.p(3), pg_temp.p(4), pg_temp.p(5), pg_temp.p(6));
update public.ajustes_avisos set canales = canales || 'whatsapp'::public.canal
 where persona_id in (pg_temp.p(2), pg_temp.p(3), pg_temp.p(4), pg_temp.p(5), pg_temp.p(6));
update public.avisos_config set valor = '2099-12-31' where clave = 'wa_gratis_hasta';

-- ===== 1. Columnas y permisos =====
select has_column('public', 'sanes', 'migracion', 'sanes.migracion existe');
select has_column('public', 'sanes', 'migrado_hasta', 'sanes.migrado_hasta existe');
select col_not_null('public', 'pagos', 'antes_de_misan', 'pagos.antes_de_misan no es nulo');
select col_default_is('public', 'pagos', 'antes_de_misan', 'false', 'pagos.antes_de_misan es falso por defecto');
select is(has_function_privilege('anon', 'public.migrar_san(uuid,smallint,jsonb)', 'execute'), false, 'anon no ejecuta migrar_san');
select is(has_function_privilege('authenticated', 'public.migrar_san(uuid,smallint,jsonb)', 'execute'), true, 'authenticated ejecuta migrar_san');
select ok(not has_function_privilege('anon', 'public.activar_san_interno(uuid)', 'execute')
      and not has_function_privilege('authenticated', 'public.activar_san_interno(uuid)', 'execute')
      and not has_function_privilege('avisos_worker', 'public.activar_san_interno(uuid)', 'execute')
      and not has_function_privilege('avisos_worker', 'public.migrar_san(uuid,smallint,jsonb)', 'execute'),
  'La pieza interna de «Empezar el san» no la llama nadie de fuera; avisos_worker no ejecuta ninguna de las dos');

-- ===== 2. crear_san =====
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.crear_san(jsonb_build_object('nombre','Normal','modalidad','por_numeros','frecuencia','a_medida','cuota',1000,
    'cupo',3,'numeros_por_fecha',1,'mis_numeros',1,'fechas',jsonb_build_array(pg_temp.d(-7), pg_temp.d(7), pg_temp.d(14)))) $$,
  'P0001', 'La primera fecha ya pasó.', 'crear_san sin "migrar" sigue rechazando una primera fecha que ya pasó');
select throws_ok($$ select public.crear_san(jsonb_build_object('nombre','Normal','modalidad','por_numeros','frecuencia','a_medida','cuota',1000,
    'cupo',3,'numeros_por_fecha',1,'mis_numeros',1,'migrar',false,'fechas',jsonb_build_array(pg_temp.d(-7), pg_temp.d(7), pg_temp.d(14)))) $$,
  'P0001', 'La primera fecha ya pasó.', 'Con "migrar": false, igual');
select throws_ok($$ select public.crear_san(jsonb_build_object('nombre','Migrar','modalidad','por_numeros','frecuencia','quincenal','dias',jsonb_build_array(1,15),
    'cuota',1000,'cupo',4,'numeros_por_fecha',1,'orden','sorteo_app','primer_pago',pg_temp.d(-30),'mis_numeros',1,'migrar',true)) $$,
  'P0001', 'Un san que se migra lleva el orden a mano.', 'Con "migrar" y sorteo en la app falla');
select throws_ok($$ select public.crear_san(jsonb_build_object('nombre','Migrar','modalidad','igual','frecuencia','semanal','dias',jsonb_build_array(1),
    'cuota',1000,'cupo',4,'orden','rifa_cada_entrega','primer_pago',pg_temp.d(-30),'mis_numeros',1,'migrar',true)) $$,
  'P0001', 'Un san que se migra lleva el orden a mano.', 'Con "migrar" y rifa en cada entrega falla');
select throws_ok($$ select public.crear_san(jsonb_build_object('nombre','Migrar','modalidad','por_numeros','frecuencia','quincenal','dias',jsonb_build_array(1,15),
    'cuota',1000,'cupo',4,'numeros_por_fecha',1,'primer_pago',pg_temp.d(-30),'mis_numeros',1,'migrar',true)) $$,
  'P0001', 'Un san que se migra lleva el orden a mano.', 'Con "migrar" y sin orden (sería sorteo) también falla');
select throws_ok($$ select public.crear_san(jsonb_build_object('nombre','Migrar','modalidad','por_numeros','frecuencia','a_medida','cuota',1000,
    'cupo',3,'numeros_por_fecha',1,'orden','sorteo_app','mis_numeros',1,'migrar',true,'fechas',jsonb_build_array(pg_temp.d(-7), pg_temp.d(7), pg_temp.d(14)))) $$,
  'P0001', 'Un san que se migra lleva el orden a mano.', 'A la medida con "migrar", pedir sorteo falla (no se cambia callado a mano)');

select set_config('t.a', public.crear_san(jsonb_build_object('nombre','San de prueba migrado','modalidad','por_numeros','frecuencia','quincenal',
    'dias',jsonb_build_array(1,15),'cuota',1000,'cupo',12,'numeros_por_fecha',2,'tope_por_persona',2,'orden','a_mano',
    'primer_pago',pg_temp.d(-70),'mis_numeros',1,'ganancia_pct',5,'migrar',true))::text, true);
select is(pg_temp.san('t.a'), 'formando/pendiente/-', 'Con "migrar" el san nace por migrar, formándose y sin hasta');

-- ===== 3. armar_san con fechas pasadas =====
select set_config('t.gente_a', '[
  {"nombre":"Marisol Cruz","numeros":2,"yo":true,"cobros":[{"n":5,"numeros":2}]},
  {"nombre":"Darío Santos","telefono":"809-555-0002","numeros":2,"cobros":[{"n":2,"numeros":1},{"n":4,"numeros":1}]},
  {"nombre":"Junior Rosario","telefono":"809-555-0003","numeros":2,"cobros":[{"n":1,"numeros":2}]},
  {"nombre":"Ana Lucía Mejía","telefono":"809-555-0004","numeros":2,"cobros":[{"n":2,"numeros":1},{"n":4,"numeros":1}]},
  {"nombre":"Eddy Féliz","telefono":"809-555-0005","numeros":2,"cobros":[{"n":6,"numeros":2}]},
  {"nombre":"Rosa Inventada","telefono":"809-555-0151","sin_app":true,"numeros":2,"cobros":[{"n":3,"numeros":2}]}]', true);
select lives_ok($$ select public.armar_san(current_setting('t.a')::uuid,
    (select jsonb_agg(jsonb_build_object('n', t.n, 'fecha', pg_temp.d(t.k)) order by t.n) from unnest(array[-70,-56,-42,-28,1,15]) with ordinality t(k, n)),
    current_setting('t.gente_a')::jsonb) $$,
  'armar_san guarda las fechas que ya pasaron de un san por migrar');
select is(pg_temp.q(format('select count(*) || ''/'' || count(*) filter (where fecha < public.hoy_rd()) from public.fechas where san_id = %L', current_setting('t.a'))),
  '6/4', 'Quedan las 6 fechas, 4 ya pasadas');

-- Las mismas reglas de «Empezar el san»: con gente sin responder no se migra (ni se guarda nada).
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint) $$,
  'P0001', 'Falta gente por responder la invitación', 'migrar_san sigue las reglas de «Empezar el san»: falta gente por responder');
reset role;
update public.miembros set estado = 'activo', unido = now() where san_id = current_setting('t.a')::uuid and estado = 'invitado';
select set_config('t.mar', pg_temp.mid('t.a', 6), true), set_config('t.dar', pg_temp.mid('t.a', 2), true),
       set_config('t.jun', pg_temp.mid('t.a', 3), true), set_config('t.ana', pg_temp.mid('t.a', 4), true),
       set_config('t.edd', pg_temp.mid('t.a', 5), true), set_config('t.rosa', pg_temp.mid('t.a', 0), true);
select set_config('t.f' || n, pg_temp.fid('t.a', n), true) from generate_series(1, 6) n;

select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.activar_san(current_setting('t.a')::uuid) $$,
  'P0001', 'Este san se empieza con «Migrar san».', 'activar_san no empieza un san por migrar');
select throws_ok($$ select public.cambiar_orden(current_setting('t.a')::uuid, 'sorteo_app') $$,
  'P0001', 'Un san que se migra lleva el orden a mano.', 'Un san por migrar no pasa a sorteo');

-- ===== 4. migrar_san: quién y qué san =====
select set_config('t.msj', pg_temp.mensajes()::text, true), set_config('t.not', pg_temp.notificaciones()::text, true);
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint) $$,
  'P0001', 'Solo quien organiza puede migrar el san', 'Quien no organiza no migra (aunque sea del san)');
select pg_temp.como(null);
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint) $$, '42501', null, 'Sin sesión: permiso denegado');
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.migrar_san('b0000000-0000-4000-8000-000000000002', 1::smallint) $$,
  'P0001', 'Este san no se creó para migrar.', 'Un san normal que se forma no se migra');
select pg_temp.como(pg_temp.p(1));
select throws_ok($$ select public.migrar_san('b0000000-0000-4000-8000-000000000001', 1::smallint) $$,
  'P0001', 'Este san no se creó para migrar.', 'Un san normal activo tampoco');

-- ===== 5. migrar_san: hasta dónde y quién debe =====
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 5::smallint) $$,
  'P0001', 'Esa fecha todavía no llega.', 'La última entrega hecha no puede ser una fecha futura');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 6::smallint) $$,
  'P0001', 'Tiene que quedar al menos una entrega por hacer.', 'La última fecha no se puede elegir');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 0::smallint) $$,
  'P0001', 'Esa entrega no es de este san.', 'Una entrega 0 no existe');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, null) $$,
  'P0001', 'Esa entrega no es de este san.', 'Sin entrega elegida falla');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint,
    jsonb_build_array(jsonb_build_object('miembro_id', current_setting('t.dar'), 'cuotas', 3))) $$,
  'P0001', 'Darío Santos solo puede deber 2 cuotas.', 'Tope: Darío cobró en la 2, así que solo debía en 2 de las 3 fechas');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint,
    jsonb_build_array(jsonb_build_object('miembro_id', current_setting('t.rosa'), 'cuotas', 3))) $$,
  'P0001', 'Rosa Inventada solo puede deber 2 cuotas.', 'Tope también para quien no tiene la app');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 1::smallint,
    jsonb_build_array(jsonb_build_object('miembro_id', current_setting('t.dar'), 'cuotas', 2))) $$,
  'P0001', 'Darío Santos solo puede deber 1 cuota.', 'Hasta la 1, Darío solo pudo deber una');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 1::smallint,
    jsonb_build_array(jsonb_build_object('miembro_id', current_setting('t.jun'), 'cuotas', 1))) $$,
  'P0001', 'Junior Rosario no debía cuotas antes.', 'Quien cobró en la única fecha de antes no debía nada');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint,
    jsonb_build_array(jsonb_build_object('miembro_id', 'c1000000-0000-4000-8000-000000000009', 'cuotas', 1))) $$,
  'P0001', 'Esa persona no está en este san', 'Alguien de otro san no puede deber aquí');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint, '{"a":1}'::jsonb) $$,
  'P0001', 'Revisa quién quedó debiendo.', 'Quién debe va en una lista');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint,
    jsonb_build_array(jsonb_build_object('miembro_id', current_setting('t.edd'), 'cuotas', -1))) $$,
  'P0001', 'Revisa quién quedó debiendo.', 'Cuotas negativas no valen');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint,
    jsonb_build_array(jsonb_build_object('miembro_id', current_setting('t.edd'), 'cuotas', 1), jsonb_build_object('miembro_id', current_setting('t.edd'), 'cuotas', 1))) $$,
  'P0001', 'Revisa quién quedó debiendo.', 'La misma persona dos veces no vale');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint,
    jsonb_build_array(jsonb_build_object('miembro_id', 'no-es-un-id', 'cuotas', 1))) $$,
  'P0001', 'Revisa quién quedó debiendo.', 'Un id roto no vale');
select is(pg_temp.san('t.a') || ' ' || pg_temp.entregadas('t.a') || ' ' || pg_temp.antes('t.a', 'cuota') || '/' || pg_temp.antes('t.a', 'ganancia'),
  'formando/pendiente/- 1:false,2:false,3:false,4:false,5:false,6:false 0/0', 'Lo que falló no guardó nada');

-- ===== 6. migrar hasta la 3, con Eddy debiendo 1 cuota =====
-- Con una foto vieja de la lista anotada (como la de un sorteo), marcar las entregas haría anotar «Cambios» si migrar no lo evitara.
reset role;
update public.sanes set foto_anotada = '{"miembros": []}'::jsonb where id = current_setting('t.a')::uuid;
select set_config('t.huellas', pg_temp.huellas()::text, true);
select pg_temp.como(pg_temp.p(6));
select is(public.migrar_san(current_setting('t.a')::uuid, 3::smallint,
    jsonb_build_array(jsonb_build_object('miembro_id', current_setting('t.edd'), 'cuotas', 1))),
  '{"hasta": 3, "cuotas": 13, "comisiones": 3, "deben": 1}'::jsonb,
  'migrar_san devuelve hasta, pagos de cuota y de comisión escritos y cuotas debidas');
select is(pg_temp.san('t.a'), 'activo/hecha/3', 'El san queda activo, migrado y hasta la 3');
select is(pg_temp.entregadas('t.a'), '1:true,2:true,3:true,4:false,5:false,6:false', 'Las fechas 1 a 3 quedan entregadas; las demás no');
select is(pg_temp.mensajes(), current_setting('t.msj')::int, 'Ningún WhatsApp en la cola por lo de antes');
select is(pg_temp.notificaciones(), current_setting('t.not')::int, 'Ninguna notificación por lo de antes');
select is(pg_temp.q(format('select count(*) from public.movimientos_sorteo where san_id = %L', current_setting('t.a'))), '0',
  'Migrar no deja nada en el historial de «Cambios» del san');
select is(pg_temp.cambiaron('t.huellas'), '', 'migrar_san solo escribe en pagos, fechas y sanes: ninguna otra tabla cambia (ni historial, ni avisos, ni colas)');
select is(pg_temp.q(format($q$select count(*) from public.pagos g join public.fechas f on f.id = g.fecha_id
     where f.san_id = %L and not (g.antes_de_misan and g.estado = 'confirmado' and g.revisado_por = %L and g.anotado_por = %L
       and g.revisado is not null and g.captura_path is null and f.n <= 3)$q$, current_setting('t.a'), pg_temp.p(6), pg_temp.p(6))),
  '0', 'Todo lo escrito es de antes, de las fechas 1 a 3, confirmado, anotado y revisado por quien organiza y sin comprobante');

-- Cuotas: cada quien que debía queda con lo suyo pagado, exacto, menos la cuota más reciente de Eddy.
select is(pg_temp.q(format($q$select count(*) from public.estado_cuotas e
     where e.san_id = %L and e.n <= 3 and e.debe > 0 and not (e.miembro_id = %L and e.n = 3)
       and e.debe <> (select coalesce(sum(g.monto), 0) from public.pagos g
                       where g.fecha_id = e.fecha_id and g.de_miembro_id = e.miembro_id and g.tipo = 'cuota' and g.antes_de_misan)$q$,
     current_setting('t.a'), current_setting('t.edd'))),
  '0', 'Cada cuota de antes vale exactamente lo que esa persona debía en esa fecha');
select is(pg_temp.q(format($q$select count(*) || '/' || count(*) filter (where e.al_dia) from public.estado_cuotas e
     where e.san_id = %L and e.n <= 3$q$, current_setting('t.a'))), '18/17', 'En las fechas 1 a 3 todos están al día menos una cuota');
select is(pg_temp.al_dia('t.a', 5), '1:true,2:true,3:false,4:false,5:false,6:true', 'Eddy queda debiendo su fecha más reciente de antes (la 3); la 6 la cobra él');
select is(pg_temp.q(format($q$select confirmado || '/' || enviado || '/' || debe from public.estado_cuotas where fecha_id = %L and miembro_id = %L$q$,
     current_setting('t.f3'), current_setting('t.edd'))), '0/0/2000', 'Esa cuota de Eddy queda como atraso normal: sin nada pagado');
select is(pg_temp.q(format($q$select string_agg(f.n || ':' || pm.nombre || ':' || g.monto, ',' order by f.n, pm.nombre) from public.pagos g
     join public.fechas f on f.id = g.fecha_id join public.miembros pm on pm.id = g.para_miembro_id
     where g.de_miembro_id = %L and g.tipo = 'cuota'$q$, current_setting('t.rosa'))),
  '1:Junior Rosario:2000,2:Darío Santos:2000', 'Rosa (sin la app) tiene sus pagos de antes como las demás');
select is(pg_temp.q(format($q$select string_agg(dm.nombre || '>' || pm.nombre || ':' || g.monto, ',' order by dm.nombre) from public.pagos g
     join public.miembros dm on dm.id = g.de_miembro_id join public.miembros pm on pm.id = g.para_miembro_id
     where g.fecha_id = %L and g.tipo = 'cuota'$q$, current_setting('t.f3'))),
  'Ana Lucía Mejía>Marisol Cruz:2000,Darío Santos>Marisol Cruz:2000,Junior Rosario>Marisol Cruz:2000,Marisol Cruz>Rosa Inventada:2000',
  'Fecha 3 (cobra Rosa por quien organiza): pagan a Marisol y Marisol le paga lo suyo a Rosa');
select is(pg_temp.q(format($q$select string_agg(dm.nombre || '>' || pm.nombre || ':' || g.monto, ',' order by dm.nombre) from public.pagos g
     join public.miembros dm on dm.id = g.de_miembro_id join public.miembros pm on pm.id = g.para_miembro_id
     where g.fecha_id = %L and g.tipo = 'cuota'$q$, current_setting('t.f2'))),
  'Eddy Féliz>Ana Lucía Mejía:2000,Junior Rosario>Ana Lucía Mejía:2000,Marisol Cruz>Darío Santos:2000,Rosa Inventada>Darío Santos:2000',
  'Fecha 2 (cobran dos): cada quien le paga a quien le toca según la liquidación de la fecha');
-- La misma liquidación que usa la app (cuotas_por_pagar): nada de más, nada de menos, a nadie más.
select is(pg_temp.q(format($q$select count(*) from (
     (select e.fecha_id, e.miembro_id, c.para_miembro_id, c.monto from public.estado_cuotas e
        cross join lateral public.cuotas_por_pagar(e.fecha_id, e.miembro_id) c
       where e.san_id = %1$L and e.n <= 3 and e.debe > 0 and not (e.miembro_id = %2$L and e.n = 3)
      except
      select g.fecha_id, g.de_miembro_id, g.para_miembro_id, g.monto from public.pagos g join public.fechas f on f.id = g.fecha_id
       where f.san_id = %1$L and g.tipo = 'cuota')
     union all
     (select g.fecha_id, g.de_miembro_id, g.para_miembro_id, g.monto from public.pagos g join public.fechas f on f.id = g.fecha_id
       where f.san_id = %1$L and g.tipo = 'cuota'
      except
      select e.fecha_id, e.miembro_id, c.para_miembro_id, c.monto from public.estado_cuotas e
        cross join lateral public.cuotas_por_pagar(e.fecha_id, e.miembro_id) c
       where e.san_id = %1$L and e.n <= 3 and e.debe > 0 and not (e.miembro_id = %2$L and e.n = 3))) x$q$,
     current_setting('t.a'), current_setting('t.edd'))),
  '0', 'Las cuotas de antes son exactamente la liquidación de cada fecha (cuotas_por_pagar)');

-- Comisión: la de cada quien cobró en las fechas de antes, pagada a quien organiza (dos en la fecha con dos que cobran).
select is(pg_temp.q(format($q$select string_agg(f.n || ':' || dm.nombre || ':' || g.monto || ':' || pm.nombre, ',' order by f.n, dm.nombre) from public.pagos g
     join public.fechas f on f.id = g.fecha_id join public.miembros dm on dm.id = g.de_miembro_id join public.miembros pm on pm.id = g.para_miembro_id
     where f.san_id = %L and g.tipo = 'ganancia'$q$, current_setting('t.a'))),
  '1:Junior Rosario:600:Marisol Cruz,2:Ana Lucía Mejía:300:Marisol Cruz,2:Darío Santos:300:Marisol Cruz',
  'Comisiones de antes: Junior en la 1 y Darío y Ana en la 2, a Marisol');
select is(pg_temp.q(format($q$select count(*) from public.estado_cuotas e
     where e.san_id = %L and e.n <= 3 and e.ganancia <> (select coalesce(sum(g.monto), 0) from public.pagos g
       where g.fecha_id = e.fecha_id and g.de_miembro_id = e.miembro_id and g.tipo = 'ganancia' and g.estado = 'confirmado')$q$,
     current_setting('t.a'))), '0', 'Nadie queda debiendo comisión de una fecha de antes');

-- Lo que ve cada quien en la app.
select pg_temp.como(pg_temp.p(3));
select is((select recibido || '/' || por_confirmar from public.lo_que_te_llega(current_setting('t.f1')::uuid, current_setting('t.jun')::uuid)),
  '10000/0', 'Junior ve que recibió lo suyo de la fecha 1 y nada por confirmar');
select is((select string_agg(para_nombre || ':' || monto || ':' || estado, ',') from public.mis_pagos_de_fecha(current_setting('t.f2')::uuid)),
  'Ana Lucía Mejía:2000:confirmado', 'Junior ve su cuota de la fecha 2 confirmada');
select pg_temp.como(pg_temp.p(2));
select is((select string_agg(de_nombre || ':' || monto || ':' || estado, ',' order by de_nombre) from public.detalle_de_cobro(current_setting('t.f2')::uuid)),
  'Marisol C.:2000:confirmado,Rosa I.:2000:confirmado', 'Darío ve su cobro de la fecha 2 completo y confirmado');
select pg_temp.como(pg_temp.p(5));
select is((select string_agg(para_nombre || ':' || monto || ':' || estado, ',') from public.mis_pagos_de_fecha(current_setting('t.f3')::uuid)),
  'Marisol Cruz:2000:pendiente', 'Eddy ve su cuota de la fecha 3 por pagar');
select is((select string_agg(para_nombre || ':' || estado, ',') from public.mis_pagos_de_fecha(current_setting('t.f1')::uuid)),
  'Junior Rosario:confirmado', 'y la de la fecha 1 pagada');
select pg_temp.como(pg_temp.p(6));
select is((select count(*)::int from public.pagos_por_confirmar()), 0, 'Quien organiza no tiene nada de antes por confirmar');

-- ===== 7. Segunda llamada y lo de antes es para siempre =====
select pg_temp.como(pg_temp.p(6));
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 3::smallint) $$,
  'P0001', 'Este san ya se migró.', 'Una segunda llamada falla con un texto claro');
select throws_ok($$ select public.migrar_san(current_setting('t.a')::uuid, 2::smallint) $$,
  'P0001', 'Este san ya se migró.', 'Tampoco se migra otra vez con otra fecha');
select is(pg_temp.antes('t.a', 'cuota') || '/' || pg_temp.antes('t.a', 'ganancia'), '13/3', 'Y no duplica nada');
select throws_ok($$ select public.cambiar_fecha(current_setting('t.f2')::uuid, pg_temp.d(-50)) $$,
  'P0001', 'Esa fecha ya se entregó', 'Una fecha de antes queda entregada: no se mueve');
select pg_temp.como(pg_temp.p(3));
select set_config('t.pago_dar_f1', pg_temp.q(format('select id from public.pagos where fecha_id = %L and de_miembro_id = %L',
  current_setting('t.f1'), current_setting('t.dar'))), true);
select throws_ok($$ select public.revisar_pago(current_setting('t.pago_dar_f1')::uuid, 'rechazado') $$,
  'P0001', 'Ese pago ya está confirmado', 'Un pago de antes no se puede rechazar');
reset role;
select throws_ok($$ update public.pagos set estado = 'rechazado' where id = current_setting('t.pago_dar_f1')::uuid $$,
  '23514', null, 'Ni a mano: un pago de antes siempre queda confirmado');
select throws_ok($$ update public.pagos set antes_de_misan = true where id = (select id from public.pagos where estado = 'enviado' limit 1) $$,
  '23514', null, 'Un pago por confirmar no puede marcarse como de antes');

-- ===== 8. La fecha siguiente es normal =====
select is(pg_temp.q(format($q$select string_agg(e.nombre || ':' || e.debe || ':' || e.al_dia, ',' order by e.nombre) from public.estado_cuotas e
     where e.fecha_id = %L and e.debe > 0$q$, current_setting('t.f4'))),
  'Eddy Féliz:2000:false,Junior Rosario:2000:false,Marisol Cruz:2000:false,Rosa Inventada:2000:false',
  'La fecha 4 (ya vencida) es la entrega en curso: nadie la tiene pagada');
select pg_temp.como(pg_temp.p(3));
select set_config('t.para4', (select para_miembro_id::text from public.mis_pagos_de_fecha(current_setting('t.f4')::uuid)), true);
select lives_ok($$ select public.enviar_pago(current_setting('t.f4')::uuid, current_setting('t.para4')::uuid, 2000) $$,
  'Junior paga la fecha 4 como en cualquier san');
select is(pg_temp.q(format('select antes_de_misan || ''/'' || estado from public.pagos where fecha_id = %L and de_miembro_id = %L',
     current_setting('t.f4'), current_setting('t.jun'))), 'false/enviado', 'Ese pago es de la app: enviado y por confirmar');
select is(pg_temp.mensajes() - current_setting('t.msj')::int, 2, 'Y ese sí avisa por WhatsApp (a quien recibe y a quien organiza)');

-- ===== 9. Heredar una parte de lo pagado antes sigue siendo de antes (y no avisa) =====
reset role;
select set_config('t.msj', pg_temp.mensajes()::text, true);
select public.heredar_cuotas(current_setting('t.rosa')::uuid, current_setting('t.edd')::uuid, 1, 2);
select is(pg_temp.q(format($q$select string_agg(g.monto || ':' || g.antes_de_misan || ':' || g.heredado, ',' order by f.n) from public.pagos g
     join public.fechas f on f.id = g.fecha_id where g.heredado_de = %L and g.de_miembro_id = %L$q$, current_setting('t.rosa'), current_setting('t.edd'))),
  '1000:true:true,1000:true:true', 'La parte heredada de un pago de antes sigue marcada como de antes');
select is(pg_temp.mensajes(), current_setting('t.msj')::int, 'y no encola ningún WhatsApp');

-- ===== 10. San B: medio número, a la medida y la entrega de hoy como última hecha =====
select pg_temp.como(pg_temp.p(6));
select lives_ok($$ select set_config('t.b', public.crear_san(jsonb_build_object('nombre','San de prueba con medio','modalidad','por_numeros',
    'frecuencia','a_medida','cuota',1000,'cupo',3,'numeros_por_fecha',1,'tope_por_persona',1,'orden','a_mano','mis_numeros',1,
    'medios',true,'ganancia_pct',5,'migrar',true,'fechas',jsonb_build_array(pg_temp.d(-14), pg_temp.d(0), pg_temp.d(14))))::text, true) $$,
  'A la medida con "migrar", la primera fecha puede haber pasado');
select is(pg_temp.san('t.b') || ' ' || pg_temp.entregadas('t.b'), 'formando/pendiente/- 1:false,2:false,3:false', 'y el san nace por migrar con sus 3 fechas');
select set_config('t.gente_b', '[
  {"nombre":"Marisol Cruz","numeros":1,"yo":true,"cobros":[{"n":3,"numeros":1}]},
  {"nombre":"Ana Lucía Mejía","telefono":"809-555-0004","numeros":1,"cobros":[{"n":1,"numeros":1}]},
  {"nombre":"Darío Santos","telefono":"809-555-0002","numeros":0.5,"cobros":[{"n":2,"numeros":0.5}]},
  {"nombre":"Junior Rosario","telefono":"809-555-0003","numeros":0.5,"cobros":[{"n":2,"numeros":0.5}]}]', true);
select lives_ok($$ select public.armar_san(current_setting('t.b')::uuid,
    jsonb_build_array(jsonb_build_object('n',1,'fecha',pg_temp.d(-15)), jsonb_build_object('n',2,'fecha',pg_temp.d(0)), jsonb_build_object('n',3,'fecha',pg_temp.d(14))),
    current_setting('t.gente_b')::jsonb) $$,
  'armar_san acepta mover la primera fecha a otra que ya pasó en un san por migrar');
reset role;
update public.miembros set estado = 'activo', unido = now() where san_id = current_setting('t.b')::uuid and estado = 'invitado';
select pg_temp.como(pg_temp.p(6));
select set_config('t.msj', pg_temp.mensajes()::text, true), set_config('t.not', pg_temp.notificaciones()::text, true),
       set_config('t.huellas', pg_temp.huellas()::text, true);
select is(public.migrar_san(current_setting('t.b')::uuid, 2::smallint),
  '{"hasta": 2, "cuotas": 5, "comisiones": 3, "deben": 0}'::jsonb, 'Hasta la entrega de hoy, sin lista de quién debe: todos al día');
select is(pg_temp.san('t.b') || ' ' || pg_temp.entregadas('t.b'), 'activo/hecha/2 1:true,2:true,3:false', 'El san B queda activo y migrado hasta la 2');
select is(pg_temp.q(format($q$select string_agg(dm.nombre || ':' || g.monto, ',' order by dm.nombre) from public.pagos g
     join public.miembros dm on dm.id = g.de_miembro_id where g.fecha_id = %L and g.tipo = 'cuota'$q$, pg_temp.fid('t.b', 1))),
  'Darío Santos:500,Junior Rosario:500,Marisol Cruz:1000', 'Con medio número la cuota de antes vale la mitad (500)');
select is(pg_temp.q(format($q$select string_agg(f.n || ':' || dm.nombre || ':' || g.monto, ',' order by f.n, dm.nombre) from public.pagos g
     join public.fechas f on f.id = g.fecha_id join public.miembros dm on dm.id = g.de_miembro_id
     where f.san_id = %L and g.tipo = 'ganancia'$q$, current_setting('t.b'))),
  '1:Ana Lucía Mejía:150,2:Darío Santos:75,2:Junior Rosario:75', 'Y la comisión de medio número también es la mitad');
select is(pg_temp.q(format('select count(*) || ''/'' || count(*) filter (where al_dia) from public.estado_cuotas where san_id = %L and n <= 2',
     current_setting('t.b'))), '8/8', 'En el san B todos quedan al día en lo de antes');
select is(pg_temp.mensajes() || '/' || pg_temp.notificaciones(), current_setting('t.msj') || '/' || current_setting('t.not'),
  'Migrar el san B tampoco avisa a nadie');
select is(pg_temp.cambiaron('t.huellas'), '', 'y tampoco toca ninguna tabla fuera de pagos, fechas y sanes');

-- ===== 11. Un san normal sigue igual =====
select set_config('t.n', public.crear_san(jsonb_build_object('nombre','San normal','modalidad','por_numeros','frecuencia','a_medida','cuota',1000,
    'cupo',3,'numeros_por_fecha',1,'mis_numeros',1,'fechas',jsonb_build_array(pg_temp.d(7), pg_temp.d(14), pg_temp.d(21))))::text, true);
select is(pg_temp.san('t.n'), 'formando/-/-', 'Un san creado sin "migrar" no está por migrar');
select throws_ok($$ select public.armar_san(current_setting('t.n')::uuid,
    jsonb_build_array(jsonb_build_object('n',1,'fecha',pg_temp.d(-1)), jsonb_build_object('n',2,'fecha',pg_temp.d(14)), jsonb_build_object('n',3,'fecha',pg_temp.d(21))),
    '[{"nombre":"Marisol Cruz","numeros":1,"yo":true,"cobros":[{"n":1,"numeros":1}]},
      {"nombre":"Persona Uno","numeros":1,"cobros":[{"n":2,"numeros":1}]},
      {"nombre":"Persona Dos","numeros":1,"cobros":[{"n":3,"numeros":1}]}]'::jsonb) $$,
  'P0001', 'La primera fecha ya pasó.', 'armar_san sigue sin aceptar una primera fecha pasada en un san normal');
select throws_ok($$ select public.migrar_san(current_setting('t.n')::uuid, 1::smallint) $$,
  'P0001', 'Este san no se creó para migrar.', 'Ni se puede migrar');
select pg_temp.como(pg_temp.p(3));
select is(pg_temp.err($$ select public.cambiar_orden('b0000000-0000-4000-8000-000000000002', 'sorteo_app') $$), 'ok',
  'Un san normal a mano sí puede pasar a sorteo, como siempre');


-- ===== 12. Borrar sanes migrados como la limpieza de los robots (llave de servicio): ni el CHECK ni las FK estorban =====
select pg_temp.como_servicio();
select lives_ok($$ update public.pagos set revisado_por = null, captura_path = null
    where antes_de_misan and fecha_id in (select id from public.fechas where san_id = current_setting('t.b')::uuid) $$,
  'Soltar quién revisó un pago de antes (como borrar_mi_cuenta) no choca con el CHECK');
select lives_ok($$ update public.cubiertas set pago_id = null where san_id in (current_setting('t.a')::uuid, current_setting('t.b')::uuid) $$,
  'Limpieza: se sueltan las cubiertas');
select lives_ok($$ delete from public.pagos where fecha_id in (select id from public.fechas where san_id in (current_setting('t.a')::uuid, current_setting('t.b')::uuid)) $$,
  'Limpieza: se borran los pagos de los sanes migrados, también los de antes');
select lives_ok($$ delete from public.cobros where fecha_id in (select id from public.fechas where san_id in (current_setting('t.a')::uuid, current_setting('t.b')::uuid)) $$,
  'Limpieza: se borran los cobros');
select lives_ok($$ delete from public.sanes where id in (current_setting('t.a')::uuid, current_setting('t.b')::uuid, current_setting('t.n')::uuid) $$,
  'Limpieza: se borran los sanes (con sus fechas y su gente)');
reset role;
select is(pg_temp.q(format($q$select (select count(*) from public.sanes where id in (%1$L, %2$L)) || '/' || (select count(*) from public.fechas where san_id in (%1$L, %2$L))
     || '/' || (select count(*) from public.miembros where san_id in (%1$L, %2$L))$q$, current_setting('t.a'), current_setting('t.b'))),
  '0/0/0', 'No queda nada de los sanes migrados');
select lives_ok($$ delete from auth.users where id = 'a0000000-0000-4000-8000-000000000006' $$,
  'Y la cuenta de quien los organizaba se borra después, como hacen los robots');

select * from finish();
rollback;
