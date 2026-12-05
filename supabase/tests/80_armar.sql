begin;
create extension if not exists pgtap with schema extensions;
select plan(75);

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

-- =====================================================================
-- invitar sin teléfono, turno pedido, poner_telefono
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.chico', public.crear_san('{"nombre":"San chico","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":500,"cupo":8,"numeros_por_fecha":2,"tope_por_persona":5,"orden":"a_mano","primer_pago":"2027-02-01","mis_numeros":1}'::jsonb)::text, true);
select throws_ok($$ select public.invitar(current_setting('t.chico')::uuid, 'Sin Teléfono', null) $$,
  'P0001', 'Falta el teléfono', 'invitar sin teléfono (nulo) falla');
select throws_ok($$ select public.invitar(current_setting('t.chico')::uuid, 'Sin Teléfono', '  ') $$,
  'P0001', 'Falta el teléfono', 'invitar sin teléfono (vacío) falla');
select set_config('t.m1', public.invitar(current_setting('t.chico')::uuid, 'Rosa Prueba', '809-555-0298')::text, true);
select is((select nombre from public.miembros where id = current_setting('t.m1')::uuid), 'Rosa Prueba',
  'invitar con teléfono crea el miembro');
select is((select pedido::text from public.miembros where id = current_setting('t.m1')::uuid), 'cualquiera',
  'El turno pedido por defecto es cualquiera');

select set_config('t.m2', public.invitar(current_setting('t.chico')::uuid, 'Luis Prueba', '809-555-0201', 2, 'primeros')::text, true);
select is((select pedido::text from public.miembros where id = current_setting('t.m2')::uuid), 'primeros',
  'invitar guarda el turno pedido');
select is((select telefono from public.miembros_contacto where miembro_id = current_setting('t.m2')::uuid), '+18095550201',
  'Con teléfono, el contacto queda normalizado');
select throws_ok($$ select public.invitar(current_setting('t.chico')::uuid, 'Mala Prueba', '12') $$,
  'P0001', 'Ese teléfono no es válido', 'Un teléfono mal escrito sigue fallando');

select set_config('t.m3', public.invitar(current_setting('t.chico')::uuid, 'Junior mal anotado', '809-555-0297')::text, true);
select lives_ok($$ select public.poner_telefono(current_setting('t.m3')::uuid, '809-555-0003') $$,
  'poner_telefono corrige el teléfono');
select is((select persona_id from public.miembros where id = current_setting('t.m3')::uuid),
  'a0000000-0000-4000-8000-000000000003'::uuid, 'Si ya hay una persona con ese teléfono, se enlaza');
select is((select telefono from public.miembros_contacto where miembro_id = current_setting('t.m3')::uuid), '+18095550003',
  'El contacto cambia al número nuevo');
select lives_ok($$ select public.poner_telefono(current_setting('t.m1')::uuid, '809-555-0299') $$,
  'Cambia el teléfono de quien no tiene cuenta');
select is((select persona_id from public.miembros where id = current_setting('t.m1')::uuid), null::uuid,
  'Sin persona con ese teléfono, no se enlaza nada');
select throws_ok($$ select public.poner_telefono(current_setting('t.m1')::uuid, '809-555-0201') $$,
  'P0001', 'Ese teléfono ya está en este san', 'Un teléfono repetido en el san falla');
select lives_ok($$ select public.poner_telefono(current_setting('t.m1')::uuid, '(809) 555-0299') $$,
  'Poner el mismo teléfono al mismo miembro no es repetido');

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.poner_telefono(current_setting('t.m1')::uuid, '809-555-0298') $$,
  'P0001', 'Solo quien organiza cambia teléfonos', 'Otra persona no cambia teléfonos');
select throws_ok($$ select public.pedir_turno(current_setting('t.m1')::uuid, 'ultimos') $$,
  'P0001', 'Solo quien organiza anota los turnos pedidos', 'pedir_turno: otra persona no');
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.pedir_turno(current_setting('t.m1')::uuid, 'ultimos') $$,
  'pedir_turno: la organizadora sí');
select is((select pedido::text from public.miembros where id = current_setting('t.m1')::uuid), 'ultimos',
  'El turno pedido queda guardado');

-- =====================================================================
-- cambiar_fecha (san de la oficina del seed: activo, fechas 07, 14 y 21 de diciembre)
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.cambiar_fecha('d1000000-0000-4000-8000-000000000002', '2026-12-10') $$,
  'P0001', 'Solo quien organiza cambia fechas', 'Otra persona no cambia fechas');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.cambiar_fecha('d1000000-0000-4000-8000-000000000002', '2026-12-05') $$,
  'P0001', 'Esa fecha tiene que quedar entre el 07/12/2026 y el 21/12/2026', 'No puede pasar antes de la anterior');
select throws_ok($$ select public.cambiar_fecha('d1000000-0000-4000-8000-000000000002', '2026-12-22') $$,
  'P0001', 'Esa fecha tiene que quedar entre el 07/12/2026 y el 21/12/2026', 'No puede pasar después de la siguiente');
select throws_ok($$ select public.cambiar_fecha('d1000000-0000-4000-8000-000000000002', '2026-12-07') $$,
  'P0001', 'Esa fecha tiene que quedar entre el 07/12/2026 y el 21/12/2026', 'Tampoco puede caer el mismo día de la anterior');
select lives_ok($$ select public.cambiar_fecha('d1000000-0000-4000-8000-000000000002', '2026-12-10') $$,
  'Mueve la fecha dentro del rango');
select is((select fecha from public.fechas where id = 'd1000000-0000-4000-8000-000000000002'), '2026-12-10'::date,
  'La fecha quedó en la nueva');
reset role;
select is((select count(*)::int from public.notificaciones where tipo = 'fecha_cambiada'), 2,
  'En un san activo avisa a los demás miembros con cuenta');
select is((select texto from public.notificaciones where tipo = 'fecha_cambiada' limit 1),
  'La fecha 2 de San de la oficina cambió al 10/12/2026', 'El aviso dice qué fecha y a cuál cambió');
select is((select count(*)::int from public.notificaciones
            where tipo = 'fecha_cambiada' and persona_id = 'a0000000-0000-4000-8000-000000000001'), 0,
  'Quien la cambió no recibe aviso');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.cambiar_fecha('d1000000-0000-4000-8000-000000000001', '2026-12-12') $$,
  'P0001', 'Esa fecha tiene que quedar antes del 10/12/2026', 'La primera solo tiene límite por delante');
select throws_ok($$ select public.cambiar_fecha('d1000000-0000-4000-8000-000000000003', '2026-12-10') $$,
  'P0001', 'Esa fecha tiene que quedar después del 10/12/2026', 'La última solo tiene límite por detrás');
reset role;
update public.fechas set entregada = true where id = 'd1000000-0000-4000-8000-000000000001';
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.cambiar_fecha('d1000000-0000-4000-8000-000000000001', '2026-12-08') $$,
  'P0001', 'Esa fecha ya se entregó', 'Una fecha entregada no se cambia');
select pg_temp.como('a0000000-0000-4000-8000-000000000003');
select lives_ok($$ select public.cambiar_fecha('d2000000-0000-4000-8000-000000000003', '2027-02-20') $$,
  'En un san que se está formando también se cambia');
reset role;
select is((select count(*)::int from public.notificaciones where tipo = 'fecha_cambiada'), 2,
  'Mientras el san se forma no se avisa a nadie');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.pedir_turno('c1000000-0000-4000-8000-000000000009', 'primeros') $$,
  'P0001', 'El san ya empezó: no se cambian los turnos', 'No se piden turnos en un san que ya empezó');

-- =====================================================================
-- armar_san: 100 números, 10 por fecha, cuota 1,000, tope 5, 27 personas
-- =====================================================================
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.big', public.crear_san('{"nombre":"San grande","modalidad":"por_numeros","frecuencia":"semanal","dias":[1],"cuota":1000,"cupo":100,"numeros_por_fecha":10,"tope_por_persona":5,"pago_via":"organizadora","orden":"a_mano","primer_pago":"2027-01-04","mis_numeros":1}'::jsonb)::text, true);
select set_config('t.org', (select id::text from public.miembros
                             where san_id = current_setting('t.big')::uuid and rol = 'organizadora'), true);

-- La organizadora (5 números, cobra los 5 en la fecha 1) y 26 personas inventadas; las fechas 1 a 3 son irregulares.
select set_config('t.fechas', (
  select jsonb_agg(jsonb_build_object('n', n, 'fecha', f) order by n)
  from unnest(array['2027-01-04','2027-01-09','2027-01-23','2027-01-30','2027-02-06','2027-02-13',
                    '2027-02-20','2027-02-27','2027-03-06','2027-03-13']::date[]) with ordinality t(f, n))::text, true);
select set_config('t.gente', (
  with nums(i, k) as (
    select i, case when i = 1 then 5 when i <= 19 then 4 when i <= 25 then 3 when i = 26 then 3 else 2 end
    from generate_series(1, 27) i),
  pos as (
    select i, k, coalesce(sum(k) over (order by i rows between unbounded preceding and 1 preceding), 0)::int as ini
    from nums)
  select jsonb_agg(jsonb_build_object(
    'nombre', 'Persona de prueba ' || lpad(i::text, 2, '0'),
    'telefono', case when i = 1 then null when i = 10 then '809-555-0004'
                     else '809-555-' || lpad((1100 + i)::text, 4, '0') end,
    'numeros', k,
    'pedido', case when i % 7 = 0 then 'ultimos' when i % 5 = 0 then 'primeros' else 'cualquiera' end,
    'yo', i = 1,
    'cobros', (select jsonb_agg(jsonb_build_object('n', d, 'numeros', c) order by d)
               from (select (p / 10) + 1 as d, count(*) as c from generate_series(pos.ini, pos.ini + pos.k - 1) p group by 1) q)
  ) order by i) from pos)::text, true);

select pg_temp.como('a0000000-0000-4000-8000-000000000002');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb, current_setting('t.gente')::jsonb) $$,
  'P0001', 'Solo quien organiza puede armar el san', 'Quien no organiza recibe error');
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.armar_san('b0000000-0000-4000-8000-000000000001', current_setting('t.fechas')::jsonb, current_setting('t.gente')::jsonb) $$,
  'P0001', 'El san ya empezó: no se puede armar', 'Un san que ya empezó no se arma');

select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    (current_setting('t.gente')::jsonb - 26) - 25) $$,
  'P0001', 'Faltan 5 números por repartir', 'Si faltan números, dice cuántos');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(current_setting('t.gente')::jsonb, '{20,cobros,0,n}', '10')) $$,
  'P0001', 'La fecha 9 suma 7 de 10', 'Si una fecha no suma, dice cuál');
select throws_like($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(current_setting('t.gente')::jsonb, '{5,numeros}', '6')) $$,
  '%pasa el tope de 5 por persona', 'Nadie pasa el tope');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(jsonb_set(current_setting('t.gente')::jsonb, '{1,telefono}', '"809-555-7777"'), '{3,telefono}', '"(809) 555-7777"')) $$,
  'P0001', 'Hay un teléfono repetido', 'Un teléfono repetido en la lista falla');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(current_setting('t.gente')::jsonb, '{4,nombre}', '"  "')) $$,
  'P0001', 'Falta el nombre de una persona', 'Cada persona lleva nombre');
select throws_like($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(current_setting('t.gente')::jsonb, '{2,cobros,1,numeros}', '1')) $$,
  'Persona de prueba 03 lleva 4 números pero sus cobros suman 2', 'Los cobros de cada persona suman sus números');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid,
    jsonb_set(current_setting('t.fechas')::jsonb, '{9,n}', '12'), current_setting('t.gente')::jsonb) $$,
  'P0001', 'Las fechas tienen que numerarse del 1 al 10, sin huecos', 'Las fechas van del 1 al 10 sin huecos');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid,
    jsonb_set(current_setting('t.fechas')::jsonb, '{5,fecha}', '"2027-01-01"'), current_setting('t.gente')::jsonb) $$,
  'P0001', 'Las fechas tienen que ir de la más cercana a la más lejana', 'Las fechas van en orden');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, '{"a":1}'::jsonb, current_setting('t.gente')::jsonb) $$,
  'P0001', 'El armado no tiene el formato correcto', 'Un formato roto no pasa');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.big')::uuid)
          + (select count(*)::int from public.fechas where san_id = current_setting('t.big')::uuid), 1,
  'Lo que falló no guardó nada');

select lives_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb, current_setting('t.gente')::jsonb) $$,
  'armar_san guarda el armado completo');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.big')::uuid), 27, 'Quedan 27 miembros');
select is((select count(*)::int from public.fechas where san_id = current_setting('t.big')::uuid), 10, 'Quedan 10 fechas');
select is((select count(*)::int from public.fechas f where f.san_id = current_setting('t.big')::uuid
            and (select sum(c.numeros) from public.cobros c where c.fecha_id = f.id) = 10), 10,
  'Los cobros suman 10 en cada fecha');
select is((select sum(numeros)::int from public.miembros where san_id = current_setting('t.big')::uuid), 100,
  'Los números suman el cupo');
select is((select debe from public.estado_cuotas where miembro_id = current_setting('t.org')::uuid and n = 1), 0,
  'Quien cobra sus 5 números en la fecha 1 no debe nada ese día');
select is((select count(*)::int from public.estado_cuotas
            where miembro_id = current_setting('t.org')::uuid and n > 1 and debe = 5000), 9,
  'Y debe 5,000 en las otras nueve fechas');
select is((select numeros from public.miembros where id = current_setting('t.org')::uuid), 5,
  'La organizadora quedó con sus 5 números');
select is((select pedido::text from public.miembros where san_id = current_setting('t.big')::uuid
            and nombre = 'Persona de prueba 05'), 'primeros', 'El turno pedido se guarda');
select is((select count(*)::int from public.miembros_contacto c join public.miembros m on m.id = c.miembro_id
            where m.san_id = current_setting('t.big')::uuid and m.rol = 'miembro'), 26,
  'Cada persona (menos quien organiza) tiene su contacto');
select is((select persona_id from public.miembros where san_id = current_setting('t.big')::uuid
            and nombre = 'Persona de prueba 10'), 'a0000000-0000-4000-8000-000000000004'::uuid,
  'Quien tiene teléfono de una persona con cuenta queda enlazada');
select is((select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id
            where f.san_id = current_setting('t.big')::uuid and c.via = 'organizadora'),
          (select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id
            where f.san_id = current_setting('t.big')::uuid),
  'Los cobros salen con la forma de pago del san');
select is((select estado::text from public.sanes where id = current_setting('t.big')::uuid), 'formando',
  'Armar no activa el san');

select set_config('t.cobros', (select count(*)::text from public.cobros c join public.fechas f on f.id = c.fecha_id
                                where f.san_id = current_setting('t.big')::uuid), true);
select lives_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb, current_setting('t.gente')::jsonb) $$,
  'Armar otra vez con lo mismo funciona');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.big')::uuid)
          || '/' || (select count(*)::int from public.fechas where san_id = current_setting('t.big')::uuid)
          || '/' || (select count(*)::int from public.cobros c join public.fechas f on f.id = c.fecha_id
                      where f.san_id = current_setting('t.big')::uuid), '27/10/' || current_setting('t.cobros'),
  'Y no duplica nada');
select is((select count(*)::int from public.miembros_contacto c join public.miembros m on m.id = c.miembro_id
            where m.san_id = current_setting('t.big')::uuid and m.rol = 'miembro'), 26,
  'Ni los contactos');

reset role;
update public.miembros set estado = 'activo', persona_id = 'a0000000-0000-4000-8000-000000000005'
 where san_id = current_setting('t.big')::uuid and nombre = 'Persona de prueba 12';
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb, current_setting('t.gente')::jsonb) $$,
  'P0001', 'Ya hay gente que entró a este san: cambia los números y las fechas uno por uno',
  'Si alguien ya entró con su cuenta, no se rearma');

-- ---- más casos de armar_san ----
reset role;
update public.miembros set estado = 'invitado', persona_id = null where san_id = current_setting('t.big')::uuid and nombre = 'Persona de prueba 12';
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(current_setting('t.gente')::jsonb, '{1,cobros,0,numeros}', '0')) $$,
  'P0001', null, 'Un cobro con números en cero no vale');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(current_setting('t.gente')::jsonb, '{1,cobros,0,numeros}', '-4')) $$,
  'P0001', null, 'Un cobro con números negativos no vale');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(current_setting('t.gente')::jsonb, '{1,cobros,0,n}', '11')) $$,
  'P0001', null, 'Un cobro a una fecha que no existe no vale');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid,
    jsonb_set(current_setting('t.fechas')::jsonb, '{1,n}', '1'), current_setting('t.gente')::jsonb) $$,
  'P0001', 'Las fechas tienen que numerarse del 1 al 10, sin huecos', 'Dos fechas con el mismo n no valen');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(current_setting('t.gente')::jsonb, '{1,yo}', 'true')) $$,
  'P0001', 'Solo una persona puede ser quien organiza', 'Dos filas «yo» no valen');

-- Quien rechazó o salió no bloquea y se reemplaza.
reset role;
update public.miembros set estado = 'activo', persona_id = null where san_id = current_setting('t.big')::uuid and nombre = 'Persona de prueba 12';
update public.miembros set estado = 'rechazo' where san_id = current_setting('t.big')::uuid and nombre = 'Persona de prueba 12';
update public.miembros set estado = 'salio' where san_id = current_setting('t.big')::uuid and nombre = 'Persona de prueba 13';
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select lives_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb, current_setting('t.gente')::jsonb) $$,
  'Con miembros en rechazo o salió, armar_san pasa');
select is((select count(*)::int from public.miembros where san_id = current_setting('t.big')::uuid)
          || '/' || (select count(*)::int from public.miembros where san_id = current_setting('t.big')::uuid and estado = 'invitado'),
  '27/26', 'Los que rechazaron o salieron se reemplazan por la lista nueva');
select is((select persona_id from public.miembros where san_id = current_setting('t.big')::uuid
            and nombre = 'Persona de prueba 10'), 'a0000000-0000-4000-8000-000000000004'::uuid,
  'Un invitado enlazado a una cuenta sigue enlazado y sin duplicar');

select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(current_setting('t.gente')::jsonb, '{3,telefono}', 'null')) $$,
  'P0001', 'Falta 1 teléfono', 'Falta el teléfono de una persona');
select throws_ok($$ select public.armar_san(current_setting('t.big')::uuid, current_setting('t.fechas')::jsonb,
    jsonb_set(jsonb_set(current_setting('t.gente')::jsonb, '{3,telefono}', '""'), '{4,telefono}', 'null')) $$,
  'P0001', 'Faltan 2 teléfonos', 'Faltan los teléfonos de dos personas');

-- ---- invitar enlaza solo a quien se deja encontrar ----
reset role;
update public.personas set encontrable = false where id = 'a0000000-0000-4000-8000-000000000005';
select pg_temp.como('a0000000-0000-4000-8000-000000000006');
select set_config('t.e1', public.invitar(current_setting('t.chico')::uuid, 'Encontrable', '809-555-0002')::text, true);
select set_config('t.e2', public.invitar(current_setting('t.chico')::uuid, 'Escondido', '809-555-0005')::text, true);
select is((select persona_id from public.miembros where id = current_setting('t.e1')::uuid),
  'a0000000-0000-4000-8000-000000000002'::uuid, 'invitar enlaza a una persona encontrable');
select is((select persona_id from public.miembros where id = current_setting('t.e2')::uuid), null::uuid,
  'invitar no enlaza a quien no se deja encontrar');

-- ---- cambiar_fecha en un san terminado ----
reset role;
update public.sanes set estado = 'terminado' where id = 'b0000000-0000-4000-8000-000000000001';
select pg_temp.como('a0000000-0000-4000-8000-000000000001');
select throws_ok($$ select public.cambiar_fecha('d1000000-0000-4000-8000-000000000002', '2026-12-11') $$,
  'P0001', 'Ese san ya terminó', 'En un san terminado no se cambian fechas');

select * from finish();
rollback;
