-- 0.44.0 · San en dólares. Personas del seed: 1 Yokasta · 2 Darío · 3 Junior · 4 Ana Lucía · 5 Eddy · 6 Marisol. Todo inventado.
begin;
create extension if not exists pgtap with schema extensions;
select plan(110);

create function pg_temp.como(p uuid) returns void language plpgsql as $f$
begin
  if p is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
  else
    perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', 'aal2')::text, true);
    perform set_config('role', 'authenticated', true);
  end if;
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.san(k text) returns uuid language sql as $$ select current_setting('t.' || k)::uuid $$;
create function pg_temp.q(p text) returns text language plpgsql security definer as $f$
declare r text;
begin execute p into r; return r; end $f$;
create function pg_temp.moneda(k text) returns text language sql security definer as $$ select moneda from public.sanes where id = pg_temp.san(k) $$;
create function pg_temp.clave(k text) returns text language sql security definer as $$ select clave from public.sanes where id = pg_temp.san(k) $$;
create function pg_temp.fecha(k text, f int) returns uuid language sql security definer as $$ select id from public.fechas where san_id = pg_temp.san(k) and n = f $$;
create function pg_temp.avisos(n int, t text) returns text language sql security definer as $$
  select string_agg(texto, ' | ' order by texto) from public.notificaciones where persona_id = pg_temp.p(n) and tipo = t $$;
create function pg_temp.borrar_avisos() returns void language sql security definer as $$ delete from public.notificaciones $$;
-- la app de quien llama: su versión, o nulo si es una app que no manda la cabecera
create function pg_temp.app(v text) returns void language sql as $$
  select set_config('request.headers', (jsonb_build_object('accept', '*/*') || case when v is null then '{}'::jsonb else jsonb_build_object('x-misan-app', v) end)::text, true) $$;
create function pg_temp.datos(k text, p_extra jsonb) returns jsonb language sql as $$
  select jsonb_build_object('nombre', k, 'modalidad', 'igual', 'frecuencia', 'semanal', 'dias', jsonb_build_array(1), 'cuota', 1500, 'cupo', 3,
                            'primer_pago', '2027-06-07', 'entran_solos', true) || p_extra $$;
create function pg_temp.crear(k text, p_extra jsonb) returns void language plpgsql as $f$
begin
  perform pg_temp.como(pg_temp.p(6));
  perform set_config('t.' || k, public.crear_san(pg_temp.datos(k, p_extra))::text, true);
end $f$;
create function pg_temp.entra(n int, k text) returns void language plpgsql as $f$
declare c text := pg_temp.clave(k);
begin
  perform pg_temp.como(pg_temp.p(n));
  perform public.unirse_con_clave(c, 1);
end $f$;

insert into public.topes_personas (persona_id, tipo, limite) values (pg_temp.p(6), 'sanes', 100), (pg_temp.p(6), 'personas', 1000);
select pg_temp.app('0.44.0');

-- =====================================================================
-- A. Cómo se escribe el dinero
-- =====================================================================
select is(public.dinero(n, m), t, 'dinero: ' || t) from (values
  (1500::numeric, 'DOP', 'RD$1,500'), (1500, 'USD', 'US$1,500'), (0, 'DOP', 'RD$0'), (0, 'USD', 'US$0'), (50, 'USD', 'US$50'),
  (1234567, 'DOP', 'RD$1,234,567'), (1234567, 'USD', 'US$1,234,567'), (999.5, 'USD', 'US$1,000'), (999.4, 'DOP', 'RD$999')) v(n, m, t);
select is(public.dinero(1500::integer, 'USD'), 'US$1,500', 'dinero también con un entero');
select hasnt_function('public', 'rd', 'public.rd ya no existe');
select is((select string_agg(proname, ', ' order by proname) from pg_proc where pronamespace = 'public'::regnamespace and proname <> 'dinero'
            and (prosrc ~ '\mrd\(' or strpos(prosrc, 'RD$') > 0 or strpos(prosrc, 'US$') > 0)), null, 'Ninguna función escribe el símbolo por su cuenta');
select is((select string_agg(proname, ', ' order by proname) from pg_proc where pronamespace = 'public'::regnamespace
            and prosrc ~ 'dinero\([^;]*''(DOP|USD)''\)' and proname <> 'dinero'), null, 'Ninguna función da la moneda por supuesta');

-- =====================================================================
-- B. La columna y crear
-- =====================================================================
reset role;
select is((select count(*)::int from public.sanes where moneda <> 'DOP'), 0, 'Los sanes de antes quedan en pesos');
select col_not_null('public', 'sanes', 'moneda', 'La moneda no puede faltar');
select throws_ok($$ update public.sanes set moneda = 'EUR' $$, '23514', null, 'La tabla solo admite pesos o dólares');
select col_default_is('public', 'plantillas', 'moneda', 'DOP', 'Las plantillas también la guardan');
select pg_temp.crear('Pesos', '{}');
select is(pg_temp.moneda('Pesos'), 'DOP', 'Sin decir la moneda, pesos (las apps de antes)');
select pg_temp.crear('Dicho', '{"moneda":"DOP"}');
select is(pg_temp.moneda('Dicho'), 'DOP', 'Diciendo pesos, pesos');
select pg_temp.crear('Usd', '{"moneda":"USD"}');
select is(pg_temp.moneda('Usd'), 'USD', 'En dólares');
select is((select moneda from public.sanes where id = pg_temp.san('Usd')), 'USD', 'La app lee sanes.moneda directo');
select throws_ok(format($$ select public.crear_san(pg_temp.datos('x', '{"moneda":%s}')) $$, m), 'P0001', 'Esa moneda no está disponible.', 'No se crea con ' || m)
  from unnest(array['"EUR"', '"usd"', '""', '5']) m;

-- =====================================================================
-- C. Editar la moneda
-- =====================================================================
select pg_temp.crear('Familia', '{"cuota":100,"cupo":4}');
select pg_temp.entra(2, 'Familia');
select pg_temp.como(pg_temp.p(6));
select pg_temp.borrar_avisos();
select is(public.editar_san(pg_temp.san('Familia'), '{"moneda":"USD"}'), '{"avisados":1}'::jsonb, 'Pasa a dólares y avisa');
select is(pg_temp.moneda('Familia'), 'USD', 'Queda en dólares');
select is(pg_temp.avisos(2, 'san_cambiado'),
  'Marisol C. cambió Familia: ahora es en dólares; la cuota pasó de RD$100 a US$100. Si no estás de acuerdo, puedes salir del san.', 'El aviso a dólares');
select pg_temp.borrar_avisos();
select is(public.editar_san(pg_temp.san('Familia'), '{"moneda":"USD"}'), '{"avisados":0}'::jsonb, 'La misma moneda no avisa');
select public.editar_san(pg_temp.san('Familia'), '{"cuota":1200}');
select is(pg_temp.avisos(2, 'san_cambiado'), 'Marisol C. cambió Familia: la cuota pasó de US$100 a US$1,200. Si no estás de acuerdo, puedes salir del san.',
  'Solo la cuota, en la moneda del san');
select pg_temp.borrar_avisos();
select public.cambiar_san(pg_temp.san('Familia'), null, 1300);
select is(pg_temp.avisos(2, 'cuota_cambiada'), 'Marisol C. cambió la cuota de Familia a US$1,300', 'cambiar_san también');
select public.editar_san(pg_temp.san('Familia'), '{"moneda":"DOP","cuota":5000}');
select is(pg_temp.avisos(2, 'san_cambiado'),
  'Marisol C. cambió Familia: ahora es en pesos; la cuota pasó de US$1,300 a RD$5,000. Si no estás de acuerdo, puedes salir del san.', 'El aviso a pesos');
select throws_ok($$ select public.editar_san(pg_temp.san('Familia'), '{"moneda":"EUR"}') $$, 'P0001', 'Esa moneda no está disponible.', 'Otra moneda no');
select throws_ok($$ select public.editar_san(pg_temp.san('Familia'), '{"moneda":null}') $$, 'P0001', 'Esa moneda no está disponible.', 'Ni ninguna');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.editar_san(pg_temp.san('Familia'), '{"moneda":"USD"}') $$, 'P0001', 'Solo quien organiza cambia el san', 'Un miembro no');
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.editar_san('b0000000-0000-4000-8000-000000000002', '{"moneda":"USD"}') $$, 'P0001',
  'Ya se repartieron las fechas: solo puedes cambiar el nombre.', 'Con las fechas repartidas no');
select pg_temp.como(pg_temp.p(1));
select throws_ok($$ select public.editar_san('b0000000-0000-4000-8000-000000000001', '{"moneda":"USD"}') $$, 'P0001', 'El san ya empezó.', 'En marcha tampoco');

-- =====================================================================
-- D. Un san en dólares andando: Marisol organiza; Darío y Eddy. Cada quien paga US$1,500
-- =====================================================================
select pg_temp.entra(2, 'Usd');
select pg_temp.entra(5, 'Usd');
select pg_temp.como(pg_temp.p(6));
select is((public.sortear_reparto(pg_temp.san('Usd')) ->> 'ok')::boolean, true, 'Se sortea');
select lives_ok($$ select public.activar_san(pg_temp.san('Usd')) $$, 'Y empieza');
reset role;
-- quién cobra en la primera fecha, y dos que le pagan
select set_config('t.cobra', (select m.persona_id::text from public.cobros c join public.miembros m on m.id = c.miembro_id where c.fecha_id = pg_temp.fecha('Usd', 1)), true);
select set_config('t.paga', (select min(persona_id::text) from public.miembros where san_id = pg_temp.san('Usd') and persona_id::text <> current_setting('t.cobra')), true);
select set_config('t.otra', (select max(persona_id::text) from public.miembros where san_id = pg_temp.san('Usd') and persona_id::text <> current_setting('t.cobra')), true);
create function pg_temp.m(k text) returns uuid language sql security definer as $$
  select id from public.miembros where san_id = pg_temp.san('Usd') and persona_id = current_setting('t.' || k)::uuid $$;
create function pg_temp.aviso_a(k text, t text) returns text language sql security definer as $$
  select string_agg(texto, ' | ' order by texto) from public.notificaciones where persona_id = current_setting('t.' || k)::uuid and tipo = t $$;
insert into public.avisos_config (clave, valor) values ('wa_numero_publico', '+1 (809) 555-9999') on conflict (clave) do update set valor = excluded.valor;
update public.avisos_config set valor = '2099-01-01' where clave = 'wa_gratis_hasta';
update public.personas_privado set wa_permiso_en = now(), telefono_validado_en = coalesce(telefono_validado_en, now());
insert into public.ajustes_avisos (persona_id, canales) select id, '{notificacion,whatsapp}' from public.personas
  on conflict (persona_id) do update set canales = excluded.canales;
delete from public.mensajes;
select ok(public.encolar_avisos_vispera('2027-06-06') > 0, 'La víspera encola');
select is((select string_agg(distinct plantilla || ' ' || (datos ->> 'monto'), ', ' order by plantilla || ' ' || (datos ->> 'monto')) from public.mensajes
            where san_id = pg_temp.san('Usd')), 'recordatorio_pago US$1,500, te_toca_cobrar US$3,000', 'WhatsApp de la víspera en dólares');
update public.fechas set fecha = public.hoy_rd() - 5 where id = pg_temp.fecha('Usd', 1);
delete from public.mensajes;
select pg_temp.borrar_avisos();

select pg_temp.como(current_setting('t.cobra')::uuid);
select is(public.recordar_pago(pg_temp.fecha('Usd', 1), pg_temp.m('paga')), 'aviso', 'Quien cobra le recuerda');
select matches(pg_temp.aviso_a('paga', 'recordatorio'), 'te recuerda tu cuota de US\$1,500 ·', 'El recordatorio dice US$');
select pg_temp.como(current_setting('t.paga')::uuid);
select throws_ok($$ select public.enviar_pago(pg_temp.fecha('Usd', 1), pg_temp.m('cobra'), 2000) $$, 'P0001',
  'El monto pasa lo que te falta por pagar (US$1,500)', 'El error de pasarse, en dólares');
select throws_like($$ select public.enviar_pago(pg_temp.fecha('Usd', 1), pg_temp.m('cobra'), 100) $$, 'El monto no cuadra: a % le tocan US$1,500 de tu parte.', 'Y el de no cuadrar');
select lives_ok($$ select public.enviar_pago(pg_temp.fecha('Usd', 1), pg_temp.m('cobra'), 1500) $$, 'Paga');
select matches(pg_temp.aviso_a('cobra', 'pago_enviado'), 'te envió US\$1,500 ·', 'El aviso del pago dice US$');
select pg_temp.como(current_setting('t.cobra')::uuid);
select lives_ok($$ select public.revisar_pago((select id from public.pagos where fecha_id = pg_temp.fecha('Usd', 1) and estado = 'enviado'), 'confirmado') $$, 'Lo confirman');
select matches(pg_temp.aviso_a('paga', 'pago_revisado'), 'confirmó tu pago de US\$1,500 ·', 'El aviso de confirmado dice US$');
select ok(pg_temp.q($$ select count(*) from public.mensajes where plantilla like 'pago\_%' $$)::int >= 2, 'También salió por WhatsApp');
select is(pg_temp.q($$ select string_agg(distinct datos ->> 'monto', ', ') from public.mensajes where plantilla like 'pago\_%' $$), 'US$1,500', 'y en dólares');
select is(pg_temp.q($$ select count(*) from public.notificaciones where texto like '%RD$%' $$), '0', 'Ningún aviso de este san dice RD$');

-- «no da pesos enteros» nombra la moneda del san
reset role;
select is(public.moneda_palabra('DOP') || '/' || public.moneda_palabra('USD'), 'pesos/dólares', 'La palabra de cada moneda');
select pg_temp.crear('Medios', '{"moneda":"USD","medios":true,"cuota":50,"cupo":2,"modalidad":"por_numeros","numeros_por_fecha":1}');
select pg_temp.entra(2, 'Medios');
reset role;
update public.sanes set cuota = 51 where id = pg_temp.san('Medios');
select pg_temp.como(pg_temp.p(2));
select throws_ok($$ select public.pedir_division(pg_temp.san('Medios'), 'Ana', '809-555-0004', 0.5) $$, 'P0001', 'La mitad de la cuota no da dólares enteros', 'La mitad, en dólares');
reset role;
update public.sanes set cuota = 50 where id = pg_temp.san('Medios');

-- =====================================================================
-- E. Las lecturas devuelven la moneda
-- =====================================================================
select pg_temp.como(null);
select is((select moneda from public.ver_invitacion(pg_temp.clave('Familia'))), 'DOP', 'ver_invitacion: pesos');
select is((select moneda from public.ver_invitacion(pg_temp.clave('Medios'))), 'USD', 'ver_invitacion: dólares, sin sesión');
select is((select row(estado, moneda)::text from public.ver_invitacion(pg_temp.clave('Usd'))), '(activo,)', 'De un san que ya empezó no se dice, como lo demás');
select pg_temp.como(pg_temp.p(2));
select set_config('t.div', public.pedir_division(pg_temp.san('Medios'), 'Ana', '809-555-0004', 0.5)::text, true);
select set_config('t.divclave', (select clave from public.mis_divisiones(pg_temp.san('Medios'))), true);
select is((select moneda from public.mis_divisiones(pg_temp.san('Medios'))), 'USD', 'mis_divisiones: a quien divide');
select pg_temp.como(pg_temp.p(4));
select is((select moneda || ' ' || mi_papel from public.mis_divisiones()), 'USD me_invitan', 'mis_divisiones: a quien invitan');
select is((select moneda || ' ' || cuota_b from public.ver_division(current_setting('t.divclave'))), 'USD 25', 'ver_division');
reset role;
select is((select moneda from public.divisiones_vista(null, current_setting('t.div')::uuid)), 'USD', 'divisiones_vista');
insert into public.administradores (persona_id) values (pg_temp.p(1)) on conflict do nothing;
insert into public.admin_accesos (persona_id, rol) values (pg_temp.p(1), 'dueno') on conflict (persona_id) do update set rol = excluded.rol;
select pg_temp.como(pg_temp.p(1));
select is((select string_agg(f ->> 'moneda', ',') from jsonb_array_elements(public.admin_sanes('Medios') -> 'filas') f), 'USD', 'admin_sanes');
select is(public.admin_san(pg_temp.san('Medios')) ->> 'moneda', 'USD', 'admin_san');
select is(public.admin_san('b0000000-0000-4000-8000-000000000001') ->> 'moneda', 'DOP', 'admin_san de uno en pesos');

-- =====================================================================
-- F. Quien todavía no es del san, con una app que no se identifica
-- =====================================================================
select set_config('t.no', 'Actualiza MiSan: este san es en dólares y esta versión no los muestra bien.', true);
select set_config('t.no_mio', 'Actualiza MiSan: estás en un san en dólares y esta versión no los muestra bien.', true);
select set_config('t.cfam', pg_temp.clave('Familia'), true), set_config('t.cusd', pg_temp.clave('Usd'), true);
select pg_temp.crear('Abierto', '{"moneda":"USD"}');
select set_config('t.cab', pg_temp.clave('Abierto'), true);
select pg_temp.app(null);
select pg_temp.como(null);
select throws_ok($$ select * from public.ver_invitacion(current_setting('t.cab')) $$, 'P0001', current_setting('t.no'), 'ver_invitacion sin la cabecera');
select throws_ok($$ select nombre from public.ver_invitacion(current_setting('t.cab')) $$, 'P0001', current_setting('t.no'), 'aunque no pida la moneda');
select throws_ok($$ select nombre from public.ver_invitacion(current_setting('t.cusd')) $$, 'P0001', current_setting('t.no'), 'y también si ya empezó');
select is((select cuota from public.ver_invitacion(current_setting('t.cfam'))), 5000, 'Una invitación en pesos se ve igual');
select pg_temp.como(pg_temp.p(3));
select throws_ok($$ select public.unirse_con_clave(current_setting('t.cab')) $$, 'P0001', current_setting('t.no'), 'unirse_con_clave sin la cabecera');
select lives_ok($$ select public.unirse_con_clave(current_setting('t.cfam')) $$, 'A uno en pesos entra');
select throws_ok($$ select * from public.ver_division(current_setting('t.divclave')) $$, 'P0001', current_setting('t.no'), 'ver_division sin la cabecera');

-- =====================================================================
-- G. antes_de_peticion
-- =====================================================================
-- una petición de la persona n (nulo = sin sesión) con esas cabeceras tal cual
create function pg_temp.pide(n int, cab text) returns text language plpgsql as $f$
begin
  perform set_config('request.headers', cab, true);
  perform pg_temp.como(pg_temp.p(n));
  perform public.antes_de_peticion();
  return 'pasa';
exception when others then return sqlstate || ' ' || sqlerrm;
end $f$;
select set_config('t.falla', 'P0001 ' || current_setting('t.no_mio'), true);
select is(pg_temp.pide(2, '{"accept":"*/*"}'), current_setting('t.falla'), 'Sin la cabecera y aceptado en uno en dólares: no pasa');
select is(pg_temp.pide(6, '{"accept":"*/*"}'), current_setting('t.falla'), 'Quien lo organiza, tampoco');
select is(pg_temp.pide(2, '{"x-misan-app":"  "}'), current_setting('t.falla'), 'Una cabecera en blanco es no traerla');
select is(pg_temp.pide(2, format('{"x-misan-app":"%s"}', v)), 'pasa', 'Con la cabecera pasa: ' || v) from unnest(array['0.44.0', 'panel', 'encuesta', 'robots']) v;
select is(pg_temp.pide(3, '{"accept":"*/*"}'), 'pasa', 'Sin la cabecera y sin ningún san en dólares: pasa');
select is(pg_temp.pide(2, h), 'pasa', 'Cabeceras que no se pueden leer: pasa «' || h || '»') from unnest(array['', 'esto no es json', '{"a":', '[]', '"x"', 'null']) h;
select is(pg_temp.pide(null, '{"accept":"*/*"}'), 'pasa', 'Sin sesión: pasa');
select is(pg_temp.pide(4, '{"accept":"*/*"}'), current_setting('t.falla'), 'A quien invitan a dividir un número en dólares: no pasa');
select pg_temp.app('0.44.0');
select pg_temp.como(pg_temp.p(4));
select public.responder_division_persona(current_setting('t.div')::uuid, false);
select is(pg_temp.pide(4, '{"accept":"*/*"}'), 'pasa', 'Si dijo que no, pasa');
-- invitada, rechazada, y quien salió
select pg_temp.app('0.44.0');
select pg_temp.como(pg_temp.p(6));
select set_config('t.inv', public.invitar(pg_temp.san('Abierto'), 'Ana', '809-555-0004', 1)::text, true);
select is(pg_temp.pide(4, '{"accept":"*/*"}'), current_setting('t.falla'), 'Invitada a uno en dólares: no pasa');
select pg_temp.app('0.44.0');
select pg_temp.como(pg_temp.p(4));
select public.responder_invitacion(current_setting('t.inv')::uuid, false);
select is(pg_temp.pide(4, '{"accept":"*/*"}'), 'pasa', 'Si dijo «No voy», pasa');
select pg_temp.app('0.44.0');
select pg_temp.entra(1, 'Abierto');
select is(pg_temp.pide(1, '{"accept":"*/*"}'), current_setting('t.falla'), 'Yokasta entró: no pasa');
select pg_temp.app('0.44.0');
select pg_temp.como(pg_temp.p(1));
select public.salir_del_san(pg_temp.san('Abierto'));
select is(pg_temp.pide(1, '{"accept":"*/*"}'), 'pasa', 'Salió: pasa');
reset role;
insert into public.miembros (san_id, persona_id, nombre, numeros, estado) values (pg_temp.san('Abierto'), pg_temp.p(1), 'Yokasta', 1, 'salio');
select is(pg_temp.pide(1, '{"accept":"*/*"}'), 'pasa', 'Y con la fila marcada «salió», también');
-- el servicio (llave de servicio: sin persona) y una sesión ilegible
select set_config('request.headers', '{"accept":"*/*"}', true), set_config('request.jwt.claims', '{"role":"service_role"}', true), set_config('role', 'service_role', true);
select lives_ok($$ select public.antes_de_peticion() $$, 'Con la llave de servicio pasa');
select set_config('request.jwt.claims', 'roto', true);
select lives_ok($$ select public.antes_de_peticion() $$, 'Si el propio cálculo falla, deja pasar');
reset role;
select is((select string_agg(r, ',' order by r) from unnest(array['anon', 'authenticated', 'service_role']) r where has_function_privilege(r, 'public.antes_de_peticion()', 'execute')),
  'anon,authenticated,service_role', 'La ejecutan todos los roles de la API');
select ok(not exists (select 1 from pg_roles where rolname = 'authenticator') or exists (select 1 from pg_db_role_setting d join pg_roles r on r.oid = d.setrole
  where r.rolname = 'authenticator' and 'pgrst.db_pre_request=public.antes_de_peticion' = any (d.setconfig)), 'PostgREST la tiene puesta');

-- =====================================================================
-- H. Permisos
-- =====================================================================
select is(has_function_privilege(r, f, 'execute'), false, f || ' es interna para ' || r)
  from unnest(array['anon', 'authenticated']) r, unnest(array['public.cliente_declarado()', 'public.app_al_dia(text)', 'public.san_moneda(uuid)', 'public.divisiones_vista(uuid, uuid)']) f;
select is(has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute'), true, 'Mismos permisos: ' || f)
  from unnest(array['public.mis_divisiones(uuid)', 'public.ver_division(text)', 'public.crear_san(jsonb)', 'public.editar_san(uuid, jsonb)']) f;
select is(has_function_privilege('anon', 'public.ver_invitacion(text)', 'execute') and has_function_privilege('authenticated', 'public.ver_invitacion(text)', 'execute'), true, 'ver_invitacion sigue abierta');

select * from finish();
rollback;
