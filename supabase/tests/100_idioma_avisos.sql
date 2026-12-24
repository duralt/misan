-- 0.45.1 · Avisos, respuestas del chat y correo en el idioma de cada persona. Personas del seed: 1 Yokasta · 2 Darío ·
-- 3 Junior · 4 Ana Lucía · 5 Eddy · 6 Marisol. Celulares +1809555000N. Todo inventado.
begin;
create extension if not exists pgtap with schema extensions;
select plan(56);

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
create function pg_temp.nueva(n int) returns uuid language sql as $$ select ('c0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.tel(n int) returns text language sql as $$ select '1809555000' || n $$;
create function pg_temp.idioma(p uuid, v text) returns void language sql as $$ update public.personas set idioma = v where id = p $$;
-- Lo que manda «WhatsApp» desde el celular de la persona n: lo que contesta el chat.
create function pg_temp.dice(n int, p_texto text) returns jsonb language sql as $$
  select public.wa_recibir(pg_temp.tel(n), p_texto, gen_random_uuid()::text)
$$;
create function pg_temp.comparte(n int) returns jsonb language sql as $$
  select public.wa_numero_compartido(pg_temp.tel(n), null, pg_temp.tel(n), gen_random_uuid()::text)
$$;
-- Pide el código como la persona n y lo manda desde su celular: la pregunta de conexión.
create function pg_temp.pide(n int) returns jsonb language plpgsql as $f$
declare v_cod text;
begin
  perform pg_temp.como(pg_temp.p(n));
  select codigo into v_cod from public.wa_pedir_codigo();
  reset role;
  return pg_temp.dice(n, 'Mi código es ' || v_cod);
end $f$;
-- Un aviso en la cola para la persona n.
create function pg_temp.aviso(n int, p_plantilla text, p_datos jsonb, p_fecha date default null) returns void language sql as $$
  insert into public.mensajes (persona_id, destino, canal, plantilla, datos, fecha)
  values (pg_temp.p(n), pg_temp.tel(n), 'whatsapp', p_plantilla, p_datos, p_fecha)
$$;
create function pg_temp.vaciar() returns void language sql as $$ delete from public.mensajes $$;
create function pg_temp.toma() returns text language sql as $$
  select string_agg(t.idioma || '|' || (t.datos ->> 'fecha'), ', ' order by t.id) from public.wa_tomar_idioma(50) t
$$;
create function pg_temp.meta(p uuid) returns jsonb language sql as $$ select raw_user_meta_data from auth.users where id = p $$;
create function pg_temp.cuenta(n int, p_meta jsonb) returns void language sql as $$
  insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data)
  values ('00000000-0000-0000-0000-000000000000', pg_temp.nueva(n), 'authenticated', 'authenticated', 'nueva' || n || '@misan.test', p_meta)
$$;

insert into public.avisos_config (clave, valor) values ('wa_numero_publico', '18095559999') on conflict (clave) do update set valor = excluded.valor;
update public.avisos_config set valor = '2099-01-01' where clave = 'wa_gratis_hasta';

-- ===== 1. Permisos =====
select is((select count(*)::int from unnest(array['public.wa_tomar(integer)', 'public.wa_tomar_idioma(integer)', 'public.wa_plantilla_idioma(text,text,text)']) f
            where has_function_privilege('avisos_worker', f, 'execute') and has_function_privilege('service_role', f, 'execute')
              and not has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('anon', f, 'execute')), 3,
  'Las funciones del servicio: avisos_worker y service_role, y nadie más');
select is((select count(*)::int from unnest(array['public.wa_fecha_en(date,text)', 'public.wa_idioma(uuid)', 'public.wa_idioma_remitente(text,text)',
                    'public.wa_texto(text,text)', 'public.wa_repartir(integer,boolean)', 'public.copiar_idioma_cuenta()']) f,
                  unnest(array['anon', 'authenticated', 'service_role', 'avisos_worker']) r
            where has_function_privilege(r, f, 'execute')), 0, 'Las piezas internas no las ejecuta nadie de fuera');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
              and p.proname in ('wa_fecha_en', 'wa_idioma', 'wa_idioma_remitente', 'wa_texto', 'wa_repartir', 'wa_tomar', 'wa_tomar_idioma',
                                'wa_plantilla_idioma', 'copiar_idioma_cuenta', 'wa_recibir', 'wa_numero_compartido', 'nueva_persona', 'editar_san', 'encolar_avisos_vispera')
              and (not p.prosecdef or p.proconfig is null or not ('search_path=""' = any (p.proconfig)))), 0,
  'Todas son security definer con search_path vacío');
select is(pg_get_function_result('public.wa_tomar_idioma(integer)'::regprocedure),
  'TABLE(id bigint, destino text, plantilla text, datos jsonb, intentos smallint, idioma text)', 'wa_tomar_idioma: las de wa_tomar más idioma');
select is(pg_get_function_result('public.wa_tomar(integer)'::regprocedure),
  'TABLE(id bigint, destino text, plantilla text, datos jsonb, intentos smallint)', 'wa_tomar no cambia de columnas');

-- ===== 2. La fecha en cada idioma =====
select is(public.wa_fecha_en('2025-12-16', 'en'), 'Tue Dec 16', 'Inglés');
select is(public.wa_fecha_en('2025-12-16', 'fr'), 'mar. 16 déc.', 'Francés');
select is(public.wa_fecha_en('2025-12-16', 'es'), '16 dic', 'Español, como hoy');
select is(public.wa_fecha_en('2027-08-01', 'fr'), 'dim. 1 août', 'Francés, domingo de agosto');

-- ===== 3. Estado de plantilla por idioma =====
select public.wa_plantilla_idioma('recordatorio_pago', 'en', 'APPROVED');
select public.wa_plantilla_idioma('recordatorio_pago', 'fr', 'pending');
select public.wa_plantilla_idioma('te_toca_cobrar', 'es', 'approved');
select is((select valor from public.avisos_config where clave = 'wa_plantilla_recordatorio_pago_en'), 'approved', 'Se guarda el estado en inglés');
select is((select valor from public.avisos_config where clave = 'wa_plantilla_recordatorio_pago_fr'), 'pending', 'y en francés');
select is((select valor from public.avisos_config where clave = 'wa_plantilla_te_toca_cobrar'), 'approved', 'es va donde siempre');
select lives_ok($$ select public.wa_plantilla_idioma('otra', 'en', 'approved'), public.wa_plantilla_idioma('pago_avisado', 'pt', 'approved'),
                          public.wa_plantilla_idioma('pago_avisado', null, 'approved'), public.wa_plantilla_idioma(null, 'en', 'approved'),
                          public.wa_plantilla_idioma('pago_avisado', 'en', '¡no!'), public.wa_plantilla_idioma('pago_avisado', 'en', null) $$,
  'Lo ajeno o raro se ignora sin error');
select is((select count(*)::int from public.avisos_config where clave like 'wa\_plantilla\_%'), 3, 'y no guarda nada');

-- ===== 4. Reparto =====
-- la víspera guarda la fecha real (20 dic 2026: la fecha del 21 es lunes)
select pg_temp.pide(n), pg_temp.dice(n, 'sí') from generate_series(1, 5) n;
select pg_temp.vaciar();
select ok(public.encolar_avisos_vispera('2026-12-20') > 0, 'La víspera encola');
select is((select count(*)::int from public.mensajes where datos ? 'fecha' and fecha is distinct from date '2026-12-21'), 0, 'y cada aviso guarda su fecha');

select pg_temp.vaciar();
select pg_temp.idioma(pg_temp.p(1), 'en'), pg_temp.idioma(pg_temp.p(2), 'fr');
select pg_temp.aviso(n, 'recordatorio_pago', '{"fecha":"21 dic","monto":"RD$1,000","san":"San de prueba"}', '2026-12-21') from generate_series(1, 3) n;
select is(pg_temp.toma(), 'en|Mon Dec 21, es|21 dic, es|21 dic',
  'Aprobada en inglés → en con su fecha; francés sin aprobar → es en español; quien está en español, igual');
select pg_temp.vaciar();
select public.wa_plantilla_idioma('recordatorio_pago', 'fr', 'approved');
select public.wa_plantilla_idioma('recordatorio_pago', 'en', 'rejected');
select pg_temp.aviso(n, 'recordatorio_pago', '{"fecha":"21 dic","monto":"RD$1,000","san":"San de prueba"}', '2026-12-21') from generate_series(1, 2) n;
select is(pg_temp.toma(), 'es|21 dic, fr|lun. 21 déc.', 'Rechazada en inglés → es; aprobada en francés → fr');

select pg_temp.vaciar();
select public.wa_plantilla_idioma('recordatorio_pago', 'en', 'approved');
select pg_temp.aviso(1, 'recordatorio_pago', '{"fecha":"21 dic","monto":"RD$1,000","san":"San de prueba"}');
select results_eq($$ select idioma, datos ->> 'fecha' from public.wa_tomar_idioma(5) $$, $$ values ('es', '21 dic') $$,
  'Lo encolado antes (sin fecha) sale en español sin fallar');

select pg_temp.vaciar();
select public.wa_plantilla_idioma('pago_confirmado', 'en', 'approved');
select pg_temp.aviso(1, 'pago_confirmado', '{"organiza":"Ana L.","monto":"RD$1,000","san":"San de prueba"}');
select results_eq($$ select idioma, datos from public.wa_tomar_idioma(5) $$,
  $$ values ('en', '{"organiza":"Ana L.","monto":"RD$1,000","san":"San de prueba"}'::jsonb) $$, 'Sin fecha en la plantilla: los datos iguales');

select pg_temp.vaciar();
select pg_temp.aviso(1, 'recordatorio_pago', '{"fecha":"21 dic","monto":"RD$1,000","san":"San de prueba"}', '2026-12-21');
select results_eq($$ select destino, datos ->> 'fecha', intentos from public.wa_tomar(5) $$,
  $$ values ('18095550001', '21 dic', 1::smallint) $$, 'wa_tomar sigue igual: siempre en español');
select is_empty($$ select * from public.wa_tomar_idioma(5) $$, 'Lo tomado por una no lo toma la otra');

-- tope diario compartido
select pg_temp.vaciar();
update public.avisos_config set valor = '2' where clave = 'wa_tope_diario';
select pg_temp.aviso(n, 'pago_confirmado', '{"organiza":"Ana L.","monto":"RD$1","san":"San de prueba"}') from generate_series(1, 3) n;
select is((select count(*)::int from public.wa_tomar(1)), 1, 'Tope 2: wa_tomar toma uno');
select is((select count(*)::int from public.wa_tomar_idioma(10)), 1, 'y wa_tomar_idioma solo el que queda');
select is((select count(*)::int from public.mensajes where estado = 'omitido' and error = 'tope_diario'), 1, 'El tercero queda por el tope');
update public.avisos_config set valor = '150' where clave = 'wa_tope_diario';
select pg_temp.vaciar();

-- ===== 5. El chat =====
-- conectadas: 1 (en), 2 (fr), 3, 4, 5 (es)
select is(pg_temp.dice(3, 'stop') ->> 'responder', 'Listo. MiSan ya no te escribe por aquí. Puedes volver a activarlo en la app cuando quieras.',
  'STOP da de baja a alguien en español, con su texto de siempre');
select is(public.wa_destino(pg_temp.p(3)), null, 'y queda de baja');
select is(pg_temp.dice(1, 'Stop.') ->> 'responder', 'Done. MiSan won’t message you here anymore. You can turn this back on in the app anytime.', 'Baja en inglés');
select is(pg_temp.dice(2, 'arrêt') ->> 'responder', 'C’est fait. MiSan ne vous écrit plus ici. Vous pouvez réactiver les messages dans l’appli quand vous voulez.', 'ARRÊT: baja en francés');
select is(public.wa_destino(pg_temp.p(2)), null, 'y queda de baja');
select is(pg_temp.dice(4, 'ARRET') ->> 'accion', 'baja', 'ARRET sin acento también');

select is(pg_temp.pide(1) ->> 'responder',
  'Connect this WhatsApp to the MiSan account of Yokasta Pérez (y•••@misan.test)? Tap the button to share your number and connect. If you don’t see the button, reply YES. If you didn’t get this code in the app, reply NO.',
  'La pregunta en inglés dice YES');
select is(pg_temp.dice(1, 'yes') ->> 'responder', 'Done, Yokasta. From now on, MiSan will notify you here. To stop getting notifications, send STOP.', 'YES conecta');
select is(pg_temp.pide(2) ->> 'responder', 'Connecter ce WhatsApp au compte MiSan de Darío Santos (d•••@misan.test) ? Touchez le bouton pour partager votre numéro et vous connecter. Si vous ne voyez pas le bouton, répondez OUI. Si ce n’est pas vous qui avez demandé ce code dans l’appli, répondez NON.', 'La pregunta en francés dice OUI');
select is(pg_temp.dice(2, 'Oui !') ->> 'responder', 'C’est fait, Darío. Désormais, MiSan vous prévient ici. Pour ne plus recevoir de notifications, écrivez ARRET.', 'OUI conecta');
select pg_temp.dice(2, 'STOP'), pg_temp.pide(2);
select is(pg_temp.dice(2, 'non') ->> 'responder', 'Compris. Rien n’a été connecté.', 'NON cancela');
select is((select count(*)::int from public.wa_codigos where persona_id = pg_temp.p(2)), 0, 'y borra el código');
select pg_temp.idioma(pg_temp.p(6), 'en');
select pg_temp.como(pg_temp.p(6));
select set_config('t.c6', (select codigo from public.wa_pedir_codigo()), true);
reset role;
select is(public.wa_recibir('18095550001', 'código ' || 'ZZZZZZ', 'malo-1') ->> 'responder',
  'That code is not valid or has expired. Open MiSan and get a new one.', 'Código malo de alguien conectado: en su idioma');
select is(public.wa_recibir('18095557777', 'Mi código es ZZZZZZ', 'malo-2') ->> 'responder',
  'Ese código no sirve o ya venció. Entra a MiSan y pide uno nuevo.', 'Sin saber quién es: español');
select is(public.wa_recibir('18095550002', 'Mi código es ' || current_setting('t.c6'), 'malo-3') ->> 'responder',
  'That code is not valid or has expired. Open MiSan and get a new one.', 'Código vigente desde otro celular: en el idioma de la dueña del código');

-- validar y botón
select is(pg_temp.dice(1, 'please validate') ->> 'responder', 'Your mobile number is already verified.', 'VALIDATE');
select is(pg_temp.comparte(1) ->> 'responder', 'Verified. Your mobile number ending in 0001 is now confirmed on MiSan.', 'Compartir el número, en inglés');
select pg_temp.pide(2), pg_temp.dice(2, 'oui');
select is(pg_temp.dice(2, 'Valider') ->> 'responder', 'Votre portable est déjà validé.', 'VALIDER');
select pg_temp.dice(2, 'STOP'), pg_temp.pide(2);
select is(pg_temp.comparte(2) ->> 'responder', 'C’est fait, Darío. Désormais, MiSan vous prévient ici et votre portable se terminant par 0002 est validé. Pour ne plus recevoir de notifications, écrivez ARRET.', 'Botón con conexión pendiente, en francés');
select is(pg_temp.dice(5, 'validar') ->> 'responder', 'Tu celular ya está validado.', 'En español, igual que antes');
select is(public.wa_texto('numero_distinto', 'es'),
  'Este WhatsApp es de otro número que el de tu Perfil. Corrígelo en Perfil → Celular y escribe VALIDAR.', 'Texto en español intacto');
select ok(public.wa_texto('numero_distinto', 'en') like '%send VALIDATE.' and public.wa_texto('numero_distinto', 'fr') like '%VALIDER.', 'en dice VALIDATE y fr VALIDER');
select is((select count(*)::int from unnest(array['codigo_invalido', 'baja', 'cancelado', 'esta_cuenta', 'conectar', 'listo', 'para_dejar', 'y_validado',
                      'ojo_otro_numero', 'ya_validado', 'pedir_numero', 'numero_validado', 'numero_distinto']) k
            where public.wa_texto(k, 'es') is null or public.wa_texto(k, 'en') is null or public.wa_texto(k, 'fr') is null
               or public.wa_texto(k, 'en') = public.wa_texto(k, 'es') or public.wa_texto(k, 'fr') = public.wa_texto(k, 'es')
               or public.wa_texto(k, 'fr') ~ ' [?!:;]'), 0, 'Todos los textos están en los tres idiomas; el francés con espacio duro');

-- ===== 6. Idioma de la cuenta =====
select pg_temp.idioma(pg_temp.p(1), 'es');
update auth.users set raw_user_meta_data = '{"nombre":"Yokasta","idioma":"basura","otra":{"a":1}}' where id = pg_temp.p(1);
select pg_temp.como(pg_temp.p(1));
select lives_ok($$ select public.poner_idioma('fr') $$, 'poner_idioma sigue funcionando con basura en el metadato');
reset role;
select is(pg_temp.meta(pg_temp.p(1)), '{"nombre":"Yokasta","idioma":"fr","otra":{"a":1}}'::jsonb, 'Se copia sin tocar las otras claves');
select pg_temp.como(pg_temp.p(1));
select public.poner_idioma('es');
reset role;
select is(pg_temp.meta(pg_temp.p(1)) ->> 'idioma', 'es', 'y al volver al español');

select lives_ok($$ select pg_temp.cuenta(1, '{"idioma":"fr","nombre":"Nueva"}') $$, 'Cuenta nueva con metadato fr');
select is((select idioma from public.personas where id = pg_temp.nueva(1)), 'fr', 'nace en francés');
select lives_ok($$ select pg_temp.cuenta(2, '{"idioma":"en"}'), pg_temp.cuenta(3, '{"idioma":"es"}'), pg_temp.cuenta(4, '{"idioma":"EN-us"}'),
                          pg_temp.cuenta(5, '{"idioma":{"x":[1]}}'), pg_temp.cuenta(6, '{"idioma":7}'), pg_temp.cuenta(7, null),
                          pg_temp.cuenta(8, '[1,2]'), pg_temp.cuenta(9, '{"idioma":null}') $$, 'Con cualquier valor la cuenta se crea');
select is((select string_agg(idioma, ',' order by id) from public.personas where id::text like 'c0000000-%'),
  'fr,en,es,es,es,es,es,es,es', 'Solo es, en y fr valen; lo demás es español');

-- ===== 7. a_medida =====
select ok(pg_get_functiondef('public.editar_san(uuid,jsonb)'::regprocedure) like '%when n.frecuencia = ''a_medida'' then ''en fechas a la medida''%',
  'El aviso de cambios dice «en fechas a la medida», no el código');

select * from finish();
rollback;
