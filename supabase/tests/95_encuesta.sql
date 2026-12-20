-- Encuesta pública: encuesta_guardar, encuesta_dejar_correo y admin_encuesta. Todo inventado.
-- Personas del seed: 1 Yokasta (dueña, se le da el acceso aquí) · 6 Marisol (cuenta normal).
begin;
create extension if not exists pgtap with schema extensions;
select plan(68);

create function pg_temp.como(p uuid, aal text default 'aal2') returns void language plpgsql as $f$
begin
  if p is null then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('role', 'anon', true);
  else
    perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated', 'aal', aal)::text, true);
    perform set_config('role', 'authenticated', true);
  end if;
end $f$;
create function pg_temp.p(n int) returns uuid language sql as $$ select ('a0000000-0000-4000-8000-00000000000' || n)::uuid $$;
create function pg_temp.e(n int) returns uuid language sql as $$ select ('e9500000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.desde(ip text) returns void language sql as $$ select set_config('request.headers', json_build_object('x-misan-ip', ip)::text, true) $$;
create function pg_temp.err(p text) returns text language plpgsql as $f$
begin execute p; return 'ok'; exception when others then return sqlerrm; end $f$;

insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
                        created_at, updated_at, confirmation_token, recovery_token, email_change_token_new, email_change)
values ('00000000-0000-0000-0000-000000000000', pg_temp.p(7), 'authenticated', 'authenticated', 'encuestada@ejemplo.org', extensions.crypt('misan1234', extensions.gen_salt('bf')),
        now(), '{"provider":"email","providers":["email"]}', '{"nombre":"Lucía","apellido":"Ejemplo"}'::jsonb, now(), now(), '', '', '', '');
insert into public.admin_accesos (persona_id, rol, puesto_por) values (pg_temp.p(1), 'dueno', pg_temp.p(1));
delete from public.encuesta_respuestas;

-- ===== 1. Permisos =====
select is(has_table_privilege('anon', 'public.encuesta_respuestas', 'select'), false, 'anon no lee la tabla');
select is(has_table_privilege('authenticated', 'public.encuesta_respuestas', 'insert'), false, 'authenticated no escribe en la tabla');
select is(has_function_privilege('anon', 'public.encuesta_guardar(uuid,jsonb,integer,text,boolean,text)', 'execute'), true, 'anon ejecuta encuesta_guardar');
select is(has_function_privilege('anon', 'public.encuesta_dejar_correo(uuid,boolean)', 'execute'), false, 'anon no ejecuta encuesta_dejar_correo');
select is(has_function_privilege('anon', 'public.admin_encuesta(boolean,boolean,text,boolean)', 'execute'), false, 'anon no ejecuta admin_encuesta');
select is(has_function_privilege('authenticated', 'public.admin_encuesta(boolean,boolean,text,boolean)', 'execute'), true, 'authenticated ejecuta admin_encuesta');

-- ===== 2. Guardar válido, parcial y actualización =====
select pg_temp.desde('203.0.113.50');
select pg_temp.como(null);
select is(public.encuesta_guardar(pg_temp.e(1), '{"p1":"a"}'::jsonb, null, null, false, 'whatsapp'), '{"ok":true}'::jsonb, 'anon guarda la primera respuesta');
select throws_ok($$ select count(*) from public.encuesta_respuestas $$, '42501', null, 'anon no puede leer la tabla');
reset role;
select is((select count(*)::int from public.encuesta_respuestas where id = pg_temp.e(1)), 1, 'Se creó la fila');
select pg_temp.como(null);
select is(public.encuesta_guardar(pg_temp.e(1), '{"p1":"a","p2":"b","p9":["x","y_z","3+"]}'::jsonb, 125, '  hola  ', false, 'whatsapp'), '{"ok":true}'::jsonb, 'Segundo guardado con el mismo id');
reset role;
select is((select count(*)::int from public.encuesta_respuestas), 1, 'No duplica la fila');
select is((select concat_ws('|', respuestas::text, precio_mostrado, nota, terminada::text, origen) from public.encuesta_respuestas), '{"p1": "a", "p2": "b", "p9": ["x", "y_z", "3+"]}|125|hola|false|whatsapp', 'La fila quedó actualizada (nota recortada)');

-- ===== 3. Validaciones =====
select pg_temp.como(null);
select is(pg_temp.err($$ select public.encuesta_guardar(null, '{}'::jsonb, null, null, false, null) $$), 'ENCUESTA_ID', 'id nulo');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '[]'::jsonb, null, null, false, null) $$), 'ENCUESTA_RESPUESTAS', 'respuestas no es objeto');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{"p13":"a"}'::jsonb, null, null, false, null) $$), 'ENCUESTA_CLAVE', 'clave p13');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{"x":"a"}'::jsonb, null, null, false, null) $$), 'ENCUESTA_CLAVE', 'clave desconocida');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{"p1":"A B"}'::jsonb, null, null, false, null) $$), 'ENCUESTA_VALOR', 'valor con mayúscula y espacio');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{"p1":5}'::jsonb, null, null, false, null) $$), 'ENCUESTA_VALOR', 'valor numérico');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{"p1":[]}'::jsonb, null, null, false, null) $$), 'ENCUESTA_VALOR', 'arreglo vacío');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{"p1":["a","b","c","d","e","f","g"]}'::jsonb, null, null, false, null) $$), 'ENCUESTA_VALOR', 'arreglo de 7');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{"p1":[1]}'::jsonb, null, null, false, null) $$), 'ENCUESTA_VALOR', 'elemento no texto');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{"p1":"aaaaaaaaaaaaaaaaaaaaa"}'::jsonb, null, null, false, null) $$), 'ENCUESTA_VALOR', 'valor de 21 letras');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{}'::jsonb, 100, null, false, null) $$), 'ENCUESTA_PRECIO', 'precio 100');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{}'::jsonb, 150, null, false, null) $$), 'ok', 'precio 150 sí');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{}'::jsonb, null, repeat('n', 501), false, null) $$), 'ENCUESTA_NOTA_LARGA', 'nota de 501 se rechaza');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(2), '{}'::jsonb, 99, repeat('n', 500), false, 'mal origen!') $$), 'ok', 'nota de 500 y precio 99 sí; origen malo no falla');
reset role;
select is((select concat_ws('|', origen is null, char_length(nota)) from public.encuesta_respuestas where id = pg_temp.e(2)), 't|500', 'Origen inválido queda nulo');
select is((select count(*)::int from public.encuesta_respuestas), 2, 'Las que fallaron no dejaron fila');

-- ===== 4. terminada no retrocede; huella ajena =====
select pg_temp.como(null);
select public.encuesta_guardar(pg_temp.e(1), '{"p1":"a"}'::jsonb, 125, null, true, 'whatsapp');
select public.encuesta_guardar(pg_temp.e(1), '{"p1":"a"}'::jsonb, 125, null, false, 'whatsapp');
reset role;
select is((select terminada from public.encuesta_respuestas where id = pg_temp.e(1)), true, 'terminada no vuelve a false');
select pg_temp.desde('203.0.113.99');
select pg_temp.como(null);
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(1), '{"p1":"z"}'::jsonb, null, null, false, null) $$), 'ok', 'Otra huella con el mismo id actualiza (no falla)');
reset role;
select is((select respuestas ->> 'p1' from public.encuesta_respuestas where id = pg_temp.e(1)), 'z', 'La fila quedó actualizada');
select is((select count(*)::int from public.encuesta_respuestas where id = pg_temp.e(1)) || '|' || (select huella = public.huella_del_visitante() from public.encuesta_respuestas where id = pg_temp.e(1))::text, '1|false', 'No duplica y la huella guardada sigue siendo la de la creación');

-- ===== 5. Dejar correo =====
select pg_temp.como(null);
select throws_ok($$ select public.encuesta_dejar_correo(pg_temp.e(1), true) $$, '42501', null, 'anon no puede dejar correo');
select pg_temp.como(pg_temp.p(7));
select is(public.encuesta_dejar_correo(pg_temp.e(1), true), '{"ok":true}'::jsonb, 'authenticated deja su correo');
select is(pg_temp.err($$ select public.encuesta_dejar_correo(pg_temp.e(50), true) $$), 'ENCUESTA_NO_EXISTE', 'Fila inexistente');
reset role;
select is((select concat_ws('|', correo, permiso::text, correo_confirmado is not null, persona_id) from public.encuesta_respuestas where id = pg_temp.e(1)), 'encuestada@ejemplo.org|true|t|' || pg_temp.p(7), 'Correo tomado de auth.users');

-- ===== 6. Ritmo: 300 ids nuevos por huella en 24 h =====
select pg_temp.desde('203.0.113.60');
reset role;
insert into public.encuesta_respuestas (id, huella)
select ('e9500000-0000-4000-8000-1000000000' || lpad(n::text, 2, '0'))::uuid, public.huella_del_visitante() from generate_series(1, 99) n;
insert into public.encuesta_respuestas (id, huella)
select ('e9500000-0000-4000-8000-2000000000' || lpad(n::text, 2, '0'))::uuid, public.huella_del_visitante() from generate_series(1, 99) n;
insert into public.encuesta_respuestas (id, huella)
select ('e9500000-0000-4000-8000-3000000000' || lpad(n::text, 2, '0'))::uuid, public.huella_del_visitante() from generate_series(1, 99) n;
select pg_temp.como(null);
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(20), '{}'::jsonb, null, null, false, null) $$), 'ok', 'Con 297 ids de la huella, el siguiente pasa');
select public.encuesta_guardar(pg_temp.e(21), '{}'::jsonb, null, null, false, null);
select public.encuesta_guardar(pg_temp.e(22), '{}'::jsonb, null, null, false, null);
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(23), '{}'::jsonb, null, null, false, null) $$), 'ENCUESTA_DEMASIADAS', 'Con 300 ids de la huella, el 301.º falla');
select is(pg_temp.err($$ select public.encuesta_guardar(pg_temp.e(20), '{"p1":"a"}'::jsonb, null, null, false, null) $$), 'ok', 'Actualizar un id existente no cuenta como nuevo');

-- ===== 7. admin_encuesta =====
select pg_temp.como(null);
select throws_ok($$ select public.admin_encuesta() $$, '42501', null, 'anon no llama admin_encuesta');
select pg_temp.como(pg_temp.p(6));
select is(pg_temp.err($$ select public.admin_encuesta() $$), 'sin_acceso', 'Sin permisos de panel: sin_acceso');
reset role;
delete from public.encuesta_respuestas;
insert into public.encuesta_respuestas (id, creada, respuestas, precio_mostrado, nota, terminada, huella, correo, permiso, correo_confirmado) values
  (pg_temp.e(31), now(), '{"p1":"a","p2":"b","p3":"c","p9":["x","y"],"p11":"si"}', 99, 'Buena idea', true, 'h1', 'uno@ejemplo.org', true, now() - interval '1 hour'),
  (pg_temp.e(32), now() - interval '2 days', '{"p1":"a","p2":"b","p3":"c","p9":["x"],"p11":"no"}', 99, null, true, 'h2', null, false, null),
  (pg_temp.e(33), now() - interval '10 days', '{"p1":"d","p2":"e","p3":"c","p11":"tal_vez"}', 125, '', false, 'h3', 'dos@ejemplo.org', false, now() - interval '2 hours'),
  (pg_temp.e(34), now() - interval '9 days', '{"p2":"b"}', 199, 'Muy caro', false, 'h4', null, false, null);
select pg_temp.como(pg_temp.p(1));
select is((public.admin_encuesta() - 'notas' - 'correos' - 'preguntas' - 'precio' - 'cruce_personas_frecuencia' - 'filtro' - 'repetidas_quitadas' - 'de_prueba' - 'origenes' - 'por_dia'), '{"total":4,"terminadas":2,"con_correo":2,"con_permiso":1,"ultimos_7_dias":2}'::jsonb, 'Totales');
select is(public.admin_encuesta() -> 'preguntas' -> 'p1', '{"a":2,"d":1}'::jsonb, 'Conteo p1');
select is(public.admin_encuesta() -> 'preguntas' -> 'p9', '{"x":2,"y":1}'::jsonb, 'Conteo p9 (arreglo: cada elemento cuenta)');
select is(public.admin_encuesta() -> 'preguntas' -> 'p5', '{}'::jsonb, 'Pregunta sin respuestas: objeto vacío');
select is(public.admin_encuesta() -> 'precio', '{"99":{"si":1,"tal_vez":0,"no":1,"total":2},"125":{"si":0,"tal_vez":1,"no":0,"total":1},"150":{"si":0,"tal_vez":0,"no":0,"total":0},"199":{"si":0,"tal_vez":0,"no":0,"total":0}}'::jsonb, 'Precio por respuesta de p11');
select is(public.admin_encuesta() -> 'cruce_personas_frecuencia', '{"b|c":2,"e|c":1}'::jsonb, 'Cruce p2|p3');
select is(public.admin_encuesta() -> 'notas' -> 0 ->> 'nota', 'Buena idea', 'Notas: la más nueva primero');
select is(jsonb_array_length(public.admin_encuesta() -> 'notas'), 2, 'Dos notas no vacías');
select is(public.admin_encuesta(false) -> 'notas', '[]'::jsonb, 'Sin notas si p_con_notas es false');
select is(public.admin_encuesta() -> 'correos' -> 0 ->> 'correo', 'uno@ejemplo.org', 'Correos: el más nuevo primero');

-- ===== 8. admin_encuesta con filtros =====
reset role;
select is(to_regprocedure('public.admin_encuesta(boolean)') is null, true, 'La firma vieja de 1 argumento ya no existe');
delete from public.encuesta_respuestas;
insert into public.encuesta_respuestas (id, creada, respuestas, precio_mostrado, nota, terminada, origen, huella, correo, permiso, correo_confirmado) values
  (pg_temp.e(61), now(), '{"p1":"organizo","p11":"si"}', 99, null, true, 'whatsapp', 'g1', null, false, null),
  (pg_temp.e(62), now() - interval '1 day', '{"p1":"participo","p11":"no"}', 99, null, true, 'whatsapp', 'g2', 'Repe@Ejemplo.org', true, now() - interval '5 hours'),
  (pg_temp.e(63), now() - interval '2 days', '{"p1":"ambos","p11":"tal_vez"}', 125, null, true, null, 'g3', 'repe@ejemplo.org', false, now() - interval '1 hour'),
  (pg_temp.e(64), now(), '{"p1":"nunca_pero","p11":"si"}', 199, null, false, 'instagram', 'g4', null, false, null),
  (pg_temp.e(65), now(), '{"p1":"organizo","p11":"si"}', 99, null, true, 'prueba', 'g5', null, false, null);
select pg_temp.como(pg_temp.p(1));
select is((public.admin_encuesta() ->> 'total')::int, 3, 'Prueba no cuenta por defecto y las dos de un mismo correo cuentan una');
select is((public.admin_encuesta(true, false, 'todos', true) ->> 'total')::int, 4, 'Con p_con_prueba sí cuenta la de prueba');
select is((public.admin_encuesta() ->> 'repetidas_quitadas')::int, 1, 'repetidas_quitadas = 1');
select is((public.admin_encuesta() ->> 'de_prueba')::int, 1, 'de_prueba cuenta la fila de prueba de toda la tabla');
select is(public.admin_encuesta(true, false, 'todos', true) ->> 'de_prueba', '1', 'de_prueba igual con p_con_prueba');
select is(public.admin_encuesta() #>> '{correos,0,correo}', 'repe@ejemplo.org', 'Sobrevive la más reciente (confirmada hace 1 hora)');
select is(jsonb_array_length(public.admin_encuesta() -> 'correos'), 1, 'Un solo correo, sin repetidas');
select is((public.admin_encuesta(true, true) ->> 'total')::int, 1, 'p_solo_confirmadas deja solo las confirmadas (una tras quitar repetidas)');
select is((public.admin_encuesta(true, false, 'con_san') ->> 'total')::int, 2, 'con_san: organizo y ambos (participo era la repetida)');
select is((public.admin_encuesta(true, false, 'sin_san') ->> 'total')::int, 1, 'sin_san: p1 empieza por nunca');
select is(pg_temp.err($$ select public.admin_encuesta(true, false, 'otro') $$), 'ENCUESTA_GRUPO', 'Grupo inválido falla');
select is(public.admin_encuesta() -> 'origenes', '{"whatsapp":1,"(sin origen)":1,"instagram":1}'::jsonb, 'origenes sobre el conjunto');
select is(public.admin_encuesta() -> 'por_dia', jsonb_build_array(
  jsonb_build_object('dia', to_char((now() - interval '2 days') at time zone 'America/Santo_Domingo', 'YYYY-MM-DD'), 'n', 1),
  jsonb_build_object('dia', to_char(now() at time zone 'America/Santo_Domingo', 'YYYY-MM-DD'), 'n', 2)), 'por_dia ascendente, solo días con filas');
select is(public.admin_encuesta() -> 'precio', '{"99":{"si":1,"tal_vez":0,"no":0,"total":1},"125":{"si":0,"tal_vez":1,"no":0,"total":1},"150":{"si":0,"tal_vez":0,"no":0,"total":0},"199":{"si":1,"tal_vez":0,"no":0,"total":1}}'::jsonb, 'precio con total');
select is(public.admin_encuesta(true, false, 'todos', true) -> 'precio' -> '99', '{"si":2,"tal_vez":0,"no":0,"total":2}'::jsonb, 'precio.total con prueba incluida');
select is(public.admin_encuesta() -> 'filtro', '{"solo_confirmadas":false,"grupo":"todos","con_prueba":false}'::jsonb, 'filtro es eco de lo pedido');

select * from finish();
rollback;
